extends SceneTree
## Fights real enemies on real floors and checks what happens. Run from the repository root:
##   godot --headless --path game --fixed-fps 60 -s ../tools/tests/run_combat_tests.gd
## --fixed-fps makes simulated time run as fast as the computer can manage. Exits 0 when
## everything passes. Like the logic tests it never touches the player's saves and must not
## name game classes. --only=boss runs the groups whose name contains "boss".

const TEST_USER_DIR := "pale_strata_logic_tests"
const MAX_SECONDS: int = 75


class ErrorLog extends Logger:
	var messages: Array[String] = []

	func _log_error(
		_function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, _error_type: int, _backtraces: Array[ScriptBacktrace]
	) -> void:
		messages.append("%s (%s:%d)" % [rationale if not rationale.is_empty() else code, file, line])


var _log := ErrorLog.new()
var _passed: int = 0
var _failed: int = 0
var _group: String = ""
var state: Node
var data: Node
var main: Node3D
var player: Node3D


func _initialize() -> void:
	OS.add_logger(_log)
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting("application/config/custom_user_dir_name", TEST_USER_DIR)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	if not OS.get_user_data_dir().ends_with(TEST_USER_DIR):
		quit(1)
		return
	state = root.get_node("GameState")
	data = root.get_node("DataLoader")
	main = load("res://src/world/main_3d.tscn").instantiate()
	root.add_child(main)
	await _seconds(0.2)
	main._in_title_menu = false
	main._inspect_mode = true
	main._start_menu.close()
	main._hud.visible = true
	player = main._player
	player.locked = false

	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	for method: Dictionary in get_script().get_script_method_list():
		var name := String(method["name"])
		if not name.begins_with("_fight_") or not name.contains(only):
			continue
		_group = name.trim_prefix("_fight_")
		_log.messages.clear()
		var failed_before := _failed
		await call(name)
		_check(_log.messages.is_empty(), "no engine errors: %s" % "; ".join(_log.messages.slice(0, 4)))
		print("%s  %s" % ["ok  " if _failed == failed_before else "FAIL", _group])
	print("\n%d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


## A script error ends the coroutine without ending the program, so give up after a while.
func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() < MAX_SECONDS * 1000:
		return false
	printerr("  FAIL [%s] gave up after %d seconds: %s" % [_group, MAX_SECONDS, "; ".join(_log.messages.slice(0, 4))])
	quit(1)
	return true


func _check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("  FAIL [%s] %s" % [_group, what])


func _seconds(seconds: float) -> void:
	for i in range(ceili(seconds * 60.0)):
		await physics_frame


## A fresh character on a floor of its own, tough enough to stand still in a fight.
func _enter(floor_number: int, class_id: String = "delver", ruin: String = "chalk_foundations", run_seed: int = 7) -> void:
	state.init_character(class_id)
	state.delve.current_ruin_id = ruin
	state.stats["grit"] = 900
	state._recompute_derived()
	state.health = state.max_health
	main._run_seed = run_seed
	main._load_floor(floor_number, false)
	player._is_dead = false
	player.locked = false
	await _seconds(0.1)


## Puts one enemy in front of the player and everything else to rest.
func _duel(kind: String, distance: float = 2.0) -> Node3D:
	for enemy: Node3D in main._floor.enemies:
		enemy.queue_free()
	main._floor.enemies.clear()
	var enemy: Node3D = load("res://src/world/floor_population.gd").spawn_kind(
		main._floor, kind, player.global_position + Vector3(0.0, 0.0, distance)
	)
	enemy.killed.connect(main._on_enemy_killed)
	await _seconds(0.1)
	return enemy


func _fight_every_enemy() -> void:
	await _enter(2)
	for kind: String in ["husk", "stalker", "spitter", "dredger", "acolyte", "colossus", "arbalest"]:
		var enemy := await _duel(kind, 3.0)
		state.health = state.max_health
		await _seconds(5.0)
		_check(state.health < state.max_health, "a %s hurts" % kind)
		enemy.take_damage(1e6, Vector3.ZERO, Color.WHITE)
		_check(not enemy.is_alive(), "and dies")


func _fight_elite_modifiers() -> void:
	await _enter(4)
	var elites: GDScript = load("res://src/combat/elite_modifiers.gd")
	for info: Dictionary in elites.get_config()["modifiers"]:
		var enemy := await _duel("stalker", 2.5)
		var hp: float = enemy._max_hp
		elites.promote(enemy, RandomNumberGenerator.new(), 1, [info["id"]])
		_check(enemy._max_hp > hp and enemy._hp == enemy._max_hp, "%s is promoted alive" % info["id"])
		enemy._max_hp *= 100.0
		enemy._hp = enemy._max_hp * 0.5
		var hurt_before: float = enemy._hp
		state.health = state.max_health
		if info["id"] == "earthshaker":
			enemy.set_physics_process(false)
		await _seconds(7.0)
		_check(state.health < state.max_health, "%s hurts" % info["id"])
		if info["id"] == "leeching":
			_check(enemy._hp > hurt_before, "leeching heals")
		if info["id"] == "harmonic_ward":
			_check(enemy.status.ward_up, "the ward rises")
			for i in range(2):
				enemy.status.chip_ward("harmonic")
			_check(not enemy.status.ward_up and enemy.status.is_staggered(), "and two harmonic strikes break it")
		var xp: int = state.character_xp
		enemy.status.apply_bleed(1e9, 1.0)
		await _seconds(1.2)
		_check(not enemy.is_alive(), "bleeding kills")
		_check(state.character_xp != xp or state.character_level > 1, "and still pays XP")
		var rarities: Array = main._loot.get_items().map(func(drop: Node3D) -> String: return drop.item["rarity"])
		_check(not rarities.is_empty() and rarities.all(func(r: String) -> bool: return r in ["rare", "unique"]), "rare drops on Floor 4")
		main._loot.enter_floor(main._floor)


func _fight_bosses() -> void:
	for spec: Array in [["collapsed_cistern", 2], ["chalk_foundations", 4], ["chalk_foundations", 8]]:
		await _enter(spec[1], "delver", spec[0])
		var boss: Node3D = main._floor.guardian
		var id: String = boss.boss["id"]
		var others: int = main._floor.enemies.size()
		var spot: Vector3 = boss.global_position + Vector3(0.0, 0.0, 3.4)
		player.place_at(spot, Vector3.FORWARD)
		await _seconds(1.5)
		_check(main._hud._boss_box.visible and main._hud._boss_name.text == boss.get_title(), "%s introduces itself" % id)
		_check(main._hud._boss_subtitle.text == boss.boss["subtitle"], "with its subtitle")
		var used: Dictionary = {}
		var cores := 0
		for step in range(9):
			for i in range(24):
				state.health = state.max_health
				player._invuln_timer = 0.0
				used[boss._attack] = true
				cores += int(not boss.status.weak_to.is_empty())
				if i % 8 == 0:
					player.place_at(spot + Vector3(1.0 * sin(i), 0.0, 1.2 * cos(step)), Vector3.FORWARD)
				await _seconds(0.25)
			boss.take_damage(boss._max_hp * 0.1, Vector3.ZERO, Color.WHITE)
		for attack: String in boss.boss["attacks"]:
			_check(used.has(attack), "%s uses %s" % [id, attack])
		var summoned := 0
		for wave: Dictionary in boss.boss.get("summons", []):
			summoned += wave["kinds"].size()
		_check(main._floor.enemies.size() == others + summoned, "%s calls %d helpers" % [id, summoned])
		_check((cores > 0) == boss.boss.has("core"), "%s core" % id)
		boss.take_damage(1e9, Vector3.ZERO, Color.WHITE)
		_check(not main._floor.descent.sealed, "%s opens the way" % id)
		_check(state.delve.get_guardian_kills(spec[0], spec[1]) == 1, "%s counts" % id)


func _fight_cursed_chest() -> void:
	await _enter(3)
	var floor_map: Node3D = main._floor
	var chest: Node3D = floor_map.chests.filter(func(c: Node3D) -> bool: return not c.is_secret)[0]
	if not chest.cursed:
		chest.curse()
	player.place_at(chest.position + Vector3(0.0, 0.08, 1.6), Vector3.FORWARD)
	await _seconds(0.1)
	var before: int = floor_map.enemies.size()
	var gold: int = state.gold
	main._on_interact_requested()
	var guards: Array = floor_map.enemies.slice(before)
	_check(guards.size() in [3, 4], "%d guards" % guards.size())
	_check(chest.get_prompt().is_empty() and not chest.opened, "locked while they live")
	for guard: Node3D in guards:
		_check(floor_map.area_at(guard.global_position) == floor_map.area_at(chest.global_position), "in the same room")
	await _seconds(6.0)
	_check(state.health < state.max_health, "they attack")
	for guard: Node3D in guards:
		_check(not chest.opened, "not yet")
		guard.take_damage(1e9, Vector3.ZERO, Color.WHITE)
	_check(chest.opened and state.gold > gold, "it bursts open")
	_check(main._loot.get_items().any(func(drop: Node3D) -> bool: return drop.item["rarity"] in ["rare", "unique"]), "with rare gear")

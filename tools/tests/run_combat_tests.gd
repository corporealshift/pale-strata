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


## A loose group of sturdy enemies that stand still, ahead of the player.
func _dummies(offsets: Array) -> Array[Node3D]:
	for enemy: Node3D in main._floor.enemies:
		enemy.queue_free()
	main._floor.enemies.clear()
	var result: Array[Node3D] = []
	for offset: Vector3 in offsets:
		var enemy: Node3D = load("res://src/world/floor_population.gd").spawn_kind(main._floor, "husk", player.global_position + offset)
		enemy._max_hp = 1e6
		enemy._hp = 1e6
		enemy.damage_mult = 0.0
		enemy.killed.connect(main._on_enemy_killed)
		result.append(enemy)
	await _seconds(0.05)
	return result


func _cast(skill_id: String, wait: float = 0.6) -> void:
	state.energy = state.max_energy
	await _seconds(0.05)
	_check(player.cast_skill(skill_id, Vector2.ZERO, false), "%s is cast" % skill_id)
	await _seconds(wait)


func _fight_new_skills() -> void:
	const AHEAD := [Vector3(0.0, 0.0, 2.6), Vector3(0.8, 0.0, 3.6), Vector3(-1.0, 0.0, 3.4), Vector3(0.2, 0.0, 4.4)]
	for spec: Array in [
		# class, skill, seconds until everything landed, how many of the four are hit
		["delver", "battering_charge", 0.7, 2], ["delver", "shatterbrand", 0.6, 1], ["delver", "aftershock_totem", 5.0, 3],
		["resonant", "chain_resonance", 0.4, 4], ["resonant", "void_cadence", 1.1, 4], ["resonant", "monolith_beacon", 6.6, 1],
		["surveyor", "shale_mine", 1.0, 3], ["surveyor", "grapple_vault", 0.6, 1], ["surveyor", "piercing_barrage", 1.2, 3],
	]:
		if state.active_class_id != spec[0] or main._floor.floor_number != 1:
			await _enter(1, spec[0])
		main._load_floor(1, false)
		await _seconds(0.1)
		var skill: String = spec[1]
		var group := await _dummies(AHEAD)
		var xp: int = state.get_skill_state(skill)["xp"]
		var from: Vector3 = player.global_position
		await _cast(skill, spec[2])
		var hurt := group.filter(func(enemy: Node3D) -> bool: return enemy._hp < enemy._max_hp)
		_check(hurt.size() >= spec[3], "%s hits %d of 4" % [skill, hurt.size()])
		_equal(int(state.get_skill_state(skill)["xp"]) - xp, int(data.get_skill_def(skill)["xp_per_use"]), "%s teaches once" % skill)
		match skill:
			"battering_charge":
				_check(player.global_position.z - from.z > 4.0, "the charge carries the player forward")
			"shatterbrand":
				_check(hurt[0].status.get_sunder() > 0.19, "armor is sundered")
				var plain: Dictionary = player.effects.strike(group[3], _plain_cast(skill))
				group[3]._hp = group[3]._max_hp * 0.4
				var low := 0.0
				for i in range(30):
					low += float(player.effects.strike(group[3], _plain_cast(skill))["amount"]) / 30.0
				_check(low > state.get_skill_damage(skill) * 1.3 and plain["amount"] > 0.0, "it finishes the wounded")
			"void_cadence":
				_check(group[3].global_position.distance_to(group[1].global_position) < 2.2, "they are dragged together")
				_check(group.any(func(enemy: Node3D) -> bool: return enemy.status.is_slowed()), "and slowed")
			"grapple_vault":
				_check(player.global_position.z != from.z and hurt[0].status.is_slowed(), "vaults, and slows")
			"piercing_barrage":
				_check(hurt[0].status.is_bleeding(), "leaves a bleeding wound")
	main._load_floor(1, false)
	_check(get_nodes_in_group("skill_zones").is_empty(), "nothing follows to the next floor")


## Where the player stands for each feat
var stage: Vector3


## Gives the player a feat and nothing else, whatever it normally needs.
func _only_feat(perk_id: String) -> void:
	state.perk_ranks = {perk_id: 1}
	state.active_buffs.clear()
	state._recompute_derived()
	player.effects.reset()
	player.effects._ready_at.clear()
	player.effects._cast_count = 0


## Every feat with a trigger or fusion is played out for real.
func _fight_feats_delver() -> void:
	await _play_feats("delver")


func _fight_feats_resonant() -> void:
	await _play_feats("resonant")


func _fight_feats_surveyor() -> void:
	await _play_feats("surveyor")


func _play_feats(class_id: String) -> void:
	await _enter(1, class_id)
	stage = player.global_position
	var played := 0
	for perk_id: String in data.perks_by_id:
		var perk: Dictionary = data.perks_by_id[perk_id]
		if perk["owner_class"] != class_id:
			continue
		for fusion: Dictionary in perk.get("fusions", []):
			var group := await _stage(perk_id)
			var first := _skill_for(fusion["first"], class_id, "")
			var then := _skill_for(fusion["then"], class_id, first)
			var said: Array = []
			var listener := func(text: String, _color: Color) -> void: said.append(text)
			player.skill_cast_feedback.connect(listener)
			await _cast(first, 0.45)
			await _cast(then, 0.7)
			player.skill_cast_feedback.disconnect(listener)
			_check(said.has("%s!" % fusion["name"]), "%s: %s then %s fuse" % [perk_id, first, then])
			_check(group.any(func(enemy: Node3D) -> bool: return is_instance_valid(enemy) and enemy._hp < enemy._max_hp), "%s hurts" % perk_id)
			played += 1
		for trigger: Dictionary in perk.get("triggers", []):
			await _play_trigger(perk_id, trigger, class_id)
			played += 1
	_check(played >= 12, "%d feats played for %s" % [played, class_id])


func _stage(perk_id: String) -> Array[Node3D]:
	_only_feat(perk_id)
	player.place_at(stage, Vector3.BACK)
	state.health = state.max_health
	return await _dummies([Vector3(0.0, 0.0, 1.9), Vector3(0.9, 0.0, 2.4), Vector3(-0.9, 0.0, 2.4)])


## `what` itself when it is a skill, or the class's first skill with that tag.
func _skill_for(what: String, class_id: String, except: String) -> String:
	if data.skills_by_id.has(what):
		return what
	for skill_id: String in data.skills_by_id:
		var sdef: Dictionary = data.skills_by_id[skill_id]
		if sdef["owner_class"] == class_id and skill_id != except and sdef["tags"].has(what):
			return skill_id
	return ""


func _play_trigger(perk_id: String, trigger: Dictionary, class_id: String) -> void:
	var group := await _stage(perk_id)
	var effects: Node = player.effects
	var key: String = state.get_feat_rules("triggers")[data.perks_by_id[perk_id]["triggers"].find(trigger)]["key"]
	var skill := _skill_for(trigger.get("with", ""), class_id, "")
	if skill.is_empty():
		skill = state.primary_skill_id
	# A chance of one in five would make this a coin toss.
	for rule: Dictionary in state.get_feat_rules("triggers"):
		rule["chance"] = 1.0
	match String(trigger["on"]):
		"kill":
			group[0].status.apply_bleed(1.0, 3.0)
			group[0]._hp = 1.0
		"crit":
			effects._next_crit = true
		"ward_break":
			effects.ward_hits = 1
		"dash":
			skill = _skill_with("dash", class_id)
		"guard", "guarded_hit":
			skill = _skill_with("guard", class_id)
		"stagger":
			skill = "seismic_slam"
	for i in range(int(trigger.get("every_nth", 1))):
		await _cast(skill, 0.55)
	if trigger["on"] in ["guarded_hit", "hurt", "ward_break"]:
		player._invuln_timer = 0.0
		player.take_damage(5.0)
	await _seconds(0.3)
	_check(effects._ready_at.has(key), "%s goes off on %s (%s)" % [perk_id, trigger["on"], skill])


func _skill_with(field: String, class_id: String) -> String:
	for skill_id: String in data.skills_by_id:
		if data.skills_by_id[skill_id]["owner_class"] == class_id and (
			data.skills_by_id[skill_id].has(field) or (field == "dash" and skill_id in ["battering_charge", "grapple_vault"])
		):
			return skill_id
	return ""


func _plain_cast(skill_id: String) -> RefCounted:
	return player.effects.begin_cast(skill_id, Vector3.BACK, Color.WHITE, 0.5, 0.0)


func _equal(actual: Variant, expected: Variant, what: String) -> void:
	_check(actual == expected, "%s: expected %s, got %s" % [what, expected, actual])


## Floods the Pale Shelf from the trailhead with a body the player's size: everything worth
## walking to has to be reachable on foot.
func _fight_overworld() -> void:
	await _enter(1, "delver")
	main._load_floor(-1, false)
	await _seconds(0.2)
	var floor_map: Node3D = main._floor
	var shape := CapsuleShape3D.new()
	shape.radius = 0.5
	shape.height = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 9
	var space := player.get_world_3d().direct_space_state
	const STEP := 1.0
	var seen: Dictionary = {}
	var open: Array[Vector2i] = [Vector2i(0, 60)]
	seen[open[0]] = true
	while not open.is_empty():
		var cell: Vector2i = open.pop_back()
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + way
			if seen.has(next):
				continue
			# High enough to clear the footbridge's deck
			query.transform.origin = Vector3(next.x, 1.95, next.y) * Vector3(STEP, 1.0, STEP)
			if space.intersect_shape(query, 1).is_empty():
				seen[next] = true
				open.append(next)
	_check(seen.size() > 15000 and seen.size() < 60000, "%d m2 can be walked, and it is closed in" % seen.size())
	var reach := func(at: Vector3, distance: float) -> bool:
		for dz in range(-ceili(distance), ceili(distance) + 1):
			for dx in range(-ceili(distance), ceili(distance) + 1):
				if Vector2(dx, dz).length() <= distance and seen.has(Vector2i(roundi(at.x) + dx, roundi(at.z) + dz)):
					return true
		return false
	for landmark: Dictionary in data.landmarks:
		_check(reach.call(Vector3(landmark["pos"][0], 0.0, landmark["pos"][1]), 3.0), "%s can be walked to" % landmark["name"])
	for thing: Node3D in floor_map.extra_interactables:
		_check(reach.call(thing.interact_point if thing.interact_point != Vector3.ZERO else thing.position, thing.reach - 0.3), "%s at %s can be used" % [thing.get_prompt(), thing.position])
	_check(floor_map.chests.size() >= 9, "%d chests" % floor_map.chests.size())
	for chest: Node3D in floor_map.chests:
		_check(chest.get_child_count() > 1, "the chest at %s can be seen" % chest.position)
	for enemy: Node3D in floor_map.enemies:
		_check(reach.call(enemy.position, 1.5), "%s stands on open ground" % enemy.name)
	for zone in range(floor_map.rooms.size()):
		_check(floor_map.hops_between(Vector3(0.0, 0.0, 60.0), floor_map.get_room_center(zone)) >= 0, "enemies know the way to valley %d" % zone)

	var spot: Dictionary = data.get_landmark_def("shelfs_edge")
	player.make_untouchable(60.0)
	player.place_at(Vector3(spot["pos"][0], 0.08, spot["pos"][1]), Vector3.BACK)
	await _seconds(0.6)
	_check(state.found_landmarks.has("shelfs_edge"), "standing at a landmark finds it")
	_check(state.explored_zones.has("shelfs_edge"), "and the valley is on the map")
	_check(floor_map.enemies.filter(func(enemy: Node3D) -> bool: return enemy.process_mode != Node.PROCESS_MODE_DISABLED).size() < 12, "far enemies sleep")
	main._walk_back()
	await _seconds(1.5)
	_check(player.global_position.distance_to(Vector3(0.0, 0.0, 60.0)) < 2.0 and not player.locked, "a waystone leads back to the trailhead")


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

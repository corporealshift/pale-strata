extends Node3D
## Runs Pale Strata: owns the Start Menu, Chalkhead Camp (floor 0), procedural Stratum I
## descent (floors 1+), darker subterranean lighting, player, camera, HUD, saves, and loot.
## Dev arguments (after --): --floor=N, --seed=N, --skip-menu, --visual-inspect=DIR.

const FADE_SECONDS: float = 0.28
const CAM_BASE_OFFSET := Vector3(11.5, 16.5, 14.5)
const STARTER_TABLETS: Dictionary = {
	"fissure_snare": Vector3(-2.6, 0.0, 1.8),
	"fault_line": Vector3(1.6, 0.0, -2.6),
}

var _player: Player3D
var _camera: Camera3D
var _camera_pivot: Node3D
var _world_env: WorldEnvironment
var _sky_mat: ProceduralSkyMaterial
var _dir_light: DirectionalLight3D
var _vista_mesh: MeshInstance3D
var _vista_mat: StandardMaterial3D
var _shake_amount: float = 0.0
var _cam_yaw: float = 0.0
var _cam_target_yaw: float = 0.0
var _cam_orbit_dir: float = 0.0
var _rmb_orbiting: bool = false
var _inspect_mode: bool = false
var _in_title_menu: bool = false
var _title_orbit: float = 0.0
var _rumor_idx: int = 0

var _hud: MobileHUD
var _start_menu: StartMenu
var _fx: CombatFX
var _loot: GroundLoot
var _floor: StratumFloor
var _run_seed: int = 0
var _changing_floor: bool = false


func _ready() -> void:
	_build_environment()

	_player = Player3D.new()
	_player.name = "Player3D"
	add_child(_player)

	# Isometric 3/4 camera rig looking from the south-east toward the north-west
	_camera_pivot = Node3D.new()
	add_child(_camera_pivot)
	_camera = Camera3D.new()
	_camera.fov = 26.0
	_camera.near = 0.5
	_camera.far = 240.0
	_camera.position = Vector3(11.5, 16.5, 14.5)
	_camera_pivot.add_child(_camera)
	_camera.look_at(_camera_pivot.position + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	_camera.current = true
	_spawn_dust_particles()
	_build_exterior_vista_backdrop()

	var cam_basis := _camera.global_transform.basis
	_player.set_camera_basis(cam_basis.x, -cam_basis.z)
	_player.screen_shake_requested.connect(_add_shake)

	_fx = CombatFX.new()
	_fx.name = "CombatFX"
	add_child(_fx)
	_player.hit_landed.connect(_fx.show_damage)
	_player.hurt.connect(_fx.show_hurt)
	_player.hitstop_requested.connect(_fx.hitstop)
	_player.died.connect(_on_player_died)

	_hud = MobileHUD.new()
	_hud.name = "MobileHUD"
	add_child(_hud)
	_hud.setup(_player)
	_hud.interact_requested.connect(_on_interact_requested)
	_hud.travel_requested.connect(func(floor_number: int) -> void: _change_floor(floor_number, floor_number > 0))
	_hud.title_menu_requested.connect(_open_title_menu)
	_hud.camera_orbit_changed.connect(func(dir: float) -> void: _cam_orbit_dir = dir)
	_hud.camera_step_requested.connect(func(deg: float) -> void: _cam_target_yaw += deg_to_rad(deg))
	_hud.camera_reset_requested.connect(func() -> void: _cam_target_yaw = 0.0)

	_start_menu = StartMenu.new()
	_start_menu.name = "StartMenu"
	_start_menu.continue_requested.connect(_on_continue_save)
	_start_menu.new_delve_requested.connect(_on_new_delve)
	add_child(_start_menu)

	GameState.codex.lore_unlocked.connect(func(entry: Dictionary) -> void:
		if not _in_title_menu:
			_hud.show_toast("Codex  ·  %s" % entry["title"], UiKit.GOLD, MobileHUD.ToastPriority.PICKUP)
	)

	# Added after the HUD so it sees taps first and can keep them from the joystick
	_loot = GroundLoot.new()
	_loot.name = "GroundLoot"
	_loot.player = _player
	_loot.is_touch_blocked = _hud.blocks_touch
	_loot.message.connect(_hud.show_toast.bind(MobileHUD.ToastPriority.PICKUP))
	add_child(_loot)

	_run_seed = int(_get_arg("--seed", str(randi())))
	GameState.run_seed = _run_seed

	var has_inspect := _has_arg_prefix("--visual-inspect=")
	var has_smoke := _has_flag("--smoke-floors")
	var skip_menu := _has_flag("--skip-menu") or has_inspect or has_smoke or _has_arg_prefix("--floor=")
	if skip_menu:
		var start_floor := int(_get_arg("--floor", "1"))
		_load_floor(clampi(start_floor, -2, 20), false)
		_start_menu.close()
		_hud.visible = true
		_player.locked = false
	else:
		# Live 3D Chalkhead Settlement (Frontier Town) backdrop behind the Start Menu!
		_load_floor(-2, false)
		_open_title_menu()

	if has_smoke:
		_run_smoke_floors()
	elif has_inspect:
		_check_visual_inspect_arg()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if not _in_title_menu and not _inspect_mode:
			SaveManager.auto_save()


func _get_arg(arg_name: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(arg_name + "="):
			return arg.substr(arg_name.length() + 1)
	return fallback


func _has_arg_prefix(prefix: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return true
	return false


func _has_flag(flag: String) -> bool:
	return OS.get_cmdline_user_args().has(flag)


# --- Start Menu & Save/Load Flow ------------------------------------------------------

func _open_title_menu() -> void:
	_in_title_menu = true
	_player.locked = true
	_hud.visible = false
	_start_menu.open()


func _on_continue_save(slot: int) -> void:
	if not SaveManager.load_slot(slot):
		return
	_run_seed = GameState.run_seed
	_in_title_menu = false
	_start_menu.close()
	_hud.visible = true
	_reset_gameplay_camera()
	# Always resume at Chalkhead Settlement (Town); walk north to the Pale Shelf or fast-travel at the Guild Waystone!
	_load_floor(-2, false)
	_player.locked = false
	var ck_note := " · Use the Guild Waystone to fast travel" if not GameState.attuned_floors.is_empty() else " · Walk north onto The Pale Shelf"
	_hud.show_toast("Loaded Slot %d · Chalkhead Town%s" % [slot, ck_note], Color(0.86, 0.90, 0.96), MobileHUD.ToastPriority.LEVEL)


func _on_new_delve(slot: int, start_at_town: bool, class_id: String = "delver") -> void:
	GameState.active_save_slot = slot
	GameState.init_character(class_id)
	_run_seed = randi()
	GameState.run_seed = _run_seed
	var target_floor := -2 if start_at_town else 1
	GameState.current_floor = target_floor
	SaveManager.save_slot(slot)
	_in_title_menu = false
	_start_menu.close()
	_hud.visible = true
	_reset_gameplay_camera()
	_load_floor(target_floor, false)
	_player.locked = false
	_hud.show_toast("Chalkhead Settlement · The town wells are calcifying — head north onto The Pale Shelf!", Color(0.95, 0.86, 0.62), MobileHUD.ToastPriority.LEVEL)


func _reset_gameplay_camera() -> void:
	_cam_yaw = 0.0
	_cam_target_yaw = 0.0
	_cam_orbit_dir = 0.0
	_apply_camera_orbit()


func _apply_camera_orbit() -> void:
	_camera.position = CAM_BASE_OFFSET.rotated(Vector3.UP, _cam_yaw)
	_camera.look_at(_camera_pivot.global_position + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	var cam_basis := _camera.global_transform.basis
	_player.set_camera_basis(cam_basis.x, -cam_basis.z)


func _unhandled_input(event: InputEvent) -> void:
	if _in_title_menu or _inspect_mode:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_orbiting = mb.pressed
	elif event is InputEventMouseMotion and _rmb_orbiting:
		var mm := event as InputEventMouseMotion
		_cam_target_yaw -= mm.relative.x * 0.0085
		_cam_yaw = _cam_target_yaw
		_apply_camera_orbit()


# --- Floors & Chalkhead Camp ----------------------------------------------------------

func _load_floor(floor_number: int, at_anchor: bool) -> void:
	if _floor != null:
		remove_child(_floor)
		_floor.queue_free()
	_hud.hide_boss()
	_hud.set_interaction("")
	_apply_lighting_for_floor(floor_number)
	AudioManager.set_environment(floor_number)

	if floor_number == -2:
		_floor = TownBuilder.build()
		add_child(_floor)
		_player.set_enemies([])
		_loot.enter_floor(_floor)
		GameState.rest()
		_player.place_at(Vector3(0.0, 0.08, 8.6), Vector3.FORWARD)
	elif floor_number == -1:
		_floor = OverworldBuilder.build(_run_seed, _player)
		add_child(_floor)
		for enemy in _floor.enemies:
			enemy.connect("killed", _on_enemy_killed)
		_player.set_enemies(_floor.enemies)
		_loot.enter_floor(_floor)
		_player.place_at(Vector3(0.0, 0.08, 60.0), Vector3.FORWARD)
	elif floor_number == 0:
		_floor = CampBuilder.build()
		add_child(_floor)
		_player.set_enemies([])
		_loot.enter_floor(_floor)
		GameState.rest()
		_player.place_at(Vector3(0.0, 0.08, 4.2), Vector3.FORWARD)
	else:
		_floor = StratumGenerator.generate(floor_number, _run_seed)
		add_child(_floor)
		RuinSecret3D.populate_floor(_floor, GameState.delve, _run_seed)
		FloorPopulation.populate(_floor, _run_seed, _player)
		for enemy in _floor.enemies:
			enemy.connect("killed", _on_enemy_killed)
		if _floor.guardian != null:
			_connect_guardian(_floor.guardian)
		_player.set_enemies(_floor.enemies)
		_loot.enter_floor(_floor)

		var is_f1_survey := (floor_number == 1 and not GameState.delve.is_scouted(GameState.delve.current_ruin_id))
		_floor.anchor.set_attuned(
			GameState.attuned_floors.has(floor_number) and not is_f1_survey
		)
		if is_f1_survey:
			var found_n := GameState.delve.get_secrets(GameState.delve.current_ruin_id).size()
			_floor.anchor.set_survey_state(true, found_n, 1)
			if _floor.descent != null:
				_floor.descent.set_survey_sealed(true)
		if at_anchor and _floor.anchor != null:
			_player.place_at(_get_anchor_spawn(), Vector3.BACK)
		else:
			var start := _floor.get_start_position()
			_player.place_at(start, _floor.steer_dir(start, _floor.get_room_center(1)))
		if floor_number == 1:
			for skill_id: String in STARTER_TABLETS:
				if not GameState.is_skill_unlocked(skill_id):
					_loot.spawn_tablet(skill_id, STARTER_TABLETS[skill_id])

	_camera_pivot.position = _player.position
	GameState.enter_floor(floor_number)
	_hud.set_floor_map(_floor)


func _change_floor(floor_number: int, at_anchor: bool) -> void:
	if _changing_floor or not _player.is_alive():
		return
	_changing_floor = true
	_player.locked = true
	AudioManager.play_sfx("skill_guard", 0.05, -6.0)
	await _hud.fade_to(1.0, FADE_SECONDS)
	_load_floor(floor_number, at_anchor)
	if not _in_title_menu and not _inspect_mode:
		SaveManager.auto_save()
	await get_tree().physics_frame
	await get_tree().process_frame
	_player.locked = false
	if floor_number == 1 and not GameState.delve.is_scouted(GameState.delve.current_ruin_id):
		_hud.show_toast("Floor 1 Survey · Inspect a glowing Relic & activate the Survey Anchor to deploy Camp!", Color(0.46, 0.92, 1.0), MobileHUD.ToastPriority.LEVEL)
	else:
		_hud.show_toast(GameState.current_stratum_name, Color(0.84, 0.90, 0.96), MobileHUD.ToastPriority.LEVEL)
	await _hud.fade_to(0.0, FADE_SECONDS)
	_changing_floor = false


func _get_anchor_spawn() -> Vector3:
	return _floor.anchor.position + Vector3(0.0, 0.08, 2.0)


func _on_interact_requested() -> void:
	if _changing_floor or not _player.is_alive() or _in_title_menu:
		return
	var target := _floor.get_interactable(_player.global_position)
	if target == null:
		return
	if target == _floor.descent:
		if _floor.descent.is_stratum_end:
			AudioManager.play_sfx("level_up", 0.02, -3.0)
			_hud.show_stratum_victory(func() -> void:
				_change_floor(0, false)
			)
		else:
			_change_floor(_floor.descent.next_floor, false)
	elif target == _floor.anchor:
		_use_anchor()
	elif target is Shrine3D:
		var res := (target as Shrine3D).activate(self, _loot)
		if not res.is_empty():
			_hud.show_toast(String(res["text"]), res["color"], MobileHUD.ToastPriority.LEVEL)
			SaveManager.auto_save()
	elif target is TreasureChest3D:
		var res := (target as TreasureChest3D).open_chest(self, _loot)
		if not res.is_empty():
			_hud.show_toast(String(res["text"]), res["color"], MobileHUD.ToastPriority.PICKUP)
			SaveManager.auto_save()
	elif target is RuinSecret3D:
		var res := (target as RuinSecret3D).inspect(self)
		if not res.is_empty():
			var toast_text := String(res["text"])
			if _floor.floor_number == 1 and _floor.anchor != null and _floor.anchor.survey_mode:
				var found_n := GameState.delve.get_secrets(GameState.delve.current_ruin_id).size()
				_floor.anchor.set_survey_state(true, found_n, 1)
				if found_n == 1:
					toast_text += "  ·  Survey Beacon Ready at Anchor!"
			_hud.show_toast(toast_text, res["color"], MobileHUD.ToastPriority.LEVEL)
			SaveManager.auto_save()
	elif target is CampStation3D:
		_use_camp_station(target as CampStation3D)


func _use_camp_station(station: CampStation3D) -> void:
	match station.station_id:
		"to_overworld":
			_change_floor(-1, false)
		"to_town":
			_change_floor(-2, false)
		"ruin_chalk_foundations", "ruin_cistern":
			var rid := DelveTracker.ruin_for_station(station.station_id)
			if not rid.is_empty():
				GameState.delve.current_ruin_id = rid
				GameState.delve.discover_ruin(rid)
			if GameState.delve.is_scouted(rid) or (rid == "chalk_foundations" and not GameState.attuned_floors.is_empty()):
				_change_floor(0, false)
			else:
				_hud.show_toast("Scouting Floor 1 — Find secrets & attune the Anchor to deploy the Guild Camp!", Color(0.48, 0.92, 1.0), MobileHUD.ToastPriority.LEVEL)
				_change_floor(1, false)
		"town_well":
			AudioManager.play_sfx("skill_cast_crystal", 0.04, -5.0)
			_hud.show_toast("The town well is choked with humming chalk-quartz. The cisterns below have failed.", Color(0.46, 0.90, 1.0), MobileHUD.ToastPriority.LEVEL)
		"survey_board":
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			_hud.open_survey_board()
		"expedition_lead":
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			_hud.open_guild_crew()
		"camp_descent":
			if GameState.current_floor == -2 or GameState.attuned_floors.size() > 0:
				_hud.open_anchor_panel()
			else:
				_change_floor(1, false)
		"enchanter":
			_hud.open_modal(CharacterModal.Tab.ENCHANT)
		"crucible":
			_hud.open_modal(CharacterModal.Tab.CRUCIBLE)
		"stash":
			_hud.open_modal(CharacterModal.Tab.STASH)
		"weapon_rack":
			if GameState.inventory.equipped.has("weapon"):
				_hud.show_toast("You already hold a weapon · Spare arms are for fallen Delvers", Color(0.86, 0.82, 0.72), MobileHUD.ToastPriority.PICKUP)
			else:
				var spare := ItemGenerator.make_starter_weapon(GameState.active_class_id)
				if not spare.is_empty() and GameState.inventory.add(spare):
					GameState.inventory.equip(int(spare["uid"]))
					SaveManager.auto_save()
					AudioManager.play_sfx("skill_guard", 0.06, -5.0)
					_hud.show_toast("Equipped %s from the Guild Rack" % spare["name"], Color(0.95, 0.84, 0.56), MobileHUD.ToastPriority.PICKUP)
		"innkeeper":
			GameState.rest()
			SaveManager.auto_save()
			var inn_said := DataLoader.get_dialogue("bram", GameState.delve.get_current_act()["id"], "town")
			var inn_line := "Rested at The Sunken Flask. Flasks refilled!" if inn_said.is_empty() else "Innkeeper: \"%s\" (Rested & flasks refilled!)" % inn_said
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			_hud.show_toast(inn_line, Color(1.0, 0.80, 0.44), MobileHUD.ToastPriority.LEVEL)
		"archivist":
			GameState.rest()
			SaveManager.auto_save()
			var zone := "town" if GameState.current_floor == -2 else "camp"
			var said := DataLoader.get_dialogue("orin", GameState.delve.get_current_act()["id"], zone)
			var line := "Rested & restored." if said.is_empty() else "Orin: \"%s\"" % said
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			_hud.show_toast(line, Color(0.95, 0.86, 0.60), MobileHUD.ToastPriority.LEVEL)


func _use_anchor() -> void:
	GameState.rest()
	if _floor.anchor.attuned:
		SaveManager.auto_save()
		_hud.open_anchor_panel()
		return
	if _floor.floor_number == 1 and _floor.anchor.survey_mode:
		var found_n := GameState.delve.get_secrets(GameState.delve.current_ruin_id).size()
		_floor.anchor.set_survey_state(true, found_n, 1)
		if found_n < _floor.anchor.survey_secrets_needed:
			AudioManager.play_sfx("skill_cast_crystal", 0.04, -5.0)
			CombatVFX3D.spawn_self_pulse(self, _floor.anchor.position, 5.2, StratumAnchor3D.SURVEY_WAIT_COLOR)
			_hud.show_toast(
				"Survey incomplete · Inspect at least 1 glowing Floor 1 Relic (marked in cyan on minimap) first!",
				StratumAnchor3D.SURVEY_WAIT_COLOR,
				MobileHUD.ToastPriority.LEVEL
			)
			return
		_complete_floor1_survey()
		return
	GameState.attune_floor(_floor.floor_number)
	_floor.anchor.set_attuned(true)
	SaveManager.auto_save()
	AudioManager.play_sfx("level_up", 0.02, -4.0)
	CombatVFX3D.spawn_self_pulse(self, _floor.anchor.position, 4.0, StratumAnchor3D.ATTUNED_COLOR)
	_hud.show_toast(
		"Checkpoint attuned & saved  ·  Fast-travel here anytime from Camp", StratumAnchor3D.ATTUNED_COLOR, MobileHUD.ToastPriority.LEVEL
	)


func _complete_floor1_survey() -> void:
	if _changing_floor:
		return
	_changing_floor = true
	_player.locked = true
	GameState.attune_floor(1)
	_floor.anchor.set_attuned(true)
	if _floor.descent != null:
		_floor.descent.unseal()
	GameState.delve.record_scout_complete()
	SaveManager.auto_save()

	AudioManager.play_sfx("level_up", 0.02, -2.5)
	AudioManager.play_sfx("skill_cast_crystal", 0.03, -4.0)
	_add_shake(0.22)
	CombatVFX3D.spawn_self_pulse(self, _floor.anchor.position, 5.5, StratumAnchor3D.ATTUNED_COLOR)
	CombatVFX3D.spawn_self_pulse(self, _floor.anchor.position + Vector3(0.0, 0.5, 0.0), 4.0, Color(0.42, 0.94, 1.0))

	var ruin_name := String(DelveTracker.get_ruin_def(GameState.delve.current_ruin_id).get("name", "the ruin"))
	var spec_n := GameState.delve.get_specialists().size()
	_hud.show_toast(
		"%s Survey Complete! Guild Camp deployed (%d specialist%s) · Returning to Camp..." % [
			ruin_name, spec_n, "" if spec_n == 1 else "s"
		],
		StratumAnchor3D.ATTUNED_COLOR,
		MobileHUD.ToastPriority.LEVEL
	)
	await get_tree().create_timer(1.25).timeout
	await _hud.fade_to(1.0, FADE_SECONDS)
	_load_floor(0, false)
	if not _in_title_menu and not _inspect_mode:
		SaveManager.auto_save()
	await get_tree().physics_frame
	await get_tree().process_frame
	_player.locked = false
	_hud.show_toast("Delve Camp Established · Speak with your Guild Crew & take on Delve Tasks!", Color(1.0, 0.86, 0.50), MobileHUD.ToastPriority.LEVEL)
	await _hud.fade_to(0.0, FADE_SECONDS)
	_changing_floor = false


## Death penalty: lose all equipped gear & carried backpack, then wake back in Chalkhead Town.
func _on_player_died() -> void:
	if _changing_floor or _inspect_mode:
		return
	_changing_floor = true
	_player.locked = true
	await _hud.fade_to(1.0, FADE_SECONDS * 1.4)
	var lost := GameState.on_player_died()
	_load_floor(-2, false)
	_player.revive_at(Vector3(0.0, 0.08, 6.2), Vector3.FORWARD)
	SaveManager.auto_save()
	await get_tree().physics_frame
	await get_tree().process_frame
	_player.locked = false
	var msg := "Awoke in Chalkhead Town · Lost %d carried item%s (Town Stash safe)" % [lost, "" if lost == 1 else "s"]
	_hud.show_toast(msg, Color(0.96, 0.48, 0.42), MobileHUD.ToastPriority.LEVEL)
	await _hud.fade_to(0.0, FADE_SECONDS * 1.4)
	_changing_floor = false


func _on_enemy_killed(enemy: Node3D) -> void:
	_loot.on_enemy_killed(enemy)
	if _floor != null:
		GameState.delve.record_kill(DelveTracker.kind_of(enemy), _floor.floor_number)


func _connect_guardian(guardian: StratumGuardian3D) -> void:
	guardian.shake_requested.connect(_add_shake)
	guardian.health_changed.connect(func(ratio: float) -> void:
		_hud.show_boss(StratumGuardian3D.DISPLAY_NAME, ratio)
	)
	guardian.engaged_changed.connect(func(engaged: bool) -> void:
		_floor.descent.set_label_visible(not engaged)
		if not engaged:
			_hud.hide_boss()
	)
	guardian.killed.connect(func(_enemy: Node3D) -> void:
		_floor.descent.unseal()
		var ruin := DelveTracker.get_ruin_def(GameState.delve.current_ruin_id)
		if ruin["kind"] == "main" and _floor.floor_number == 4:
			GameState.stratum_1_cleared = true
		if _floor.descent.is_stratum_end:
			SaveManager.auto_save()
			CombatVFX3D.spawn_self_pulse(self, _floor.descent.position, 6.5, Color(1.0, 0.84, 0.38))
			_hud.show_toast(
				"%s CLEARED! Claim your hoard & step into the Golden Ascent" % String(ruin["name"]).to_upper(), Color(1.0, 0.86, 0.44), MobileHUD.ToastPriority.LEVEL
			)
		else:
			SaveManager.auto_save()
			_hud.show_toast(
				"The Guardian falls  ·  The descent is open", Color(0.62, 0.93, 1.0), MobileHUD.ToastPriority.LEVEL
			)
	)


func _add_shake(strength: float) -> void:
	_shake_amount = maxf(_shake_amount, strength)


# --- Visual Inspection Harness --------------------------------------------------------

func _check_visual_inspect_arg() -> void:
	var out_dir := ""
	var shot_idx := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--visual-inspect="):
			out_dir = arg.substr("--visual-inspect=".length())
		elif arg.begins_with("--shot="):
			shot_idx = int(arg.substr("--shot=".length()))
	if not out_dir.is_empty():
		_run_visual_inspect(out_dir, shot_idx)


func _run_visual_inspect(out_dir: String, only_shot: int = -1) -> void:
	_inspect_mode = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(out_dir)

	# Give the test character sample items & gold/shards so UI modals & Crucible showcase real data!
	GameState.gold = 185
	GameState.inventory.shards = 18
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	GameState.unspent_stat_points = 3
	GameState.unspent_perk_points = 1

	# Visual QA verifying Sera anvil strike contact, Walk knee bend, default-camera Tavern & Apothecary + HUD camera buttons!
	var shots: Array[Dictionary] = [
		{
			"name": "01_sera_anvil_strike.png", "floor": -2, "mode": "qa_sera_hit",
			"cam": Vector3(5.2, 3.8, 4.2), "look": Vector3(-0.3, 1.05, 0.0),
		},
		{
			"name": "02_walk_knee_bend_side.png", "floor": -2, "mode": "qa_walk_knee",
			"cam": Vector3(4.8, 2.2, 1.4), "look": Vector3(0.0, 0.88, 0.0),
		},
		{
			"name": "03_tavern_default_camera.png", "floor": -2, "mode": "qa_tavern_def",
			"cam": CAM_BASE_OFFSET, "look": Vector3(0.0, 0.9, 0.0),
		},
		{
			"name": "04_apothecary_default_camera.png", "floor": -2, "mode": "qa_apoth_def",
			"cam": CAM_BASE_OFFSET, "look": Vector3(0.0, 0.9, 0.0),
		},
	]

	for idx in range(shots.size()):
		if only_shot >= 0 and idx != only_shot:
			continue
		var s := shots[idx]
		_hud._modal.close()
		_start_menu.close()
		_in_title_menu = false
		_load_floor(int(s["floor"]), false)
		_player.set_physics_process(false)
		for e in _floor.enemies:
			if is_instance_valid(e):
				e.set_physics_process(false)

		if s.has("class_id"):
			GameState.init_character(String(s["class_id"]))
		if s.has("equip"):
			GameState.inventory.clear()
			var item_rar := String(s.get("rarity", "rare"))
			var base_seed := int(s.get("vseed", 1001))
			var tag := String(s.get("tag", "quake"))
			var slot_idx := 0
			for base_id: String in s.get("equip", []):
				var bdef: Dictionary = DataLoader.item_bases_by_id.get(base_id, {})
				if bdef.is_empty():
					continue
				var mods: Array = bdef.get("modifiers", []).duplicate(true)
				mods.append({"key": "damage_pct", "skill_tag": tag, "value": 0.25, "source": "affix"})
				var fake_item := {
					"base_id": base_id,
					"name": String(bdef["name"]),
					"slot": String(bdef["slot"]),
					"rarity": item_rar,
					"item_level": 7,
					"visual_seed": base_seed + slot_idx * 37,
					"modifiers": mods,
				}
				slot_idx += 1
				GameState.inventory.add(fake_item)
				GameState.inventory.equip(int(fake_item["uid"]))

		_hud.visible = true
		var mode := String(s["mode"])
		if mode == "qa_sera_hit":
			_player.place_at(Vector3(-8.0, 0.0, 8.0), Vector3(0.0, 0.0, -1.0))
			_camera_pivot.position = Vector3(-15.35, 0.0, 2.25)
			for ch in _floor.get_children():
				if ch is TownNpc3D and ch.position.distance_to(Vector3(-15.75, 0.0, 2.25)) < 1.5:
					ch.set_process(false)
					ch.set_anim_for_inspect("Smith", 0.54)
		elif mode == "qa_walk_knee":
			_player.place_at(Vector3(-25.0, 0.0, -25.0), Vector3(0.0, 0.0, 1.0))
			var tp := Vector3(2.8, 0.0, 13.5)
			_camera_pivot.position = tp
			for ch in _floor.get_children():
				if ch is TownNpc3D and ch.position.distance_to(tp) < 1.8:
					ch.set_process(false)
					ch.rotation_degrees.y = 0.0
					ch.set_anim_for_inspect("Walk", 0.30)
		elif mode == "qa_tavern_def":
			_player.place_at(Vector3(-11.2, 0.0, 14.6), Vector3(-1.0, 0.0, 0.0))
			_camera_pivot.position = Vector3(-14.6, 0.0, 14.6)
		elif mode == "qa_apoth_def":
			_player.place_at(Vector3(11.4, 0.0, 16.6), Vector3(0.0, 0.0, -1.0))
			_camera_pivot.position = Vector3(11.4, 0.0, 13.6)
		elif mode == "ow_bridge_wide":
			_player.place_at(Vector3(5.74, 0.72, 2.34), Vector3(-0.4, 0.0, -0.9).normalized())
			_camera_pivot.position = Vector3(8.5, 0.0, 0.5)
		elif mode == "ow_bridge_close":
			_player.place_at(Vector3(5.74, 0.72, 2.34), Vector3(-0.4, 0.0, -0.9).normalized())
			_camera_pivot.position = Vector3(5.74, 0.0, 2.34)
		elif mode == "ow_waterfall":
			_player.place_at(Vector3(12.5, 0.08, -2.5), Vector3(0.8, 0.0, -0.6).normalized())
			_camera_pivot.position = Vector3(17.5, 0.0, -6.5)
		elif mode == "gear_ui":
			for bid: String in ["runed_waraxe", "tuning_stave", "verdigris_diving_helm", "dredger_harness", "crystal_gauntlets", "dredger_greaves", "quartz_pendant", "first_builder_seal", "monolith_hammer", "ossuary_crown"]:
				var bdef: Dictionary = DataLoader.item_bases_by_id.get(bid, {})
				if not bdef.is_empty():
					var it := {"base_id": bid, "name": String(bdef["name"]), "slot": String(bdef["slot"]), "rarity": "unique" if bid.contains("dredger") or bid.contains("first") else "rare", "item_level": 6, "modifiers": bdef.get("modifiers", []).duplicate(true)}
					GameState.inventory.add(it)
					if it["slot"] != "weapon":
						GameState.inventory.equip(int(it["uid"]))
			_hud.open_modal(CharacterModal.Tab.GEAR)
		elif mode == "skills_ui":
			GameState.unlock_skill("seismic_slam")
			GameState.unlock_skill("resonance_nova")
			GameState.unlock_skill("volley_shot")
			_hud.open_modal(CharacterModal.Tab.LOADOUT)
		_camera.position = s["cam"]
		_camera.look_at(_camera_pivot.global_position + s["look"], Vector3.UP)

		await get_tree().create_timer(0.18, true).timeout
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := out_dir.path_join(String(s["name"]))
		img.save_png(path)
		print("VISUAL_INSPECT_SAVED: ", path)
	get_tree().quit()


func _run_smoke_floors() -> void:
	_inspect_mode = true
	await get_tree().process_frame
	var errs := 0
	for fnum: int in [-2, -1, 0, 1, 2, 4, 5, 8]:
		_load_floor(fnum, false)
		if _floor == null or _floor.rooms.is_empty():
			push_error("SMOKE_FAIL: floor %d failed to build" % fnum)
			errs += 1
		else:
			print("SMOKE_OK floor=%d rooms=%d enemies=%d interactables=%d" % [
				fnum, _floor.rooms.size(), _floor.enemies.size(), _floor.extra_interactables.size()
			])
	# Verify procedural 3D weapon & armor assembly across every base archetype
	var eq_count := 0
	for base_id: String in [
		"survey_pick", "breach_maul", "monolith_hammer", "tuning_stave",
		"fissure_glaive", "runed_waraxe", "harpoon_bow",
		"verdigris_diving_helm", "dredger_harness", "crystal_gauntlets", "dredger_greaves",
	]:
		var bdef: Dictionary = DataLoader.item_bases_by_id.get(base_id, {})
		if bdef.is_empty():
			continue
		var fake := {
			"base_id": base_id, "name": String(bdef["name"]), "slot": String(bdef["slot"]),
			"rarity": "unique", "item_level": 7, "visual_seed": 700 + eq_count * 19,
			"modifiers": [{"key": "damage_pct", "skill_tag": "harmonic", "value": 0.25}],
		}
		GameState.inventory.clear()
		GameState.inventory.add(fake)
		GameState.inventory.equip(int(fake["uid"]))
		eq_count += 1
	print("SMOKE_OK procedural_gear=%d" % eq_count)
	for wav in ["ambience_stratum2", "crucible_transmute", "colossus_slam", "acolyte_chant", "arbalest_snap"]:
		if not ResourceLoader.exists("res://assets/audio/%s.wav" % wav):
			push_error("SMOKE_FAIL missing audio: %s" % wav)
			errs += 1
	print("SMOKE_DONE errors=%d" % errs)
	get_tree().quit(errs)


func _process(delta: float) -> void:
	if _in_title_menu and not _inspect_mode:
		_title_orbit += delta * 0.14
		var r := 18.5
		_camera_pivot.position = Vector3(0.0, 0.6, -0.5)
		_camera.position = Vector3(cos(_title_orbit) * r, 13.5, sin(_title_orbit) * r)
		_camera.look_at(_camera_pivot.global_position, Vector3.UP)
		return

	if not _changing_floor and _floor != null:
		var target := _floor.get_interactable(_player.global_position) if _player.is_alive() else null
		_hud.set_interaction(target.get_prompt() if target != null else "")

	if not _inspect_mode and is_instance_valid(_player) and is_instance_valid(_camera_pivot):
		var desired := _player.global_position
		_camera_pivot.position = _camera_pivot.position.lerp(desired, minf(1.0, delta * 7.5))
		if _shake_amount > 0.005:
			_shake_amount = maxf(0.0, _shake_amount - delta * 1.8)
			_camera_pivot.position += Vector3(
				randf_range(-_shake_amount, _shake_amount),
				randf_range(-_shake_amount * 0.5, _shake_amount * 0.5),
				randf_range(-_shake_amount, _shake_amount)
			)
		# Smooth 360° camera rotation (HUD hold/tap buttons, [ / ], or right-mouse drag)
		if absf(_cam_orbit_dir) > 0.01:
			_cam_target_yaw += _cam_orbit_dir * delta * 1.85
		if absf(_cam_yaw - _cam_target_yaw) > 0.001:
			_cam_yaw = lerpf(_cam_yaw, _cam_target_yaw, minf(1.0, delta * 9.0))
			_apply_camera_orbit()


# --- Atmospheric Lighting (Deep Dark Dungeons vs Twilight Surface Camp) ---------------

func _build_environment() -> void:
	var env := Environment.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color(0.03, 0.05, 0.09)
	_sky_mat.sky_horizon_color = Color(0.11, 0.17, 0.24)
	_sky_mat.ground_bottom_color = Color(0.015, 0.025, 0.045)
	_sky_mat.ground_horizon_color = Color(0.06, 0.10, 0.16)
	_sky_mat.sky_curve = 0.26
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.12, 0.17, 0.25)
	env.ambient_light_energy = 0.16

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.02

	env.glow_enabled = true
	env.glow_intensity = 0.62
	env.glow_bloom = 0.22
	env.glow_hdr_threshold = 1.02

	env.fog_enabled = true
	env.fog_light_color = Color(0.04, 0.06, 0.10)
	env.fog_density = 0.020
	env.fog_height = -1.6
	env.fog_height_density = 0.42

	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	add_child(_world_env)

	_dir_light = DirectionalLight3D.new()
	_dir_light.light_color = Color(0.56, 0.72, 0.94)
	_dir_light.light_energy = 0.18
	_dir_light.shadow_enabled = true
	_dir_light.shadow_bias = 0.04
	_dir_light.shadow_normal_bias = 2.0
	_dir_light.directional_shadow_max_distance = 58.0
	_dir_light.rotation_degrees = Vector3(-48.0, -34.0, 0.0)
	add_child(_dir_light)


func _apply_lighting_for_floor(floor_number: int) -> void:
	if _world_env == null or _dir_light == null:
		return
	var env := _world_env.environment
	if floor_number == -1:
		# The Pale Shelf Overworld: crisp golden late-afternoon Colorado-meets-Greece mountain sunlight!
		_sky_mat.sky_top_color = Color(0.22, 0.42, 0.66)
		_sky_mat.sky_horizon_color = Color(0.72, 0.76, 0.80)
		_sky_mat.ground_horizon_color = Color(0.46, 0.42, 0.34)
		env.ambient_light_color = Color(0.50, 0.54, 0.58)
		env.ambient_light_energy = 0.38
		env.tonemap_exposure = 0.94
		env.fog_light_color = Color(0.66, 0.64, 0.56)
		env.fog_density = 0.0034
		_dir_light.light_color = Color(1.0, 0.88, 0.70)
		_dir_light.light_energy = 0.82
		if _vista_mesh != null:
			_vista_mesh.visible = false
	elif floor_number == -2:
		# Frontier Town: warm golden-slate plateau daylight!
		_sky_mat.sky_top_color = Color(0.18, 0.30, 0.46)
		_sky_mat.sky_horizon_color = Color(0.52, 0.58, 0.64)
		_sky_mat.ground_horizon_color = Color(0.30, 0.34, 0.38)
		env.ambient_light_color = Color(0.42, 0.46, 0.52)
		env.ambient_light_energy = 0.62
		env.tonemap_exposure = 1.08
		env.fog_light_color = Color(0.38, 0.42, 0.44)
		env.fog_density = 0.005
		_dir_light.light_color = Color(0.96, 0.88, 0.76)
		_dir_light.light_energy = 0.88
		if _vista_mesh != null:
			_vista_mesh.visible = false
	elif floor_number == 0:
		# Chalkhead Delve Camp: open-air twilight cliffside outpost lit by campfire & pale dusk sky
		_sky_mat.sky_top_color = Color(0.08, 0.13, 0.22)
		_sky_mat.sky_horizon_color = Color(0.24, 0.34, 0.46)
		_sky_mat.ground_horizon_color = Color(0.14, 0.21, 0.30)
		env.ambient_light_energy = 0.36
		env.tonemap_exposure = 1.08
		env.fog_light_color = Color(0.10, 0.16, 0.23)
		env.fog_density = 0.011
		_dir_light.light_color = Color(0.68, 0.78, 0.92)
		_dir_light.light_energy = 0.44
		if _vista_mesh != null:
			_vista_mesh.visible = true
		_update_vista_backdrop("res://assets/textures/vista_citadel_chasm.jpg", Color(0.76, 0.82, 0.90))
	elif floor_number >= 5:
		# Stratum II — Copper Root (Floors 5-8): deep verdigris-emerald abyssal aqueduct atmosphere!
		_sky_mat.sky_top_color = Color(0.018, 0.055, 0.052)
		_sky_mat.sky_horizon_color = Color(0.06, 0.16, 0.14)
		_sky_mat.ground_horizon_color = Color(0.03, 0.09, 0.08)
		env.ambient_light_color = Color(0.09, 0.22, 0.19)
		env.ambient_light_energy = 0.19
		env.tonemap_exposure = 1.00
		env.fog_light_color = Color(0.025, 0.075, 0.068)
		env.fog_density = 0.019
		_dir_light.light_color = Color(0.46, 0.88, 0.74)
		_dir_light.light_energy = 0.20
		if _vista_mesh != null:
			_vista_mesh.visible = true
		_update_vista_backdrop("res://assets/textures/vista_citadel_chasm.jpg", Color(0.32, 0.62, 0.54))
	else:
		# Stratum I — Chalk Foundations (Floors 1-4): deep Diablo-1 dungeon dread!
		_sky_mat.sky_top_color = Color(0.025, 0.04, 0.075)
		_sky_mat.sky_horizon_color = Color(0.09, 0.14, 0.21)
		_sky_mat.ground_horizon_color = Color(0.05, 0.08, 0.13)
		env.ambient_light_color = Color(0.12, 0.17, 0.25)
		env.ambient_light_energy = 0.15
		env.tonemap_exposure = 0.98
		env.fog_light_color = Color(0.035, 0.055, 0.09)
		env.fog_density = 0.018
		_dir_light.light_color = Color(0.56, 0.72, 0.94)
		_dir_light.light_energy = 0.17
		if _vista_mesh != null:
			_vista_mesh.visible = true
		var tex_path := "res://assets/textures/vista_cliff_ruins.jpg" if (floor_number % 2 == 1) else "res://assets/textures/vista_citadel_chasm.jpg"
		_update_vista_backdrop(tex_path, Color(0.46, 0.56, 0.68))


## Mounts the atmospheric painted ruined canyon/citadel backdrop outside the castle walls
## aligned cleanly to the 3/4 isometric sightline so peering through broken windows & breaches
## reveals sweeping cliffside aqueducts, waterfalls, and abyssal strata mist!
func _build_exterior_vista_backdrop() -> void:
	_vista_mesh = MeshInstance3D.new()
	_vista_mesh.name = "ExteriorVistaBackdrop"
	var quad := QuadMesh.new()
	quad.size = Vector2(96.0, 54.0)
	_vista_mesh.mesh = quad

	_vista_mat = StandardMaterial3D.new()
	_vista_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_vista_mat.disable_fog = true
	_vista_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_vista_mat.albedo_color = Color(0.56, 0.66, 0.78)
	_vista_mesh.material_override = _vista_mat
	_vista_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Place far beyond the castle along the camera's NW sightline, facing back toward the camera!
	_vista_mesh.position = Vector3(-34.0, -34.0, -42.0)
	_camera_pivot.add_child(_vista_mesh)
	_vista_mesh.look_at(_camera_pivot.global_position + Vector3(11.5, 16.5, 14.5), Vector3.UP)
	_vista_mesh.rotate_object_local(Vector3.UP, PI)


func _update_vista_backdrop(tex_path: String, tint: Color) -> void:
	if _vista_mat == null:
		return
	var tex := load(tex_path) as Texture2D
	if tex != null:
		_vista_mat.albedo_texture = tex
	_vista_mat.albedo_color = tint


func _spawn_dust_particles() -> void:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 5.5
	p.position = Vector3(0.0, 1.6, 0.0)
	p.local_coords = false
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(11.0, 2.2, 11.0)
	pmat.gravity = Vector3(0.0, 0.06, 0.0)
	pmat.initial_velocity_min = 0.05
	pmat.initial_velocity_max = 0.18
	pmat.color = Color(0.84, 0.90, 0.96, 0.36)
	p.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.vertex_color_use_as_albedo = true
	quad.material = qmat
	p.draw_pass_1 = quad
	_camera_pivot.add_child(p)

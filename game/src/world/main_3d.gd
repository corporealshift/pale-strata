extends Node3D
## Runs Pale Strata: owns the Start Menu, Chalkhead Camp (floor 0), procedural Stratum I
## descent (floors 1+), darker subterranean lighting, player, camera, HUD, saves, and loot.
## Dev arguments (after --): --floor=N, --seed=N, --skip-menu, --visual-inspect=DIR.

const TRAILHEAD := Vector3(0.0, 0.08, 60.0)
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
# Said together with the floor's name on arrival
var _arrival_notes: PackedStringArray = []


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
	_hud.npc_quest_state_changed.connect(_refresh_npc_quest_markers)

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
	var ck_note := " · Use the Guild Waystone to fast travel" if GameState.has_any_attuned_floors() else " · Walk north onto The Pale Shelf"
	_hud.show_toast("Loaded Slot %d · Chalkhead Town%s" % [slot, ck_note], Color(0.86, 0.90, 0.96), MobileHUD.ToastPriority.LEVEL)
	_maybe_show_act_briefing()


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
	_arrival_notes.clear()
	if _floor != null:
		remove_child(_floor)
		_floor.queue_free()
	_hud.hide_boss()
	_hud.set_interaction("")
	GameState.set_floor_anomaly(StrataAnomalies.pick(_run_seed, GameState.delve.current_ruin_id, floor_number))
	_apply_lighting_for_floor(floor_number)
	AudioManager.set_environment(floor_number, GameState.delve.current_ruin_id)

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
		_player.place_at(TRAILHEAD, Vector3.FORWARD)
		for i in range(_floor.rooms.size()):
			if GameState.explored_zones.has(_floor.rooms[i]["kind"]["zone"]):
				_floor.discovered_rooms[i] = true
		var guide := _floor.get_node("WildsGuide") as WildsGuide
		guide.zone_entered.connect(_on_zone_entered)
		guide.landmark_reached.connect(_on_landmark_reached)
	elif floor_number == 0:
		_floor = CampBuilder.build()
		add_child(_floor)
		_player.set_enemies([])
		_loot.enter_floor(_floor)
		GameState.rest()
		_player.place_at(Vector3(0.0, 0.08, 4.2), Vector3.FORWARD)
	else:
		var anomaly := StrataAnomalies.get_def(GameState.floor_anomaly)
		if not anomaly.is_empty():
			_arrival_notes.append("%s: %s" % [anomaly["name"], anomaly["text"]])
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

		if GameState.delve.is_cleared(GameState.delve.current_ruin_id):
			_arrival_notes.append("Delve Cleared · Ruin is quiet and empty")
		var is_f1_survey := (floor_number == 1 and not GameState.delve.is_scouted(GameState.delve.current_ruin_id))
		if _floor.anchor != null:
			_floor.anchor.set_attuned(
				GameState.is_floor_attuned(floor_number) and not is_f1_survey
			)
			if is_f1_survey:
				var found_n := GameState.delve.get_secrets(GameState.delve.current_ruin_id).size()
				_floor.anchor.set_survey_state(true, found_n, 1)
				if _floor.descent != null:
					_floor.descent.set_survey_sealed(true)
		elif floor_number > 1:
			var next_boss := DelveTracker.get_next_boss_floor(GameState.delve.current_ruin_id, floor_number)
			_arrival_notes.append("No Anchor here · Next Boss Checkpoint on Floor %d" % next_boss)
		if at_anchor and _floor.anchor != null:
			_player.place_at(_get_anchor_spawn(), Vector3.BACK)
		else:
			var start := _floor.get_start_position()
			_player.place_at(start, _floor.steer_dir(start, _floor.get_room_center(1)))
		if floor_number == 1:
			for skill_id: String in STARTER_TABLETS:
				if not GameState.is_skill_unlocked(skill_id):
					_loot.spawn_tablet(skill_id, STARTER_TABLETS[skill_id])
		if GameState.consume_survey_chart(floor_number):
			_floor.reveal_all_rooms()
			_arrival_notes.append("Vesper's chart shows every room")

	_player.floor_map = _floor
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
		_hud.show_toast("Floor 1 Survey · Search dark corners & smash crates to uncover hidden Relics!", Color(0.46, 0.92, 1.0), MobileHUD.ToastPriority.LEVEL)
	else:
		_hud.show_toast("  ·  ".join([GameState.current_stratum_name] + Array(_arrival_notes)), Color(0.84, 0.90, 0.96), MobileHUD.ToastPriority.LEVEL)
	await _hud.fade_to(0.0, FADE_SECONDS)
	_changing_floor = false
	if floor_number == 1 and not GameState.delve.is_scouted(GameState.delve.current_ruin_id):
		_maybe_show_floor1_survey_tutorial()
	_maybe_show_act_briefing()


## A cursed chest locks and calls its guards; it bursts open when the last one falls.
func _spring_ambush(chest: TreasureChest3D) -> void:
	var guards := chest.begin_ambush(_floor)
	if guards.is_empty():
		_on_ambush_beaten(chest)
		return
	_add_shake(0.35)
	_hud.show_toast(String(DataLoader.encounters["cursed_chest"]["notice"]), Color(0.86, 0.58, 1.0), MobileHUD.ToastPriority.LEVEL)
	for guard in guards:
		guard.connect("killed", _on_enemy_killed)
		guard.connect("killed", func(_enemy: Node3D) -> void:
			if is_instance_valid(chest) and chest.count_guard_fallen():
				_on_ambush_beaten(chest)
		)


func _on_ambush_beaten(chest: TreasureChest3D) -> void:
	var res := chest.open_chest(self, _loot)
	_add_shake(0.25)
	_hud.show_toast(String(res["text"]), res["color"], MobileHUD.ToastPriority.LEVEL)
	if not _inspect_mode:
		SaveManager.auto_save()


func _get_anchor_spawn() -> Vector3:
	if _floor.anchor == null:
		return _floor.get_start_position()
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
	elif _floor.anchor != null and target == _floor.anchor:
		_use_anchor()
	elif target is Shrine3D:
		var res := (target as Shrine3D).activate(self, _loot)
		if not res.is_empty():
			_hud.show_toast(String(res["text"]), res["color"], MobileHUD.ToastPriority.LEVEL)
			SaveManager.auto_save()
	elif target is TreasureChest3D:
		var chest := target as TreasureChest3D
		if chest.is_sealed():
			_spring_ambush(chest)
			return
		var res := chest.open_chest(self, _loot)
		if not res.is_empty():
			_hud.show_toast(String(res["text"]), res["color"], MobileHUD.ToastPriority.PICKUP)
			SaveManager.auto_save()
	elif target is RuinSecret3D:
		var secret_node := target as RuinSecret3D
		var was_secret := not secret_node.is_task_object
		var secret_id := secret_node.relic_id
		var res := secret_node.inspect(self)
		if not res.is_empty():
			var toast_text := String(res["text"])
			if _floor.floor_number == 1 and _floor.anchor != null and _floor.anchor.survey_mode:
				var found_n := GameState.delve.get_secrets(GameState.delve.current_ruin_id).size()
				_floor.anchor.set_survey_state(true, found_n, 1)
				if found_n == 1:
					toast_text += "  ·  Survey Beacon Ready at Anchor!"
			_hud.show_toast(toast_text, res["color"], MobileHUD.ToastPriority.LEVEL)
			if was_secret:
				_maybe_show_first_secret_tutorial(secret_id)
			SaveManager.auto_save()
	elif target is CampStation3D:
		_use_camp_station(target as CampStation3D)


func _on_zone_entered(zone_name: String, is_new: bool) -> void:
	if is_new:
		_hud.show_toast(zone_name, Color(0.94, 0.88, 0.68), MobileHUD.ToastPriority.LEVEL)


func _on_landmark_reached(landmark: Dictionary) -> void:
	AudioManager.play_sfx("level_up", 0.03, -7.0)
	CombatVFX3D.spawn_self_pulse(self, _player.global_position, 3.6, Color(1.0, 0.86, 0.50))
	_hud.show_lore("%s  ·  +%dg  +%d XP" % [landmark["name"], int(landmark["gold"]), int(landmark["xp"])], landmark["text"])
	SaveManager.auto_save()


## Waystones save the walk home, not the walk out.
func _walk_back() -> void:
	if _changing_floor:
		return
	_changing_floor = true
	_player.locked = true
	await _hud.fade_to(1.0, FADE_SECONDS)
	_player.place_at(TRAILHEAD, Vector3.BACK)
	_camera_pivot.position = _player.position
	await get_tree().physics_frame
	_player.locked = false
	await _hud.fade_to(0.0, FADE_SECONDS)
	_changing_floor = false


func _use_camp_station(station: CampStation3D) -> void:
	match station.station_id:
		"to_overworld":
			_change_floor(-1, false)
		"to_town":
			_change_floor(-2, false)
		"waystone":
			_walk_back()
		"town_well":
			AudioManager.play_sfx("skill_cast_crystal", 0.04, -5.0)
			_hud.show_toast("The town well is choked with humming chalk-quartz. The cisterns below have failed.", Color(0.46, 0.90, 1.0), MobileHUD.ToastPriority.LEVEL)
		"survey_board":
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			_hud.open_survey_board()
		"expedition_lead":
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			var maren := DelveTracker.get_crew_def("expedition_lead")
			var act_id := String(GameState.delve.get_current_act().get("id", "act_1"))
			var m_said := DataLoader.get_dialogue("maren", act_id, "camp")
			var cur_rid := GameState.delve.current_ruin_id
			if GameState.delve.is_cleared(cur_rid):
				var cleared_name := String(DelveTracker.get_ruin_def(cur_rid).get("name", "the ruin"))
				m_said = "We did it - %s is completely cleared out and the crew has raised the victory banner. Turn in any open tasks here, and head back onto the Pale Shelf whenever you're ready for the next ruin." % cleared_name
			if station.linked_npc != null:
				station.linked_npc.say(m_said if not m_said.is_empty() else String(maren.get("greeting", "")), 5.0)
			if not maren.is_empty() and GameState.delve.is_deployed("expedition_lead"):
				_hud.open_crew_dialogue(maren, m_said, "FULL SURVEY BOARD", _hud.open_guild_crew)
			else:
				_hud.open_guild_crew()
		"camp_descent":
			if GameState.current_floor == -2 or GameState.has_any_attuned_floors():
				_hud.open_anchor_panel()
			else:
				_change_floor(1, false)
		"enchanter":
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			var act_id := String(GameState.delve.get_current_act().get("id", "act_1"))
			var zone := "town" if GameState.current_floor == -2 else "camp"
			var sera_said := DataLoader.get_dialogue("sera", act_id, zone)
			if station.linked_npc != null and not sera_said.is_empty():
				station.linked_npc.say(sera_said, 5.0, Color(0.68, 0.94, 1.0))
			if zone == "camp" and GameState.delve.is_deployed("lithic_enchanter"):
				var sera_def := DelveTracker.get_crew_def("lithic_enchanter")
				_hud.open_crew_dialogue(
					sera_def,
					sera_said,
					"FORGE & TONICS",
					func() -> void: _hud.open_modal(CharacterModal.Tab.ENCHANT)
				)
			else:
				_hud.open_story_dialogue(
					"Sera",
					"Master Lithic Smith & Enchanter",
					Color(1.0, 0.72, 0.36),
					[
						sera_said if not sera_said.is_empty() else "Hold your weapon up near your ear and tap the blade - good stone remembers every strike.",
						"If you salvage spare gear into Strata Shards I can etch resonance glyphs into your blades - or brew combat tonics to make you stronger.",
					],
					{},
					"OPEN FORGE & TONICS",
					func() -> void: _hud.open_modal(CharacterModal.Tab.ENCHANT)
				)
				if zone == "town":
					_hud.show_town_quests("sera")
		"merchant_town":
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			var act_id := String(GameState.delve.get_current_act().get("id", "act_1"))
			var bram_said := DataLoader.get_dialogue("bram", act_id, "town")
			if station.linked_npc != null and not bram_said.is_empty():
				station.linked_npc.say(bram_said, 5.0, Color(1.0, 0.88, 0.56))
			_hud.open_story_dialogue(
				"Quartermaster Bram",
				"Chalkhead Market Hall",
				Color(1.0, 0.82, 0.42),
				[
					bram_said if not bram_said.is_empty() else "I've got tonics, flasks, and plenty of climbing rope - just don't buy the rope holding up my awning.",
					"Make sure you stock up on tonics before heading north across the Shelf, and remember to drink Stone Skin before a Guardian fight rather than after.",
				],
				{},
				"BUY TONICS / IMBUE",
				func() -> void: _hud.open_modal(CharacterModal.Tab.ENCHANT)
			)
			_hud.show_town_quests("bram")
		"apothecary_town":
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			var mira_said := _hear("mira", "town")
			if station.linked_npc != null:
				station.linked_npc.say(mira_said, 5.0, Color(0.56, 0.96, 0.88))
			_hud.open_story_dialogue(
				"Mira",
				"Chalkhead Apothecary",
				Color(0.46, 0.94, 0.84),
				[
					mira_said,
					"Everything on the shelf was distilled fresh before dawn, because that chalk dust down below will wear you out fast if you aren't prepared.",
					"If you find an old Alchemical Basin hidden on Floor 1 of the ruins, my colleague Ibbet will haul a field still right out to your Delve Camp.",
				],
				{},
				"BUY TONICS / IMBUE",
				func() -> void: _hud.open_modal(CharacterModal.Tab.ENCHANT)
			)
			_hud.show_town_quests("mira")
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
			var inn_said := _hear("innkeeper", "town")
			var quote := inn_said if not inn_said.is_empty() else "Come on in, the hearth is warm and the benches are dry - catch your breath before heading north."
			if station.linked_npc != null:
				station.linked_npc.say(quote, 5.0, Color(1.0, 0.86, 0.54))
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			_hud.open_story_dialogue(
				"Innkeeper",
				"The Sunken Flask · Rested & Flasks Refilled",
				Color(1.0, 0.80, 0.44),
				[
					quote,
					"I topped off your Health and Energy flasks for you. Watch your footing on the third step on the way out, since it's sunk a little lower than the rest.",
				],
				{},
				"OPEN SURVEY BOARD",
				_hud.open_survey_board
			)
			_hud.show_town_quests("innkeeper")
		"archivist":
			GameState.rest()
			SaveManager.auto_save()
			var zone := "town" if GameState.current_floor == -2 else "camp"
			var act := GameState.delve.get_current_act()
			var said := DataLoader.get_dialogue("orin", String(act.get("id", "act_1")), zone)
			var quote := said if not said.is_empty() else "The well gave chalk again this morning. Follow the dry aqueduct north."
			if station.linked_npc != null:
				station.linked_npc.say(quote, 5.0, Color(0.96, 0.88, 0.64))
			AudioManager.play_sfx("skill_guard", 0.03, -6.0)
			var lead := GameState.delve.get_current_lead()
			var lead_card: Dictionary = {}
			if not lead.is_empty():
				var prog := GameState.delve.get_lead_progress(lead)
				var obj_str := String(lead["objective"]["text"])
				if not prog.is_empty():
					obj_str += "  (%s)" % prog
				lead_card = {
					"tag": String(act.get("name", "CURRENT GUILD LEAD")),
					"title": String(lead.get("name", "")),
					"brief": String(lead.get("brief", "")),
					"objective": obj_str,
				}
			var follow_up := (
				"You're rested up and your flasks are full. When you head into Floor 1 of a ruin, make sure to check dark corners and smash crate piles for hidden relics - each one you find will convince a Guild specialist to join your Delve Camp."
				if zone == "town"
				else "You're rested up and your flasks are full. Make sure to check in with Maren and the other specialists around Camp - anyone with a gold ! over their head has a task for you."
			)
			_hud.open_story_dialogue(
				"Archivist Orin",
				"Archivist Guild · Rested & Flasks Refilled",
				Color(0.95, 0.86, 0.60),
				[quote, follow_up],
				lead_card,
				"OPEN SURVEY BOARD",
				_hud.open_survey_board,
				"RELEARN FEATS",
				_hud.open_respec
			)
			if zone == "town":
				_hud.show_town_quests("orin")
		_:
			if station.station_id.begins_with("ruin_"):
				var rid := DelveTracker.ruin_for_station(station.station_id)
				if not rid.is_empty():
					GameState.delve.enter_ruin(rid)
					GameState._sync_active_attuned_floors()
				if GameState.delve.is_scouted(rid) or GameState.is_floor_attuned(1, rid):
					_change_floor(0, false)
				else:
					var rname := String(DelveTracker.get_ruin_def(rid).get("name", "the ruin"))
					_hud.show_toast("Scouting %s Floor 1 — Find secrets & attune the Anchor to deploy Camp!" % rname, Color(0.48, 0.92, 1.0), MobileHUD.ToastPriority.LEVEL)
					_change_floor(1, false)
				return
			if station.station_id.begins_with("crew_"):
				var mid := station.station_id.substr(5)
				var member := DelveTracker.get_crew_def(mid)
				if not member.is_empty():
					AudioManager.play_sfx("skill_guard", 0.03, -6.0)
					var greet := String(member.get("greeting", ""))
					if station.linked_npc != null and not greet.is_empty():
						station.linked_npc.say(greet, 5.0, Color(String(member.get("color_hex", "#f2dc98"))))
					var svc_label := ""
					var svc_cb := Callable()
					if mid == "field_smith" or mid == "metallurgist":
						svc_label = "OPEN CRUCIBLE"
						svc_cb = func() -> void: _hud.open_modal(CharacterModal.Tab.CRUCIBLE)
					elif mid == "merchant" or mid == "tonic_brewer":
						svc_label = "BUY TONICS / IMBUE"
						svc_cb = func() -> void: _hud.open_modal(CharacterModal.Tab.ENCHANT)
					_hud.open_crew_dialogue(member, _hear(mid, "camp"), svc_label, svc_cb)


func _hear(speaker: String, zone: String) -> String:
	return DataLoader.get_dialogue(speaker, String(GameState.delve.get_current_act().get("id", "")), zone)


func _use_anchor() -> void:
	if _floor == null or _floor.anchor == null:
		return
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
				"Survey incomplete · Search dark side corners & smash crate piles to uncover a hidden Floor 1 Relic first!",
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
	_hud.show_toast("Delve Camp Established · Talk to Maren & your specialists (!) to accept Delve Quests!", Color(1.0, 0.86, 0.50), MobileHUD.ToastPriority.LEVEL)
	await _hud.fade_to(0.0, FADE_SECONDS)
	_changing_floor = false
	# Have Maren warmly greet the player overhead on arrival at Camp!
	if _floor != null:
		for ex in _floor.extra_interactables:
			if ex is CampStation3D and (ex as CampStation3D).station_id == "expedition_lead":
				var m_npc := (ex as CampStation3D).linked_npc
				if m_npc != null:
					m_npc.say("Camp's up! Talk to me and your new specialists — look for the gold ! marks!", 6.5, Color(1.0, 0.88, 0.52))
				break
	_maybe_show_act_briefing()


func _refresh_npc_quest_markers() -> void:
	if _floor == null:
		return
	for ex in _floor.extra_interactables:
		var station := ex as CampStation3D
		if station != null and is_instance_valid(station.linked_npc) and not station.linked_npc.npc_id.is_empty():
			station.linked_npc.set_quest_marker(GameState.get_npc_marker(station.linked_npc.npc_id, _floor.floor_number))


## When an act has ended, tells what it changed and what comes next. Only in town or camp, so
## it never opens over a fight.
func _maybe_show_act_briefing() -> void:
	if _inspect_mode or _in_title_menu or not GameState.is_safe_hub():
		return
	var briefing := GameState.delve.take_act_briefing()
	if briefing.is_empty():
		return
	SaveManager.auto_save()
	AudioManager.play_sfx("level_up", 0.02, -3.0)
	var finished: Dictionary = briefing["finished"]
	var next: Dictionary = briefing["next"]
	var sections: Array[Dictionary] = [
		{"heading": "%s  ·  COMPLETE" % finished["name"], "body": String(finished["closing"]), "color_hex": "#f2cb68"},
	]
	if next.is_empty():
		sections.append({
			"heading": "CHALKHEAD STANDS",
			"body": "The town well is finally running again, and the watchtower bell only rings when somebody actually pulls the rope. The Guild is keeping the camp open, since the stairs are still down there and sooner or later you'll want to see what lies behind that door.",
			"color_hex": "#6fe8ff",
		})
	else:
		sections.append({"heading": String(next["name"]), "body": String(next["summary"]), "color_hex": "#6fe8ff"})
		var lead: Dictionary = GameState.delve.get_current_lead()
		if not lead.is_empty():
			sections.append({
				"heading": "NEXT  ·  %s" % String(lead["name"]).to_upper(),
				"body": "%s\n%s" % [lead["brief"], lead["objective"]["text"]],
				"color_hex": "#7ee8a8",
			})
	_hud.open_tutorial_briefing(
		String(finished["name"] if next.is_empty() else next["name"]).to_upper(),
		"The Archivist Guild  ·  For the record", Color(1.0, 0.84, 0.42), sections,
		"CONTINUE" if next.is_empty() else "GO ON"
	)


func _maybe_show_floor1_survey_tutorial() -> void:
	if _inspect_mode or _has_flag("--smoke-floors") or _in_title_menu:
		return
	if GameState.delve.has_seen_tutorial("floor1_survey_intro"):
		return
	GameState.delve.mark_tutorial_seen("floor1_survey_intro")
	SaveManager.auto_save()
	var ruin_name := String(DelveTracker.get_ruin_def(GameState.delve.current_ruin_id).get("name", "The Ruin"))
	_hud.open_tutorial_briefing(
		"FLOOR 1 SURVEY  ·  %s" % ruin_name.to_upper(),
		"Archivist Guild Field Briefing",
		Color(0.46, 0.92, 1.0),
		[
			{
				"heading": "1. HUNT HIDDEN RELICS IN SIDE CORNERS",
				"body": "Ancient Guild relics are tucked into dead-end corners behind smashable crates and barrels. They stay hidden from your minimap until you spot them up close — watch for a faint pale shimmer in dark corners and smash debris to reach them.",
				"color_hex": "#6fe8ff",
			},
			{
				"heading": "2. RELICS RECRUIT CAMP SPECIALISTS",
				"body": "Every hidden relic you inspect convinces a Guild specialist (Enchanter, Brewer, Mason, Bone-Reader, Metallurgist, Cartographer, or Hydrologist) to deploy to your Delve Camp with story quests, Gold, Strata Shards, and Rare gear.",
				"color_hex": "#f2cb68",
			},
			{
				"heading": "3. ACTIVATE THE SURVEY ANCHOR TO DEPLOY CAMP",
				"body": "The stairs down to Floor 2 stay sealed until Floor 1 is charted. Uncover at least 1 hidden relic — or search every side room to recruit more crew — then activate the Survey Anchor to establish your Delve Camp!",
				"color_hex": "#7ee8a8",
			},
		],
		"BEGIN SURVEY"
	)


func _maybe_show_first_secret_tutorial(secret_id: String) -> void:
	if _inspect_mode or _has_flag("--smoke-floors") or _in_title_menu:
		return
	if GameState.delve.has_seen_tutorial("first_secret_found"):
		return
	GameState.delve.mark_tutorial_seen("first_secret_found")
	var secret := DelveTracker.get_secret_def(secret_id)
	var member := DelveTracker.get_crew_def(String(secret.get("summons", "")))
	if secret.is_empty() or member.is_empty():
		return
	var col_hex := String(secret.get("color_hex", "#6fe8ff"))
	_hud.open_tutorial_briefing(
		"HIDDEN RELIC UNCOVERED!",
		"%s  ·  Specialist Recruited" % String(secret["name"]),
		Color(col_hex),
		[
			{
				"heading": String(secret["name"]),
				"body": String(secret["lore"]),
				"color_hex": col_hex,
			},
			{
				"heading": "%s  ·  %s" % [String(member["name"]), String(member["role"])],
				"body": "\"%s\"\n\nOnce you activate the Survey Anchor, %s will set up at your Delve Camp with unique story quests rewarding Gold, Strata Shards, and Rare gear." % [
					String(member["greeting"]),
					String(member["name"]),
				],
				"color_hex": String(member.get("color_hex", "#f2cb68")),
			},
			{
				"heading": "WHAT NEXT?",
				"body": "The Survey Beacon is now ready at the Floor 1 Anchor! You can return there right away to deploy Camp — or keep exploring dark side rooms and smashing crates to recruit more specialists before leaving.",
				"color_hex": "#7ee8a8",
			},
		],
		"CONTINUE SURVEY"
	)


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
		_hud.show_boss(guardian.get_title(), ratio, guardian.get_subtitle())
	)
	guardian.announced.connect(func(text: String) -> void:
		_hud.show_boss(guardian.get_title(), guardian.get_health_ratio(), guardian.get_subtitle())
		_hud.show_toast(text, Color(1.0, 0.80, 0.46), MobileHUD.ToastPriority.LEVEL)
	)
	guardian.reinforcement_spawned.connect(func(enemy: Node3D) -> void:
		enemy.connect("killed", _on_enemy_killed)
	)
	guardian.engaged_changed.connect(func(engaged: bool) -> void:
		_floor.descent.set_label_visible(not engaged)
		if not engaged:
			_hud.hide_boss()
	)
	guardian.killed.connect(func(_enemy: Node3D) -> void:
		_floor.descent.unseal()
		var rid := GameState.delve.current_ruin_id
		var ruin := DelveTracker.get_ruin_def(rid)
		var tier := DelveTracker.get_boss_tier(rid, _floor.floor_number)
		if ruin.get("kind", "") == "main" and tier == 1:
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
				"%s falls · Tier %d Quests unlocked at Camp · Descent open!" % [guardian.get_title(), tier + 1], Color(0.62, 0.93, 1.0), MobileHUD.ToastPriority.LEVEL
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

	# Visual QA verifying NPC chat bubbles, !/? quest markers, deployed Camp crew, Quest Dialogue modal, and hidden Floor 1 secrets behind crates!
	var shots: Array[Dictionary] = [
		{
			"name": "01_town_bubbles_marker.png", "floor": -2, "mode": "qa_town_bubbles",
			"cam": CAM_BASE_OFFSET * 0.85, "look": Vector3(0.0, 1.3, 0.0),
		},
		{
			"name": "02_camp_deployed_crew.png", "floor": 0, "mode": "qa_camp_crew",
			"cam": CAM_BASE_OFFSET * 0.92, "look": Vector3(0.0, 1.1, 0.0),
		},
		{
			"name": "03_npc_quest_modal.png", "floor": 0, "mode": "qa_quest_modal",
			"cam": CAM_BASE_OFFSET, "look": Vector3(0.0, 1.0, 0.0),
		},
		{
			"name": "04_floor1_hidden_secret_crates.png", "floor": 1, "mode": "qa_hidden_secret",
			"cam": CAM_BASE_OFFSET * 0.72, "look": Vector3(0.0, 0.9, 0.0),
		},
		{
			"name": "08_wilds.png", "floor": -1, "mode": "qa_wilds",
			"cam": CAM_BASE_OFFSET * 1.3, "look": Vector3.ZERO,
		},
		{
			"name": "05_feats_delver.png", "floor": 0, "mode": "qa_feats", "class_id": "delver", "feat": "avalanche",
			"cam": CAM_BASE_OFFSET, "look": Vector3.ZERO,
		},
		{
			"name": "06_feats_resonant.png", "floor": 0, "mode": "qa_feats", "class_id": "resonant", "feat": "harmonic_singularity",
			"cam": CAM_BASE_OFFSET, "look": Vector3.ZERO, "scroll": Vector2i(400, 200),
		},
		{
			"name": "07_character_sheet.png", "floor": 0, "mode": "qa_sheet", "class_id": "surveyor", "feat": "ricochet",
			"cam": CAM_BASE_OFFSET, "look": Vector3.ZERO,
		},
		{
			"name": "09_skills_runes.png", "floor": 0, "mode": "qa_runes", "class_id": "delver",
			"cam": CAM_BASE_OFFSET, "look": Vector3.ZERO,
		},
		{
			"name": "29-act1-monsters-lineup.png", "floor": 2, "mode": "qa_act1_monsters", "class_id": "delver",
			"cam": Vector3(5.6, 6.8, 8.6), "look": Vector3(-0.2, 0.9, -0.4),
		},
		{
			"name": "11_kiln_shaft_biome.png", "floor": 3, "mode": "qa_kiln_biome", "class_id": "delver",
			"cam": CAM_BASE_OFFSET * 0.85, "look": Vector3(0.0, 0.8, 0.0),
		},
		{
			"name": "25-salt-skitterer-closeup.png", "floor": 1, "mode": "qa_closeup", "class_id": "delver",
			"ruin": "chalk_foundations", "kind": "skitterer",
			"cam": Vector3(2.4, 2.0, 3.2), "look": Vector3(0.0, 0.45, 0.0),
		},
		{
			"name": "26-cistern-wraith-closeup.png", "floor": 2, "mode": "qa_closeup", "class_id": "delver",
			"ruin": "sluice_vaults", "kind": "wraith",
			"cam": Vector3(3.1, 2.7, 4.4), "look": Vector3(0.0, 1.05, 0.0),
		},
		{
			"name": "27-choir-cantor-closeup.png", "floor": 2, "mode": "qa_closeup", "class_id": "delver",
			"ruin": "singing_ossuary", "kind": "cantor",
			"cam": Vector3(3.2, 2.8, 4.5), "look": Vector3(0.0, 1.12, 0.0),
		},
		{
			"name": "28-kiln-hound-closeup.png", "floor": 2, "mode": "qa_closeup", "class_id": "delver",
			"ruin": "kiln_shaft", "kind": "hound", "yaw_offset_deg": -34.0,
			"cam": Vector3(3.6, 2.5, 4.4), "look": Vector3(0.0, 0.65, 0.0),
		},
		{
			"name": "30-boss-arch-calcinator.png", "floor": 10, "mode": "qa_boss_closeup", "class_id": "delver",
			"ruin": "chalk_foundations", "boss_id": "bedrock_architect",
			"cam": Vector3(2.8, 4.1, 8.4), "look": Vector3(0.0, 2.35, 0.0),
		},
		{
			"name": "31-boss-drowned-regulator.png", "floor": 11, "mode": "qa_boss_closeup", "class_id": "delver",
			"ruin": "sluice_vaults", "boss_id": "verdigris_leviathan",
			"cam": Vector3(2.6, 4.0, 8.6), "look": Vector3(0.0, 2.05, 0.0),
		},
		{
			"name": "32-boss-choir-sovereign.png", "floor": 3, "mode": "qa_boss_closeup", "class_id": "delver",
			"ruin": "singing_ossuary", "boss_id": "ossuary_choir_warden",
			"cam": Vector3(5.6, 4.2, 7.6), "look": Vector3(0.0, 2.05, 0.0),
		},
		{
			"name": "33-boss-slag-colossus.png", "floor": 3, "mode": "qa_boss_closeup", "class_id": "delver",
			"ruin": "kiln_shaft", "boss_id": "furnace_houndmaster",
			"cam": Vector3(5.8, 4.2, 7.8), "look": Vector3(0.0, 1.98, 0.0),
		},
		{
			"name": "qa_atlas_overworld.png", "floor": -1, "mode": "qa_atlas_overworld", "class_id": "delver",
			"cam": CAM_BASE_OFFSET, "look": Vector3.ZERO,
		},
		{
			"name": "qa_atlas_dungeon.png", "floor": 2, "mode": "qa_atlas_dungeon", "class_id": "delver",
			"cam": CAM_BASE_OFFSET, "look": Vector3.ZERO,
		},
		{
			"name": "qa_gear_deltas.png", "floor": 0, "mode": "qa_gear_deltas", "class_id": "delver",
			"cam": CAM_BASE_OFFSET, "look": Vector3.ZERO,
		},
	]

	for idx in range(shots.size()):
		if only_shot >= 0 and idx != only_shot:
			continue
		var s := shots[idx]
		_hud._modal.close()
		_hud.close_dialogue()
		_start_menu.close()
		_in_title_menu = false
		var mode := String(s["mode"])
		if mode == "qa_camp_crew" or mode == "qa_quest_modal":
			GameState.delve.reset()
			GameState.delve.discover_ruin("chalk_foundations")
			GameState.delve.record_secret("resonance_conduit")
			GameState.delve.record_secret("alchemical_basin")
			GameState.delve.record_scout_complete()
		elif mode == "qa_hidden_secret" or mode == "qa_town_bubbles":
			GameState.delve.reset()
		elif mode == "qa_act1_monsters":
			GameState.delve.reset()
			GameState.delve.enter_ruin("singing_ossuary")
			GameState.delve.record_scout_complete()
		elif mode == "qa_kiln_biome":
			GameState.delve.reset()
			GameState.delve.enter_ruin("kiln_shaft")
			GameState.delve.record_scout_complete()
			s["floor"] = DelveTracker.get_last_floor("kiln_shaft")
		elif mode == "qa_closeup" or mode == "qa_boss_closeup":
			GameState.delve.reset()
			GameState.delve.enter_ruin(String(s.get("ruin", "chalk_foundations")))
			GameState.delve.record_scout_complete()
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
		if mode == "qa_town_bubbles":
			_player.place_at(Vector3(-12.2, 0.08, -7.8), Vector3(-0.3, 0.0, -0.9).normalized())
			_camera_pivot.position = Vector3(-13.8, 0.0, -9.2)
			for ch in _floor.get_children():
				if ch is TownNpc3D:
					var tn := ch as TownNpc3D
					if tn.npc_id == "orin":
						tn.set_quest_marker("offer")
					elif tn.position.distance_to(Vector3(-17.4, 0.0, -9.6)) < 1.5:
						tn.say("Three cistern maps, and none of them agree on Floor 1.", 8.0)
					elif tn.position.distance_to(Vector3(-10.8, 0.0, -11.4)) < 1.5:
						tn.say("Orin hasn't slept since the town well started humming.", 8.0)
		elif mode == "qa_camp_crew":
			_player.place_at(Vector3(0.2, 0.08, 3.8), Vector3.FORWARD)
			_camera_pivot.position = Vector3(0.0, 0.0, -0.2)
			for ex in _floor.extra_interactables:
				if ex is CampStation3D and (ex as CampStation3D).station_id == "expedition_lead":
					var m_npc := (ex as CampStation3D).linked_npc
					if m_npc != null:
						m_npc.say("Camp's up! Talk to me and your new specialists — look for the gold ! marks!", 8.0, Color(1.0, 0.88, 0.52))
		elif mode == "qa_quest_modal":
			_player.place_at(Vector3(-2.0, 0.08, 3.2), Vector3.FORWARD)
			_camera_pivot.position = Vector3(-1.5, 0.0, 1.5)
			var maren := DelveTracker.get_crew_def("expedition_lead")
			_hud.open_crew_dialogue(maren, "You find it, we haul it. That's the arrangement.", "FULL SURVEY BOARD", _hud.open_guild_crew)
		elif mode == "qa_wilds":
			# --at=x,z looks at any spot on the Pale Shelf
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--at="):
					var at := arg.substr(5).split_floats(",")
					_player.place_at(Vector3(at[0], 0.08, at[1]), Vector3.BACK)
					_camera_pivot.position = _player.position
			(_floor.get_node("WildsGuide") as WildsGuide).check(_player.global_position)
		elif mode == "qa_runes":
			GameState.character_level = 6
			GameState.stats["might"] = 15
			GameState.stats["grit"] = 14
			GameState.unlock_skill("battering_charge")
			GameState.unlock_skill("shatterbrand")
			GameState.skill_progress["rending_cleave"]["rank"] = 3
			GameState.skill_progress["seismic_slam"]["rank"] = 5
			GameState.skill_progress["iron_brace"]["rank"] = 2
			GameState.skill_progress["battering_charge"]["rank"] = 2
			GameState.equip_skill_rune("rending_cleave", "rc_serrated")
			GameState.equip_skill_rune("seismic_slam", "ss_cracked_seam")
			GameState.equip_skill_rune("iron_brace", "ib_thornwall")
			_hud.open_modal(CharacterModal.Tab.LOADOUT)
		elif mode == "qa_act1_monsters":
			var c := _floor.get_room_center(0)
			_player.place_at(c + Vector3(-0.4, 0.08, 3.0), Vector3.FORWARD)
			_camera_pivot.position = c + Vector3(-0.2, 0.0, 0.4)
			# Spawn all 4 new Act I monsters in a clean unoccluded arc facing the Delver!
			var showcase_specs := [
				["skitterer", c + Vector3(-3.3, 0.08, 0.1)],
				["wraith", c + Vector3(-1.3, 0.08, -1.2)],
				["cantor", c + Vector3(0.7, 0.08, -1.3)],
				["hound", c + Vector3(2.1, 0.08, -0.1)],
			]
			for spec in showcase_specs:
				var m: Node3D = FloorPopulation.spawn_kind(_floor, String(spec[0]), spec[1])
				if m != null:
					m.set_physics_process(false)
					var face_v: Vector3 = (_player.global_position - m.global_position)
					face_v.y = 0.0
					if m.has_method("_face_dir") and face_v.length() > 0.01:
						m._face_dir(face_v.normalized(), 1.0)
			var qa_light := OmniLight3D.new()
			qa_light.position = c + Vector3(0.0, 3.8, 2.2)
			qa_light.light_color = Color(0.95, 0.94, 1.0)
			qa_light.light_energy = 2.6
			qa_light.omni_range = 14.0
			_floor.add_child(qa_light)
		elif mode == "qa_closeup":
			var c := _floor.get_room_center(0)
			# Park player behind camera out of the tight portrait frame
			_player.place_at(c + Vector3(-10.0, 0.08, -10.0), Vector3.FORWARD)
			_camera_pivot.position = c
			for ex_e in _floor.enemies:
				if is_instance_valid(ex_e):
					ex_e.visible = false
			var kind_id := String(s.get("kind", "skitterer"))
			var m: Node3D = FloorPopulation.spawn_kind(_floor, kind_id, c)
			if m != null:
				m.set_physics_process(false)
				var cam_v: Vector3 = s["cam"]
				var to_cam := Vector3(cam_v.x, 0.0, cam_v.z).normalized().rotated(Vector3.UP, deg_to_rad(float(s.get("yaw_offset_deg", 0.0))))
				if m.has_method("_face_dir"):
					m._face_dir(to_cam, 1.0)
			var key_l := OmniLight3D.new()
			key_l.position = c + Vector3(2.4, 3.0, 3.2)
			key_l.light_color = Color(1.0, 0.96, 0.90)
			key_l.light_energy = 3.2
			key_l.omni_range = 12.0
			_floor.add_child(key_l)
			var rim_l := OmniLight3D.new()
			rim_l.position = c + Vector3(-2.6, 2.4, -2.2)
			rim_l.light_color = Color(0.55, 0.82, 1.0) if kind_id != "hound" else Color(1.0, 0.52, 0.20)
			rim_l.light_energy = 2.6
			rim_l.omni_range = 10.0
			_floor.add_child(rim_l)
		elif mode == "qa_boss_closeup":
			var c := _floor.get_room_center(0)
			_player.place_at(c + Vector3(-12.0, 0.08, -12.0), Vector3.FORWARD)
			_camera_pivot.position = c
			for ex_e in _floor.enemies:
				if is_instance_valid(ex_e):
					ex_e.visible = false
			var want_id := String(s.get("boss_id", "bedrock_architect"))
			var bdef: Dictionary = DataLoader.encounters["bosses"][0]
			for entry: Dictionary in DataLoader.encounters["bosses"]:
				if String(entry["id"]) == want_id:
					bdef = entry
					break
			var g := StratumGuardian3D.new()
			g.boss = bdef
			g.floor_map = _floor
			g.target_player = _player
			g.position = c
			_floor.add_child(g)
			g.set_physics_process(false)
			var cam_v: Vector3 = s["cam"]
			var to_cam := Vector3(cam_v.x, 0.0, cam_v.z).normalized()
			g._face(to_cam, 1.0)
			var key_l := OmniLight3D.new()
			key_l.position = c + Vector3(3.4, 4.4, 4.4)
			key_l.light_color = Color(1.0, 0.96, 0.92)
			key_l.light_energy = 3.8
			key_l.omni_range = 16.0
			_floor.add_child(key_l)
			var rim_l := OmniLight3D.new()
			rim_l.position = c + Vector3(-3.4, 3.6, -3.0)
			rim_l.light_color = Color(String(bdef.get("color_hex", "#5ce6ff")))
			rim_l.light_energy = 3.4
			rim_l.omni_range = 14.0
			_floor.add_child(rim_l)
		elif mode == "qa_atlas_overworld":
			for z_id: String in ["trailhead", "foothills", "aqueduct", "crossroads", "ruin_north", "east_olive", "cistern", "glass_field", "burial_terraces", "kiln_hollow"]:
				GameState.explore_zone(z_id)
			GameState.delve.discover_ruin("chalk_foundations")
			GameState.delve.enter_ruin("chalk_foundations")
			GameState.delve.record_scout_complete()
			GameState.delve.discover_ruin("collapsed_cistern")
			GameState.delve.discover_ruin("sluice_vaults")
			GameState.delve.discover_ruin("singing_ossuary")
			GameState.delve.discover_ruin("kiln_shaft")
			for i in range(_floor.rooms.size()):
				if GameState.explored_zones.has(_floor.rooms[i]["kind"]["zone"]):
					_floor.discovered_rooms[i] = true
			_hud.open_world_map()
		elif mode == "qa_atlas_dungeon":
			GameState.delve.enter_ruin("chalk_foundations")
			GameState.delve.record_scout_complete()
			_floor.reveal_all_rooms()
			GameState.skill_progress["rending_cleave"]["rank"] = 3
			GameState.skill_progress["seismic_slam"]["rank"] = 5
			GameState.equip_skill_rune("rending_cleave", "rc_serrated")
			GameState.equip_skill_rune("seismic_slam", "ss_cracked_seam")
			_hud.open_world_map()
		elif mode == "qa_gear_deltas":
			GameState.skill_progress["rending_cleave"]["rank"] = 3
			GameState.skill_progress["seismic_slam"]["rank"] = 5
			GameState.equip_skill_rune("rending_cleave", "rc_serrated")
			GameState.equip_skill_rune("seismic_slam", "ss_cracked_seam")
			var r_rng := RandomNumberGenerator.new()
			r_rng.seed = 123
			GameState.inventory.add(ItemGenerator.roll(4, r_rng, "normal"))
			GameState.inventory.add(ItemGenerator.roll(4, r_rng, "normal"))
			GameState.inventory.add(ItemGenerator.roll(5, r_rng, "magic"))
			var rare_w := ItemGenerator.roll(6, r_rng, "rare")
			var base_w: Dictionary = DataLoader.item_bases_by_id["runed_waraxe"]
			var cmp_w := ItemGenerator._make_item(base_w, "rare", 6)
			cmp_w["modifiers"].append({"key": "damage_flat", "value": 12.0, "source": "affix"})
			cmp_w["modifiers"].append({"key": "crit_chance", "value": 0.06, "source": "affix"})
			GameState.inventory.add(cmp_w)
			var u_kiln := ItemGenerator.make_unique("kiln_forged_cuirass", 8, r_rng)
			if not u_kiln.is_empty():
				GameState.inventory.add(u_kiln)
			_hud.open_modal(CharacterModal.Tab.GEAR)
			_hud._modal._gear_page._select_bag(3)
		elif mode == "qa_kiln_biome":
			var anchor_pos := _floor.anchor.position if _floor.anchor != null else _floor.get_room_center(_floor.exit_room)
			_player.place_at(anchor_pos + Vector3(0.0, 0.08, 2.8), Vector3.FORWARD)
			_camera_pivot.position = anchor_pos
			var h: Node3D = FloorPopulation.spawn_kind(_floor, "hound", anchor_pos + Vector3(2.4, 0.08, 0.4))
			if h != null:
				h.set_physics_process(false)
				h.look_at(_player.global_position, Vector3.UP)
		elif mode == "qa_feats" or mode == "qa_sheet":
			GameState.character_level = 9
			GameState.unspent_perk_points = 12
			for i in range(4):
				for perk_id: String in DataLoader.perks_by_id:
					if GameState.unspent_perk_points > 3 and (i > 0 or DataLoader.perks_by_id[perk_id]["tier"] < 3):
						GameState.take_perk(perk_id)
			_hud.open_modal(CharacterModal.Tab.FEATS if mode == "qa_feats" else CharacterModal.Tab.CHARACTER)
			var feat_page := _hud._modal._feat_page
			if mode == "qa_feats":
				feat_page.select(String(s["feat"]))
				await get_tree().process_frame
				var scroll: Vector2i = s.get("scroll", Vector2i.ZERO)
				feat_page._scroll.scroll_horizontal = scroll.x
				feat_page._scroll.scroll_vertical = scroll.y
		elif mode == "qa_hidden_secret":
			var found_rs: RuinSecret3D = null
			for ex in _floor.extra_interactables:
				if ex is RuinSecret3D:
					found_rs = ex as RuinSecret3D
					break
			if found_rs != null:
				_player.place_at(found_rs.global_position + Vector3(0.0, 0.08, 3.6), Vector3.FORWARD)
				_camera_pivot.position = found_rs.global_position
				found_rs.reveal_secret(false)
		elif mode == "qa_sera_hit":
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
	for wav in [
		"ambience_stratum2", "crucible_transmute", "colossus_slam", "acolyte_chant", "arbalest_snap",
		"skitterer_scurry", "skitterer_burst", "wraith_drain", "cantor_chime", "hound_lunge",
		"ambience_sluice", "ambience_ossuary", "ambience_kiln",
	]:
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
	else:
		var rid := GameState.delve.current_ruin_id if GameState.delve != null else "chalk_foundations"
		var biome := String(DelveTracker.get_ruin_def(rid).get("biome", rid))
		if biome == "singing_ossuary":
			_sky_mat.sky_top_color = Color(0.045, 0.028, 0.078)
			_sky_mat.sky_horizon_color = Color(0.14, 0.10, 0.24)
			_sky_mat.ground_horizon_color = Color(0.08, 0.05, 0.14)
			env.ambient_light_color = Color(0.22, 0.16, 0.32)
			env.ambient_light_energy = 0.18
			env.tonemap_exposure = 1.00
			env.fog_light_color = Color(0.07, 0.045, 0.12)
			env.fog_density = 0.018
			_dir_light.light_color = Color(0.76, 0.62, 0.96)
			_dir_light.light_energy = 0.19
			if _vista_mesh != null:
				_vista_mesh.visible = true
			_update_vista_backdrop("res://assets/textures/vista_citadel_chasm.jpg", Color(0.46, 0.36, 0.62))
		elif biome == "kiln_shaft":
			_sky_mat.sky_top_color = Color(0.06, 0.028, 0.018)
			_sky_mat.sky_horizon_color = Color(0.18, 0.09, 0.05)
			_sky_mat.ground_horizon_color = Color(0.11, 0.05, 0.03)
			env.ambient_light_color = Color(0.28, 0.15, 0.09)
			env.ambient_light_energy = 0.18
			env.tonemap_exposure = 1.00
			env.fog_light_color = Color(0.10, 0.045, 0.025)
			env.fog_density = 0.018
			_dir_light.light_color = Color(1.0, 0.68, 0.42)
			_dir_light.light_energy = 0.21
			if _vista_mesh != null:
				_vista_mesh.visible = true
			_update_vista_backdrop("res://assets/textures/vista_citadel_chasm.jpg", Color(0.62, 0.36, 0.24))
		elif floor_number >= 5 or biome in ["sluice_vaults", "sunken_spillway"]:
			# Deep Stratum / Sluice Vaults / Sunken Spillway: verdigris-emerald abyssal aqueduct atmosphere!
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

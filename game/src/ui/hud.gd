extends CanvasLayer
class_name MobileHUD
## Landscape two-thumb Android HUD: safe-area aware layout, left virtual stick,
## right primary attack + 4 active skills, refillable flasks, and live diagnostics.

signal interact_requested
signal travel_requested(floor_number: int)
signal title_menu_requested
signal camera_orbit_changed(dir: float)
signal camera_step_requested(deg: float)
signal camera_reset_requested
signal npc_quest_state_changed

var player: Node

var _root: Control
var _joystick: ThumbJoystick
var _primary_btn: SkillButton
var _skill_buttons: Array[SkillButton] = []

var _hp_bar: ProgressBar
var _en_bar: ProgressBar
var _info_label: Label
var _fps_label: Label
var _toast_label: Label
var _lore_card: PanelContainer
var _hp_flask_btn: Button
var _en_flask_btn: Button
var _tonic_buttons: Dictionary = {}
var _buff_strip: Label
var _minimap: DungeonMinimap
var _toast_timer: float = 0.0
var _toast_priority: int = 0
var _xp_bar: ProgressBar
var _gold_label: Label
var _char_btn: Button
var _menu_btn: Button
var _level_btn: Button
var _gear_btn: Button
var _cam_left_btn: Button
var _cam_reset_btn: Button
var _cam_right_btn: Button
var _cam_hold_touch: int = -1
var _cam_hold_dir: float = 0.0
var _cam_hold_time: float = 0.0
var _last_bag_count: int = 0
var _modal: CharacterModal
var _anchor_panel: AnchorPanel
var _quest_tracker: QuestTracker
var _dialogue_modal: NpcDialogueModal
var _world_map_modal: WorldMapModal
var _interact_btn: Button
var _boss_box: VBoxContainer
var _boss_name: Label
var _boss_subtitle: Label
var _boss_bar: ProgressBar
var _fade: ColorRect
var _pressed_btn: Button
var _pressed_btn_touch: int = -1
var _clock: float = 0.0
# skill_id -> _clock time its cooldown ends, so swapping skills cannot reset cooldowns
var _cooldown_ends: Dictionary = {}

## Progression messages outrank combat feedback, which would otherwise replace them at once.
enum ToastPriority { COMBAT, PICKUP, LEVEL }


func setup(p_player: Node) -> void:
	player = p_player
	player.connect("skill_cast_feedback", show_toast)
	_build_ui()
	_sync_stats()
	_sync_flasks()
	_sync_progression()
	GameState.progression_changed.connect(_sync_progression)
	GameState.leveled_up.connect(_on_leveled_up)
	# Deferred: the skill that caused it only starts its own cooldown after this returns.
	GameState.cooldowns_cut.connect(_on_cooldowns_cut, CONNECT_DEFERRED)
	GameState.skill_unlocked.connect(_on_skill_unlocked)
	GameState.loadout_changed.connect(_sync_loadout)
	GameState.inventory_changed.connect(_sync_inventory)
	GameState.inventory.equipment_changed.connect(func() -> void:
		if is_instance_valid(_primary_btn):
			_primary_btn.refresh_weapon_style()
	)
	_sync_inventory()
	GameState.gold_changed.connect(_sync_gold)
	_sync_gold()
	GameState.buffs_changed.connect(_sync_tonics_and_buffs)
	_sync_tonics_and_buffs()
	GameState.stats_changed.connect(_sync_stats)
	GameState.flasks_changed.connect(_sync_flasks)
	GameState.skill_xp_gained.connect(_on_skill_xp_gained)


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Left-third floating virtual joystick touch zone
	_joystick = ThumbJoystick.new()
	_joystick.anchor_left = 0.0
	_joystick.anchor_right = 0.42
	_joystick.anchor_top = 0.25
	_joystick.anchor_bottom = 1.0
	_joystick.offset_left = 0.0
	_joystick.offset_right = 0.0
	_joystick.offset_top = 0.0
	_joystick.offset_bottom = 0.0
	_joystick.vector_changed.connect(func(v: Vector2) -> void:
		if is_instance_valid(player):
			player.external_move_vector = v
	)
	_root.add_child(_joystick)

	# Top-left character & stratum status panel
	var top_left := VBoxContainer.new()
	top_left.position = Vector2(24.0, 18.0)
	top_left.custom_minimum_size = Vector2(310.0, 96.0)
	top_left.add_theme_constant_override("separation", 5)
	_root.add_child(top_left)

	_info_label = Label.new()
	_info_label.add_theme_font_size_override("font_size", 14)
	_info_label.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	_info_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
	_info_label.add_theme_constant_override("shadow_offset_x", 1)
	_info_label.add_theme_constant_override("shadow_offset_y", 1)
	top_left.add_child(_info_label)

	_hp_bar = _make_bar(Color(0.76, 0.22, 0.22), Color(0.14, 0.08, 0.09, 0.85))
	top_left.add_child(_hp_bar)

	_en_bar = _make_bar(Color(0.28, 0.68, 0.78), Color(0.08, 0.12, 0.16, 0.85))
	top_left.add_child(_en_bar)

	_xp_bar = _make_bar(Color(0.86, 0.68, 0.30), Color(0.13, 0.11, 0.07, 0.85))
	_xp_bar.custom_minimum_size.y = 7.0
	top_left.add_child(_xp_bar)

	_gold_label = UiKit.label("", 15, GroundGold3D.COLOR)
	_gold_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
	_gold_label.add_theme_constant_override("shadow_offset_x", 1)
	_gold_label.add_theme_constant_override("shadow_offset_y", 1)
	top_left.add_child(_gold_label)

	_buff_strip = UiKit.label("", 13, Color(0.55, 0.92, 1.0))
	top_left.add_child(_buff_strip)

	# Compact Strata Tonic quick-use pills right below top-left vitals
	var tonic_row := HBoxContainer.new()
	tonic_row.add_theme_constant_override("separation", 6)
	top_left.add_child(tonic_row)
	for tid: String in ["stone_skin", "resonance_surge", "piercing_sight", "grand_elixir"]:
		var tdef := DataLoader.get_tonic_def(tid)
		var col := Color(String(tdef.get("color_hex", "#d99a56")))
		var tb := _make_flask_button(String(tdef.get("short_label", tid)), col)
		tb.custom_minimum_size = Vector2(78.0, 34.0)
		tb.add_theme_font_size_override("font_size", 11)
		tb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tonic_row.add_child(tb)
		_tonic_buttons[tid] = tb

	# Top-right diagnostics (FPS + touch/desktop hint) for M0 smoke test
	_fps_label = Label.new()
	_fps_label.anchor_left = 1.0
	_fps_label.anchor_right = 1.0
	_fps_label.offset_left = -300.0
	_fps_label.offset_right = -24.0
	_fps_label.offset_top = 18.0
	_fps_label.offset_bottom = 66.0
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.add_theme_font_size_override("font_size", 13)
	_fps_label.add_theme_color_override("font_color", Color(0.68, 0.74, 0.78))
	_root.add_child(_fps_label)

	# Top-right menu buttons. Touches are read in _input(), not through Button.pressed,
	# because Godot only emulates the mouse for the first finger and the left thumb
	# usually owns that one.
	var menu_box := HBoxContainer.new()
	menu_box.anchor_left = 1.0
	menu_box.anchor_right = 1.0
	menu_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	menu_box.offset_left = -24.0
	menu_box.offset_right = -24.0
	menu_box.offset_top = 64.0
	menu_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_box.add_theme_constant_override("separation", 10)
	_root.add_child(menu_box)

	_level_btn = _make_flask_button("LEVEL UP", Color(1.0, 0.82, 0.36))
	_level_btn.custom_minimum_size = Vector2(138.0, 48.0)
	_level_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_box.add_child(_level_btn)

	_char_btn = _make_flask_button("CHAR", Color(0.76, 0.68, 0.52))
	_char_btn.custom_minimum_size = Vector2(82.0, 48.0)
	_char_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_box.add_child(_char_btn)

	_menu_btn = _make_flask_button("SKILLS", Color(0.52, 0.72, 0.82))
	_menu_btn.custom_minimum_size = Vector2(92.0, 48.0)
	_menu_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_box.add_child(_menu_btn)

	_gear_btn = _make_flask_button("GEAR", Color(0.62, 0.66, 0.72))
	_gear_btn.custom_minimum_size = Vector2(104.0, 48.0)
	_gear_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_box.add_child(_gear_btn)

	# Translucent fog-of-war Dungeon Minimap anchored top-right below menu buttons (tap to expand!)
	_minimap = DungeonMinimap.new()
	_minimap.anchor_left = 1.0
	_minimap.anchor_right = 1.0
	_minimap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_minimap.offset_left = -202.0
	_minimap.offset_right = -24.0
	_minimap.offset_top = 122.0
	_minimap.offset_bottom = 256.0
	_root.add_child(_minimap)

	# Sleek compact 360° camera-orbit buttons tucked right under the minimap!
	var cam_box := HBoxContainer.new()
	cam_box.anchor_left = 1.0
	cam_box.anchor_right = 1.0
	cam_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	cam_box.offset_left = -202.0
	cam_box.offset_right = -24.0
	cam_box.offset_top = 262.0
	cam_box.offset_bottom = 296.0
	cam_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cam_box.add_theme_constant_override("separation", 6)
	_root.add_child(cam_box)

	_cam_left_btn = _make_flask_button("<", Color(0.68, 0.76, 0.84))
	_cam_left_btn.custom_minimum_size = Vector2(54.0, 34.0)
	_cam_left_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cam_box.add_child(_cam_left_btn)

	_cam_reset_btn = _make_flask_button("CAM", Color(0.84, 0.76, 0.56))
	_cam_reset_btn.custom_minimum_size = Vector2(58.0, 34.0)
	_cam_reset_btn.add_theme_font_size_override("font_size", 11)
	_cam_reset_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cam_box.add_child(_cam_reset_btn)

	_cam_right_btn = _make_flask_button(">", Color(0.68, 0.76, 0.84))
	_cam_right_btn.custom_minimum_size = Vector2(54.0, 34.0)
	_cam_right_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cam_box.add_child(_cam_right_btn)

	# Top-center transient Skill XP / cast feedback toast
	_toast_label = Label.new()
	_toast_label.anchor_left = 0.34
	_toast_label.anchor_right = 0.78
	_toast_label.offset_top = 20.0
	_toast_label.offset_bottom = 48.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.text = "Left Stick / WASD to Move  ·  Tap or Drag Skills"
	_toast_label.add_theme_color_override("font_color", Color(0.84, 0.82, 0.76, 0.85))
	_root.add_child(_toast_label)

	# Bottom-right ergonomic two-thumb skill arc container
	var skill_cluster := Control.new()
	skill_cluster.anchor_left = 1.0
	skill_cluster.anchor_right = 1.0
	skill_cluster.anchor_top = 1.0
	skill_cluster.anchor_bottom = 1.0
	skill_cluster.offset_left = -360.0
	skill_cluster.offset_right = -22.0
	skill_cluster.offset_top = -300.0
	skill_cluster.offset_bottom = -18.0
	skill_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(skill_cluster)

	# Large Primary Attack button anchored near right thumb rest
	_primary_btn = _create_skill_button(GameState.primary_skill_id, true)
	_primary_btn.position = Vector2(218.0, 170.0)
	skill_cluster.add_child(_primary_btn)

	# 4 Active Skill buttons curved around primary attack
	var arc_positions: Array[Vector2] = [
		Vector2(118.0, 198.0),
		Vector2(106.0, 108.0),
		Vector2(168.0, 42.0),
		Vector2(252.0, 56.0),
	]
	_skill_buttons.clear()
	for i in range(min(4, GameState.active_skill_slots.size())):
		var btn := _create_skill_button(GameState.active_skill_slots[i], false)
		btn.position = arc_positions[i]
		skill_cluster.add_child(btn)
		_skill_buttons.append(btn)

	# Refillable Flask pills tucked just left of skill cluster
	var flask_box := HBoxContainer.new()
	flask_box.position = Vector2(-24.0, 212.0)
	flask_box.add_theme_constant_override("separation", 8)
	skill_cluster.add_child(flask_box)

	_hp_flask_btn = _make_flask_button("HP 3", Color(0.72, 0.24, 0.24))
	_hp_flask_btn.pressed.connect(func() -> void:
		if GameState.use_health_flask():
			show_toast("Drank Health Flask", Color(0.92, 0.44, 0.40))
	)
	flask_box.add_child(_hp_flask_btn)

	_en_flask_btn = _make_flask_button("EN 2", Color(0.26, 0.62, 0.74))
	_en_flask_btn.pressed.connect(func() -> void:
		if GameState.use_energy_flask():
			show_toast("Drank Energy Flask", Color(0.44, 0.84, 0.94))
	)
	flask_box.add_child(_en_flask_btn)

	# Context button for stairs and anchors, between the two thumbs
	_interact_btn = _make_flask_button("", Color(1.0, 0.78, 0.38))
	_interact_btn.anchor_left = 0.5
	_interact_btn.anchor_right = 0.5
	_interact_btn.anchor_top = 1.0
	_interact_btn.anchor_bottom = 1.0
	_interact_btn.offset_left = -110.0
	_interact_btn.offset_right = 110.0
	_interact_btn.offset_top = -168.0
	_interact_btn.offset_bottom = -104.0
	_interact_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_btn.visible = false
	_root.add_child(_interact_btn)

	_boss_box = VBoxContainer.new()
	_boss_box.anchor_left = 0.36
	_boss_box.anchor_right = 0.64
	_boss_box.offset_top = 54.0
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.visible = false
	_root.add_child(_boss_box)
	_boss_name = UiKit.label("", 17, Color(0.62, 0.93, 1.0))
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(_boss_name)
	_boss_subtitle = UiKit.label("", 13, UiKit.DIM)
	_boss_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(_boss_subtitle)
	_boss_bar = _make_bar(Color(0.30, 0.80, 0.92), Color(0.06, 0.09, 0.12, 0.9))
	_boss_bar.max_value = 1.0
	_boss_bar.step = 0.0
	_boss_box.add_child(_boss_bar)

	_fade = ColorRect.new()
	_fade.color = Color(0.01, 0.015, 0.025)
	_fade.modulate.a = 0.0
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

	_anchor_panel = AnchorPanel.new()
	_anchor_panel.name = "AnchorPanel"
	_anchor_panel.travel_requested.connect(travel_requested.emit)
	add_child(_anchor_panel)

	_quest_tracker = QuestTracker.new()
	_quest_tracker.name = "QuestTracker"
	_quest_tracker.setup(GameState.delve)
	add_child(_quest_tracker)

	_modal = CharacterModal.new()
	_modal.name = "CharacterModal"
	_modal.title_menu_requested.connect(title_menu_requested.emit)
	add_child(_modal)

	_dialogue_modal = NpcDialogueModal.new()
	_dialogue_modal.name = "NpcDialogueModal"
	_dialogue_modal.quest_state_changed.connect(npc_quest_state_changed.emit)
	add_child(_dialogue_modal)

	_world_map_modal = WorldMapModal.new()
	_world_map_modal.name = "WorldMapModal"
	add_child(_world_map_modal)


func _create_skill_button(skill_id: String, is_primary: bool) -> SkillButton:
	var btn := SkillButton.new()
	btn.configure(skill_id, is_primary)
	btn.aim_started.connect(func(sid: String) -> void:
		if is_instance_valid(player):
			player.start_aim(sid)
	)
	btn.aim_updated.connect(func(_sid: String, dir: Vector2, strength: float) -> void:
		if is_instance_valid(player):
			player.update_aim(dir, strength)
	)
	btn.aim_canceled.connect(func(_sid: String) -> void:
		if is_instance_valid(player):
			player.cancel_aim()
	)
	btn.cast_requested.connect(func(sid: String, dir: Vector2, dragged: bool) -> void:
		if is_instance_valid(player) and player.cast_skill(sid, dir, dragged):
			btn.trigger_cooldown()
	)
	return btn


func _make_bar(fill_col: Color, bg_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(240.0, 14.0)
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_col
	bg.corner_radius_top_left = 3
	bg.corner_radius_top_right = 3
	bg.corner_radius_bottom_left = 3
	bg.corner_radius_bottom_right = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.corner_radius_top_left = 3
	fill.corner_radius_top_right = 3
	fill.corner_radius_bottom_left = 3
	fill.corner_radius_bottom_right = 3
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _make_flask_button(text_label: String, tint: Color) -> Button:
	var b := Button.new()
	b.text = text_label
	b.custom_minimum_size = Vector2(58.0, 44.0)
	b.focus_mode = Control.FOCUS_NONE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(tint.r * 0.35, tint.g * 0.35, tint.b * 0.35, 0.88)
	style.border_color = tint
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", style)
	b.add_theme_stylebox_override("hover", style)
	b.add_theme_stylebox_override("pressed", style)
	return b


func open_modal(tab: CharacterModal.Tab) -> void:
	if _modal.visible or _anchor_panel.visible or (_dialogue_modal != null and _dialogue_modal.visible):
		return
	_release_touches()
	_modal.open(tab)


func open_anchor_panel() -> void:
	if _modal.visible or _anchor_panel.visible or (_dialogue_modal != null and _dialogue_modal.visible):
		return
	_release_touches()
	_anchor_panel.open()


func open_crew_dialogue(
	member: Dictionary,
	story_line: String = "",
	service_label: String = "",
	service_cb: Callable = Callable()
) -> void:
	if _modal.visible or _anchor_panel.visible or (_dialogue_modal != null and _dialogue_modal.visible):
		return
	_release_touches()
	_dialogue_modal.open_crew_member(member, GameState.delve, story_line, service_label, service_cb)


func open_story_dialogue(
	speaker: String,
	role: String,
	accent: Color,
	dialogue_lines: Array[String],
	lead_card: Dictionary = {},
	service_label: String = "",
	service_cb: Callable = Callable(),
	secondary_label: String = "",
	secondary_cb: Callable = Callable()
) -> void:
	if _modal.visible or _anchor_panel.visible or (_dialogue_modal != null and _dialogue_modal.visible):
		return
	_release_touches()
	_dialogue_modal.open_story_npc(
		speaker, role, accent, dialogue_lines, lead_card, service_label, service_cb, secondary_label, secondary_cb
	)


## Orin asks before taking the gold.
func open_respec() -> void:
	var cost := GameState.get_respec_cost()
	var points := GameState.get_spent_feat_points()
	var line := "If you want to rethink your training, I can help you reset all %d spent feat points for %dg. You'll keep your skills and levels, of course." % [points, cost]
	var label := "FORGET FEATS · %dg" % cost
	if points == 0:
		line = "You haven't spent any feat points yet, so there's nothing to reset right now. Come back if you ever want to try a different build."
		label = ""
	elif GameState.gold < cost:
		line = "The materials and archive ink for a reset cost %dg, and you only have %dg on you right now. Come back once you've gathered a bit more coin." % [cost, GameState.gold]
		label = ""
	open_story_dialogue("Archivist Orin", "Relearn Feats", Color(0.95, 0.86, 0.60), [line], {}, label, _respec)


func _respec() -> void:
	if GameState.respec_feats():
		SaveManager.auto_save()
		AudioManager.play_sfx("crucible_transmute", 0.03, -3.0)
		open_modal(CharacterModal.Tab.FEATS)


## Call right after open_story_dialogue() for someone who also gives town quests.
func show_town_quests(npc_id: String) -> void:
	if _dialogue_modal != null and _dialogue_modal.visible:
		_dialogue_modal.show_town_quests(npc_id)


func open_tutorial_briefing(
	title: String,
	subtitle: String,
	accent: Color,
	sections: Array[Dictionary],
	button_label: String = "UNDERSTOOD",
	on_close: Callable = Callable()
) -> void:
	if _dialogue_modal == null:
		return
	_release_touches()
	_dialogue_modal.open_tutorial_briefing(title, subtitle, accent, sections, button_label, on_close)


func close_dialogue() -> void:
	if is_instance_valid(_dialogue_modal):
		_dialogue_modal.close_modal()


func set_floor_map(floor_map: StratumFloor) -> void:
	if is_instance_valid(_minimap):
		_minimap.set_floor(floor_map, player as Node3D)


func open_survey_board() -> void:
	_release_touches()
	if is_instance_valid(_quest_tracker):
		_quest_tracker.open_survey_board()


func open_guild_crew() -> void:
	_release_touches()
	if is_instance_valid(_quest_tracker):
		_quest_tracker.open_guild_crew()


func open_world_map() -> void:
	if _modal.visible or _anchor_panel.visible or (_dialogue_modal != null and _dialogue_modal.visible):
		return
	if is_instance_valid(_world_map_modal):
		_release_touches()
		_world_map_modal.open(_minimap.floor_map, player as Node3D)


## Opening a menu pauses the game, which hides finger lifts from these controls.
func _release_touches() -> void:
	_joystick.cancel_touch()
	_primary_btn.cancel_touch()
	for btn in _skill_buttons:
		btn.cancel_touch()


## Shows the context button with this text, or hides it for "".
func set_interaction(prompt: String) -> void:
	_interact_btn.visible = not prompt.is_empty()
	_interact_btn.text = prompt


func show_boss(boss_name: String, health_ratio: float, subtitle: String = "") -> void:
	_boss_box.visible = true
	_boss_name.text = boss_name
	_boss_subtitle.text = subtitle
	_boss_subtitle.visible = not subtitle.is_empty()
	_boss_bar.value = health_ratio


func hide_boss() -> void:
	_boss_box.visible = false


func fade_to(alpha: float, seconds: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", alpha, seconds)
	await tween.finished


## True when a HUD control owns this point, so world taps should ignore it.
func blocks_touch(canvas_pos: Vector2) -> bool:
	if _primary_btn.contains_canvas_point(canvas_pos):
		return true
	for btn in _skill_buttons:
		if btn.contains_canvas_point(canvas_pos):
			return true
	for control: Control in [_hp_flask_btn, _en_flask_btn]:
		if control.get_global_rect().has_point(canvas_pos):
			return true
	if is_instance_valid(_minimap) and _minimap.is_visible_in_tree() and _minimap.get_global_rect().has_point(canvas_pos):
		return true
	if is_instance_valid(_quest_tracker) and _quest_tracker.blocks_touch(canvas_pos):
		return true
	return _menu_button_at(canvas_pos) != null


func _menu_button_at(canvas_pos: Vector2) -> Button:
	var btns: Array[Button] = [_level_btn, _char_btn, _menu_btn, _gear_btn, _interact_btn, _cam_left_btn, _cam_reset_btn, _cam_right_btn]
	for tid: String in _tonic_buttons:
		btns.append(_tonic_buttons[tid])
	for btn: Button in btns:
		if is_instance_valid(btn) and btn.is_visible_in_tree() and btn.get_global_rect().grow(6.0).has_point(canvas_pos):
			return btn
	return null


func _input(event: InputEvent) -> void:
	# Support both touchscreen (multi-touch!) and desktop mouse clicks on the camera buttons
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var hit := _menu_button_at(mb.position)
			if mb.pressed:
				if hit == _cam_left_btn:
					_cam_hold_dir = -1.0
					_cam_hold_time = 0.0
					camera_orbit_changed.emit(-1.0)
					return
				elif hit == _cam_right_btn:
					_cam_hold_dir = 1.0
					_cam_hold_time = 0.0
					camera_orbit_changed.emit(1.0)
					return
				elif hit == _cam_reset_btn:
					camera_reset_requested.emit()
					return
			elif _cam_hold_dir != 0.0 and _cam_hold_touch == -1:
				var was_tap := _cam_hold_time < 0.22
				var dir := _cam_hold_dir
				_cam_hold_dir = 0.0
				camera_orbit_changed.emit(0.0)
				if was_tap:
					camera_step_requested.emit(dir * 45.0)
				return

	var touch := event as InputEventScreenTouch
	if touch == null:
		return
	if touch.pressed:
		if is_instance_valid(_minimap) and _minimap.is_visible_in_tree() and _minimap.get_global_rect().has_point(touch.position):
			open_world_map()
			return
		var hit_btn := _menu_button_at(touch.position)
		if hit_btn == _cam_left_btn or hit_btn == _cam_right_btn:
			_cam_hold_touch = touch.index
			_cam_hold_dir = -1.0 if hit_btn == _cam_left_btn else 1.0
			_cam_hold_time = 0.0
			camera_orbit_changed.emit(_cam_hold_dir)
			return
		if hit_btn == _cam_reset_btn:
			camera_reset_requested.emit()
			return
		if _pressed_btn == null:
			_pressed_btn = hit_btn
			_pressed_btn_touch = touch.index
	elif touch.index == _cam_hold_touch:
		var was_tap := _cam_hold_time < 0.22
		var dir := _cam_hold_dir
		_cam_hold_touch = -1
		_cam_hold_dir = 0.0
		camera_orbit_changed.emit(0.0)
		if was_tap:
			camera_step_requested.emit(dir * 45.0)
	elif _pressed_btn != null and touch.index == _pressed_btn_touch:
		var released_on := _menu_button_at(touch.position)
		var pressed_btn := _pressed_btn
		_pressed_btn = null
		_pressed_btn_touch = -1
		if released_on == pressed_btn and pressed_btn == _interact_btn:
			interact_requested.emit.call_deferred()
		elif released_on == pressed_btn:
			for tid: String in _tonic_buttons:
				if pressed_btn == _tonic_buttons[tid]:
					_activate_tonic(tid)
					return
			var tab := CharacterModal.Tab.LOADOUT
			if pressed_btn == _level_btn or pressed_btn == _char_btn:
				tab = CharacterModal.Tab.CHARACTER
			elif pressed_btn == _gear_btn:
				tab = CharacterModal.Tab.GEAR
			open_modal.call_deferred(tab)


func _process(delta: float) -> void:
	_clock += delta
	if _cam_hold_dir != 0.0:
		_cam_hold_time += delta
	if _level_btn.visible:
		_level_btn.self_modulate = Color.WHITE * (1.0 + 0.25 * sin(_clock * 4.5))
		_level_btn.self_modulate.a = 1.0
	_fps_label.text = "%d FPS · %s\nM3 Stratum Descent" % [
		Engine.get_frames_per_second(),
		RenderingServer.get_current_rendering_method().to_upper(),
	]
	if _toast_timer > 0.0:
		_toast_timer -= delta
		_toast_label.modulate.a = clampf(_toast_timer * 1.4, 0.0, 1.0)
		if _toast_timer <= 0.0:
			_toast_priority = ToastPriority.COMBAT


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	match ke.keycode:
		KEY_SPACE:
			_trigger_button_keyboard(_primary_btn)
		KEY_1:
			if _skill_buttons.size() >= 1:
				_trigger_button_keyboard(_skill_buttons[0])
		KEY_2:
			if _skill_buttons.size() >= 2:
				_trigger_button_keyboard(_skill_buttons[1])
		KEY_3:
			if _skill_buttons.size() >= 3:
				_trigger_button_keyboard(_skill_buttons[2])
		KEY_4:
			if _skill_buttons.size() >= 4:
				_trigger_button_keyboard(_skill_buttons[3])
		KEY_Q:
			GameState.use_health_flask()
		KEY_E:
			GameState.use_energy_flask()
		KEY_X:
			if _interact_btn.visible:
				interact_requested.emit()
		KEY_C:
			open_modal(CharacterModal.Tab.CHARACTER)
		KEY_L:
			open_modal(CharacterModal.Tab.LOADOUT)
		KEY_I:
			open_modal(CharacterModal.Tab.GEAR)
		KEY_M:
			open_world_map()
		KEY_5:
			_activate_tonic("stone_skin")
		KEY_6:
			_activate_tonic("resonance_surge")
		KEY_7:
			_activate_tonic("piercing_sight")
		KEY_8:
			_activate_tonic("grand_elixir")
		KEY_BRACKETLEFT:
			camera_step_requested.emit(-45.0)
		KEY_BRACKETRIGHT:
			camera_step_requested.emit(45.0)
		KEY_BACKSPACE:
			camera_reset_requested.emit()


func _trigger_button_keyboard(btn: SkillButton) -> void:
	if is_instance_valid(btn) and btn.is_ready() and is_instance_valid(player):
		if player.cast_skill(btn.skill_id, Vector2.ZERO, false):
			btn.trigger_cooldown()


func _sync_stats() -> void:
	if is_instance_valid(_hp_bar):
		_hp_bar.max_value = GameState.max_health
		_hp_bar.value = GameState.health
	if is_instance_valid(_en_bar):
		_en_bar.max_value = GameState.max_energy
		_en_bar.value = GameState.energy


func _sync_flasks() -> void:
	if is_instance_valid(_hp_flask_btn):
		_hp_flask_btn.text = "HP %d" % GameState.health_flask_charges
	if is_instance_valid(_en_flask_btn):
		_en_flask_btn.text = "EN %d" % GameState.energy_flask_charges


func _sync_progression() -> void:
	var zone_name := GameState.current_stratum_name
	_info_label.text = "%s Lv.%d  ·  %s" % [
		GameState.active_class_id.to_upper(), GameState.character_level, zone_name
	]
	_xp_bar.max_value = GameState.character_xp_needed
	_xp_bar.value = GameState.character_xp
	var points := GameState.get_spendable_points()
	_level_btn.visible = points > 0
	_level_btn.text = "LEVEL UP  +%d" % points


func _sync_inventory() -> void:
	var bag := GameState.inventory.bag
	_gear_btn.text = "GEAR  %d/%d" % [bag.size(), Inventory.BAG_SIZE]
	# The modal pauses the game, so a bag that grows during play means a ground pickup.
	if bag.size() > _last_bag_count and not get_tree().paused:
		show_toast("Found %s" % bag.back()["name"], ItemText.rarity_color(bag.back()), ToastPriority.PICKUP)
	_last_bag_count = bag.size()


func _sync_gold() -> void:
	_gold_label.text = "%dg · %d Shards" % [GameState.gold, GameState.inventory.shards]


func _activate_tonic(tonic_id: String) -> void:
	if GameState.use_tonic(tonic_id):
		var tdef := DataLoader.get_tonic_def(tonic_id)
		AudioManager.play_sfx("skill_guard", 0.06, -4.0)
		show_toast("Drank %s!" % String(tdef.get("name", tonic_id)), Color(String(tdef.get("color_hex", "#ffffff"))), ToastPriority.PICKUP)


func _sync_tonics_and_buffs() -> void:
	for tid: String in _tonic_buttons:
		var btn: Button = _tonic_buttons[tid]
		var count := GameState.get_tonic_count(tid)
		var tdef := DataLoader.get_tonic_def(tid)
		btn.visible = count > 0
		btn.text = "%s %d" % [String(tdef.get("short_label", tid)), count]
	if is_instance_valid(_buff_strip):
		var parts: PackedStringArray = []
		for b: Dictionary in GameState.active_buffs:
			parts.append("%s %ds" % [String(b["label"]), ceili(float(b["remaining"]))])
		var blessing := DataLoader.get_blessing_def(GameState.camp_blessing)
		if not blessing.is_empty():
			parts.append(String(blessing["name"]))
		var anomaly := StrataAnomalies.get_def(GameState.floor_anomaly)
		if not anomaly.is_empty():
			parts.append(String(anomaly["name"]))
		_buff_strip.text = "  ·  ".join(parts)
		_buff_strip.visible = not parts.is_empty()


func _sync_loadout() -> void:
	if is_instance_valid(_primary_btn):
		if _primary_btn.skill_id != GameState.primary_skill_id:
			_primary_btn.configure(GameState.primary_skill_id, true)
		else:
			_primary_btn.refresh_weapon_style()
			_primary_btn.refresh_rune()
	for btn in _skill_buttons:
		if not btn.skill_id.is_empty():
			_cooldown_ends[btn.skill_id] = _clock + btn.get_cooldown_left()
	for i in range(_skill_buttons.size()):
		var skill_id := GameState.active_skill_slots[i]
		if _skill_buttons[i].skill_id == skill_id:
			_skill_buttons[i].refresh_rune()
			continue
		_skill_buttons[i].configure(skill_id, false)
		_skill_buttons[i].resume_cooldown(float(_cooldown_ends.get(skill_id, 0.0)) - _clock)


func _on_leveled_up(level: int) -> void:
	show_toast("LEVEL %d  ·  Spend your points" % level, Color(1.0, 0.84, 0.40), ToastPriority.LEVEL)


func _on_cooldowns_cut(skills: Array, seconds: float) -> void:
	for btn: SkillButton in _skill_buttons + [_primary_btn]:
		if skills.is_empty() or skills.has(btn.skill_id):
			btn.cut_cooldown(seconds)


func _on_skill_unlocked(skill_id: String, equipped_slot: int) -> void:
	var sdef := DataLoader.get_skill_def(skill_id)
	var message := "Learned %s" % String(sdef.get("name", skill_id))
	var missing := GameState.get_missing_requirements(skill_id)
	if equipped_slot >= 0:
		message += "  ·  Equipped in slot %d" % (equipped_slot + 1)
	elif not missing.is_empty():
		message += "  ·  Needs %s to equip" % missing
	else:
		message += "  ·  Equip it from Loadout"
	show_toast(message, Color(String(sdef.get("color_hex", "#6fe6f2"))), ToastPriority.PICKUP)


func _on_skill_xp_gained(skill_id: String, rank: int, _xp: int, _needed: int, ranked_up: bool) -> void:
	if is_instance_valid(_primary_btn) and _primary_btn.skill_id == skill_id:
		_primary_btn.refresh_xp()
	for btn in _skill_buttons:
		if btn.skill_id == skill_id:
			btn.refresh_xp()
	if ranked_up:
		var sdef := DataLoader.get_skill_def(skill_id)
		var new_runes := GameState.get_newly_unlocked_runes(skill_id, rank)
		if not new_runes.is_empty():
			var rname := String(new_runes[0].get("name", "Rune"))
			show_toast(
				"SKILL RANK %d · %s unlocked Rune: %s! (Open SKILLS)" % [rank, String(sdef.get("name", skill_id)), rname],
				Color(String(new_runes[0].get("color_hex", "#ffd870"))),
				ToastPriority.LEVEL
			)
		else:
			show_toast("SKILL RANK UP! %s -> Rank %d" % [String(sdef.get("name", skill_id)), rank], Color(1.0, 0.88, 0.45), ToastPriority.PICKUP)


func show_toast(message: String, accent: Color, priority: int = ToastPriority.COMBAT) -> void:
	if _toast_timer > 0.0 and priority < _toast_priority:
		return
	_toast_priority = priority
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", accent)
	_toast_label.modulate.a = 1.0
	_toast_timer = 3.2


## A small card with a line of story, clear of the buttons. It fades by itself and never
## catches a touch.
func show_lore(title: String, text: String) -> void:
	if is_instance_valid(_lore_card):
		_lore_card.queue_free()
	_lore_card = PanelContainer.new()
	_lore_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lore_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_lore_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_lore_card.offset_top = 128.0
	var style := UiKit.box(Color(0.05, 0.06, 0.085, 0.86), Color(0.66, 0.54, 0.32, 0.9), 1, 8)
	style.set_content_margin_all(14.0)
	_lore_card.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lore_card.add_child(column)
	for line: Array in [[title, 17, UiKit.GOLD], [text, 15, UiKit.TEXT]]:
		var label := UiKit.label(line[0], line[1], line[2])
		label.custom_minimum_size.x = 440.0
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	_root.add_child(_lore_card)
	var fade := _lore_card.create_tween()
	fade.tween_interval(6.0)
	fade.tween_property(_lore_card, "modulate:a", 0.0, 0.8)
	fade.tween_callback(_lore_card.queue_free)


## Displays the Stratum I completion summary overlay when ascending out of Floor 4.
func show_stratum_victory(on_return: Callable) -> void:
	var overlay := Control.new()
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.025, 0.04, 0.80)
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(580.0, 0.0)
	var style := UiKit.box(Color(0.07, 0.08, 0.11, 0.97), Color(0.95, 0.78, 0.36), 2, 12)
	style.set_content_margin_all(28.0)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)

	var is_s2 := GameState.current_floor >= 5
	var title := UiKit.label("STRATUM II CONQUERED" if is_s2 else "STRATUM I CONQUERED", 32, Color(0.44, 0.98, 0.72) if is_s2 else Color(1.0, 0.86, 0.44))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

	var sub := UiKit.label("Copper Root · Floors 5–8 Cleared" if is_s2 else "Chalk Foundations · Floors 1–4 Cleared", 16, Color(0.58, 0.88, 0.98))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)

	var next_line := "The copper sluices fall silent. Deeper strata stir beneath the bedrock." if is_s2 else "Stratum II — Copper Root awaits below."
	var body := UiKit.label(
		"The Stratum Guardian lies shattered in the pale dark.\n\n"
		+ "Delver Level %d  ·  %d Gold  ·  %d Shards\n" % [GameState.character_level, GameState.gold, GameState.inventory.shards]
		+ "Stash your relics at Chalkhead Camp before the next expedition.\n"
		+ next_line,
		15, Color(0.86, 0.84, 0.78)
	)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(body)

	var btn := UiKit.button("RETURN TO CHALKHEAD CAMP", Vector2(0.0, 62.0), 17)
	UiKit.set_highlight(btn, true)
	btn.pressed.connect(func() -> void:
		get_tree().paused = false
		overlay.queue_free()
		on_return.call()
	)
	col.add_child(btn)
	get_tree().paused = true

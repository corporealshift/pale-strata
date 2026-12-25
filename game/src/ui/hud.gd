extends CanvasLayer
class_name MobileHUD
## Landscape two-thumb Android HUD: safe-area aware layout, left virtual stick,
## right primary attack + 4 active skills, refillable flasks, and live diagnostics.

var player: PlayerController

var _root: Control
var _joystick: ThumbJoystick
var _primary_btn: SkillButton
var _skill_buttons: Array[SkillButton] = []

var _hp_bar: ProgressBar
var _en_bar: ProgressBar
var _info_label: Label
var _fps_label: Label
var _toast_label: Label
var _hp_flask_btn: Button
var _en_flask_btn: Button
var _toast_timer: float = 0.0


func setup(p_player: PlayerController) -> void:
	player = p_player
	player.skill_cast_feedback.connect(_show_toast)
	_build_ui()
	_sync_stats()
	_sync_flasks()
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
	_info_label.text = "DELVER Lv.1  ·  %s" % GameState.current_stratum_name
	_info_label.add_theme_font_size_override("font_size", 14)
	_info_label.add_theme_color_override("font_color", Color(0.92, 0.87, 0.76))
	top_left.add_child(_info_label)

	_hp_bar = _make_bar(Color(0.76, 0.22, 0.22), Color(0.14, 0.08, 0.09, 0.85))
	top_left.add_child(_hp_bar)

	_en_bar = _make_bar(Color(0.28, 0.68, 0.78), Color(0.08, 0.12, 0.16, 0.85))
	top_left.add_child(_en_bar)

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

	# Top-center transient Skill XP / cast feedback toast
	_toast_label = Label.new()
	_toast_label.anchor_left = 0.25
	_toast_label.anchor_right = 0.75
	_toast_label.offset_top = 20.0
	_toast_label.offset_bottom = 48.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 15)
	_toast_label.text = "Move: Left Stick / WASD  ·  Tap or Drag Skills (Space / 1-4)"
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
			_show_toast("Drank Health Flask", Color(0.92, 0.44, 0.40))
	)
	flask_box.add_child(_hp_flask_btn)

	_en_flask_btn = _make_flask_button("EN 2", Color(0.26, 0.62, 0.74))
	_en_flask_btn.pressed.connect(func() -> void:
		if GameState.use_energy_flask():
			_show_toast("Drank Energy Flask", Color(0.44, 0.84, 0.94))
	)
	flask_box.add_child(_en_flask_btn)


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


func _process(delta: float) -> void:
	_fps_label.text = "%d FPS · %s\nM0 Smoke Test" % [
		Engine.get_frames_per_second(),
		RenderingServer.get_current_rendering_method().to_upper(),
	]
	if _toast_timer > 0.0:
		_toast_timer -= delta
		_toast_label.modulate.a = clampf(_toast_timer * 1.4, 0.0, 1.0)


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


func _on_skill_xp_gained(skill_id: String, rank: int, _xp: int, _needed: int, ranked_up: bool) -> void:
	if is_instance_valid(_primary_btn) and _primary_btn.skill_id == skill_id:
		_primary_btn.refresh_xp()
	for btn in _skill_buttons:
		if btn.skill_id == skill_id:
			btn.refresh_xp()
	if ranked_up:
		var sdef := DataLoader.get_skill_def(skill_id)
		_show_toast("SKILL RANK UP! %s -> Rank %d" % [String(sdef.get("name", skill_id)), rank], Color(1.0, 0.88, 0.45))


func _show_toast(message: String, accent: Color) -> void:
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", accent)
	_toast_label.modulate.a = 1.0
	_toast_timer = 2.6

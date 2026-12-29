extends Control
class_name SkillButton
## Multi-touch circular skill button supporting quick tap (smart nearest target)
## AND press-and-drag aiming, with cooldown overlay and live Skill XP ring.

signal aim_started(skill_id: String)
signal aim_updated(skill_id: String, dir: Vector2, strength: float)
signal aim_canceled(skill_id: String)
signal cast_requested(skill_id: String, aim_dir: Vector2, was_dragged: bool)

@export var skill_id: String = ""
@export var is_primary: bool = false
@export var button_radius: float = 40.0
@export var drag_radius: float = 52.0

var _touch_index: int = -1
var _press_origin: Vector2 = Vector2.ZERO
var _drag_offset: Vector2 = Vector2.ZERO
var _was_dragged: bool = false
var _cooldown_left: float = 0.0
var _cooldown_total: float = 0.5
var _accent: Color = Color(0.95, 0.66, 0.29)
var _label: String = "SKILL"
var _rank: int = 1
var _xp_ratio: float = 0.0
var _last_has_energy: bool = true
var _rune_color: Color = Color(0, 0, 0, 0)
var _rune_tag: String = ""


func configure(p_skill_id: String, p_primary: bool = false) -> void:
	cancel_touch()
	_cooldown_left = 0.0
	skill_id = p_skill_id
	is_primary = p_primary
	button_radius = 48.0 if is_primary else 36.0
	custom_minimum_size = Vector2(button_radius * 2.0 + 10.0, button_radius * 2.0 + 10.0)
	size = custom_minimum_size
	var sdef := DataLoader.get_skill_def(skill_id)
	_label = String(sdef.get("short_label", skill_id.to_upper().substr(0, 5)))
	_accent = Color(String(sdef.get("color_hex", "#f2a94b")))
	if is_primary:
		refresh_weapon_style()
	refresh_xp()
	refresh_rune()
	queue_redraw()


func refresh_weapon_style() -> void:
	if not is_primary:
		return
	var wprof := WeaponProfiles.get_active_profile()
	_label = String(wprof.get("label", "CLEAVE"))
	_accent = Color(String(wprof.get("color_hex", "#f2a94b")))
	queue_redraw()


func refresh_xp() -> void:
	if skill_id.is_empty():
		_rank = 0
		_xp_ratio = 0.0
		return
	var st := GameState.get_skill_state(skill_id)
	_rank = int(st.get("rank", 1))
	var needed: float = maxf(1.0, float(st.get("xp_needed", 100)))
	_xp_ratio = clampf(float(st.get("xp", 0)) / needed, 0.0, 1.0)
	queue_redraw()


func refresh_rune() -> void:
	if skill_id.is_empty():
		_rune_color = Color(0, 0, 0, 0)
		_rune_tag = ""
		queue_redraw()
		return
	var rune := GameState.get_equipped_rune(skill_id)
	if rune.is_empty():
		_rune_color = Color(0, 0, 0, 0)
		_rune_tag = ""
	else:
		_rune_color = Color(String(rune.get("color_hex", "#ffd870")))
		var rname := String(rune.get("name", "Rune"))
		_rune_tag = rname.substr(0, 3).to_upper()
	queue_redraw()


func trigger_cooldown() -> void:
	_cooldown_total = GameState.get_skill_cooldown(skill_id)
	_cooldown_left = _cooldown_total
	queue_redraw()


func cut_cooldown(seconds: float) -> void:
	_cooldown_left = maxf(0.0, _cooldown_left - seconds)
	queue_redraw()


func get_cooldown_left() -> float:
	return _cooldown_left


## Restores a running cooldown after the loadout moved a skill to this button.
func resume_cooldown(seconds_left: float) -> void:
	if skill_id.is_empty() or seconds_left <= 0.0:
		return
	_cooldown_total = maxf(seconds_left, GameState.get_skill_cooldown(skill_id))
	_cooldown_left = seconds_left
	queue_redraw()


## Drops any held touch, e.g. when a modal pauses the game and the lift is never seen.
func cancel_touch() -> void:
	if _touch_index == -1:
		return
	_touch_index = -1
	_drag_offset = Vector2.ZERO
	_was_dragged = false
	aim_canceled.emit(skill_id)
	queue_redraw()


func contains_canvas_point(canvas_pos: Vector2) -> bool:
	var local_pt: Vector2 = get_global_transform_with_canvas().affine_inverse() * canvas_pos
	return local_pt.distance_to(size * 0.5) <= button_radius + 8.0


func is_ready() -> bool:
	return _cooldown_left <= 0.01


func _process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(0.0, _cooldown_left - delta)
		queue_redraw()
	if not skill_id.is_empty():
		var can_pay := GameState.energy + 0.01 >= GameState.get_skill_energy_cost(skill_id)
		if can_pay != _last_has_energy:
			_last_has_energy = can_pay
			queue_redraw()


func _input(event: InputEvent) -> void:
	if skill_id.is_empty():
		return
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		var local_pt: Vector2 = get_global_transform_with_canvas().affine_inverse() * ev.position
		var center := size * 0.5
		if ev.pressed:
			if _touch_index == -1 and local_pt.distance_to(center) <= button_radius + 8.0:
				if not is_ready():
					return
				_touch_index = ev.index
				_press_origin = local_pt
				_drag_offset = Vector2.ZERO
				_was_dragged = false
				aim_started.emit(skill_id)
				queue_redraw()
		elif ev.index == _touch_index:
			var final_dir := _drag_offset.normalized() if _drag_offset.length() > 14.0 else Vector2.ZERO
			var dragged := _was_dragged
			_touch_index = -1
			_drag_offset = Vector2.ZERO
			_was_dragged = false
			if is_ready():
				cast_requested.emit(skill_id, final_dir, dragged)
			else:
				aim_canceled.emit(skill_id)
			queue_redraw()
	elif event is InputEventScreenDrag:
		var ev := event as InputEventScreenDrag
		if ev.index == _touch_index:
			var local_pt: Vector2 = get_global_transform_with_canvas().affine_inverse() * ev.position
			var delta_vec: Vector2 = local_pt - _press_origin
			if delta_vec.length() > drag_radius:
				delta_vec = delta_vec.normalized() * drag_radius
			_drag_offset = delta_vec
			if delta_vec.length() > 14.0:
				_was_dragged = true
				aim_updated.emit(skill_id, delta_vec.normalized(), delta_vec.length() / drag_radius)
			queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var pressed := _touch_index != -1

	if skill_id.is_empty():
		draw_circle(center, button_radius, Color(0.08, 0.09, 0.12, 0.45))
		draw_arc(center, button_radius, 0.0, TAU, 36, Color(0.45, 0.46, 0.50, 0.55), 1.6, true)
		return

	# Outer dark stone bevel & low-energy awareness
	var en_cost := GameState.get_skill_energy_cost(skill_id)
	var has_energy := GameState.energy + 0.01 >= en_cost
	var bg_col := Color(0.11, 0.13, 0.17, 0.90) if not pressed else Color(0.20, 0.22, 0.26, 0.95)
	if not has_energy:
		bg_col = Color(0.08, 0.09, 0.13, 0.82)
	draw_circle(center, button_radius, bg_col)

	# Skill accent border (dims to cool slate when out of energy!)
	var border_col := _accent if (is_ready() and has_energy) else (Color(0.26, 0.44, 0.56, 0.72) if is_ready() else Color(0.38, 0.40, 0.44, 0.75))
	draw_arc(center, button_radius, 0.0, TAU, 36, border_col, 2.8 if is_primary else 2.2, true)

	# Outer thin Skill-XP progress ring (shows organic use-based mastery!)
	if _xp_ratio > 0.01:
		draw_arc(
			center,
			button_radius + 4.0,
			-PI * 0.5,
			-PI * 0.5 + TAU * _xp_ratio,
			28,
			Color(_accent.r, _accent.g, _accent.b, 0.92),
			2.2,
			true
		)

	# Cooldown darkening mask
	if _cooldown_left > 0.01:
		var ratio := clampf(_cooldown_left / _cooldown_total, 0.0, 1.0)
		draw_circle(center, button_radius - 2.0, Color(0.03, 0.04, 0.06, 0.62 * ratio + 0.18))
		draw_arc(center, button_radius - 5.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 24, Color(0.9, 0.9, 0.95, 0.75), 3.0, true)

	# Drag-aim direction nub
	if pressed and _drag_offset.length() > 8.0:
		var nub := center + _drag_offset.normalized() * (button_radius - 6.0)
		draw_line(center, nub, Color(_accent.r, _accent.g, _accent.b, 0.75), 2.0)
		draw_circle(nub, 6.0, _accent)

	# Label + Rank + Energy Cost text
	var font := ThemeDB.fallback_font
	var font_size := 13 if is_primary else 11
	var text_col := Color(0.95, 0.93, 0.88) if (is_ready() and has_energy) else (Color(0.45, 0.70, 0.84) if not has_energy else Color(0.65, 0.67, 0.70))
	var label_text := _label if is_ready() else ("%.1f" % _cooldown_left)
	var text_size := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	draw_string(font, center + Vector2(-text_size.x * 0.5, 4.0), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_col)

	if en_cost > 0.0 and not is_primary:
		var cost_txt := "%d" % roundi(en_cost)
		var csize := font.get_string_size(cost_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
		var ccol := Color(0.46, 0.88, 1.0) if has_energy else Color(0.96, 0.44, 0.40)
		draw_string(font, center + Vector2(-csize.x * 0.5, -button_radius + 15.0), cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ccol)

	var rank_text := "R%d" % _rank
	var rsize := font.get_string_size(rank_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
	draw_string(font, center + Vector2(-rsize.x * 0.5, button_radius - 9.0), rank_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _accent)

	# Rune pip in top-right corner when a Lithic Skill Rune is slotted
	if _rune_color != Color(0, 0, 0, 0) and not _rune_tag.is_empty():
		var pip_center := center + Vector2(button_radius - 8.0, -button_radius + 8.0)
		draw_circle(pip_center, 5.0, _rune_color)
		draw_circle(pip_center, 3.5, Color(1.0, 1.0, 1.0, 0.9))
		var font2 := ThemeDB.fallback_font
		var ts := font2.get_string_size(_rune_tag, HORIZONTAL_ALIGNMENT_RIGHT, -1, 9)
		draw_string(font2, pip_center + Vector2(-ts.x - 7.0, 3.0), _rune_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, _rune_color)

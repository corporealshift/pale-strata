extends Control
class_name SkillButton
## Multi-touch circular dark-fantasy skill medallion: painted skill art clipped into a
## hammered-brass bezel with radial cooldown sweep, live Skill XP ring, energy badge & rune gem.

signal aim_started(skill_id: String)
signal aim_updated(skill_id: String, dir: Vector2, strength: float)
signal aim_canceled(skill_id: String)
signal cast_requested(skill_id: String, aim_dir: Vector2, was_dragged: bool)

const SKILL_ICON_DIR := "res://assets/icons/skills/"
const RING_SEGMENTS := 36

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
var _icon_tex: Texture2D = null


func configure(p_skill_id: String, p_primary: bool = false) -> void:
	cancel_touch()
	_cooldown_left = 0.0
	skill_id = p_skill_id
	is_primary = p_primary
	button_radius = 50.0 if is_primary else 37.0
	custom_minimum_size = Vector2(button_radius * 2.0 + 16.0, button_radius * 2.0 + 16.0)
	size = custom_minimum_size
	var sdef := DataLoader.get_skill_def(skill_id)
	_label = String(sdef.get("short_label", skill_id.to_upper().substr(0, 5)))
	_accent = Color(String(sdef.get("color_hex", "#f2a94b")))
	_icon_tex = _resolve_skill_icon(skill_id)
	if is_primary:
		refresh_weapon_style()
	refresh_xp()
	refresh_rune()
	queue_redraw()


static func _resolve_skill_icon(sid: String) -> Texture2D:
	if sid.is_empty():
		return null
	var tex := UiKit.icon_tex(SKILL_ICON_DIR + sid + ".png")
	if tex != null:
		return tex
	return UiKit.icon_tex(SKILL_ICON_DIR + "rending_cleave.png")


func refresh_weapon_style() -> void:
	if not is_primary:
		return
	var wprof := WeaponProfiles.get_active_profile()
	_label = String(wprof.get("label", "CLEAVE"))
	_accent = Color(String(wprof.get("color_hex", "#f2a94b")))
	var wkind := String(wprof.get("kind", ""))
	if wkind == "crossbow" or wkind == "bow":
		_icon_tex = _resolve_skill_icon("barbed_bolt")
	elif wkind == "staff" or wkind == "stave":
		_icon_tex = _resolve_skill_icon("quartz_lance")
	elif wkind == "hammer" or wkind == "maul":
		_icon_tex = _resolve_skill_icon("seismic_slam")
	else:
		_icon_tex = _resolve_skill_icon(skill_id)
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


func _draw_textured_circle(center: Vector2, radius: float, tex: Texture2D, tint: Color) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	pts.resize(RING_SEGMENTS)
	uvs.resize(RING_SEGMENTS)
	cols.resize(RING_SEGMENTS)
	for i in range(RING_SEGMENTS):
		var a := TAU * float(i) / float(RING_SEGMENTS)
		var ca := cos(a)
		var sa := sin(a)
		pts[i] = center + Vector2(ca, sa) * radius
		uvs[i] = Vector2(0.5 + ca * 0.48, 0.5 + sa * 0.48)
		cols[i] = tint
	draw_polygon(pts, cols, uvs, tex)


func _draw_cooldown_wedge(center: Vector2, radius: float, ratio: float) -> void:
	var steps := maxi(3, int(ceil(ratio * 28.0)))
	var pts := PackedVector2Array()
	pts.append(center)
	for i in range(steps + 1):
		var a := -PI * 0.5 + TAU * ratio * (float(i) / float(steps))
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	draw_colored_polygon(pts, Color(0.02, 0.03, 0.05, 0.72))


func _draw() -> void:
	var center := size * 0.5
	var pressed := _touch_index != -1
	var font := UiKit.font_bold()
	if font == null:
		font = ThemeDB.fallback_font
	var ring_tex := UiKit.frame_tex("medallion_ring")

	if skill_id.is_empty():
		draw_circle(center, button_radius - 2.0, Color(0.06, 0.075, 0.10, 0.55))
		if ring_tex != null:
			var r_rect := Rect2(center - Vector2.ONE * (button_radius + 3.0), Vector2.ONE * ((button_radius + 3.0) * 2.0))
			draw_texture_rect(ring_tex, r_rect, false, Color(0.55, 0.55, 0.60, 0.55))
		else:
			draw_arc(center, button_radius, 0.0, TAU, RING_SEGMENTS, Color(0.45, 0.46, 0.50, 0.55), 1.6, true)
		return

	var en_cost := GameState.get_skill_energy_cost(skill_id)
	var has_energy := GameState.energy + 0.01 >= en_cost
	var ready := is_ready()

	# Soft grounding shadow behind medallion
	draw_circle(center + Vector2(0.0, 3.0), button_radius + 2.0, Color(0.01, 0.015, 0.025, 0.58))
	draw_circle(center, button_radius - 2.0, Color(0.07, 0.085, 0.115, 0.96))

	# Circular painted skill artwork
	var icon_r := button_radius - 4.0
	if _icon_tex != null:
		var tint := Color.WHITE
		if pressed:
			tint = Color(1.18, 1.14, 1.05, 1.0)
		elif not ready:
			tint = Color(0.50, 0.52, 0.58, 0.95)
		elif not has_energy:
			tint = Color(0.46, 0.62, 0.78, 0.90)
		_draw_textured_circle(center, icon_r, _icon_tex, tint)

	# Radial pie-wedge cooldown sweep + crisp remaining seconds
	if not ready:
		var ratio := clampf(_cooldown_left / maxf(0.01, _cooldown_total), 0.0, 1.0)
		_draw_cooldown_wedge(center, icon_r, ratio)
		draw_arc(center, icon_r - 2.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 28, Color(0.95, 0.90, 0.78, 0.85), 2.6, true)

	# Hammered antique-brass medallion bezel overlay
	if ring_tex != null:
		var pad := 4.0 if is_primary else 3.0
		var r_rect := Rect2(center - Vector2.ONE * (button_radius + pad), Vector2.ONE * ((button_radius + pad) * 2.0))
		var ring_tint := Color(1.08, 1.02, 0.92, 1.0) if (ready and has_energy) else (Color(0.58, 0.74, 0.88, 0.92) if ready else Color(0.62, 0.62, 0.66, 0.90))
		if is_primary and ready:
			ring_tint = Color(1.15, 1.06, 0.86, 1.0)
		draw_texture_rect(ring_tex, r_rect, false, ring_tint)
	else:
		var border_col := _accent if (ready and has_energy) else Color(0.38, 0.40, 0.44, 0.75)
		draw_arc(center, button_radius, 0.0, TAU, RING_SEGMENTS, border_col, 2.6, true)

	# Subtle colored accent ring glow when active & ready
	if ready and has_energy:
		draw_arc(center, button_radius - 4.5, 0.0, TAU, RING_SEGMENTS, Color(_accent.r, _accent.g, _accent.b, 0.55 if is_primary else 0.42), 1.6, true)

	# Outer thin Skill-XP mastery progress arc
	if _xp_ratio > 0.01:
		draw_arc(
			center,
			button_radius + 5.0,
			-PI * 0.5,
			-PI * 0.5 + TAU * _xp_ratio,
			28,
			Color(_accent.r, _accent.g, _accent.b, 0.92),
			2.4,
			true
		)

	# Drag-aim direction vector & glowing nub
	if pressed and _drag_offset.length() > 8.0:
		var nub := center + _drag_offset.normalized() * (button_radius - 4.0)
		draw_line(center, nub, Color(_accent.r, _accent.g, _accent.b, 0.85), 2.4)
		draw_circle(nub, 6.5, _accent)
		draw_circle(nub, 3.0, Color.WHITE)

	# Center cooldown number (only during cooldown — keep artwork clean when ready!)
	if not ready:
		var cd_txt := "%.1f" % _cooldown_left
		var cd_sz := 18 if is_primary else 15
		var tsize := font.get_string_size(cd_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, cd_sz)
		var pos := center + Vector2(-tsize.x * 0.5, cd_sz * 0.36)
		draw_string(font, pos + Vector2(1.0, 1.0), cd_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, cd_sz, Color(0.0, 0.0, 0.0, 0.92))
		draw_string(font, pos, cd_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, cd_sz, Color(1.0, 0.96, 0.88))

	# Compact bottom pill with short label (primary) or rank badge (secondary)
	var bottom_txt := _label if is_primary else ("R%d" % _rank)
	var b_sz := 10 if is_primary else 9
	var b_size := font.get_string_size(bottom_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, b_sz)
	var pill_w := b_size.x + 10.0
	var pill_h := 14.0
	var pill_rect := Rect2(Vector2(center.x - pill_w * 0.5, center.y + button_radius - 11.0), Vector2(pill_w, pill_h))
	draw_rect(pill_rect, Color(0.04, 0.05, 0.075, 0.88), true)
	draw_rect(pill_rect, Color(0.68, 0.56, 0.34, 0.85), false, 1.0)
	draw_string(font, Vector2(center.x - b_size.x * 0.5, pill_rect.position.y + 11.0), bottom_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, b_sz, UiKit.GOLD if is_primary else _accent)

	# Top-left energy cost gem badge
	if en_cost > 0.0 and not is_primary:
		var cost_txt := "%d" % roundi(en_cost)
		var c_pos := center + Vector2(-button_radius + 7.0, -button_radius + 7.0)
		var ccol := Color(0.42, 0.88, 1.0) if has_energy else Color(0.96, 0.42, 0.38)
		draw_circle(c_pos, 9.5, Color(0.04, 0.06, 0.09, 0.92))
		draw_arc(c_pos, 9.5, 0.0, TAU, 16, ccol, 1.4, true)
		var csize := font.get_string_size(cost_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
		draw_string(font, c_pos + Vector2(-csize.x * 0.5, 3.5), cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ccol)

	# Top-right Lithic Skill Rune gem when slotted
	if _rune_color != Color(0, 0, 0, 0) and not _rune_tag.is_empty():
		var pip_center := center + Vector2(button_radius - 7.0, -button_radius + 7.0)
		draw_circle(pip_center, 7.5, Color(0.04, 0.05, 0.08, 0.92))
		draw_circle(pip_center, 5.2, _rune_color)
		draw_circle(pip_center, 2.5, Color(1.0, 1.0, 1.0, 0.92))

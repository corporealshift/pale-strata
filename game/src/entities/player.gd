extends CharacterBody2D
class_name PlayerController
## Delver player controller with isometric movement, flickering lantern lighting,
## smart nearest-target + drag-to-aim previews, and skill cast feedback.

signal skill_cast_feedback(message: String, accent: Color)

const MOVE_SPEED: float = 112.0
const ISO_Y_RATIO: float = 0.55

var external_move_vector: Vector2 = Vector2.ZERO
var facing_dir: Vector2 = Vector2(0.85, 0.45).normalized()

var _sprite: Sprite2D
var _lantern: PointLight2D
var _aim_overlay: Node2D
var _vfx_root: Node2D
var _bob_time: float = 0.0
var _flicker_time: float = 0.0
var _base_sprite_y: float = -22.0

var _is_aiming: bool = false
var _aim_skill_def: Dictionary = {}
var _aim_dir: Vector2 = Vector2.RIGHT
var _aim_strength: float = 0.0

var _active_vfx: Array[Dictionary] = []
var _target_nodes: Array[Node2D] = []


func _ready() -> void:
	z_index = 10
	y_sort_enabled = false

	# Isometric diamond foot collider
	var col := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 10.0
	col.shape = shape
	add_child(col)

	# Normal-mapped pixel sprite
	_sprite = Sprite2D.new()
	var tex := CanvasTexture.new()
	tex.diffuse_texture = load("res://assets/sprites/delver_idle.png")
	tex.normal_texture = load("res://assets/sprites/delver_idle_n.png")
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.texture = tex
	_sprite.position = Vector2(0.0, _base_sprite_y)
	add_child(_sprite)

	# Warm amber Delver lantern light with D1-style real-time wall shadows
	_lantern = PointLight2D.new()
	_lantern.texture = load("res://assets/sprites/light_radial.png")
	_lantern.texture_scale = 2.15
	_lantern.energy = 1.55
	_lantern.color = Color(1.0, 0.76, 0.44, 1.0)
	_lantern.height = 28.0
	_lantern.position = Vector2(0.0, -18.0)
	_lantern.shadow_enabled = true
	_lantern.shadow_color = Color(0.02, 0.03, 0.05, 0.88)
	_lantern.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
	_lantern.shadow_filter_smooth = 1.8
	add_child(_lantern)

	# Ground aim preview & combat VFX painter
	_aim_overlay = Node2D.new()
	_aim_overlay.z_index = -1
	_aim_overlay.draw.connect(_draw_overlays)
	add_child(_aim_overlay)

	_vfx_root = Node2D.new()
	_vfx_root.z_index = 2
	add_child(_vfx_root)


func set_target_nodes(targets: Array[Node2D]) -> void:
	_target_nodes = targets


func _physics_process(delta: float) -> void:
	var kb_vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var move_input := external_move_vector if external_move_vector.length() > 0.05 else kb_vec
	if move_input.length() > 1.0:
		move_input = move_input.normalized()

	# Slight vertical foreshortening feels natural on a 2:1 isometric floor
	var iso_vel := Vector2(move_input.x, move_input.y * (0.72 + 0.28 * ISO_Y_RATIO)) * MOVE_SPEED
	velocity = iso_vel
	move_and_slide()

	if move_input.length() > 0.12:
		facing_dir = move_input.normalized()
		if absf(facing_dir.x) > 0.12:
			_sprite.flip_h = facing_dir.x < 0.0
		_bob_time += delta * 11.5
		_sprite.position.y = _base_sprite_y - absf(sin(_bob_time)) * 2.4
	else:
		_bob_time = 0.0
		_sprite.position.y = lerpf(_sprite.position.y, _base_sprite_y, delta * 14.0)

	# Subtle organic lantern flicker
	_flicker_time += delta
	var flicker := sin(_flicker_time * 7.3) * 0.045 + sin(_flicker_time * 17.1) * 0.025
	_lantern.energy = 1.55 + flicker
	_lantern.texture_scale = 2.15 + flicker * 0.18

	_update_vfx(delta)
	_aim_overlay.queue_redraw()


func start_aim(skill_id: String) -> void:
	_aim_skill_def = DataLoader.get_skill_def(skill_id)
	_is_aiming = not _aim_skill_def.is_empty()
	_aim_dir = _resolve_smart_direction(float(_aim_skill_def.get("range", 120.0)))
	_aim_strength = 0.0


func update_aim(dir: Vector2, strength: float) -> void:
	if not _is_aiming:
		return
	_aim_strength = clampf(strength, 0.0, 1.0)
	if dir.length() > 0.15:
		_aim_dir = dir.normalized()
		if absf(_aim_dir.x) > 0.1:
			_sprite.flip_h = _aim_dir.x < 0.0


func cancel_aim() -> void:
	_is_aiming = false
	_aim_skill_def = {}
	_aim_strength = 0.0


func cast_skill(skill_id: String, aim_dir: Vector2, was_dragged: bool) -> bool:
	cancel_aim()
	var sdef := DataLoader.get_skill_def(skill_id)
	if sdef.is_empty():
		return false

	var energy_cost: float = float(sdef.get("energy_cost", 0.0))
	if not GameState.spend_energy(energy_cost):
		skill_cast_feedback.emit("Not enough Energy for %s" % String(sdef.get("name", skill_id)), Color(0.95, 0.45, 0.42))
		return false

	var cast_range: float = float(sdef.get("range", 96.0))
	var dir := aim_dir.normalized() if (was_dragged and aim_dir.length() > 0.15) else _resolve_smart_direction(cast_range)
	facing_dir = dir
	if absf(dir.x) > 0.1:
		_sprite.flip_h = dir.x < 0.0

	var col := Color(String(sdef.get("color_hex", "#f2a94b")))
	var aim_mode := String(sdef.get("aim_mode", "cone"))
	_spawn_skill_vfx(aim_mode, dir, cast_range, col)

	# Small dash impulse for movement skills like Chalk-Step
	if skill_id == "chalk_step":
		position += dir * 48.0

	# Check hit on chamber target dummies for immediate M0 satisfaction
	var hit_count := 0
	for target in _target_nodes:
		if not is_instance_valid(target):
			continue
		var to_target := target.global_position - global_position
		var dist := to_target.length()
		var hit := false
		if aim_mode == "self":
			hit = dist <= cast_range + 22.0
		elif dist <= cast_range + 24.0:
			var align := to_target.normalized().dot(dir)
			hit = align >= 0.45 or dist < 34.0
		if hit:
			hit_count += 1
			if target.has_method("pulse_hit"):
				target.call("pulse_hit", col)

	GameState.record_skill_use(skill_id)
	var state := GameState.get_skill_state(skill_id)
	var label := String(sdef.get("name", skill_id))
	var suffix := " [HIT!]" if hit_count > 0 else ""
	skill_cast_feedback.emit(
		"%s (Rank %d · %d/%d XP)%s" % [label, int(state["rank"]), int(state["xp"]), int(state["xp_needed"]), suffix],
		col
	)
	return true


func _resolve_smart_direction(max_range: float) -> Vector2:
	var best_dir := facing_dir
	var best_dist := max_range * 1.45
	for target in _target_nodes:
		if not is_instance_valid(target):
			continue
		var delta_vec := target.global_position - global_position
		var d := delta_vec.length()
		if d > 4.0 and d < best_dist:
			best_dist = d
			best_dir = delta_vec / d
	return best_dir


func _spawn_skill_vfx(aim_mode: String, dir: Vector2, cast_range: float, col: Color) -> void:
	_active_vfx.append({
		"mode": aim_mode,
		"dir": dir,
		"range": cast_range,
		"color": col,
		"age": 0.0,
		"duration": 0.36,
	})


func _update_vfx(delta: float) -> void:
	var i := _active_vfx.size() - 1
	while i >= 0:
		_active_vfx[i]["age"] = float(_active_vfx[i]["age"]) + delta
		if float(_active_vfx[i]["age"]) >= float(_active_vfx[i]["duration"]):
			_active_vfx.remove_at(i)
		i -= 1


func _draw_overlays() -> void:
	# 1. Live drag-to-aim isometric reticle
	if _is_aiming and not _aim_skill_def.is_empty():
		var col := Color(String(_aim_skill_def.get("color_hex", "#f2a94b")))
		var mode := String(_aim_skill_def.get("aim_mode", "cone"))
		var rng: float = float(_aim_skill_def.get("range", 100.0))
		var fill := Color(col.r, col.g, col.b, 0.22)
		var stroke := Color(col.r, col.g, col.b, 0.85)

		if mode == "self":
			_draw_iso_ring(Vector2.ZERO, rng, fill, stroke)
		elif mode == "ground_point":
			var dist := rng * maxf(0.45, _aim_strength)
			var pt := _aim_dir * dist
			_aim_overlay.draw_line(Vector2.ZERO, pt, Color(col.r, col.g, col.b, 0.45), 1.5)
			_draw_iso_ring(pt, 28.0, fill, stroke)
		elif mode == "line":
			var end_pt := _aim_dir * rng
			var perp := Vector2(-_aim_dir.y, _aim_dir.x) * 8.0
			var poly := PackedVector2Array([perp, -perp, end_pt - perp, end_pt + perp])
			_aim_overlay.draw_colored_polygon(poly, fill)
			_aim_overlay.draw_line(Vector2.ZERO, end_pt, stroke, 2.0)
		else:
			# Cone preview
			var base_angle := _aim_dir.angle()
			var half_spread := 0.46
			var pts := PackedVector2Array([Vector2.ZERO])
			for step in range(9):
				var a := lerpf(base_angle - half_spread, base_angle + half_spread, float(step) / 8.0)
				pts.append(Vector2(cos(a), sin(a)) * rng)
			_aim_overlay.draw_colored_polygon(pts, fill)
			_aim_overlay.draw_polyline(pts, stroke, 1.5)

	# 2. Active skill cast bursts
	for fx in _active_vfx:
		var t: float = clampf(float(fx["age"]) / float(fx["duration"]), 0.0, 1.0)
		var alpha := 1.0 - t
		var col: Color = fx["color"]
		var mode: String = fx["mode"]
		var dir: Vector2 = fx["dir"]
		var rng: float = float(fx["range"])

		if mode == "self":
			_draw_iso_ring(Vector2.ZERO, rng * (0.35 + 0.65 * t), Color(col.r, col.g, col.b, 0.16 * alpha), Color(col.r, col.g, col.b, 0.9 * alpha))
		elif mode == "ground_point":
			var pt := dir * (rng * 0.7)
			_draw_iso_ring(pt, 32.0 * (0.4 + 0.7 * t), Color(col.r, col.g, col.b, 0.28 * alpha), Color(col.r, col.g, col.b, 0.95 * alpha))
		elif mode == "line":
			var end_pt := dir * (rng * (0.25 + 0.75 * t))
			_aim_overlay.draw_line(Vector2.ZERO, end_pt, Color(col.r, col.g, col.b, 0.95 * alpha), 4.0 * alpha + 1.0)
		else:
			var base_angle := dir.angle()
			var spread := 0.58
			var r_now := rng * (0.3 + 0.7 * t)
			var arc_pts := PackedVector2Array()
			for step in range(11):
				var a := lerpf(base_angle - spread, base_angle + spread, float(step) / 10.0)
				arc_pts.append(Vector2(cos(a), sin(a)) * r_now)
			_aim_overlay.draw_polyline(arc_pts, Color(col.r, col.g, col.b, 0.95 * alpha), 4.0 * alpha + 1.2)


func _draw_iso_ring(center: Vector2, radius: float, fill: Color, stroke: Color) -> void:
	var pts := PackedVector2Array()
	var segments := 24
	for i in range(segments + 1):
		var a := TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(a) * radius, sin(a) * radius * 0.55))
	_aim_overlay.draw_colored_polygon(pts, fill)
	_aim_overlay.draw_polyline(pts, stroke, 1.5)

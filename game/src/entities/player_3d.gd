extends CharacterBody3D
class_name Player3D
## Real-time 3D Delver controller: isometric camera-aligned movement, Blender skeletal
## animations (Idle/Run/AttackCleave/CastSlam/Hit/Death), flickering shadow-casting
## amber hip lantern, 3D ground aim previews, and live combat hitboxes + Skill XP.

signal skill_cast_feedback(message: String, accent: Color)
signal screen_shake_requested(intensity: float)
signal hit_landed(world_pos: Vector3, amount: float, crit: bool, heavy: bool)
signal hurt(world_pos: Vector3, amount: float)
signal hitstop_requested(seconds: float)

const MOVE_SPEED: float = 5.4
const TURN_SPEED: float = 14.0
const GRAVITY: float = 22.0
const HITSTOP_HEAVY: float = 0.09
const HITSTOP_CRIT: float = 0.045

var external_move_vector: Vector2 = Vector2.ZERO
var facing_dir: Vector3 = Vector3(0.707, 0.0, -0.707).normalized()
var spawn_position: Vector3 = Vector3(-5.0, 0.2, 4.5)

var _model_root: Node3D
var _anim_player: AnimationPlayer
var _lantern: OmniLight3D
var _aim_mesh: MeshInstance3D
var _aim_imm: ImmediateMesh
var _vfx_root: Node3D
var _brace_shield: MeshInstance3D

var _flicker_time: float = 0.0
var _footstep_timer: float = 0.0
var _action_lock_timer: float = 0.0
var _current_anim: String = ""
var _brace_timer: float = 0.0
var _guard_damage_mult: float = 1.0
var _dash_timer: float = 0.0
var _dash_velocity: Vector3 = Vector3.ZERO
var _invuln_timer: float = 0.0
var _is_dead: bool = false

var _is_aiming: bool = false
var _aim_skill_def: Dictionary = {}
var _aim_dir_3d: Vector3 = Vector3.FORWARD
var _aim_strength: float = 0.0

var _active_vfx: Array[Dictionary] = []
var _enemies: Array[Node3D] = []

# Camera basis projected onto XZ plane (45-degree isometric view)
var _iso_right: Vector3 = Vector3(0.7071, 0.0, 0.7071)
var _iso_forward: Vector3 = Vector3(-0.7071, 0.0, 0.7071)


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0.0, 0.88, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.name = "ModelRoot"
	_model_root.rotation.y = atan2(facing_dir.x, facing_dir.z)
	add_child(_model_root)

	var scene: PackedScene = load("res://assets/models/delver.glb")
	if scene != null:
		var inst := scene.instantiate()
		_model_root.add_child(inst)
		_anim_player = _find_animation_player(inst)
		if _anim_player != null:
			_configure_looping_anims()
			_play_anim("Idle")

	# Warm flickering amber hip lantern casting real-time 3D shadows across stone!
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.66, 0.28)
	_lantern.light_energy = 3.4
	_lantern.omni_range = 14.5
	_lantern.omni_attenuation = 1.25
	_lantern.shadow_enabled = true
	_lantern.shadow_bias = 0.06
	_lantern.shadow_normal_bias = 1.2
	_lantern.position = Vector3(-0.65, 1.48, 0.35)
	_model_root.add_child(_lantern)

	# 3D ground aim preview mesh
	_aim_imm = ImmediateMesh.new()
	_aim_mesh = MeshInstance3D.new()
	_aim_mesh.mesh = _aim_imm
	var aim_mat := StandardMaterial3D.new()
	aim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aim_mat.vertex_color_use_as_albedo = true
	aim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_aim_mesh.material_override = aim_mat
	_aim_mesh.position = Vector3(0.0, 0.08, 0.0)
	add_child(_aim_mesh)

	# Iron Brace shimmering bronze shield shell
	_brace_shield = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.15
	sph.height = 2.1
	_brace_shield.mesh = sph
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_color = Color(0.85, 0.72, 0.45, 0.22)
	sh_mat.emission_enabled = true
	sh_mat.emission = Color(0.95, 0.75, 0.35)
	sh_mat.emission_energy_multiplier = 1.6
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_brace_shield.material_override = sh_mat
	_brace_shield.position = Vector3(0.0, 1.0, 0.0)
	_brace_shield.visible = false
	add_child(_brace_shield)

	_vfx_root = Node3D.new()
	add_child(_vfx_root)


func set_camera_basis(cam_right: Vector3, cam_forward: Vector3) -> void:
	_iso_right = Vector3(cam_right.x, 0.0, cam_right.z).normalized()
	_iso_forward = Vector3(cam_forward.x, 0.0, cam_forward.z).normalized()


func set_enemies(list: Array[Node3D]) -> void:
	_enemies = list


func _physics_process(delta: float) -> void:
	_flicker_time += delta
	var flicker := sin(_flicker_time * 7.5) * 0.20 + sin(_flicker_time * 17.3) * 0.12
	_lantern.light_energy = 3.4 + flicker
	_lantern.omni_range = (13.5 + flicker * 0.35) * (1.0 + GameState.get_modifier("light_radius_pct"))

	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)
	if _brace_timer > 0.0:
		_brace_timer = maxf(0.0, _brace_timer - delta)
		_brace_shield.visible = _brace_timer > 0.0
		_brace_shield.rotate_y(delta * 1.4)
	if _action_lock_timer > 0.0:
		_action_lock_timer = maxf(0.0, _action_lock_timer - delta)

	_update_vfx(delta)
	_rebuild_aim_mesh()

	if _is_dead:
		velocity = Vector3.ZERO
		return

	var kb_vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var stick := external_move_vector if external_move_vector.length() > 0.05 else kb_vec
	if stick.length() > 1.0:
		stick = stick.normalized()

	# Map 2D screen-space stick onto isometric XZ ground plane
	var move_world := _iso_right * stick.x + _iso_forward * (-stick.y)
	var speed_mult := 0.32 if _action_lock_timer > 0.0 else 1.0

	speed_mult *= 1.0 + GameState.get_modifier("move_speed_pct")

	var is_dashing := _dash_timer > 0.0
	if is_dashing:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		velocity.x = _dash_velocity.x
		velocity.z = _dash_velocity.z
	elif move_world.length() > 0.08:
		var dir := move_world.normalized()
		velocity.x = dir.x * MOVE_SPEED * speed_mult
		velocity.z = dir.z * MOVE_SPEED * speed_mult
		if _action_lock_timer <= 0.0:
			facing_dir = dir
			_play_anim("Run")
			_footstep_timer -= delta
			if is_on_floor() and _footstep_timer <= 0.0:
				_footstep_timer = 0.30
				AudioManager.play_sfx("footstep", 0.10, -13.5, 220)
	else:
		_footstep_timer = 0.08
		velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 26.0 * delta)
		if _action_lock_timer <= 0.0:
			_play_anim("Idle")

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	move_and_slide()

	# After the last dash tick, drop to run speed so momentum does not double the distance.
	if is_dashing and _dash_timer <= 0.0:
		velocity = velocity.limit_length(MOVE_SPEED)

	# Safety catch if somehow pushed off the chasm edge
	if global_position.y < -4.0:
		global_position = spawn_position
		velocity = Vector3.ZERO

	# Smoothly rotate 3D model to face movement/target direction (full 360°!)
	var target_yaw := atan2(facing_dir.x, facing_dir.z)
	_model_root.rotation.y = lerp_angle(_model_root.rotation.y, target_yaw, minf(1.0, TURN_SPEED * delta))


func start_aim(skill_id: String) -> void:
	_aim_skill_def = DataLoader.get_skill_def(skill_id)
	_is_aiming = not _aim_skill_def.is_empty()
	_aim_dir_3d = _resolve_smart_direction(_skill_range_m(_aim_skill_def))
	_aim_strength = 0.0


func update_aim(dir_2d: Vector2, strength: float) -> void:
	if not _is_aiming:
		return
	_aim_strength = clampf(strength, 0.0, 1.0)
	if dir_2d.length() > 0.15:
		var world_dir := (_iso_right * dir_2d.x + _iso_forward * (-dir_2d.y)).normalized()
		if world_dir.length() > 0.1:
			_aim_dir_3d = world_dir
			facing_dir = world_dir


func cancel_aim() -> void:
	_is_aiming = false
	_aim_skill_def = {}
	_aim_strength = 0.0


func cast_skill(skill_id: String, aim_dir_2d: Vector2, was_dragged: bool) -> bool:
	cancel_aim()
	if _is_dead:
		return false
	var sdef := DataLoader.get_skill_def(skill_id)
	if sdef.is_empty():
		return false

	var energy_cost: float = float(sdef.get("energy_cost", 0.0))
	if not GameState.spend_energy(energy_cost):
		skill_cast_feedback.emit("Not enough Energy for %s" % String(sdef.get("name", skill_id)), Color(0.95, 0.45, 0.42))
		return false

	var range_m := _skill_range_m(sdef)
	var dir := facing_dir
	if was_dragged and aim_dir_2d.length() > 0.15:
		dir = (_iso_right * aim_dir_2d.x + _iso_forward * (-aim_dir_2d.y)).normalized()
	else:
		dir = _resolve_smart_direction(range_m)

	facing_dir = dir
	_model_root.rotation.y = atan2(dir.x, dir.z)

	# Heavy strikes, guards and dashes are flagged per skill in skills.json
	var heavy := bool(sdef.get("heavy", false))
	var guard: Dictionary = sdef.get("guard", {})
	var dash: Dictionary = sdef.get("dash", {})
	if heavy:
		_play_anim("CastSlam", true)
		_action_lock_timer = 0.56
		AudioManager.play_sfx("swing_heavy", 0.06, -4.0)
	elif not guard.is_empty():
		_play_anim("Hit", true)
		_action_lock_timer = 0.22
		AudioManager.play_sfx("skill_guard", 0.04, -2.5)
	elif not dash.is_empty():
		_play_anim("AttackCleave", true)
		_action_lock_timer = 0.36
		AudioManager.play_sfx("skill_dash", 0.07, -3.0)
	else:
		_play_anim("AttackCleave", true)
		_action_lock_timer = 0.50
		if String(sdef.get("aim_mode", "cone")) == "line":
			AudioManager.play_sfx("skill_cast_crystal", 0.07, -3.5)
		else:
			AudioManager.play_sfx("swing_heavy", 0.09, -4.5)
	if not guard.is_empty():
		_brace_timer = float(guard.get("seconds", 3.0)) + GameState.get_modifier("guard_seconds")
		_guard_damage_mult = float(guard.get("damage_taken_mult", 0.5))
		_brace_shield.visible = true
	if not dash.is_empty():
		_dash_timer = maxf(0.05, float(dash.get("seconds", 0.18)))
		_dash_velocity = dir * (float(dash.get("distance", 3.0)) / _dash_timer)
		_invuln_timer = maxf(_invuln_timer, _dash_timer + 0.12)

	var col := Color(String(sdef.get("color_hex", "#f2a94b")))
	var aim_mode := String(sdef.get("aim_mode", "cone"))
	var knock_force := float(sdef.get("knockback", 2.8))

	if heavy:
		# Sync shockwave VFX, damage, hitstop, and screen shake to exact overhead hammer impact (0.24s)
		get_tree().create_timer(0.24, false).timeout.connect(func() -> void:
			if not is_instance_valid(self) or _is_dead:
				return
			_execute_skill_impact(skill_id, sdef, aim_mode, dir, range_m, col, knock_force, true)
		)
	else:
		_execute_skill_impact(skill_id, sdef, aim_mode, dir, range_m, col, knock_force, false)
	return true


func _execute_skill_impact(
	skill_id: String,
	sdef: Dictionary,
	aim_mode: String,
	dir: Vector3,
	range_m: float,
	col: Color,
	knock_force: float,
	heavy: bool,
) -> void:
	CombatVFX3D.spawn_skill_vfx(get_parent(), aim_mode, global_position, dir, range_m, col, heavy)
	if heavy:
		if aim_mode == "cone":
			AudioManager.play_sfx("seismic_slam", 0.05, -0.5, 120)
		else:
			AudioManager.play_sfx("skill_cast_crystal", 0.06, -2.0, 120)

	var hits := 0
	var total_dmg := 0.0
	var any_crit := false
	for enemy in _enemies:
		if not is_instance_valid(enemy) or not enemy.has_method("is_alive") or not enemy.call("is_alive"):
			continue
		var delta_vec := enemy.global_position - global_position
		delta_vec.y = 0.0
		var dist := delta_vec.length()
		var hit := false
		if aim_mode == "self":
			hit = dist <= range_m + 0.8
		elif dist <= range_m + 0.9:
			var align := delta_vec.normalized().dot(dir) if dist > 0.05 else 1.0
			hit = align >= 0.42 or dist < 1.5
		if hit:
			hits += 1
			var knock := delta_vec.normalized() if dist > 0.05 else dir
			var roll := GameState.roll_skill_hit(skill_id)
			var amount: float = roll["amount"]
			var crit: bool = roll["crit"]
			total_dmg += amount
			any_crit = any_crit or crit
			hit_landed.emit(enemy.global_position + Vector3(0.0, 2.1, 0.0), amount, crit, heavy)
			CombatVFX3D.spawn_hit_burst(get_parent(), enemy.global_position + Vector3(0.0, 1.3, 0.0), col, heavy or crit)
			enemy.call("take_damage", amount, knock * knock_force, col, heavy)
			GameState.register_hit()

	if hits > 0 or heavy:
		if hits > 0:
			AudioManager.play_sfx("hit_crit" if any_crit else "hit_stone", 0.09, -1.5 if any_crit else -2.5, 65)
		screen_shake_requested.emit(0.32 if heavy else (0.20 if any_crit else 0.14))
		if heavy and hits > 0:
			hitstop_requested.emit(HITSTOP_HEAVY)
		elif any_crit:
			hitstop_requested.emit(HITSTOP_CRIT)

	GameState.record_skill_use(skill_id)
	var updated := GameState.get_skill_state(skill_id)
	var label := String(sdef.get("name", skill_id))
	var hit_txt := " · %d HIT (%.0f dmg)" % [hits, total_dmg] if hits > 0 else ""
	skill_cast_feedback.emit(
		"%s R%d (%d/%d XP)%s" % [label, int(updated["rank"]), int(updated["xp"]), int(updated["xp_needed"]), hit_txt],
		col
	)


func take_damage(amount: float) -> void:
	if _is_dead or _invuln_timer > 0.0:
		return
	var mult := _guard_damage_mult if _brace_timer > 0.0 else 1.0
	mult *= maxf(0.2, 1.0 + GameState.get_modifier("damage_taken_pct"))
	var dmg := amount * mult
	hurt.emit(global_position + Vector3(0.0, 2.0, 0.0), dmg)
	GameState.health = maxf(0.0, GameState.health - dmg)
	GameState.stats_changed.emit()
	_invuln_timer = 0.45
	AudioManager.play_sfx("player_hurt", 0.08, -2.5, 180)
	screen_shake_requested.emit(0.22)

	if GameState.health <= 0.0:
		_is_dead = true
		_play_anim("Death", true)
		skill_cast_feedback.emit("Fell in Stratum I — reforming at Chalkhead Anchor...", Color(0.95, 0.35, 0.35))
		get_tree().create_timer(2.4, false).timeout.connect(_respawn)
	else:
		if _action_lock_timer <= 0.0:
			_play_anim("Hit", true)
			_action_lock_timer = 0.22
		skill_cast_feedback.emit("Calcified Husk struck for %.0f" % dmg, Color(0.96, 0.46, 0.40))


func _respawn() -> void:
	_is_dead = false
	global_position = spawn_position
	velocity = Vector3.ZERO
	GameState.health = GameState.max_health
	GameState.energy = GameState.max_energy
	GameState.health_flask_charges = GameState.health_flask_max
	GameState.energy_flask_charges = GameState.energy_flask_max
	GameState.stats_changed.emit()
	GameState.flasks_changed.emit()
	_play_anim("Idle", true)
	skill_cast_feedback.emit("Reformed at Stratum Anchor", Color(0.92, 0.78, 0.48))


func _skill_range_m(sdef: Dictionary) -> float:
	# Convert JSON design range (~70..190) into clean 3D meters (2.6m..5.6m)
	return clampf(float(sdef.get("range", 96.0)) * 0.032, 2.5, 5.8)


func _resolve_smart_direction(max_range: float) -> Vector3:
	var best_dir := facing_dir
	var best_dist := max_range * 1.9
	for enemy in _enemies:
		if not is_instance_valid(enemy) or not enemy.has_method("is_alive") or not enemy.call("is_alive"):
			continue
		var delta_vec := enemy.global_position - global_position
		delta_vec.y = 0.0
		var d := delta_vec.length()
		if d > 0.1 and d < best_dist:
			best_dist = d
			best_dir = delta_vec / d
	return best_dir


func _spawn_3d_vfx(aim_mode: String, dir: Vector3, range_m: float, col: Color) -> void:
	var mesh_inst := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.2
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	if aim_mode == "line":
		var box := BoxMesh.new()
		box.size = Vector3(0.45, 0.12, range_m)
		mesh_inst.mesh = box
		mesh_inst.position = global_position + dir * (range_m * 0.5) + Vector3(0.0, 0.25, 0.0)
		mesh_inst.rotation.y = atan2(dir.x, dir.z)
	else:
		var cyl := CylinderMesh.new()
		cyl.top_radius = range_m * 0.65
		cyl.bottom_radius = range_m * 0.85
		cyl.height = 0.14
		cyl.radial_segments = 24
		mesh_inst.mesh = cyl
		var offset := dir * (range_m * 0.42) if aim_mode != "self" else Vector3.ZERO
		mesh_inst.position = global_position + offset + Vector3(0.0, 0.16, 0.0)

	mesh_inst.material_override = mat
	get_parent().add_child(mesh_inst)

	# Brief bright spell light flash
	var flash := OmniLight3D.new()
	flash.light_color = col
	flash.light_energy = 5.0
	flash.omni_range = range_m * 1.8
	mesh_inst.add_child(flash)

	_active_vfx.append({
		"node": mesh_inst,
		"mat": mat,
		"light": flash,
		"age": 0.0,
		"duration": 0.34,
	})


func _update_vfx(delta: float) -> void:
	var i := _active_vfx.size() - 1
	while i >= 0:
		var fx := _active_vfx[i]
		fx["age"] = float(fx["age"]) + delta
		var t := clampf(float(fx["age"]) / float(fx["duration"]), 0.0, 1.0)
		var node: Node3D = fx["node"]
		var mat: StandardMaterial3D = fx["mat"]
		var light: OmniLight3D = fx["light"]
		if is_instance_valid(node):
			node.scale = Vector3(0.55 + 0.75 * t, 1.0, 0.55 + 0.75 * t)
			mat.albedo_color.a = (1.0 - t) * 0.78
			light.light_energy = (1.0 - t) * 5.0
		if t >= 1.0:
			if is_instance_valid(node):
				node.queue_free()
			_active_vfx.remove_at(i)
		i -= 1


func _rebuild_aim_mesh() -> void:
	_aim_imm.clear_surfaces()
	if not _is_aiming or _aim_skill_def.is_empty():
		return

	var col := Color(String(_aim_skill_def.get("color_hex", "#f2a94b")))
	var fill := Color(col.r, col.g, col.b, 0.34)
	var rng := _skill_range_m(_aim_skill_def)
	var mode := String(_aim_skill_def.get("aim_mode", "cone"))
	var dir := _aim_dir_3d.normalized()

	_aim_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_aim_imm.surface_set_color(fill)

	if mode == "self":
		var segs := 20
		for i in range(segs):
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			_aim_imm.surface_add_vertex(Vector3.ZERO)
			_aim_imm.surface_add_vertex(Vector3(cos(a0) * rng, 0.0, sin(a0) * rng))
			_aim_imm.surface_add_vertex(Vector3(cos(a1) * rng, 0.0, sin(a1) * rng))
	elif mode == "line":
		var perp := Vector3(-dir.z, 0.0, dir.x) * 0.45
		var end_pt := dir * rng
		_aim_imm.surface_add_vertex(perp)
		_aim_imm.surface_add_vertex(-perp)
		_aim_imm.surface_add_vertex(end_pt - perp)
		_aim_imm.surface_add_vertex(perp)
		_aim_imm.surface_add_vertex(end_pt - perp)
		_aim_imm.surface_add_vertex(end_pt + perp)
	else:
		var base_yaw := atan2(dir.x, dir.z)
		var spread := 0.50
		var steps := 10
		for i in range(steps):
			var a0 := lerpf(base_yaw - spread, base_yaw + spread, float(i) / float(steps))
			var a1 := lerpf(base_yaw - spread, base_yaw + spread, float(i + 1) / float(steps))
			_aim_imm.surface_add_vertex(Vector3.ZERO)
			_aim_imm.surface_add_vertex(Vector3(sin(a0) * rng, 0.0, cos(a0) * rng))
			_aim_imm.surface_add_vertex(Vector3(sin(a1) * rng, 0.0, cos(a1) * rng))

	_aim_imm.surface_end()


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _configure_looping_anims() -> void:
	for anim_name in ["Idle", "Run"]:
		if _anim_player.has_animation(anim_name):
			_anim_player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR


func _play_anim(anim_name: String, force: bool = false) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if not force and _current_anim == anim_name and _anim_player.is_playing():
		return
	_current_anim = anim_name
	var speed := 1.0
	match anim_name:
		"AttackCleave":
			speed = 2.4
		"CastSlam":
			speed = 1.45
		"Run":
			speed = 1.25
		"Hit":
			speed = 1.3
	_anim_player.play(anim_name, 0.12, speed)

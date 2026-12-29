extends CharacterBody3D
class_name ChoirCantor3D
## Mid-to-deep support caster: Choir Cantor.
## Tall hooded stone-choir priest wielding a pale-violet quartz censer-staff.
## Fires resonant lavender bolts and periodically channels a Choir Ward pulse that
## shields nearby allies and hastens them until the Cantor is interrupted.
## Drops bonus Strata Shards on death. Weak to Physical & Precision; resists Harmonic.

signal killed(enemy: Node3D)

enum State { IDLE, REPOSITION, WINDUP, RECOVER, HITSTUN, DEAD }

const MOVE_SPEED: float = 2.85
const AGGRO_RANGE: float = 14.5
const PREFERRED_MIN_RANGE: float = 5.6
const CAST_RANGE: float = 11.8
const MAX_HP: float = 112.0
const GRAVITY: float = 22.0
const XP_REWARD: int = 62
const MODEL_SCALE: float = 1.08

var target_player: Player3D
var home_position: Vector3 = Vector3.ZERO
var floor_map: StratumFloor
var hp_mult: float = 1.0
var damage_mult: float = 1.0
var status := EnemyStatus.new()

var _max_hp: float = MAX_HP
var _hp: float = MAX_HP
var _state: State = State.IDLE
var _state_timer: float = 0.0
var _cast_cooldown: float = 1.1
var _ward_cooldown: float = 5.0
var _casting_ward: bool = false
var _cast_fired: bool = false
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_anim: String = ""

var _model_root: Node3D
var _anim_player: AnimationPlayer
var _glow_light: OmniLight3D
var _cast_orb: MeshInstance3D
var _hp_bar_bg: MeshInstance3D
var _hp_bar_fill: MeshInstance3D
var _mesh_nodes: Array[MeshInstance3D] = []
var _flash_timer: float = 0.0


func _init() -> void:
	add_child(status)


func _ready() -> void:
	home_position = global_position
	_max_hp = MAX_HP * hp_mult
	_hp = _max_hp
	collision_layer = 4
	collision_mask = StratumFloor.CHARACTER_MASK

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.46
	cap.height = 2.22
	col.shape = cap
	col.position = Vector3(0.0, 1.12, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model_root)

	var path := "res://assets/models/choir_cantor.glb"
	var scene: PackedScene = load(path) if ResourceLoader.exists(path) else load("res://assets/models/chalk_acolyte.glb")
	if scene != null:
		var inst := scene.instantiate()
		_model_root.add_child(inst)
		_anim_player = _find_animation_player(inst)
		_collect_meshes(inst)
		if _anim_player != null:
			for loop_name in ["Idle", "Walk"]:
				if _anim_player.has_animation(loop_name):
					_anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
			_play_anim("Idle")

	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(0.78, 0.48, 1.0)
	_glow_light.light_energy = 1.9
	_glow_light.omni_range = 6.5
	_glow_light.position = Vector3(0.0, 1.85, 0.25)
	_model_root.add_child(_glow_light)

	_cast_orb = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.24
	sph.height = 0.48
	_cast_orb.mesh = sph
	var c_mat := StandardMaterial3D.new()
	c_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	c_mat.albedo_color = Color(0.88, 0.72, 1.0)
	c_mat.emission_enabled = true
	c_mat.emission = Color(0.76, 0.46, 1.0)
	c_mat.emission_energy_multiplier = 4.6
	_cast_orb.material_override = c_mat
	_cast_orb.position = Vector3(0.0, 1.80, 0.55)
	_cast_orb.visible = false
	_model_root.add_child(_cast_orb)

	_build_hp_bar(Vector3(0.0, 2.72, 0.0), Color(0.80, 0.56, 1.0, 0.95))
	_update_hp_bar()


func is_alive() -> bool:
	return _state != State.DEAD


func heal_amount(amount: float) -> void:
	if _state == State.DEAD:
		return
	_hp = minf(_max_hp, _hp + amount)
	_update_hp_bar()


func _physics_process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0:
			_clear_hit_flash()

	if _state == State.DEAD:
		return
	delta *= status.get_tempo()

	_cast_cooldown = maxf(0.0, _cast_cooldown - delta)
	_ward_cooldown = maxf(0.0, _ward_cooldown - delta)
	_knockback_vel = _knockback_vel.move_toward(Vector3.ZERO, 16.0 * delta)
	var move_vec := Vector3.ZERO

	if target_player != null and is_instance_valid(target_player):
		var to_player := target_player.global_position - global_position
		to_player.y = 0.0
		var dist := to_player.length()
		var dir := to_player / dist if dist > 0.05 else Vector3.FORWARD

		match _state:
			State.IDLE:
				_play_anim("Idle")
				if dist <= AGGRO_RANGE and _can_notice_player():
					_state = State.REPOSITION
			State.REPOSITION:
				_face_dir(dir, minf(1.0, delta * 8.0))
				if dist > AGGRO_RANGE * 1.65:
					_state = State.IDLE
				elif _ward_cooldown <= 0.0 and _has_nearby_ally():
					_start_cast(dir, true)
				elif dist < PREFERRED_MIN_RANGE and not is_on_wall():
					move_vec = -dir * (MOVE_SPEED * 0.85)
					_play_anim("Walk")
				elif dist > CAST_RANGE:
					var steer := _walk_dir(dir)
					move_vec = steer * MOVE_SPEED
					_play_anim("Walk")
				elif _cast_cooldown <= 0.0:
					_start_cast(dir, false)
				else:
					_play_anim("Idle")
			State.WINDUP:
				_state_timer -= delta
				_face_dir(dir, minf(1.0, delta * 6.0))
				if not _cast_fired and _state_timer <= 0.22:
					_cast_fired = true
					_cast_orb.visible = false
					if _casting_ward:
						_cast_choir_ward()
					else:
						_fire_bolts(dir)
				if _state_timer <= 0.0:
					_state = State.RECOVER
					_state_timer = 0.65
			State.RECOVER:
				_state_timer -= delta
				_play_anim("Idle")
				if _state_timer <= 0.0:
					_state = State.REPOSITION
			State.HITSTUN:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_state = State.REPOSITION

	velocity.x = move_vec.x * status.get_move_mult() + _knockback_vel.x
	velocity.z = move_vec.z * status.get_move_mult() + _knockback_vel.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	if is_instance_valid(_model_root):
		var t := Time.get_ticks_msec() * 0.001
		var spd := Vector2(move_vec.x, move_vec.z).length()
		var target_pos := Vector3(0.0, sin(t * 2.6) * 0.05, 0.0)
		var target_rot_x := 0.0
		var target_rot_z := 0.0
		if _state == State.WINDUP:
			var dur := 0.82 if _casting_ward else 0.68
			var p := clampf(1.0 - _state_timer / dur, 0.0, 1.0)
			if not _cast_fired:
				target_pos.y = 0.16 * p
				target_rot_x = deg_to_rad(-16.0 * p)
				target_rot_z = sin(t * 24.0) * deg_to_rad(3.0 * p)
			else:
				target_pos.z = 0.24
				target_rot_x = deg_to_rad(20.0)
		elif _state == State.HITSTUN:
			target_rot_x = deg_to_rad(-18.0)
		elif spd > 0.2:
			target_pos.y = absf(sin(t * 8.0)) * 0.09
			target_rot_z = sin(t * 8.0) * deg_to_rad(5.0)
		_model_root.position = _model_root.position.lerp(target_pos, minf(1.0, delta * 12.0))
		_model_root.rotation.x = lerp_angle(_model_root.rotation.x, target_rot_x, minf(1.0, delta * 12.0))
		_model_root.rotation.z = lerp_angle(_model_root.rotation.z, target_rot_z, minf(1.0, delta * 12.0))
	if global_position.y < -4.0:
		global_position = home_position
		velocity = Vector3.ZERO


func _start_cast(dir: Vector3, is_ward: bool) -> void:
	_state = State.WINDUP
	_casting_ward = is_ward
	_cast_fired = false
	_state_timer = 0.82 if is_ward else 0.68
	_cast_orb.visible = true
	_face_dir(dir, 1.0)
	_play_anim("Attack", true)
	AudioManager.play_sfx("cantor_chime" if is_ward else "skill_cast_crystal", 0.08, -7.0, 120)


func _has_nearby_ally() -> bool:
	if floor_map == null:
		return false
	for e in floor_map.enemies:
		if e != self and is_instance_valid(e) and e.has_method("is_alive") and e.call("is_alive"):
			if global_position.distance_to(e.global_position) <= 8.5:
				return true
	return false


func _cast_choir_ward() -> void:
	_ward_cooldown = 7.5
	if get_parent() != null:
		CombatVFX3D.spawn_self_pulse(get_parent(), global_position, 7.5, Color(0.78, 0.48, 1.0))
	if floor_map == null:
		return
	for e in floor_map.enemies:
		if e != self and is_instance_valid(e) and e.has_method("is_alive") and e.call("is_alive"):
			if global_position.distance_to(e.global_position) <= 8.5:
				var est: EnemyStatus = e.get("status")
				if est != null and est.ward_hits < 2:
					est.ward_hits = 1
					est.ward_resist_mult = 0.55
				if e.has_method("heal_amount"):
					e.call("heal_amount", 12.0 * hp_mult)
				CombatVFX3D.spawn_self_pulse(get_parent(), e.global_position, 1.9, Color(0.84, 0.56, 1.0))


func _fire_bolts(dir: Vector3) -> void:
	_cast_cooldown = 2.4
	if get_parent() == null:
		return
	for ang_deg: float in [-10.0, 0.0, 10.0]:
		var b := QuartzBolt3D.new()
		b.direction = dir.rotated(Vector3.UP, deg_to_rad(ang_deg))
		b.speed = 11.2
		b.damage = 11.0 * damage_mult
		b.color = Color(0.82, 0.54, 1.0)
		b.position = global_position + Vector3(0.0, 1.45, 0.0) + b.direction * 0.65
		get_parent().add_child(b)


func take_damage(amount: float, knockback: Vector3, _accent: Color, interrupt: bool = false) -> void:
	if _state == State.DEAD:
		return
	amount = status.take_hit(amount, interrupt)
	interrupt = interrupt and status.staggers()
	_hp = maxf(0.0, _hp - amount)
	_apply_hit_flash()
	_update_hp_bar()
	if _hp <= 0.0:
		_knockback_vel = Vector3(knockback.x, 0.0, knockback.z)
		_die()
	elif interrupt:
		_knockback_vel = Vector3(knockback.x, 0.0, knockback.z)
		_cast_orb.visible = false
		_state = State.HITSTUN
		_state_timer = 0.36
		_play_anim("Hit", true)
	else:
		_knockback_vel = Vector3(knockback.x * 0.35, 0.0, knockback.z * 0.35)


func _die() -> void:
	_state = State.DEAD
	_cast_orb.visible = false
	_hp_bar_bg.visible = false
	_hp_bar_fill.visible = false
	_glow_light.visible = false
	collision_layer = 0
	_play_anim("Death", true)
	# Procedural stagger & heavy forward collapse as its resonance shatters
	if is_instance_valid(_model_root):
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_model_root, "rotation:x", deg_to_rad(-18.0), 0.18).set_ease(Tween.EASE_OUT)
		tw.tween_property(_model_root, "position:y", -0.06, 0.18)
		tw.chain().set_parallel(true)
		tw.tween_property(_model_root, "rotation:x", deg_to_rad(84.0), 0.46).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(_model_root, "rotation:z", deg_to_rad(16.0), 0.46)
		tw.tween_property(_model_root, "position:y", 0.18, 0.46).set_ease(Tween.EASE_IN)
	if get_parent() != null:
		CombatVFX3D.spawn_self_pulse(get_parent(), global_position, 2.5, Color(0.76, 0.56, 1.0))
	# Cantors carry resonant censer-shards: grant 1 bonus Strata Shard on kill!
	GameState.inventory.shards += GameState.scale_found_shards(1)
	GameState.inventory.changed.emit()
	AudioManager.play_sfx("enemy_death", 0.10, -3.0, 120)
	killed.emit(self)
	GameState.register_kill(roundi(XP_REWARD * status.xp_mult))


func _can_notice_player() -> bool:
	return floor_map == null or floor_map.is_linked(global_position, target_player.global_position)


func _walk_dir(direct: Vector3) -> Vector3:
	return direct if floor_map == null else floor_map.steer_dir(global_position, target_player.global_position)


func _build_hp_bar(offset: Vector3, fill_col: Color) -> void:
	var bar_root := Node3D.new()
	bar_root.position = offset
	add_child(bar_root)
	_hp_bar_bg = MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(0.98, 0.11)
	_hp_bar_bg.mesh = bg_quad
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.albedo_color = Color(0.08, 0.09, 0.11, 0.85)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hp_bar_bg.material_override = bg_mat
	bar_root.add_child(_hp_bar_bg)
	_hp_bar_fill = MeshInstance3D.new()
	var f_quad := QuadMesh.new()
	f_quad.size = Vector2(0.94, 0.075)
	_hp_bar_fill.mesh = f_quad
	var f_mat := StandardMaterial3D.new()
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	f_mat.albedo_color = fill_col
	f_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hp_bar_fill.material_override = f_mat
	_hp_bar_fill.position = Vector3(0.0, 0.0, 0.01)
	bar_root.add_child(_hp_bar_fill)


func _update_hp_bar() -> void:
	var ratio := clampf(_hp / _max_hp, 0.0, 1.0)
	_hp_bar_fill.scale.x = maxf(0.01, ratio)
	var show_bar := _hp < _max_hp and _hp > 0.0
	_hp_bar_bg.visible = show_bar
	_hp_bar_fill.visible = show_bar


func _face_dir(dir: Vector3, weight: float) -> void:
	_model_root.rotation.y = lerp_angle(_model_root.rotation.y, atan2(dir.x, dir.z), weight)


func _apply_hit_flash() -> void:
	_flash_timer = 0.14
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color(0.95, 0.88, 1.0)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(0.78, 0.48, 1.0)
	flash_mat.emission_energy_multiplier = 2.4
	for m in _mesh_nodes:
		m.material_overlay = flash_mat


func _clear_hit_flash() -> void:
	for m in _mesh_nodes:
		m.material_overlay = status.overlay


func _collect_meshes(root: Node) -> void:
	if root is MeshInstance3D:
		_mesh_nodes.append(root as MeshInstance3D)
	for child in root.get_children():
		_collect_meshes(child)


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _play_anim(anim_name: String, force: bool = false) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if force or _current_anim != anim_name:
		_current_anim = anim_name
		_anim_player.play(anim_name, 0.12)

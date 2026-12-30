extends CharacterBody3D
class_name QuartzSpitter3D
## Stratum I ranged enemy: Quartz Spitter.
## Keeps tactical distance, retreats when rushed, charges a bright phosphor-cyan
## crystal telegraph in its split mandible, and fires dodgeable 3D Quartz Shard bolts.

signal killed(enemy: Node3D)

enum State { IDLE, REPOSITION, WINDUP, RECOVER, HITSTUN, DEAD }

const MOVE_SPEED: float = 3.35
const AGGRO_RANGE: float = 13.5
const PREFERRED_MIN_RANGE: float = 4.8
const FIRE_RANGE: float = 10.6
const MAX_HP: float = 102.0
const GRAVITY: float = 22.0
const XP_REWARD: int = 42

var target_player: Player3D
var home_position: Vector3 = Vector3.ZERO
## Set by the spawner before the enemy enters the tree. Without a map it walks straight.
var floor_map: StratumFloor
var hp_mult: float = 1.0
var damage_mult: float = 1.0
## Slows, bleeding and elite modifiers
var status := EnemyStatus.new()

var _max_hp: float = MAX_HP
var _hp: float = MAX_HP
var _state: State = State.IDLE
var _state_timer: float = 0.0
var _fire_cooldown: float = 0.9
var _shot_fired: bool = false
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_anim: String = ""

var _model_root: Node3D
var _anim_pivot: Node3D
var _anim_player: AnimationPlayer
var _glow_light: OmniLight3D
var _charge_orb: MeshInstance3D
var _haze_particles: GPUParticles3D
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
	cap.radius = 0.42
	cap.height = 1.78
	col.shape = cap
	col.position = Vector3(0.0, 0.89, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	add_child(_model_root)

	_anim_pivot = Node3D.new()
	_model_root.add_child(_anim_pivot)

	var scene: PackedScene = load("res://assets/models/quartz_spitter.glb")
	if scene != null:
		var inst := scene.instantiate()
		_anim_pivot.add_child(inst)
		_anim_player = _find_animation_player(inst)
		_collect_meshes(inst)
		if _anim_player != null:
			for loop_name in ["Idle", "Walk"]:
				if _anim_player.has_animation(loop_name):
					_anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
			_build_attack_animation(inst)
			_play_anim("Idle")

	# Luminous cyan crystalline chest/jaw light
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(0.22, 0.92, 1.0)
	_glow_light.light_energy = 1.65
	_glow_light.omni_range = 6.0
	_glow_light.position = Vector3(0.0, 1.25, 0.30)
	_model_root.add_child(_glow_light)

	# Glowing charge orb telegraph in front of the split mandible during WINDUP
	_charge_orb = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.18
	sph.height = 0.36
	_charge_orb.mesh = sph
	var c_mat := StandardMaterial3D.new()
	c_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	c_mat.albedo_color = Color(0.75, 0.98, 1.0)
	c_mat.emission_enabled = true
	c_mat.emission = Color(0.28, 0.94, 1.0)
	c_mat.emission_energy_multiplier = 4.5
	_charge_orb.material_override = c_mat
	_charge_orb.position = Vector3(0.0, 1.38, 0.48)
	_charge_orb.visible = false
	_model_root.add_child(_charge_orb)

	# Billowing phosphor-cyan crystal haze around its crystalline shoulders & ribs
	_haze_particles = CrystalHaze.create_husk_haze()
	_haze_particles.scale = Vector3(0.82, 0.82, 0.82)
	_model_root.add_child(_haze_particles)

	# Clean billboarded 3D HP bar
	var bar_root := Node3D.new()
	bar_root.position = Vector3(0.0, 2.25, 0.0)
	add_child(bar_root)

	_hp_bar_bg = MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(1.0, 0.12)
	_hp_bar_bg.mesh = bg_quad
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.albedo_color = Color(0.08, 0.09, 0.11, 0.85)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hp_bar_bg.material_override = bg_mat
	bar_root.add_child(_hp_bar_bg)

	_hp_bar_fill = MeshInstance3D.new()
	var fill_quad := QuadMesh.new()
	fill_quad.size = Vector2(0.94, 0.08)
	_hp_bar_fill.mesh = fill_quad
	var fill_mat := StandardMaterial3D.new()
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fill_mat.albedo_color = Color(0.32, 0.94, 1.0, 0.95)
	fill_mat.no_depth_test = true
	_hp_bar_fill.material_override = fill_mat
	_hp_bar_fill.position = Vector3(0.0, 0.0, 0.01)
	bar_root.add_child(_hp_bar_fill)
	_update_hp_bar()


func is_alive() -> bool:
	return _state != State.DEAD


func _physics_process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0:
			_clear_hit_flash()

	if _state == State.DEAD:
		return
	delta *= status.get_tempo()

	if _fire_cooldown > 0.0:
		_fire_cooldown = maxf(0.0, _fire_cooldown - delta)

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
				_face_dir(dir, minf(1.0, delta * 9.0))
				if dist > AGGRO_RANGE * 1.6:
					_state = State.IDLE
				elif dist < PREFERRED_MIN_RANGE and not is_on_wall():
					# Skitter back to keep firing lane open!
					move_vec = -dir * (MOVE_SPEED * 0.88)
					_play_anim("Walk")
				elif dist > FIRE_RANGE or (_fire_cooldown <= 0.0 and not _has_clear_shot()):
					move_vec = _walk_dir(dir) * MOVE_SPEED
					_play_anim("Walk")
				elif _fire_cooldown <= 0.0:
					_state = State.WINDUP
					_state_timer = 0.62
					_shot_fired = false
					_charge_orb.visible = true
					_charge_orb.scale = Vector3(0.3, 0.3, 0.3)
					_face_dir(dir, 1.0)
					_play_anim("Attack", true)
					AudioManager.play_sfx("spitter_charge", 0.06, -5.0, 250)
				else:
					_play_anim("Idle")
			State.WINDUP:
				_state_timer -= delta
				_face_dir(dir, minf(1.0, delta * 6.0))
				var charge_t := clampf(1.0 - (_state_timer / 0.62), 0.0, 1.0)
				_charge_orb.scale = Vector3.ONE * lerpf(0.3, 1.45, charge_t)
				_glow_light.light_energy = lerpf(1.65, 4.2, charge_t)
				if not _shot_fired and _state_timer <= 0.22:
					_shot_fired = true
					_charge_orb.visible = false
					_glow_light.light_energy = 1.65
					_fire_quartz_bolt(dir)
				if _state_timer <= 0.0:
					_charge_orb.visible = false
					_glow_light.light_energy = 1.65
					_state = State.RECOVER
					_state_timer = 0.36
					_fire_cooldown = 1.38
					_play_anim("Idle")
			State.RECOVER:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_state = State.REPOSITION
			State.HITSTUN:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_state = State.REPOSITION

	velocity.x = move_vec.x * status.get_move_mult() + _knockback_vel.x
	velocity.z = move_vec.z * status.get_move_mult() + _knockback_vel.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	if is_instance_valid(_anim_pivot):
		var target_pos := Vector3.ZERO
		var target_rot_x := 0.0
		if _state == State.WINDUP:
			if not _shot_fired:
				var p := clampf(1.0 - (_state_timer - 0.22) / 0.40, 0.0, 1.0)
				target_pos = Vector3(0.0, 0.08 * p, -0.24 * p)
				target_rot_x = deg_to_rad(-22.0 * p)
			else:
				target_pos = Vector3(0.0, -0.04, 0.30)
				target_rot_x = deg_to_rad(24.0)
		var b := minf(1.0, delta * 16.0)
		_anim_pivot.position = _anim_pivot.position.lerp(target_pos, b)
		_anim_pivot.rotation.x = lerp_angle(_anim_pivot.rotation.x, target_rot_x, b)

	if global_position.y < -4.0:
		global_position = home_position
		velocity = Vector3.ZERO


func _build_attack_animation(inst: Node) -> void:
	# Crystal spit: arch head & torso far back while flaring claws wide, then whip forward to fire!
	EnemyRigAnim.synthesize_53_attack(_anim_player, inst, "Attack", 0.62, [
		{"t": 0.00, "idle": true},
		{
			"t": 0.34,
			"spine": Vector3(deg_to_rad(-28.0), 0.0, 0.0),
			"head": Vector3(deg_to_rad(-26.0), 0.0, 0.0),
			"arm_r": Vector3(-0.78, 0.36, -0.50),
			"fore_r": Vector3(-0.72, 0.56, -0.40),
			"arm_l": Vector3(0.78, 0.36, -0.50),
			"fore_l": Vector3(0.72, 0.56, -0.40),
		},
		{
			"t": 0.45,
			"spine": Vector3(deg_to_rad(30.0), 0.0, 0.0),
			"head": Vector3(deg_to_rad(26.0), 0.0, 0.0),
			"arm_r": Vector3(-0.48, -0.22, 0.85),
			"fore_r": Vector3(-0.36, -0.08, 0.93),
			"arm_l": Vector3(0.48, -0.22, 0.85),
			"fore_l": Vector3(0.36, -0.08, 0.93),
		},
		{"t": 0.62, "idle": true},
	])


func _has_clear_shot() -> bool:
	var height := Vector3(0.0, 1.32, 0.0)
	return not QuartzBolt3D.is_blocked(self, global_position + height, target_player.global_position + height)


func _fire_quartz_bolt(dir: Vector3) -> void:
	AudioManager.play_sfx("spitter_fire", 0.07, -3.0, 120)
	var bolt := QuartzBolt3D.new()
	bolt.position = global_position + Vector3(0.0, 1.32, 0.0) + dir * 0.65
	bolt.dir = Vector3(dir.x, 0.0, dir.z).normalized()
	bolt.target_player = target_player
	bolt.shooter = status
	bolt.damage *= damage_mult
	get_parent().add_child(bolt)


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
		_charge_orb.visible = false
		_glow_light.light_energy = 1.65
		_state = State.HITSTUN
		_state_timer = 0.30
		_play_anim("Hit", true)
	else:
		var recoil_scale := 0.28 if _state == State.WINDUP else 0.55
		_knockback_vel = Vector3(knockback.x * recoil_scale, 0.0, knockback.z * recoil_scale)


func _die() -> void:
	_state = State.DEAD
	_charge_orb.visible = false
	_hp_bar_bg.visible = false
	_hp_bar_fill.visible = false
	_glow_light.visible = false
	if _haze_particles != null:
		_haze_particles.emitting = false
	collision_layer = 0
	_play_anim("Death", true)
	AudioManager.play_sfx("enemy_death", 0.10, -2.5, 120)
	killed.emit(self)
	GameState.register_kill(roundi(XP_REWARD * status.xp_mult))


## Enemies only notice the player in their own room or across one bridge.
func _can_notice_player() -> bool:
	return floor_map == null or floor_map.is_linked(global_position, target_player.global_position)


func _walk_dir(direct: Vector3) -> Vector3:
	return direct if floor_map == null else floor_map.steer_dir(global_position, target_player.global_position)


func _update_hp_bar() -> void:
	var ratio := clampf(_hp / _max_hp, 0.0, 1.0)
	_hp_bar_fill.scale.x = maxf(0.01, ratio)
	var show_bar := _hp < _max_hp and _hp > 0.0
	_hp_bar_bg.visible = show_bar
	_hp_bar_fill.visible = show_bar


func _face_dir(dir: Vector3, weight: float) -> void:
	var yaw := atan2(dir.x, dir.z)
	_model_root.rotation.y = lerp_angle(_model_root.rotation.y, yaw, weight)


func _apply_hit_flash() -> void:
	_flash_timer = 0.14
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1.0, 0.92, 0.78)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.72, 0.38)
	flash_mat.emission_energy_multiplier = 2.2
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
	if not force and _current_anim == anim_name and _anim_player.is_playing():
		return
	_current_anim = anim_name
	var speed := 1.0
	match anim_name:
		"Attack":
			speed = 1.0
		"Walk":
			speed = 1.35
	_anim_player.play(anim_name, 0.10, speed)

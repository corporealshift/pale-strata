extends CharacterBody3D
class_name VerdigrisDredger3D
## Deep-stratum heavy brute: Verdigris Dredger.
## Armored oxidized-bronze diver carrying an ancient ballast anchor. High poise and
## crushing AoE seismic anchor slam; resists Physical & Precision, weak to Harmonic!

signal killed(enemy: Node3D)

enum State { IDLE, CHASE, WINDUP, RECOVER, HITSTUN, DEAD }

const MOVE_SPEED: float = 2.65
const AGGRO_RANGE: float = 12.5
const ATTACK_RANGE: float = 2.95
const MAX_HP: float = 178.0
const GRAVITY: float = 22.0
const XP_REWARD: int = 58
const MODEL_SCALE: float = 1.24

var target_player: Player3D
var home_position: Vector3 = Vector3.ZERO
var floor_map: StratumFloor
var hp_mult: float = 1.0
var damage_mult: float = 1.0
## Slows, bleeding and elite modifiers
var status := EnemyStatus.new()

var _max_hp: float = MAX_HP
var _hp: float = MAX_HP
var _state: State = State.IDLE
var _state_timer: float = 0.0
var _attack_dealt: bool = false
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_anim: String = ""

var _model_root: Node3D
var _anim_pivot: Node3D
var _anim_player: AnimationPlayer
var _glow_light: OmniLight3D
var _telegraph_mesh: MeshInstance3D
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
	cap.radius = 0.62
	cap.height = 2.45
	col.shape = cap
	col.position = Vector3(0.0, 1.22, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model_root)

	_anim_pivot = Node3D.new()
	_model_root.add_child(_anim_pivot)

	var scene: PackedScene = load("res://assets/models/verdigris_dredger.glb")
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

	# Warm amber-verdigris helmet porthole glow
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(0.96, 0.72, 0.28)
	_glow_light.light_energy = 1.55
	_glow_light.omni_range = 6.2
	_glow_light.position = Vector3(0.0, 1.58, 0.42)
	_model_root.add_child(_glow_light)

	# Heavy AoE Anchor Slam ground telegraph disc
	_telegraph_mesh = MeshInstance3D.new()
	var t_cyl := CylinderMesh.new()
	t_cyl.top_radius = 2.25
	t_cyl.bottom_radius = 2.25
	t_cyl.height = 0.06
	_telegraph_mesh.mesh = t_cyl
	var t_mat := StandardMaterial3D.new()
	t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t_mat.albedo_color = Color(0.95, 0.56, 0.22, 0.46)
	t_mat.emission_enabled = true
	t_mat.emission = Color(1.0, 0.60, 0.24)
	t_mat.emission_energy_multiplier = 2.4
	_telegraph_mesh.material_override = t_mat
	_telegraph_mesh.position = Vector3(0.0, 0.06, 1.35)
	_telegraph_mesh.visible = false
	_model_root.add_child(_telegraph_mesh)

	_build_hp_bar(Vector3(0.0, 2.95, 0.0), Color(0.36, 0.86, 0.68, 0.95))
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

	_knockback_vel = _knockback_vel.move_toward(Vector3.ZERO, 20.0 * delta)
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
					_state = State.CHASE
			State.CHASE:
				if dist <= ATTACK_RANGE:
					_state = State.WINDUP
					_state_timer = 0.82
					_attack_dealt = false
					_telegraph_mesh.visible = true
					_face_dir(dir, 1.0)
					_play_anim("Attack", true)
				elif dist > AGGRO_RANGE * 1.7:
					_state = State.IDLE
				else:
					_play_anim("Walk")
					var walk_dir := _walk_dir(dir)
					move_vec = walk_dir * MOVE_SPEED
					_face_dir(walk_dir, minf(1.0, delta * 7.5))
			State.WINDUP:
				_state_timer -= delta
				var pulse := 0.72 + 0.35 * (1.0 - clampf(_state_timer / 0.82, 0.0, 1.0))
				_telegraph_mesh.scale = Vector3(pulse, 1.0, pulse)
				if not _attack_dealt and _state_timer <= 0.32:
					_attack_dealt = true
					_telegraph_mesh.visible = false
					var slam_pos := global_position + dir * 1.45
					CombatVFX3D.spawn_skill_vfx(get_parent(), "self", slam_pos, dir, 2.7, Color(0.32, 0.86, 0.70), true)
					AudioManager.play_sfx("seismic_slam", 0.08, -2.5, 160)
					var p_dist := Vector2(target_player.global_position.x - slam_pos.x, target_player.global_position.z - slam_pos.z).length()
					if p_dist <= 2.65:
						CombatVFX3D.spawn_hit_burst(get_parent(), target_player.global_position + Vector3(0.0, 1.2, 0.0), Color(0.95, 0.65, 0.25), true)
						status.strike(target_player, 24.0 * damage_mult)
				if _state_timer <= 0.0:
					_telegraph_mesh.visible = false
					_state = State.RECOVER
					_state_timer = 0.56
					_play_anim("Idle")
			State.RECOVER:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_state = State.CHASE
			State.HITSTUN:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_state = State.CHASE

	velocity.x = move_vec.x * status.get_move_mult() + _knockback_vel.x
	velocity.z = move_vec.z * status.get_move_mult() + _knockback_vel.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	if is_instance_valid(_anim_pivot):
		var target_pos := Vector3.ZERO
		var target_rot_x := 0.0
		if _state == State.WINDUP:
			if not _attack_dealt:
				var p := clampf(1.0 - (_state_timer - 0.32) / 0.50, 0.0, 1.0)
				target_pos = Vector3(0.0, 0.14 * p, -0.22 * p)
				target_rot_x = deg_to_rad(-18.0 * p)
			else:
				var sp := clampf(1.0 - _state_timer / 0.32, 0.0, 1.0)
				var k := 1.0 - pow(sp, 1.6)
				target_pos = Vector3(0.0, -0.10 * k, 0.32 * k)
				target_rot_x = deg_to_rad(26.0 * k)
		var b := minf(1.0, delta * 15.0)
		_anim_pivot.position = _anim_pivot.position.lerp(target_pos, b)
		_anim_pivot.rotation.x = lerp_angle(_anim_pivot.rotation.x, target_rot_x, b)
	if global_position.y < -4.0:
		global_position = home_position
		velocity = Vector3.ZERO


func _build_attack_animation(inst: Node) -> void:
	# Heavy two-handed anchor hoist high overhead, then crushing seismic smash straight into the floor!
	EnemyRigAnim.synthesize_53_attack(_anim_player, inst, "Attack", 0.82, [
		{"t": 0.00, "idle": true},
		{
			"t": 0.42,
			"spine": Vector3(deg_to_rad(-24.0), deg_to_rad(-10.0), 0.0),
			"head": Vector3(deg_to_rad(-16.0), 0.0, 0.0),
			"arm_r": Vector3(-0.24, 0.94, -0.22),
			"fore_r": Vector3(-0.10, 0.98, 0.14),
			"arm_l": Vector3(0.24, 0.94, -0.22),
			"fore_l": Vector3(0.10, 0.98, 0.14),
		},
		{
			"t": 0.54,
			"spine": Vector3(deg_to_rad(34.0), deg_to_rad(8.0), 0.0),
			"head": Vector3(deg_to_rad(18.0), 0.0, 0.0),
			"arm_r": Vector3(-0.14, -0.78, 0.60),
			"fore_r": Vector3(-0.08, -0.84, 0.54),
			"arm_l": Vector3(0.14, -0.78, 0.60),
			"fore_l": Vector3(0.08, -0.84, 0.54),
		},
		{
			"t": 0.66,
			"spine": Vector3(deg_to_rad(28.0), deg_to_rad(6.0), 0.0),
			"head": Vector3(deg_to_rad(14.0), 0.0, 0.0),
			"arm_r": Vector3(-0.16, -0.72, 0.66),
			"fore_r": Vector3(-0.10, -0.78, 0.62),
			"arm_l": Vector3(0.16, -0.72, 0.66),
			"fore_l": Vector3(0.10, -0.78, 0.62),
		},
		{"t": 0.82, "idle": true},
	])


func take_damage(amount: float, knockback: Vector3, _accent: Color, interrupt: bool = false) -> void:
	if _state == State.DEAD:
		return
	amount = status.take_hit(amount, interrupt)
	interrupt = interrupt and status.staggers()
	_hp = maxf(0.0, _hp - amount)
	_apply_hit_flash()
	_update_hp_bar()
	if _hp <= 0.0:
		_knockback_vel = Vector3(knockback.x * 0.5, 0.0, knockback.z * 0.5)
		_die()
	elif interrupt:
		_knockback_vel = Vector3(knockback.x * 0.55, 0.0, knockback.z * 0.55)
		_telegraph_mesh.visible = false
		_state = State.HITSTUN
		_state_timer = 0.28
		_play_anim("Hit", true)
	else:
		_knockback_vel = Vector3(knockback.x * 0.16, 0.0, knockback.z * 0.16)


func _die() -> void:
	_state = State.DEAD
	_telegraph_mesh.visible = false
	_hp_bar_bg.visible = false
	_hp_bar_fill.visible = false
	_glow_light.visible = false
	collision_layer = 0
	_play_anim("Death", true)
	AudioManager.play_sfx("enemy_death", 0.07, -1.5, 120)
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
	var bg_q := QuadMesh.new()
	bg_q.size = Vector2(1.25, 0.14)
	_hp_bar_bg.mesh = bg_q
	var bg_m := StandardMaterial3D.new()
	bg_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_m.albedo_color = Color(0.08, 0.09, 0.11, 0.85)
	bg_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hp_bar_bg.material_override = bg_m
	bar_root.add_child(_hp_bar_bg)
	_hp_bar_fill = MeshInstance3D.new()
	var f_q := QuadMesh.new()
	f_q.size = Vector2(1.18, 0.09)
	_hp_bar_fill.mesh = f_q
	var f_m := StandardMaterial3D.new()
	f_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	f_m.albedo_color = fill_col
	f_m.no_depth_test = true
	_hp_bar_fill.material_override = f_m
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
	var speed := 0.92 if anim_name == "Walk" else 1.0
	_anim_player.play(anim_name, 0.12, speed)

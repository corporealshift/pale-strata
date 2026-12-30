extends CharacterBody3D
class_name ShaleColossus3D
## Hulking obsidian & magma-veined rock golem: Shale Colossus.
## Unstoppable heavy juggernaut that unleashes a scorching Molten Fissure Quake!
## Resists Physical & Precision, weak to Quake & Harmonic.

signal killed(enemy: Node3D)

enum State { IDLE, CHASE, WINDUP, RECOVER, HITSTUN, DEAD }

const MOVE_SPEED: float = 2.35
const AGGRO_RANGE: float = 12.0
const ATTACK_RANGE: float = 3.2
const MAX_HP: float = 235.0
const GRAVITY: float = 22.0
const XP_REWARD: int = 72
const MODEL_SCALE: float = 1.38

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
	cap.radius = 0.72
	cap.height = 2.75
	col.shape = cap
	col.position = Vector3(0.0, 1.38, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model_root)

	_anim_pivot = Node3D.new()
	_model_root.add_child(_anim_pivot)

	var scene: PackedScene = load("res://assets/models/shale_colossus.glb")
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

	# Molten amber fissure core light glowing from the Colossus's cracked chest
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(1.0, 0.44, 0.14)
	_glow_light.light_energy = 2.4
	_glow_light.omni_range = 7.5
	_glow_light.position = Vector3(0.0, 1.42, 0.45)
	_model_root.add_child(_glow_light)

	# Massive fiery magma quake telegraph ring
	_telegraph_mesh = MeshInstance3D.new()
	var t_cyl := CylinderMesh.new()
	t_cyl.top_radius = 2.75
	t_cyl.bottom_radius = 2.75
	t_cyl.height = 0.06
	_telegraph_mesh.mesh = t_cyl
	var t_mat := StandardMaterial3D.new()
	t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t_mat.albedo_color = Color(1.0, 0.34, 0.10, 0.48)
	t_mat.emission_enabled = true
	t_mat.emission = Color(1.0, 0.42, 0.12)
	t_mat.emission_energy_multiplier = 2.8
	_telegraph_mesh.material_override = t_mat
	_telegraph_mesh.position = Vector3(0.0, 0.06, 0.0)
	_telegraph_mesh.visible = false
	_model_root.add_child(_telegraph_mesh)

	_build_hp_bar(Vector3(0.0, 3.35, 0.0), Color(1.0, 0.50, 0.18, 0.95))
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

	_knockback_vel = _knockback_vel.move_toward(Vector3.ZERO, 24.0 * delta)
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
					_state_timer = 0.94
					_attack_dealt = false
					_telegraph_mesh.visible = true
					_face_dir(dir, 1.0)
					_play_anim("Attack", true)
				elif dist > AGGRO_RANGE * 1.65:
					_state = State.IDLE
				else:
					_play_anim("Walk")
					var walk_dir := _walk_dir(dir)
					move_vec = walk_dir * MOVE_SPEED
					_face_dir(walk_dir, minf(1.0, delta * 6.0))
			State.WINDUP:
				_state_timer -= delta
				var ct := clampf(1.0 - (_state_timer / 0.94), 0.0, 1.0)
				_telegraph_mesh.scale = Vector3(0.55 + 0.55 * ct, 1.0, 0.55 + 0.55 * ct)
				_glow_light.light_energy = lerpf(2.4, 5.4, ct)
				if not _attack_dealt and _state_timer <= 0.34:
					_attack_dealt = true
					_telegraph_mesh.visible = false
					_glow_light.light_energy = 2.4
					CombatVFX3D.spawn_skill_vfx(get_parent(), "self", global_position, dir, 3.8, Color(1.0, 0.44, 0.12), true)
					AudioManager.play_sfx("colossus_slam", 0.07, -0.5, 160)
					if dist <= 3.75:
						CombatVFX3D.spawn_hit_burst(get_parent(), target_player.global_position + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.48, 0.14), true)
						status.strike(target_player, 29.0 * damage_mult)
				if _state_timer <= 0.0:
					_telegraph_mesh.visible = false
					_glow_light.light_energy = 2.4
					_state = State.RECOVER
					_state_timer = 0.65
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
				var p := clampf(1.0 - (_state_timer - 0.34) / 0.60, 0.0, 1.0)
				target_pos = Vector3(0.0, 0.20 * p, -0.22 * p)
				target_rot_x = deg_to_rad(-20.0 * p)
			else:
				var sp := clampf(1.0 - _state_timer / 0.34, 0.0, 1.0)
				var k := 1.0 - pow(sp, 1.55)
				target_pos = Vector3(0.0, -0.14 * k, 0.34 * k)
				target_rot_x = deg_to_rad(30.0 * k)
		var b := minf(1.0, delta * 14.0)
		_anim_pivot.position = _anim_pivot.position.lerp(target_pos, b)
		_anim_pivot.rotation.x = lerp_angle(_anim_pivot.rotation.x, target_rot_x, b)
	if global_position.y < -4.0:
		global_position = home_position
		velocity = Vector3.ZERO


func _build_attack_animation(inst: Node) -> void:
	# Towering double-fist molten titan lift, then earth-shattering slam straight into the stone!
	EnemyRigAnim.synthesize_53_attack(_anim_player, inst, "Attack", 0.94, [
		{"t": 0.00, "idle": true},
		{
			"t": 0.52,
			"spine": Vector3(deg_to_rad(-28.0), 0.0, 0.0),
			"head": Vector3(deg_to_rad(-22.0), 0.0, 0.0),
			"arm_r": Vector3(-0.38, 0.90, -0.22),
			"fore_r": Vector3(-0.22, 0.96, 0.14),
			"arm_l": Vector3(0.38, 0.90, -0.22),
			"fore_l": Vector3(0.22, 0.96, 0.14),
		},
		{
			"t": 0.64,
			"spine": Vector3(deg_to_rad(38.0), 0.0, 0.0),
			"head": Vector3(deg_to_rad(22.0), 0.0, 0.0),
			"arm_r": Vector3(-0.20, -0.82, 0.54),
			"fore_r": Vector3(-0.14, -0.86, 0.48),
			"arm_l": Vector3(0.20, -0.82, 0.54),
			"fore_l": Vector3(0.14, -0.86, 0.48),
		},
		{
			"t": 0.78,
			"spine": Vector3(deg_to_rad(32.0), 0.0, 0.0),
			"head": Vector3(deg_to_rad(16.0), 0.0, 0.0),
			"arm_r": Vector3(-0.22, -0.76, 0.60),
			"fore_r": Vector3(-0.16, -0.80, 0.56),
			"arm_l": Vector3(0.22, -0.76, 0.60),
			"fore_l": Vector3(0.16, -0.80, 0.56),
		},
		{"t": 0.94, "idle": true},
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
		_knockback_vel = Vector3(knockback.x * 0.35, 0.0, knockback.z * 0.35)
		_die()
	elif interrupt:
		_knockback_vel = Vector3(knockback.x * 0.38, 0.0, knockback.z * 0.38)
		_telegraph_mesh.visible = false
		_glow_light.light_energy = 2.4
		_state = State.HITSTUN
		_state_timer = 0.24
		_play_anim("Hit", true)
	else:
		_knockback_vel = Vector3(knockback.x * 0.08, 0.0, knockback.z * 0.08)


func _die() -> void:
	_state = State.DEAD
	_telegraph_mesh.visible = false
	_hp_bar_bg.visible = false
	_hp_bar_fill.visible = false
	_glow_light.visible = false
	collision_layer = 0
	_play_anim("Death", true)
	AudioManager.play_sfx("enemy_death", 0.06, -1.0, 120)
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
	bg_q.size = Vector2(1.42, 0.16)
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
	f_q.size = Vector2(1.34, 0.10)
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
	_anim_player.play(anim_name, 0.14, 0.80 if anim_name == "Walk" else 1.0)

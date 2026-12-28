extends CharacterBody3D
class_name ChalkStalker3D
## Stratum I fast flanking predator: Chalk Stalker.
## Low, wiry, razor-clawed calcified hunter that darts rapidly in flanking arcs
## and unleashes quick ochre-sparking scythe-claw lunges.

signal killed(enemy: Node3D)

enum State { IDLE, FLANK, WINDUP, RECOVER, HITSTUN, DEAD }

const MOVE_SPEED: float = 4.85
const AGGRO_RANGE: float = 12.5
const ATTACK_RANGE: float = 2.05
const MAX_HP: float = 68.0
const GRAVITY: float = 22.0
const XP_REWARD: int = 30
const STALKER_SCALE: float = 0.88

var target_player: Player3D
var home_position: Vector3 = Vector3.ZERO
## Set by the spawner before the enemy enters the tree. Without a map it walks straight.
var floor_map: StratumFloor
var hp_mult: float = 1.0
var damage_mult: float = 1.0
## Slows, bleeding and elite modifiers
var status := EnemyStatus.new()
var flank_side: float = 1.0

var _max_hp: float = MAX_HP
var _hp: float = MAX_HP
var _state: State = State.IDLE
var _state_timer: float = 0.0
var _attack_dealt: bool = false
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_anim: String = ""

var _model_root: Node3D
var _anim_player: AnimationPlayer
var _eye_light: OmniLight3D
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
	cap.radius = 0.38
	cap.height = 1.48
	col.shape = cap
	col.position = Vector3(0.0, 0.74, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.scale = Vector3(STALKER_SCALE, STALKER_SCALE, STALKER_SCALE)
	add_child(_model_root)

	var scene: PackedScene = load("res://assets/models/chalk_stalker.glb")
	if scene != null:
		var inst := scene.instantiate()
		_model_root.add_child(inst)
		_anim_player = _find_animation_player(inst)
		_collect_meshes(inst)
		if _anim_player != null:
			for loop_name in ["Idle", "Run"]:
				if _anim_player.has_animation(loop_name):
					_anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
			_play_anim("Idle")

	# Faint warm ochre-amber predator eye glint
	_eye_light = OmniLight3D.new()
	_eye_light.light_color = Color(1.0, 0.68, 0.24)
	_eye_light.light_energy = 0.95
	_eye_light.omni_range = 3.8
	_eye_light.position = Vector3(0.0, 1.28, 0.32)
	_model_root.add_child(_eye_light)

	# Quick narrow lunge telegraph
	_telegraph_mesh = MeshInstance3D.new()
	var t_cyl := CylinderMesh.new()
	t_cyl.top_radius = 1.30
	t_cyl.bottom_radius = 1.30
	t_cyl.height = 0.05
	_telegraph_mesh.mesh = t_cyl
	var t_mat := StandardMaterial3D.new()
	t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t_mat.albedo_color = Color(1.0, 0.52, 0.22, 0.42)
	t_mat.emission_enabled = true
	t_mat.emission = Color(1.0, 0.56, 0.24)
	t_mat.emission_energy_multiplier = 2.0
	_telegraph_mesh.material_override = t_mat
	_telegraph_mesh.position = Vector3(0.0, 0.06, 0.95)
	_telegraph_mesh.visible = false
	_model_root.add_child(_telegraph_mesh)

	# Billboarded 3D HP bar
	var bar_root := Node3D.new()
	bar_root.position = Vector3(0.0, 1.95, 0.0)
	add_child(bar_root)

	_hp_bar_bg = MeshInstance3D.new()
	var bg_quad := QuadMesh.new()
	bg_quad.size = Vector2(0.92, 0.11)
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
	fill_quad.size = Vector2(0.86, 0.07)
	_hp_bar_fill.mesh = fill_quad
	var fill_mat := StandardMaterial3D.new()
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fill_mat.albedo_color = Color(0.98, 0.68, 0.28, 0.95)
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
					_state = State.FLANK
			State.FLANK:
				if dist <= ATTACK_RANGE:
					_state = State.WINDUP
					_state_timer = 0.38
					_attack_dealt = false
					_telegraph_mesh.visible = true
					_face_dir(dir, 1.0)
					_play_anim("Attack", true)
				elif dist > AGGRO_RANGE * 1.65:
					_state = State.IDLE
				else:
					# Dart in along a subtle curved flanking arc when at mid-range
					var walk_dir := _walk_dir(dir)
					var perp := Vector3(-walk_dir.z, 0.0, walk_dir.x) * flank_side
					var flank_weight := clampf((dist - 2.2) / 5.0, 0.0, 0.36)
					# No curving on the way to a bridge, or it would miss the opening
					if floor_map != null and floor_map.hops_between(global_position, target_player.global_position) > 0:
						flank_weight = 0.0
					var chase_dir := (walk_dir + perp * flank_weight).normalized()
					move_vec = chase_dir * MOVE_SPEED
					_face_dir(chase_dir, minf(1.0, delta * 12.0))
					_play_anim("Run")
			State.WINDUP:
				_state_timer -= delta
				if not _attack_dealt and _state_timer <= 0.20:
					_attack_dealt = true
					_telegraph_mesh.visible = false
					CombatVFX3D.spawn_claw_slash(get_parent(), global_position, dir, ATTACK_RANGE, Color(1.0, 0.68, 0.28))
					AudioManager.play_sfx("stalker_lunge", 0.10, -4.5, 120)
					if dist <= ATTACK_RANGE + 0.55:
						CombatVFX3D.spawn_hit_burst(get_parent(), target_player.global_position + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.68, 0.28), false)
						status.strike(target_player, 12.0 * damage_mult)
				if _state_timer <= 0.0:
					_telegraph_mesh.visible = false
					_state = State.RECOVER
					_state_timer = 0.28
					_play_anim("Idle")
			State.RECOVER:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_state = State.FLANK
			State.HITSTUN:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_state = State.FLANK

	velocity.x = move_vec.x * status.get_move_mult() + _knockback_vel.x
	velocity.z = move_vec.z * status.get_move_mult() + _knockback_vel.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	if global_position.y < -4.0:
		global_position = home_position
		velocity = Vector3.ZERO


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
		_telegraph_mesh.visible = false
		_state = State.HITSTUN
		_state_timer = 0.32
		_play_anim("Hit", true)
	else:
		var recoil_scale := 0.25 if _state == State.WINDUP else 0.55
		_knockback_vel = Vector3(knockback.x * recoil_scale, 0.0, knockback.z * recoil_scale)


func _die() -> void:
	_state = State.DEAD
	_telegraph_mesh.visible = false
	_hp_bar_bg.visible = false
	_hp_bar_fill.visible = false
	_eye_light.visible = false
	collision_layer = 0
	_play_anim("Death", true)
	AudioManager.play_sfx("enemy_death", 0.12, -3.0, 120)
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
			speed = 1.55
		"Run":
			speed = 1.35
	_anim_player.play(anim_name, 0.08, speed)

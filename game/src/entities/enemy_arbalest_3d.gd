extends CharacterBody3D
class_name MarrowArbalest3D
## Skeletal long-range sniper: Marrow Arbalest.
## Skirmishes at long range, locks a glowing emerald-gold laser aim-line onto the Delver
## during windup, then fires a blazing fast Marrow Bolt! Weak to Physical & Quake.

signal killed(enemy: Node3D)

enum State { IDLE, REPOSITION, WINDUP, RECOVER, HITSTUN, DEAD }

const MOVE_SPEED: float = 3.85
const AGGRO_RANGE: float = 15.5
const PREFERRED_MIN_RANGE: float = 6.2
const FIRE_RANGE: float = 13.5
const MAX_HP: float = 78.0
const GRAVITY: float = 22.0
const XP_REWARD: int = 48
const MODEL_SCALE: float = 1.08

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
var _fire_cooldown: float = 0.85
var _shot_fired: bool = false
var _locked_dir: Vector3 = Vector3.FORWARD
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_anim: String = ""

var _model_root: Node3D
var _anim_pivot: Node3D
var _anim_player: AnimationPlayer
var _glow_light: OmniLight3D
var _aim_beam: MeshInstance3D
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
	cap.height = 1.98
	col.shape = cap
	col.position = Vector3(0.0, 0.99, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model_root)

	_anim_pivot = Node3D.new()
	_model_root.add_child(_anim_pivot)

	var scene: PackedScene = load("res://assets/models/marrow_arbalest.glb")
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

	# Eerie glowing emerald ocular light
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(0.32, 0.96, 0.46)
	_glow_light.light_energy = 1.45
	_glow_light.omni_range = 5.4
	_glow_light.position = Vector3(0.0, 1.56, 0.28)
	_model_root.add_child(_glow_light)

	# Glowing sniper aim-telegraph line (projects straight forward along +Z of _model_root!)
	_aim_beam = MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.06, 0.05, 11.5)
	_aim_beam.mesh = bmesh
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(0.55, 1.0, 0.42, 0.55)
	bmat.emission_enabled = true
	bmat.emission = Color(0.45, 1.0, 0.36)
	bmat.emission_energy_multiplier = 3.2
	_aim_beam.material_override = bmat
	_aim_beam.position = Vector3(0.0, 1.25, 6.1)
	_aim_beam.visible = false
	_model_root.add_child(_aim_beam)

	_build_hp_bar(Vector3(0.0, 2.45, 0.0), Color(0.46, 0.96, 0.48, 0.95))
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
				_face_dir(dir, minf(1.0, delta * 9.5))
				if dist > AGGRO_RANGE * 1.65:
					_state = State.IDLE
				elif dist < PREFERRED_MIN_RANGE and not is_on_wall():
					move_vec = -dir * (MOVE_SPEED * 0.92)
					_play_anim("Walk")
				elif dist > FIRE_RANGE or (_fire_cooldown <= 0.0 and not _has_clear_shot()):
					move_vec = _walk_dir(dir) * MOVE_SPEED
					_play_anim("Walk")
				elif _fire_cooldown <= 0.0:
					_state = State.WINDUP
					_state_timer = 0.78
					_shot_fired = false
					_locked_dir = dir
					_aim_beam.visible = true
					_face_dir(dir, 1.0)
					_play_anim("Attack", true)
				else:
					_play_anim("Idle")
			State.WINDUP:
				_state_timer -= delta
				# Track player for first half of aim, then lock aim line so player can sidestep!
				if _state_timer > 0.34:
					_locked_dir = dir
					_face_dir(dir, minf(1.0, delta * 9.0))
				if not _shot_fired and _state_timer <= 0.16:
					_shot_fired = true
					_aim_beam.visible = false
					_fire_sniper_bolt(_locked_dir)
				if _state_timer <= 0.0:
					_aim_beam.visible = false
					_state = State.RECOVER
					_state_timer = 0.38
					_fire_cooldown = 1.65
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
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	if is_instance_valid(_anim_pivot):
		var target_pos := Vector3.ZERO
		var target_rot_x := 0.0
		if _state == State.WINDUP:
			if not _shot_fired:
				var p := clampf(1.0 - (_state_timer - 0.16) / 0.62, 0.0, 1.0)
				target_pos = Vector3(0.0, -0.05 * p, 0.10 * p)
				target_rot_x = deg_to_rad(8.0 * p)
			else:
				# Crisp crossbow sniper kickback!
				target_pos = Vector3(0.0, 0.04, -0.26)
				target_rot_x = deg_to_rad(-16.0)
		var b := minf(1.0, delta * 16.0)
		_anim_pivot.position = _anim_pivot.position.lerp(target_pos, b)
		_anim_pivot.rotation.x = lerp_angle(_anim_pivot.rotation.x, target_rot_x, b)
	if global_position.y < -4.0:
		global_position = home_position
		velocity = Vector3.ZERO


func _build_attack_animation(inst: Node) -> void:
	# Sniper brace: raise crossbow straight down the emerald sightline, lock steady, then sharp recoil kick!
	EnemyRigAnim.synthesize_53_attack(_anim_player, inst, "Attack", 0.78, [
		{"t": 0.00, "idle": true},
		{
			"t": 0.18,
			"spine": Vector3(deg_to_rad(8.0), deg_to_rad(-16.0), 0.0),
			"head": Vector3(deg_to_rad(6.0), deg_to_rad(14.0), 0.0),
			"arm_r": Vector3(0.08, 0.02, 0.99),
			"fore_r": Vector3(0.06, 0.10, 0.99),
			"arm_l": Vector3(-0.34, -0.08, 0.94),
			"fore_l": Vector3(-0.54, 0.12, 0.83),
		},
		{
			"t": 0.58,
			"spine": Vector3(deg_to_rad(10.0), deg_to_rad(-18.0), 0.0),
			"head": Vector3(deg_to_rad(8.0), deg_to_rad(16.0), 0.0),
			"arm_r": Vector3(0.08, 0.04, 0.99),
			"fore_r": Vector3(0.06, 0.12, 0.99),
			"arm_l": Vector3(-0.34, -0.06, 0.94),
			"fore_l": Vector3(-0.54, 0.14, 0.83),
		},
		{
			"t": 0.66,
			"spine": Vector3(deg_to_rad(-18.0), deg_to_rad(-8.0), 0.0),
			"head": Vector3(deg_to_rad(-14.0), deg_to_rad(8.0), 0.0),
			"arm_r": Vector3(0.04, 0.42, 0.90),
			"fore_r": Vector3(0.02, 0.58, 0.81),
			"arm_l": Vector3(-0.28, 0.24, 0.93),
			"fore_l": Vector3(-0.46, 0.44, 0.77),
		},
		{"t": 0.78, "idle": true},
	])


func _fire_sniper_bolt(dir: Vector3) -> void:
	AudioManager.play_sfx("arbalest_snap", 0.08, -2.5, 120)
	var bolt := QuartzBolt3D.new()
	bolt.position = global_position + Vector3(0.0, 1.32, 0.0) + dir * 0.75
	bolt.dir = Vector3(dir.x, 0.0, dir.z).normalized()
	bolt.speed = 16.8
	bolt.tint = Color(0.46, 1.0, 0.38)
	bolt.target_player = target_player
	bolt.shooter = status
	bolt.damage = 20.0 * damage_mult
	get_parent().add_child(bolt)


func _has_clear_shot() -> bool:
	var h := Vector3(0.0, 1.32, 0.0)
	return not QuartzBolt3D.is_blocked(self, global_position + h, target_player.global_position + h)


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
		_aim_beam.visible = false
		_state = State.HITSTUN
		_state_timer = 0.34
		_play_anim("Hit", true)
	else:
		_knockback_vel = Vector3(knockback.x * 0.48, 0.0, knockback.z * 0.48)


func _die() -> void:
	_state = State.DEAD
	_aim_beam.visible = false
	_hp_bar_bg.visible = false
	_hp_bar_fill.visible = false
	_glow_light.visible = false
	collision_layer = 0
	_play_anim("Death", true)
	AudioManager.play_sfx("enemy_death", 0.10, -2.5, 120)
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
	bg_q.size = Vector2(1.0, 0.12)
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
	f_q.size = Vector2(0.94, 0.08)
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
	_anim_player.play(anim_name, 0.10, 1.25 if anim_name == "Walk" else 1.0)

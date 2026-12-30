extends CharacterBody3D
class_name CisternWraith3D
## Mid-depth flooded ruin phantom: Cistern Wraith.
## Glides smoothly toward prey and lashes out with chilled groundwater claws/bolts
## that drain a sliver of the player's Energy on hit. Weak to Harmonic & Precision; resists Physical.

signal killed(enemy: Node3D)

enum State { IDLE, GLIDE, WINDUP, RECOVER, HITSTUN, DEAD }

const MOVE_SPEED: float = 3.85
const AGGRO_RANGE: float = 13.5
const ATTACK_RANGE: float = 2.55
const MAX_HP: float = 114.0
const GRAVITY: float = 22.0
const XP_REWARD: int = 44
const ENERGY_DRAIN: float = 9.0
const MODEL_SCALE: float = 1.04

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
var _attack_dealt: bool = false
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_anim: String = ""
var _hover_time: float = 0.0
var _strike_anim_timer: float = 0.0
var _hit_recoil: float = 0.0

var _model_root: Node3D
var _anim_pivot: Node3D
var _rig: EnemyRigAnim.Rig7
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
	cap.radius = 0.44
	cap.height = 2.05
	col.shape = cap
	col.position = Vector3(0.0, 1.04, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model_root)

	_anim_pivot = Node3D.new()
	_model_root.add_child(_anim_pivot)

	var path := "res://assets/models/cistern_wraith.glb"
	var scene: PackedScene = load(path) if ResourceLoader.exists(path) else load("res://assets/models/chalk_acolyte.glb")
	if scene != null:
		var inst := scene.instantiate()
		_anim_pivot.add_child(inst)
		_anim_player = _find_animation_player(inst)
		_collect_meshes(inst)
		_rig = EnemyRigAnim.Rig7.bind(inst)
		if _rig.is_valid() and _rig.has_bone("Base_L"):
			if _anim_player != null:
				_anim_player.stop()
				_anim_player = null
		elif _anim_player != null:
			for loop_name in ["Idle", "Walk"]:
				if _anim_player.has_animation(loop_name):
					_anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
			_play_anim("Idle")

	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(0.28, 0.90, 0.98)
	_glow_light.light_energy = 1.65
	_glow_light.omni_range = 5.5
	_glow_light.position = Vector3(0.0, 1.55, 0.25)
	_model_root.add_child(_glow_light)

	_telegraph_mesh = MeshInstance3D.new()
	var t_cyl := CylinderMesh.new()
	t_cyl.top_radius = 1.55
	t_cyl.bottom_radius = 1.55
	t_cyl.height = 0.05
	_telegraph_mesh.mesh = t_cyl
	var t_mat := StandardMaterial3D.new()
	t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t_mat.albedo_color = Color(0.26, 0.88, 1.0, 0.40)
	t_mat.emission_enabled = true
	t_mat.emission = Color(0.32, 0.92, 1.0)
	t_mat.emission_energy_multiplier = 2.4
	_telegraph_mesh.material_override = t_mat
	_telegraph_mesh.position = Vector3(0.0, 0.06, 1.15)
	_telegraph_mesh.visible = false
	_model_root.add_child(_telegraph_mesh)

	_build_hp_bar(Vector3(0.0, 2.45, 0.0), Color(0.34, 0.90, 1.0, 0.95))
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
	_hover_time += delta
	delta *= status.get_tempo()

	_knockback_vel = _knockback_vel.move_toward(Vector3.ZERO, 14.0 * delta)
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
					_state = State.GLIDE
			State.GLIDE:
				if dist > AGGRO_RANGE * 1.7:
					_state = State.IDLE
				elif dist <= ATTACK_RANGE:
					_state = State.WINDUP
					_state_timer = 0.56
					_attack_dealt = false
					_telegraph_mesh.visible = true
					_face_dir(dir, 1.0)
					_play_anim("Attack", true)
				else:
					var steer := _walk_dir(dir)
					move_vec = steer * MOVE_SPEED
					_face_dir(steer, minf(1.0, delta * 9.0))
					_play_anim("Walk")
			State.WINDUP:
				_state_timer -= delta
				if not _attack_dealt and _state_timer <= 0.16:
					_attack_dealt = true
					_strike_anim_timer = 0.42
					_telegraph_mesh.visible = false
					if get_parent() != null:
						CombatVFX3D.spawn_claw_slash(get_parent(), global_position, dir, ATTACK_RANGE * 1.05, Color(0.28, 0.92, 1.0))
					AudioManager.play_sfx("wraith_drain", 0.12, -4.5, 90)
					if dist <= ATTACK_RANGE + 0.85 and target_player.is_alive():
						status.strike(target_player, 17.0 * damage_mult)
						GameState.spend_energy(minf(GameState.energy, ENERGY_DRAIN))
						CombatVFX3D.spawn_self_pulse(get_parent(), target_player.global_position, 1.8, Color(0.28, 0.92, 1.0))
				if _state_timer <= 0.0:
					_state = State.RECOVER
					_state_timer = 0.65
			State.RECOVER:
				_state_timer -= delta
				_play_anim("Idle")
				if _state_timer <= 0.0:
					_state = State.GLIDE
			State.HITSTUN:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_state = State.GLIDE

	velocity.x = move_vec.x * status.get_move_mult() + _knockback_vel.x
	velocity.z = move_vec.z * status.get_move_mult() + _knockback_vel.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	_update_wraith_anim(delta, Vector2(move_vec.x, move_vec.z).length())
	if global_position.y < -4.0:
		global_position = home_position
		velocity = Vector3.ZERO


func _update_wraith_anim(delta: float, spd: float) -> void:
	if not is_instance_valid(_anim_pivot):
		return
	_hit_recoil = maxf(0.0, _hit_recoil - delta * 6.5)
	if _strike_anim_timer > 0.0:
		_strike_anim_timer = maxf(0.0, _strike_anim_timer - delta)

	var t := _hover_time
	var hover_y := 0.14 + sin(t * 3.1) * 0.10
	var p_pos := Vector3(0.0, hover_y, 0.0)
	var p_rot := Vector3(0.0, 0.0, sin(t * 2.3) * deg_to_rad(4.5))
	var spine := Vector3.ZERO
	var head := Vector3.ZERO
	var arm_l := Vector3.ZERO
	var arm_r := Vector3.ZERO
	var base_l := Vector3(sin(t * 2.8) * deg_to_rad(8.0), 0.0, deg_to_rad(-4.0))
	var base_r := Vector3(-sin(t * 2.8) * deg_to_rad(8.0), 0.0, deg_to_rad(4.0))

	if _state == State.WINDUP and not _attack_dealt:
		# Rise high, coil spine back, spread and lift both spectral claws overhead!
		var p := clampf(1.0 - (_state_timer - 0.16) / 0.40, 0.0, 1.0)
		var ep := pow(p, 0.78)
		var tremble := sin(t * 48.0) * deg_to_rad(3.0) * ep
		p_pos += Vector3(0.0, 0.28 * ep, -0.28 * ep)
		p_rot = Vector3(deg_to_rad(-18.0 * ep), tremble, tremble)
		spine = Vector3(deg_to_rad(-22.0 * ep), deg_to_rad(-14.0 * ep), 0.0)
		head = Vector3(deg_to_rad(-18.0 * ep), deg_to_rad(10.0 * ep), 0.0)
		arm_l = Vector3(deg_to_rad(-115.0 * ep), 0.0, deg_to_rad(-44.0 * ep))
		arm_r = Vector3(deg_to_rad(-115.0 * ep), 0.0, deg_to_rad(44.0 * ep))
		base_l = Vector3(deg_to_rad(-16.0 * ep), 0.0, deg_to_rad(-10.0 * ep))
		base_r = Vector3(deg_to_rad(-16.0 * ep), 0.0, deg_to_rad(10.0 * ep))
	elif _strike_anim_timer > 0.0:
		# Whipping ghostly lunge + wide double-claw rending slash across target!
		var st := 1.0 - (_strike_anim_timer / 0.42)
		var k := sin(minf(1.0, st * 3.6) * PI * 0.5) if st < 0.22 else pow(maxf(0.0, 1.0 - (st - 0.22) / 0.78), 1.35)
		p_pos += Vector3(0.0, -0.04 * k, 0.58 * k)
		p_rot = Vector3(deg_to_rad(24.0 * k), deg_to_rad(12.0 * k), 0.0)
		spine = Vector3(deg_to_rad(32.0 * k), deg_to_rad(18.0 * k), 0.0)
		head = Vector3(deg_to_rad(16.0 * k), 0.0, 0.0)
		arm_l = Vector3(deg_to_rad(-42.0 * k), deg_to_rad(26.0 * k), deg_to_rad(34.0 * k))
		arm_r = Vector3(deg_to_rad(-42.0 * k), deg_to_rad(-26.0 * k), deg_to_rad(-34.0 * k))
		base_l = Vector3(deg_to_rad(34.0 * k), 0.0, deg_to_rad(-12.0 * k))
		base_r = Vector3(deg_to_rad(34.0 * k), 0.0, deg_to_rad(12.0 * k))
	elif _state == State.HITSTUN:
		p_pos += Vector3(0.0, 0.08, -0.24)
		p_rot = Vector3(deg_to_rad(-24.0), 0.0, deg_to_rad(-10.0))
		spine = Vector3(deg_to_rad(-20.0), 0.0, 0.0)
		arm_l = Vector3(deg_to_rad(-26.0), 0.0, deg_to_rad(-36.0))
		arm_r = Vector3(deg_to_rad(-26.0), 0.0, deg_to_rad(36.0))
	elif spd > 0.2:
		# Predatory forward phantom glide with reaching claws and trailing burial shroud
		var sw := sin(t * 5.2)
		p_rot = Vector3(deg_to_rad(13.0), 0.0, sw * deg_to_rad(6.0))
		spine = Vector3(deg_to_rad(14.0), sw * deg_to_rad(6.0), 0.0)
		head = Vector3(deg_to_rad(-8.0), -sw * deg_to_rad(6.0), 0.0)
		arm_l = Vector3(deg_to_rad(-44.0 + sw * 12.0), 0.0, deg_to_rad(-16.0))
		arm_r = Vector3(deg_to_rad(-44.0 - sw * 12.0), 0.0, deg_to_rad(16.0))
		base_l = Vector3(deg_to_rad(24.0 + sw * 10.0), 0.0, deg_to_rad(-8.0))
		base_r = Vector3(deg_to_rad(24.0 - sw * 10.0), 0.0, deg_to_rad(8.0))
	else:
		var b := sin(t * 2.5)
		spine = Vector3(b * deg_to_rad(5.0), 0.0, 0.0)
		head = Vector3(b * deg_to_rad(4.0), sin(t * 1.4) * deg_to_rad(12.0), 0.0)
		arm_l = Vector3(deg_to_rad(-24.0 + b * 8.0), 0.0, deg_to_rad(-12.0 - b * 6.0))
		arm_r = Vector3(deg_to_rad(-24.0 - b * 8.0), 0.0, deg_to_rad(12.0 + b * 6.0))

	if _hit_recoil > 0.01:
		spine.x -= deg_to_rad(12.0) * _hit_recoil
		head.x -= deg_to_rad(14.0) * _hit_recoil

	var blend := minf(1.0, delta * 15.0)
	_anim_pivot.position = _anim_pivot.position.lerp(p_pos, blend)
	_anim_pivot.rotation = Vector3(
		lerp_angle(_anim_pivot.rotation.x, p_rot.x, blend),
		lerp_angle(_anim_pivot.rotation.y, p_rot.y, blend),
		lerp_angle(_anim_pivot.rotation.z, p_rot.z, blend),
	)
	if _rig != null and _rig.is_valid():
		_rig.pose_char("Spine", spine, 0.34)
		_rig.pose_char("Head", head, 0.34)
		_rig.pose_char("Arm_L", arm_l, 0.38)
		_rig.pose_char("Arm_R", arm_r, 0.38)
		_rig.pose_char("Base_L", base_l, 0.28)
		_rig.pose_char("Base_R", base_r, 0.28)


func take_damage(amount: float, knockback: Vector3, _accent: Color, interrupt: bool = false) -> void:
	if _state == State.DEAD:
		return
	amount = status.take_hit(amount, interrupt)
	interrupt = interrupt and status.staggers()
	_hp = maxf(0.0, _hp - amount)
	_hit_recoil = 1.0
	_apply_hit_flash()
	_update_hp_bar()
	if _hp <= 0.0:
		_knockback_vel = Vector3(knockback.x, 0.0, knockback.z)
		_die()
	elif interrupt:
		_knockback_vel = Vector3(knockback.x, 0.0, knockback.z)
		_telegraph_mesh.visible = false
		_state = State.HITSTUN
		_state_timer = 0.34
		_play_anim("Hit", true)
	else:
		_knockback_vel = Vector3(knockback.x * 0.35, 0.0, knockback.z * 0.35)


func _die() -> void:
	_state = State.DEAD
	_telegraph_mesh.visible = false
	_hp_bar_bg.visible = false
	_hp_bar_fill.visible = false
	_glow_light.visible = false
	collision_layer = 0
	_play_anim("Death", true)
	# Procedural mist-unraveling collapse into soaked burial shroud
	if is_instance_valid(_model_root):
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_model_root, "rotation:y", _model_root.rotation.y + 1.8, 0.65).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(_model_root, "rotation:x", deg_to_rad(-24.0), 0.45)
		tw.tween_property(_model_root, "scale", Vector3(MODEL_SCALE * 1.18, MODEL_SCALE * 0.08, MODEL_SCALE * 1.18), 0.65).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(_model_root, "position:y", -0.04, 0.65).set_ease(Tween.EASE_IN)
	if get_parent() != null:
		CombatVFX3D.spawn_self_pulse(get_parent(), global_position, 2.2, Color(0.42, 0.88, 1.0))
	AudioManager.play_sfx("enemy_death", 0.12, -3.5, 120)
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
	bg_quad.size = Vector2(0.95, 0.11)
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
	f_quad.size = Vector2(0.91, 0.075)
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
	flash_mat.albedo_color = Color(0.84, 0.98, 1.0)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(0.32, 0.94, 1.0)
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

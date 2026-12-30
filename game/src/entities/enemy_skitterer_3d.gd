extends CharacterBody3D
class_name SaltSkitterer3D
## Upper/Mid strata pack skirmisher: Salt Skitterer.
## Low armored pale-limestone beetle that darts swiftly in curved packs, snaps rapidly,
## and bursts a choking pale chalk cloud on death that briefly slows careless melee delvers.
## Weak to Quake & Physical; resists Precision.

signal killed(enemy: Node3D)

enum State { IDLE, CHASE, WINDUP, RECOVER, HITSTUN, DEAD }

const MOVE_SPEED: float = 5.35
const AGGRO_RANGE: float = 12.5
const ATTACK_RANGE: float = 1.95
const MAX_HP: float = 78.0
const GRAVITY: float = 22.0
const XP_REWARD: int = 24
const MODEL_SCALE: float = 1.05

var target_player: Player3D
var home_position: Vector3 = Vector3.ZERO
var floor_map: StratumFloor
var hp_mult: float = 1.0
var damage_mult: float = 1.0
var status := EnemyStatus.new()
var flank_side: float = 1.0

var _max_hp: float = MAX_HP
var _hp: float = MAX_HP
var _state: State = State.IDLE
var _state_timer: float = 0.0
var _attack_dealt: bool = false
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_anim: String = ""
var _anim_clock: float = 0.0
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
	cap.radius = 0.42
	cap.height = 1.05
	col.shape = cap
	col.position = Vector3(0.0, 0.54, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model_root)

	_anim_pivot = Node3D.new()
	_model_root.add_child(_anim_pivot)

	var path := "res://assets/models/salt_skitterer.glb"
	var scene: PackedScene = load(path) if ResourceLoader.exists(path) else load("res://assets/models/chalk_stalker.glb")
	if scene != null:
		var inst := scene.instantiate()
		_anim_pivot.add_child(inst)
		_anim_player = _find_animation_player(inst)
		_collect_meshes(inst)
		_rig = EnemyRigAnim.Rig7.bind(inst)
		if _rig.is_valid() and _rig.has_bone("Leg_FL"):
			# 7-bone sculpted GLB has 0 moving keyframes; stop AnimationPlayer so it never overwrites live poses.
			if _anim_player != null:
				_anim_player.stop()
				_anim_player = null
		elif _anim_player != null:
			for loop_name in ["Idle", "Walk"]:
				if _anim_player.has_animation(loop_name):
					_anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
			_play_anim("Idle")

	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(0.35, 0.94, 0.92)
	_glow_light.light_energy = 0.85
	_glow_light.omni_range = 3.4
	_glow_light.position = Vector3(0.0, 0.72, 0.15)
	_model_root.add_child(_glow_light)

	_telegraph_mesh = MeshInstance3D.new()
	var t_cyl := CylinderMesh.new()
	t_cyl.top_radius = 1.15
	t_cyl.bottom_radius = 1.15
	t_cyl.height = 0.05
	_telegraph_mesh.mesh = t_cyl
	var t_mat := StandardMaterial3D.new()
	t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t_mat.albedo_color = Color(0.45, 0.95, 0.92, 0.38)
	t_mat.emission_enabled = true
	t_mat.emission = Color(0.35, 0.94, 0.92)
	t_mat.emission_energy_multiplier = 2.0
	_telegraph_mesh.material_override = t_mat
	_telegraph_mesh.position = Vector3(0.0, 0.06, 0.85)
	_telegraph_mesh.visible = false
	_model_root.add_child(_telegraph_mesh)

	_build_hp_bar(Vector3(0.0, 1.48, 0.0), Color(0.42, 0.94, 0.88, 0.95))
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
					_state = State.CHASE
			State.CHASE:
				if dist > AGGRO_RANGE * 1.65:
					_state = State.IDLE
				elif dist <= ATTACK_RANGE:
					_state = State.WINDUP
					_state_timer = 0.42
					_attack_dealt = false
					_telegraph_mesh.visible = true
					_face_dir(dir, 1.0)
					_play_anim("Attack", true)
				else:
					var steer := _walk_dir(dir)
					var side := Vector3(-steer.z, 0.0, steer.x) * flank_side * (0.42 if dist > 3.2 else 0.14)
					var move_dir := (steer + side).normalized()
					move_vec = move_dir * MOVE_SPEED
					_face_dir(move_dir, minf(1.0, delta * 12.0))
					_play_anim("Walk")
			State.WINDUP:
				_state_timer -= delta
				if not _attack_dealt and _state_timer <= 0.14:
					_attack_dealt = true
					_strike_anim_timer = 0.34
					_telegraph_mesh.visible = false
					if get_parent() != null:
						CombatVFX3D.spawn_claw_slash(get_parent(), global_position, dir, ATTACK_RANGE * 0.92, Color(0.45, 0.96, 0.92))
					AudioManager.play_sfx("skitterer_scurry", 0.14, -5.0, 75)
					if dist <= ATTACK_RANGE + 0.65 and target_player.is_alive():
						CombatVFX3D.spawn_hit_burst(get_parent(), target_player.global_position + Vector3(0.0, 0.95, 0.0), Color(0.45, 0.96, 0.92), false)
						status.strike(target_player, 13.5 * damage_mult)
				if _state_timer <= 0.0:
					_state = State.RECOVER
					_state_timer = 0.48
			State.RECOVER:
				_state_timer -= delta
				_play_anim("Idle")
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
	_update_skitterer_anim(delta, Vector2(move_vec.x, move_vec.z).length())
	if global_position.y < -4.0:
		global_position = home_position
		velocity = Vector3.ZERO


func _update_skitterer_anim(delta: float, spd: float) -> void:
	if not is_instance_valid(_anim_pivot):
		return
	_anim_clock += delta
	_hit_recoil = maxf(0.0, _hit_recoil - delta * 7.0)
	if _strike_anim_timer > 0.0:
		_strike_anim_timer = maxf(0.0, _strike_anim_timer - delta)

	var p_pos := Vector3.ZERO
	var p_rot := Vector3.ZERO
	var head := Vector3.ZERO
	var rear := Vector3.ZERO
	var leg_fl := Vector3.ZERO
	var leg_fr := Vector3.ZERO
	var leg_bl := Vector3.ZERO
	var leg_br := Vector3.ZERO

	if _state == State.WINDUP and not _attack_dealt:
		# Dramatic beetle rear-back windup: lift mandibles high, spread forelegs wide!
		var p := clampf(1.0 - (_state_timer - 0.14) / 0.28, 0.0, 1.0)
		var tremble := sin(_anim_clock * 54.0) * deg_to_rad(3.5) * p
		p_pos = Vector3(0.0, 0.18 * p, -0.32 * p)
		p_rot = Vector3(deg_to_rad(-24.0 * p), tremble, tremble)
		head = Vector3(deg_to_rad(-38.0 * p), 0.0, tremble * 1.4)
		rear = Vector3(deg_to_rad(-18.0 * p), 0.0, 0.0)
		leg_fl = Vector3(deg_to_rad(-54.0 * p), 0.0, deg_to_rad(-28.0 * p))
		leg_fr = Vector3(deg_to_rad(-54.0 * p), 0.0, deg_to_rad(28.0 * p))
		leg_bl = Vector3(deg_to_rad(22.0 * p), 0.0, 0.0)
		leg_br = Vector3(deg_to_rad(22.0 * p), 0.0, 0.0)
	elif _strike_anim_timer > 0.0:
		# Explosive forward snap-pounce chomp with sharp follow-through decay!
		var st := 1.0 - (_strike_anim_timer / 0.34)
		var k := sin(minf(1.0, st * 3.4) * PI * 0.5) if st < 0.25 else pow(maxf(0.0, 1.0 - (st - 0.25) / 0.75), 1.4)
		p_pos = Vector3(0.0, 0.08 * k, 0.54 * k)
		p_rot = Vector3(deg_to_rad(24.0 * k), 0.0, 0.0)
		head = Vector3(deg_to_rad(46.0 * k), 0.0, 0.0)
		rear = Vector3(deg_to_rad(22.0 * k), 0.0, 0.0)
		leg_fl = Vector3(deg_to_rad(32.0 * k), 0.0, deg_to_rad(22.0 * k))
		leg_fr = Vector3(deg_to_rad(32.0 * k), 0.0, deg_to_rad(-22.0 * k))
		leg_bl = Vector3(deg_to_rad(42.0 * k), 0.0, 0.0)
		leg_br = Vector3(deg_to_rad(42.0 * k), 0.0, 0.0)
	elif _state == State.HITSTUN:
		p_pos = Vector3(0.0, 0.08, -0.22)
		p_rot = Vector3(deg_to_rad(-24.0), 0.0, deg_to_rad(10.0))
		head = Vector3(deg_to_rad(-24.0), 0.0, 0.0)
		leg_fl = Vector3(deg_to_rad(-28.0), 0.0, deg_to_rad(-14.0))
		leg_fr = Vector3(deg_to_rad(-28.0), 0.0, deg_to_rad(14.0))
	elif spd > 0.2:
		# Rapid alternating insectoid scurry gait
		var w := _anim_clock * 18.0
		var s := sin(w)
		var c := cos(w)
		p_pos.y = absf(s) * 0.09
		p_rot = Vector3(deg_to_rad(6.0), s * deg_to_rad(6.0), s * deg_to_rad(7.0))
		head = Vector3(c * deg_to_rad(8.0), -s * deg_to_rad(12.0), 0.0)
		rear = Vector3(0.0, s * deg_to_rad(10.0), s * deg_to_rad(6.0))
		leg_fl = Vector3(-s * deg_to_rad(36.0), 0.0, deg_to_rad(-8.0 - maxf(0.0, c) * 14.0))
		leg_br = Vector3(-s * deg_to_rad(34.0), 0.0, deg_to_rad(8.0 + maxf(0.0, c) * 12.0))
		leg_fr = Vector3(s * deg_to_rad(36.0), 0.0, deg_to_rad(8.0 + maxf(0.0, -c) * 14.0))
		leg_bl = Vector3(s * deg_to_rad(34.0), 0.0, deg_to_rad(-8.0 - maxf(0.0, -c) * 12.0))
	else:
		var b := sin(_anim_clock * 3.6)
		p_pos.y = b * 0.025
		head = Vector3(b * deg_to_rad(6.0), sin(_anim_clock * 1.9) * deg_to_rad(14.0), 0.0)
		rear = Vector3(b * deg_to_rad(4.0), 0.0, 0.0)

	if _hit_recoil > 0.01:
		p_rot.x -= deg_to_rad(10.0) * _hit_recoil
		head.x -= deg_to_rad(14.0) * _hit_recoil

	var blend := minf(1.0, delta * 18.0)
	_anim_pivot.position = _anim_pivot.position.lerp(p_pos, blend)
	_anim_pivot.rotation = Vector3(
		lerp_angle(_anim_pivot.rotation.x, p_rot.x, blend),
		lerp_angle(_anim_pivot.rotation.y, p_rot.y, blend),
		lerp_angle(_anim_pivot.rotation.z, p_rot.z, blend),
	)
	if _rig != null and _rig.is_valid():
		_rig.pose_char("Head", head, 0.36)
		_rig.pose_char("Rear", rear, 0.30)
		_rig.pose_char("Leg_FL", leg_fl, 0.42)
		_rig.pose_char("Leg_FR", leg_fr, 0.42)
		_rig.pose_char("Leg_BL", leg_bl, 0.42)
		_rig.pose_char("Leg_BR", leg_br, 0.42)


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
		_state_timer = 0.30
		_play_anim("Hit", true)
	else:
		_knockback_vel = Vector3(knockback.x * 0.45, 0.0, knockback.z * 0.45)


func _die() -> void:
	_state = State.DEAD
	_telegraph_mesh.visible = false
	_hp_bar_bg.visible = false
	_hp_bar_fill.visible = false
	_glow_light.visible = false
	collision_layer = 0
	_play_anim("Death", true)
	if _rig != null and _rig.is_valid():
		_rig.pose_char("Leg_FL", Vector3(deg_to_rad(32.0), 0.0, deg_to_rad(38.0)), 1.0)
		_rig.pose_char("Leg_FR", Vector3(deg_to_rad(32.0), 0.0, deg_to_rad(-38.0)), 1.0)
		_rig.pose_char("Leg_BL", Vector3(deg_to_rad(-28.0), 0.0, deg_to_rad(34.0)), 1.0)
		_rig.pose_char("Leg_BR", Vector3(deg_to_rad(-28.0), 0.0, deg_to_rad(-34.0)), 1.0)
	# Crisp procedural carapace flip-over death animation (salt_skitterer.glb has static Death keyframes)
	if is_instance_valid(_model_root):
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_model_root, "position:y", 0.34, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(_model_root, "rotation:z", deg_to_rad(162.0), 0.38).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(_model_root, "rotation:x", deg_to_rad(14.0), 0.38).set_ease(Tween.EASE_OUT)
		tw.chain().set_parallel(true)
		tw.tween_property(_model_root, "position:y", 0.16, 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BOUNCE)
		tw.tween_property(_model_root, "scale", Vector3(MODEL_SCALE * 1.06, MODEL_SCALE * 0.78, MODEL_SCALE * 1.04), 0.22)
	# Chalk-salt death cloud burst (brief visual puff & mild slow if player is right on top of it)
	if get_parent() != null:
		CombatVFX3D.spawn_self_pulse(get_parent(), global_position, 2.4, Color(0.86, 0.94, 0.92))
	if target_player != null and is_instance_valid(target_player) and target_player.is_alive():
		if Vector2(target_player.global_position.x - global_position.x, target_player.global_position.z - global_position.z).length() <= 2.4:
			GameState.apply_timed_buff("salt_dust", "Chalk Dust", "#b8d6d2", 2.0, [{"key": "move_speed_pct", "value": -0.18}])
	AudioManager.play_sfx("skitterer_burst", 0.14, -4.0, 110)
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
	bg_quad.size = Vector2(0.88, 0.10)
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
	f_quad.size = Vector2(0.84, 0.07)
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
	_flash_timer = 0.13
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color(0.90, 1.0, 0.98)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(0.45, 0.95, 0.92)
	flash_mat.emission_energy_multiplier = 2.0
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
		_anim_player.play(anim_name, 0.10)

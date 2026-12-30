extends CharacterBody3D
class_name KilnHound3D
## Deep-vault bronze-and-shale furnace construct: Kiln Hound.
## Heavy quadruped striker that stalks prey, locks a glowing molten ember line on the floor,
## and lunges violently along the burning path. Weak to Harmonic & Quake; resists Physical & Precision.

signal killed(enemy: Node3D)

enum State { IDLE, STALK, WINDUP, LUNGE, RECOVER, HITSTUN, DEAD }

const MOVE_SPEED: float = 4.15
const LUNGE_SPEED: float = 13.5
const AGGRO_RANGE: float = 13.5
const LUNGE_TRIGGER_RANGE: float = 6.2
const MAX_HP: float = 152.0
const GRAVITY: float = 22.0
const XP_REWARD: int = 74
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
var _lunge_dir: Vector3 = Vector3.FORWARD
var _lunge_hit: bool = false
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
var _telegraph_strip: MeshInstance3D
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
	cap.radius = 0.56
	cap.height = 1.45
	col.shape = cap
	col.position = Vector3(0.0, 0.74, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model_root)

	_anim_pivot = Node3D.new()
	_model_root.add_child(_anim_pivot)

	var path := "res://assets/models/kiln_hound.glb"
	var scene: PackedScene = load(path) if ResourceLoader.exists(path) else load("res://assets/models/verdigris_dredger.glb")
	if scene != null:
		var inst := scene.instantiate()
		_anim_pivot.add_child(inst)
		_anim_player = _find_animation_player(inst)
		_collect_meshes(inst)
		_rig = EnemyRigAnim.Rig7.bind(inst)
		if _rig.is_valid() and _rig.has_bone("Leg_FL"):
			if _anim_player != null:
				_anim_player.stop()
				_anim_player = null
		elif _anim_player != null:
			for loop_name in ["Idle", "Walk"]:
				if _anim_player.has_animation(loop_name):
					_anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
			_play_anim("Idle")

	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(1.0, 0.52, 0.14)
	_glow_light.light_energy = 1.95
	_glow_light.omni_range = 5.5
	_glow_light.position = Vector3(0.0, 0.92, 0.35)
	_model_root.add_child(_glow_light)

	_telegraph_strip = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.55, 0.05, 5.8)
	_telegraph_strip.mesh = box
	var t_mat := StandardMaterial3D.new()
	t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t_mat.albedo_color = Color(1.0, 0.42, 0.12, 0.45)
	t_mat.emission_enabled = true
	t_mat.emission = Color(1.0, 0.48, 0.12)
	t_mat.emission_energy_multiplier = 2.6
	_telegraph_strip.material_override = t_mat
	_telegraph_strip.position = Vector3(0.0, 0.06, 3.0)
	_telegraph_strip.visible = false
	_model_root.add_child(_telegraph_strip)

	_build_hp_bar(Vector3(0.0, 1.85, 0.0), Color(1.0, 0.56, 0.20, 0.95))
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

	_knockback_vel = _knockback_vel.move_toward(Vector3.ZERO, 18.0 * delta)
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
					_state = State.STALK
			State.STALK:
				if dist > AGGRO_RANGE * 1.7:
					_state = State.IDLE
				elif dist <= LUNGE_TRIGGER_RANGE:
					_state = State.WINDUP
					_state_timer = 0.72
					_lunge_dir = dir
					_lunge_hit = false
					_telegraph_strip.visible = true
					_face_dir(dir, 1.0)
					_play_anim("Attack", true)
				else:
					var steer := _walk_dir(dir)
					move_vec = steer * MOVE_SPEED
					_face_dir(steer, minf(1.0, delta * 8.0))
					_play_anim("Walk")
			State.WINDUP:
				_state_timer -= delta
				var ct := clampf(1.0 - _state_timer / 0.72, 0.0, 1.0)
				_glow_light.light_energy = lerpf(1.95, 4.5, ct)
				if _state_timer <= 0.0:
					_telegraph_strip.visible = false
					_glow_light.light_energy = 1.95
					_state = State.LUNGE
					_state_timer = 0.36
					if get_parent() != null:
						CombatVFX3D.spawn_ground_scorch(get_parent(), global_position + _lunge_dir * 2.2, 2.2, Color(1.0, 0.48, 0.14))
					AudioManager.play_sfx("hound_lunge", 0.10, -5.0, 90)
			State.LUNGE:
				_state_timer -= delta
				move_vec = _lunge_dir * LUNGE_SPEED
				if not _lunge_hit and dist <= 1.85 and target_player.is_alive():
					_lunge_hit = true
					_strike_anim_timer = 0.36
					if get_parent() != null:
						CombatVFX3D.spawn_claw_slash(get_parent(), global_position, _lunge_dir, 2.1, Color(1.0, 0.50, 0.14))
						CombatVFX3D.spawn_hit_burst(get_parent(), target_player.global_position + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.50, 0.14), true)
					status.strike(target_player, 18.5 * damage_mult)
					AudioManager.play_sfx("hit_stone", 0.08, -2.5, 70)
				if _state_timer <= 0.0:
					if not _lunge_hit:
						_strike_anim_timer = 0.28
						if get_parent() != null:
							CombatVFX3D.spawn_claw_slash(get_parent(), global_position, _lunge_dir, 1.8, Color(1.0, 0.48, 0.14))
					_state = State.RECOVER
					_state_timer = 0.85
			State.RECOVER:
				_state_timer -= delta
				_play_anim("Idle")
				if _state_timer <= 0.0:
					_state = State.STALK
			State.HITSTUN:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_state = State.STALK

	velocity.x = move_vec.x * status.get_move_mult() + _knockback_vel.x
	velocity.z = move_vec.z * status.get_move_mult() + _knockback_vel.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	_update_hound_anim(delta, Vector2(move_vec.x, move_vec.z).length())
	if global_position.y < -4.0:
		global_position = home_position
		velocity = Vector3.ZERO


func _update_hound_anim(delta: float, spd: float) -> void:
	if not is_instance_valid(_anim_pivot):
		return
	_anim_clock += delta
	_hit_recoil = maxf(0.0, _hit_recoil - delta * 6.5)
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

	if _state == State.WINDUP:
		# Deep coiled predator crouch: drop chest low, haul haunches up, brace forelegs, glare & tremble!
		var p := clampf(1.0 - _state_timer / 0.72, 0.0, 1.0)
		var ep := pow(p, 0.75)
		var tremble := sin(_anim_clock * 52.0) * deg_to_rad(2.6) * maxf(0.0, p - 0.35)
		p_pos = Vector3(0.0, -0.18 * ep, -0.40 * ep)
		p_rot = Vector3(deg_to_rad(16.0 * ep), tremble, tremble)
		head = Vector3(deg_to_rad(-30.0 * ep), 0.0, 0.0)
		rear = Vector3(deg_to_rad(28.0 * ep), 0.0, 0.0)
		leg_fl = Vector3(deg_to_rad(-46.0 * ep), 0.0, deg_to_rad(-18.0 * ep))
		leg_fr = Vector3(deg_to_rad(-46.0 * ep), 0.0, deg_to_rad(18.0 * ep))
		leg_bl = Vector3(deg_to_rad(-48.0 * ep), 0.0, 0.0)
		leg_br = Vector3(deg_to_rad(-48.0 * ep), 0.0, 0.0)
	elif _state == State.LUNGE:
		# Full airborne pounce leap: stretched forelegs forward, hindlegs kicked straight back, jaws snapping!
		var lp := clampf(1.0 - _state_timer / 0.36, 0.0, 1.0)
		var arc := sin(lp * PI)
		p_pos = Vector3(0.0, 0.14 + arc * 0.24, 0.34)
		p_rot = Vector3(deg_to_rad(lerpf(-16.0, 16.0, lp)), 0.0, 0.0)
		head = Vector3(deg_to_rad(lerpf(-12.0, 32.0, lp)), 0.0, 0.0)
		rear = Vector3(deg_to_rad(-18.0), 0.0, 0.0)
		leg_fl = Vector3(deg_to_rad(-64.0), 0.0, deg_to_rad(-10.0))
		leg_fr = Vector3(deg_to_rad(-64.0), 0.0, deg_to_rad(10.0))
		leg_bl = Vector3(deg_to_rad(58.0), 0.0, 0.0)
		leg_br = Vector3(deg_to_rad(58.0), 0.0, 0.0)
	elif _strike_anim_timer > 0.0:
		# Heavy skidding landing & vicious jaw chomp follow-through
		var st := 1.0 - (_strike_anim_timer / 0.36)
		var k := sin(minf(1.0, st * 3.5) * PI * 0.5) if st < 0.24 else pow(maxf(0.0, 1.0 - (st - 0.24) / 0.76), 1.35)
		p_pos = Vector3(0.0, -0.10 * k, 0.38 * k)
		p_rot = Vector3(deg_to_rad(18.0 * k), 0.0, 0.0)
		head = Vector3(deg_to_rad(42.0 * k), 0.0, 0.0)
		rear = Vector3(deg_to_rad(16.0 * k), 0.0, 0.0)
		leg_fl = Vector3(deg_to_rad(-32.0 * k), 0.0, deg_to_rad(-14.0 * k))
		leg_fr = Vector3(deg_to_rad(-32.0 * k), 0.0, deg_to_rad(14.0 * k))
		leg_bl = Vector3(deg_to_rad(30.0 * k), 0.0, 0.0)
		leg_br = Vector3(deg_to_rad(30.0 * k), 0.0, 0.0)
	elif _state == State.HITSTUN:
		p_pos = Vector3(0.0, 0.06, -0.22)
		p_rot = Vector3(deg_to_rad(-18.0), 0.0, deg_to_rad(-8.0))
		head = Vector3(deg_to_rad(-24.0), 0.0, 0.0)
	elif spd > 0.2:
		# Heavy quadruped bounding gallop
		var w := _anim_clock * 11.5
		var s := sin(w)
		var c := cos(w)
		p_pos.y = absf(s) * 0.13
		p_rot = Vector3(c * deg_to_rad(10.0), 0.0, sin(w * 0.5) * deg_to_rad(4.0))
		head = Vector3(deg_to_rad(8.0) - c * deg_to_rad(10.0), 0.0, 0.0)
		rear = Vector3(-c * deg_to_rad(16.0), 0.0, 0.0)
		leg_fl = Vector3(-s * deg_to_rad(42.0), 0.0, 0.0)
		leg_fr = Vector3(-sin(w - 0.35) * deg_to_rad(42.0), 0.0, 0.0)
		leg_bl = Vector3(s * deg_to_rad(44.0), 0.0, 0.0)
		leg_br = Vector3(sin(w - 0.35) * deg_to_rad(44.0), 0.0, 0.0)
	else:
		var b := sin(_anim_clock * 2.8)
		p_pos.y = b * 0.03
		head = Vector3(b * deg_to_rad(6.0), sin(_anim_clock * 1.4) * deg_to_rad(10.0), 0.0)
		rear = Vector3(b * deg_to_rad(4.0), 0.0, 0.0)

	if _hit_recoil > 0.01:
		p_rot.x -= deg_to_rad(8.0) * _hit_recoil
		head.x -= deg_to_rad(14.0) * _hit_recoil

	var blend := minf(1.0, delta * 16.0)
	_anim_pivot.position = _anim_pivot.position.lerp(p_pos, blend)
	_anim_pivot.rotation = Vector3(
		lerp_angle(_anim_pivot.rotation.x, p_rot.x, blend),
		lerp_angle(_anim_pivot.rotation.y, p_rot.y, blend),
		lerp_angle(_anim_pivot.rotation.z, p_rot.z, blend),
	)
	if _rig != null and _rig.is_valid():
		_rig.pose_char("Head", head, 0.38)
		_rig.pose_char("Rear", rear, 0.32)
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
		_knockback_vel = Vector3(knockback.x * 0.6, 0.0, knockback.z * 0.6)
		_telegraph_strip.visible = false
		_state = State.HITSTUN
		_state_timer = 0.35
		_play_anim("Hit", true)
	else:
		_knockback_vel = Vector3(knockback.x * 0.25, 0.0, knockback.z * 0.25)


func _die() -> void:
	_state = State.DEAD
	_telegraph_strip.visible = false
	_hp_bar_bg.visible = false
	_hp_bar_fill.visible = false
	_glow_light.visible = false
	collision_layer = 0
	_play_anim("Death", true)
	# Procedural rear-back recoil & heavy bronze carcass collapse onto its side
	if is_instance_valid(_model_root):
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_model_root, "rotation:x", deg_to_rad(-20.0), 0.16).set_ease(Tween.EASE_OUT)
		tw.tween_property(_model_root, "position:y", 0.12, 0.16)
		tw.chain().set_parallel(true)
		tw.tween_property(_model_root, "rotation:z", deg_to_rad(86.0), 0.42).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BOUNCE)
		tw.tween_property(_model_root, "rotation:x", deg_to_rad(6.0), 0.42)
		tw.tween_property(_model_root, "position:y", 0.16, 0.42).set_ease(Tween.EASE_IN)
	if get_parent() != null:
		CombatVFX3D.spawn_self_pulse(get_parent(), global_position, 2.6, Color(1.0, 0.50, 0.14))
	AudioManager.play_sfx("enemy_death", 0.08, -2.0, 120)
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
	bg_quad.size = Vector2(1.06, 0.12)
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
	f_quad.size = Vector2(1.02, 0.08)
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
	flash_mat.albedo_color = Color(1.0, 0.90, 0.72)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.56, 0.18)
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
		_anim_player.play(anim_name, 0.10)

extends CharacterBody3D
class_name ChalkAcolyte3D
## Ancient calcified stone-priest caster: Chalk Acolyte.
## Keeps mid-range, fires twin fanning Resonance Bolts, and periodically channels a
## glowing cyan Sanctum Pulse that mends wounded allies nearby! Weak to Physical & Precision.

signal killed(enemy: Node3D)

enum State { IDLE, REPOSITION, WINDUP, RECOVER, HITSTUN, DEAD }

const MOVE_SPEED: float = 3.05
const AGGRO_RANGE: float = 14.0
const PREFERRED_MIN_RANGE: float = 5.4
const CAST_RANGE: float = 11.2
const MAX_HP: float = 96.0
const GRAVITY: float = 22.0
const XP_REWARD: int = 52
const MODEL_SCALE: float = 1.12
## Part of its maximum health each ally gets back. A boss has far too much for the same share.
const ALLY_HEAL: float = 0.18
const BOSS_HEAL: float = 0.02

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
var _cast_cooldown: float = 1.0
var _heal_cooldown: float = 4.5
var _casting_heal: bool = false
var _cast_fired: bool = false
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_anim: String = ""

var _model_root: Node3D
var _anim_pivot: Node3D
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
	cap.radius = 0.45
	cap.height = 2.15
	col.shape = cap
	col.position = Vector3(0.0, 1.08, 0.0)
	add_child(col)

	_model_root = Node3D.new()
	_model_root.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model_root)

	_anim_pivot = Node3D.new()
	_model_root.add_child(_anim_pivot)

	var scene: PackedScene = load("res://assets/models/chalk_acolyte.glb")
	if scene != null:
		var inst := scene.instantiate()
		_anim_pivot.add_child(inst)
		_anim_player = _find_animation_player(inst)
		_collect_meshes(inst)
		if _anim_player != null:
			for loop_name in ["Idle", "Walk"]:
				if _anim_player.has_animation(loop_name):
					_anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
			_build_attack_animations(inst)
			_play_anim("Idle")

	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(0.28, 0.94, 1.0)
	_glow_light.light_energy = 1.85
	_glow_light.omni_range = 6.5
	_glow_light.position = Vector3(0.0, 1.65, 0.25)
	_model_root.add_child(_glow_light)

	_cast_orb = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.22
	sph.height = 0.44
	_cast_orb.mesh = sph
	var c_mat := StandardMaterial3D.new()
	c_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	c_mat.albedo_color = Color(0.76, 0.98, 1.0)
	c_mat.emission_enabled = true
	c_mat.emission = Color(0.32, 0.95, 1.0)
	c_mat.emission_energy_multiplier = 4.6
	_cast_orb.material_override = c_mat
	_cast_orb.position = Vector3(0.0, 1.48, 0.55)
	_cast_orb.visible = false
	_model_root.add_child(_cast_orb)

	_build_hp_bar(Vector3(0.0, 2.65, 0.0), Color(0.40, 0.92, 1.0, 0.95))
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
	_heal_cooldown = maxf(0.0, _heal_cooldown - delta)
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
				elif _heal_cooldown <= 0.0 and _has_wounded_ally():
					_start_cast(dir, true)
				elif dist < PREFERRED_MIN_RANGE and not is_on_wall():
					move_vec = -dir * (MOVE_SPEED * 0.85)
					_play_anim("Walk")
				elif dist > CAST_RANGE or (_cast_cooldown <= 0.0 and not _has_clear_shot()):
					move_vec = _walk_dir(dir) * MOVE_SPEED
					_play_anim("Walk")
				elif _cast_cooldown <= 0.0:
					_start_cast(dir, false)
				else:
					_play_anim("Idle")
			State.WINDUP:
				_state_timer -= delta
				_face_dir(dir, minf(1.0, delta * 6.0))
				var ct := clampf(1.0 - (_state_timer / 0.72), 0.0, 1.0)
				_cast_orb.scale = Vector3.ONE * lerpf(0.35, 1.6, ct)
				_glow_light.light_energy = lerpf(1.85, 4.6, ct)
				if not _cast_fired and _state_timer <= 0.24:
					_cast_fired = true
					_cast_orb.visible = false
					_glow_light.light_energy = 1.85
					if _casting_heal:
						_pulse_sanctum_heal()
					else:
						_fire_twin_bolts(dir)
				if _state_timer <= 0.0:
					_cast_orb.visible = false
					_glow_light.light_energy = 1.85
					_state = State.RECOVER
					_state_timer = 0.42
					_cast_cooldown = 1.65
					if _casting_heal:
						_heal_cooldown = 6.5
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
			var p := clampf(1.0 - _state_timer / 0.72, 0.0, 1.0)
			if not _cast_fired:
				target_pos = Vector3(0.0, 0.16 * p if _casting_heal else 0.06 * p, -0.18 * p)
				target_rot_x = deg_to_rad(-14.0 * p)
			else:
				target_pos = Vector3(0.0, 0.08 if _casting_heal else 0.0, 0.24)
				target_rot_x = deg_to_rad(14.0)
		var b := minf(1.0, delta * 14.0)
		_anim_pivot.position = _anim_pivot.position.lerp(target_pos, b)
		_anim_pivot.rotation.x = lerp_angle(_anim_pivot.rotation.x, target_rot_x, b)
	if global_position.y < -4.0:
		global_position = home_position
		velocity = Vector3.ZERO


func _build_attack_animations(inst: Node) -> void:
	# Twin-bolt cast: gather cyan resonance inward & back, then fling both hands decisively forward!
	EnemyRigAnim.synthesize_53_attack(_anim_player, inst, "Attack", 0.72, [
		{"t": 0.00, "idle": true},
		{
			"t": 0.36,
			"spine": Vector3(deg_to_rad(-18.0), deg_to_rad(-14.0), 0.0),
			"head": Vector3(deg_to_rad(-12.0), deg_to_rad(10.0), 0.0),
			"arm_r": Vector3(-0.35, 0.62, 0.70),
			"fore_r": Vector3(0.18, 0.78, 0.60),
			"arm_l": Vector3(0.35, 0.62, 0.70),
			"fore_l": Vector3(-0.18, 0.78, 0.60),
		},
		{
			"t": 0.50,
			"spine": Vector3(deg_to_rad(20.0), deg_to_rad(10.0), 0.0),
			"head": Vector3(deg_to_rad(10.0), 0.0, 0.0),
			"arm_r": Vector3(-0.22, 0.08, 0.97),
			"fore_r": Vector3(-0.28, 0.14, 0.95),
			"arm_l": Vector3(0.22, 0.08, 0.97),
			"fore_l": Vector3(0.28, 0.14, 0.95),
		},
		{"t": 0.72, "idle": true},
	])
	# Sanctum heal pulse: hoist both arms skyward in invocation, then fling wide open!
	EnemyRigAnim.synthesize_53_attack(_anim_player, inst, "AttackHeal", 0.72, [
		{"t": 0.00, "idle": true},
		{
			"t": 0.40,
			"spine": Vector3(deg_to_rad(-22.0), 0.0, 0.0),
			"head": Vector3(deg_to_rad(-24.0), 0.0, 0.0),
			"arm_r": Vector3(-0.32, 0.92, 0.22),
			"fore_r": Vector3(-0.20, 0.96, 0.20),
			"arm_l": Vector3(0.32, 0.92, 0.22),
			"fore_l": Vector3(0.20, 0.96, 0.20),
		},
		{
			"t": 0.54,
			"spine": Vector3(deg_to_rad(14.0), 0.0, 0.0),
			"head": Vector3(deg_to_rad(8.0), 0.0, 0.0),
			"arm_r": Vector3(-0.92, 0.24, 0.30),
			"fore_r": Vector3(-0.95, 0.18, 0.25),
			"arm_l": Vector3(0.92, 0.24, 0.30),
			"fore_l": Vector3(0.95, 0.18, 0.25),
		},
		{"t": 0.72, "idle": true},
	])


func _start_cast(dir: Vector3, is_heal: bool) -> void:
	_state = State.WINDUP
	_state_timer = 0.72
	_casting_heal = is_heal
	_cast_fired = false
	_cast_orb.visible = true
	_cast_orb.scale = Vector3(0.35, 0.35, 0.35)
	var m := _cast_orb.material_override as StandardMaterial3D
	m.emission = Color(0.45, 1.0, 0.62) if is_heal else Color(0.32, 0.95, 1.0)
	_face_dir(dir, 1.0)
	_play_anim("AttackHeal" if is_heal else "Attack", true)
	AudioManager.play_sfx("acolyte_chant", 0.08, -3.5, 220)


func _fire_twin_bolts(dir: Vector3) -> void:
	AudioManager.play_sfx("skill_cast_crystal", 0.08, -3.0, 120)
	for spread_deg: float in [-10.0, 10.0]:
		var bolt := QuartzBolt3D.new()
		var d := Vector3(dir.x, 0.0, dir.z).normalized().rotated(Vector3.UP, deg_to_rad(spread_deg))
		bolt.position = global_position + Vector3(0.0, 1.48, 0.0) + d * 0.65
		bolt.dir = d
		bolt.target_player = target_player
		bolt.shooter = status
		bolt.damage = 14.0 * damage_mult
		get_parent().add_child(bolt)


func _has_wounded_ally() -> bool:
	if floor_map == null:
		return false
	for ally in floor_map.enemies:
		if not is_instance_valid(ally) or ally == self or not ally.has_method("is_alive") or not ally.call("is_alive"):
			continue
		if ally.global_position.distance_to(global_position) <= 9.0:
			var ahp = ally.get("_hp")
			var amax = ally.get("_max_hp")
			if ahp != null and amax != null and float(ahp) < float(amax) * 0.80:
				return true
	return false


func _pulse_sanctum_heal() -> void:
	CombatVFX3D.spawn_skill_vfx(get_parent(), "self", global_position, Vector3.FORWARD, 6.2, Color(0.38, 0.96, 0.68), false)
	AudioManager.play_sfx("skill_guard", 0.08, -3.5, 150)
	if floor_map == null:
		return
	for ally in floor_map.enemies:
		if not is_instance_valid(ally) or not ally.has_method("is_alive") or not ally.call("is_alive"):
			continue
		if ally.global_position.distance_to(global_position) <= 8.5:
			var amax = ally.get("_max_hp")
			var ahp = ally.get("_hp")
			if amax != null and ahp != null:
				var share := BOSS_HEAL if ally == floor_map.guardian else ALLY_HEAL
				(ally.get("status") as EnemyStatus).heal(float(amax) * share)


func _has_clear_shot() -> bool:
	var h := Vector3(0.0, 1.45, 0.0)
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
		_cast_orb.visible = false
		_glow_light.light_energy = 1.85
		_state = State.HITSTUN
		_state_timer = 0.34
		_play_anim("Hit", true)
	else:
		_knockback_vel = Vector3(knockback.x * 0.42, 0.0, knockback.z * 0.42)


func _die() -> void:
	_state = State.DEAD
	_cast_orb.visible = false
	_hp_bar_bg.visible = false
	_hp_bar_fill.visible = false
	_glow_light.visible = false
	collision_layer = 0
	_play_anim("Death", true)
	AudioManager.play_sfx("enemy_death", 0.09, -2.0, 120)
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
	bg_q.size = Vector2(1.08, 0.12)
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
	f_q.size = Vector2(1.02, 0.08)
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
	_anim_player.play(anim_name, 0.10, 1.0)

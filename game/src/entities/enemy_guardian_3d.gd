extends CharacterBody3D
class_name StratumGuardian3D
## Stratum I boss. Every attack locks its aim when the telegraph appears, so each has one
## clean answer: sidestep the cleave, outrun the slam (then step back in for the ring that
## follows it in the last phase), and slip between or hide from the crystal volley.
##   Phase 1: cleave, slam.  Phase 2: adds the volley.  Phase 3: faster, slam gains a ring.
## Never leaves its hall, and mends if the player stays away.

signal killed(enemy: Node3D)
signal health_changed(ratio: float)
signal engaged_changed(engaged: bool)
signal phase_changed(phase: int)
signal shake_requested(strength: float)

enum State { DORMANT, CHASE, WINDUP, RECOVER, SHIFT, DEAD }

const DISPLAY_NAME: String = "Stratum Guardian"
const SCULPTED_MODEL: String = "res://assets/models/stratum_guardian.glb"
const FALLBACK_MODEL: String = "res://assets/models/calcified_husk.glb"
const FALLBACK_SCALE: float = 1.85
const MAX_HP: float = 1050.0
const MOVE_SPEED: float = 2.85
const GRAVITY: float = 22.0
const XP_REWARD: int = 320
const PHASE_2_AT: float = 0.66
const PHASE_3_AT: float = 0.33
## Phase 3 shortens every wind-up and recovery by this.
const PHASE_3_TEMPO: float = 0.78
## Seconds the player may be out of the hall before the guardian resets.
const RESET_SECONDS: float = 3.0
const CYAN := Color(0.28, 0.92, 1.0)
const DANGER := Color(1.0, 0.32, 0.30)

const CLEAVE_RADIUS: float = 4.4
const CLEAVE_HALF_ANGLE: float = 1.05
const SLAM_RADIUS: float = 5.0
const RING_RADIUS: float = 9.0
const VOLLEY_SPREAD: float = 0.24
const ATTACKS: Dictionary = {
	"cleave": {"windup": 0.78, "recover": 0.65, "cooldown": 0.0, "damage": 26.0, "min_phase": 1, "min_dist": 0.0, "max_dist": 4.1},
	"slam": {"windup": 1.05, "recover": 0.85, "cooldown": 4.8, "damage": 38.0, "min_phase": 1, "min_dist": 0.0, "max_dist": 4.8},
	"volley": {"windup": 0.88, "recover": 0.72, "cooldown": 3.8, "damage": 17.0, "min_phase": 2, "min_dist": 3.2, "max_dist": 16.0},
	# Only ever chained from a phase 3 slam
	"ring": {"windup": 0.80, "recover": 0.88, "cooldown": 0.0, "damage": 34.0, "min_phase": 9, "min_dist": 0.0, "max_dist": 0.0},
}

var target_player: Player3D
var floor_map: StratumFloor
var hp_mult: float = 1.0
var damage_mult: float = 1.0
var home_position: Vector3 = Vector3.ZERO

var _max_hp: float = MAX_HP
var _hp: float = MAX_HP
var _phase: int = 1
var _state: State = State.DORMANT
var _state_timer: float = 0.0
var _windup_total: float = 1.0
var _attack: String = ""
var _attack_dir: Vector3 = Vector3.BACK
var _cooldowns: Dictionary = {"slam": 2.5, "volley": 0.0}
var _absent_timer: float = 0.0
var _home_room: int = 0
var _current_anim: String = ""

var _model_root: Node3D
var _anim_player: AnimationPlayer
var _glow_light: OmniLight3D
var _telegraph: Node3D
var _telegraph_fill: Node3D
var _telegraph_mat: StandardMaterial3D
var _fill_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var _flash_timer: float = 0.0
var _mesh_nodes: Array[MeshInstance3D] = []


func _ready() -> void:
	home_position = global_position
	_max_hp = MAX_HP * hp_mult
	_hp = _max_hp
	if floor_map != null:
		_home_room = floor_map.area_at(home_position)
	collision_layer = 4
	collision_mask = StratumFloor.CHARACTER_MASK

	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.85
	capsule.height = 3.3
	collision.shape = capsule
	collision.position.y = 1.65
	add_child(collision)

	_model_root = Node3D.new()
	add_child(_model_root)
	_load_model()

	_glow_light = OmniLight3D.new()
	_glow_light.light_color = CYAN
	_glow_light.light_energy = 2.2
	_glow_light.omni_range = 8.0
	_glow_light.position = Vector3(0.0, 2.3, 0.5)
	_model_root.add_child(_glow_light)

	_telegraph_mat = _make_telegraph_material(0.22)
	_fill_mat = _make_telegraph_material(0.40)
	_flash_mat = FloorInteractable3D.glow_material(Color(1.0, 0.78, 0.50), 1.6)


func _load_model() -> void:
	var sculpted := ResourceLoader.exists(SCULPTED_MODEL)
	var scene: PackedScene = load(SCULPTED_MODEL if sculpted else FALLBACK_MODEL)
	var model := scene.instantiate() as Node3D
	if not sculpted:
		model.scale = Vector3.ONE * FALLBACK_SCALE
	_model_root.add_child(model)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		_mesh_nodes.append(node as MeshInstance3D)
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim_player = players[0]
		for loop_name: String in ["Idle", "Walk"]:
			if _anim_player.has_animation(loop_name):
				_anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
	_play_anim("Idle")


func is_alive() -> bool:
	return _state != State.DEAD


func get_health_ratio() -> float:
	return _hp / _max_hp


# --- Behaviour --------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_set_flash(false)
	if _state == State.DEAD or not is_instance_valid(target_player):
		return
	for attack: String in _cooldowns:
		_cooldowns[attack] = maxf(0.0, _cooldowns[attack] - delta)

	var to_player := target_player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var dir := to_player / dist if dist > 0.05 else _attack_dir
	var move := Vector3.ZERO

	_track_presence(delta)
	match _state:
		State.DORMANT:
			move = _walk_home(delta)
		State.CHASE:
			var choice := _choose_attack(dist)
			if not choice.is_empty():
				_begin_attack(choice, dir)
			elif dist > 2.2:
				move = dir * MOVE_SPEED * (1.25 if _phase == 3 else 1.0)
				_face(dir, delta * 5.0)
				_play_anim("Walk")
			else:
				_face(dir, delta * 5.0)
				_play_anim("Idle")
		State.WINDUP:
			_state_timer -= delta
			_update_telegraph(1.0 - clampf(_state_timer / _windup_total, 0.0, 1.0))
			if _state_timer <= 0.0:
				_strike()
		State.RECOVER, State.SHIFT:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.CHASE

	velocity = Vector3(move.x, 0.0 if is_on_floor() else velocity.y - GRAVITY * delta, move.z)
	move_and_slide()
	if floor_map != null:
		_stay_in_hall()


func _stay_in_hall() -> void:
	var rect: Rect2 = floor_map.rooms[_home_room]["rect"].grow(-1.2)
	global_position.x = clampf(global_position.x, rect.position.x, rect.end.x)
	global_position.z = clampf(global_position.z, rect.position.y, rect.end.y)


func _is_player_present() -> bool:
	if not target_player.is_alive():
		return false
	return floor_map == null or floor_map.area_at(target_player.global_position) == _home_room


func _track_presence(delta: float) -> void:
	if _is_player_present():
		_absent_timer = 0.0
		if _state == State.DORMANT:
			_state = State.SHIFT
			_state_timer = 0.9
			engaged_changed.emit(true)
			health_changed.emit(get_health_ratio())
			_roar()
	elif _state != State.DORMANT:
		_absent_timer += delta
		if _absent_timer >= RESET_SECONDS:
			_reset()


func _reset() -> void:
	_clear_telegraph()
	_state = State.DORMANT
	_hp = _max_hp
	_phase = 1
	_glow_light.light_color = CYAN
	_cooldowns = {"slam": 2.5, "volley": 0.0}
	engaged_changed.emit(false)


func _walk_home(delta: float) -> Vector3:
	var to_home := home_position - global_position
	to_home.y = 0.0
	if to_home.length() < 0.3:
		_play_anim("Idle")
		return Vector3.ZERO
	_face(to_home.normalized(), delta * 5.0)
	_play_anim("Walk")
	return to_home.normalized() * MOVE_SPEED


func _roar() -> void:
	AudioManager.play_sfx("husk_creak", 0.05, 0.0, 100)
	AudioManager.play_sfx("seismic_slam", 0.05, -6.0, 100)
	CombatVFX3D.spawn_self_pulse(get_parent(), global_position, 4.6, CYAN if _phase < 3 else DANGER)
	shake_requested.emit(0.30)


# --- Attacks ------------------------------------------------------------------------------

func _choose_attack(dist: float) -> String:
	var ready: Array[String] = []
	for attack: String in ["cleave", "slam", "volley"]:
		var info: Dictionary = ATTACKS[attack]
		if (
			_phase >= int(info["min_phase"]) and float(_cooldowns.get(attack, 0.0)) <= 0.0
			and dist >= float(info["min_dist"]) and dist <= float(info["max_dist"])
		):
			ready.append(attack)
	return "" if ready.is_empty() else ready[randi() % ready.size()]


func _tempo() -> float:
	return PHASE_3_TEMPO if _phase == 3 else 1.0


func _begin_attack(attack: String, dir: Vector3) -> void:
	_attack = attack
	_attack_dir = dir
	_windup_total = float(ATTACKS[attack]["windup"]) * _tempo()
	_state = State.WINDUP
	_state_timer = _windup_total
	_face(dir, 1.0)
	_show_telegraph(attack)
	# The Husk's swipe connects 0.425 s into its clip, so stretch the clip to the wind-up.
	_play_anim("Attack", 0.425 / _windup_total)
	AudioManager.play_sfx("spitter_charge" if attack == "volley" else "husk_creak", 0.05, -3.0, 200)


func _strike() -> void:
	var info: Dictionary = ATTACKS[_attack]
	var damage := float(info["damage"]) * damage_mult
	var origin := global_position
	_clear_telegraph()
	_state = State.RECOVER
	_state_timer = float(info["recover"]) * _tempo()
	_cooldowns[_attack] = float(info["cooldown"]) * _tempo()
	_play_anim("Idle")

	var offset := target_player.global_position - origin
	offset.y = 0.0
	var dist := offset.length()
	match _attack:
		"cleave":
			CombatVFX3D.spawn_cleave_arc(get_parent(), origin, _attack_dir, CLEAVE_RADIUS, CYAN, 1.5)
			AudioManager.play_sfx("husk_swipe", 0.05, -1.0, 100)
			shake_requested.emit(0.14)
			var facing := dist < 0.6 or offset.angle_to(_attack_dir) <= CLEAVE_HALF_ANGLE
			_hit_player(dist <= CLEAVE_RADIUS and facing, damage)
		"slam":
			_slam_vfx(origin)
			_hit_player(dist <= SLAM_RADIUS, damage)
			if _phase == 3:
				_begin_attack("ring", _attack_dir)
		"ring":
			_slam_vfx(origin)
			for i in range(10):
				var around := Vector3.BACK.rotated(Vector3.UP, TAU * i / 10.0) * (SLAM_RADIUS + RING_RADIUS) * 0.5
				CombatVFX3D.spawn_hit_burst(get_parent(), origin + around + Vector3(0.0, 0.3, 0.0), DANGER, false)
			_hit_player(dist > SLAM_RADIUS and dist <= RING_RADIUS, damage)
		"volley":
			AudioManager.play_sfx("spitter_fire", 0.05, 0.0, 100)
			for angle in _volley_angles():
				var bolt := QuartzBolt3D.new()
				bolt.dir = _attack_dir.rotated(Vector3.UP, angle)
				bolt.position = origin + Vector3(0.0, 1.32, 0.0) + bolt.dir * 1.1
				bolt.target_player = target_player
				bolt.damage = damage
				bolt.lit = is_zero_approx(angle)
				get_parent().add_child(bolt)


func _hit_player(landed: bool, damage: float) -> void:
	if not landed:
		return
	CombatVFX3D.spawn_hit_burst(get_parent(), target_player.global_position + Vector3(0.0, 1.2, 0.0), CYAN, true)
	target_player.take_damage(damage)


func _slam_vfx(origin: Vector3) -> void:
	# The effect starts 1.15 m ahead of its origin; pull it back so it is centred on the boss.
	CombatVFX3D.spawn_seismic_slam(get_parent(), origin - _attack_dir * 1.15, _attack_dir, 5.4, CYAN)
	AudioManager.play_sfx("seismic_slam", 0.04, 0.5, 100)
	shake_requested.emit(0.45)


func _volley_angles() -> Array[float]:
	var angles: Array[float] = []
	var side := 3 if _phase == 3 else 2
	for i in range(-side, side + 1):
		angles.append(i * VOLLEY_SPREAD)
	return angles


# --- Damage -------------------------------------------------------------------------------

## Too heavy to stagger or push, so interrupt and knockback are ignored.
func take_damage(amount: float, _knockback: Vector3, _accent: Color, _interrupt: bool = false) -> void:
	if _state == State.DEAD:
		return
	_hp = maxf(0.0, _hp - amount)
	_flash_timer = 0.12
	_set_flash(true)
	health_changed.emit(get_health_ratio())
	if _hp <= 0.0:
		_die()
		return
	var phase := 1
	if get_health_ratio() <= PHASE_3_AT:
		phase = 3
	elif get_health_ratio() <= PHASE_2_AT:
		phase = 2
	if phase > _phase:
		_enter_phase(phase)


func _enter_phase(phase: int) -> void:
	_phase = phase
	_clear_telegraph()
	_state = State.SHIFT
	_state_timer = 1.1
	if phase == 3:
		_glow_light.light_color = DANGER
	_play_anim("Hit")
	_roar()
	phase_changed.emit(phase)


func _die() -> void:
	_state = State.DEAD
	_clear_telegraph()
	_glow_light.visible = false
	collision_layer = 0
	_play_anim("Death")
	AudioManager.play_sfx("enemy_death", 0.03, 1.0, 50)
	AudioManager.play_sfx("seismic_slam", 0.03, -2.0, 50)
	shake_requested.emit(0.5)
	engaged_changed.emit(false)
	killed.emit(self)
	GameState.register_kill(XP_REWARD)


# --- Looks --------------------------------------------------------------------------------

func _show_telegraph(attack: String) -> void:
	_clear_telegraph()
	_telegraph = Node3D.new()
	_telegraph.position.y = 0.07
	_telegraph.rotation.y = atan2(_attack_dir.x, _attack_dir.z)
	add_child(_telegraph)
	match attack:
		"cleave":
			_add_sector(_telegraph, 0.0, CLEAVE_RADIUS, CLEAVE_HALF_ANGLE, _telegraph_mat)
			_telegraph_fill = _add_sector(_telegraph, 0.0, CLEAVE_RADIUS, CLEAVE_HALF_ANGLE, _fill_mat)
		"slam":
			_add_sector(_telegraph, 0.0, SLAM_RADIUS, PI, _telegraph_mat)
			_telegraph_fill = _add_sector(_telegraph, 0.0, SLAM_RADIUS, PI, _fill_mat)
		"ring":
			_add_sector(_telegraph, SLAM_RADIUS, RING_RADIUS, PI, _fill_mat)
		"volley":
			for angle in _volley_angles():
				var reach := _distance_to_hall_edge(_attack_dir.rotated(Vector3.UP, angle))
				_add_sector(_telegraph, 1.0, reach, 0.028, _fill_mat).rotation.y = angle
	_update_telegraph(0.0)


func _distance_to_hall_edge(dir: Vector3) -> float:
	var reach := 14.0
	if floor_map != null:
		var rect: Rect2 = floor_map.rooms[_home_room]["rect"]
		if absf(dir.x) > 0.01:
			reach = minf(reach, ((rect.end.x if dir.x > 0.0 else rect.position.x) - global_position.x) / dir.x)
		if absf(dir.z) > 0.01:
			reach = minf(reach, ((rect.end.y if dir.z > 0.0 else rect.position.y) - global_position.z) / dir.z)
	return maxf(reach, 1.5)


## The inner fill grows to the edge exactly as the attack lands.
func _update_telegraph(progress: float) -> void:
	if _telegraph_fill != null:
		var size := maxf(0.02, progress)
		_telegraph_fill.scale = Vector3(size, 1.0, size)
		_telegraph_fill.position.y = 0.02
	_fill_mat.albedo_color.a = lerpf(0.18, 0.55, progress)


func _clear_telegraph() -> void:
	if _telegraph != null:
		_telegraph.queue_free()
	_telegraph = null
	_telegraph_fill = null


func _make_telegraph_material(alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(DANGER.r, DANGER.g, DANGER.b, alpha)
	return mat


## Flat ring segment on the ground, opening toward +Z.
func _add_sector(parent: Node3D, inner: float, outer: float, half_angle: float, mat: Material) -> MeshInstance3D:
	var steps := maxi(2, ceili(half_angle * 12.0))
	var vertices := PackedVector3Array()
	for i in range(steps):
		var from := lerpf(-half_angle, half_angle, float(i) / steps)
		var to := lerpf(-half_angle, half_angle, float(i + 1) / steps)
		var a := Vector3(sin(from), 0.0, cos(from))
		var b := Vector3(sin(to), 0.0, cos(to))
		vertices.append_array([a * inner, a * outer, b * outer, a * inner, b * outer, b * inner])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _set_flash(on: bool) -> void:
	for mesh in _mesh_nodes:
		mesh.material_overlay = _flash_mat if on else null


func _face(dir: Vector3, weight: float) -> void:
	_model_root.rotation.y = lerp_angle(_model_root.rotation.y, atan2(dir.x, dir.z), minf(1.0, weight))


func _play_anim(anim: String, speed: float = 1.0) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim):
		return
	var is_loop := anim == "Idle" or anim == "Walk"
	if is_loop and _current_anim == anim:
		return
	_current_anim = anim
	if not is_loop:
		_anim_player.stop(true)
	_anim_player.play(anim, 0.12, speed)

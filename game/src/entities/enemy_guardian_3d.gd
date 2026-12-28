extends CharacterBody3D
class_name StratumGuardian3D
## The boss at the end of every stratum. encounters.json says which one it is: its name, size
## and colour, which attacks it has in which phase, whom it calls for help, and whether its
## core cracks open. Every attack locks its aim when the telegraph appears, so each has one
## clean answer:
##   cleave   sidestep it                 volley   slip between the bolts, or take cover
##   slam     outrun it, then step back   sweep    walk with it, or cross behind it
##            in for the ring             cone     three in a row, each turned a little on
##   nova     stand in one of the gaps
## The last of three phases is faster. Never leaves its hall, and mends if the player stays away.

signal killed(enemy: Node3D)
signal health_changed(ratio: float)
signal engaged_changed(engaged: bool)
signal phase_changed(phase: int)
signal shake_requested(strength: float)
## Something worth telling the player about the fight
signal announced(text: String)
signal reinforcement_spawned(enemy: Node3D)

enum State { DORMANT, CHASE, WINDUP, RECOVER, SHIFT, DEAD }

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
const DANGER := Color(1.0, 0.32, 0.30)

const CLEAVE_RADIUS: float = 4.4
const CLEAVE_HALF_ANGLE: float = 1.05
const SLAM_RADIUS: float = 5.0
const RING_RADIUS: float = 9.0
const VOLLEY_SPREAD: float = 0.24
const CONE_RADIUS: float = 8.0
const CONE_HALF_ANGLE: float = 0.40
## How far each lightning cone is turned from the one before, and how many follow the first.
const CONE_TURN: float = 0.62
const CONE_REPEATS: int = 2
const SWEEP_HALF_ANGLE: float = 0.95
const SWEEP_BOLTS: int = 11
const SWEEP_INTERVAL: float = 0.085
const NOVA_BOLTS: int = 14
const ATTACKS: Dictionary = {
	"cleave": {"windup": 0.78, "recover": 0.65, "cooldown": 0.0, "damage": 26.0, "min_dist": 0.0, "max_dist": 4.1},
	"slam": {"windup": 1.05, "recover": 0.85, "cooldown": 4.8, "damage": 38.0, "min_dist": 0.0, "max_dist": 4.8},
	"volley": {"windup": 0.88, "recover": 0.72, "cooldown": 3.8, "damage": 17.0, "min_dist": 3.2, "max_dist": 16.0},
	"sweep": {"windup": 0.80, "recover": 1.35, "cooldown": 4.2, "damage": 14.0, "min_dist": 2.4, "max_dist": 16.0},
	"cone": {"windup": 0.92, "recover": 0.80, "cooldown": 5.0, "damage": 28.0, "min_dist": 0.0, "max_dist": 7.6},
	"nova": {"windup": 1.00, "recover": 0.90, "cooldown": 6.0, "damage": 18.0, "min_dist": 0.0, "max_dist": 14.0},
	# Never chosen, only chained from a slam or the exposed core
	"ring": {"windup": 0.80, "recover": 0.88, "cooldown": 0.0, "damage": 34.0, "min_dist": 0.0, "max_dist": 0.0},
}

var target_player: Player3D
var floor_map: StratumFloor
var hp_mult: float = 1.0
var damage_mult: float = 1.0
var status := EnemyStatus.new()
## Entry of encounters.json. Set before it enters the tree.
var boss: Dictionary = get_boss("chalk_foundations", 4)
var home_position: Vector3 = Vector3.ZERO

var _max_hp: float = MAX_HP
var _hp: float = MAX_HP
var _phase: int = 1
var _state: State = State.DORMANT
var _state_timer: float = 0.0
var _windup_total: float = 1.0
var _attack: String = ""
var _attack_dir: Vector3 = Vector3.BACK
var _cooldowns: Dictionary = {}
## Attacks that follow the current one without a pause
var _chain: Array[String] = []
var _cones_left: int = 0
var _sweep_left: int = 0
var _sweep_timer: float = 0.0
var _sweep_side: float = 1.0
var _core_left: float = 0.0
var _core_done: bool = false
## Which of the boss's summons were already called. They are not called again after a reset.
var _summons_called: int = 0
var _accent: Color = Color(0.28, 0.92, 1.0)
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


func _init() -> void:
	add_child(status)


## The boss waiting at the end of a ruin's floor or tier; unknown floors get the classic Guardian.
static func get_boss(ruin_id: String, floor_number: int) -> Dictionary:
	var bosses: Array = DataLoader.encounters["bosses"]
	for entry: Dictionary in bosses:
		if entry["ruin"] == ruin_id and int(entry["floor"]) == floor_number:
			return entry
	var tier := DelveTracker.get_boss_tier(ruin_id, floor_number)
	if tier > 0:
		for entry: Dictionary in bosses:
			if entry["ruin"] == ruin_id and int(entry.get("tier", 0)) == tier:
				return entry
	# Last-resort match any boss belonging to this ruin
	for entry: Dictionary in bosses:
		if entry["ruin"] == ruin_id:
			return entry
	return bosses[0]


func _ready() -> void:
	home_position = global_position
	_accent = Color(String(boss["color_hex"]))
	hp_mult *= float(boss["hp_mult"])
	damage_mult *= float(boss["damage_mult"])
	status.haste *= float(boss["speed"])
	status.xp_mult = float(boss["xp_mult"])
	_reset_cooldowns()
	_max_hp = MAX_HP * hp_mult
	_hp = _max_hp
	if floor_map != null:
		_home_room = floor_map.area_at(home_position)
	collision_layer = 4
	collision_mask = StratumFloor.CHARACTER_MASK

	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.85 * float(boss["scale"])
	capsule.height = 3.3 * float(boss["scale"])
	collision.shape = capsule
	collision.position.y = capsule.height * 0.5
	add_child(collision)

	_model_root = Node3D.new()
	# Only the model grows: telegraphs must keep showing exactly what an attack covers.
	_model_root.scale = Vector3.ONE * float(boss["scale"])
	add_child(_model_root)
	_load_model()
	var custom_model := String(boss.get("model_path", ""))
	if boss["id"] != "stratum_guardian":
		var rim_strength := float(boss.get("rim_strength", 0.28 if not custom_model.is_empty() else 0.85))
		if rim_strength > 0.01:
			status.overlay = EliteModifiers.make_rim_material(_accent, rim_strength)
	_set_flash(false)

	_glow_light = OmniLight3D.new()
	_glow_light.light_color = _accent
	_glow_light.light_energy = 2.2
	_glow_light.omni_range = 8.0
	_glow_light.position = Vector3(0.0, 2.3, 0.5)
	_model_root.add_child(_glow_light)

	_telegraph_mat = _make_telegraph_material(0.22)
	_fill_mat = _make_telegraph_material(0.40)
	_flash_mat = FloorInteractable3D.glow_material(Color(1.0, 0.78, 0.50), 1.6)


func _load_model() -> void:
	var custom_path := String(boss.get("model_path", ""))
	var target_path := custom_path if (not custom_path.is_empty() and ResourceLoader.exists(custom_path)) else SCULPTED_MODEL
	var sculpted := ResourceLoader.exists(target_path)
	var scene: PackedScene = load(target_path if sculpted else FALLBACK_MODEL)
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
	_update_core(delta)
	delta *= status.get_tempo()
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
				move = dir * MOVE_SPEED * (1.25 if _phase == 3 else 1.0) * status.get_move_mult()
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
			_update_sweep(delta)
			if _state_timer <= 0.0:
				if _chain.is_empty():
					_state = State.CHASE
				else:
					_begin_attack(_chain.pop_front(), dir)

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
	_glow_light.light_color = _accent
	_reset_cooldowns()
	_chain.clear()
	_cones_left = 0
	_sweep_left = 0
	_core_done = false
	_close_core()
	engaged_changed.emit(false)


func _reset_cooldowns() -> void:
	_cooldowns = {"slam": 2.5, "nova": 3.5}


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
	CombatVFX3D.spawn_self_pulse(get_parent(), global_position, 4.6, _accent if _phase < 3 else DANGER)
	shake_requested.emit(0.30)


# --- Attacks ------------------------------------------------------------------------------

func _choose_attack(dist: float) -> String:
	var ready: Array[String] = []
	for attack: String in boss["attacks"]:
		var info: Dictionary = ATTACKS[attack]
		if (
			_phase >= int(boss["attacks"][attack]) and float(_cooldowns.get(attack, 0.0)) <= 0.0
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
	if attack == "cone":
		if _cones_left > 0:
			_windup_total *= 0.62
		else:
			_cones_left = CONE_REPEATS + 1
			_sweep_side = 1.0 if randf() < 0.5 else -1.0
	elif attack == "sweep":
		_sweep_side = 1.0 if randf() < 0.5 else -1.0
	_state = State.WINDUP
	_state_timer = _windup_total
	_face(dir, 1.0)
	_show_telegraph(attack)
	# The Husk's swipe connects 0.425 s into its clip, so stretch the clip to the wind-up.
	_play_anim("Attack", 0.425 / _windup_total)
	AudioManager.play_sfx("spitter_charge" if attack in ["volley", "sweep", "nova", "cone"] else "husk_creak", 0.05, -3.0, 200)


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
			CombatVFX3D.spawn_cleave_arc(get_parent(), origin, _attack_dir, CLEAVE_RADIUS, _accent, 1.5)
			AudioManager.play_sfx("husk_swipe", 0.05, -1.0, 100)
			shake_requested.emit(0.14)
			var facing := dist < 0.6 or offset.angle_to(_attack_dir) <= CLEAVE_HALF_ANGLE
			_hit_player(dist <= CLEAVE_RADIUS and facing, damage)
		"slam":
			_slam_vfx(origin)
			_hit_player(dist <= SLAM_RADIUS, damage)
			if _phase >= int(boss.get("ring_from_phase", 99)) and _chain.is_empty():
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
				_fire_bolt(_attack_dir.rotated(Vector3.UP, angle), damage, is_zero_approx(angle))
		"sweep":
			_sweep_left = SWEEP_BOLTS
			_sweep_timer = 0.0
		"nova":
			AudioManager.play_sfx("spitter_fire", 0.05, 1.0, 100)
			CombatVFX3D.spawn_self_pulse(get_parent(), origin, 3.0, _accent)
			shake_requested.emit(0.28)
			for i in range(NOVA_BOLTS):
				_fire_bolt(_attack_dir.rotated(Vector3.UP, _nova_angle(i)), damage, i % 7 == 0)
		"cone":
			CombatVFX3D.spawn_line_surge(get_parent(), origin, _attack_dir, CONE_RADIUS, _accent, true)
			CombatVFX3D.spawn_cleave_arc(get_parent(), origin, _attack_dir, CONE_RADIUS * 0.8, _accent, 1.3)
			AudioManager.play_sfx("skill_cast_crystal", 0.05, 0.0, 100)
			shake_requested.emit(0.18)
			_hit_player(dist <= CONE_RADIUS and (dist < 0.6 or offset.angle_to(_attack_dir) <= CONE_HALF_ANGLE), damage)
			_cones_left -= 1
			if _cones_left > 0:
				_begin_attack("cone", _attack_dir.rotated(Vector3.UP, CONE_TURN * _sweep_side))


func _fire_bolt(dir: Vector3, damage: float, lit: bool) -> void:
	var bolt := QuartzBolt3D.new()
	bolt.dir = dir
	bolt.position = global_position + Vector3(0.0, 1.32, 0.0) + dir * 1.1
	bolt.target_player = target_player
	bolt.shooter = status
	bolt.damage = damage
	bolt.lit = lit
	get_parent().add_child(bolt)


## Bolts leave gaps in pairs, so there is always a safe lane.
static func _nova_angle(index: int) -> float:
	var pair := floori(index / 2.0)
	return TAU * pair / (NOVA_BOLTS / 2.0) + (0.13 if index % 2 == 0 else -0.13)


## The sweep's bolts leave one after another while the boss recovers.
func _update_sweep(delta: float) -> void:
	_sweep_timer -= delta
	if _sweep_left <= 0 or _sweep_timer > 0.0:
		return
	_sweep_timer = SWEEP_INTERVAL
	var progress := 1.0 - float(_sweep_left - 1) / (SWEEP_BOLTS - 1)
	var dir := _attack_dir.rotated(Vector3.UP, lerpf(-SWEEP_HALF_ANGLE, SWEEP_HALF_ANGLE, progress) * _sweep_side)
	_face(dir, 1.0)
	AudioManager.play_sfx("spitter_fire", 0.08, -5.0, 60)
	_fire_bolt(dir, float(ATTACKS["sweep"]["damage"]) * damage_mult, _sweep_left % 4 == 0)
	_sweep_left -= 1


func _hit_player(landed: bool, damage: float) -> void:
	if not landed:
		return
	CombatVFX3D.spawn_hit_burst(get_parent(), target_player.global_position + Vector3(0.0, 1.2, 0.0), _accent, true)
	status.strike(target_player, damage)


func _slam_vfx(origin: Vector3) -> void:
	# The effect starts 1.15 m ahead of its origin; pull it back so it is centred on the boss.
	CombatVFX3D.spawn_seismic_slam(get_parent(), origin - _attack_dir * 1.15, _attack_dir, 5.4, _accent)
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
	_hp = maxf(0.0, _hp - status.take_hit(amount, false))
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
	_call_summons()
	var core: Dictionary = boss.get("core", {})
	if not core.is_empty() and not _core_done and get_health_ratio() <= float(core["at"]):
		_open_core(core)


## The seal cracks: it stands still, sends out rings, and one damage type bites much deeper.
func _open_core(core: Dictionary) -> void:
	_core_done = true
	_core_left = float(core["seconds"])
	status.weak_to = {String(core["type"]): float(core["mult"])}
	_clear_telegraph()
	_cones_left = 0
	_chain.assign(["ring", "slam", "ring", "slam"])
	_state = State.SHIFT
	_state_timer = 1.0
	_play_anim("Hit")
	_roar()
	announced.emit(String(core["text"]))


func _update_core(delta: float) -> void:
	if _core_left <= 0.0:
		return
	_core_left -= delta
	_glow_light.light_energy = 4.5 + sin(_core_left * 14.0) * 1.5
	if _core_left <= 0.0:
		_close_core()
		health_changed.emit(get_health_ratio())


func _close_core() -> void:
	_core_left = 0.0
	status.weak_to = {}
	_glow_light.light_energy = 2.2


func _call_summons() -> void:
	var summons: Array = boss.get("summons", [])
	while _summons_called < summons.size() and get_health_ratio() <= float(summons[_summons_called]["at"]):
		var wave: Dictionary = summons[_summons_called]
		_summons_called += 1
		announced.emit(String(wave["text"]))
		# Deferred: the player may be walking through the list of enemies right now.
		_spawn_reinforcements.call_deferred(wave["kinds"])


func _spawn_reinforcements(kinds: Array) -> void:
	if floor_map == null or _state == State.DEAD:
		return
	for enemy in FloorPopulation.spawn_wave(floor_map, kinds, global_position, 4.2):
		reinforcement_spawned.emit(enemy)


func get_title() -> String:
	return String(boss["title"])


func get_subtitle() -> String:
	return String(boss["core"]["text"] if _core_left > 0.0 else boss["subtitle"])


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
	GameState.register_kill(roundi(XP_REWARD * status.xp_mult))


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
		"cone":
			_add_sector(_telegraph, 0.0, CONE_RADIUS, CONE_HALF_ANGLE, _telegraph_mat)
			_telegraph_fill = _add_sector(_telegraph, 0.0, CONE_RADIUS, CONE_HALF_ANGLE, _fill_mat)
		"sweep":
			_add_sector(_telegraph, 1.0, 9.0, SWEEP_HALF_ANGLE, _telegraph_mat)
			# A bright edge where the first bolt leaves
			_add_sector(_telegraph, 1.0, 9.0, 0.05, _fill_mat).rotation.y = -SWEEP_HALF_ANGLE * _sweep_side
		"nova":
			for i in range(NOVA_BOLTS):
				var angle := _nova_angle(i)
				_add_sector(_telegraph, 1.0, _distance_to_hall_edge(_attack_dir.rotated(Vector3.UP, angle)), 0.028, _fill_mat).rotation.y = angle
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
		mesh.material_overlay = _flash_mat if on else status.overlay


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

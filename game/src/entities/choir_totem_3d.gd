extends CharacterBody3D
class_name ChoirTotem3D
## Destructible crystal totem raised by the Choir bosses (signature arena mechanics).
## It stands on the enemy layer and joins the floor's enemy list, so player attacks and skills
## hit and break it. While any totem stands its boss keeps a harmonic ward; shattering one
## bursts Energy back into the player.

signal shattered(totem: Node3D)

const MAX_HP: float = 110.0
const ENERGY_BURST: float = 15.0
const WARD_COLOR := Color(0.78, 0.62, 1.0)

var floor_map: StratumFloor
var hp_mult: float = 1.0
## Skills read `status` off every enemy they can hit, so the totem owns one like the rest.
var status := EnemyStatus.new()

var _max_hp: float = MAX_HP
var _hp: float = MAX_HP
var _dead: bool = false
var _crystal: MeshInstance3D
var _crystal_mat: StandardMaterial3D
var _flash_timer: float = 0.0


func _init() -> void:
	add_child(status)


func _ready() -> void:
	_max_hp = MAX_HP * hp_mult
	_hp = _max_hp
	collision_layer = 4
	collision_mask = StratumFloor.CHARACTER_MASK
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 2.2
	collision.shape = capsule
	collision.position.y = capsule.height * 0.5
	add_child(collision)

	_crystal_mat = FloorInteractable3D.glow_material(WARD_COLOR, 1.4)
	_crystal = MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.8, 2.1, 0.8)
	_crystal.mesh = prism
	_crystal.position.y = 1.15
	_crystal.material_override = _crystal_mat
	add_child(_crystal)
	var light := OmniLight3D.new()
	light.light_color = WARD_COLOR
	light.light_energy = 1.6
	light.omni_range = 5.0
	light.position.y = 1.6
	add_child(light)

	if floor_map != null:
		floor_map.enemies.append(self)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	# A slow harmonic turn keeps the totem visibly "singing".
	_crystal.rotate_y(delta * 0.8)
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_crystal_mat.albedo_color = WARD_COLOR
			_crystal_mat.emission_energy_multiplier = 1.4


func is_alive() -> bool:
	return not _dead


func get_health_ratio() -> float:
	return _hp / _max_hp


func take_damage(amount: float, _knockback: Vector3, _accent: Color, _interrupt: bool = false) -> void:
	if _dead:
		return
	_hp = maxf(0.0, _hp - status.take_hit(amount, _interrupt))
	_flash_timer = 0.12
	_crystal_mat.albedo_color = Color.WHITE
	_crystal_mat.emission_energy_multiplier = 4.0
	if _hp <= 0.0:
		_shatter()


func _shatter() -> void:
	_dead = true
	collision_layer = 0
	collision_mask = 0
	if floor_map != null:
		floor_map.enemies.erase(self)
	CombatVFX3D.spawn_self_pulse(get_parent(), global_position, 2.6, WARD_COLOR)
	CombatVFX3D.spawn_hit_burst(get_parent(), global_position + Vector3(0.0, 1.2, 0.0), WARD_COLOR, true)
	AudioManager.play_sfx("skill_cast_crystal", 0.05, -1.0, 60)
	AudioManager.play_sfx("hit_crit", 0.06, -2.0, 60)
	GameState.restore_energy(ENERGY_BURST)
	shattered.emit(self)
	queue_free()

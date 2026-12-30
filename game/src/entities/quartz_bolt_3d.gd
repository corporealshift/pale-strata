extends Node3D
class_name QuartzBolt3D
## Dodgeable glowing quartz shard, fired by Spitters and the Stratum Guardian.
## Stone stops it, so pillars work as cover; it flies over low walls and chasms.

const HIT_RADIUS: float = 0.72
const LIFETIME: float = 2.1

var dir: Vector3 = Vector3.FORWARD
var target_player: Player3D
## Who fired it, so an elite's bolts feed it too.
var shooter: EnemyStatus
var speed: float = 12.6
var damage: float = 16.0
## Bolt crystal glow color (cyan by default; lavender for Choir Cantors, emerald for Arbalests).
var tint: Color = Color(0.26, 0.92, 1.0)
## Fans of bolts leave this off: the mobile renderer allows few lights per mesh.
var lit: bool = true

var _age: float = 0.0
var _shard: MeshInstance3D


func _ready() -> void:
	rotation.y = atan2(dir.x, dir.z)
	_shard = MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.24, 0.78, 0.24)
	_shard.mesh = prism
	_shard.rotation_degrees.x = 90.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint.lerp(Color.WHITE, 0.55)
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 4.2
	_shard.material_override = mat
	add_child(_shard)

	if lit:
		var light := OmniLight3D.new()
		light.light_color = tint
		light.light_energy = 2.6
		light.omni_range = 4.5
		add_child(light)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	var next := position + dir * speed * delta
	if is_blocked(self, position, next):
		CombatVFX3D.spawn_hit_burst(get_parent(), position, tint, false)
		queue_free()
		return
	position = next
	_shard.rotate_y(delta * 10.0)

	if is_instance_valid(target_player):
		var offset := target_player.global_position - global_position
		if Vector2(offset.x, offset.z).length() <= HIT_RADIUS:
			CombatVFX3D.spawn_hit_burst(get_parent(), global_position, tint, false)
			if is_instance_valid(shooter):
				shooter.strike(target_player, damage)
			else:
				target_player.take_damage(damage)
			queue_free()


## True when stone lies between two points.
static func is_blocked(from_node: Node3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, StratumFloor.LAYER_SOLID)
	return not from_node.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

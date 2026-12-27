extends GroundPickup3D
class_name GroundGold3D
## A small pile of coins. GroundLoot picks it up when the player walks over it.

const COLLECT_RANGE: float = 1.9
const COLOR := Color(1.0, 0.80, 0.30)

var amount: int = 1


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.62, 0.20)
	mat.metallic = 0.7
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = COLOR
	mat.emission_energy_multiplier = 0.45
	for i in range(clampi(3 + int(amount / 8.0), 3, 9)):
		var spot := Vector3(randf_range(-0.24, 0.24), 0.04 + 0.03 * i, randf_range(-0.24, 0.24))
		_add_box(self, Vector3(0.17, 0.05, 0.17), spot, mat)
	_add_glow_disc(0.34, COLOR, 0.18)
	_add_label("%d gold" % amount, COLOR)


func is_walked_over() -> bool:
	return is_instance_valid(player) and global_position.distance_to(player.global_position) <= COLLECT_RANGE


func try_collect() -> bool:
	GameState.add_gold(amount)
	AudioManager.play_sfx("loot_drop", 0.10, -7.0, 80)
	return true

extends GroundPickup3D
class_name GroundItem3D
## A dropped item: a small bundle with a rarity-colored label. Rares and relics also get
## a light pillar so they stand out across the room.

var item: Dictionary = {}


func _ready() -> void:
	var color := ItemText.rarity_color(item)
	var rarity := String(item["rarity"])

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.20, 0.16)
	mat.roughness = 0.9
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.15 if rarity == "normal" else 0.6
	var bundle := Node3D.new()
	bundle.rotation.y = randf() * TAU
	add_child(bundle)
	_add_box(bundle, Vector3(0.50, 0.20, 0.34), Vector3(0.0, 0.12, 0.0), mat)
	_add_box(bundle, Vector3(0.12, 0.24, 0.38), Vector3(0.0, 0.13, 0.0), mat)

	_add_glow_disc(0.42, color, 0.16 if rarity == "normal" else 0.34)
	if rarity == "rare" or rarity == "unique":
		var beam_mat := StandardMaterial3D.new()
		beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam_mat.albedo_color = Color(color.r * 1.6, color.g * 1.6, color.b * 1.6, 0.38)
		_add_box(self, Vector3(0.07, 3.4, 0.07), Vector3(0.0, 1.7, 0.0), beam_mat)
	_add_label("%s  ·  Lv %d" % [item["name"], int(item["item_level"])], color)


func try_collect() -> bool:
	return GameState.inventory.add(item)

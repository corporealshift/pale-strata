extends GroundPickup3D
class_name SkillTablet3D
## Collectible ancient tablet: a glowing, hovering slab that teaches one skill.

var skill_id: String = ""

var _slab: Node3D
var _time: float = 0.0


func _ready() -> void:
	var sdef := DataLoader.get_skill_def(skill_id)
	var accent := Color(String(sdef.get("color_hex", "#6fe6f2")))
	_time = randf() * TAU

	_slab = Node3D.new()
	add_child(_slab)

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.20, 0.21, 0.24)
	stone_mat.roughness = 0.85
	stone_mat.emission_enabled = true
	stone_mat.emission = accent
	stone_mat.emission_energy_multiplier = 0.25
	_add_box(_slab, Vector3(0.62, 0.86, 0.12), Vector3.ZERO, stone_mat)

	# Three glowing glyph lines on both faces
	var glyph_mat := StandardMaterial3D.new()
	glyph_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glyph_mat.albedo_color = Color(accent.r * 2.0, accent.g * 2.0, accent.b * 2.0)
	var widths: Array[float] = [0.40, 0.26, 0.34]
	for i in range(widths.size()):
		_add_box(_slab, Vector3(widths[i], 0.07, 0.15), Vector3(0.0, 0.22 - 0.22 * i, 0.0), glyph_mat)

	_add_glow_disc(0.75, accent, 0.32)
	_add_label(String(sdef.get("name", skill_id)), accent.lightened(0.35))


func _process(delta: float) -> void:
	_time += delta
	_slab.position.y = 1.0 + sin(_time * 2.0) * 0.10
	_slab.rotation.y = _time * 0.9


func try_collect() -> bool:
	return GameState.unlock_skill(skill_id)

extends FloorInteractable3D
class_name StratumAnchor3D
## Waypoint: attuning makes it the respawn point, and attuned anchors can be travelled between.

const IDLE_COLOR := Color(0.55, 0.60, 0.68)
const ATTUNED_COLOR := Color(1.0, 0.76, 0.34)

var stone_material: Material
var attuned: bool = false

var _ring: MeshInstance3D
var _core: MeshInstance3D
var _light: OmniLight3D
var _time: float = 0.0


func _ready() -> void:
	reach = 3.0
	var base := CylinderMesh.new()
	base.top_radius = 1.15
	base.bottom_radius = 1.35
	base.height = 0.24
	base.radial_segments = 8
	_add_mesh(base, Vector3(0.0, 0.12, 0.0), stone_material)

	var ring := TorusMesh.new()
	ring.inner_radius = 0.80
	ring.outer_radius = 0.92
	_ring = _add_mesh(ring, Vector3(0.0, 0.26, 0.0), null)

	var core := PrismMesh.new()
	core.size = Vector3(0.44, 1.25, 0.44)
	_core = _add_mesh(core, Vector3(0.0, 1.35, 0.0), null)

	_light = OmniLight3D.new()
	_light.omni_range = 7.0
	_light.position.y = 1.5
	add_child(_light)
	_add_label("Stratum Anchor", IDLE_COLOR, 2.7)
	set_attuned(attuned)


func set_attuned(value: bool) -> void:
	attuned = value
	var color := ATTUNED_COLOR if attuned else IDLE_COLOR
	var mat := glow_material(color, 2.6 if attuned else 0.5)
	_ring.material_override = mat
	_core.material_override = mat
	_light.light_color = color
	_light.light_energy = 2.2 if attuned else 0.6
	_set_label("Stratum Anchor", color)


func get_prompt() -> String:
	return "REST & TRAVEL" if attuned else "ATTUNE ANCHOR"


func _process(delta: float) -> void:
	_time += delta
	_core.rotation.y += delta * (1.1 if attuned else 0.25)
	_core.position.y = 1.35 + sin(_time * 1.6) * 0.07

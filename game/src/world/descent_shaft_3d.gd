extends FloorInteractable3D
class_name DescentShaft3D
## Stone stairs sinking north into the dark. Origin is the centre of the opening. Sealed by a
## slab while a guardian lives.

const STEPS: int = 9
const STEP_DROP: float = 0.21
const OPEN_COLOR := Color(0.95, 0.84, 0.60)
const SEALED_COLOR := Color(0.40, 0.86, 1.0)

var opening: Vector2 = Vector2(2.8, 4.2)
var stone_material: Material
var next_floor: int = 2
var sealed: bool = false
var sealed_for_survey: bool = false
var is_stratum_end: bool = false

var _seal: Node3D
var _glow_light: OmniLight3D


func _ready() -> void:
	var step_depth := opening.y / STEPS
	var edge_mat := glow_material(Color(0.42, 0.66, 0.80), 0.5)
	for i in range(STEPS):
		var step := BoxMesh.new()
		step.size = Vector3(opening.x, 3.4, step_depth)
		var top := -STEP_DROP * (i + 0.5)
		_add_mesh(step, Vector3(0.0, top - 1.7, opening.y * 0.5 - step_depth * (i + 0.5)), stone_material)
		# A pale worn edge on every tread, or the flight reads as a plain pit from above.
		var edge := BoxMesh.new()
		edge.size = Vector3(opening.x, 0.03, 0.07)
		_add_mesh(edge, Vector3(0.0, top + 0.015, opening.y * 0.5 - step_depth * (i + 1) + 0.035), edge_mat)

	# Pale glow from below (turns radiant gold when the Stratum I finale ascent unseals!)
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(1.0, 0.80, 0.36) if (is_stratum_end and not sealed) else Color(0.36, 0.72, 1.0)
	_glow_light.light_energy = 2.8 if is_stratum_end else 2.4
	_glow_light.omni_range = 6.0 if is_stratum_end else 5.0
	_glow_light.position = Vector3(0.0, -0.5, -opening.y * 0.25)
	add_child(_glow_light)

	if sealed or sealed_for_survey:
		_build_seal_mesh()
	_add_label("", OPEN_COLOR, 2.0)
	_refresh_label()


func _build_seal_mesh() -> void:
	if is_instance_valid(_seal):
		return
	_seal = Node3D.new()
	add_child(_seal)
	var slab := BoxMesh.new()
	slab.size = Vector3(opening.x + 0.2, 0.30, opening.y + 0.2)
	_add_mesh(slab, Vector3(0.0, 0.06, 0.0), stone_material).reparent(_seal)
	for i in range(3):
		var rune := BoxMesh.new()
		rune.size = Vector3(opening.x * (0.7 - 0.18 * i), 0.03, 0.10)
		_add_mesh(rune, Vector3(0.0, 0.22, 1.0 - i), glow_material(SEALED_COLOR, 2.4)).reparent(_seal)


func set_survey_sealed(value: bool) -> void:
	sealed_for_survey = value
	if sealed_for_survey:
		sealed = true
		_build_seal_mesh()
	else:
		unseal()
	_refresh_label()


func unseal() -> void:
	if not sealed and not sealed_for_survey:
		return
	sealed = false
	sealed_for_survey = false
	if is_instance_valid(_seal):
		_seal.queue_free()
	_seal = null
	if is_stratum_end and is_instance_valid(_glow_light):
		_glow_light.light_color = Color(1.0, 0.82, 0.38)
		_glow_light.light_energy = 4.2
	_refresh_label()


## Hidden during the guardian fight, where it would sit on the boss bar.
func set_label_visible(shown: bool) -> void:
	_label.visible = shown


func get_prompt() -> String:
	if sealed or sealed_for_survey:
		return ""
	return "CLAIM VICTORY · RETURN TO CAMP" if is_stratum_end else "DESCEND TO FLOOR %d" % next_floor


func _refresh_label() -> void:
	if sealed_for_survey:
		_set_label("Descent Sealed · Complete Floor 1 Survey", SEALED_COLOR)
	elif sealed:
		_set_label("Sanctum Seal · Defeat the Guardian" if is_stratum_end else "Sealed by the Guardian", SEALED_COLOR)
	elif is_stratum_end:
		_set_label("Stratum I Complete · Ascend to Camp", Color(1.0, 0.86, 0.44))
	else:
		_set_label("Descent · Floor %d" % next_floor, OPEN_COLOR)

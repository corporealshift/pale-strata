extends FloorInteractable3D
class_name DescentShaft3D
## Stone stairs between dungeon floors. Normal floors sink north into the dark; the final
## capstone floor (`is_stratum_end`) builds a grand ASCENDING golden stone staircase rising
## back up toward Camp once the capstone boss falls.

const STEPS: int = 9
const STEP_DROP: float = 0.21
const STEP_RISE: float = 0.24
const OPEN_COLOR := Color(0.95, 0.84, 0.60)
const SEALED_COLOR := Color(0.40, 0.86, 1.0)
const VICTORY_COLOR := Color(1.0, 0.86, 0.42)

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
	if is_stratum_end:
		_build_ascending_stairs(step_depth)
	else:
		_build_descending_stairs(step_depth)

	# Glow light: cool subterranean blue for descent, radiant sunlit gold for victory ascent
	_glow_light = OmniLight3D.new()
	_glow_light.light_color = VICTORY_COLOR if (is_stratum_end and not sealed) else Color(0.36, 0.72, 1.0)
	_glow_light.light_energy = 4.2 if (is_stratum_end and not sealed) else 2.4
	_glow_light.omni_range = 8.5 if is_stratum_end else 5.0
	_glow_light.position = Vector3(0.0, 2.2 if is_stratum_end else -0.5, -opening.y * 0.25)
	add_child(_glow_light)

	if sealed or sealed_for_survey:
		_build_seal_mesh()
	_add_label("", OPEN_COLOR, 2.6 if is_stratum_end else 2.0)
	_refresh_label()


func _build_descending_stairs(step_depth: float) -> void:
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


func _build_ascending_stairs(step_depth: float) -> void:
	# Solid foundation slab closing the floor opening beneath the rising steps
	var base := BoxMesh.new()
	base.size = Vector3(opening.x + 0.6, 2.0, opening.y + 0.6)
	_add_mesh(base, Vector3(0.0, -1.0, 0.0), stone_material)

	var gold_edge := glow_material(VICTORY_COLOR, 0.85)
	for i in range(STEPS):
		var top := STEP_RISE * (i + 1)
		var step := BoxMesh.new()
		step.size = Vector3(opening.x, top, step_depth)
		var z_pos := opening.y * 0.5 - step_depth * (i + 0.5)
		_add_mesh(step, Vector3(0.0, top * 0.5, z_pos), stone_material)
		var edge := BoxMesh.new()
		edge.size = Vector3(opening.x, 0.035, 0.08)
		_add_mesh(edge, Vector3(0.0, top + 0.018, z_pos + step_depth * 0.5 - 0.04), gold_edge)

	# Carved stone side balustrades rising alongside the ascending flight
	var peak_h := STEP_RISE * STEPS
	for side: float in [-1.0, 1.0]:
		var wall := BoxMesh.new()
		wall.size = Vector3(0.28, peak_h + 0.55, opening.y)
		_add_mesh(wall, Vector3(side * (opening.x * 0.5 + 0.14), (peak_h + 0.55) * 0.5, 0.0), stone_material)

	# Upper golden exit archway crowning the top landing (clearly reads as climbing UP to surface!)
	var arch_z := -opening.y * 0.5 + 0.2
	for side: float in [-1.0, 1.0]:
		var pillar := BoxMesh.new()
		pillar.size = Vector3(0.46, 2.6, 0.46)
		_add_mesh(pillar, Vector3(side * (opening.x * 0.5 + 0.16), peak_h + 1.3, arch_z), stone_material)
	var lintel := BoxMesh.new()
	lintel.size = Vector3(opening.x + 0.86, 0.48, 0.56)
	_add_mesh(lintel, Vector3(0.0, peak_h + 2.65, arch_z), stone_material)
	var portal_glow := BoxMesh.new()
	portal_glow.size = Vector3(opening.x - 0.15, 2.35, 0.10)
	_add_mesh(portal_glow, Vector3(0.0, peak_h + 1.18, arch_z), glow_material(VICTORY_COLOR, 1.65))


func _build_seal_mesh() -> void:
	if is_instance_valid(_seal):
		return
	_seal = Node3D.new()
	add_child(_seal)
	if is_stratum_end:
		# Vertical luminous rune barrier across the foot of the ascending staircase
		var gate := BoxMesh.new()
		gate.size = Vector3(opening.x + 0.1, 2.2, 0.24)
		_add_mesh(gate, Vector3(0.0, 1.1, opening.y * 0.5 - 0.15), stone_material).reparent(_seal)
		for i in range(3):
			var rune := BoxMesh.new()
			rune.size = Vector3(opening.x * (0.72 - 0.16 * i), 0.10, 0.06)
			_add_mesh(rune, Vector3(0.0, 0.55 + i * 0.55, opening.y * 0.5), glow_material(SEALED_COLOR, 2.6)).reparent(_seal)
	else:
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
		_glow_light.light_color = VICTORY_COLOR
		_glow_light.light_energy = 4.6
	_refresh_label()


## Hidden during the guardian fight, where it would sit on the boss bar.
func set_label_visible(shown: bool) -> void:
	_label.visible = shown


func get_prompt() -> String:
	if sealed or sealed_for_survey:
		return ""
	return "ASCEND TO CAMP · DELVE COMPLETE" if is_stratum_end else "DESCEND TO FLOOR %d" % next_floor


func _refresh_label() -> void:
	if sealed_for_survey:
		_set_label("Descent Sealed · Complete Floor 1 Survey", SEALED_COLOR)
	elif sealed:
		_set_label("Ascent Sealed · Defeat the Boss" if is_stratum_end else "Sealed by the Guardian", SEALED_COLOR)
	elif is_stratum_end:
		var rname := String(DelveTracker.get_ruin_def(GameState.delve.current_ruin_id).get("name", "Delve"))
		_set_label("%s Cleared · Ascend to Camp" % rname, VICTORY_COLOR)
	else:
		_set_label("Descent · Floor %d" % next_floor, OPEN_COLOR)

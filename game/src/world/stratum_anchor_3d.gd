extends FloorInteractable3D
class_name StratumAnchor3D
## Waypoint: attuning makes it the respawn point, and attuned anchors can be travelled between.

const IDLE_COLOR := Color(0.55, 0.60, 0.68)
const SURVEY_WAIT_COLOR := Color(0.38, 0.86, 1.0)
const ATTUNED_COLOR := Color(1.0, 0.76, 0.34)

var stone_material: Material
var attuned: bool = false
var survey_mode: bool = false
var survey_secrets_found: int = 0
var survey_secrets_needed: int = 1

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
	if attuned:
		survey_mode = false
	_refresh_visuals()


func set_survey_state(active: bool, secrets_found: int, needed: int = 1) -> void:
	survey_mode = active and not attuned
	survey_secrets_found = secrets_found
	survey_secrets_needed = maxi(1, needed)
	_refresh_visuals()


func _refresh_visuals() -> void:
	if _ring == null or _core == null or _light == null:
		return
	var color := ATTUNED_COLOR if attuned else IDLE_COLOR
	var glow := 2.6 if attuned else 0.5
	var energy := 2.2 if attuned else 0.6
	var lbl := "Stratum Anchor"
	if survey_mode:
		if survey_secrets_found >= survey_secrets_needed:
			color = ATTUNED_COLOR
			glow = 2.8
			energy = 2.6
			lbl = "Survey Beacon Ready · %d Relic%s Logged" % [survey_secrets_found, "" if survey_secrets_found == 1 else "s"]
		else:
			color = SURVEY_WAIT_COLOR
			glow = 1.6
			energy = 1.6
			lbl = "Survey Anchor · Inspect a Floor 1 Relic (%d/%d)" % [survey_secrets_found, survey_secrets_needed]
	var mat := glow_material(color, glow)
	_ring.material_override = mat
	_core.material_override = mat
	_light.light_color = color
	_light.light_energy = energy
	_set_label(lbl, color)


func get_prompt() -> String:
	if attuned:
		return "REST & TRAVEL"
	if survey_mode:
		if survey_secrets_found >= survey_secrets_needed:
			return "COMPLETE SURVEY · DEPLOY CAMP"
		return "SCAN FOR RELICS (%d/%d)" % [survey_secrets_found, survey_secrets_needed]
	return "ATTUNE ANCHOR"


func _process(delta: float) -> void:
	_time += delta
	_core.rotation.y += delta * (1.1 if attuned else 0.25)
	_core.position.y = 1.35 + sin(_time * 1.6) * 0.07

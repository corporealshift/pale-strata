extends Node3D
class_name SkillTablet3D
## Collectible ancient tablet: a glowing, hovering slab that teaches one skill.
## Tap it on screen to pick it up when the player is close enough.
## It glows through emission + bloom only, because the arena floor is already near the
## mobile renderer's per-mesh OmniLight limit.

signal collected(tablet: SkillTablet3D)
signal out_of_reach(tablet: SkillTablet3D)

const PICKUP_RANGE: float = 4.5
const TAP_RADIUS_PX: float = 58.0

var skill_id: String = ""
var player: Node3D
## Callable(screen_pos: Vector2) -> bool; true when a HUD control owns that point.
var is_touch_blocked: Callable

var _slab: Node3D
var _time: float = 0.0
var _taken: bool = false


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

	var ring := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.75
	disc.bottom_radius = 0.75
	disc.height = 0.02
	ring.mesh = disc
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(accent.r, accent.g, accent.b, 0.32)
	ring.material_override = ring_mat
	ring.position.y = 0.06
	add_child(ring)

	var label := Label3D.new()
	label.text = String(sdef.get("name", skill_id))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 34
	label.pixel_size = 0.0085
	label.outline_size = 10
	label.modulate = accent.lightened(0.35)
	label.position.y = 2.0
	add_child(label)


func _process(delta: float) -> void:
	_time += delta
	_slab.position.y = 1.0 + sin(_time * 2.0) * 0.10
	_slab.rotation.y = _time * 0.9


func is_in_reach() -> bool:
	return is_instance_valid(player) and global_position.distance_to(player.global_position) <= PICKUP_RANGE


func collect() -> void:
	if _taken:
		return
	_taken = true
	collected.emit(self)
	queue_free()


func _input(event: InputEvent) -> void:
	if _taken or not (event is InputEventScreenTouch):
		return
	var touch := event as InputEventScreenTouch
	if not touch.pressed:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var center := global_position + Vector3(0.0, 1.0, 0.0)
	if camera.is_position_behind(center):
		return
	if camera.unproject_position(center).distance_to(touch.position) > TAP_RADIUS_PX:
		return
	if is_touch_blocked.is_valid() and is_touch_blocked.call(touch.position):
		return
	if is_in_reach():
		# Consume the tap so it does not also start the joystick.
		get_viewport().set_input_as_handled()
		collect()
	else:
		out_of_reach.emit(self)


func _add_box(parent: Node3D, box_size: Vector3, pos: Vector3, mat: Material) -> void:
	var inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = box_size
	inst.mesh = box
	inst.material_override = mat
	inst.position = pos
	parent.add_child(inst)

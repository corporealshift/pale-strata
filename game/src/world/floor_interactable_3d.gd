extends Node3D
class_name FloorInteractable3D
## Something on a floor the player uses through the HUD's context button.

var interact_point: Vector3 = Vector3.ZERO
var reach: float = 2.6

var _label: Label3D


## Button text, or "" when there is nothing to do here right now.
func get_prompt() -> String:
	return ""


func is_in_reach(pos: Vector3) -> bool:
	return Vector2(pos.x - interact_point.x, pos.z - interact_point.z).length() <= reach


func _add_label(text: String, color: Color, height: float) -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 34
	_label.pixel_size = 0.0095
	_label.outline_size = 10
	_label.position.y = height
	add_child(_label)
	_set_label(text, color)


func _set_label(text: String, color: Color) -> void:
	_label.text = text
	_label.modulate = color


func _add_mesh(mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	add_child(inst)
	return inst


static func glow_material(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat

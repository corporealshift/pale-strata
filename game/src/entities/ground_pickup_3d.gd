extends Node3D
class_name GroundPickup3D
## Base for things lying in the world that are picked up with a tap.
## GroundLoot owns the input and picks the pickup nearest to the finger.

const PICKUP_RANGE: float = 4.5
const LABEL_HEIGHT: float = 1.9

var player: Node3D


func is_in_reach() -> bool:
	return is_instance_valid(player) and global_position.distance_to(player.global_position) <= PICKUP_RANGE


## Hands the pickup to the player. Returns false when it has to stay on the ground.
func try_collect() -> bool:
	return false


## Screen distance from a tap to this pickup's body-to-label line, or INF if off camera.
func tap_distance(camera: Camera3D, screen_pos: Vector2) -> float:
	var foot := global_position + Vector3(0.0, 0.2, 0.0)
	var top := global_position + Vector3(0.0, LABEL_HEIGHT, 0.0)
	if camera.is_position_behind(foot) or camera.is_position_behind(top):
		return INF
	var closest := Geometry2D.get_closest_point_to_segment(
		screen_pos, camera.unproject_position(foot), camera.unproject_position(top)
	)
	return closest.distance_to(screen_pos)


func _add_label(text: String, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 34
	label.pixel_size = 0.0085
	label.outline_size = 10
	label.modulate = color
	label.position.y = LABEL_HEIGHT
	add_child(label)


## Soft ground glow. Emission and bloom only: the arena floor is already near the mobile
## renderer's per-mesh OmniLight limit.
func _add_glow_disc(radius: float, color: Color, alpha: float) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.02
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	var inst := MeshInstance3D.new()
	inst.mesh = disc
	inst.material_override = mat
	inst.position.y = 0.06
	add_child(inst)


func _add_box(parent: Node3D, box_size: Vector3, pos: Vector3, mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = box_size
	var inst := MeshInstance3D.new()
	inst.mesh = box
	inst.material_override = mat
	inst.position = pos
	parent.add_child(inst)

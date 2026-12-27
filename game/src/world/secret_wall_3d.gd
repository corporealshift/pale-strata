extends StaticBody3D
class_name SecretWall3D
## Cracked castle wall bay with glowing hairline fissures.
## Only shatters when hit by a HEAVY skill (Seismic Slam, Fault Line, Hollow Bell, Marrow Spike),
## bursting into falling stone blocks and uncovering a hidden reliquary chest!

var broken: bool = false
var reward_pos: Vector3 = Vector3.ZERO
var reward_chest: TreasureChest3D
var _visual: Node3D
var _collider: CollisionShape3D
var _hint_light: OmniLight3D


func setup(visual_node: Node3D, col_size: Vector3, chest: TreasureChest3D) -> void:
	collision_layer = StratumFloor.LAYER_SOLID
	collision_mask = 0
	add_to_group("secret_walls")

	_visual = visual_node
	_visual.position = Vector3.ZERO
	add_child(_visual)

	_collider = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = col_size
	_collider.shape = box
	_collider.position = Vector3(0.0, col_size.y * 0.5, 0.0)
	add_child(_collider)

	reward_chest = chest
	if reward_chest != null:
		reward_chest.visible = false

	# Faint warm glint leaking through the hairline stone fracture
	_hint_light = OmniLight3D.new()
	_hint_light.light_color = Color(1.0, 0.74, 0.36)
	_hint_light.light_energy = 0.85
	_hint_light.omni_range = 4.2
	_hint_light.position = Vector3(0.0, 1.4, 0.55)
	add_child(_hint_light)


static func check_heavy_impact(parent: Node, origin: Vector3, dir: Vector3, range_m: float, heavy: bool) -> void:
	if not heavy or parent == null or not parent.is_inside_tree():
		return
	for node in parent.get_tree().get_nodes_in_group("secret_walls"):
		var sw := node as SecretWall3D
		if sw == null or sw.broken or not is_instance_valid(sw):
			continue
		var delta_vec := sw.global_position - origin
		delta_vec.y = 0.0
		var dist := delta_vec.length()
		if dist <= range_m + 2.2:
			var align := delta_vec.normalized().dot(dir) if dist > 0.1 else 1.0
			if align >= 0.15 or dist < 2.4:
				sw.shatter(parent)


func shatter(world_parent: Node) -> void:
	if broken:
		return
	broken = true
	remove_from_group("secret_walls")
	if _collider != null:
		_collider.set_deferred("disabled", true)
	if _visual != null:
		_visual.visible = false
	if _hint_light != null:
		_hint_light.light_energy = 0.0

	AudioManager.play_sfx("seismic_slam", 0.04, 1.0)
	CombatVFX3D.spawn_hit_burst(world_parent, global_position + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.78, 0.36), true)

	if reward_chest != null and is_instance_valid(reward_chest):
		reward_chest.visible = true

	var hud := world_parent.find_child("MobileHUD", true, false)
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", "Secret wall shattered — hidden reliquary uncovered!", Color(1.0, 0.82, 0.36), MobileHUD.ToastPriority.LEVEL)

class_name BreakableProp3D
extends StaticBody3D
## Rare smashable dungeon barrels & supply crates.
## Shatters into tumbling wooden splinters + dust when hit by any player skill,
## occasionally revealing hidden gold coins or a forgotten relic item!

var prop_kind: String = "barrel"
var _broken: bool = false
var _visual: Node3D
var _collider: CollisionShape3D


func setup(visual_mesh: Node3D, kind: String = "barrel") -> void:
	prop_kind = kind
	collision_layer = StratumFloor.LAYER_SOLID
	collision_mask = 0
	add_to_group("breakables")

	_visual = visual_mesh
	_visual.position = Vector3.ZERO
	add_child(_visual)

	_collider = CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.46 if kind == "barrel" else 0.50
	shape.height = 1.1
	_collider.shape = shape
	_collider.position = Vector3(0.0, 0.55, 0.0)
	add_child(_collider)


static func check_skill_impact(
	parent: Node,
	aim_mode: String,
	origin: Vector3,
	dir: Vector3,
	range_m: float,
	heavy: bool
) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var nodes := parent.get_tree().get_nodes_in_group("breakables")
	for node in nodes:
		var bp := node as BreakableProp3D
		if bp == null or bp._broken or not is_instance_valid(bp):
			continue
		var delta_vec := bp.global_position - origin
		delta_vec.y = 0.0
		var dist := delta_vec.length()
		var hit := false
		if aim_mode == "self":
			hit = dist <= range_m + 0.9
		elif dist <= range_m + 1.05:
			var align := delta_vec.normalized().dot(dir) if dist > 0.05 else 1.0
			hit = align >= 0.35 or dist < 1.65
		if hit:
			bp.shatter(parent, delta_vec.normalized() if dist > 0.05 else dir, heavy)


func shatter(world_parent: Node, push_dir: Vector3, heavy: bool) -> void:
	if _broken:
		return
	_broken = true
	remove_from_group("breakables")
	if _collider != null:
		_collider.set_deferred("disabled", true)
	if _visual != null:
		_visual.visible = false

	# Satisfying wood/iron crunch SFX
	AudioManager.play_sfx("hit_stone", 0.14, -4.5 if heavy else -6.5, 55)
	AudioManager.play_sfx("footstep", 0.18, -8.0, 55)

	# Spawn tumbling flying timber splinters & dust puff
	var fx := _SplinterBurst.new()
	fx.global_position = global_position + Vector3(0.0, 0.45, 0.0)
	fx.push_dir = push_dir
	fx.heavy = heavy
	world_parent.add_child(fx)

	# Rare reward drop (gold coins, occasional gear cache, or small restorative sip!)
	var loot := world_parent.find_child("GroundLoot", true, false) as GroundLoot
	var roll := randf()
	if loot != null and loot.floor_map != null:
		if roll < 0.46:
			loot._drop_gold(global_position, "gold")
		elif roll < 0.54:
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			var item := ItemGenerator.roll(loot.floor_map.item_level, rng)
			loot.spawn_item(item, global_position)
	elif roll < 0.45:
		GameState.add_gold(randi_range(3, 8))

	# Free node cleanly after splinter burst finishes
	get_tree().create_timer(0.15, false).timeout.connect(queue_free)


class _SplinterBurst extends Node3D:
	var push_dir: Vector3 = Vector3.FORWARD
	var heavy: bool = false
	var _pieces: Array[Dictionary] = []
	var _age: float = 0.0
	const DURATION: float = 0.85

	func _ready() -> void:
		var wood_mat := StandardMaterial3D.new()
		wood_mat.albedo_color = Color(0.38, 0.26, 0.15)
		wood_mat.roughness = 0.86
		var iron_mat := StandardMaterial3D.new()
		iron_mat.albedo_color = Color(0.24, 0.21, 0.19)
		iron_mat.metallic = 0.72
		iron_mat.roughness = 0.54

		var count := 12 if heavy else 9
		for i in range(count):
			var mi := MeshInstance3D.new()
			var box := BoxMesh.new()
			var is_iron := i == 0
			box.size = Vector3(0.32, 0.05, 0.09) if is_iron else Vector3(
				randf_range(0.18, 0.44),
				randf_range(0.04, 0.09),
				randf_range(0.08, 0.16)
			)
			mi.mesh = box
			mi.material_override = iron_mat if is_iron else wood_mat
			mi.position = Vector3(randf_range(-0.22, 0.22), randf_range(-0.15, 0.35), randf_range(-0.22, 0.22))
			mi.rotation = Vector3(randf_range(0, TAU), randf_range(0, TAU), randf_range(0, TAU))
			add_child(mi)
			var spread := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
			var vel := (push_dir * 0.65 + spread * 0.85).normalized() * randf_range(2.2, 5.4 if heavy else 4.0)
			vel.y = randf_range(2.6, 5.2)
			_pieces.append({
				"node": mi,
				"vel": vel,
				"spin": Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0)),
			})

	func _process(delta: float) -> void:
		_age += delta
		if _age >= DURATION:
			queue_free()
			return
		var fade := 1.0 - clampf((_age - 0.55) / 0.30, 0.0, 1.0)
		for p in _pieces:
			var node: Node3D = p["node"]
			var vel: Vector3 = p["vel"]
			vel.y -= 14.5 * delta
			node.position += vel * delta
			if node.position.y < -0.40:
				node.position.y = -0.40
				vel.y = absf(vel.y) * 0.28
				vel.x *= 0.65
				vel.z *= 0.65
			p["vel"] = vel
			node.rotation += (p["spin"] as Vector3) * delta
			node.scale = Vector3.ONE * maxf(0.05, fade)

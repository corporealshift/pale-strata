extends FloorInteractable3D
class_name RuinSecret3D
## A glowing relic the player inspects for the Archivist Guild. On Floor 1 it is one of the
## secrets that calls a specialist to camp; on deeper floors it is something a delve task
## asks for (crystal cores, sluice vents, survey plates). Each kind has its own silhouette.

const KIT_PATH := "res://assets/models/stratum1_kit.glb"
const SPENT_COLOR := Color(0.55, 0.58, 0.64)
const LABEL_HEIGHT: float = 2.75
## Free radius needed around a relic, and the radius of its collider.
const CLEARANCE: float = 1.3
const SOLID_RADIUS: float = 0.8
## Distance at which a hidden Floor 1 relic shimmers into view and reveals its nameplate/minimap pin.
const DISCOVER_RADIUS: float = 5.2

## Id in the "secrets" or "objects" list of delve_crew.json.
var relic_id: String = ""
var is_task_object: bool = false
var discovered: bool = false
var tracker: DelveTracker

var _def: Dictionary = {}
var _color: Color = Color.WHITE
var _floor_number: int = 1
var _spent: bool = false
var _time: float = 0.0
var _reveal_blend: float = 0.0
var _player: Node3D
var _light: OmniLight3D
# Meshes that glow until the relic is spent, and the one that floats
var _glowing: Array[MeshInstance3D] = []
var _glow_base_energies: Array[float] = []
var _floating: MeshInstance3D
var _float_height: float = 0.0


## Places everything the campaign needs on a freshly built floor. It has its own random
## numbers, so it never changes the layout. Call it before enemies are spawned.
static func populate_floor(floor_map: StratumFloor, delve: DelveTracker, run_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, delve.current_ruin_id, floor_map.floor_number, "relics"])
	var rooms := _pick_rooms(floor_map, rng)
	if rooms.is_empty():
		return
	var wanted: Array[String] = []
	var for_tasks := floor_map.floor_number > 1
	if for_tasks:
		var objects := delve.get_objects_for_floor(floor_map.floor_number)
		for object_id: String in objects:
			for i in range(int(objects[object_id])):
				wanted.append(object_id)
	else:
		wanted = DelveTracker.roll_secrets(delve.current_ruin_id, run_seed)
	var kit: Node3D = null
	if not for_tasks and ResourceLoader.exists(KIT_PATH):
		var packed := load(KIT_PATH) as PackedScene
		if packed != null:
			kit = packed.instantiate() as Node3D

	for i in range(wanted.size()):
		# Fall through to the other rooms when the first choice is too crowded.
		for attempt in range(rooms.size()):
			var room_idx := rooms[(i + attempt) % rooms.size()]
			var spot := _find_spot(floor_map, room_idx, rng, not for_tasks)
			if spot != Vector3.INF:
				_place(floor_map, delve, wanted[i], for_tasks, spot)
				if not for_tasks and kit != null:
					_conceal_with_debris(floor_map, kit, room_idx, spot, rng)
				break

	if kit != null:
		kit.free()


## Side rooms first, then the rooms along the way. Never the entrance or the last room.
static func _pick_rooms(floor_map: StratumFloor, rng: RandomNumberGenerator) -> Array[int]:
	var side: Array[int] = []
	var main: Array[int] = []
	for room in range(floor_map.rooms.size()):
		if room > floor_map.exit_room:
			side.append(room)
		elif room != floor_map.start_room and room != floor_map.exit_room:
			main.append(room)
	for list: Array[int] in [side, main]:
		for i in range(list.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var held := list[i]
			list[i] = list[j]
			list[j] = held
	return side + main


## Finds a free spot tucked deep in a corner away from room doorways, or Vector3.INF.
static func _find_spot(
	floor_map: StratumFloor, room: int, rng: RandomNumberGenerator, deep_corner: bool = false
) -> Vector3:
	var rect: Rect2 = floor_map.rooms[room]["rect"]
	var margin := 1.45 if deep_corner else 1.9
	var inner := rect.grow(-margin)
	if inner.size.x < 0.8 or inner.size.y < 0.8:
		inner = rect.grow(-1.2)

	# Collect bridge doorway points touching this room so hidden secrets stay far from entrances!
	var doors: Array[Vector3] = []
	for b in floor_map.bridges:
		var ends: Dictionary = b["ends"]
		if ends.has(room):
			doors.append(ends[room] as Vector3)

	var best := Vector3.INF
	var best_score := -INF
	# Try the 4 tucked corners first when hiding Floor 1 secrets, then random candidates
	var candidates: Array[Vector3] = []
	if deep_corner:
		for cx in [inner.position.x, inner.end.x]:
			for cz in [inner.position.y, inner.end.y]:
				candidates.append(Vector3(cx, 0.0, cz))
				candidates.append(Vector3(
					clampf(cx + rng.randf_range(-0.65, 0.65), inner.position.x, inner.end.x),
					0.0,
					clampf(cz + rng.randf_range(-0.65, 0.65), inner.position.y, inner.end.y)
				))
	for _attempt in range(60):
		candidates.append(Vector3(
			rng.randf_range(inner.position.x, inner.end.x), 0.0, rng.randf_range(inner.position.y, inner.end.y)
		))

	for spot in candidates:
		if not floor_map.is_clear_for_spawn(spot, CLEARANCE):
			continue
		var dx := minf(spot.x - rect.position.x, rect.end.x - spot.x)
		var dz := minf(spot.z - rect.position.y, rect.end.y - spot.z)
		var score := -(dx + dz) if deep_corner else -minf(dx, dz)
		if deep_corner and not doors.is_empty():
			var min_door := INF
			for dpos in doors:
				min_door = minf(min_door, spot.distance_to(dpos))
			score += minf(min_door, 12.0) * 0.65
		if score > best_score:
			best = spot
			best_score = score
	return best


## Screens a hidden Floor 1 relic behind 2-3 smashable crates & barrels facing into the room.
static func _conceal_with_debris(
	floor_map: StratumFloor, kit: Node3D, room: int, spot: Vector3, rng: RandomNumberGenerator
) -> void:
	var rect: Rect2 = floor_map.rooms[room]["rect"]
	var center := Vector3(rect.position.x + rect.size.x * 0.5, 0.0, rect.position.y + rect.size.y * 0.5)
	var inward := center - spot
	inward.y = 0.0
	if inward.length() < 0.2:
		inward = Vector3.BACK
	else:
		inward = inward.normalized()
	var side := Vector3(-inward.z, 0.0, inward.x)

	var offsets: Array[Vector3] = [
		inward * 1.25 - side * 0.68,
		inward * 1.32 + side * 0.56,
		inward * 1.18 + side * 1.30,
		inward * 1.12 - side * 1.32,
	]
	var placed := 0
	for off in offsets:
		var cpos := spot + off
		if not rect.grow(-0.75).has_point(Vector2(cpos.x, cpos.z)):
			continue
		if not floor_map.is_clear_for_spawn(cpos, 0.42):
			continue
		var is_barrel := (placed % 2 == 1) if rng.randf() < 0.65 else (rng.randf() < 0.45)
		var src := kit.find_child("BreakableBarrel" if is_barrel else "BreakableCrate", true, false) as Node3D
		if src == null:
			continue
		var vis := src.duplicate() as Node3D
		vis.rotation_degrees.y = rng.randf_range(0.0, 360.0)
		var bp := BreakableProp3D.new()
		bp.position = cpos
		bp.setup(vis, "barrel" if is_barrel else "crate")
		floor_map.add_child(bp)
		floor_map.add_prop(cpos, 0.50)
		placed += 1
		if placed >= 3:
			break


static func _place(floor_map: StratumFloor, delve: DelveTracker, id: String, for_task: bool, spot: Vector3) -> void:
	var relic := RuinSecret3D.new()
	relic.name = "Relic_%s_%d" % [id, floor_map.extra_interactables.size()]
	relic.position = spot
	relic.setup(id, for_task, delve, floor_map.floor_number)
	floor_map.add_child(relic)
	floor_map.extra_interactables.append(relic)
	floor_map.add_prop(spot, SOLID_RADIUS)


## Set position first; the interact point is taken from it.
func setup(id: String, for_task: bool, delve: DelveTracker, floor_number: int = 1) -> void:
	relic_id = id
	is_task_object = for_task
	tracker = delve
	_floor_number = floor_number
	_def = DelveTracker.get_object_def(id) if for_task else DelveTracker.get_secret_def(id)
	_color = Color(String(_def.get("color_hex", "#ffffff")))
	reach = 2.6
	interact_point = position


func _ready() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = load("res://assets/textures/stone_pillar_albedo.png")
	stone.albedo_color = Color(0.82, 0.80, 0.76)
	stone.roughness = 0.9
	stone.uv1_triplanar = true
	stone.uv1_scale = Vector3.ONE * 0.4
	match relic_id:
		"resonance_conduit":
			_build_conduit(stone)
		"alchemical_basin":
			_build_basin(stone)
		"structural_ledger":
			_build_ledger(stone)
		"ossuary_slab":
			_build_ossuary(stone)
		"crystal_core":
			_build_core(stone)
		"sluice_vent":
			_build_vent(stone)
		_:
			_build_plate(stone)
	_add_body()

	_light = OmniLight3D.new()
	_light.light_color = _color
	_light.omni_range = 5.5
	_light.position.y = 1.7
	add_child(_light)
	_add_label(String(_def.get("name", relic_id)), _color, LABEL_HEIGHT)
	if not is_task_object and tracker.has_secret(tracker.current_ruin_id, relic_id):
		discovered = true
		_reveal_blend = 1.0
		_set_spent()
	elif is_task_object:
		discovered = true
		_reveal_blend = 1.0
	else:
		# Hidden Floor 1 secret: conceal its nameplate & dim its light until the player explores close!
		discovered = false
		_reveal_blend = 0.0
		_label.visible = false
		_light.omni_range = 2.6
		_light.light_energy = 0.22
		_apply_glow_scale(0.24)


func get_prompt() -> String:
	if _spent or (is_task_object and not tracker.needs_object(relic_id, _floor_number)):
		return ""
	return String(_def.get("prompt", "")) if is_task_object else "INSPECT SECRET"


## Reports the find to the Guild. Returns { text, color } for a toast, or {} if already done.
func inspect(world_parent: Node) -> Dictionary:
	if get_prompt().is_empty():
		return {}
	var result := (
		tracker.record_object(relic_id, _floor_number) if is_task_object else tracker.record_secret(relic_id)
	)
	if result.is_empty():
		return {}
	_set_spent()
	var chest_height := global_position + Vector3(0.0, 0.9, 0.0)
	if is_task_object:
		AudioManager.play_sfx("hit_stone", 0.08, -3.0)
		CombatVFX3D.spawn_hit_burst(world_parent, chest_height, _color, true)
	else:
		AudioManager.play_sfx("level_up", 0.04, -4.0)
		CombatVFX3D.spawn_self_pulse(world_parent, global_position, 4.2, _color)
	return result


func _set_spent() -> void:
	_spent = true
	discovered = true
	_reveal_blend = 1.0
	if _label != null:
		_label.visible = true
	var dull := glow_material(_color.darkened(0.55), 0.18)
	for part in _glowing:
		part.material_override = dull
	if is_task_object and _floating != null:
		_floating.visible = false
	_light.light_energy = 0.3
	_set_label("%s%s" % [_def.get("name", relic_id), "" if is_task_object else " (Surveyed)"], SPENT_COLOR)


func reveal_secret(play_chime: bool = true) -> void:
	if discovered:
		return
	discovered = true
	if _label != null:
		_label.visible = true
	if play_chime and not _spent:
		AudioManager.play_sfx("skill_cast_crystal", 0.08, -10.5, 450)


func _apply_glow_scale(scale_f: float) -> void:
	for i in range(mini(_glowing.size(), _glow_base_energies.size())):
		var mat := _glowing[i].material_override as StandardMaterial3D
		if mat != null:
			mat.emission_energy_multiplier = _glow_base_energies[i] * scale_f


func _process(delta: float) -> void:
	if _spent:
		return
	_time += delta
	if not discovered:
		if _player == null or not is_instance_valid(_player):
			var tree := get_tree()
			if tree != null and tree.current_scene != null:
				_player = tree.current_scene.find_child("Player3D", true, false) as Node3D
		if _player != null and is_instance_valid(_player):
			var d := Vector2(_player.global_position.x - global_position.x, _player.global_position.z - global_position.z).length()
			if d <= DISCOVER_RADIUS:
				reveal_secret(true)
	var target_blend := 1.0 if discovered else 0.0
	_reveal_blend = move_toward(_reveal_blend, target_blend, delta * 2.4)
	_light.omni_range = lerpf(2.6, 5.5, _reveal_blend)
	var subtle_pulse := 0.22 + sin(_time * 2.1) * 0.08
	var full_pulse := 2.2 + sin(_time * 2.4) * 0.5
	_light.light_energy = lerpf(subtle_pulse, full_pulse, _reveal_blend)
	_apply_glow_scale(lerpf(0.24, 1.0, _reveal_blend))
	if _floating != null:
		_floating.rotation.y += delta * (0.7 if discovered else 0.35)
		_floating.position.y = _float_height + sin(_time * 1.7) * 0.07


# --- Silhouettes -------------------------------------------------------------------------

## A tall stone tuning fork with a crystal hanging between its tines.
func _build_conduit(stone: Material) -> void:
	_stone(_cylinder(0.62, 0.74, 0.30), Vector3(0.0, 0.15, 0.0), stone)
	for side: float in [-0.42, 0.42]:
		_stone(_box(0.17, 1.85, 0.22), Vector3(side, 1.22, 0.0), stone)
		_glow(_box(0.05, 1.45, 0.24), Vector3(side, 1.28, 0.0), 2.0)
	_float(_prism(0.32, 0.72), 1.45)


## A wide bowl on a stub, brimming with light.
func _build_basin(stone: Material) -> void:
	_stone(_cylinder(0.36, 0.52, 0.44), Vector3(0.0, 0.22, 0.0), stone)
	_stone(_cylinder(0.98, 0.42, 0.46), Vector3(0.0, 0.66, 0.0), stone)
	_glow(_cylinder(0.84, 0.84, 0.04), Vector3(0.0, 0.89, 0.0), 0.45)
	for bubble: Vector3 in [Vector3(0.34, 1.08, 0.12), Vector3(-0.30, 1.22, -0.16), Vector3(0.04, 1.42, 0.24)]:
		_glow(_sphere(0.09), bubble, 2.2)


## A lectern with a tilted slate of glowing rows.
func _build_ledger(stone: Material) -> void:
	_stone(_box(0.52, 0.95, 0.42), Vector3(0.0, 0.48, 0.0), stone)
	_slate(stone, Vector3(1.35, 0.14, 0.98), Vector3(0.0, 1.10, 0.06), 34.0, 5)


## A long grave slab on two blocks, with a headstone.
func _build_ossuary(stone: Material) -> void:
	for side: float in [-0.52, 0.52]:
		_stone(_box(0.30, 0.42, 0.62), Vector3(side, 0.21, 0.0), stone)
	_slate(stone, Vector3(1.70, 0.20, 0.82), Vector3(0.0, 0.52, 0.0), 0.0, 3)
	_stone(_box(0.92, 1.30, 0.20), Vector3(0.0, 0.95, -0.52), stone)
	_glow(_sphere(0.17), Vector3(0.0, 1.22, -0.40), 1.8)


## A cluster of shards around one that floats free.
func _build_core(stone: Material) -> void:
	_stone(_cylinder(0.48, 0.66, 0.22), Vector3(0.0, 0.11, 0.0), stone)
	for i in range(4):
		var angle := TAU * i / 4.0 + 0.4
		var shard := _glow(_prism(0.24, 0.72), Vector3(cos(angle) * 0.40, 0.46, sin(angle) * 0.40), 0.9)
		shard.rotation = Vector3(sin(angle) * 0.45, 0.0, -cos(angle) * 0.45)
	_float(_prism(0.40, 0.80), 1.22)


## A squat pipe mouth, barred shut.
func _build_vent(stone: Material) -> void:
	_stone(_cylinder(0.78, 0.88, 0.62), Vector3(0.0, 0.31, 0.0), stone)
	_glow(_cylinder(0.60, 0.60, 0.04), Vector3(0.0, 0.63, 0.0), 0.45)
	for offset: float in [-0.34, 0.0, 0.34]:
		_stone(_box(0.11, 0.10, 1.40), Vector3(offset, 0.70, 0.0), stone)


## A loose engraved plate propped on rubble.
func _build_plate(stone: Material) -> void:
	_stone(_box(0.78, 0.34, 0.58), Vector3(0.0, 0.17, 0.0), stone)
	_slate(stone, Vector3(0.92, 0.09, 0.78), Vector3(0.0, 0.62, 0.0), 52.0, 3)


## A tilted stone face with glowing rows of writing.
func _slate(stone: Material, size: Vector3, pos: Vector3, tilt_degrees: float, rows: int) -> void:
	var slab := _stone(_box(size.x, size.y, size.z), pos, stone)
	slab.rotation_degrees.x = tilt_degrees
	for row in range(rows):
		var along := lerpf(-size.z * 0.36, size.z * 0.36, float(row) / float(rows - 1))
		var width := size.x * (0.78 if row % 2 == 0 else 0.58)
		var line := _glow(_box(width, 0.03, 0.05), Vector3(0.0, size.y * 0.5 + 0.01, along), 2.0)
		line.reparent(slab, false)


func _stone(mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	return _add_mesh(mesh, pos, material)


func _glow(mesh: Mesh, pos: Vector3, energy: float) -> MeshInstance3D:
	var part := _add_mesh(mesh, pos, glow_material(_color, energy))
	_glowing.append(part)
	_glow_base_energies.append(energy)
	return part


func _float(mesh: Mesh, height: float) -> void:
	_floating = _glow(mesh, Vector3(0.0, height, 0.0), 2.4)
	_float_height = height


func _add_body() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = StratumFloor.LAYER_SOLID
	body.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = SOLID_RADIUS
	shape.height = 3.0
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 1.5
	body.add_child(collider)
	add_child(body)


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(x, y, z)
	return mesh


static func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 12
	return mesh


static func _prism(width: float, height: float) -> PrismMesh:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(width, height, width)
	return mesh


static func _sphere(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 6
	return mesh

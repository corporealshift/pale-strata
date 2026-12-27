extends FloorInteractable3D
class_name RuinSecret3D
## A glowing relic the player inspects for the Archivist Guild. On Floor 1 it is one of the
## secrets that calls a specialist to camp; on deeper floors it is something a delve task
## asks for (crystal cores, sluice vents, survey plates). Each kind has its own silhouette.

const SPENT_COLOR := Color(0.55, 0.58, 0.64)
const LABEL_HEIGHT: float = 2.75
## Free radius needed around a relic, and the radius of its collider.
const CLEARANCE: float = 1.3
const SOLID_RADIUS: float = 0.8

## Id in the "secrets" or "objects" list of delve_crew.json.
var relic_id: String = ""
var is_task_object: bool = false
var tracker: DelveTracker

var _def: Dictionary = {}
var _color: Color = Color.WHITE
var _floor_number: int = 1
var _spent: bool = false
var _time: float = 0.0
var _light: OmniLight3D
# Meshes that glow until the relic is spent, and the one that floats
var _glowing: Array[MeshInstance3D] = []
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
	for i in range(wanted.size()):
		# Fall through to the other rooms when the first choice is too crowded.
		for attempt in range(rooms.size()):
			var spot := _find_spot(floor_map, rooms[(i + attempt) % rooms.size()], rng)
			if spot != Vector3.INF:
				_place(floor_map, delve, wanted[i], for_tasks, spot)
				break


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


## The free spot closest to a wall, or Vector3.INF.
static func _find_spot(floor_map: StratumFloor, room: int, rng: RandomNumberGenerator) -> Vector3:
	var rect: Rect2 = floor_map.rooms[room]["rect"]
	var inner := rect.grow(-1.9)
	var best := Vector3.INF
	var best_distance := INF
	for attempt in range(60):
		var spot := Vector3(
			rng.randf_range(inner.position.x, inner.end.x), 0.0, rng.randf_range(inner.position.y, inner.end.y)
		)
		var to_wall := minf(
			minf(spot.x - rect.position.x, rect.end.x - spot.x), minf(spot.z - rect.position.y, rect.end.y - spot.z)
		)
		if to_wall < best_distance and floor_map.is_clear_for_spawn(spot, CLEARANCE):
			best = spot
			best_distance = to_wall
	return best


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
		_set_spent()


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
	var dull := glow_material(_color.darkened(0.55), 0.18)
	for part in _glowing:
		part.material_override = dull
	if is_task_object and _floating != null:
		_floating.visible = false
	_light.light_energy = 0.3
	_set_label("%s%s" % [_def.get("name", relic_id), "" if is_task_object else " (Surveyed)"], SPENT_COLOR)


func _process(delta: float) -> void:
	if _spent:
		return
	_time += delta
	_light.light_energy = 2.2 + sin(_time * 2.4) * 0.5
	if _floating != null:
		_floating.rotation.y += delta * 0.7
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

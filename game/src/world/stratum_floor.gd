extends Node3D
class_name StratumFloor
## One built dungeon floor. Knows its rooms and bridges, so it can steer enemies between
## rooms, keep loot reachable, and tell the world what the player can interact with.

## Stone: stops characters and quartz bolts.
const LAYER_SOLID: int = 1
## Invisible rails along chasm edges: stop characters, but let bolts fly over.
const LAYER_RAIL: int = 8
const CHARACTER_MASK: int = LAYER_SOLID | LAYER_RAIL
## Enemies further away than this are frozen, so big floors stay cheap on the phone.
const SLEEP_DISTANCE: float = 30.0
## Closer than this to a bridge's centre line, an enemy can walk straight across.
const LANE_HALF_WIDTH: float = 0.9
const AVOID_LOOKAHEAD: float = 3.0
## Room left between a prop's edge and a walking enemy's centre.
const AVOID_CLEARANCE: float = 0.85
## Wider than the lookahead plus the biggest prop
const PROP_CELL: float = 8.0

var floor_number: int = 1
var item_level: int = 1
## { rect: Rect2 (x/z), kind: Dictionary }
var rooms: Array[Dictionary] = []
## { rect: Rect2, center: Vector3, along_x: bool, ends: { room_index: Vector3 } }, where each
## end is the point just inside that room, in front of the bridge.
var bridges: Array[Dictionary] = []
var start_room: int = 0
var anchor_room: int = 0
var exit_room: int = 0
var enemies: Array[Node3D] = []
var guardian: StratumGuardian3D
var anchor: StratumAnchor3D
var descent: DescentShaft3D
var extra_interactables: Array[FloorInteractable3D] = []
var shrines: Array[Shrine3D] = []
var chests: Array[TreasureChest3D] = []
var discovered_rooms: Dictionary = {}
var player: Node3D
var crystal_lights: Array[OmniLight3D] = []
var sleep_enabled: bool = true

## Vector3(x, z, radius)
var _props: Array[Vector3] = []
var _lanes: Array[Vector3] = []
## The same props by the cell they stand in, so walking enemies only look at the ones nearby
var _prop_cells: Dictionary = {}
# Areas are rooms first, then bridges. _next[a][b] is the area to enter next on the way to b.
var _next: Array[PackedInt32Array] = []
var _hops: Array[PackedInt32Array] = []
var _time: float = 0.0
var _sleep_timer: float = 0.0


## Puts every room, and so its shrines and chests, on the minimap. Relics stay hidden.
func reveal_all_rooms() -> void:
	for i in range(rooms.size()):
		discovered_rooms[i] = true


func _process(delta: float) -> void:
	_time += delta
	for i in range(crystal_lights.size()):
		crystal_lights[i].light_energy = 1.9 + sin(_time * 2.4 + float(i) * 1.5) * 0.25
	_sleep_timer -= delta
	if _sleep_timer <= 0.0:
		_sleep_timer = 0.4
		_update_sleep()


func _update_sleep() -> void:
	if not sleep_enabled or not is_instance_valid(player):
		return
	for enemy in enemies:
		# The guardian must keep running to notice the player has left and reset.
		if enemy == guardian:
			continue
		var near := enemy.global_position.distance_to(player.global_position) < SLEEP_DISTANCE
		enemy.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED


func get_room_center(index: int) -> Vector3:
	var center: Vector2 = rooms[index]["rect"].get_center()
	return Vector3(center.x, 0.0, center.y)


func get_start_position() -> Vector3:
	return get_room_center(start_room) + Vector3(0.0, 0.08, 0.0)


## The interactable the player is standing at, or null.
func get_interactable(pos: Vector3) -> FloorInteractable3D:
	var best: FloorInteractable3D = null
	var best_dist := INF
	var candidates: Array[FloorInteractable3D] = []
	if descent != null:
		candidates.append(descent)
	if anchor != null:
		candidates.append(anchor)
	for extra in extra_interactables:
		if is_instance_valid(extra) and extra.visible:
			candidates.append(extra)
	for candidate in candidates:
		if candidate.is_in_reach(pos) and not candidate.get_prompt().is_empty():
			var d := Vector2(pos.x - candidate.interact_point.x, pos.z - candidate.interact_point.z).length()
			if d < best_dist:
				best_dist = d
				best = candidate
	return best


# --- Free space -----------------------------------------------------------------------

func add_prop(pos: Vector3, radius: float) -> void:
	var prop := Vector3(pos.x, pos.z, radius)
	_props.append(prop)
	_prop_cells.get_or_add(_prop_cell(pos), []).append(prop)


static func _prop_cell(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / PROP_CELL), floori(pos.z / PROP_CELL))


## Keeps props and spawns out of a walking lane without blocking loot from landing there.
func add_lane(pos: Vector3, radius: float) -> void:
	_lanes.append(Vector3(pos.x, pos.z, radius))


func is_clear_of_props(pos: Vector3, radius: float) -> bool:
	return _is_clear(_props, pos, radius)


func is_clear_for_spawn(pos: Vector3, radius: float) -> bool:
	return _is_clear(_props, pos, radius) and _is_clear(_lanes, pos, radius)


func _is_clear(circles: Array[Vector3], pos: Vector3, radius: float) -> bool:
	for circle in circles:
		if Vector2(pos.x - circle.x, pos.z - circle.y).length() < radius + circle.z:
			return false
	return true


## Nearest point inside the room or bridge at pos, at least margin from its edges.
func clamp_to_floor(pos: Vector3, margin: float) -> Vector3:
	var rect := _area_rect(area_at(pos))
	var inset := Vector2(minf(margin, rect.size.x * 0.4), minf(margin, rect.size.y * 0.4))
	return Vector3(
		clampf(pos.x, rect.position.x + inset.x, rect.end.x - inset.x),
		pos.y,
		clampf(pos.z, rect.position.y + inset.y, rect.end.y - inset.y)
	)


# --- Navigation -----------------------------------------------------------------------

## Rooms and bridges are convex, so walking straight inside one and through the shared
## openings between them is all the pathfinding a floor needs.
func build_navigation() -> void:
	var count := rooms.size() + bridges.size()
	var neighbors: Array[PackedInt32Array] = []
	neighbors.resize(count)
	for i in range(bridges.size()):
		for room: int in bridges[i]["ends"]:
			neighbors[rooms.size() + i].append(room)
			neighbors[room].append(rooms.size() + i)
	_next.clear()
	_hops.clear()
	for i in range(count):
		var row := PackedInt32Array()
		row.resize(count)
		row.fill(-1)
		_next.append(row)
		_hops.append(row.duplicate())
	for target in range(count):
		_next[target][target] = target
		_hops[target][target] = 0
		var queue: Array[int] = [target]
		while not queue.is_empty():
			var area: int = queue.pop_front()
			for other in neighbors[area]:
				if _hops[other][target] < 0:
					_hops[other][target] = _hops[area][target] + 1
					_next[other][target] = area
					queue.append(other)


func area_at(pos: Vector3) -> int:
	var point := Vector2(pos.x, pos.z)
	var best := 0
	var best_distance := INF
	for area in range(rooms.size() + bridges.size()):
		var rect := _area_rect(area)
		var closest := point.clamp(rect.position, rect.end)
		var distance := point.distance_squared_to(closest)
		if distance <= 0.0:
			return area
		if distance < best_distance:
			best_distance = distance
			best = area
	return best


## Number of openings between two points, or -1 when they are not connected.
func hops_between(from: Vector3, to: Vector3) -> int:
	return _hops[area_at(from)][area_at(to)]


## True when both points are in the same room or in rooms that share a bridge.
func is_linked(from: Vector3, to: Vector3) -> bool:
	var hops := hops_between(from, to)
	return hops >= 0 and hops <= 2


## Flat unit direction to walk from one point toward another.
func steer_dir(from: Vector3, to: Vector3) -> Vector3:
	var goal := to
	var area := area_at(from)
	var target := area_at(to)
	var next := _next[area][target]
	if area != target and next >= 0:
		if next >= rooms.size():
			goal = _doorway_goal(bridges[next - rooms.size()], area, from)
		else:
			goal = bridges[area - rooms.size()]["ends"][next]
	var flat := Vector3(goal.x - from.x, 0.0, goal.z - from.z)
	return _around_props(from, flat) if flat.length() > 0.05 else Vector3.ZERO


func _get_props_near(pos: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var cell := _prop_cell(pos)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			result.append_array(_prop_cells.get(cell + Vector2i(dx, dz), []))
	return result


## Bends a straight walk past the nearest pillar, anchor or stair opening in its way.
func _around_props(from: Vector3, to_goal: Vector3) -> Vector3:
	var distance := to_goal.length()
	var dir := to_goal / distance
	var nearest := minf(distance, AVOID_LOOKAHEAD)
	var result := dir
	for prop in _get_props_near(from):
		var offset := Vector3(prop.x - from.x, 0.0, prop.y - from.z)
		var ahead := offset.dot(dir)
		var clearance := prop.z + AVOID_CLEARANCE
		var sideways := offset - dir * ahead
		if ahead <= 0.0 or ahead - prop.z >= nearest or ahead >= distance or sideways.length() >= clearance:
			continue
		nearest = ahead - prop.z
		var away := Vector3(-dir.z, 0.0, dir.x)
		if sideways.dot(away) > 0.0:
			away = -away
		result = (offset + away * clearance).normalized()
	return result


## Line up with the bridge first, then cross it.
func _doorway_goal(bridge: Dictionary, room: int, from: Vector3) -> Vector3:
	var center: Vector3 = bridge["center"]
	var sideways := from.z - center.z if bridge["along_x"] else from.x - center.x
	return bridge["ends"][room] if absf(sideways) > LANE_HALF_WIDTH else center


func _area_rect(area: int) -> Rect2:
	return rooms[area]["rect"] if area < rooms.size() else bridges[area - rooms.size()]["rect"]

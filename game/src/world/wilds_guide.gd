class_name WildsGuide
extends Node
## Walks along with the player on the Pale Shelf and notices which valley they entered and
## which landmark they are standing at.

signal zone_entered(zone_name: String, is_new: bool)
signal landmark_reached(landmark: Dictionary)

const CHECK_SECONDS: float = 0.25

var floor_map: StratumFloor
## Pollen only fills a small box, so it travels with the player.
var pollen: Node3D

var _timer: float = 0.0
var _zone: int = -1


func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or not is_instance_valid(floor_map.player):
		return
	_timer = CHECK_SECONDS
	check(floor_map.player.global_position)


func check(at: Vector3) -> void:
	if pollen != null and pollen.position.distance_to(at) > 12.0:
		pollen.position = Vector3(at.x, pollen.position.y, at.z)
	var area := floor_map.area_at(at)
	if area < floor_map.rooms.size() and area != _zone:
		var is_first := _zone < 0
		_zone = area
		var zone_id: String = floor_map.rooms[area]["kind"]["zone"]
		var is_new := GameState.explore_zone(zone_id)
		if not is_first:
			zone_entered.emit(OverworldBuilder.get_zones()[area]["name"], is_new)
	for landmark: Dictionary in DataLoader.landmarks:
		if Vector2(at.x - float(landmark["pos"][0]), at.z - float(landmark["pos"][1])).length() <= float(landmark["reach"]):
			if GameState.find_landmark(landmark["id"]):
				landmark_reached.emit(landmark)

extends Node3D
class_name GroundLoot
## Everything lying on the floor: rolls enemy drops, places pickups so labels do not
## stack, and turns taps into pickups.

signal message(text: String, color: Color)

const TABLET_DROP_CHANCE: float = 0.35
## After this many kills in a row without a tablet, the next kill always drops one.
const TABLET_PITY_KILLS: int = 3
const ITEM_DROP_CHANCE: float = 0.45
## Oldest, lowest-rarity items vanish beyond this, so endless farming stays cheap to draw.
const MAX_GROUND_ITEMS: int = 24
const TAP_RADIUS_PX: float = 52.0
const SPACING: float = 1.5

var player: Node3D
## Callable(screen_pos: Vector2) -> bool; true when a HUD control owns that point.
var is_touch_blocked: Callable

var _pickups: Array[GroundPickup3D] = []
var _dry_kills: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func on_enemy_killed(enemy: Node3D) -> void:
	var pos := Vector3(enemy.global_position.x, 0.0, enemy.global_position.z)
	_roll_tablet(pos)
	if _rng.randf() < ITEM_DROP_CHANCE:
		# No zone levels until M3, so the arena drops at the character's own level.
		spawn_item(ItemGenerator.roll(GameState.character_level, _rng), pos)


func spawn_tablet(skill_id: String, pos: Vector3) -> void:
	var tablet := SkillTablet3D.new()
	tablet.skill_id = skill_id
	_place(tablet, pos)


func spawn_item(item: Dictionary, pos: Vector3) -> void:
	var pickup := GroundItem3D.new()
	pickup.item = item
	_place(pickup, pos)
	_trim_items()


func get_items() -> Array[GroundItem3D]:
	var items: Array[GroundItem3D] = []
	for pickup in _pickups:
		if pickup is GroundItem3D:
			items.append(pickup)
	return items


func get_tablets() -> Array[SkillTablet3D]:
	var tablets: Array[SkillTablet3D] = []
	for pickup in _pickups:
		if pickup is SkillTablet3D:
			tablets.append(pickup)
	return tablets


# --- Drops -------------------------------------------------------------------------

func _roll_tablet(pos: Vector3) -> void:
	var skill_id := _pick_tablet_skill()
	if skill_id.is_empty():
		return
	if _dry_kills < TABLET_PITY_KILLS and _rng.randf() >= TABLET_DROP_CHANCE:
		_dry_kills += 1
		return
	_dry_kills = 0
	spawn_tablet(skill_id, pos)


## Weighted pick among skills that are neither learned nor already lying on the ground.
func _pick_tablet_skill() -> String:
	var on_ground: Array[String] = []
	for tablet in get_tablets():
		on_ground.append(tablet.skill_id)
	var ids: Array[String] = []
	var weights: PackedFloat32Array = []
	for skill_id: String in DataLoader.skills_by_id:
		var weight := float(DataLoader.get_skill_def(skill_id).get("tablet_weight", 0.0))
		if weight > 0.0 and not GameState.is_skill_unlocked(skill_id) and not on_ground.has(skill_id):
			ids.append(skill_id)
			weights.append(weight)
	if ids.is_empty():
		return ""
	return ids[_rng.rand_weighted(weights)]


func _place(pickup: GroundPickup3D, pos: Vector3) -> void:
	pickup.player = player
	pickup.position = _find_clear_spot(pos)
	add_child(pickup)
	_pickups.append(pickup)


## Nudges along X first, which is also safe on the bridge; then across, in the halls only.
func _find_clear_spot(pos: Vector3) -> Vector3:
	var in_hall := absf(pos.x) > 5.0
	for dz: float in ([0.0, SPACING, -SPACING] if in_hall else [0.0]):
		for dx: float in [0.0, SPACING, -SPACING, 2.0 * SPACING, -2.0 * SPACING]:
			var spot := pos + Vector3(dx, 0.0, dz)
			# Hall drops stay in their hall, clear of the chasm edge and the walls.
			if in_hall:
				spot.x = signf(pos.x) * clampf(absf(spot.x), 5.0, 13.0)
				spot.z = clampf(spot.z, -4.6, 4.6)
			if _is_clear(spot):
				return spot
	return pos


func _is_clear(spot: Vector3) -> bool:
	for pickup in _pickups:
		if pickup.position.distance_to(spot) < SPACING - 0.1:
			return false
	return true


func _trim_items() -> void:
	var items := get_items()
	if items.size() <= MAX_GROUND_ITEMS:
		return
	var worst := items[0]
	for pickup in items:
		if ItemText.salvage_value(pickup.item) < ItemText.salvage_value(worst.item):
			worst = pickup
	_remove(worst)


# --- Picking up -----------------------------------------------------------------------

func _collect(pickup: GroundPickup3D) -> void:
	if pickup.try_collect():
		_remove(pickup)
	else:
		message.emit("Your bag is full", Color(0.95, 0.45, 0.42))


func _remove(pickup: GroundPickup3D) -> void:
	_pickups.erase(pickup)
	pickup.queue_free()


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var nearest: GroundPickup3D = null
	var nearest_reachable: GroundPickup3D = null
	var best := TAP_RADIUS_PX
	var best_reachable := TAP_RADIUS_PX
	for pickup in _pickups:
		var distance := pickup.tap_distance(camera, touch.position)
		if distance < best:
			best = distance
			nearest = pickup
		if distance < best_reachable and pickup.is_in_reach():
			best_reachable = distance
			nearest_reachable = pickup
	if nearest == null or (is_touch_blocked.is_valid() and is_touch_blocked.call(touch.position)):
		return
	if nearest_reachable != null:
		# Consume the tap so it does not also start the joystick.
		get_viewport().set_input_as_handled()
		_collect(nearest_reachable)
	else:
		message.emit("Move closer to pick that up", Color(0.84, 0.82, 0.76))


func _unhandled_key_input(event: InputEvent) -> void:
	# Desktop shortcut for tap-to-pickup
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_F:
		return
	for pickup in _pickups:
		if pickup.is_in_reach():
			_collect(pickup)
			return

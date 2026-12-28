extends Node3D
class_name GroundLoot
## Everything lying on the floor: rolls enemy drops, places pickups so labels do not
## stack, and turns taps into pickups.

signal message(text: String, color: Color)

## Oldest, lowest-rarity items vanish beyond this, so endless farming stays cheap to draw.
const MAX_GROUND_ITEMS: int = 24
const TAP_RADIUS_PX: float = 52.0
const SPACING: float = 1.5

var player: Node3D
## The floor drops land on; also sets their item level. Change it through enter_floor().
var floor_map: StratumFloor
## Callable(screen_pos: Vector2) -> bool; true when a HUD control owns that point.
var is_touch_blocked: Callable

var _pickups: Array[GroundPickup3D] = []
var _dry_kills: int = 0
## The "drops" block of strata.json
var _drops: Dictionary = StratumGenerator.get_config()["drops"]
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Whatever was left on the previous floor is gone.
func enter_floor(new_floor: StratumFloor) -> void:
	floor_map = new_floor
	for pickup in _pickups:
		pickup.queue_free()
	_pickups.clear()


func _get_ruin_loot_mults() -> Vector2:
	if floor_map == null or floor_map.floor_number <= 0 or GameState.delve == null:
		return Vector2.ONE
	var ruin := DelveTracker.get_ruin_def(GameState.delve.current_ruin_id)
	return Vector2(float(ruin.get("loot_rarity_mult", 1.0)), float(ruin.get("unique_chance_mult", 1.0)))


func on_enemy_killed(enemy: Node3D) -> void:
	var pos := Vector3(enemy.global_position.x, 0.0, enemy.global_position.z)
	_roll_tablet(pos)
	var mults := _get_ruin_loot_mults()
	var rarity_mult := mults.x
	var unique_mult := mults.y
	if enemy is StratumGuardian3D:
		_drop_guardian_hoard(pos, rarity_mult, unique_mult)
		return
	if EliteModifiers.is_elite(enemy):
		var deep := floor_map.floor_number >= int(EliteModifiers.get_config()["rare_drops_from_floor"])
		var roll := _rng.randf()
		var u_cut := minf(0.42, (0.14 if deep else 0.05) * unique_mult)
		var r_cut := minf(0.85, (0.40 * rarity_mult))
		var rarity := "unique" if roll < u_cut else ("rare" if deep or roll < r_cut else "magic")
		spawn_item(ItemGenerator.roll(floor_map.item_level + 1, _rng, rarity), pos)
		_drop_gold(pos, "gold")
		_drop_gold(pos, "gold")
		return
	if _rng.randf() < float(_drops["gold_chance"]):
		_drop_gold(pos, "gold")
	if _rng.randf() < minf(0.85, float(_drops["item_chance"]) * rarity_mult):
		var forced := ""
		if rarity_mult > 1.25:
			var bonus_roll := _rng.randf()
			if bonus_roll < 0.04 * unique_mult:
				forced = "unique"
			elif bonus_roll < 0.24 * (rarity_mult - 1.0):
				forced = "rare"
			elif bonus_roll < 0.55 * (rarity_mult - 1.0):
				forced = "magic"
		spawn_item(ItemGenerator.roll(_roll_item_level(), _rng, forced), pos)


## Items land within a level of their floor.
func _roll_item_level() -> int:
	return maxi(1, floor_map.item_level + _rng.randi_range(-1, 1))


## prefix is "gold" or "guardian_gold": which amounts in strata.json to use.
func _drop_gold(pos: Vector3, prefix: String) -> void:
	var amount := _rng.randi_range(int(_drops[prefix + "_min"]), int(_drops[prefix + "_max"]))
	var floor_bonus := maxi(0, floor_map.floor_number - 1)
	var pile := GroundGold3D.new()
	pile.amount = maxi(1, GameState.scale_found_gold(roundi(amount * (1.0 + float(_drops["gold_per_floor"]) * floor_bonus))))
	_place(pile, pos)


## Guardians always drop one Rare or Relic, two ordinary rolls and a heap of gold.
## Side dungeons with boosted loot_rarity_mult add an extra guaranteed Rare roll!
func _drop_guardian_hoard(pos: Vector3, rarity_mult: float = 1.0, unique_mult: float = 1.0) -> void:
	var u_chance := minf(0.88, float(_drops["guardian_relic_chance"]) * unique_mult)
	var prize := "unique" if _rng.randf() < u_chance else "rare"
	var rolls: Array[String] = [prize, "rare" if rarity_mult >= 1.4 else "", ""]
	for rarity: String in rolls:
		spawn_item(ItemGenerator.roll(floor_map.item_level + 1, _rng, rarity), pos)
	_drop_gold(pos, "guardian_gold")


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
	if _dry_kills < int(_drops["tablet_pity_kills"]) and _rng.randf() >= float(_drops["tablet_chance"]):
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


## Nearest spot that is on the floor, out of the props and clear of other labels.
func _find_clear_spot(pos: Vector3) -> Vector3:
	for ring in range(5):
		for step in range(8 if ring > 0 else 1):
			var offset := Vector3(SPACING * ring, 0.0, 0.0).rotated(Vector3.UP, TAU * step / 8.0)
			var spot := floor_map.clamp_to_floor(pos + offset, 0.9)
			if floor_map.is_clear_of_props(spot, 0.4) and _is_clear(spot):
				return spot
	return floor_map.clamp_to_floor(pos, 0.9)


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


func _physics_process(_delta: float) -> void:
	for i in range(_pickups.size() - 1, -1, -1):
		var gold := _pickups[i] as GroundGold3D
		if gold != null and gold.is_walked_over():
			_collect(gold)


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

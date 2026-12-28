class_name DungeonEcology
extends RefCounted
## Smooth, gradual depth-based monster mixing for Pale Strata dungeons (rho-ready).
##
## Instead of abruptly swapping enemy rosters on a floor boundary, each ruin declares an
## "ecology" array of { enemy, role, center (0..1), spread (0.15..0.8), weight }.
## As normalized depth d = (floor - 1) / max(1, total_floors - 1) climbs from 0.0 to 1.0,
## new monster families bleed into room packs as lone scouts, grow into dominant threats,
## and gradually yield to deeper horrors.

const DEFAULT_ECOLOGY: Array[Dictionary] = [
	{"enemy": "husk", "role": "frontline", "center": 0.12, "spread": 0.48, "weight": 5.2},
	{"enemy": "stalker", "role": "skirmisher", "center": 0.22, "spread": 0.50, "weight": 4.4},
	{"enemy": "skitterer", "role": "skirmisher", "center": 0.18, "spread": 0.48, "weight": 4.2},
	{"enemy": "spitter", "role": "ranged", "center": 0.36, "spread": 0.50, "weight": 4.0},
	{"enemy": "arbalest", "role": "ranged", "center": 0.45, "spread": 0.48, "weight": 3.8},
	{"enemy": "acolyte", "role": "support", "center": 0.52, "spread": 0.46, "weight": 3.4},
	{"enemy": "wraith", "role": "skirmisher", "center": 0.58, "spread": 0.44, "weight": 3.6},
	{"enemy": "dredger", "role": "frontline", "center": 0.76, "spread": 0.46, "weight": 4.6},
	{"enemy": "cantor", "role": "support", "center": 0.78, "spread": 0.42, "weight": 3.2},
	{"enemy": "hound", "role": "frontline", "center": 0.86, "spread": 0.38, "weight": 3.8},
	{"enemy": "colossus", "role": "heavy", "center": 0.94, "spread": 0.34, "weight": 3.0},
]


static func get_ecology(ruin_id: String) -> Array:
	var rdef := DelveTracker.get_ruin_def(ruin_id)
	var eco: Variant = rdef.get("ecology", [])
	if eco is Array and not (eco as Array).is_empty():
		return eco as Array
	return DEFAULT_ECOLOGY


## Normalized depth 0.0 (Floor 1) -> 1.0 (Final Floor of the ruin).
static func normalized_depth(floor_number: int, total_floors: int) -> float:
	if total_floors <= 1:
		return 0.5
	return clampf(float(floor_number - 1) / float(total_floors - 1), 0.0, 1.0)


## Returns { enemy_kind: positive_weight } at this depth for smooth weighted sampling.
static func get_weights(ruin_id: String, floor_number: int, total_floors: int) -> Dictionary:
	var d := normalized_depth(floor_number, total_floors)
	var weights: Dictionary = {}
	for entry: Dictionary in get_ecology(ruin_id):
		var center := float(entry.get("center", 0.5))
		var spread := maxf(0.12, float(entry.get("spread", 0.45)))
		var falloff := maxf(0.0, 1.0 - absf(d - center) / spread)
		if falloff > 0.001:
			var kind := String(entry["enemy"])
			weights[kind] = float(weights.get(kind, 0.0)) + float(entry.get("weight", 1.0)) * falloff
	# Safety fallback if a custom rho ecology left a gap at depth d: pick closest curves
	if weights.is_empty():
		for entry: Dictionary in get_ecology(ruin_id):
			var dist := absf(d - float(entry.get("center", 0.5)))
			var kind := String(entry["enemy"])
			weights[kind] = float(weights.get(kind, 0.0)) + float(entry.get("weight", 1.0)) / (dist + 0.1)
	return weights


## Picks a cohesive, gradually evolving room pack mixing roles (frontline, skirmisher, ranged, support).
static func pick_room_members(
	ruin_id: String,
	floor_number: int,
	total_floors: int,
	room_index: int,
	is_side: bool,
	quiet_rooms: int,
	max_per_room: int,
	rng: RandomNumberGenerator
) -> Array[String]:
	var depth := normalized_depth(floor_number, total_floors)
	var depth_bonus := mini(3, int(floor_number / 3))
	var roll := rng.randf()
	var target_count := 3
	if room_index > 1 and quiet_rooms < 2 and roll < (0.14 if is_side else 0.18):
		target_count = 0 if rng.randf() < 0.35 else 1
	elif roll < 0.46:
		target_count = rng.randi_range(2, 3 + mini(1, depth_bonus))
	elif roll < 0.78:
		target_count = rng.randi_range(3 + mini(1, depth_bonus), 5 + mini(2, depth_bonus))
	else:
		target_count = rng.randi_range(5 + mini(1, depth_bonus), 7 + mini(1, depth_bonus))

	target_count = clampi(target_count, 0, maxi(max_per_room, 8))
	if target_count == 0:
		return []

	var weights := get_weights(ruin_id, floor_number, total_floors)
	var by_role: Dictionary = {}
	for entry: Dictionary in get_ecology(ruin_id):
		var kind := String(entry["enemy"])
		if not weights.has(kind):
			continue
		var role := String(entry.get("role", "frontline"))
		if not by_role.has(role):
			by_role[role] = {}
		by_role[role][kind] = float(weights[kind])

	# Choose a loose anchor species so the pack feels cohesive while blending in emerging neighbors
	var anchor := _sample_weighted(weights, rng)
	var members: Array[String] = [anchor]
	var heavy_count := 1 if anchor == "colossus" else 0
	var support_count := 1 if (anchor == "acolyte" or anchor == "cantor") else 0

	for i in range(1, target_count):
		var pick := ""
		if i == 1 and rng.randf() < 0.50:
			pick = anchor
		elif support_count == 0 and depth >= 0.25 and by_role.has("support") and rng.randf() < 0.24:
			pick = _sample_weighted(by_role["support"], rng)
		elif by_role.has("ranged") and rng.randf() < 0.26:
			pick = _sample_weighted(by_role["ranged"], rng)
		else:
			pick = _sample_weighted(weights, rng)
		# Keep heavy Colossi & support casters from swarming 5x in one room
		if pick == "colossus" and heavy_count >= 1:
			pick = _sample_weighted(by_role.get("frontline", weights), rng)
		elif (pick == "acolyte" or pick == "cantor") and support_count >= 2:
			pick = _sample_weighted(by_role.get("skirmisher", weights), rng)
		if pick == "colossus":
			heavy_count += 1
		elif pick == "acolyte" or pick == "cantor":
			support_count += 1
		members.append(pick)
	return members


static func pick_wave(ruin_id: String, floor_number: int, total_floors: int, count: int, rng: RandomNumberGenerator) -> Array[String]:
	var weights := get_weights(ruin_id, floor_number, total_floors)
	var out: Array[String] = []
	for _i in range(count):
		out.append(_sample_weighted(weights, rng))
	return out


static func _sample_weighted(weight_map: Dictionary, rng: RandomNumberGenerator) -> String:
	var keys: Array = weight_map.keys()
	if keys.is_empty():
		return "husk"
	var w_arr := PackedFloat32Array()
	for k: String in keys:
		w_arr.append(maxf(0.001, float(weight_map[k])))
	return String(keys[rng.rand_weighted(w_arr)])

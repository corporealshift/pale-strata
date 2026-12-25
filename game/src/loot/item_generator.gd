class_name ItemGenerator
extends RefCounted
## Rolls items from items.json + affixes.json. Pure apart from the RNG passed in.
##
## Item: { base_id, slot, rarity, item_level, name, unique_id,
##         modifiers: [{ key, value, skill_tag?, source: "base" | "unique" | affix_id }] }


static func roll(item_level: int, rng: RandomNumberGenerator, forced_rarity: String = "") -> Dictionary:
	var rarity := forced_rarity
	if rarity.is_empty():
		rarity = String(_pick_weighted(DataLoader.rarities_by_id.values(), rng)["id"])

	if rarity == "unique":
		var unique := _pick_weighted(_available(DataLoader.uniques_by_id.values(), item_level), rng)
		if not unique.is_empty():
			return _make_unique(unique, item_level)
		rarity = "rare"

	var base := _pick_weighted(_available(DataLoader.item_bases_by_id.values(), item_level), rng)
	var item := _make_item(base, rarity, item_level)
	var affixes := _roll_affixes(String(base["slot"]), DataLoader.rarities_by_id[rarity], item_level, rng)
	for affix in affixes:
		item["modifiers"].append(_roll_modifier(affix, item_level, rng))
	item["name"] = _make_name(String(base["name"]), rarity, affixes, rng)
	return item


static func _make_item(base: Dictionary, rarity: String, item_level: int) -> Dictionary:
	var item := {
		"base_id": String(base["id"]),
		"slot": String(base["slot"]),
		"rarity": rarity,
		"item_level": item_level,
		"name": String(base["name"]),
		"unique_id": "",
		"modifiers": [],
	}
	_append_fixed(item, base, "base")
	return item


static func _make_unique(unique: Dictionary, item_level: int) -> Dictionary:
	var item := _make_item(DataLoader.item_bases_by_id[unique["base_id"]], "unique", item_level)
	item["name"] = String(unique["name"])
	item["unique_id"] = String(unique["id"])
	_append_fixed(item, unique, "unique")
	return item


static func _append_fixed(item: Dictionary, definition: Dictionary, source: String) -> void:
	for modifier: Dictionary in definition.get("modifiers", []):
		var copy := modifier.duplicate()
		copy["source"] = source
		item["modifiers"].append(copy)


static func _roll_affixes(
	slot: String, rarity: Dictionary, item_level: int, rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var target := rng.randi_range(int(rarity["min_affixes"]), int(rarity["max_affixes"]))
	var max_per_type := int(rarity["max_per_type"])
	var counts := {"prefix": 0, "suffix": 0}
	var picked: Array[Dictionary] = []
	while picked.size() < target:
		var pool: Array = []
		for affix: Dictionary in DataLoader.affixes_by_id.values():
			if (
				affix["slots"].has(slot)
				and int(affix["tiers"][0]["min_level"]) <= item_level
				and counts[affix["type"]] < max_per_type
				and not picked.has(affix)
			):
				pool.append(affix)
		if pool.is_empty():
			break
		var choice := _pick_weighted(pool, rng)
		picked.append(choice)
		counts[choice["type"]] += 1
	return picked


static func _roll_modifier(affix: Dictionary, item_level: int, rng: RandomNumberGenerator) -> Dictionary:
	var tiers: Array = _available(affix["tiers"], item_level)
	var tier: Dictionary = tiers[rng.randi_range(0, tiers.size() - 1)]
	var modifier := {
		"key": String(affix["key"]),
		"value": snappedf(rng.randf_range(float(tier["min"]), float(tier["max"])), float(affix["step"])),
		"source": String(affix["id"]),
	}
	if affix.has("skill_tag"):
		modifier["skill_tag"] = String(affix["skill_tag"])
	return modifier


static func _make_name(
	base_name: String, rarity: String, affixes: Array[Dictionary], rng: RandomNumberGenerator
) -> String:
	if rarity == "rare":
		var first: Array = DataLoader.rare_names["first"]
		var second: Array = DataLoader.rare_names["second"]
		return "%s %s" % [
			first[rng.randi_range(0, first.size() - 1)], second[rng.randi_range(0, second.size() - 1)]
		]
	var item_name := base_name
	for affix in affixes:
		if affix["type"] == "prefix":
			item_name = "%s %s" % [affix["name"], item_name]
		else:
			item_name = "%s %s" % [item_name, affix["name"]]
	return item_name


static func _available(entries: Array, item_level: int) -> Array:
	return entries.filter(func(entry: Dictionary) -> bool:
		return int(entry.get("min_level", 1)) <= item_level
	)


static func _pick_weighted(entries: Array, rng: RandomNumberGenerator) -> Dictionary:
	if entries.is_empty():
		return {}
	var weights: PackedFloat32Array = []
	for entry: Dictionary in entries:
		weights.append(float(entry.get("weight", 1.0)))
	return entries[rng.rand_weighted(weights)]

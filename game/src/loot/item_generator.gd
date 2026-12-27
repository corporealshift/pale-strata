class_name ItemGenerator
extends RefCounted
## Rolls items from items.json + affixes.json. Pure apart from the RNG passed in.
##
## Item: { base_id, slot, rarity, item_level, name, unique_id,
##         modifiers: [{ key, value, skill_tag?, source: "base" | "unique" | affix_id }] }


## Item-level scaling: base/unique flat stats scale strongly with ilvl (+30%/lvl + gentle curve);
## affixes already climb through higher tiers so they scale more gently (+12%/lvl) to avoid double-dipping.
const BASE_FLAT_GROWTH: float = 0.30
const BASE_FLAT_QUAD: float = 0.02
const AFFIX_FLAT_GROWTH: float = 0.12
const PCT_GROWTH_PER_LEVEL: float = 0.12
const SCALED_FLAT_KEYS: Array[String] = [
	"damage_flat", "max_health", "max_energy", "might", "dexterity", "resonance", "grit",
	"health_on_hit", "health_on_kill", "energy_on_kill",
]
const SCALED_PCT_KEYS: Array[String] = [
	"damage_pct", "max_health_pct", "max_energy_pct", "energy_regen_pct",
	"crit_chance", "crit_damage", "damage_taken_pct", "move_speed_pct",
	"cooldown_pct", "light_radius_pct",
]


static func make_starter_pick() -> Dictionary:
	var base: Dictionary = DataLoader.item_bases_by_id.get("survey_pick", {})
	if base.is_empty():
		return {}
	return _make_item(base, "normal", 1)


static func roll(item_level: int, rng: RandomNumberGenerator, forced_rarity: String = "") -> Dictionary:
	var rarity := forced_rarity
	if rarity.is_empty():
		rarity = String(_pick_weighted(DataLoader.rarities_by_id.values(), rng)["id"])

	if rarity == "unique":
		var unique := _pick_weighted(_available(DataLoader.uniques_by_id.values(), item_level), rng)
		if not unique.is_empty():
			return _make_unique(unique, item_level)
		rarity = "rare"

	var base := _pick_base_for_level(_available(DataLoader.item_bases_by_id.values(), item_level), rng)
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
		copy["value"] = _scale_value(String(copy["key"]), float(copy["value"]), int(item["item_level"]))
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
	# Bias strongly toward higher unlocked tiers so deeper drops roll meaningfully stronger affixes.
	var tier_weights: PackedFloat32Array = []
	for ti in range(tiers.size()):
		tier_weights.append(pow(2.4, float(ti)))
	var tier: Dictionary = tiers[rng.rand_weighted(tier_weights)]
	var value := snappedf(rng.randf_range(float(tier["min"]), float(tier["max"])), float(affix["step"]))
	var modifier := {
		"key": String(affix["key"]),
		"value": _scale_value(String(affix["key"]), value, item_level, true),
		"source": String(affix["id"]),
	}
	if affix.has("skill_tag"):
		modifier["skill_tag"] = String(affix["skill_tag"])
	return modifier


static func _scale_value(key: String, value: float, item_level: int, is_affix: bool = false) -> float:
	var lv := maxf(0.0, float(item_level - 1))
	if SCALED_FLAT_KEYS.has(key):
		var mult := (1.0 + AFFIX_FLAT_GROWTH * lv) if is_affix else (1.0 + BASE_FLAT_GROWTH * lv + BASE_FLAT_QUAD * lv * lv)
		return maxf(1.0, roundf(value * mult))
	if SCALED_PCT_KEYS.has(key):
		var p_growth := PCT_GROWTH_PER_LEVEL * (0.55 if is_affix else 1.0)
		var scaled := snappedf(value * (1.0 + p_growth * lv), 0.01)
		match key:
			"crit_chance":
				return minf(0.18, scaled)
			"damage_taken_pct":
				return maxf(-0.25, scaled)
			"cooldown_pct":
				return maxf(-0.16, scaled)
			"move_speed_pct":
				return minf(0.28, scaled)
		return scaled
	return value


static func _pick_base_for_level(entries: Array, rng: RandomNumberGenerator) -> Dictionary:
	if entries.is_empty():
		return {}
	var weights: PackedFloat32Array = []
	for entry: Dictionary in entries:
		var ml := float(entry.get("min_level", 1))
		weights.append(float(entry.get("weight", 1.0)) * (1.0 + 0.35 * (ml - 1.0)))
	return entries[rng.rand_weighted(weights)]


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

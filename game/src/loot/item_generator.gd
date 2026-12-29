class_name ItemGenerator
extends RefCounted
## Rolls items from items.json + affixes.json, using only the RNG passed in. The one outside
## influence is the player's relic_find_pct, which makes unforced relics more common.
##
## Item: { base_id, slot, rarity, item_level, name, unique_id, set_id, flavor, visual_seed,
##         modifiers: [{ key, value, skill_tag?, source: "base" | "unique" | affix_id }] }
## visual_seed (0 to 2^32 - 1) is fixed for the life of the item; 3D gear is built from it.
## set_id and flavor are "" for items that have none. Set pieces have rarity "unique".


## Item-level scaling: base/unique flat stats scale strongly with ilvl (+30%/lvl + gentle curve);
## affixes already climb through higher tiers so they scale more gently (+12%/lvl) to avoid double-dipping.
## The affix tiers and base tables are tuned and tested for levels 1..16, so drops from deep
## floors clamp here instead of running past the range anyone validated.
const MAX_ITEM_LEVEL: int = 16
const BASE_FLAT_GROWTH: float = 0.30
const BASE_FLAT_QUAD: float = 0.02
const AFFIX_FLAT_GROWTH: float = 0.12
const PCT_GROWTH_PER_LEVEL: float = 0.12
const SCALED_FLAT_KEYS: Array[String] = [
	"damage_flat", "max_health", "max_energy", "might", "dexterity", "resonance", "grit",
	"health_on_hit", "health_on_kill", "energy_on_kill",
]
# damage_taken_pct is left out on purpose: three deep pieces would reach the 80% limit.
const SCALED_PCT_KEYS: Array[String] = [
	"damage_pct", "max_health_pct", "max_energy_pct", "energy_regen_pct",
	"crit_chance", "crit_damage", "move_speed_pct",
	"cooldown_pct", "light_radius_pct",
]


## The item level a floor's drops roll at: the strata curve, capped at MAX_ITEM_LEVEL.
static func level_for_floor(floor_number: int) -> int:
	var config := StratumGenerator.get_config()
	var level := int(config["item_level_base"]) + int(config["item_level_per_floor"]) * maxi(0, floor_number - 1)
	return clampi(level, 1, MAX_ITEM_LEVEL)


static func make_starter_pick() -> Dictionary:
	return _make_starter("survey_pick")


## The weapon a class begins with, and the spare it can take from the Guild rack.
static func make_starter_weapon(class_id: String) -> Dictionary:
	return _make_starter(String(DataLoader.get_class_def(class_id).get("starter_weapon", "survey_pick")))


static func _make_starter(base_id: String) -> Dictionary:
	var base: Dictionary = DataLoader.item_bases_by_id.get(base_id, {})
	if base.is_empty():
		return {}
	var item := _make_item(base, "normal", 1)
	# Guild issue: every starter weapon of a kind looks the same.
	item["visual_seed"] = _seed_from(["starter", base_id])
	return item


## Completes items made before these fields existed, or by code that does not set them
## (Crucible fusions). Loaded saves also need it, because JSON turns the seed into a float.
static func fill_identity(item: Dictionary) -> void:
	if item.has("visual_seed"):
		item["visual_seed"] = int(item["visual_seed"])
	else:
		item["visual_seed"] = _seed_from([item.get("base_id", ""), item.get("name", ""), int(item.get("uid", 0))])
	if item.has(ItemServices.TEMPER_KEY):
		item[ItemServices.TEMPER_KEY] = ItemServices.get_temper(item)
	var unique: Dictionary = DataLoader.uniques_by_id.get(item.get("unique_id", ""), {})
	item["set_id"] = String(unique.get("set_id", ""))
	item["flavor"] = String(unique.get("lore", ""))


static func _seed_from(parts: Array) -> int:
	return hash(parts) & 0xFFFFFFFF


static func roll(item_level: int, rng: RandomNumberGenerator, forced_rarity: String = "") -> Dictionary:
	var rarity := forced_rarity
	if rarity.is_empty():
		rarity = _roll_rarity(rng)

	if rarity == "unique":
		var unique := _pick_weighted(_available(DataLoader.uniques_by_id.values(), item_level), rng)
		if not unique.is_empty():
			var relic := _make_unique(unique, item_level)
			relic["visual_seed"] = rng.randi()
			return relic
		rarity = "rare"

	var base := _pick_base_for_level(_available(DataLoader.item_bases_by_id.values(), item_level), rng)
	var item := _make_item(base, rarity, item_level)
	var affixes := _roll_affixes(String(base["slot"]), DataLoader.rarities_by_id[rarity], item_level, rng)
	for affix in affixes:
		item["modifiers"].append(_roll_modifier(affix, item_level, rng))
	item["name"] = _make_name(String(base["name"]), rarity, affixes, rng)
	item["visual_seed"] = rng.randi()
	return item


static func _roll_rarity(rng: RandomNumberGenerator) -> String:
	var ids: Array[String] = []
	var weights: PackedFloat32Array = []
	for rarity: Dictionary in DataLoader.rarities_by_id.values():
		ids.append(rarity["id"])
		var bonus := GameState.get_modifier("relic_find_pct") if rarity["id"] == "unique" else 0.0
		weights.append(float(rarity["weight"]) * (1.0 + bonus))
	return ids[rng.rand_weighted(weights)]


static func _make_item(base: Dictionary, rarity: String, item_level: int) -> Dictionary:
	var item := {
		"base_id": String(base["id"]),
		"slot": String(base["slot"]),
		"rarity": rarity,
		"item_level": item_level,
		"name": String(base["name"]),
		"unique_id": "",
		"set_id": "",
		"flavor": "",
		"visual_seed": 0,
		"modifiers": [],
	}
	_append_fixed(item, base, "base")
	return item


static func make_unique(unique_id: String, item_level: int, rng: RandomNumberGenerator = null) -> Dictionary:
	var unique: Dictionary = DataLoader.uniques_by_id.get(unique_id, {})
	if unique.is_empty():
		return {}
	var item := _make_unique(unique, item_level)
	if rng != null:
		item["visual_seed"] = rng.randi()
	else:
		item["visual_seed"] = _seed_from(["unique", unique_id, item_level])
	return item


static func _make_unique(unique: Dictionary, item_level: int) -> Dictionary:
	var item := _make_item(DataLoader.item_bases_by_id[unique["base_id"]], "unique", item_level)
	item["name"] = String(unique["name"])
	item["unique_id"] = String(unique["id"])
	item["set_id"] = String(unique.get("set_id", ""))
	item["flavor"] = String(unique.get("lore", ""))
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
	# A relic's drawback stays as written, or it would outgrow the relic on deep floors.
	if not ItemText.is_improvement(key, value):
		return value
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

class_name ItemServices
extends RefCounted
## What the camp's specialists do to a single item. Tallow tempers it (+1 to +3) and Old Wen
## rerolls one of its affixes. Prices and strengths come from camp_services.json.
##
## Tempering is stored only as item["temper_level"]; its bonus is worked out from the item's
## base stats whenever it is needed, so ascending or reforging can never lose or double it.

const TEMPER_KEY := "temper_level"
## The base stat a temper strengthens, first match wins. Weapons always start with damage.
const ARMOR_CORE_KEYS: Array[String] = ["max_health", "damage_flat", "max_energy", "damage_pct"]


# --- Tempering ------------------------------------------------------------------------

static func max_temper() -> int:
	return int(DataLoader.camp_services.get("temper", {}).get("max_level", 3))


static func get_temper(item: Dictionary) -> int:
	return clampi(int(item.get(TEMPER_KEY, 0)), 0, max_temper())


## The base modifier that tempering improves, or {} for an item without one.
static func get_core_modifier(item: Dictionary) -> Dictionary:
	var keys: Array[String] = ARMOR_CORE_KEYS
	if String(item.get("slot", "")) == "weapon":
		keys = ["damage_flat"]
	var first: Dictionary = {}
	for key in keys:
		for modifier: Dictionary in item.get("modifiers", []):
			if String(modifier.get("source", "")) != "base":
				continue
			if String(modifier["key"]) == key:
				return modifier
			if first.is_empty() and ItemText.is_improvement(String(modifier["key"]), float(modifier["value"])):
				first = modifier
	return first


## What an item gains from being tempered `level` times (its own level by default).
static func get_temper_modifiers(item: Dictionary, level: int = -1) -> Array[Dictionary]:
	var ranks := get_temper(item) if level < 0 else clampi(level, 0, max_temper())
	var result: Array[Dictionary] = []
	var core := get_core_modifier(item)
	if ranks <= 0 or core.is_empty():
		return result
	var config: Dictionary = DataLoader.camp_services.get("temper", {})
	var pct := float(config.get("weapon_pct", 0.10)) if String(item.get("slot", "")) == "weapon" else float(config.get("armor_pct", 0.12))
	var value := float(core["value"]) * pct * ranks
	if ItemGenerator.SCALED_FLAT_KEYS.has(String(core["key"])):
		# Even a plain starter weapon has to feel each heat.
		value = maxf(float(ranks), roundf(value))
	var modifier := {"key": String(core["key"]), "value": value, "source": "temper"}
	if core.has("skill_tag"):
		modifier["skill_tag"] = String(core["skill_tag"])
	result.append(modifier)
	return result


## { gold, shards } for the next rank.
static func get_temper_cost(item: Dictionary) -> Dictionary:
	var config: Dictionary = DataLoader.camp_services.get("temper", {})
	var next := get_temper(item) + 1
	return {
		"gold": int(config.get("gold_per_level", 45)) * next + int(config.get("gold_per_item_level", 6)) * int(item.get("item_level", 1)),
		"shards": int(config.get("shards_per_level", 3)) * next,
	}


## "" when the item can be tempered now, otherwise a short reason for the UI.
static func can_temper(item: Dictionary) -> String:
	if item.is_empty() or get_core_modifier(item).is_empty():
		return "Nothing to temper"
	if get_temper(item) >= max_temper():
		return "Fully tempered"
	return _missing_payment(get_temper_cost(item))


static func temper(uid: int) -> bool:
	var item := GameState.inventory.find_any(uid)
	if not can_temper(item).is_empty():
		return false
	_pay(get_temper_cost(item))
	item[TEMPER_KEY] = get_temper(item) + 1
	_finish(uid)
	return true


# --- Reforging --------------------------------------------------------------------------

## Indexes of the modifiers a reforge may replace. Base stats are part of the object, and a
## relic's drawback is part of its bargain, so both stay.
static func get_reforgeable(item: Dictionary) -> Array[int]:
	var result: Array[int] = []
	var modifiers: Array = item.get("modifiers", [])
	for i in range(modifiers.size()):
		var modifier: Dictionary = modifiers[i]
		if (
			String(modifier.get("source", "")) != "base"
			and ItemText.is_improvement(String(modifier["key"]), float(modifier["value"]))
		):
			result.append(i)
	return result


static func get_reforge_cost(item: Dictionary) -> Dictionary:
	var config: Dictionary = DataLoader.camp_services.get("reforge", {})
	return {
		"gold": int(config.get("gold_base", 30)) + int(config.get("gold_per_item_level", 6)) * int(item.get("item_level", 1)),
		"shards": int(config.get("shards", {}).get(String(item.get("rarity", "")), 5)),
	}


static func can_reforge(item: Dictionary) -> String:
	if item.is_empty() or not String(item.get("rarity", "")) in ["magic", "rare", "unique"]:
		return "Only magic gear and better"
	if get_reforgeable(item).is_empty():
		return "No affix to reforge"
	return _missing_payment(get_reforge_cost(item))


## Affixes that could stand in for the modifier at `index`: right slot, unlocked at this item
## level, same prefix/suffix side as the one it replaces, and no key the item already has.
static func get_reforge_pool(item: Dictionary, index: int) -> Array:
	var modifiers: Array = item["modifiers"]
	var old: Dictionary = DataLoader.affixes_by_id.get(String(modifiers[index].get("source", "")), {})
	var old_id := ItemText.modifier_id(modifiers[index])
	var keys: Dictionary = {}
	var ids: Dictionary = {old_id: true}
	for i in range(modifiers.size()):
		if i != index and String(modifiers[i].get("source", "")) != "base":
			keys[String(modifiers[i]["key"])] = true
			ids[ItemText.modifier_id(modifiers[i])] = true
	var fitting := DataLoader.affixes_by_id.values().filter(func(affix: Dictionary) -> bool:
		return (
			affix["slots"].has(item["slot"])
			and int(affix["tiers"][0]["min_level"]) <= int(item["item_level"])
			and (old.is_empty() or affix["type"] == old["type"])
			and not ids.has(ItemText.modifier_id(affix))
		)
	)
	return fitting.filter(func(affix: Dictionary) -> bool: return not keys.has(String(affix["key"])))


## Replaces one random affix. Returns { item, before, after } with player-facing lines, or {}.
static func reforge(uid: int, rng: RandomNumberGenerator) -> Dictionary:
	var item := GameState.inventory.find_any(uid)
	if not can_reforge(item).is_empty():
		return {}
	var choices := get_reforgeable(item).filter(func(i: int) -> bool: return not get_reforge_pool(item, i).is_empty())
	if choices.is_empty():
		return {}
	var index: int = choices[rng.randi_range(0, choices.size() - 1)]
	var affix := ItemGenerator._pick_weighted(get_reforge_pool(item, index), rng)
	var old: Dictionary = item["modifiers"][index]
	var fresh := ItemGenerator._roll_modifier(affix, int(item["item_level"]), rng)
	_pay(get_reforge_cost(item))
	item["modifiers"][index] = fresh
	_rename_magic_item(item)
	_finish(uid)
	return {
		"item": item,
		"before": ItemText.describe(ItemText.modifier_id(old), float(old["value"])),
		"after": ItemText.describe(ItemText.modifier_id(fresh), float(fresh["value"])),
	}


## Magic gear is named after its affixes, so the name follows them.
static func _rename_magic_item(item: Dictionary) -> void:
	if item["rarity"] != "magic":
		return
	var affixes: Array[Dictionary] = []
	for modifier: Dictionary in item["modifiers"]:
		var affix: Dictionary = DataLoader.affixes_by_id.get(String(modifier.get("source", "")), {})
		if not affix.is_empty():
			affixes.append(affix)
	var prefix := ""
	for made: String in ["Ascended ", "Forged "]:
		if String(item["name"]).begins_with(made):
			prefix = made
	var base_name := String(DataLoader.item_bases_by_id[item["base_id"]]["name"])
	item["name"] = prefix + ItemGenerator._make_name(base_name, "magic", affixes, RandomNumberGenerator.new())


# --- Payment ----------------------------------------------------------------------------

static func _missing_payment(cost: Dictionary) -> String:
	if GameState.gold < int(cost["gold"]):
		return "Need %dg" % int(cost["gold"])
	if GameState.inventory.shards < int(cost["shards"]):
		return "Need %d Shards" % int(cost["shards"])
	return ""


static func _pay(cost: Dictionary) -> void:
	GameState.gold -= int(cost["gold"])
	GameState.inventory.shards -= int(cost["shards"])


static func _finish(uid: int) -> void:
	if GameState.inventory.is_equipped(uid):
		GameState.refresh_gear_stats()
	GameState.inventory.changed.emit()
	GameState.gold_changed.emit()

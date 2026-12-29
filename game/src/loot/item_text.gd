class_name ItemText
extends RefCounted
## Player-facing text and comparison helpers for items and modifiers.

## Emerald for set pieces, and for the set bonuses that are active.
const SET_COLOR := Color(0.36, 0.86, 0.58)

## key -> what follows the signed number
const FLAT_LABELS: Dictionary = {
	"might": "Might",
	"dexterity": "Dexterity",
	"resonance": "Resonance",
	"grit": "Grit",
	"damage_flat": "base skill damage",
	"max_health": "maximum health",
	"max_energy": "maximum energy",
	"health_on_hit": "health per hit",
	"health_on_kill": "health per kill",
	"energy_on_kill": "energy per kill",
	"energy_on_hit": "energy per hit",
	"effect_count": "extra bolts, jumps, waves or charges",
	"effect_seconds": "seconds longer",
	"instant_arm": "charges arm at once",
}
const PERCENT_LABELS: Dictionary = {
	"crit_chance": "critical chance",
	"crit_damage": "critical damage",
	"max_health_pct": "maximum health",
	"max_energy_pct": "maximum energy",
	"energy_regen_pct": "energy regeneration",
	"cooldown_pct": "skill cooldowns",
	"damage_taken_pct": "damage taken",
	"move_speed_pct": "movement speed",
	"light_radius_pct": "light radius",
	"skill_xp_pct": "skill XP",
	"relic_find_pct": "chance of finding relics",
	"salvage_pct": "shards from salvage",
	"tonic_duration_pct": "tonic duration",
	"energy_cost_pct": "skill energy costs",
	"xp_pct": "experience",
	"gold_find_pct": "gold found",
	"shard_find_pct": "shards found",
	"range_pct": "reach",
	"execute_pct": "damage to staggered or half-dead foes",
	"slow_on_hit": "slow on hit",
	"sunder_on_hit": "armor sundered on hit",
	"bleed_on_hit": "of the hit again as bleeding",
	"echo": "of the hit repeated a moment later",
}
const LOWER_IS_BETTER: Array[String] = ["cooldown_pct", "damage_taken_pct", "energy_cost_pct"]


## "key", "key:skill_tag" or "key@skill_id"
static func modifier_id(modifier: Dictionary) -> String:
	var key := String(modifier.get("key", ""))
	if modifier.has("skill_tag"):
		key += ":" + String(modifier["skill_tag"])
	elif modifier.has("skill"):
		key += "@" + String(modifier["skill"])
	return key


static func describe(id: String, value: float) -> String:
	if id.contains("@"):
		var skill_name := String(DataLoader.get_skill_def(id.get_slice("@", 1)).get("name", "?"))
		var plain := id.get_slice("@", 0)
		return "%s: %s" % [skill_name, "%+d%% damage" % roundi(value * 100.0) if plain == "damage_pct" else describe(plain, value)]
	var key := id.get_slice(":", 0)
	var tag := id.get_slice(":", 1).capitalize() if id.contains(":") else ""
	match key:
		"damage_pct":
			return "%+d%% %s damage" % [roundi(value * 100.0), tag if tag else "skill"]
		"skill_rank":
			return "%+d to %s skill ranks" % [roundi(value), tag if tag else "all"]
		"guard_seconds":
			return "%+.1fs guard duration" % value
	if PERCENT_LABELS.has(key):
		return "%+d%% %s%s" % [roundi(value * 100.0), PERCENT_LABELS[key], " (%s)" % tag if tag else ""]
	return "%+d %s%s" % [roundi(value), FLAT_LABELS.get(key, key), " (%s)" % tag if tag else ""]


static func is_improvement(id: String, delta: float) -> bool:
	return (delta < 0.0) == LOWER_IS_BETTER.has(id.get_slice("@", 0).get_slice(":", 0))


## Summed modifiers of one item: modifier id -> value. An empty item gives an empty result.
static func totals(item: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for modifier: Dictionary in item.get("modifiers", []) + ItemServices.get_temper_modifiers(item):
		var id := modifier_id(modifier)
		result[id] = float(result.get(id, 0.0)) + float(modifier["value"])
	if item.has("enchantment") and item["enchantment"] is Dictionary:
		var emod: Dictionary = item["enchantment"].get("modifier", {})
		if not emod.is_empty():
			var eid := modifier_id(emod)
			result[eid] = float(result.get(eid, 0.0)) + float(emod["value"])
	return result


## Non-zero differences when swapping `from` for `to`: modifier id -> delta
static func compare(from: Dictionary, to: Dictionary) -> Dictionary:
	var deltas := totals(to)
	var old := totals(from)
	for id: String in old:
		deltas[id] = float(deltas.get(id, 0.0)) - float(old[id])
	for id: String in deltas.keys():
		if absf(deltas[id]) < 0.0001:
			deltas.erase(id)
	return deltas


## Crisp labels for the one-line vs-equipped strip on the gear page.
const SHORT_LABELS: Dictionary = {
	"damage_flat": "DMG",
	"max_health": "HP",
	"max_energy": "EN",
	"might": "MGT",
	"dexterity": "DEX",
	"resonance": "RES",
	"grit": "GRIT",
	"crit_chance": "CRIT",
	"crit_damage": "CRIT DMG",
	"energy_regen_pct": "EN REGEN",
	"move_speed_pct": "SPEED",
	"health_on_hit": "HP/HIT",
	"health_on_kill": "HP/KILL",
	"energy_on_hit": "EN/HIT",
	"energy_on_kill": "EN/KILL",
	"damage_pct": "SKILL DMG",
	"cooldown_pct": "CDR",
	"damage_taken_pct": "DMG TAKEN",
	"light_radius_pct": "LIGHT",
}


## One compact comparison strip vs. worn gear: [{ text, good }], e.g. DMG +14 / HP -18 / CRIT +4%.
## Empty when the two items differ in nothing.
static func delta_strip(worn: Dictionary, candidate: Dictionary) -> Array[Dictionary]:
	var strips: Array[Dictionary] = []
	var deltas := compare(worn, candidate)
	for id: String in deltas:
		var key: String = id.get_slice("@", 0).get_slice(":", 0)
		var label: String = SHORT_LABELS.get(key, key.to_upper().substr(0, 7))
		var value := "%+d%%" % roundi(float(deltas[id]) * 100.0) if PERCENT_LABELS.has(key) or key == "damage_pct" else "%+d" % roundi(float(deltas[id]))
		strips.append({"text": "%s %s" % [label, value], "good": is_improvement(id, deltas[id])})
	return strips


## "Breach Maul +2"
static func display_name(item: Dictionary) -> String:
	var temper := ItemServices.get_temper(item)
	return "%s +%d" % [item["name"], temper] if temper > 0 else String(item["name"])


static func rarity_color(item: Dictionary) -> Color:
	if not String(item.get("set_id", "")).is_empty():
		return SET_COLOR
	return Color(String(DataLoader.rarities_by_id[item["rarity"]]["color_hex"]))


static func salvage_value(item: Dictionary) -> int:
	var shards := float(DataLoader.rarities_by_id[item["rarity"]]["salvage_shards"])
	return roundi(shards * (1.0 + GameState.get_modifier("salvage_pct")))


static func rarity_name(item: Dictionary) -> String:
	if not String(item.get("set_id", "")).is_empty():
		return "Set Relic"
	return String(DataLoader.rarities_by_id[item["rarity"]]["name"])


## Lines describing the set an item belongs to, for the gear worn in `equipped`:
## [{ text, active }]. Empty for items outside a set.
static func set_lines(item: Dictionary, equipped: Dictionary) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	var set_def: Dictionary = DataLoader.sets_by_id.get(item.get("set_id", ""), {})
	if set_def.is_empty():
		return lines
	var status := SetBonuses.get_status(set_def, equipped)
	lines.append({"text": "%s  (%d/%d)" % [set_def["name"], status["count"], status["total"]], "active": int(status["count"]) > 0})
	for bonus: Dictionary in status["bonuses"]:
		var parts: PackedStringArray = []
		for modifier: Dictionary in bonus["modifiers"]:
			parts.append(describe(modifier_id(modifier), float(modifier["value"])))
		lines.append({
			"text": "(%d/%d)  %s" % [int(bonus["pieces"]), status["total"], ", ".join(parts)],
			"active": bonus["active"],
		})
	return lines


## "Level 3 Rare Breach Maul  ·  Weapon"
static func type_line(item: Dictionary) -> String:
	var base := "Level %d %s %s  ·  %s" % [
		int(item["item_level"]),
		rarity_name(item),
		DataLoader.item_bases_by_id[item["base_id"]]["name"],
		DataLoader.item_slot_names[item["slot"]],
	]
	if String(item.get("slot", "")) == "weapon":
		base += "\n%s" % String(WeaponProfiles.get_profile(String(item.get("base_id", ""))).get("summary", ""))
	if item.has("enchantment") and item["enchantment"] is Dictionary:
		base += "  ·  ✦ %s" % String(item["enchantment"].get("name", "Enchanted"))
	if ItemServices.get_temper(item) > 0:
		base += "\nTempered +%d" % ItemServices.get_temper(item)
	return base

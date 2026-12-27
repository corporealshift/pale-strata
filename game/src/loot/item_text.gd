class_name ItemText
extends RefCounted
## Player-facing text and comparison helpers for items and modifiers.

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
}
const LOWER_IS_BETTER: Array[String] = ["cooldown_pct", "damage_taken_pct"]


## "key" or "key:skill_tag"
static func modifier_id(modifier: Dictionary) -> String:
	var key := String(modifier.get("key", ""))
	if modifier.has("skill_tag"):
		key += ":" + String(modifier["skill_tag"])
	return key


static func describe(id: String, value: float) -> String:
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
		return "%+d%% %s" % [roundi(value * 100.0), PERCENT_LABELS[key]]
	return "%+d %s" % [roundi(value), FLAT_LABELS.get(key, key)]


static func is_improvement(id: String, delta: float) -> bool:
	return (delta < 0.0) == LOWER_IS_BETTER.has(id.get_slice(":", 0))


## Summed modifiers of one item: modifier id -> value. An empty item gives an empty result.
static func totals(item: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for modifier: Dictionary in item.get("modifiers", []):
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


static func rarity_color(item: Dictionary) -> Color:
	return Color(String(DataLoader.rarities_by_id[item["rarity"]]["color_hex"]))


static func salvage_value(item: Dictionary) -> int:
	return int(DataLoader.rarities_by_id[item["rarity"]]["salvage_shards"])


## "Level 3 Rare Breach Maul  ·  Weapon"
static func type_line(item: Dictionary) -> String:
	var base := "Level %d %s %s  ·  %s" % [
		int(item["item_level"]),
		DataLoader.rarities_by_id[item["rarity"]]["name"],
		DataLoader.item_bases_by_id[item["base_id"]]["name"],
		DataLoader.item_slot_names[item["slot"]],
	]
	if String(item.get("slot", "")) == "weapon":
		base += "\n%s" % String(WeaponProfiles.get_profile(String(item.get("base_id", ""))).get("summary", ""))
	if item.has("enchantment") and item["enchantment"] is Dictionary:
		base += "  ·  ✦ %s" % String(item["enchantment"].get("name", "Enchanted"))
	return base

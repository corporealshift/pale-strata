extends Node
## Loads static JSON definitions from res://data/ (clean boundary for future rho integration).

var classes_by_id: Dictionary = {}
var skills_by_id: Dictionary = {}
var regions_by_id: Dictionary = {}
var perks_by_id: Dictionary = {}
var item_slots: Array[String] = []
var item_slot_names: Dictionary = {}
var rarities_by_id: Dictionary = {}
var rare_names: Dictionary = {}
var item_bases_by_id: Dictionary = {}
var uniques_by_id: Dictionary = {}
var sets_by_id: Dictionary = {}
var affixes_by_id: Dictionary = {}
var enchantments_by_id: Dictionary = {}
var tonics_by_id: Dictionary = {}
## Elites, bosses, cursed chests and floor anomalies
var encounters: Dictionary = {}
var camp_rumors: Dictionary = {}
## Prices and effects of the specialists' services
var camp_services: Dictionary = {}
var blessings_by_id: Dictionary = {}

# speaker -> how many lines they have said, so they work through what they have to say
var _dialogue_turns: Dictionary = {}

## Every modifier key the simulation understands. Generated content (rho) that uses
## anything else is reported at load instead of silently doing nothing.
const MODIFIER_KEYS: Array[String] = [
	"damage_pct", "crit_chance", "crit_damage", "cooldown_pct",
	"max_health_pct", "max_energy_pct", "energy_regen_pct", "damage_taken_pct",
	"might", "dexterity", "resonance", "grit",
	"damage_flat", "skill_rank", "max_health", "max_energy", "health_on_hit", "light_radius_pct",
	"move_speed_pct", "guard_seconds", "health_on_kill", "energy_on_kill", "skill_xp_pct",
	"energy_on_hit", "relic_find_pct", "salvage_pct", "tonic_duration_pct",
	"energy_cost_pct", "xp_pct", "gold_find_pct", "shard_find_pct",
]


func _ready() -> void:
	reload_all()


func reload_all() -> void:
	classes_by_id.clear()
	skills_by_id.clear()
	regions_by_id.clear()
	perks_by_id.clear()
	_load_items()

	var classes_doc := _load_json("res://data/classes.json")
	for entry in classes_doc.get("classes", []):
		classes_by_id[String(entry["id"])] = entry

	var skills_doc := _load_json("res://data/skills.json")
	for entry in skills_doc.get("skills", []):
		skills_by_id[String(entry["id"])] = entry
	_validate_classes()

	var strata_doc := _load_json("res://data/strata.json")
	for entry in strata_doc.get("regions", []):
		regions_by_id[String(entry["id"])] = entry

	var perks_doc := _load_json("res://data/perks.json")
	for entry in perks_doc.get("perks", []):
		perks_by_id[String(entry["id"])] = entry
	_validate_perks()

	encounters = _load_json("res://data/encounters.json")
	for anomaly: Dictionary in encounters.get("anomalies", {}).get("kinds", []):
		_validate_modifiers(String(anomaly["id"]), anomaly["modifiers"])

	enchantments_by_id.clear()
	var ench_doc := _load_json("res://data/enchantments.json")
	for entry in ench_doc.get("enchantments", []):
		enchantments_by_id[String(entry["id"])] = entry
		_validate_modifiers(String(entry["id"]), [entry.get("modifier", {})])

	tonics_by_id.clear()
	var tonic_doc := _load_json("res://data/tonics.json")
	for entry in tonic_doc.get("tonics", []):
		tonics_by_id[String(entry["id"])] = entry
		_validate_modifiers(String(entry["id"]), entry.get("modifiers", []))

	camp_services = _load_json("res://data/camp_services.json")
	blessings_by_id.clear()
	for entry in camp_services.get("blessings", []):
		blessings_by_id[String(entry["id"])] = entry
		_validate_modifiers(String(entry["id"]), entry.get("modifiers", []))

	camp_rumors = _load_json("res://data/camp_rumors.json")
	_dialogue_turns.clear()


func get_class_def(class_id: String) -> Dictionary:
	return classes_by_id.get(class_id, {})


func get_skill_def(skill_id: String) -> Dictionary:
	return skills_by_id.get(skill_id, {})


func get_region_def(region_id: String) -> Dictionary:
	return regions_by_id.get(region_id, {})


func get_stratum_def(region_id: String, stratum_id: String) -> Dictionary:
	for stratum: Dictionary in get_region_def(region_id).get("strata", []):
		if stratum["id"] == stratum_id:
			return stratum
	return {}


func get_perk_def(perk_id: String) -> Dictionary:
	return perks_by_id.get(perk_id, {})


func get_enchantment_def(ench_id: String) -> Dictionary:
	return enchantments_by_id.get(ench_id, {})


func get_tonic_def(tonic_id: String) -> Dictionary:
	return tonics_by_id.get(tonic_id, {})


func get_blessing_def(blessing_id: String) -> Dictionary:
	return blessings_by_id.get(blessing_id, {})


## What a camp or town character says next: "" if they have nothing for this act and place.
## speaker is a key of camp_rumors.json "speakers"; zone is town, camp, overworld or dungeon.
func get_dialogue(speaker: String, act_id: String, zone: String) -> String:
	var fitting := get_ambient_lines(speaker, act_id, zone)
	if fitting.is_empty():
		return ""
	var turn := int(_dialogue_turns.get(speaker, 0))
	_dialogue_turns[speaker] = turn + 1
	return fitting[turn % fitting.size()]


## Everything a speaker, or a group of townsfolk from "ambient", could say here and now.
func get_ambient_lines(speaker: String, act_id: String, zone: String) -> Array[String]:
	var fitting: Array[String] = []
	var lines: Array = camp_rumors.get("ambient", {}).get(speaker, [])
	for line: Dictionary in lines + camp_rumors.get("speakers", {}).get(speaker, {}).get("lines", []):
		if (not line.has("acts") or line["acts"].has(act_id)) and (not line.has("zones") or line["zones"].has(zone)):
			fitting.append(line["text"])
	return fitting


func _validate_classes() -> void:
	for class_id: String in classes_by_id:
		var entry: Dictionary = classes_by_id[class_id]
		for skill_id: String in [entry.get("primary_skill", "")] + entry.get("starting_skills", []):
			if not skills_by_id.has(skill_id):
				push_error("DataLoader: class '%s' has unknown skill '%s'" % [class_id, skill_id])
		var weapon: Dictionary = item_bases_by_id.get(entry.get("starter_weapon", ""), {})
		if weapon.get("slot", "") != "weapon":
			push_error("DataLoader: class '%s' needs a starter_weapon that is a weapon" % class_id)
		for base_id: String in entry.get("recommended_armor", []):
			if not item_bases_by_id.has(base_id):
				push_error("DataLoader: class '%s' recommends unknown armor '%s'" % [class_id, base_id])


func _validate_perks() -> void:
	for perk_id: String in perks_by_id:
		var perk: Dictionary = perks_by_id[perk_id]
		_validate_modifiers(perk_id, perk.get("modifiers", []))
		for required: String in perk.get("requires_perks", []):
			if not perks_by_id.has(required):
				push_error("DataLoader: perk '%s' requires missing perk '%s'" % [perk_id, required])


func _load_items() -> void:
	item_slots.clear()
	item_slot_names.clear()
	for by_id: Dictionary in [rarities_by_id, item_bases_by_id, uniques_by_id, sets_by_id, affixes_by_id]:
		by_id.clear()

	var items_doc := _load_json("res://data/items.json")
	for entry in items_doc.get("slots", []):
		item_slots.append(String(entry["id"]))
		item_slot_names[String(entry["id"])] = String(entry["name"])
	for entry in items_doc.get("rarities", []):
		rarities_by_id[String(entry["id"])] = entry
	rare_names = items_doc.get("rare_names", {})
	for entry in items_doc.get("bases", []):
		item_bases_by_id[String(entry["id"])] = entry
		if not item_slots.has(String(entry.get("slot", ""))):
			push_error("DataLoader: item '%s' has an unknown slot" % entry["id"])
		_validate_modifiers(String(entry["id"]), entry.get("modifiers", []))
	for entry in items_doc.get("uniques", []):
		uniques_by_id[String(entry["id"])] = entry
		if not item_bases_by_id.has(String(entry.get("base_id", ""))):
			push_error("DataLoader: unique '%s' has an unknown base_id" % entry["id"])
		_validate_modifiers(String(entry["id"]), entry.get("modifiers", []))

	for entry in items_doc.get("sets", []):
		sets_by_id[String(entry["id"])] = entry
		for bonus: Dictionary in entry.get("bonuses", []):
			_validate_modifiers(String(entry["id"]), bonus.get("modifiers", []))
	_validate_sets()

	var affixes_doc := _load_json("res://data/affixes.json")
	for entry in affixes_doc.get("affixes", []):
		affixes_by_id[String(entry["id"])] = entry
		_validate_modifiers(String(entry["id"]), [entry])


## Every piece a set lists needs a relic that carries its set_id, and no others may.
func _validate_sets() -> void:
	var bases_by_set: Dictionary = {}
	for unique: Dictionary in uniques_by_id.values():
		if unique.has("set_id"):
			if not sets_by_id.has(unique["set_id"]):
				push_error("DataLoader: unique '%s' belongs to unknown set '%s'" % [unique["id"], unique["set_id"]])
			bases_by_set.get_or_add(unique["set_id"], []).append(unique["base_id"])
	for set_id: String in sets_by_id:
		var pieces: Array = sets_by_id[set_id].get("pieces", []).duplicate()
		var found: Array = bases_by_set.get(set_id, [])
		pieces.sort()
		found.sort()
		if pieces != found:
			push_error("DataLoader: set '%s' lists %s but its relics are %s" % [set_id, pieces, found])


func _validate_modifiers(owner_id: String, modifiers: Array) -> void:
	for modifier: Dictionary in modifiers:
		var key := String(modifier.get("key", ""))
		if not MODIFIER_KEYS.has(key):
			push_error("DataLoader: '%s' has unknown modifier key '%s'" % [owner_id, key])


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("DataLoader: missing JSON file at %s" % path)
		return {}
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("DataLoader: invalid JSON root in %s" % path)
		return {}
	return parsed

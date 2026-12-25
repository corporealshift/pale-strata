extends Node
## Loads static JSON definitions from res://data/ (clean boundary for future rho integration).

var classes_by_id: Dictionary = {}
var skills_by_id: Dictionary = {}
var regions_by_id: Dictionary = {}
var perks_by_id: Dictionary = {}

## Every modifier key the simulation understands. Generated content (rho) that uses
## anything else is reported at load instead of silently doing nothing.
const PERK_MODIFIER_KEYS: Array[String] = [
	"damage_pct", "crit_chance", "crit_damage", "cooldown_pct",
	"max_health_pct", "max_energy_pct", "energy_regen_pct", "damage_taken_pct",
	"move_speed_pct", "guard_seconds", "health_on_kill", "energy_on_kill", "skill_xp_pct",
]


func _ready() -> void:
	reload_all()


func reload_all() -> void:
	classes_by_id.clear()
	skills_by_id.clear()
	regions_by_id.clear()
	perks_by_id.clear()

	var classes_doc := _load_json("res://data/classes.json")
	for entry in classes_doc.get("classes", []):
		classes_by_id[String(entry["id"])] = entry

	var skills_doc := _load_json("res://data/skills.json")
	for entry in skills_doc.get("skills", []):
		skills_by_id[String(entry["id"])] = entry

	var strata_doc := _load_json("res://data/strata.json")
	for entry in strata_doc.get("regions", []):
		regions_by_id[String(entry["id"])] = entry

	var perks_doc := _load_json("res://data/perks.json")
	for entry in perks_doc.get("perks", []):
		perks_by_id[String(entry["id"])] = entry
	_validate_perks()


func get_class_def(class_id: String) -> Dictionary:
	return classes_by_id.get(class_id, {})


func get_skill_def(skill_id: String) -> Dictionary:
	return skills_by_id.get(skill_id, {})


func get_region_def(region_id: String) -> Dictionary:
	return regions_by_id.get(region_id, {})


func get_perk_def(perk_id: String) -> Dictionary:
	return perks_by_id.get(perk_id, {})


func _validate_perks() -> void:
	for perk_id: String in perks_by_id:
		var perk: Dictionary = perks_by_id[perk_id]
		for modifier: Dictionary in perk.get("modifiers", []):
			var key := String(modifier.get("key", ""))
			if not PERK_MODIFIER_KEYS.has(key):
				push_error("DataLoader: perk '%s' has unknown modifier key '%s'" % [perk_id, key])
		for required: String in perk.get("requires_perks", []):
			if not perks_by_id.has(required):
				push_error("DataLoader: perk '%s' requires missing perk '%s'" % [perk_id, required])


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

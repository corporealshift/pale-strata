extends Node
## Loads static JSON definitions from res://data/ (clean boundary for future rho integration).

var classes_by_id: Dictionary = {}
var skills_by_id: Dictionary = {}
var regions_by_id: Dictionary = {}


func _ready() -> void:
	reload_all()


func reload_all() -> void:
	classes_by_id.clear()
	skills_by_id.clear()
	regions_by_id.clear()

	var classes_doc := _load_json("res://data/classes.json")
	for entry in classes_doc.get("classes", []):
		classes_by_id[String(entry["id"])] = entry

	var skills_doc := _load_json("res://data/skills.json")
	for entry in skills_doc.get("skills", []):
		skills_by_id[String(entry["id"])] = entry

	var strata_doc := _load_json("res://data/strata.json")
	for entry in strata_doc.get("regions", []):
		regions_by_id[String(entry["id"])] = entry


func get_class_def(class_id: String) -> Dictionary:
	return classes_by_id.get(class_id, {})


func get_skill_def(skill_id: String) -> Dictionary:
	return skills_by_id.get(skill_id, {})


func get_region_def(region_id: String) -> Dictionary:
	return regions_by_id.get(region_id, {})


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

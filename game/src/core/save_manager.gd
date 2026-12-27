class_name SaveManager
extends RefCounted
## Multi-slot JSON save/load persistence in user://saves/slot_N.json.

const SAVE_DIR := "user://saves"
const SLOT_COUNT: int = 3


static func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, clampi(slot, 1, SLOT_COUNT)]


static func save_slot(slot: int) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	GameState.active_save_slot = clampi(slot, 1, SLOT_COUNT)
	var path := slot_path(GameState.active_save_slot)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: cannot write %s" % path)
		return false
	file.store_string(JSON.stringify(GameState.to_save_dict(), "  "))
	file.close()
	return true


static func auto_save() -> bool:
	return save_slot(GameState.active_save_slot)


static func load_slot(slot: int) -> bool:
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return false
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SaveManager: corrupt JSON in %s" % path)
		return false
	GameState.active_save_slot = clampi(slot, 1, SLOT_COUNT)
	GameState.load_save_dict(parsed)
	return true


static func delete_slot(slot: int) -> void:
	var path := slot_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


static func has_any_save() -> bool:
	for s in range(1, SLOT_COUNT + 1):
		if FileAccess.file_exists(slot_path(s)):
			return true
	return false


static func get_most_recent_slot() -> int:
	var best_slot := -1
	var best_time := ""
	for s in range(1, SLOT_COUNT + 1):
		var info := get_slot_summary(s)
		if not info.is_empty():
			var ts := String(info.get("saved_at", ""))
			if best_slot < 0 or ts >= best_time:
				best_time = ts
				best_slot = s
	return best_slot


static func get_slot_summary(slot: int) -> Dictionary:
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = parsed
	var cls_id := String(d.get("active_class_id", "delver"))
	var cls_name := String(DataLoader.get_class_def(cls_id).get("name", cls_id.capitalize()))
	var fl := int(d.get("current_floor", -2))
	var fl_label := "Chalkhead Town" if fl == -2 else ("Pale Shelf Overworld" if fl == -1 else ("Delve Camp" if fl == 0 else "Stratum I · Floor %d" % fl))
	return {
		"slot": slot,
		"class_name": cls_name,
		"level": int(d.get("character_level", 1)),
		"floor": fl,
		"floor_label": fl_label,
		"gold": int(d.get("gold", 0)),
		"saved_at": String(d.get("saved_at", "")),
	}

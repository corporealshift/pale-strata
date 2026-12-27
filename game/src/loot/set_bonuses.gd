class_name SetBonuses
extends RefCounted
## Bonuses for wearing several pieces of one gear set. Sets are defined in items.json "sets";
## a relic belongs to one through its set_id. Bonuses do not scale with item level.
##
## `equipped` is Inventory.equipped: slot -> item.


## Sets with at least one worn piece, each as returned by get_status().
static func compute_active(equipped: Dictionary) -> Array[Dictionary]:
	var active: Array[Dictionary] = []
	for set_def: Dictionary in DataLoader.sets_by_id.values():
		var status := get_status(set_def, equipped)
		if int(status["count"]) > 0:
			active.append(status)
	return active


## Every modifier the worn sets grant right now, in the same form as item modifiers.
static func get_modifiers(equipped: Dictionary) -> Array[Dictionary]:
	var modifiers: Array[Dictionary] = []
	for status in compute_active(equipped):
		for bonus: Dictionary in status["bonuses"]:
			if bonus["active"]:
				modifiers.append_array(bonus["modifiers"])
	return modifiers


## { set_id, name, count, total, bonuses: [{ pieces, modifiers, active }] }
static func get_status(set_def: Dictionary, equipped: Dictionary) -> Dictionary:
	var worn: Array[String] = []
	for item: Dictionary in equipped.values():
		if item.get("set_id", "") == set_def["id"] and not worn.has(item["base_id"]):
			worn.append(item["base_id"])
	var bonuses: Array[Dictionary] = []
	for bonus: Dictionary in set_def["bonuses"]:
		var modifiers: Array[Dictionary] = []
		modifiers.assign(bonus["modifiers"])
		bonuses.append({
			"pieces": int(bonus["pieces"]),
			"modifiers": modifiers,
			"active": worn.size() >= int(bonus["pieces"]),
		})
	return {
		"set_id": set_def["id"],
		"name": set_def["name"],
		"count": worn.size(),
		"total": set_def["pieces"].size(),
		"bonuses": bonuses,
	}


## What putting `item` on would add to or take from the set bonuses: modifier id -> change.
static func get_swap_changes(equipped: Dictionary, item: Dictionary) -> Dictionary:
	var after := equipped.duplicate()
	after[item["slot"]] = item
	return ItemText.compare({"modifiers": get_modifiers(equipped)}, {"modifiers": get_modifiers(after)})

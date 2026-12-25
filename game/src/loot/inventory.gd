class_name Inventory
extends RefCounted
## Equipped gear, the slot bag, and strata shards from salvage. Items are plain
## JSON-safe dictionaries made by ItemGenerator, so saves can store them as they are.

signal changed
signal equipment_changed

const BAG_SIZE: int = 24

# slot_id -> item; empty slots have no entry
var equipped: Dictionary = {}
var bag: Array[Dictionary] = []
var shards: int = 0

var _next_uid: int = 1


func clear() -> void:
	equipped.clear()
	bag.clear()
	shards = 0
	equipment_changed.emit()
	changed.emit()


func is_full() -> bool:
	return bag.size() >= BAG_SIZE


func add(item: Dictionary) -> bool:
	if is_full():
		return false
	item["uid"] = _next_uid
	_next_uid += 1
	bag.append(item)
	changed.emit()
	return true


## The bag item with this uid, or an empty dictionary.
func find_in_bag(uid: int) -> Dictionary:
	var index := _bag_index(uid)
	return bag[index] if index >= 0 else {}


## Equips from the bag. A replaced item takes over the freed bag position.
func equip(uid: int) -> bool:
	var index := _bag_index(uid)
	if index < 0:
		return false
	var item := bag[index]
	var slot := String(item["slot"])
	if equipped.has(slot):
		bag[index] = equipped[slot]
	else:
		bag.remove_at(index)
	equipped[slot] = item
	equipment_changed.emit()
	changed.emit()
	return true


func unequip(slot: String) -> bool:
	if not equipped.has(slot) or is_full():
		return false
	bag.append(equipped[slot])
	equipped.erase(slot)
	equipment_changed.emit()
	changed.emit()
	return true


## Destroys a bag item for shards. Equipped gear must be taken off first.
func salvage(uid: int) -> int:
	var index := _bag_index(uid)
	if index < 0:
		return 0
	var gained := ItemText.salvage_value(bag[index])
	bag.remove_at(index)
	shards += gained
	changed.emit()
	return gained


func salvage_all(rarity: String) -> int:
	var gained := 0
	for i in range(bag.size() - 1, -1, -1):
		if bag[i]["rarity"] == rarity:
			gained += ItemText.salvage_value(bag[i])
			bag.remove_at(i)
	if gained > 0:
		shards += gained
		changed.emit()
	return gained


func count_rarity(rarity: String) -> int:
	return bag.filter(func(item: Dictionary) -> bool: return item["rarity"] == rarity).size()


func _bag_index(uid: int) -> int:
	for i in range(bag.size()):
		if int(bag[i]["uid"]) == uid:
			return i
	return -1

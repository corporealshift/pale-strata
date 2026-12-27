class_name Inventory
extends RefCounted
## Equipped gear, the slot bag, and strata shards from salvage. Items are plain
## JSON-safe dictionaries made by ItemGenerator, so saves can store them as they are.

signal changed
signal equipment_changed
## Gear was broken down for shards.
signal salvaged(count: int)

const BAG_SIZE: int = 24
const STASH_SIZE: int = 24

# slot_id -> item; empty slots have no entry
var equipped: Dictionary = {}
var bag: Array[Dictionary] = []
var stash: Array[Dictionary] = []
var shards: int = 0

var _next_uid: int = 1


func clear() -> void:
	equipped.clear()
	bag.clear()
	stash.clear()
	shards = 0
	_next_uid = 1
	equipment_changed.emit()
	changed.emit()


## Wipes all equipped gear and carried backpack items on death; Camp Stash & shards stay safe.
func clear_carried() -> int:
	var lost := equipped.size() + bag.size()
	equipped.clear()
	bag.clear()
	equipment_changed.emit()
	changed.emit()
	return lost


func is_full() -> bool:
	return bag.size() >= BAG_SIZE


func add(item: Dictionary) -> bool:
	if is_full():
		return false
	item["uid"] = _next_uid
	_next_uid += 1
	ItemGenerator.fill_identity(item)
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
	salvaged.emit(1)
	return gained


func salvage_all(rarity: String) -> int:
	var gained := 0
	var count := 0
	for i in range(bag.size() - 1, -1, -1):
		if bag[i]["rarity"] == rarity:
			gained += ItemText.salvage_value(bag[i])
			bag.remove_at(i)
			count += 1
	if count > 0:
		shards += gained
		changed.emit()
		salvaged.emit(count)
	return gained


func count_rarity(rarity: String) -> int:
	return bag.filter(func(item: Dictionary) -> bool: return item["rarity"] == rarity).size()


func move_to_stash(uid: int) -> bool:
	var idx := _bag_index(uid)
	if idx < 0 or stash.size() >= STASH_SIZE:
		return false
	stash.append(bag[idx])
	bag.remove_at(idx)
	changed.emit()
	return true


func take_from_stash(uid: int) -> bool:
	if is_full():
		return false
	for i in range(stash.size()):
		if int(stash[i]["uid"]) == uid:
			bag.append(stash[i])
			stash.remove_at(i)
			changed.emit()
			return true
	return false


func find_any(uid: int) -> Dictionary:
	for slot: String in equipped:
		if int(equipped[slot].get("uid", -1)) == uid:
			return equipped[slot]
	var in_bag := find_in_bag(uid)
	if not in_bag.is_empty():
		return in_bag
	for item: Dictionary in stash:
		if int(item.get("uid", -1)) == uid:
			return item
	return {}


func is_equipped(uid: int) -> bool:
	for slot: String in equipped:
		if int(equipped[slot].get("uid", -1)) == uid:
			return true
	return false


func to_dict() -> Dictionary:
	return {
		"equipped": equipped.duplicate(true),
		"bag": bag.duplicate(true),
		"stash": stash.duplicate(true),
		"shards": shards,
		"next_uid": _next_uid,
	}


func from_dict(data: Dictionary) -> void:
	equipped.clear()
	bag.clear()
	stash.clear()
	var eq: Variant = data.get("equipped", {})
	if eq is Dictionary:
		for slot: String in eq:
			if eq[slot] is Dictionary:
				equipped[slot] = (eq[slot] as Dictionary).duplicate(true)
	for entry: Variant in data.get("bag", []):
		if entry is Dictionary:
			bag.append((entry as Dictionary).duplicate(true))
	for entry: Variant in data.get("stash", []):
		if entry is Dictionary:
			stash.append((entry as Dictionary).duplicate(true))
	shards = int(data.get("shards", 0))
	_next_uid = maxi(1, int(data.get("next_uid", 1)))
	for item: Dictionary in equipped.values() + bag + stash:
		ItemGenerator.fill_identity(item)
	equipment_changed.emit()
	changed.emit()


func _bag_index(uid: int) -> int:
	for i in range(bag.size()):
		if int(bag[i]["uid"]) == uid:
			return i
	return -1

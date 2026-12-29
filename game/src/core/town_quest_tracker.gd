class_name TownQuestTracker
extends RefCounted
## Story quests given by the people of Chalkhead Town. Content comes from town_quests.json;
## only what was accepted, how far it got and what was paid out is stored here.
##
## Kills, floors and ruins arrive through the campaign tracker, salvage through the bag, and
## landmarks from whoever walks the player past one, so gameplay code has nothing to call.

signal changed
## Everything a quest asked for is done; its reward waits in town.
signal quest_ready(quest: Dictionary)

const DATA_PATH := "res://data/town_quests.json"
const TYPES: Array[String] = ["kill", "salvage", "guardian", "scout", "landmarks"]
const OVERWORLD := "overworld"

static var _data: Dictionary = {}

# quest_id -> { progress: int, claimed: bool }. A quest without an entry was never accepted.
var _quests: Dictionary = {}
## Kept here because landmarks found before a quest was taken count too
var _landmarks_found: int = 0
var _delve: DelveTracker


# --- Content ------------------------------------------------------------------------------

static func get_data() -> Dictionary:
	if _data.is_empty():
		_data = DataLoader._load_json(DATA_PATH)
		_validate(_data)
	return _data


static func get_quests() -> Array:
	return get_data().get("quests", [])


static func get_quest_def(quest_id: String) -> Dictionary:
	return DelveTracker._find(get_quests(), quest_id)


static func get_npc_name(npc_id: String) -> String:
	return String(get_data().get("npcs", {}).get(npc_id, npc_id.capitalize()))


static func get_target(quest: Dictionary) -> int:
	return int(quest["objective"]["count"])


## Reports content mistakes at load, so generated data cannot fail silently.
static func _validate(data: Dictionary) -> void:
	var seen: Array[String] = []
	for quest: Dictionary in data.get("quests", []):
		var id := String(quest.get("id", "?"))
		var goal: Dictionary = quest.get("objective", {})
		_check(not seen.has(id), "quest id '%s' is used twice" % id)
		_check(data.get("npcs", {}).has(quest.get("npc", "")), "quest '%s' is given by nobody known" % id)
		_check(TYPES.has(goal.get("type", "")), "quest '%s' has an unknown objective type" % id)
		_check(int(goal.get("count", 0)) > 0, "quest '%s' needs a count" % id)
		if goal.get("type", "") == "kill":
			for kind: String in goal.get("enemies", ["?"]):
				_check(DelveTracker.ENEMY_KINDS.has(kind), "quest '%s' hunts unknown enemy '%s'" % [id, kind])
		for place: Dictionary in goal.get("places", []) + [goal.get("or_guardian", {})]:
			var ruin := String(place.get("ruin", OVERWORLD))
			_check(ruin == OVERWORLD or not DelveTracker.get_ruin_def(ruin).is_empty(), "quest '%s' has an unknown ruin" % id)
		if goal.get("type", "") in ["guardian", "scout"]:
			_check(not DelveTracker.get_ruin_def(goal.get("ruin", "")).is_empty(), "quest '%s' needs a ruin" % id)
		var needs: Dictionary = quest.get("needs", {})
		if needs.has("act"):
			var acts: Array = DelveTracker.get_data().get("acts", [])
			_check(not DelveTracker._find(acts, needs["act"]).is_empty(), "quest '%s' needs an unknown act" % id)
		# Quests only follow ones listed above them, so they can never wait for each other.
		_check(not needs.has("quest") or seen.has(needs["quest"]), "quest '%s' follows an unknown quest" % id)
		var reward: Dictionary = quest.get("reward", {})
		_check(not reward.is_empty(), "quest '%s' pays nothing" % id)
		_check(not reward.has("gear") or DataLoader.rarities_by_id.has(reward["gear"]), "quest '%s' rewards an unknown rarity" % id)
		if reward.has("tonic"):
			_check(DataLoader.tonics_by_id.has(reward["tonic"].get("id", "")), "quest '%s' rewards an unknown tonic" % id)
		seen.append(id)


static func _check(ok: bool, problem: String) -> void:
	if not ok:
		push_error("TownQuestTracker: %s" % problem)


# --- Listening ------------------------------------------------------------------------------

## Call once, when the game starts.
func bind(delve: DelveTracker, inventory: Inventory) -> void:
	_delve = delve
	delve.enemy_killed.connect(_on_enemy_killed)
	delve.changed.connect(_sync_states)
	inventory.salvaged.connect(func(count: int) -> void:
		for quest in get_active():
			if quest["objective"]["type"] == "salvage":
				_advance(quest, count)
	)


func reset() -> void:
	_quests.clear()
	changed.emit()


func _on_enemy_killed(kind: String, floor_number: int) -> void:
	var ruin := OVERWORLD if floor_number < 1 else _delve.current_ruin_id
	for quest in get_active():
		var goal: Dictionary = quest["objective"]
		if kind == "guardian" and (_names_guardian(goal, ruin, floor_number) or _names_guardian(goal.get("or_guardian", {}), ruin, floor_number)):
			_advance(quest, get_target(quest))
		elif goal["type"] == "kill" and _wants(goal, kind) and _is_in_place(goal, ruin, floor_number):
			_advance(quest, 1)


static func _names_guardian(goal: Dictionary, ruin: String, floor_number: int) -> bool:
	return goal.has("floor") and goal["ruin"] == ruin and int(goal["floor"]) == floor_number


static func _wants(goal: Dictionary, kind: String) -> bool:
	return goal["enemies"].has("any") or goal["enemies"].has(kind)


static func _is_in_place(goal: Dictionary, ruin: String, floor_number: int) -> bool:
	if not goal.has("places"):
		return true
	return goal["places"].any(func(place: Dictionary) -> bool:
		if place["ruin"] != ruin:
			return false
		var floors: Array = place.get("floors", [])
		return floors.is_empty() or (floor_number >= int(floors[0]) and floor_number <= int(floors[1]))
	)


## How many of the Pale Shelf's landmarks the player has stood at so far.
func record_landmarks(found: int) -> void:
	_landmarks_found = found
	for quest in get_active():
		if quest["objective"]["type"] == "landmarks":
			_advance(quest, found - get_progress(quest["id"]))


## Things that stay true once done count even when they happened before the quest.
func _sync_states() -> void:
	record_landmarks(_landmarks_found)
	for quest in get_active():
		var goal: Dictionary = quest["objective"]
		var other: Dictionary = goal.get("or_guardian", {})
		var done := false
		if goal["type"] == "scout":
			done = _delve.is_scouted(goal["ruin"])
		elif goal["type"] == "guardian" and not goal.get("fresh", false):
			done = _delve.get_guardian_kills(goal["ruin"], int(goal["floor"])) > 0
		if not other.is_empty():
			done = done or _delve.get_guardian_kills(other["ruin"], int(other["floor"])) > 0
		if done:
			_advance(quest, get_target(quest))


func _advance(quest: Dictionary, amount: int) -> void:
	var entry: Dictionary = _quests[quest["id"]]
	if amount <= 0 or int(entry["progress"]) >= get_target(quest):
		return
	entry["progress"] = mini(get_target(quest), int(entry["progress"]) + amount)
	if int(entry["progress"]) >= get_target(quest):
		quest_ready.emit(quest)
	changed.emit()


# --- Asking ---------------------------------------------------------------------------------

func get_progress(quest_id: String) -> int:
	return int(_quests.get(quest_id, {}).get("progress", 0))


## "" while it is not offered yet, then "offer", "active", "turnin" and at last "done".
func get_state(quest: Dictionary) -> String:
	var entry: Dictionary = _quests.get(quest["id"], {})
	if entry.is_empty():
		return "offer" if _is_offered(quest) else ""
	if entry["claimed"]:
		return "done"
	return "turnin" if int(entry["progress"]) >= get_target(quest) else "active"


func _is_offered(quest: Dictionary) -> bool:
	var needs: Dictionary = quest.get("needs", {})
	if needs.has("quest") and get_state(get_quest_def(needs["quest"])) != "done":
		return false
	return not needs.has("act") or _has_reached_act(String(needs["act"]))


func _has_reached_act(act_id: String) -> bool:
	var ids: Array = DelveTracker._ids(DelveTracker.get_data(), "acts")
	return ids.find(_delve.get_current_act().get("id", "")) >= ids.find(act_id)


## Accepted and not finished.
func get_active() -> Array:
	return get_quests().filter(func(quest: Dictionary) -> bool: return get_state(quest) == "active")


## Everything this person has to talk about, what can be handed in first and old jobs last.
func get_quests_of(npc_id: String) -> Array:
	var order: Array[String] = ["turnin", "offer", "active", "done"]
	var result := get_quests().filter(func(quest: Dictionary) -> bool:
		return quest["npc"] == npc_id and not get_state(quest).is_empty()
	)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return order.find(get_state(a)) < order.find(get_state(b))
	)
	return result


## Overhead marker: "turnin" (gold ?), "offer" (gold !), "active" (silver ?) or "".
func get_npc_state(npc_id: String) -> String:
	var states := get_quests_of(npc_id).map(get_state)
	for state: String in ["turnin", "offer", "active"]:
		if states.has(state):
			return state
	return ""


func get_objective_text(quest: Dictionary) -> String:
	var text := String(quest["objective"]["text"])
	if get_target(quest) > 1:
		text += "  (%d / %d)" % [get_progress(quest["id"]), get_target(quest)]
	return text


static func get_reward_text(quest: Dictionary) -> String:
	var reward: Dictionary = quest["reward"]
	var parts: PackedStringArray = []
	if reward.has("feat_points"):
		parts.append("%d Feat Point%s" % [int(reward["feat_points"]), "" if int(reward["feat_points"]) == 1 else "s"])
	var usual := DelveTracker.get_reward_text(quest)
	if not usual.is_empty():
		parts.append(usual)
	if reward.has("tonic"):
		parts.append("%d %s" % [int(reward["tonic"]["count"]), DataLoader.get_tonic_def(reward["tonic"]["id"])["name"]])
	return "  ·  ".join(parts)


# --- Doing ----------------------------------------------------------------------------------

func accept(quest_id: String) -> bool:
	var quest := get_quest_def(quest_id)
	if quest.is_empty() or get_state(quest) != "offer":
		return false
	_quests[quest_id] = {"progress": 0, "claimed": false}
	_sync_states()
	changed.emit()
	return true


## Pays out a finished quest. Returns "" on success, otherwise a short reason for the UI.
func claim(quest_id: String) -> String:
	var quest := get_quest_def(quest_id)
	if quest.is_empty() or get_state(quest) != "turnin":
		return "Nothing to claim"
	var reward: Dictionary = quest["reward"]
	var inventory := GameState.inventory
	if reward.has("gear") and inventory.is_full():
		return "Your bag is full"
	_quests[quest_id]["claimed"] = true
	inventory.shards += int(reward.get("shards", 0))
	if reward.has("gear"):
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		inventory.add(ItemGenerator.roll(_get_reward_level(), rng, reward["gear"]))
	else:
		inventory.changed.emit()
	if reward.has("tonic"):
		GameState.grant_tonic(reward["tonic"]["id"], int(reward["tonic"]["count"]))
	GameState.grant_feat_points(int(reward.get("feat_points", 0)))
	GameState.add_gold(int(reward.get("gold", 0)))
	changed.emit()
	return ""


## Reward gear matches drops from the deepest floor the player has seen.
func _get_reward_level() -> int:
	var deepest := 1
	for ruin: Dictionary in DelveTracker.get_ruins():
		deepest = maxi(deepest, _delve.get_deepest_floor(ruin["id"]))
	var config := StratumGenerator.get_config()
	return clampi(int(config["item_level_base"]) + int(config["item_level_per_floor"]) * (deepest - 1), 1, ItemGenerator.MAX_ITEM_LEVEL)


# --- Saves ----------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return _quests.duplicate(true)


## Restores a save. Quests that no longer exist are dropped.
func from_dict(data: Dictionary) -> void:
	_quests.clear()
	for quest: Dictionary in get_quests():
		var entry: Variant = data.get(quest["id"])
		if entry is Dictionary:
			var claimed := bool(entry.get("claimed", false))
			_quests[quest["id"]] = {
				"progress": get_target(quest) if claimed else clampi(int(entry.get("progress", 0)), 0, get_target(quest)),
				"claimed": claimed,
			}
	changed.emit()

class_name DelveTracker
extends RefCounted
## Progress of the Archivist Guild campaign: ruins found and scouted, Floor 1 secrets, the
## specialists those secrets bring to camp, and the crew's delve tasks.
##
## Content comes from delve_crew.json; only progress is stored here. Who is deployed, which
## tasks are open and which lead is current all follow from that progress, so a save can
## never disagree with itself. Kills, floors and objects count for current_ruin_id.

## Anything the UI shows may have changed.
signal changed
signal task_completed(task: Dictionary, member: Dictionary)
signal lead_completed(lead: Dictionary)
signal specialist_deployed(member: Dictionary)

const DATA_PATH := "res://data/delve_crew.json"
const TASK_TYPES: Array[String] = ["kill", "kill_guardian", "reach_floor", "object"]
const LEAD_TYPES: Array[String] = ["ruin_discovered", "ruin_scouted", "guardian_killed"]
const ENEMY_KINDS: Array[String] = ["any", "husk", "stalker", "spitter"]

static var _data: Dictionary = {}

var current_ruin_id: String = ""
## Floor the player is on. 0 and below are the camp, the overworld and the town.
var current_floor: int = 0

# ruin_id -> { discovered, scouted, guardian_killed: bool, deepest_floor: int,
#              secrets: Array[String], tasks: { task_id: { progress: int, claimed: bool } } }
var _ruins: Dictionary = {}


## Starts a new campaign; listeners stay connected. A new tracker is empty until this or
## from_dict() runs. It cannot happen in _init(), because GameState creates its tracker
## before DataLoader has loaded anything.
func reset() -> void:
	_ruins.clear()
	for ruin: Dictionary in get_ruins():
		_ruins[ruin["id"]] = _new_ruin_state()
	current_ruin_id = String(get_ruins()[0]["id"]) if not get_ruins().is_empty() else ""
	current_floor = 0
	changed.emit()


static func _new_ruin_state() -> Dictionary:
	return {
		"discovered": false,
		"scouted": false,
		"guardian_killed": false,
		"deepest_floor": 0,
		"secrets": [],
		"tasks": {},
	}


# --- Content ---------------------------------------------------------------------------

static func get_data() -> Dictionary:
	if _data.is_empty():
		_data = DataLoader._load_json(DATA_PATH)
		_validate(_data)
	return _data


static func get_ruins() -> Array:
	return get_data().get("ruins", [])


static func get_ruin_def(ruin_id: String) -> Dictionary:
	return _find(get_ruins(), ruin_id)


static func get_secret_def(secret_id: String) -> Dictionary:
	return _find(get_data().get("secrets", []), secret_id)


static func get_object_def(object_id: String) -> Dictionary:
	return _find(get_data().get("objects", []), object_id)


static func get_crew_def(member_id: String) -> Dictionary:
	return _find(get_data().get("crew", []), member_id)


## The ruin an overworld entrance (CampStation3D.station_id) leads to, or "".
static func ruin_for_station(station_id: String) -> String:
	for ruin: Dictionary in get_ruins():
		if ruin.get("overworld_station", "") == station_id:
			return ruin["id"]
	return ""


## The secrets hidden on a ruin's first floor. The same run always gives the same ones.
static func roll_secrets(ruin_id: String, run_seed: int) -> Array[String]:
	var ruin := get_ruin_def(ruin_id)
	var picked: Array[String] = []
	for secret_id: String in ruin.get("guaranteed_secrets", []):
		picked.append(secret_id)
	var pool: Array[String] = []
	for secret: Dictionary in get_data().get("secrets", []):
		if not picked.has(secret["id"]):
			pool.append(secret["id"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, ruin_id, "secrets"])
	while picked.size() < int(ruin.get("secret_count", 0)) and not pool.is_empty():
		picked.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return picked


static func _find(entries: Array, id: String) -> Dictionary:
	for entry: Dictionary in entries:
		if entry["id"] == id:
			return entry
	return {}


## Reports content mistakes at load, so generated data cannot fail silently.
static func _validate(data: Dictionary) -> void:
	var ruin_ids := _ids(data, "ruins")
	var secret_ids := _ids(data, "secrets")
	var object_ids := _ids(data, "objects")
	var crew_ids := _ids(data, "crew")
	for ruin: Dictionary in data.get("ruins", []):
		for secret_id: String in ruin.get("guaranteed_secrets", []):
			_check(secret_ids.has(secret_id), "ruin '%s' has unknown secret '%s'" % [ruin["id"], secret_id])
	for secret: Dictionary in data.get("secrets", []):
		_check(crew_ids.has(secret.get("summons", "")), "secret '%s' summons nobody known" % secret["id"])
	var task_ids: Array[String] = []
	for member: Dictionary in data.get("crew", []):
		for task: Dictionary in member.get("tasks", []):
			var id := String(task["id"])
			var goal: Dictionary = task.get("objective", {})
			var type := String(goal.get("type", ""))
			_check(not task_ids.has(id), "task id '%s' is used twice" % id)
			task_ids.append(id)
			_check(TASK_TYPES.has(type), "task '%s' has unknown objective type '%s'" % [id, type])
			_check(int(goal.get("count", 0)) > 0, "task '%s' needs a count" % id)
			_check((goal.get("floors", []) as Array).size() == 2, "task '%s' needs floors [first, last]" % id)
			if type == "kill":
				_check(ENEMY_KINDS.has(goal.get("enemy", "")), "task '%s' has an unknown enemy" % id)
			elif type == "object":
				_check(object_ids.has(goal.get("object_id", "")), "task '%s' has an unknown object" % id)
			var gear := String(task.get("reward", {}).get("gear", ""))
			_check(gear.is_empty() or DataLoader.rarities_by_id.has(gear), "task '%s' rewards unknown rarity '%s'" % [id, gear])
	for act: Dictionary in data.get("acts", []):
		for lead: Dictionary in act.get("leads", []):
			var goal: Dictionary = lead.get("objective", {})
			_check(LEAD_TYPES.has(goal.get("type", "")), "lead '%s' has an unknown objective type" % lead["id"])
			_check(ruin_ids.has(goal.get("ruin_id", "")), "lead '%s' has an unknown ruin" % lead["id"])


static func _ids(data: Dictionary, key: String) -> Array:
	return data.get(key, []).map(func(entry: Dictionary) -> String: return entry["id"])


static func _check(ok: bool, problem: String) -> void:
	if not ok:
		push_error("DelveTracker: %s" % problem)


# --- Recording -------------------------------------------------------------------------

func discover_ruin(ruin_id: String) -> bool:
	if not _ruins.has(ruin_id) or is_discovered(ruin_id):
		return false
	var lead := get_current_lead()
	_ruins[ruin_id]["discovered"] = true
	_finish_update(lead)
	return true


## Makes a ruin the one being delved. Call it before its first floor is built.
func enter_ruin(ruin_id: String) -> void:
	if not _ruins.has(ruin_id):
		push_error("DelveTracker: unknown ruin '%s'" % ruin_id)
		return
	current_ruin_id = ruin_id
	if not discover_ruin(ruin_id):
		changed.emit()


## Call for every place the player arrives at, including the surface (0 and below).
func record_floor_reached(floor_number: int) -> void:
	current_floor = floor_number
	if floor_number > 0 and _ruins.has(current_ruin_id):
		discover_ruin(current_ruin_id)
		var state := _state()
		if floor_number > int(state["deepest_floor"]):
			state["deepest_floor"] = floor_number
			_sync_tasks()
	changed.emit()


## Floor 1's anchor was attuned: camp goes up, and the crew for the secrets found arrives.
func record_scout_complete() -> void:
	if not _ruins.has(current_ruin_id) or is_scouted(current_ruin_id):
		return
	discover_ruin(current_ruin_id)
	var lead := get_current_lead()
	_state()["scouted"] = true
	for member in get_specialists(current_ruin_id):
		specialist_deployed.emit(member)
	_sync_tasks()
	_finish_update(lead)


## Returns { text, color } for a toast, or {} if this secret was already known.
func record_secret(secret_id: String) -> Dictionary:
	var secret := get_secret_def(secret_id)
	if secret.is_empty() or not _ruins.has(current_ruin_id) or has_secret(current_ruin_id, secret_id):
		return {}
	discover_ruin(current_ruin_id)
	_state()["secrets"].append(secret_id)
	var member := get_crew_def(secret["summons"])
	var arrives := "will join the delve camp"
	if is_scouted(current_ruin_id):
		arrives = "is on the way to camp"
		specialist_deployed.emit(member)
	_sync_tasks()
	changed.emit()
	return {
		"text": "%s found  ·  %s, %s, %s" % [secret["name"], member["name"], member["role"], arrives],
		"color": Color(String(secret["color_hex"])),
	}


## kind comes from kind_of(). A guardian counts as record_guardian_killed().
func record_kill(kind: String, floor_number: int) -> void:
	if kind == "guardian":
		record_guardian_killed()
		return
	_advance(floor_number, func(goal: Dictionary) -> bool:
		return goal["type"] == "kill" and (goal["enemy"] == "any" or goal["enemy"] == kind)
	)


func record_guardian_killed() -> void:
	if not _ruins.has(current_ruin_id) or is_guardian_killed(current_ruin_id):
		return
	var lead := get_current_lead()
	_state()["guardian_killed"] = true
	_sync_tasks()
	_finish_update(lead)


## Returns { text, color } for a toast, or {} when nobody needs this object.
func record_object(object_id: String, floor_number: int) -> Dictionary:
	if not needs_object(object_id, floor_number):
		return {}
	var object := get_object_def(object_id)
	var advanced := _advance(floor_number, func(goal: Dictionary) -> bool:
		return goal["type"] == "object" and goal["object_id"] == object_id
	)
	var task: Dictionary = advanced[0]
	return {
		"text": "%s  ·  %d / %d" % [object["done_text"], get_progress(current_ruin_id, task["id"]), get_target(task)],
		"color": Color(String(object["color_hex"])),
	}


## The record_kill() name for a spawned enemy node.
static func kind_of(enemy: Node) -> String:
	if enemy is StratumGuardian3D:
		return "guardian"
	if enemy is CalcifiedHusk3D:
		return "husk"
	if enemy is ChalkStalker3D:
		return "stalker"
	if enemy is QuartzSpitter3D or enemy is ChalkAcolyte3D:
		return "spitter"
	if enemy is VerdigrisDredger3D or enemy is ShaleColossus3D:
		return "husk"
	if enemy is MarrowArbalest3D:
		return "stalker"
	return ""


## Adds 1 to every open task on this floor whose objective matches, and returns those tasks.
func _advance(floor_number: int, matches: Callable) -> Array[Dictionary]:
	var advanced: Array[Dictionary] = []
	for entry in get_open_tasks(current_ruin_id):
		var task: Dictionary = entry["task"]
		var goal: Dictionary = task["objective"]
		if not matches.call(goal) or not _is_on_floor(goal, floor_number):
			continue
		_set_progress(task, entry["member"], int(entry["progress"]) + 1)
		advanced.append(task)
	if not advanced.is_empty():
		changed.emit()
	return advanced


## Floors reached and a fallen guardian count even when the task arrives afterwards.
func _sync_tasks() -> void:
	var state := _state()
	for entry in get_open_tasks(current_ruin_id):
		var goal: Dictionary = entry["task"]["objective"]
		var reached: bool = goal["type"] == "reach_floor" and int(state["deepest_floor"]) >= int(goal["floors"][0])
		var felled: bool = goal["type"] == "kill_guardian" and state["guardian_killed"]
		if reached or felled:
			_set_progress(entry["task"], entry["member"], get_target(entry["task"]))


func _set_progress(task: Dictionary, member: Dictionary, progress: int) -> void:
	_state()["tasks"][task["id"]] = {"progress": mini(progress, get_target(task)), "claimed": false}
	if progress >= get_target(task):
		task_completed.emit(task, member)


func _finish_update(previous_lead: Dictionary) -> void:
	if not previous_lead.is_empty() and is_lead_complete(previous_lead):
		lead_completed.emit(previous_lead)
	changed.emit()


func _state() -> Dictionary:
	return _ruins[current_ruin_id]


static func _is_on_floor(goal: Dictionary, floor_number: int) -> bool:
	return floor_number >= int(goal["floors"][0]) and floor_number <= int(goal["floors"][1])


# --- Ruins and crew --------------------------------------------------------------------

func is_discovered(ruin_id: String) -> bool:
	return _ruins.has(ruin_id) and _ruins[ruin_id]["discovered"]


## True once Floor 1 is charted, which opens the camp and the delve below.
func is_scouted(ruin_id: String) -> bool:
	return _ruins.has(ruin_id) and _ruins[ruin_id]["scouted"]


func is_guardian_killed(ruin_id: String) -> bool:
	return _ruins.has(ruin_id) and _ruins[ruin_id]["guardian_killed"]


func has_secret(ruin_id: String, secret_id: String) -> bool:
	return _ruins.has(ruin_id) and _ruins[ruin_id]["secrets"].has(secret_id)


func get_secrets(ruin_id: String) -> Array:
	return _ruins[ruin_id]["secrets"].duplicate() if _ruins.has(ruin_id) else []


## Specialists called in by the secrets found in a ruin, in the order they were found.
func get_specialists(ruin_id: String) -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	for secret_id: String in get_secrets(ruin_id):
		members.append(get_crew_def(get_secret_def(secret_id)["summons"]))
	return members


## Everyone at a ruin's camp: the core crew, then specialists. Empty until it is scouted.
func get_deployed_crew(ruin_id: String = current_ruin_id) -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	if not is_scouted(ruin_id):
		return members
	for member: Dictionary in get_data()["crew"]:
		if member["core"]:
			members.append(member)
	members.append_array(get_specialists(ruin_id))
	return members


## True when this crew member is at the current ruin's camp.
func is_deployed(member_id: String) -> bool:
	return get_deployed_crew().has(get_crew_def(member_id))


# --- Tasks -----------------------------------------------------------------------------

## { task, member, progress, claimed } for every task the deployed crew has.
func get_tasks(ruin_id: String = current_ruin_id) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for member in get_deployed_crew(ruin_id):
		for task: Dictionary in member["tasks"]:
			# A shallow side ruin has no use for tasks set below its last floor.
			if int(task["objective"]["floors"][1]) <= int(get_ruin_def(ruin_id)["floors"]):
				entries.append({
					"task": task,
					"member": member,
					"progress": get_progress(ruin_id, task["id"]),
					"claimed": is_claimed(ruin_id, task["id"]),
				})
	return entries


## Tasks still being worked on.
func get_open_tasks(ruin_id: String = current_ruin_id) -> Array[Dictionary]:
	return get_tasks(ruin_id).filter(func(entry: Dictionary) -> bool:
		return int(entry["progress"]) < get_target(entry["task"])
	)


## Finished tasks whose reward is waiting at camp.
func get_claimable_tasks(ruin_id: String = current_ruin_id) -> Array[Dictionary]:
	return get_tasks(ruin_id).filter(func(entry: Dictionary) -> bool:
		return int(entry["progress"]) >= get_target(entry["task"]) and not entry["claimed"]
	)


static func get_target(task: Dictionary) -> int:
	return int(task["objective"]["count"])


func get_progress(ruin_id: String, task_id: String) -> int:
	return int(_ruins[ruin_id]["tasks"].get(task_id, {}).get("progress", 0))


func is_claimed(ruin_id: String, task_id: String) -> bool:
	return bool(_ruins[ruin_id]["tasks"].get(task_id, {}).get("claimed", false))


## Pays out a finished task. Returns "" on success, otherwise a short reason for the UI.
func claim_reward(ruin_id: String, task_id: String) -> String:
	for entry in get_claimable_tasks(ruin_id):
		var task: Dictionary = entry["task"]
		if task["id"] != task_id:
			continue
		var reward: Dictionary = task["reward"]
		var inventory := GameState.inventory
		if reward.has("gear") and inventory.is_full():
			return "Your bag is full"
		_ruins[ruin_id]["tasks"][task_id]["claimed"] = true
		inventory.shards += int(reward.get("shards", 0))
		if reward.has("gear"):
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			inventory.add(ItemGenerator.roll(_get_reward_level(task), rng, reward["gear"]))
		else:
			inventory.changed.emit()
		GameState.add_gold(int(reward.get("gold", 0)))
		changed.emit()
		return ""
	return "Nothing to claim"


## Reward gear matches drops from the deepest floor the task sends you to.
static func _get_reward_level(task: Dictionary) -> int:
	var config := StratumGenerator.get_config()
	var last_floor := int(task["objective"]["floors"][1])
	return int(config["item_level_base"]) + int(config["item_level_per_floor"]) * (last_floor - 1)


## "120g · 4 Shards · Rare gear"
static func get_reward_text(task: Dictionary) -> String:
	var reward: Dictionary = task["reward"]
	var parts: PackedStringArray = []
	if reward.has("gold"):
		parts.append("%dg" % int(reward["gold"]))
	if reward.has("shards"):
		parts.append("%d Shards" % int(reward["shards"]))
	if reward.has("gear"):
		parts.append("%s gear" % DataLoader.rarities_by_id[reward["gear"]]["name"])
	return "  ·  ".join(parts)


# --- Task objects on floors --------------------------------------------------------------

func needs_object(object_id: String, floor_number: int) -> bool:
	return get_objects_for_floor(floor_number).has(object_id)


## object_id -> how many to place on this floor for the tasks that are still open.
func get_objects_for_floor(floor_number: int) -> Dictionary:
	var wanted: Dictionary = {}
	for entry in get_open_tasks():
		var goal: Dictionary = entry["task"]["objective"]
		if goal["type"] == "object" and _is_on_floor(goal, floor_number):
			var missing := get_target(entry["task"]) - int(entry["progress"])
			wanted[goal["object_id"]] = mini(int(goal.get("per_floor", 1)), missing)
	return wanted


# --- Campaign ----------------------------------------------------------------------------

## The first act with a lead left to follow, or the last act that has any leads.
func get_current_act() -> Dictionary:
	var latest: Dictionary = {}
	for act: Dictionary in get_data().get("acts", []):
		if act["leads"].is_empty():
			continue
		latest = act
		for lead: Dictionary in act["leads"]:
			if not is_lead_complete(lead):
				return act
	return latest


## {} once every lead is finished.
func get_current_lead() -> Dictionary:
	for lead: Dictionary in get_current_act().get("leads", []):
		if not is_lead_complete(lead):
			return lead
	return {}


func is_lead_complete(lead: Dictionary) -> bool:
	var goal: Dictionary = lead["objective"]
	match String(goal["type"]):
		"ruin_discovered":
			return is_discovered(goal["ruin_id"])
		"ruin_scouted":
			return is_scouted(goal["ruin_id"])
		"guardian_killed":
			return is_guardian_killed(goal["ruin_id"])
	return false


# --- Saves -------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"version": 1, "current_ruin_id": current_ruin_id, "ruins": _ruins.duplicate(true)}


## Restores a save. Ruins, secrets and tasks that no longer exist in the data are dropped.
func from_dict(data: Dictionary) -> void:
	reset()
	var saved_ruins: Variant = data.get("ruins", {})
	if saved_ruins is Dictionary:
		for ruin_id: String in _ruins:
			if saved_ruins.get(ruin_id) is Dictionary:
				_restore_ruin(_ruins[ruin_id], saved_ruins[ruin_id])
	var saved_current := String(data.get("current_ruin_id", ""))
	if _ruins.has(saved_current):
		current_ruin_id = saved_current
	changed.emit()


static func _restore_ruin(state: Dictionary, saved: Dictionary) -> void:
	for flag: String in ["discovered", "scouted", "guardian_killed"]:
		state[flag] = bool(saved.get(flag, false))
	state["deepest_floor"] = maxi(0, int(saved.get("deepest_floor", 0)))
	var saved_secrets: Variant = saved.get("secrets", [])
	if saved_secrets is Array:
		for secret_id: Variant in saved_secrets:
			if not get_secret_def(str(secret_id)).is_empty() and not state["secrets"].has(str(secret_id)):
				state["secrets"].append(str(secret_id))
	var saved_tasks: Variant = saved.get("tasks", {})
	if not saved_tasks is Dictionary:
		return
	for member: Dictionary in get_data()["crew"]:
		for task: Dictionary in member["tasks"]:
			var entry: Variant = saved_tasks.get(task["id"])
			if entry is Dictionary:
				state["tasks"][task["id"]] = {
					"progress": clampi(int(entry.get("progress", 0)), 0, get_target(task)),
					"claimed": bool(entry.get("claimed", false)),
				}


## Fills in the campaign for saves made before it existed. Their camp already had an
## enchanter, so the first ruin's guaranteed secrets count as found.
func import_legacy(attuned_floors: Array[int], guardian_killed: bool) -> void:
	if attuned_floors.is_empty() and not guardian_killed:
		return
	var state := _state()
	state["discovered"] = true
	state["scouted"] = true
	state["guardian_killed"] = guardian_killed
	state["deepest_floor"] = attuned_floors.max() if not attuned_floors.is_empty() else 1
	state["secrets"] = get_ruin_def(current_ruin_id)["guaranteed_secrets"].duplicate()
	_sync_tasks()
	changed.emit()

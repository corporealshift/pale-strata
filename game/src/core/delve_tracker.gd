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
signal guardian_first_defeated
signal specialist_deployed(member: Dictionary)
## Every kill, whether or not a task wanted it. The codex listens to this.
signal enemy_killed(kind: String, floor_number: int)

const DATA_PATH := "res://data/delve_crew.json"
const TASK_TYPES: Array[String] = ["kill", "kill_guardian", "reach_floor", "object", "salvage"]
const LEAD_TYPES: Array[String] = [
	"ruin_discovered", "ruin_scouted", "guardian_killed", "floor_reached", "secrets_found", "tasks_done",
]
const ENEMY_KINDS: Array[String] = [
	"any", "husk", "stalker", "spitter", "dredger", "acolyte", "colossus", "arbalest",
]
## Where every guardian stood before saves recorded the floor.
const LEGACY_GUARDIAN_FLOOR: int = 4

static var _data: Dictionary = {}
static var _deepest_built_floor: int = 0

var current_ruin_id: String = ""
## Floor the player is on. 0 and below are the camp, the overworld and the town.
var current_floor: int = 0
var seen_tutorials: Array[String] = []

# ruin_id -> { discovered, scouted: bool, deepest_floor: int, guardians: { "floor": kills },
#              secrets: Array[String], tasks: { task_id: { progress: int, claimed: bool, accepted: bool } } }
var _ruins: Dictionary = {}


## Starts a new campaign; listeners stay connected. A new tracker is empty until this or
## from_dict() runs. It cannot happen in _init(), because GameState creates its tracker
## before DataLoader has loaded anything.
func reset() -> void:
	_ruins.clear()
	seen_tutorials.clear()
	for ruin: Dictionary in get_ruins():
		_ruins[ruin["id"]] = _new_ruin_state()
	current_ruin_id = String(get_ruins()[0]["id"]) if not get_ruins().is_empty() else ""
	current_floor = 0
	if not GameState.inventory.salvaged.is_connected(record_salvage):
		GameState.inventory.salvaged.connect(record_salvage)
	changed.emit()


static func _new_ruin_state() -> Dictionary:
	return {
		"discovered": false,
		"scouted": false,
		"deepest_floor": 0,
		"guardians": {},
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


static func get_lead_def(lead_id: String) -> Dictionary:
	for act: Dictionary in get_data().get("acts", []):
		var lead := _find(act["leads"], lead_id)
		if not lead.is_empty():
			return lead
	return {}


## The ruin an overworld entrance (CampStation3D.station_id) leads to, or "".
static func ruin_for_station(station_id: String) -> String:
	for ruin: Dictionary in get_ruins():
		if ruin.get("overworld_station", "") == station_id:
			return ruin["id"]
	return ""


## The secrets hidden on a ruin's first floor. The same run always gives the same ones, and
## later ruins pick what earlier ones left out, so every specialist can be found in every run.
static func roll_secrets(ruin_id: String, run_seed: int) -> Array[String]:
	var reserved: Array[String] = []
	for ruin: Dictionary in get_ruins():
		reserved.append_array(ruin.get("guaranteed_secrets", []))
	var taken: Array[String] = []
	for ruin: Dictionary in get_ruins():
		var fresh: Array[String] = []
		var repeats: Array[String] = []
		for secret: Dictionary in get_data().get("secrets", []):
			if not reserved.has(secret["id"]):
				(repeats if taken.has(secret["id"]) else fresh).append(secret["id"])
		var picked: Array[String] = []
		picked.append_array(ruin.get("guaranteed_secrets", []))
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([run_seed, ruin["id"], "secrets"])
		for pool: Array[String] in [fresh, repeats]:
			while picked.size() < int(ruin.get("secret_count", 0)) and not pool.is_empty():
				picked.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
		if ruin["id"] == ruin_id:
			return picked
		taken.append_array(picked)
	return []


## The deepest floor the game can build today. Content below it stays hidden, so nobody is sent
## to a floor that isn't there. Only the generator knows, and it answers for the ruin the player
## is in, so it is asked once as if they stood in the main descent.
static func get_deepest_built_floor() -> int:
	if _deepest_built_floor == 0:
		var delve := GameState.delve
		var ruin_id := delve.current_ruin_id
		for ruin: Dictionary in get_ruins():
			if ruin.get("kind", "") == "main":
				delve.current_ruin_id = ruin["id"]
		_deepest_built_floor = StratumGenerator.get_max_floor()
		delve.current_ruin_id = ruin_id
	return _deepest_built_floor


## The last floor of a ruin, as built today.
static func get_last_floor(ruin_id: String) -> int:
	return mini(int(get_ruin_def(ruin_id).get("floors", 1)), get_deepest_built_floor())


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
			for ruin_id: String in task.get("ruins", []):
				_check(ruin_ids.has(ruin_id), "task '%s' has an unknown ruin" % id)
			if type == "salvage":
				_check(task.get("ruins", []).size() == 1, "salvage task '%s' must name one ruin" % id)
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
			if goal.get("type", "") != "tasks_done":
				_check(ruin_ids.has(goal.get("ruin_id", "")), "lead '%s' has an unknown ruin" % lead["id"])
			if goal.get("type", "") in ["secrets_found", "tasks_done"]:
				_check(int(goal.get("count", 0)) > 0, "lead '%s' needs a count" % lead["id"])
			if goal.get("type", "") == "floor_reached":
				_check(int(goal.get("floor", 0)) > 0, "lead '%s' needs a floor" % lead["id"])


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
		var lead := get_current_lead()
		var state := _state()
		if floor_number > int(state["deepest_floor"]):
			state["deepest_floor"] = floor_number
			_sync_tasks()
		_finish_update(lead)
		return
	changed.emit()


## Floor 1's anchor was attuned: camp goes up, and the crew for the secrets found arrives.
func record_scout_complete() -> void:
	if not _ruins.has(current_ruin_id) or is_scouted(current_ruin_id):
		return
	discover_ruin(current_ruin_id)
	var lead := get_current_lead()
	_state()["scouted"] = true
	for member in get_specialists():
		specialist_deployed.emit(member)
	_sync_tasks()
	_finish_update(lead)


## Returns { text, color } for a toast, or {} if this secret was already known.
func record_secret(secret_id: String) -> Dictionary:
	var secret := get_secret_def(secret_id)
	if secret.is_empty() or not _ruins.has(current_ruin_id) or has_secret(current_ruin_id, secret_id):
		return {}
	discover_ruin(current_ruin_id)
	var lead := get_current_lead()
	var member := get_crew_def(secret["summons"])
	var is_new := not get_specialists().has(member)
	_state()["secrets"].append(secret_id)
	var arrives := "will join the delve camp"
	if not is_new:
		arrives = "already has the other half"
	elif is_scouted(current_ruin_id):
		arrives = "is on the way to camp"
		specialist_deployed.emit(member)
	_sync_tasks()
	_finish_update(lead)
	return {
		"text": "%s found  ·  %s, %s, %s" % [secret["name"], member["name"], member["role"], arrives],
		"color": Color(String(secret["color_hex"])),
	}


## kind comes from kind_of(). A guardian counts as record_guardian_killed().
func record_kill(kind: String, floor_number: int) -> void:
	if not kind.is_empty():
		enemy_killed.emit(kind, floor_number)
	if kind == "guardian":
		record_guardian_killed(floor_number)
		return
	_advance(floor_number, func(goal: Dictionary) -> bool:
		return goal["type"] == "kill" and (goal["enemy"] == "any" or goal["enemy"] == kind)
	)


## A side ruin only has one guardian, so it always counts as the one on its last floor.
func record_guardian_killed(floor_number: int = current_floor) -> void:
	if not _ruins.has(current_ruin_id):
		return
	var lead := get_current_lead()
	var guardians: Dictionary = _state()["guardians"]
	var key := str(mini(floor_number, int(get_ruin_def(current_ruin_id)["floors"])))
	guardians[key] = int(guardians.get(key, 0)) + 1
	if guardians[key] == 1:
		guardian_first_defeated.emit()
	_sync_tasks()
	_finish_update(lead)


## Gear broken down for shards, anywhere, even before entering a ruin.
func record_salvage(count: int) -> void:
	for ruin_id: String in _ruins:
		_advance(0, func(goal: Dictionary) -> bool: return goal["type"] == "salvage", count, ruin_id)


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
	return DamageAffinities.get_enemy_kind(enemy)


## Adds to every open task on this floor whose objective matches, and returns those tasks.
## Salvage tasks ignore the floor, because gear is mostly broken down at camp.
func _advance(
	floor_number: int, matches: Callable, amount: int = 1, ruin_id: String = current_ruin_id
) -> Array[Dictionary]:
	var advanced: Array[Dictionary] = []
	if not _ruins.has(ruin_id):
		return advanced
	var lead := get_current_lead()
	for entry in get_open_tasks(ruin_id):
		var task: Dictionary = entry["task"]
		var goal: Dictionary = task["objective"]
		if not matches.call(goal) or not (goal["type"] == "salvage" or _is_on_floor(goal, floor_number)):
			continue
		_set_progress(task, entry["member"], int(entry["progress"]) + amount, ruin_id)
		advanced.append(task)
	if not advanced.is_empty():
		_finish_update(lead)
	return advanced


## Floors reached and a fallen guardian count even when the task arrives afterwards.
func _sync_tasks() -> void:
	var state := _state()
	for entry in get_open_tasks(current_ruin_id):
		var goal: Dictionary = entry["task"]["objective"]
		var reached: bool = goal["type"] == "reach_floor" and int(state["deepest_floor"]) >= int(goal["floors"][0])
		var felled: bool = goal["type"] == "kill_guardian" and _is_guardian_down(state, goal["floors"])
		if reached or felled:
			_set_progress(entry["task"], entry["member"], get_target(entry["task"]))


func _set_progress(
	task: Dictionary, member: Dictionary, progress: int, ruin_id: String = current_ruin_id
) -> void:
	var prev: Dictionary = _ruins[ruin_id]["tasks"].get(task["id"], {})
	var was_accepted := bool(prev.get("accepted", false)) or progress > 0
	_ruins[ruin_id]["tasks"][task["id"]] = {
		"progress": mini(progress, get_target(task)),
		"claimed": false,
		"accepted": was_accepted,
	}
	if progress >= get_target(task):
		task_completed.emit(task, member)


func has_seen_tutorial(tutorial_id: String) -> bool:
	return seen_tutorials.has(tutorial_id)


func mark_tutorial_seen(tutorial_id: String) -> void:
	if tutorial_id.is_empty() or seen_tutorials.has(tutorial_id):
		return
	seen_tutorials.append(tutorial_id)
	changed.emit()


## Reports the lead that was just finished, and any after it that were already met.
func _finish_update(previous_lead: Dictionary) -> void:
	var passing := false
	for act: Dictionary in get_data().get("acts", []):
		if not is_act_open(act):
			break
		for lead: Dictionary in act["leads"]:
			passing = passing or lead == previous_lead
			if passing and not is_lead_complete(lead):
				changed.emit()
				return
			if passing:
				lead_completed.emit(lead)
	changed.emit()


static func _is_guardian_down(state: Dictionary, floors: Array) -> bool:
	for key: String in state["guardians"]:
		if int(key) >= int(floors[0]) and int(key) <= int(floors[1]):
			return true
	return false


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


## True once any guardian of this ruin has fallen.
func is_guardian_killed(ruin_id: String) -> bool:
	return _ruins.has(ruin_id) and not _ruins[ruin_id]["guardians"].is_empty()


func get_guardian_kills(ruin_id: String, floor_number: int) -> int:
	return int(_ruins[ruin_id]["guardians"].get(str(floor_number), 0)) if _ruins.has(ruin_id) else 0


## True when the guardian on the ruin's last floor has fallen.
func is_cleared(ruin_id: String) -> bool:
	return get_guardian_kills(ruin_id, get_last_floor(ruin_id)) > 0


func get_deepest_floor(ruin_id: String) -> int:
	return int(_ruins[ruin_id]["deepest_floor"]) if _ruins.has(ruin_id) else 0


func has_secret(ruin_id: String, secret_id: String) -> bool:
	return _ruins.has(ruin_id) and _ruins[ruin_id]["secrets"].has(secret_id)


func get_secrets(ruin_id: String) -> Array:
	return _ruins[ruin_id]["secrets"].duplicate() if _ruins.has(ruin_id) else []


## Specialists called in by every secret found so far. Once recruited they work at every camp,
## because some of their tasks are in the other ruin.
func get_specialists() -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	for ruin_id: String in _ruins:
		for secret_id: String in get_secrets(ruin_id):
			var member := get_crew_def(get_secret_def(secret_id)["summons"])
			if not members.has(member):
				members.append(member)
	return members


## True once this specialist works at any of the Guild's camps.
func is_recruited(member_id: String) -> bool:
	for ruin_id: String in _ruins:
		if is_scouted(ruin_id):
			for member in get_specialists():
				if member["id"] == member_id:
					return true
	return false


## Everyone at a ruin's camp: the core crew, then specialists. Empty until it is scouted.
func get_deployed_crew(ruin_id: String = current_ruin_id) -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	if not is_scouted(ruin_id):
		return members
	for member: Dictionary in get_data()["crew"]:
		if member["core"]:
			members.append(member)
	members.append_array(get_specialists())
	return members


## True when this crew member is at the current ruin's camp.
func is_deployed(member_id: String) -> bool:
	return get_deployed_crew().has(get_crew_def(member_id))


# --- Tasks -----------------------------------------------------------------------------

## { task, member, progress, claimed, accepted } for every task the deployed crew has.
func get_tasks(ruin_id: String = current_ruin_id) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for member in get_deployed_crew(ruin_id):
		for task: Dictionary in member["tasks"]:
			if _is_offered(ruin_id, task):
				entries.append({
					"task": task,
					"member": member,
					"progress": get_progress(ruin_id, task["id"]),
					"claimed": is_claimed(ruin_id, task["id"]),
					"accepted": is_task_accepted(ruin_id, task["id"]),
				})
	return entries


func get_tasks_for_member(member_id: String, ruin_id: String = current_ruin_id) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for entry in get_tasks(ruin_id):
		if String(entry["member"].get("id", "")) == member_id:
			entries.append(entry)
	return entries


## Returns "turnin" (gold ?), "offer" (gold !), "active" (silver ?), or "" for an NPC's marker.
func get_member_quest_state(member_id: String, ruin_id: String = current_ruin_id) -> String:
	var has_offer := false
	var has_active := false
	for entry in get_tasks_for_member(member_id, ruin_id):
		if entry["claimed"]:
			continue
		var target := get_target(entry["task"])
		if int(entry["progress"]) >= target:
			return "turnin"
		if bool(entry["accepted"]):
			has_active = true
		else:
			has_offer = true
	if has_offer:
		return "offer"
	if has_active:
		return "active"
	return ""


func is_task_accepted(ruin_id: String, task_id: String) -> bool:
	if not _ruins.has(ruin_id):
		return false
	var rec: Dictionary = _ruins[ruin_id]["tasks"].get(task_id, {})
	if rec.is_empty():
		return false
	return bool(rec.get("accepted", false)) or int(rec.get("progress", 0)) > 0 or bool(rec.get("claimed", false))


func accept_task(ruin_id: String, task_id: String) -> bool:
	if not _ruins.has(ruin_id):
		return false
	for entry in get_tasks(ruin_id):
		if String(entry["task"]["id"]) == task_id:
			var rec: Dictionary = _ruins[ruin_id]["tasks"].get(task_id, {"progress": 0, "claimed": false})
			if bool(rec.get("accepted", false)):
				return false
			rec["accepted"] = true
			_ruins[ruin_id]["tasks"][task_id] = rec
			changed.emit()
			return true
	return false


## A ruin has no use for tasks set below its last floor or meant for another ruin, and tasks
## for the next stratum wait until the guardian above it has fallen.
func _is_offered(ruin_id: String, task: Dictionary) -> bool:
	if task.has("ruins") and not task["ruins"].has(ruin_id):
		return false
	var goal: Dictionary = task["objective"]
	if goal["type"] != "salvage" and int(goal["floors"][1]) > get_last_floor(ruin_id):
		return false
	var stratum_size := int(StratumGenerator.get_config().get("guardian_every", 4))
	@warning_ignore("integer_division")
	var guardian_above := (int(goal["floors"][0]) - 1) / stratum_size * stratum_size
	return guardian_above <= 0 or get_guardian_kills(ruin_id, guardian_above) > 0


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


## Finished tasks across every ruin, whether or not they are paid out.
func count_finished_tasks() -> int:
	var total := 0
	for ruin_id: String in _ruins:
		for entry in get_tasks(ruin_id):
			if int(entry["progress"]) >= get_target(entry["task"]):
				total += 1
	return total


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
			var count := mini(int(goal.get("per_floor", 1)), missing)
			# Two crew members can want the same object, and one find counts for both.
			wanted[goal["object_id"]] = maxi(count, int(wanted.get(goal["object_id"], 0)))
	return wanted


# --- Campaign ----------------------------------------------------------------------------

## True when the floors an act needs exist.
static func is_act_open(act: Dictionary) -> bool:
	return not act["leads"].is_empty() and int(act.get("needs_floor", 0)) <= get_deepest_built_floor()


## Story card for an act that has just ended, or {} when there is nothing new to tell. Each
## is told once: { id, finished: act, next: act or {} after the last one }.
func take_act_briefing() -> Dictionary:
	var finished: Dictionary = {}
	var next: Dictionary = {}
	for act: Dictionary in get_data().get("acts", []):
		if not is_act_open(act):
			break
		if not act["leads"].all(is_lead_complete):
			next = act
			break
		finished = act
	if finished.is_empty():
		return {}
	# With floors still missing, an act can be the last for now without being the end.
	if next.is_empty() and finished != get_data()["acts"].back():
		return {}
	var id := "act_after_%s" % finished["id"]
	if has_seen_tutorial(id):
		return {}
	mark_tutorial_seen(id)
	return {"id": id, "finished": finished, "next": next}


## The first act with a lead left to follow, or the last open act.
func get_current_act() -> Dictionary:
	var latest: Dictionary = {}
	for act: Dictionary in get_data().get("acts", []):
		if not is_act_open(act):
			break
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


## True when this lead and every one before it are complete.
func is_lead_passed(lead_id: String) -> bool:
	for act: Dictionary in get_data().get("acts", []):
		for lead: Dictionary in act["leads"]:
			if not is_lead_complete(lead):
				return false
			if lead["id"] == lead_id:
				return true
	return false


func is_lead_complete(lead: Dictionary) -> bool:
	var goal: Dictionary = lead["objective"]
	match String(goal["type"]):
		"ruin_discovered":
			return is_discovered(goal["ruin_id"])
		"ruin_scouted":
			return is_scouted(goal["ruin_id"])
		"guardian_killed":
			if goal.has("floor"):
				return get_guardian_kills(goal["ruin_id"], int(goal["floor"])) >= int(goal.get("count", 1))
			return is_guardian_killed(goal["ruin_id"])
		"floor_reached":
			return get_deepest_floor(goal["ruin_id"]) >= int(goal["floor"])
		"secrets_found":
			return get_secrets(goal["ruin_id"]).size() >= int(goal["count"])
		"tasks_done":
			return count_finished_tasks() >= int(goal["count"])
	return false


## "3 / 8" for leads that count something, otherwise "".
func get_lead_progress(lead: Dictionary) -> String:
	var goal: Dictionary = lead["objective"]
	var have := 0
	match String(goal["type"]):
		"secrets_found":
			have = get_secrets(goal["ruin_id"]).size()
		"tasks_done":
			have = count_finished_tasks()
		_:
			return ""
	return "%d / %d" % [mini(have, int(goal["count"])), int(goal["count"])]


# --- Saves -------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"version": 2,
		"current_ruin_id": current_ruin_id,
		"ruins": _ruins.duplicate(true),
		"seen_tutorials": seen_tutorials.duplicate(),
	}


## Restores a save. Ruins, secrets and tasks that no longer exist in the data are dropped.
func from_dict(data: Dictionary) -> void:
	reset()
	var saved_ruins: Variant = data.get("ruins", {})
	if saved_ruins is Dictionary:
		for ruin_id: String in _ruins:
			if saved_ruins.get(ruin_id) is Dictionary:
				_restore_ruin(_ruins[ruin_id], saved_ruins[ruin_id], int(get_ruin_def(ruin_id)["floors"]))
	var saved_current := String(data.get("current_ruin_id", ""))
	if _ruins.has(saved_current):
		current_ruin_id = saved_current
	var saved_tuts: Variant = data.get("seen_tutorials", [])
	if saved_tuts is Array:
		for t: Variant in saved_tuts:
			var s := str(t)
			if not s.is_empty() and not seen_tutorials.has(s):
				seen_tutorials.append(s)
	changed.emit()


static func _restore_ruin(state: Dictionary, saved: Dictionary, last_floor: int) -> void:
	for flag: String in ["discovered", "scouted"]:
		state[flag] = bool(saved.get(flag, false))
	state["deepest_floor"] = maxi(0, int(saved.get("deepest_floor", 0)))
	var saved_guardians: Variant = saved.get("guardians", {})
	if saved_guardians is Dictionary:
		for key: Variant in saved_guardians:
			if int(str(key)) > 0 and int(saved_guardians[key]) > 0:
				state["guardians"][str(int(str(key)))] = int(saved_guardians[key])
	# Version 1 saves only knew that the guardian had fallen, and there was one per ruin.
	if bool(saved.get("guardian_killed", false)) and state["guardians"].is_empty():
		state["guardians"][str(mini(LEGACY_GUARDIAN_FLOOR, last_floor))] = 1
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
				var prog := clampi(int(entry.get("progress", 0)), 0, get_target(task))
				var clm := bool(entry.get("claimed", false))
				state["tasks"][task["id"]] = {
					"progress": prog,
					"claimed": clm,
					"accepted": bool(entry.get("accepted", prog > 0 or clm)),
				}


## Fills in the campaign for saves made before it existed. Their camp already had an
## enchanter, so the first ruin's guaranteed secrets count as found.
func import_legacy(attuned_floors: Array[int], guardian_killed: bool) -> void:
	if attuned_floors.is_empty() and not guardian_killed:
		return
	var state := _state()
	state["discovered"] = true
	state["scouted"] = true
	if guardian_killed:
		state["guardians"][str(LEGACY_GUARDIAN_FLOOR)] = 1
	state["deepest_floor"] = attuned_floors.max() if not attuned_floors.is_empty() else 1
	state["secrets"] = get_ruin_def(current_ruin_id)["guaranteed_secrets"].duplicate()
	_sync_tasks()
	changed.emit()

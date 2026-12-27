class_name CodexTracker
extends RefCounted
## What the player has learned: kills per monster kind, and which journals are unlocked.
##
## Content comes from lore_codex.json. Call bind() once with the campaign tracker; kills,
## floors, ruins and secrets are then picked up from it, including progress made before the
## codex existed.

signal changed
signal lore_unlocked(entry: Dictionary)

const DATA_PATH := "res://data/lore_codex.json"
const UNLOCK_TYPES: Array[String] = [
	"start", "ruin_discovered", "ruin_scouted", "secret_found", "kill", "floor_reached",
	"guardian_killed", "lead_complete",
]

static var _data: Dictionary = {}

var _kills: Dictionary = {}
var _unlocked: Array[String] = []
var _unread: Array[String] = []
var _delve: DelveTracker


# --- Content ---------------------------------------------------------------------------

static func get_data() -> Dictionary:
	if _data.is_empty():
		_data = DataLoader._load_json(DATA_PATH)
		_validate(_data)
	return _data


static func get_bestiary() -> Array:
	return get_data().get("bestiary", [])


static func get_lore() -> Array:
	return get_data().get("lore", [])


static func get_beast(kind: String) -> Dictionary:
	return DelveTracker._find(get_bestiary(), kind)


static func get_lore_entry(entry_id: String) -> Dictionary:
	return DelveTracker._find(get_lore(), entry_id)


## Reports content mistakes at load, so generated data cannot fail silently.
static func _validate(data: Dictionary) -> void:
	var seen: Array[String] = []
	for beast: Dictionary in data.get("bestiary", []):
		_check(DamageAffinities.ENEMY_MULT.has(beast["id"]), "unknown monster '%s'" % beast["id"])
	for kind: String in DamageAffinities.ENEMY_MULT:
		_check(not DelveTracker._find(data.get("bestiary", []), kind).is_empty(), "no bestiary entry for '%s'" % kind)
	for entry: Dictionary in data.get("lore", []):
		var id := String(entry["id"])
		var unlock: Dictionary = entry.get("unlock", {})
		_check(not seen.has(id), "lore id '%s' is used twice" % id)
		seen.append(id)
		_check(UNLOCK_TYPES.has(unlock.get("type", "")), "lore '%s' has an unknown unlock type" % id)
		if unlock.has("ruin_id"):
			_check(not DelveTracker.get_ruin_def(unlock["ruin_id"]).is_empty(), "lore '%s' has an unknown ruin" % id)
		if unlock.has("secret_id"):
			_check(not DelveTracker.get_secret_def(unlock["secret_id"]).is_empty(), "lore '%s' has an unknown secret" % id)
		if unlock.has("kind"):
			_check(DamageAffinities.ENEMY_MULT.has(unlock["kind"]), "lore '%s' has an unknown monster" % id)
		if unlock.has("lead_id"):
			_check(not DelveTracker.get_lead_def(unlock["lead_id"]).is_empty(), "lore '%s' has an unknown lead" % id)


static func _check(ok: bool, problem: String) -> void:
	if not ok:
		push_error("CodexTracker: %s" % problem)


# --- Progress --------------------------------------------------------------------------

func bind(delve: DelveTracker) -> void:
	_delve = delve
	_delve.enemy_killed.connect(func(kind: String, _floor_number: int) -> void: record_kill(kind))
	_delve.changed.connect(sync)


func reset() -> void:
	_kills.clear()
	_unlocked.clear()
	_unread.clear()
	sync()
	changed.emit()


func record_kill(kind: String) -> void:
	if get_beast(kind).is_empty():
		return
	_kills[kind] = get_kill_count(kind) + 1
	sync()
	changed.emit()


func get_kill_count(kind: String) -> int:
	return int(_kills.get(kind, 0))


## Enough of them have been fought to know how to fight them.
func is_studied(kind: String) -> bool:
	return get_kill_count(kind) >= int(get_beast(kind).get("study_kills", 1))


func unlock_lore(entry_id: String) -> bool:
	var entry := get_lore_entry(entry_id)
	if entry.is_empty() or is_lore_unlocked(entry_id):
		return false
	_unlocked.append(entry_id)
	_unread.append(entry_id)
	lore_unlocked.emit(entry)
	changed.emit()
	return true


func is_lore_unlocked(entry_id: String) -> bool:
	return _unlocked.has(entry_id)


func is_unread(entry_id: String) -> bool:
	return _unread.has(entry_id)


func get_unread_count() -> int:
	return _unread.size()


func mark_read(entry_id: String) -> void:
	if _unread.has(entry_id):
		_unread.erase(entry_id)
		changed.emit()


## Unlocks every journal whose condition is met.
func sync() -> void:
	for entry: Dictionary in get_lore():
		if not is_lore_unlocked(entry["id"]) and _is_met(entry["unlock"]):
			unlock_lore(entry["id"])


func _is_met(unlock: Dictionary) -> bool:
	match String(unlock["type"]):
		"start":
			return true
		"kill":
			return get_kill_count(unlock["kind"]) >= int(unlock["count"])
	if _delve == null:
		return false
	match String(unlock["type"]):
		"ruin_discovered":
			return _delve.is_discovered(unlock["ruin_id"])
		"ruin_scouted":
			return _delve.is_scouted(unlock["ruin_id"])
		"secret_found":
			return DelveTracker.get_ruins().any(func(ruin: Dictionary) -> bool:
				return _delve.has_secret(ruin["id"], unlock["secret_id"])
			)
		"floor_reached":
			return DelveTracker.get_ruins().any(func(ruin: Dictionary) -> bool:
				return _delve.get_deepest_floor(ruin["id"]) >= int(unlock["floor"])
			)
		"guardian_killed":
			return _delve.get_guardian_kills(unlock["ruin_id"], int(unlock["floor"])) > 0
		"lead_complete":
			return _delve.is_lead_passed(unlock["lead_id"])
	return false


# --- Saves -----------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"version": 1, "kills": _kills.duplicate(), "unlocked": _unlocked.duplicate(), "unread": _unread.duplicate()}


## Restores a save. Monsters and journals that no longer exist in the data are dropped.
func from_dict(data: Dictionary) -> void:
	_kills.clear()
	_unlocked.clear()
	_unread.clear()
	var saved_kills: Variant = data.get("kills", {})
	if saved_kills is Dictionary:
		for kind: Variant in saved_kills:
			if not get_beast(str(kind)).is_empty():
				_kills[str(kind)] = maxi(0, int(saved_kills[kind]))
	for pair: Array in [["unlocked", _unlocked], ["unread", _unread]]:
		var saved: Variant = data.get(pair[0], [])
		if saved is Array:
			for id: Variant in saved:
				if not get_lore_entry(str(id)).is_empty() and not pair[1].has(str(id)):
					pair[1].append(str(id))
	sync()
	changed.emit()

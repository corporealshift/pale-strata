class_name StrataAnomalies
extends RefCounted
## Some floors behave oddly. Which, if any, depends only on the run, the ruin and the floor,
## so it is the same every time the floor is built. Content is in encounters.json; the floor's
## anomaly is active while GameState.floor_anomaly holds its id.

static func get_config() -> Dictionary:
	return DataLoader.encounters.get("anomalies", {})


static func get_def(anomaly_id: String) -> Dictionary:
	return DelveTracker._find(get_config().get("kinds", []), anomaly_id)


## An anomaly id, or "" for an ordinary floor.
static func pick(run_seed: int, ruin_id: String, floor_number: int) -> String:
	var config := get_config()
	if floor_number < int(config["first_floor"]):
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, ruin_id, floor_number, "anomaly"])
	if rng.randf() >= float(config["chance"]):
		return ""
	var kinds: Array = config["kinds"]
	return kinds[rng.randi_range(0, kinds.size() - 1)]["id"]


## A number from the active anomaly, or `fallback` when it says nothing about it.
static func get_value(key: String, fallback: float) -> float:
	return float(get_def(GameState.floor_anomaly).get(key, fallback))

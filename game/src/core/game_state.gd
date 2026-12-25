extends Node
## Runtime character state: stats, equipped active bar, flasks, and use-based Skill XP.

signal stats_changed
signal skill_xp_gained(skill_id: String, rank: int, xp: int, xp_needed: int, ranked_up: bool)
signal flasks_changed

var active_class_id: String = "delver"
var character_level: int = 1
var current_region_id: String = "pale_shelf"
var current_stratum_name: String = "Stratum I — Chalk Foundations (Test Chamber)"

var max_health: float = 120.0
var health: float = 120.0
var max_energy: float = 60.0
var energy: float = 60.0
var energy_regen_per_sec: float = 5.5

var health_flask_charges: int = 3
var health_flask_max: int = 3
var energy_flask_charges: int = 2
var energy_flask_max: int = 2

var primary_skill_id: String = "rending_cleave"
var active_skill_slots: Array[String] = ["seismic_slam", "iron_brace", "fault_line", "fissure_snare"]

# skill_id -> { "rank": int, "xp": int, "xp_needed": int }
var skill_progress: Dictionary = {}


func _ready() -> void:
	init_character("delver")


func _process(delta: float) -> void:
	if energy < max_energy:
		energy = minf(max_energy, energy + energy_regen_per_sec * delta)
		stats_changed.emit()


func init_character(class_id: String) -> void:
	active_class_id = class_id
	var cls := DataLoader.get_class_def(class_id)
	if not cls.is_empty():
		primary_skill_id = String(cls.get("primary_skill", "rending_cleave"))
		var starters: Array = cls.get("starting_skills", [])
		active_skill_slots.clear()
		for s in starters:
			active_skill_slots.append(String(s))
		# Fill remaining 2 slots with discovered-tablet showcase skills in M0
		var tablet_samples: Array[String] = ["fault_line", "fissure_snare", "chalk_step", "harmonic_ward"]
		for t in tablet_samples:
			if active_skill_slots.size() >= 4:
				break
			if not active_skill_slots.has(t) and t != primary_skill_id:
				active_skill_slots.append(t)

	_ensure_skill_tracked(primary_skill_id)
	for sid in active_skill_slots:
		_ensure_skill_tracked(sid)

	health = max_health
	energy = max_energy
	stats_changed.emit()
	flasks_changed.emit()


func _ensure_skill_tracked(skill_id: String) -> void:
	if skill_id.is_empty() or skill_progress.has(skill_id):
		return
	var sdef := DataLoader.get_skill_def(skill_id)
	var base_xp: int = int(sdef.get("base_xp_to_rank", 100))
	skill_progress[skill_id] = {
		"rank": 1,
		"xp": 0,
		"xp_needed": base_xp,
	}


func can_spend_energy(cost: float) -> bool:
	return energy >= cost


func spend_energy(cost: float) -> bool:
	if energy < cost:
		return false
	energy = maxf(0.0, energy - cost)
	stats_changed.emit()
	return true


func record_skill_use(skill_id: String) -> void:
	_ensure_skill_tracked(skill_id)
	var sdef := DataLoader.get_skill_def(skill_id)
	var gain: int = int(sdef.get("xp_per_use", 15))
	var entry: Dictionary = skill_progress[skill_id]
	entry["xp"] = int(entry["xp"]) + gain
	var ranked_up := false
	while int(entry["xp"]) >= int(entry["xp_needed"]):
		entry["xp"] = int(entry["xp"]) - int(entry["xp_needed"])
		entry["rank"] = int(entry["rank"]) + 1
		entry["xp_needed"] = int(round(float(entry["xp_needed"]) * 1.45))
		ranked_up = true
	skill_progress[skill_id] = entry
	skill_xp_gained.emit(skill_id, int(entry["rank"]), int(entry["xp"]), int(entry["xp_needed"]), ranked_up)


func get_skill_state(skill_id: String) -> Dictionary:
	_ensure_skill_tracked(skill_id)
	return skill_progress[skill_id]


func use_health_flask() -> bool:
	if health_flask_charges <= 0:
		return false
	health_flask_charges -= 1
	health = minf(max_health, health + max_health * 0.45)
	stats_changed.emit()
	flasks_changed.emit()
	return true


func use_energy_flask() -> bool:
	if energy_flask_charges <= 0:
		return false
	energy_flask_charges -= 1
	energy = minf(max_energy, energy + max_energy * 0.65)
	stats_changed.emit()
	flasks_changed.emit()
	return true

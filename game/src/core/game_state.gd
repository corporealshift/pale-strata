extends Node
## Runtime character state: core stats and derived values, character XP / perks,
## unlocked skills, the 4-slot active bar, flasks, and use-based Skill XP.

signal stats_changed
signal skill_xp_gained(skill_id: String, rank: int, xp: int, xp_needed: int, ranked_up: bool)
signal flasks_changed
## Character XP, level, unspent points, stats or perks changed.
signal progression_changed
signal leveled_up(level: int)
signal skill_unlocked(skill_id: String, equipped_slot: int)
signal loadout_changed
signal inventory_changed

const STAT_IDS: Array[String] = ["might", "dexterity", "resonance", "grit"]
const ACTIVE_SLOT_COUNT: int = 4
const STAT_POINTS_PER_LEVEL: int = 3
const PERK_POINTS_PER_LEVEL: int = 1

var active_class_id: String = "delver"
var character_level: int = 1
var character_xp: int = 0
var character_xp_needed: int = 100
var unspent_stat_points: int = 0
var unspent_perk_points: int = 0
var current_region_id: String = "pale_shelf"
var current_stratum_name: String = "Stratum I — Chalk Foundations (Test Chamber)"

# Trained stats, without gear: stat_id -> int. Skill and item requirements read these,
# so taking off a ring can never invalidate something else that is equipped.
var stats: Dictionary = {"might": 10, "dexterity": 10, "resonance": 10, "grit": 10}
# perk_id -> rank taken
var perk_ranks: Dictionary = {}
# "key" or "key:skill_tag" -> summed modifier value from all perks and equipped gear
var _modifiers: Dictionary = {}

# Derived from stats + perks by _recompute_derived()
var max_health: float = 120.0
var health: float = 120.0
var max_energy: float = 60.0
var energy: float = 60.0
var energy_regen_per_sec: float = 5.5
var crit_chance: float = 0.05
var crit_multiplier: float = CombatMath.BASE_CRIT_MULTIPLIER

var health_flask_charges: int = 3
var health_flask_max: int = 3
var energy_flask_charges: int = 2
var energy_flask_max: int = 2

var primary_skill_id: String = "rending_cleave"
# Always ACTIVE_SLOT_COUNT long; "" marks an empty slot.
var active_skill_slots: Array[String] = ["", "", "", ""]
var unlocked_skills: Array[String] = []

# skill_id -> { "rank": int, "xp": int, "xp_needed": int }
var skill_progress: Dictionary = {}

var inventory: Inventory = Inventory.new()


func _ready() -> void:
	inventory.changed.connect(inventory_changed.emit)
	inventory.equipment_changed.connect(_on_equipment_changed)
	init_character("delver")


func _process(delta: float) -> void:
	if energy < max_energy:
		energy = minf(max_energy, energy + energy_regen_per_sec * delta)
		stats_changed.emit()


func init_character(class_id: String) -> void:
	active_class_id = class_id
	character_level = 1
	character_xp = 0
	character_xp_needed = CombatMath.character_xp_needed(1)
	unspent_stat_points = 0
	unspent_perk_points = 0
	perk_ranks.clear()
	skill_progress.clear()
	unlocked_skills.clear()
	inventory.clear()
	active_skill_slots.fill("")

	var cls := DataLoader.get_class_def(class_id)
	var base_stats: Dictionary = cls.get("base_stats", {})
	for stat in STAT_IDS:
		stats[stat] = int(base_stats.get(stat, 10))
	primary_skill_id = String(cls.get("primary_skill", "rending_cleave"))
	unlocked_skills.append(primary_skill_id)
	_ensure_skill_tracked(primary_skill_id)
	var slot := 0
	for starter in cls.get("starting_skills", []):
		var sid := String(starter)
		unlocked_skills.append(sid)
		_ensure_skill_tracked(sid)
		if slot < ACTIVE_SLOT_COUNT:
			active_skill_slots[slot] = sid
			slot += 1

	_recompute_derived()
	health = max_health
	energy = max_energy
	stats_changed.emit()
	flasks_changed.emit()
	progression_changed.emit()
	loadout_changed.emit()


# --- Stats, perks and derived values -----------------------------------------

func get_stat(stat: String) -> int:
	return int(stats.get(stat, 0))


## Trained stat plus gear bonuses. This is what combat formulas use.
func get_total_stat(stat: String) -> int:
	return get_stat(stat) + int(get_modifier(stat))


func get_modifier(key: String) -> float:
	return float(_modifiers.get(key, 0.0))


func spend_stat_point(stat: String) -> bool:
	if unspent_stat_points <= 0 or not STAT_IDS.has(stat):
		return false
	unspent_stat_points -= 1
	stats[stat] = get_stat(stat) + 1
	_recompute_derived()
	stats_changed.emit()
	progression_changed.emit()
	return true


func get_perk_rank(perk_id: String) -> int:
	return int(perk_ranks.get(perk_id, 0))


func is_perk_in_pool(perk_id: String) -> bool:
	var owner_class := String(DataLoader.get_perk_def(perk_id).get("owner_class", ""))
	return owner_class == "any" or owner_class == active_class_id


## Empty string when the perk can be taken, otherwise a short reason for the UI.
func get_perk_lock_reason(perk_id: String) -> String:
	var perk := DataLoader.get_perk_def(perk_id)
	if perk.is_empty() or not is_perk_in_pool(perk_id):
		return "Unavailable"
	if get_perk_rank(perk_id) >= int(perk.get("max_rank", 1)):
		return "Mastered"
	var min_level := int(perk.get("min_level", 1))
	if character_level < min_level:
		return "Level %d" % min_level
	for required: String in perk.get("requires_perks", []):
		if get_perk_rank(required) <= 0:
			return "Needs %s" % String(DataLoader.get_perk_def(required).get("name", required))
	return ""


func take_perk(perk_id: String) -> bool:
	if unspent_perk_points <= 0 or not get_perk_lock_reason(perk_id).is_empty():
		return false
	unspent_perk_points -= 1
	perk_ranks[perk_id] = get_perk_rank(perk_id) + 1
	_recompute_derived()
	stats_changed.emit()
	progression_changed.emit()
	return true


## Points the player can act on now; perk points stop counting once every perk is taken.
func get_spendable_points() -> int:
	var total := unspent_stat_points
	if unspent_perk_points > 0:
		for perk_id: String in DataLoader.perks_by_id:
			if get_perk_lock_reason(perk_id).is_empty():
				return total + unspent_perk_points
	return total


func _add_modifiers(modifiers: Array, times: int) -> void:
	for modifier: Dictionary in modifiers:
		var key := ItemText.modifier_id(modifier)
		_modifiers[key] = get_modifier(key) + float(modifier.get("value", 0.0)) * times


func _on_equipment_changed() -> void:
	# No refill here, or swapping a health item on and off would heal for free.
	_recompute_derived(false)
	stats_changed.emit()


func _recompute_derived(fill_growth: bool = true) -> void:
	_modifiers.clear()
	for perk_id: String in perk_ranks:
		_add_modifiers(DataLoader.get_perk_def(perk_id).get("modifiers", []), get_perk_rank(perk_id))
	for slot: String in inventory.equipped:
		_add_modifiers(inventory.equipped[slot]["modifiers"], 1)

	var old_max_health := max_health
	var old_max_energy := max_energy
	max_health = (CombatMath.max_health(get_total_stat("grit")) + get_modifier("max_health")) * (1.0 + get_modifier("max_health_pct"))
	max_energy = (CombatMath.max_energy(get_total_stat("resonance")) + get_modifier("max_energy")) * (1.0 + get_modifier("max_energy_pct"))
	# Growing a pool by leveling also fills the new part of it. A fallen character stays at 0 health.
	if health > 0.0:
		health = clampf(health + (maxf(0.0, max_health - old_max_health) if fill_growth else 0.0), 1.0, max_health)
	energy = clampf(energy + (maxf(0.0, max_energy - old_max_energy) if fill_growth else 0.0), 0.0, max_energy)
	energy_regen_per_sec = CombatMath.energy_regen(get_total_stat("resonance")) * (1.0 + get_modifier("energy_regen_pct"))
	crit_chance = minf(
		CombatMath.MAX_CRIT_CHANCE,
		CombatMath.crit_chance(get_total_stat("dexterity")) + get_modifier("crit_chance")
	)
	crit_multiplier = CombatMath.BASE_CRIT_MULTIPLIER + get_modifier("crit_damage")


# --- Gear ---------------------------------------------------------------------------

func get_item_missing_requirements(item: Dictionary) -> String:
	return _missing_stats(DataLoader.item_bases_by_id[item["base_id"]].get("requirements", {}))


func equip_item(uid: int) -> bool:
	var item := inventory.find_in_bag(uid)
	if item.is_empty() or not get_item_missing_requirements(item).is_empty():
		return false
	return inventory.equip(uid)


## Heals from life-on-hit gear. Called once per enemy struck.
func register_hit() -> void:
	var heal := get_modifier("health_on_hit")
	if heal > 0.0 and health > 0.0:
		health = minf(max_health, health + heal)
		stats_changed.emit()


# --- Character XP -------------------------------------------------------------

func register_kill(xp_reward: int) -> void:
	if health > 0.0:
		health = minf(max_health, health + get_modifier("health_on_kill"))
	energy = minf(max_energy, energy + get_modifier("energy_on_kill"))
	stats_changed.emit()
	grant_character_xp(xp_reward)


func grant_character_xp(amount: int) -> void:
	character_xp += amount
	var gained_level := false
	while character_xp >= character_xp_needed:
		character_xp -= character_xp_needed
		character_level += 1
		character_xp_needed = CombatMath.character_xp_needed(character_level)
		unspent_stat_points += STAT_POINTS_PER_LEVEL
		unspent_perk_points += PERK_POINTS_PER_LEVEL
		gained_level = true
	if gained_level:
		if health > 0.0:
			health = max_health
		energy = max_energy
		stats_changed.emit()
		leveled_up.emit(character_level)
	progression_changed.emit()


# --- Skill damage and cooldowns -------------------------------------------------

## A modifier's untagged value plus every value tagged for this skill.
func get_skill_modifier(skill_id: String, key: String) -> float:
	var total := get_modifier(key)
	for tag: String in DataLoader.get_skill_def(skill_id).get("tags", []):
		total += get_modifier(key + ":" + tag)
	return total


func get_bonus_skill_ranks(skill_id: String) -> int:
	return int(get_skill_modifier(skill_id, "skill_rank"))


## Average non-critical damage at the current rank, stats and perks.
func get_skill_damage(skill_id: String) -> float:
	var sdef := DataLoader.get_skill_def(skill_id)
	var bonus := get_skill_modifier(skill_id, "damage_pct")
	var total_stats: Dictionary = {}
	for stat in STAT_IDS:
		total_stats[stat] = get_total_stat(stat)
	return (
		(float(sdef.get("base_damage", 20.0)) + get_modifier("damage_flat"))
		* CombatMath.rank_damage_multiplier(int(get_skill_state(skill_id)["rank"]) + get_bonus_skill_ranks(skill_id))
		* CombatMath.stat_damage_multiplier(sdef.get("scaling", {}), total_stats)
		* (1.0 + bonus)
	)


## Rolls one hit: { "amount": float, "crit": bool }
func roll_skill_hit(skill_id: String) -> Dictionary:
	var amount := get_skill_damage(skill_id)
	amount *= randf_range(1.0 - CombatMath.DAMAGE_VARIANCE, 1.0 + CombatMath.DAMAGE_VARIANCE)
	var crit := randf() < crit_chance
	if crit:
		amount *= crit_multiplier
	return {"amount": amount, "crit": crit}


func get_skill_cooldown(skill_id: String) -> float:
	var base := float(DataLoader.get_skill_def(skill_id).get("cooldown", 0.5))
	return maxf(0.15, base * maxf(CombatMath.MIN_COOLDOWN_MULTIPLIER, 1.0 + get_modifier("cooldown_pct")))


# --- Skill unlocks and loadout --------------------------------------------------

func is_skill_unlocked(skill_id: String) -> bool:
	return unlocked_skills.has(skill_id)


## Unmet stat requirements as "Resonance 7, Might 13", or "" when all are met.
func get_missing_requirements(skill_id: String) -> String:
	return _missing_stats(DataLoader.get_skill_def(skill_id).get("requirements", {}))


func _missing_stats(requirements: Dictionary) -> String:
	var missing: PackedStringArray = []
	for stat: String in requirements:
		if get_stat(stat) < int(requirements[stat]):
			missing.append("%s %d" % [stat.capitalize(), int(requirements[stat])])
	return ", ".join(missing)


## Learns a skill and drops it into the first empty slot if its requirements are met.
func unlock_skill(skill_id: String) -> bool:
	if DataLoader.get_skill_def(skill_id).is_empty() or is_skill_unlocked(skill_id):
		return false
	unlocked_skills.append(skill_id)
	_ensure_skill_tracked(skill_id)
	var slot := active_skill_slots.find("")
	if slot >= 0 and not equip_skill(slot, skill_id):
		slot = -1
	skill_unlocked.emit(skill_id, slot)
	return true


## Puts a skill in a slot. If it already sits in another slot, the two slots swap.
## Skill rank and XP live in skill_progress, so they are untouched by loadout changes.
func equip_skill(slot: int, skill_id: String) -> bool:
	if slot < 0 or slot >= ACTIVE_SLOT_COUNT:
		return false
	if skill_id == primary_skill_id or not is_skill_unlocked(skill_id):
		return false
	if not get_missing_requirements(skill_id).is_empty():
		return false
	var previous_slot := active_skill_slots.find(skill_id)
	if previous_slot == slot:
		return true
	if previous_slot >= 0:
		active_skill_slots[previous_slot] = active_skill_slots[slot]
	active_skill_slots[slot] = skill_id
	loadout_changed.emit()
	return true


# --- Use-based Skill XP -----------------------------------------------------------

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


func record_skill_use(skill_id: String) -> void:
	_ensure_skill_tracked(skill_id)
	var sdef := DataLoader.get_skill_def(skill_id)
	var gain: int = roundi(float(sdef.get("xp_per_use", 15)) * (1.0 + get_modifier("skill_xp_pct")))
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


# --- Energy and flasks --------------------------------------------------------------

func can_spend_energy(cost: float) -> bool:
	return energy >= cost


func spend_energy(cost: float) -> bool:
	if energy < cost:
		return false
	energy = maxf(0.0, energy - cost)
	stats_changed.emit()
	return true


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

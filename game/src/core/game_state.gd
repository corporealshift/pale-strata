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
## A feat shortens running cooldowns; an empty list means every skill.
signal cooldowns_cut(skills: Array, seconds: float)
signal gold_changed
signal buffs_changed

const STAT_IDS: Array[String] = ["might", "dexterity", "resonance", "grit"]
const ACTIVE_SLOT_COUNT: int = 4
const STAT_POINTS_PER_LEVEL: int = 3
const PERK_POINTS_PER_LEVEL: int = 1
## For bringing down each Guardian the first time
const GUARDIAN_FEAT_POINTS: int = 2
const KILLS_PER_FLASK: int = 8
const KILLS_PER_ENERGY_FLASK: int = 10
const BASE_HEALTH_FLASKS: int = 3
const BASE_ENERGY_FLASKS: int = 3

var active_class_id: String = "delver"
var character_level: int = 1
var character_xp: int = 0
var character_xp_needed: int = 100
var unspent_stat_points: int = 0
var unspent_perk_points: int = 0
var current_region_id: String = "pale_shelf"
var current_stratum_name: String = ""
var current_floor: int = 1
## Floors whose Stratum Anchor can be travelled to, in ascending order.
var attuned_floors: Array[int] = []
## Per-ruin fast-travel checkpoints: ruin_id -> sorted Array[int] of attuned floor numbers.
var attuned_floors_by_ruin: Dictionary = {}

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
var health_flask_max: int = BASE_HEALTH_FLASKS
## Kills toward the next health / energy flask charge
var flask_kills: int = 0
var energy_flask_kills: int = 0
var energy_flask_charges: int = BASE_ENERGY_FLASKS
var energy_flask_max: int = BASE_ENERGY_FLASKS

var primary_skill_id: String = "rending_cleave"
# Always ACTIVE_SLOT_COUNT long; "" marks an empty slot.
var active_skill_slots: Array[String] = ["", "", "", ""]
var unlocked_skills: Array[String] = []

# skill_id -> { "rank": int, "xp": int, "xp_needed": int }
var skill_progress: Dictionary = {}
# skill_id -> equipped rune_id ("" or omitted = no rune active)
var equipped_runes: Dictionary = {}

var inventory: Inventory = Inventory.new()
var delve: DelveTracker = DelveTracker.new()
var codex: CodexTracker = CodexTracker.new()
var town_quests: TownQuestTracker = TownQuestTracker.new()
var gold: int = 0
var run_seed: int = 42
var active_save_slot: int = 1
var stratum_1_cleared: bool = false
## tonic_id -> count
var tonics: Dictionary = {}
## Array of { "id": String, "label": String, "color": String, "remaining": float, "duration": float, "modifiers": Array }
var active_buffs: Array[Dictionary] = []
## Strata anomaly of the floor being played, or "". Follows from the run's seed, so not saved.
var floor_anomaly: String = ""
## Pale Shelf landmarks stood at, and valleys walked into
var found_landmarks: Array[String] = []
var explored_zones: Array[String] = []
var _feat_rules: Dictionary = {}
var _buff_tick_accum: float = 0.0
## Bought from Vesper; the next charted floor spends it.
var pending_survey_chart: bool = false
## Id of the one active blessing from camp_services.json, or "".
var camp_blessing: String = ""
# A blessing lasts until the trip it was bought for is over, so it survives waiting at camp.
var _blessing_in_use: bool = false


func _ready() -> void:
	inventory.changed.connect(inventory_changed.emit)
	inventory.equipment_changed.connect(_on_equipment_changed)
	codex.bind(delve)
	town_quests.bind(delve, inventory)
	delve.changed.connect(_refresh_flask_max)
	delve.guardian_first_defeated.connect(func() -> void: grant_feat_points(GUARDIAN_FEAT_POINTS))
	init_character("delver")


func _process(delta: float) -> void:
	# Energy does NOT passively refill over time — manage it via Energy Flasks, shrines, rest, and gear/feats!
	if not active_buffs.is_empty():
		var expired := false
		for i in range(active_buffs.size() - 1, -1, -1):
			active_buffs[i]["remaining"] = float(active_buffs[i]["remaining"]) - delta
			if float(active_buffs[i]["remaining"]) <= 0.0:
				active_buffs.remove_at(i)
				expired = true
		_buff_tick_accum += delta
		if expired:
			_recompute_derived(false)
			stats_changed.emit()
			buffs_changed.emit()
			_buff_tick_accum = 0.0
		elif _buff_tick_accum >= 0.5:
			_buff_tick_accum = 0.0
			buffs_changed.emit()


func init_character(class_id: String) -> void:
	active_class_id = class_id
	character_level = 1
	character_xp = 0
	character_xp_needed = CombatMath.character_xp_needed(1)
	unspent_stat_points = 0
	unspent_perk_points = 0
	perk_ranks.clear()
	skill_progress.clear()
	equipped_runes.clear()
	unlocked_skills.clear()
	inventory.clear()
	delve.reset()
	codex.reset()
	town_quests.reset()
	found_landmarks.clear()
	explored_zones.clear()
	town_quests.record_landmarks(0)
	floor_anomaly = ""
	attuned_floors.clear()
	attuned_floors_by_ruin.clear()
	stratum_1_cleared = false
	gold = 0
	tonics = {"stone_skin": 1, "resonance_surge": 1, "piercing_sight": 0}
	active_buffs.clear()
	pending_survey_chart = false
	camp_blessing = ""
	_blessing_in_use = false
	gold_changed.emit()
	buffs_changed.emit()
	flask_kills = 0
	energy_flask_kills = 0
	health_flask_max = BASE_HEALTH_FLASKS
	health_flask_charges = health_flask_max
	energy_flask_max = BASE_ENERGY_FLASKS
	energy_flask_charges = energy_flask_max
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

	var starter_pick := ItemGenerator.make_starter_weapon(class_id)
	if not starter_pick.is_empty():
		inventory.add(starter_pick)
		inventory.equip(int(starter_pick["uid"]))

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
	var options: Array = perk.get("requires_any", [])
	if not options.is_empty() and not options.any(func(id: String) -> bool: return get_perk_rank(id) > 0):
		return "Needs a confluence"
	return ""


## Pays out the first time only. True when it was new.
func find_landmark(landmark_id: String) -> bool:
	var landmark := DataLoader.get_landmark_def(landmark_id)
	if landmark.is_empty() or found_landmarks.has(landmark_id):
		return false
	found_landmarks.append(landmark_id)
	add_gold(int(landmark["gold"]))
	grant_character_xp(int(landmark["xp"]))
	town_quests.record_landmarks(found_landmarks.size())
	return true


## True the first time.
func explore_zone(zone_id: String) -> bool:
	if explored_zones.has(zone_id):
		return false
	explored_zones.append(zone_id)
	return true


func get_respec_cost() -> int:
	return 50 + 25 * character_level


func get_spent_feat_points() -> int:
	var total := 0
	for perk_id: String in perk_ranks:
		total += get_perk_rank(perk_id)
	return total


## Forgets every feat and hands all their points back.
func respec_feats() -> bool:
	var refund := get_spent_feat_points()
	if refund == 0 or gold < get_respec_cost():
		return false
	gold -= get_respec_cost()
	perk_ranks.clear()
	unspent_perk_points += refund
	_recompute_derived()
	gold_changed.emit()
	stats_changed.emit()
	progression_changed.emit()
	return true


func take_perk(perk_id: String) -> bool:
	if unspent_perk_points <= 0 or not get_perk_lock_reason(perk_id).is_empty():
		return false
	unspent_perk_points -= 1
	perk_ranks[perk_id] = get_perk_rank(perk_id) + 1
	_recompute_derived()
	stats_changed.emit()
	progression_changed.emit()
	return true


## Feat points earned from the story rather than from levels.
func grant_feat_points(amount: int) -> void:
	if amount > 0:
		unspent_perk_points += amount
		progression_changed.emit()


## Overhead marker for a named person where the player is: a town quest or a crew task.
func get_npc_marker(npc_id: String, floor_number: int) -> String:
	if floor_number == -2:
		var state := town_quests.get_npc_state(npc_id)
		if npc_id == "orin" and state != "turnin" and not delve.is_scouted("chalk_foundations"):
			return "offer"
		return state
	return delve.get_member_quest_state(npc_id)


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


## "triggers" or "fusions" of every feat taken, each with its `rank` and a `key` of its own.
func get_feat_rules(kind: String) -> Array:
	return _feat_rules.get(kind, [])


func _collect_feat_rules() -> void:
	_feat_rules = {"triggers": [], "fusions": []}
	for perk_id: String in perk_ranks:
		var perk := DataLoader.get_perk_def(perk_id)
		for kind: String in _feat_rules:
			for rule: Dictionary in perk.get(kind, []):
				var active := {"rank": get_perk_rank(perk_id), "key": "%s/%s/%d" % [perk_id, kind, _feat_rules[kind].size()]}
				_feat_rules[kind].append(rule.merged(active))
	for skill_id: String in equipped_runes:
		if not is_skill_unlocked(skill_id):
			continue
		var rune := get_equipped_rune(skill_id)
		if rune.is_empty():
			continue
		var rune_id := String(rune.get("id", ""))
		for trigger: Dictionary in rune.get("triggers", []):
			var active := {
				"rank": 1,
				"key": "rune/%s/%s/%d" % [skill_id, rune_id, _feat_rules["triggers"].size()],
			}
			var merged := trigger.merged(active)
			if not merged.has("with"):
				merged["with"] = skill_id
			_feat_rules["triggers"].append(merged)


func _on_equipment_changed() -> void:
	# No refill here, or swapping a health item on and off would heal for free.
	_recompute_derived(false)
	stats_changed.emit()


## For code that changed a worn item in place.
func refresh_gear_stats() -> void:
	_on_equipment_changed()


func _recompute_derived(fill_growth: bool = true) -> void:
	_modifiers.clear()
	_collect_feat_rules()
	for perk_id: String in perk_ranks:
		_add_modifiers(DataLoader.get_perk_def(perk_id).get("modifiers", []), get_perk_rank(perk_id))
	for skill_id: String in equipped_runes:
		if not is_skill_unlocked(skill_id):
			continue
		var rune := get_equipped_rune(skill_id)
		if rune.is_empty():
			continue
		var scoped: Array = []
		for m: Dictionary in rune.get("modifiers", []):
			if not m.has("skill") and not m.has("skill_tag"):
				scoped.append(m.merged({"skill": skill_id}))
			else:
				scoped.append(m)
		_add_modifiers(scoped, 1)
	for slot: String in inventory.equipped:
		_add_modifiers(inventory.equipped[slot]["modifiers"], 1)
		_add_modifiers(ItemServices.get_temper_modifiers(inventory.equipped[slot]), 1)
		var ench: Variant = inventory.equipped[slot].get("enchantment", {})
		if ench is Dictionary and ench.has("modifier"):
			_add_modifiers([ench["modifier"]], 1)
	_add_modifiers(SetBonuses.get_modifiers(inventory.equipped), 1)
	for buff: Dictionary in active_buffs:
		_add_modifiers(buff.get("modifiers", []), 1)
	_add_modifiers(DataLoader.get_blessing_def(camp_blessing).get("modifiers", []), 1)
	_add_modifiers(StrataAnomalies.get_def(floor_anomaly).get("modifiers", []), 1)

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
func register_hit(skill_id: String = "") -> void:
	var heal := get_skill_modifier(skill_id, "health_on_hit")
	if heal > 0.0 and health > 0.0:
		health = minf(max_health, health + heal)
		stats_changed.emit()
	var charge := get_skill_modifier(skill_id, "energy_on_hit")
	if charge > 0.0:
		energy = minf(max_energy, energy + charge)
		stats_changed.emit()


# --- Character XP -------------------------------------------------------------

func register_kill(xp_reward: int) -> void:
	if health > 0.0:
		health = minf(max_health, health + get_modifier("health_on_kill"))
	energy = minf(max_energy, energy + get_modifier("energy_on_kill"))
	stats_changed.emit()
	_recharge_flask()
	grant_character_xp(roundi(xp_reward * (1.0 + get_modifier("xp_pct"))))


func _recharge_flask() -> void:
	var changed := false
	if health_flask_charges < health_flask_max:
		flask_kills += 1
		if flask_kills >= KILLS_PER_FLASK:
			flask_kills = 0
			health_flask_charges += 1
			changed = true
	else:
		flask_kills = 0
	if energy_flask_charges < energy_flask_max:
		energy_flask_kills += 1
		if energy_flask_kills >= KILLS_PER_ENERGY_FLASK:
			energy_flask_kills = 0
			energy_flask_charges += 1
			changed = true
	else:
		energy_flask_kills = 0
	if changed:
		flasks_changed.emit()


## Gold and shards found in the ruins, with whatever helps to find more.
func scale_found_gold(amount: int) -> int:
	return roundi(amount * (1.0 + get_modifier("gold_find_pct")))


func scale_found_shards(amount: int) -> int:
	return roundi(amount * (1.0 + get_modifier("shard_find_pct")))


func restore_energy(amount: float) -> void:
	if amount > 0.0:
		energy = minf(max_energy, energy + amount)
		stats_changed.emit()


func restore_health(amount: float) -> void:
	if amount > 0.0 and health > 0.0:
		health = minf(max_health, health + amount)
		stats_changed.emit()


func add_gold(amount: int) -> void:
	if amount <= 0:
		return
	gold += amount
	gold_changed.emit()


func grant_character_xp(amount: int) -> void:
	character_xp += amount
	var gained_level := false
	var learned: Array[String] = []
	while character_xp >= character_xp_needed:
		character_xp -= character_xp_needed
		character_level += 1
		character_xp_needed = CombatMath.character_xp_needed(character_level)
		unspent_stat_points += STAT_POINTS_PER_LEVEL
		unspent_perk_points += PERK_POINTS_PER_LEVEL
		learned.append(_get_milestone_skill(character_level))
		gained_level = true
	if gained_level:
		if health > 0.0:
			health = max_health
		energy = max_energy
		stats_changed.emit()
		leveled_up.emit(character_level)
		for skill_id in learned:
			unlock_skill(skill_id)
	progression_changed.emit()


## Skill a class learns on reaching a level, or "". From "milestones" in classes.json.
func _get_milestone_skill(level: int) -> String:
	return String(DataLoader.get_class_def(active_class_id).get("milestones", {}).get(str(level), ""))


# --- Skill damage and cooldowns -------------------------------------------------

## A modifier's untagged value plus every value for this skill or one of its tags.
func get_skill_modifier(skill_id: String, key: String) -> float:
	var total := get_modifier(key)
	for tag: String in DataLoader.get_skill_def(skill_id).get("tags", []):
		total += get_modifier(key + ":" + tag)
	return total + get_modifier(key + "@" + skill_id)


func get_bonus_skill_ranks(skill_id: String) -> int:
	return int(get_skill_modifier(skill_id, "skill_rank"))


## Effective energy cost accounting for class affinity (-22% own / +40% cross-class) and stats.
func get_skill_energy_cost(skill_id: String) -> float:
	var sdef := DataLoader.get_skill_def(skill_id)
	var base_cost := float(sdef.get("energy_cost", 0.0))
	if base_cost <= 0.0:
		return 0.0
	var total_stats: Dictionary = {}
	for stat in STAT_IDS:
		total_stats[stat] = get_total_stat(stat)
	return CombatMath.skill_energy_cost(
		base_cost,
		String(sdef.get("owner_class", "")),
		active_class_id,
		sdef.get("scaling", {}),
		total_stats,
	) * maxf(0.4, 1.0 + get_skill_modifier(skill_id, "energy_cost_pct"))


func get_skill_affinity_tag(skill_id: String) -> String:
	var owner := String(DataLoader.get_skill_def(skill_id).get("owner_class", ""))
	if owner == active_class_id:
		return "CLASS AFFINITY (-22% EN, +15% DMG)"
	if owner == "strata" or owner.is_empty():
		return "STRATA RELIC"
	return "CROSS-CLASS (+40% EN)"


## Average non-critical damage at the current rank, stats and perks.
func get_skill_damage(skill_id: String) -> float:
	var sdef := DataLoader.get_skill_def(skill_id)
	var bonus := get_skill_modifier(skill_id, "damage_pct")
	var total_stats: Dictionary = {}
	for stat in STAT_IDS:
		total_stats[stat] = get_total_stat(stat)
	var w_mult := float(WeaponProfiles.get_active_profile().get("damage_mult", 1.0)) if skill_id == primary_skill_id else 1.0
	var class_mult := CombatMath.class_skill_damage_mult(String(sdef.get("owner_class", "")), active_class_id)
	return (
		(float(sdef.get("base_damage", 20.0)) + get_modifier("damage_flat"))
		* w_mult
		* class_mult
		* CombatMath.rank_damage_multiplier(int(get_skill_state(skill_id)["rank"]) + get_bonus_skill_ranks(skill_id))
		* CombatMath.stat_damage_multiplier(sdef.get("scaling", {}), total_stats)
		* (1.0 + bonus)
	)


## Rolls one hit: { "amount": float, "crit": bool }
func roll_skill_hit(skill_id: String, crit_bonus: float = 0.0, sure_crit: bool = false) -> Dictionary:
	var amount := get_skill_damage(skill_id)
	amount *= randf_range(1.0 - CombatMath.DAMAGE_VARIANCE, 1.0 + CombatMath.DAMAGE_VARIANCE)
	var extra_crit := float(WeaponProfiles.get_active_profile().get("crit_bonus", 0.0)) if skill_id == primary_skill_id else 0.0
	# crit_chance already holds the untagged part of the modifier.
	extra_crit += crit_bonus + get_skill_modifier(skill_id, "crit_chance") - get_modifier("crit_chance")
	var crit := sure_crit or randf() < minf(CombatMath.MAX_CRIT_CHANCE, crit_chance + extra_crit)
	if crit:
		amount *= crit_multiplier
	return {"amount": amount, "crit": crit}


func get_skill_cooldown(skill_id: String) -> float:
	var base := float(DataLoader.get_skill_def(skill_id).get("cooldown", 0.5))
	if skill_id == primary_skill_id:
		base *= float(WeaponProfiles.get_active_profile().get("cooldown_mult", 1.0))
	return maxf(0.15, base * maxf(CombatMath.MIN_COOLDOWN_MULTIPLIER, 1.0 + get_skill_modifier(skill_id, "cooldown_pct")))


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


func clear_skill_slot(slot: int) -> bool:
	if slot < 0 or slot >= ACTIVE_SLOT_COUNT or active_skill_slots[slot].is_empty():
		return false
	active_skill_slots[slot] = ""
	loadout_changed.emit()
	return true


# --- Lithic Skill Runes --------------------------------------------------------

func get_equipped_rune_id(skill_id: String) -> String:
	return String(equipped_runes.get(skill_id, ""))


func get_equipped_rune(skill_id: String) -> Dictionary:
	var rid := get_equipped_rune_id(skill_id)
	if rid.is_empty():
		return {}
	return DataLoader.get_skill_rune_def(skill_id, rid)


func is_rune_unlocked(skill_id: String, rune_id: String) -> bool:
	if not is_skill_unlocked(skill_id):
		return false
	var rdef := DataLoader.get_skill_rune_def(skill_id, rune_id)
	if rdef.is_empty():
		return false
	var rank := int(get_skill_state(skill_id).get("rank", 1))
	return rank >= int(rdef.get("unlock_rank", 2))


func get_newly_unlocked_runes(skill_id: String, rank: int) -> Array[Dictionary]:
	var unlocked_now: Array[Dictionary] = []
	for rdef: Dictionary in DataLoader.get_skill_runes(skill_id):
		if int(rdef.get("unlock_rank", 2)) == rank:
			unlocked_now.append(rdef)
	return unlocked_now


func equip_skill_rune(skill_id: String, rune_id: String) -> bool:
	if not is_skill_unlocked(skill_id):
		return false
	if rune_id.is_empty():
		if not equipped_runes.has(skill_id):
			return false
		equipped_runes.erase(skill_id)
	else:
		if not is_rune_unlocked(skill_id, rune_id):
			return false
		if get_equipped_rune_id(skill_id) == rune_id:
			return true
		equipped_runes[skill_id] = rune_id
	_recompute_derived(false)
	stats_changed.emit()
	loadout_changed.emit()
	progression_changed.emit()
	return true


func get_skill_color(skill_id: String) -> Color:
	var rune := get_equipped_rune(skill_id)
	if not rune.is_empty() and rune.has("color_hex"):
		return Color(String(rune["color_hex"]))
	return Color(String(DataLoader.get_skill_def(skill_id).get("color_hex", "#f2a94b")))


# --- Enchanting, Strata Tonics & Shrine Buffs ----------------------------------------

func can_enchant_item(item: Dictionary, ench_id: String) -> String:
	if item.is_empty():
		return "Select an item"
	var edef := DataLoader.get_enchantment_def(ench_id)
	if edef.is_empty():
		return "Unknown enchantment"
	var allowed: Array = edef.get("slots", [])
	if not allowed.has(String(item.get("slot", ""))):
		return "Wrong slot"
	if inventory.shards < int(edef.get("shard_cost", 0)):
		return "Need %d shards" % int(edef["shard_cost"])
	if gold < int(edef.get("gold_cost", 0)):
		return "Need %d gold" % int(edef["gold_cost"])
	return ""


func enchant_item(uid: int, ench_id: String) -> bool:
	var item := inventory.find_any(uid)
	if not can_enchant_item(item, ench_id).is_empty():
		return false
	var edef := DataLoader.get_enchantment_def(ench_id)
	inventory.shards -= int(edef.get("shard_cost", 0))
	gold -= int(edef.get("gold_cost", 0))
	item["enchantment"] = {
		"id": ench_id,
		"name": String(edef.get("name", ench_id)),
		"modifier": (edef.get("modifier", {}) as Dictionary).duplicate(true),
	}
	if inventory.is_equipped(uid):
		_recompute_derived(false)
		stats_changed.emit()
	inventory.changed.emit()
	gold_changed.emit()
	return true


func get_tonic_count(tonic_id: String) -> int:
	return int(tonics.get(tonic_id, 0))


func grant_tonic(tonic_id: String, amount: int = 1) -> bool:
	var tdef := DataLoader.get_tonic_def(tonic_id)
	if tdef.is_empty():
		return false
	var cap := int(tdef.get("max_stack", 3))
	var cur := get_tonic_count(tonic_id)
	if cur >= cap:
		return false
	tonics[tonic_id] = mini(cap, cur + amount)
	buffs_changed.emit()
	return true


func buy_tonic(tonic_id: String) -> bool:
	var tdef := DataLoader.get_tonic_def(tonic_id)
	if tdef.is_empty():
		return false
	var cost := int(tdef.get("gold_cost", 30))
	if gold < cost or get_tonic_count(tonic_id) >= int(tdef.get("max_stack", 3)):
		return false
	gold -= cost
	tonics[tonic_id] = get_tonic_count(tonic_id) + 1
	gold_changed.emit()
	buffs_changed.emit()
	return true


func use_tonic(tonic_id: String) -> bool:
	if get_tonic_count(tonic_id) <= 0:
		return false
	var tdef := DataLoader.get_tonic_def(tonic_id)
	if tdef.is_empty():
		return false
	tonics[tonic_id] = get_tonic_count(tonic_id) - 1
	apply_timed_buff(
		"tonic_" + tonic_id,
		String(tdef.get("short_label", tonic_id)),
		String(tdef.get("color_hex", "#e0c070")),
		float(tdef.get("duration", 25.0)) * (1.0 + get_modifier("tonic_duration_pct")),
		tdef.get("modifiers", [])
	)
	return true


func apply_timed_buff(buff_id: String, label: String, color_hex: String, duration: float, modifiers: Array) -> void:
	for i in range(active_buffs.size() - 1, -1, -1):
		if String(active_buffs[i]["id"]) == buff_id:
			active_buffs.remove_at(i)
	active_buffs.append({
		"id": buff_id,
		"label": label,
		"color": color_hex,
		"remaining": duration,
		"duration": duration,
		"modifiers": modifiers.duplicate(true),
	})
	_recompute_derived(false)
	stats_changed.emit()
	buffs_changed.emit()


## A short buff from a feat or skill. Getting it again adds a stack, up to the limit, and
## starts its time over.
func apply_stacking_buff(buff_id: String, label: String, seconds: float, modifiers: Array, max_stacks: int, rank: int) -> void:
	var stacks := 1
	for buff in active_buffs:
		if buff["id"] == buff_id:
			stacks = mini(max_stacks, int(buff.get("stacks", 1)) + 1)
			if stacks == int(buff.get("stacks", 1)):
				buff["remaining"] = seconds
				return
	var scaled := modifiers.map(func(modifier: Dictionary) -> Dictionary:
		return modifier.merged({"value": float(modifier["value"]) * stacks * rank}, true)
	)
	apply_timed_buff(buff_id, label if stacks < 2 else "%s x%d" % [label, stacks], "#ffd98a", seconds, scaled)
	active_buffs.back()["stacks"] = stacks


# --- Camp services: survey charts, blessings and the field still ----------------------

## "" when the chart can be bought, otherwise a short reason for the UI.
func can_buy_survey_chart() -> String:
	if pending_survey_chart:
		return "Chart ready"
	var cost := int(DataLoader.camp_services.get("survey_chart", {}).get("gold", 60))
	return "Need %dg" % cost if gold < cost else ""


func buy_survey_chart() -> bool:
	if not can_buy_survey_chart().is_empty():
		return false
	gold -= int(DataLoader.camp_services.get("survey_chart", {}).get("gold", 60))
	pending_survey_chart = true
	gold_changed.emit()
	return true


## Spends the chart if this floor can be charted. Floor 1 has to be surveyed on foot first.
func consume_survey_chart(floor_number: int) -> bool:
	if not pending_survey_chart or floor_number < 1:
		return false
	if floor_number == 1 and not delve.is_scouted(delve.current_ruin_id):
		return false
	pending_survey_chart = false
	return true


func can_buy_blessing(blessing_id: String) -> String:
	var blessing := DataLoader.get_blessing_def(blessing_id)
	if blessing.is_empty():
		return "Unavailable"
	if camp_blessing == blessing_id:
		return "Active"
	return "Need %dg" % int(blessing["gold"]) if gold < int(blessing["gold"]) else ""


## Replaces any blessing already active.
func buy_blessing(blessing_id: String) -> bool:
	if not can_buy_blessing(blessing_id).is_empty():
		return false
	gold -= int(DataLoader.get_blessing_def(blessing_id)["gold"])
	_set_blessing(blessing_id)
	gold_changed.emit()
	return true


func _set_blessing(blessing_id: String) -> void:
	camp_blessing = blessing_id
	_blessing_in_use = false
	_recompute_derived()
	stats_changed.emit()
	buffs_changed.emit()


## Ibbet's still adds a flask from the moment she sets up.
func _refresh_flask_max() -> void:
	var still: Dictionary = DataLoader.camp_services.get("field_still", {})
	var target := BASE_HEALTH_FLASKS
	if delve.is_recruited(String(still.get("member", ""))):
		target += int(still.get("extra_health_flasks", 1))
	if target == health_flask_max:
		return
	health_flask_charges = clampi(health_flask_charges + maxi(0, target - health_flask_max), 0, target)
	health_flask_max = target
	flasks_changed.emit()


# --- Serialization (Multi-Slot Save/Load) --------------------------------------------

func to_save_dict() -> Dictionary:
	return {
		"version": 1,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"active_class_id": active_class_id,
		"character_level": character_level,
		"character_xp": character_xp,
		"character_xp_needed": character_xp_needed,
		"unspent_stat_points": unspent_stat_points,
		"unspent_perk_points": unspent_perk_points,
		"current_region_id": current_region_id,
		"current_floor": current_floor,
		"attuned_floors": get_attuned_floors(),
		"attuned_floors_by_ruin": attuned_floors_by_ruin.duplicate(true),
		"stats": stats.duplicate(true),
		"perk_ranks": perk_ranks.duplicate(true),
		"health": health,
		"energy": energy,
		"health_flask_charges": health_flask_charges,
		"energy_flask_charges": energy_flask_charges,
		"flask_kills": flask_kills,
		"primary_skill_id": primary_skill_id,
		"active_skill_slots": active_skill_slots.duplicate(),
		"unlocked_skills": unlocked_skills.duplicate(),
		"skill_progress": skill_progress.duplicate(true),
		"equipped_runes": equipped_runes.duplicate(true),
		"inventory": inventory.to_dict(),
		"delve": delve.to_dict(),
		"codex": codex.to_dict(),
		"town_quests": town_quests.to_dict(),
		"found_landmarks": found_landmarks.duplicate(),
		"explored_zones": explored_zones.duplicate(),
		"gold": gold,
		"tonics": tonics.duplicate(true),
		"pending_survey_chart": pending_survey_chart,
		"camp_blessing": camp_blessing,
		"camp_blessing_in_use": _blessing_in_use,
		"run_seed": run_seed,
		"stratum_1_cleared": stratum_1_cleared,
	}


func load_save_dict(data: Dictionary) -> void:
	active_class_id = String(data.get("active_class_id", "delver"))
	init_character(active_class_id)
	character_level = maxi(1, int(data.get("character_level", 1)))
	character_xp = maxi(0, int(data.get("character_xp", 0)))
	character_xp_needed = maxi(50, int(data.get("character_xp_needed", CombatMath.character_xp_needed(character_level))))
	unspent_stat_points = maxi(0, int(data.get("unspent_stat_points", 0)))
	unspent_perk_points = maxi(0, int(data.get("unspent_perk_points", 0)))
	current_region_id = String(data.get("current_region_id", "pale_shelf"))
	current_floor = clampi(int(data.get("current_floor", -2)), -2, 20)
	run_seed = int(data.get("run_seed", 42))
	stratum_1_cleared = bool(data.get("stratum_1_cleared", false))

	var legacy_attuned: Array[int] = []
	for f: Variant in data.get("attuned_floors", []):
		var fn := int(f)
		if fn > 0 and not legacy_attuned.has(fn):
			legacy_attuned.append(fn)
	legacy_attuned.sort()
	attuned_floors.clear()
	attuned_floors_by_ruin.clear()

	var s_dict: Variant = data.get("stats", {})
	if s_dict is Dictionary:
		for stat in STAT_IDS:
			if s_dict.has(stat):
				stats[stat] = int(s_dict[stat])

	perk_ranks.clear()
	var p_dict: Variant = data.get("perk_ranks", {})
	if p_dict is Dictionary:
		for pid: String in p_dict:
			perk_ranks[pid] = int(p_dict[pid])

	primary_skill_id = String(data.get("primary_skill_id", primary_skill_id))
	unlocked_skills.clear()
	for sid: Variant in data.get("unlocked_skills", []):
		unlocked_skills.append(String(sid))
	if not unlocked_skills.has(primary_skill_id):
		unlocked_skills.append(primary_skill_id)

	# Characters from before a milestone existed still learn its skill.
	for level in range(2, character_level + 1):
		var milestone := _get_milestone_skill(level)
		if not milestone.is_empty() and not unlocked_skills.has(milestone):
			unlocked_skills.append(milestone)

	var saved_slots: Array = data.get("active_skill_slots", [])
	active_skill_slots.fill("")
	for i in range(mini(ACTIVE_SLOT_COUNT, saved_slots.size())):
		active_skill_slots[i] = String(saved_slots[i])

	skill_progress.clear()
	var sp_dict: Variant = data.get("skill_progress", {})
	if sp_dict is Dictionary:
		for sid: String in sp_dict:
			if sp_dict[sid] is Dictionary:
				var e: Dictionary = sp_dict[sid]
				skill_progress[sid] = {
					"rank": maxi(1, int(e.get("rank", 1))),
					"xp": maxi(0, int(e.get("xp", 0))),
					"xp_needed": maxi(50, int(e.get("xp_needed", 100))),
				}
	for sid in unlocked_skills:
		_ensure_skill_tracked(sid)

	equipped_runes.clear()
	var r_dict: Variant = data.get("equipped_runes", {})
	if r_dict is Dictionary:
		for sid: String in r_dict:
			var rid := String(r_dict[sid])
			if is_rune_unlocked(sid, rid):
				equipped_runes[sid] = rid

	var inv_dict: Variant = data.get("inventory", {})
	if inv_dict is Dictionary:
		inventory.from_dict(inv_dict)
	var delve_dict: Variant = data.get("delve", {})
	if delve_dict is Dictionary and not delve_dict.is_empty():
		delve.from_dict(delve_dict)
	else:
		delve.reset()
		delve.import_legacy(legacy_attuned, stratum_1_cleared)

	var saved_by_ruin: Variant = data.get("attuned_floors_by_ruin", {})
	if saved_by_ruin is Dictionary and not saved_by_ruin.is_empty():
		for rid_key: Variant in saved_by_ruin:
			var rid := str(rid_key)
			if DelveTracker.get_ruin_def(rid).is_empty():
				continue
			var raw_list: Variant = saved_by_ruin[rid_key]
			if raw_list is Array:
				var cleaned: Array[int] = []
				for fv: Variant in raw_list:
					var fn := int(fv)
					if fn > 0 and not cleaned.has(fn):
						cleaned.append(fn)
				cleaned.sort()
				if not cleaned.is_empty():
					attuned_floors_by_ruin[rid] = cleaned
	elif not legacy_attuned.is_empty():
		# Legacy save migration: old flat checkpoints belonged to Chalk Foundations;
		# any other already-scouted ruin gets its Floor 1 Survey Anchor preserved.
		attuned_floors_by_ruin["chalk_foundations"] = legacy_attuned.duplicate()
		for ruin: Dictionary in DelveTracker.get_ruins():
			var rid := String(ruin["id"])
			if rid != "chalk_foundations" and delve.is_scouted(rid):
				attuned_floors_by_ruin[rid] = [1]
	_sync_active_attuned_floors()
	var codex_dict: Variant = data.get("codex", {})
	codex.from_dict(codex_dict if codex_dict is Dictionary else {})
	var quests_dict: Variant = data.get("town_quests", {})
	town_quests.from_dict(quests_dict if quests_dict is Dictionary else {})
	found_landmarks.clear()
	for id: Variant in data.get("found_landmarks", []):
		if not DataLoader.get_landmark_def(str(id)).is_empty() and not found_landmarks.has(str(id)):
			found_landmarks.append(str(id))
	explored_zones.clear()
	for id: Variant in data.get("explored_zones", []):
		explored_zones.append(str(id))
	town_quests.record_landmarks(found_landmarks.size())
	gold = maxi(0, int(data.get("gold", 0)))

	tonics.clear()
	var t_dict: Variant = data.get("tonics", {})
	if t_dict is Dictionary:
		for tid: String in t_dict:
			tonics[tid] = int(t_dict[tid])
	active_buffs.clear()
	pending_survey_chart = bool(data.get("pending_survey_chart", false))
	var saved_blessing := str(data.get("camp_blessing", ""))
	camp_blessing = saved_blessing if DataLoader.blessings_by_id.has(saved_blessing) else ""
	_blessing_in_use = bool(data.get("camp_blessing_in_use", false))
	_refresh_flask_max()

	_recompute_derived(false)
	health = clampf(float(data.get("health", max_health)), 1.0, max_health)
	energy = clampf(float(data.get("energy", max_energy)), 0.0, max_energy)
	health_flask_charges = clampi(int(data.get("health_flask_charges", health_flask_max)), 0, health_flask_max)
	energy_flask_charges = clampi(int(data.get("energy_flask_charges", energy_flask_max)), 0, energy_flask_max)
	flask_kills = maxi(0, int(data.get("flask_kills", 0)))

	stats_changed.emit()
	flasks_changed.emit()
	progression_changed.emit()
	loadout_changed.emit()
	gold_changed.emit()
	buffs_changed.emit()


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


# --- Floors and anchors ---------------------------------------------------------------

func is_safe_hub() -> bool:
	return current_floor == -2 or current_floor == 0


func set_floor_anomaly(anomaly_id: String) -> void:
	if anomaly_id == floor_anomaly:
		return
	floor_anomaly = anomaly_id
	_recompute_derived(false)
	stats_changed.emit()
	buffs_changed.emit()


func enter_floor(floor_number: int) -> void:
	current_floor = floor_number
	if floor_number > 0:
		_blessing_in_use = not camp_blessing.is_empty()
	elif is_safe_hub() and _blessing_in_use:
		_set_blessing("")
	var rid := delve.current_ruin_id
	var ruin := DelveTracker.get_ruin_def(rid)
	var rname := String(ruin.get("name", "Chalk Foundations"))
	var ruin_cleared := delve.is_cleared(rid)
	if floor_number == -2:
		var suffix := " · Stratum I Cleared" if stratum_1_cleared else ""
		current_stratum_name = "Chalkhead Settlement · Frontier Town%s" % suffix
	elif floor_number == -1:
		current_stratum_name = "The Pale Shelf · Overworld"
	elif floor_number == 0:
		current_stratum_name = "%s Camp · CLEARED" % rname if ruin_cleared else "%s Camp" % rname
	else:
		var max_f := StratumGenerator.get_max_floor()
		var suffix := " · CLEARED" if ruin_cleared else ""
		current_stratum_name = "%s · Floor %d / %d%s" % [rname, floor_number, max_f, suffix]
	delve.record_floor_reached(floor_number)
	progression_changed.emit()


## On death: lose all equipped gear & backpack inventory, clear buffs, and return to Frontier Town.
## Town/Camp Stash, gold, shards, level, perks, skills, and attuned checkpoints remain safe.
func on_player_died() -> int:
	var lost := inventory.clear_carried()
	active_buffs.clear()
	camp_blessing = ""
	_blessing_in_use = false
	current_floor = -2
	_recompute_derived(false)
	rest()
	buffs_changed.emit()
	progression_changed.emit()
	return lost


func _resolve_ruin_id(ruin_id: String = "") -> String:
	if not ruin_id.is_empty():
		return ruin_id
	if delve != null and not delve.current_ruin_id.is_empty():
		return delve.current_ruin_id
	return "chalk_foundations"


func _sync_active_attuned_floors() -> void:
	attuned_floors = get_attuned_floors()


func attune_floor(floor_number: int, ruin_id: String = "") -> void:
	if floor_number <= 0:
		return
	var rid := _resolve_ruin_id(ruin_id)
	var list: Array[int] = get_attuned_floors(rid)
	if not list.has(floor_number):
		list.append(floor_number)
		list.sort()
	attuned_floors_by_ruin[rid] = list
	_sync_active_attuned_floors()


func get_attuned_floors(ruin_id: String = "") -> Array[int]:
	var rid := _resolve_ruin_id(ruin_id)
	var out: Array[int] = []
	var raw: Variant = attuned_floors_by_ruin.get(rid, [])
	if raw is Array:
		for fv: Variant in raw:
			var fn := int(fv)
			if fn > 0 and not out.has(fn):
				out.append(fn)
	out.sort()
	return out


func is_floor_attuned(floor_number: int, ruin_id: String = "") -> bool:
	return get_attuned_floors(ruin_id).has(floor_number)


func has_any_attuned_floors() -> bool:
	for rid: String in attuned_floors_by_ruin:
		var list: Variant = attuned_floors_by_ruin[rid]
		if list is Array and not list.is_empty():
			return true
	return false


func get_fast_travel_ruins() -> Array[String]:
	var out: Array[String] = []
	for ruin: Dictionary in DelveTracker.get_ruins():
		var rid := String(ruin["id"])
		if (delve != null and delve.is_scouted(rid)) or not get_attuned_floors(rid).is_empty():
			out.append(rid)
	return out


## Full health, energy and flasks: at anchors, and when reforming after a fall.
func rest() -> void:
	health = max_health
	energy = max_energy
	health_flask_charges = health_flask_max
	energy_flask_charges = energy_flask_max
	stats_changed.emit()
	flasks_changed.emit()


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
	var yield_mult := maxf(0.5, 1.0 + get_modifier("energy_regen_pct"))
	energy = minf(max_energy, energy + max_energy * 0.65 * yield_mult)
	stats_changed.emit()
	flasks_changed.emit()
	return true

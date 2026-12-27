class_name CombatMath
extends RefCounted
## Pure stat -> combat formulas. Tuned so a level 1 Delver (12/7/5/11) keeps the
## M1A baseline of 120 health, 60 energy and 5.5 energy regen per second.

## A stat of 10 is neutral; each point above or below shifts damage by 4%.
const NEUTRAL_STAT: float = 10.0
const DAMAGE_PER_STAT: float = 0.055
const DAMAGE_PER_SKILL_RANK: float = 0.18
const DAMAGE_VARIANCE: float = 0.08
const BASE_CRIT_MULTIPLIER: float = 1.65
const MAX_CRIT_CHANCE: float = 0.65
const MIN_COOLDOWN_MULTIPLIER: float = 0.4


static func max_health(grit: int) -> float:
	return 50.0 + 7.0 * grit


static func max_energy(resonance: int) -> float:
	return 40.0 + 4.0 * resonance


## Base energy regen kept deliberate so Resonance, energy-on-hit, and flasks matter!
static func energy_regen(resonance: int) -> float:
	return 2.4 + 0.22 * resonance


## Dynamic skill energy cost:
## - Own-class discipline: -22% energy cost
## - Cross-class discipline: +40% energy cost (still castable once stat reqs are met!)
## - Strata relic skills: neutral (1.0x)
## - Stats reduce cost: Resonance (-1.5%/pt above 10) + primary scaling stats (-1.2%/pt above 10)
static func skill_energy_cost(
	base_cost: float,
	owner_class: String,
	active_class: String,
	scaling: Dictionary,
	stats: Dictionary,
) -> float:
	if base_cost <= 0.0:
		return 0.0
	var class_mult := 1.0
	if owner_class == active_class:
		class_mult = 0.78
	elif not owner_class.is_empty() and owner_class != "strata" and owner_class != "any":
		class_mult = 1.40
	var res_eff := (float(stats.get("resonance", 10)) - NEUTRAL_STAT) * 0.015
	var stat_eff := 0.0
	for stat: String in scaling:
		stat_eff += float(scaling[stat]) * (float(stats.get(stat, 10)) - NEUTRAL_STAT) * 0.012
	var total_mult := clampf(class_mult * (1.0 - res_eff - stat_eff), 0.50, 1.75)
	return maxf(2.0, roundf(base_cost * total_mult))


static func class_skill_damage_mult(owner_class: String, active_class: String) -> float:
	return 1.15 if owner_class == active_class else 1.0


static func crit_chance(dexterity: int) -> float:
	return 0.02 + 0.008 * dexterity


static func stat_damage_multiplier(scaling: Dictionary, stats: Dictionary) -> float:
	var mult := 1.0
	for stat: String in scaling:
		mult += float(scaling[stat]) * (float(stats.get(stat, 0)) - NEUTRAL_STAT) * DAMAGE_PER_STAT
	return maxf(0.25, mult)


static func rank_damage_multiplier(rank: int) -> float:
	return 1.0 + DAMAGE_PER_SKILL_RANK * float(rank - 1)


static func character_xp_needed(level: int) -> int:
	return int(round(100.0 * pow(1.35, level - 1)))

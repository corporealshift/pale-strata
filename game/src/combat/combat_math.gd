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


static func energy_regen(resonance: int) -> float:
	return 4.5 + 0.25 * resonance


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

class_name WeaponProfiles
extends RefCounted
## Defines distinct combat behavior, feel, VFX, and damage affinity for every weapon base.

const PROFILES: Dictionary = {
	"unarmed": {
		"label": "FISTS",
		"damage_type": "physical",
		"damage_mult": 0.68,
		"cooldown_mult": 0.88,
		"range_mult": 0.78,
		"arc_dot": 0.35,
		"knockback_mult": 0.65,
		"crit_bonus": 0.0,
		"energy_on_hit": 0.0,
		"heavy_stagger": false,
		"mode": "cleave",
		"color_hex": "#c8b8a4",
		"summary": "Unarmed strike · Physical · Take a weapon at Camp!",
	},
	"survey_pick": {
		"label": "PICK",
		"damage_type": "physical",
		"damage_mult": 1.0,
		"cooldown_mult": 0.92,
		"range_mult": 1.0,
		"arc_dot": 0.36,
		"knockback_mult": 1.0,
		"crit_bonus": 0.0,
		"energy_on_hit": 0.0,
		"heavy_stagger": false,
		"mode": "cleave",
		"color_hex": "#f2a94b",
		"summary": "Snappy pick-axe arc · Physical",
	},
	"breach_maul": {
		"label": "MAUL",
		"damage_type": "quake",
		"damage_mult": 1.30,
		"cooldown_mult": 1.35,
		"range_mult": 1.15,
		"arc_dot": 0.42,
		"knockback_mult": 1.75,
		"crit_bonus": 0.0,
		"energy_on_hit": 0.0,
		"heavy_stagger": true,
		"mode": "maul_crush",
		"color_hex": "#e87838",
		"summary": "Heavy crushing blow · Quake · Staggers foes",
	},
	"tuning_stave": {
		"label": "STAVE",
		"damage_type": "harmonic",
		"damage_mult": 1.04,
		"cooldown_mult": 1.0,
		"range_mult": 1.50,
		"arc_dot": 0.56,
		"knockback_mult": 1.15,
		"crit_bonus": 0.02,
		"energy_on_hit": 4.0,
		"heavy_stagger": false,
		"mode": "harmonic_wave",
		"color_hex": "#5cd8f5",
		"summary": "Long resonant pulse · Harmonic · +4 Energy/hit",
	},
	"harpoon_bow": {
		"label": "BOLT",
		"damage_type": "precision",
		"damage_mult": 0.96,
		"cooldown_mult": 0.85,
		"range_mult": 2.45,
		"arc_dot": 0.86,
		"knockback_mult": 0.78,
		"crit_bonus": 0.08,
		"energy_on_hit": 0.0,
		"heavy_stagger": false,
		"mode": "harpoon_bolt",
		"color_hex": "#9be070",
		"summary": "Long piercing harpoon bolt · Precision · +8% Crit",
	},
	"monolith_hammer": {
		"label": "HAMMER",
		"damage_type": "quake",
		"damage_mult": 1.42,
		"cooldown_mult": 1.42,
		"range_mult": 1.30,
		"arc_dot": 0.26,
		"knockback_mult": 2.0,
		"crit_bonus": 0.04,
		"energy_on_hit": 0.0,
		"heavy_stagger": true,
		"mode": "monolith_quake",
		"color_hex": "#6be6ff",
		"summary": "Colossal shockwave smash · Quake · Huge knockback",
	},
	"fissure_glaive": {
		"label": "GLAIVE",
		"damage_type": "harmonic",
		"damage_mult": 1.14,
		"cooldown_mult": 1.08,
		"range_mult": 1.52,
		"arc_dot": 0.20,
		"knockback_mult": 1.25,
		"crit_bonus": 0.04,
		"energy_on_hit": 2.0,
		"heavy_stagger": false,
		"mode": "cleave",
		"color_hex": "#5ce8d4",
		"summary": "Sweeping crystalline polearm · Harmonic · Wide 1.5x reach",
	},
	"runed_waraxe": {
		"label": "AXE",
		"damage_type": "precision",
		"damage_mult": 1.22,
		"cooldown_mult": 0.96,
		"range_mult": 1.12,
		"arc_dot": 0.30,
		"knockback_mult": 1.30,
		"crit_bonus": 0.14,
		"energy_on_hit": 0.0,
		"heavy_stagger": false,
		"mode": "cleave",
		"color_hex": "#ff8844",
		"summary": "Brutal double-bit waraxe · Precision · +14% Crit",
	},
}


static func get_profile(base_id: String) -> Dictionary:
	return PROFILES.get(base_id, PROFILES["unarmed"])


static func get_active_base_id() -> String:
	var w: Dictionary = GameState.inventory.equipped.get("weapon", {})
	return String(w.get("base_id", "unarmed")) if not w.is_empty() else "unarmed"


static func get_active_profile() -> Dictionary:
	return get_profile(get_active_base_id())

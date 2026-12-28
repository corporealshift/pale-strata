class_name DamageAffinities
extends RefCounted
## Strata damage types and enemy strengths/weaknesses (resistances & vulnerabilities).
## Uses each skill's existing tags from skills.json ("quake", "harmonic", "precision", "physical").

const TYPE_INFO: Dictionary = {
	"quake": {"label": "QUAKE", "color": Color(0.95, 0.56, 0.28)},
	"harmonic": {"label": "HARMONIC", "color": Color(0.38, 0.88, 0.98)},
	"precision": {"label": "PRECISION", "color": Color(0.66, 0.88, 0.44)},
	"physical": {"label": "PHYSICAL", "color": Color(0.92, 0.84, 0.68)},
}

## Enemy kind -> damage_type -> damage multiplier (>1.0 = Vulnerable, <1.0 = Resistant)
const ENEMY_MULT: Dictionary = {
	"husk": {
		"quake": 1.45,
		"precision": 0.65,
	},
	"spitter": {
		"physical": 1.35,
		"quake": 1.30,
		"harmonic": 0.55,
	},
	"stalker": {
		"harmonic": 1.40,
		"precision": 1.35,
		"quake": 0.75,
	},
	"guardian": {
		"harmonic": 1.30,
		"physical": 0.80,
	},
	"dredger": {
		"harmonic": 1.45,
		"quake": 1.15,
		"physical": 0.72,
		"precision": 0.72,
	},
	"acolyte": {
		"physical": 1.40,
		"precision": 1.40,
		"harmonic": 0.55,
	},
	"colossus": {
		"quake": 1.35,
		"harmonic": 1.35,
		"physical": 0.68,
		"precision": 0.65,
	},
	"arbalest": {
		"physical": 1.40,
		"quake": 1.35,
		"precision": 0.75,
	},
	"skitterer": {
		"quake": 1.50,
		"physical": 1.30,
		"precision": 0.75,
	},
	"wraith": {
		"harmonic": 1.45,
		"precision": 1.35,
		"physical": 0.65,
	},
	"cantor": {
		"physical": 1.40,
		"precision": 1.40,
		"harmonic": 0.55,
	},
	"hound": {
		"harmonic": 1.40,
		"quake": 1.30,
		"physical": 0.70,
		"precision": 0.70,
	},
}

const MATCHUP_HINTS: Dictionary = {
	"quake": "Strong vs Husks & Spitters · Weak vs Stalkers",
	"harmonic": "Strong vs Stalkers & Guardians · Weak vs Spitters",
	"precision": "Strong vs Stalkers · Weak vs Husks",
	"physical": "Strong vs Spitters · Neutral vs Husks",
}


static func get_skill_damage_type(skill_id: String) -> String:
	if skill_id == GameState.primary_skill_id:
		return String(WeaponProfiles.get_active_profile().get("damage_type", "physical"))
	var sdef := DataLoader.get_skill_def(skill_id)
	var tags: Array = sdef.get("tags", [])
	# Prioritize distinctive strata affinities over generic physical
	for preferred in ["quake", "harmonic", "precision", "physical"]:
		if tags.has(preferred):
			return preferred
	return "physical"


static func get_enemy_kind(enemy: Node) -> String:
	if enemy == null:
		return ""
	if enemy is StratumGuardian3D:
		return "guardian"
	if enemy is CalcifiedHusk3D:
		return "husk"
	if enemy is QuartzSpitter3D:
		return "spitter"
	if enemy is ChalkStalker3D:
		return "stalker"
	if enemy is VerdigrisDredger3D:
		return "dredger"
	if enemy is ChalkAcolyte3D:
		return "acolyte"
	if enemy is ShaleColossus3D:
		return "colossus"
	if enemy is MarrowArbalest3D:
		return "arbalest"
	if enemy is SaltSkitterer3D:
		return "skitterer"
	if enemy is CisternWraith3D:
		return "wraith"
	if enemy is ChoirCantor3D:
		return "cantor"
	if enemy is KilnHound3D:
		return "hound"
	return ""


## Returns { "mult": float, "tag": String ("WEAK", "RESIST", or ""), "type": String }
static func evaluate(skill_id: String, enemy: Node) -> Dictionary:
	var dtype := get_skill_damage_type(skill_id)
	var ekind := get_enemy_kind(enemy)
	var table: Dictionary = ENEMY_MULT.get(ekind, {})
	var mult: float = float(table.get(dtype, 1.0))
	var status := enemy.get("status") as EnemyStatus
	if status != null:
		mult *= status.get_type_mult(dtype)
	var tag := ""
	if mult >= 1.2:
		tag = "WEAK"
	elif mult <= 0.82:
		tag = "RESIST"
	return {"mult": mult, "tag": tag, "type": dtype}


static func get_type_label(dtype: String) -> String:
	return String(TYPE_INFO.get(dtype, TYPE_INFO["physical"])["label"])


static func get_type_color(dtype: String) -> Color:
	return TYPE_INFO.get(dtype, TYPE_INFO["physical"])["color"]


static func get_hint(dtype: String) -> String:
	return String(MATCHUP_HINTS.get(dtype, ""))

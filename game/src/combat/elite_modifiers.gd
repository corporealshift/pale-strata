class_name EliteModifiers
extends RefCounted
## Promotes select room leaders into Diablo-style Champion / Elite monsters with glowing
## ground aura rings, colored point light, floating affix nameplate, scaled stats,
## and guaranteed Magic/Rare/Relic loot drops via GroundLoot.

const AFFIXES: Array[Dictionary] = [
	{
		"id": "frenzied",
		"title": "FRENZIED CHAMPION",
		"color": Color(1.0, 0.34, 0.24),
		"hp_mult": 1.55,
		"dmg_mult": 1.28,
	},
	{
		"id": "quartz_shelled",
		"title": "QUARTZ-SHELLED ELITE",
		"color": Color(0.28, 0.94, 1.0),
		"hp_mult": 1.95,
		"dmg_mult": 1.15,
	},
	{
		"id": "vampiric",
		"title": "VAMPIRIC CHAMPION",
		"color": Color(0.86, 0.26, 0.96),
		"hp_mult": 1.65,
		"dmg_mult": 1.24,
	},
	{
		"id": "voltaic",
		"title": "VOLTAIC ELITE",
		"color": Color(1.0, 0.80, 0.26),
		"hp_mult": 1.60,
		"dmg_mult": 1.32,
	},
]


## Call BEFORE adding the enemy to the scene tree (or right after — adjusts meta & visuals safely).
static func promote(enemy: Node3D, rng: RandomNumberGenerator, affix_index: int = -1) -> Dictionary:
	if enemy == null:
		return {}
	var idx := affix_index if affix_index >= 0 else rng.randi_range(0, AFFIXES.size() - 1)
	var aff: Dictionary = AFFIXES[idx % AFFIXES.size()]
	var col: Color = aff["color"]

	enemy.set_meta("is_elite", true)
	enemy.set_meta("elite_affix", String(aff["id"]))
	enemy.set_meta("elite_title", String(aff["title"]))
	enemy.set_meta("elite_color", col)

	# Scale combat multipliers prior to _ready() (or update live if already in tree)
	var cur_hp := float(enemy.get("hp_mult")) if enemy.get("hp_mult") != null else 1.0
	var cur_dmg := float(enemy.get("damage_mult")) if enemy.get("damage_mult") != null else 1.0
	enemy.set("hp_mult", cur_hp * float(aff["hp_mult"]))
	enemy.set("damage_mult", cur_dmg * float(aff["dmg_mult"]))
	enemy.scale = Vector3.ONE * 1.16

	# Glowing Champion aura ring at feet
	var ring := MeshInstance3D.new()
	ring.name = "EliteAuraRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.04
	torus.rings = 24
	torus.ring_segments = 8
	ring.mesh = torus
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(col.r, col.g, col.b, 0.78)
	rmat.emission_enabled = true
	rmat.emission = col
	rmat.emission_energy_multiplier = 3.2
	ring.material_override = rmat
	ring.position = Vector3(0.0, 0.08, 0.0)
	enemy.add_child(ring)

	# Colored champion aura light
	var light := OmniLight3D.new()
	light.name = "EliteAuraLight"
	light.light_color = col
	light.light_energy = 2.0
	light.omni_range = 6.2
	light.position = Vector3(0.0, 1.5, 0.0)
	enemy.add_child(light)

	# Crisp billboarded floating Champion title above the monster!
	var lbl := Label3D.new()
	lbl.name = "EliteTitle"
	lbl.text = String(aff["title"])
	lbl.font_size = 34
	lbl.pixel_size = 0.0085
	lbl.modulate = col.lightened(0.25)
	lbl.outline_size = 10
	lbl.outline_modulate = Color(0.04, 0.05, 0.07, 0.95)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.position = Vector3(0.0, 3.15, 0.0)
	enemy.add_child(lbl)

	# Hide aura cleanly when slain
	if enemy.has_signal("killed"):
		enemy.connect("killed", func(_e: Node3D) -> void:
			if is_instance_valid(ring):
				ring.visible = false
			if is_instance_valid(light):
				light.visible = false
			if is_instance_valid(lbl):
				lbl.visible = false
			GameState.register_kill(45)
		)
	return aff


static func is_elite(enemy: Node) -> bool:
	return enemy != null and bool(enemy.get_meta("is_elite", false))

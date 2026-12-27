class_name ProceduralGear3D
extends RefCounted
## Procedural 3D Weapon & Armor Assembler for Pale Strata.
## Combines modular Blender sub-parts (`equipment_parts.glb`) + base gear meshes
## (`equipment_kit.glb`) + curated dark-fantasy strata material palettes + affix-driven
## elemental glow accents so every dropped weapon & armor piece has a unique, deterministic
## 3D look matching its stats, item level, and rarity!

## Curated strata material palettes: [primary_color, secondary_color, metallic, roughness]
const PALETTES: Array[Dictionary] = [
	{"name": "iron", "p": Color(0.32, 0.35, 0.40), "s": Color(0.72, 0.56, 0.28), "m": 0.84, "r": 0.38},
	{"name": "verdigris", "p": Color(0.24, 0.50, 0.44), "s": Color(0.78, 0.60, 0.28), "m": 0.72, "r": 0.44},
	{"name": "basalt", "p": Color(0.16, 0.17, 0.21), "s": Color(0.82, 0.48, 0.22), "m": 0.65, "r": 0.34},
	{"name": "limestone", "p": Color(0.76, 0.73, 0.66), "s": Color(0.26, 0.30, 0.36), "m": 0.12, "r": 0.78},
	{"name": "bone", "p": Color(0.84, 0.78, 0.65), "s": Color(0.36, 0.28, 0.22), "m": 0.08, "r": 0.70},
	{"name": "brass", "p": Color(0.74, 0.56, 0.26), "s": Color(0.24, 0.26, 0.30), "m": 0.86, "r": 0.32},
	{"name": "archivist", "p": Color(0.20, 0.28, 0.46), "s": Color(0.84, 0.68, 0.30), "m": 0.35, "r": 0.58},
	{"name": "gilded_relic", "p": Color(0.86, 0.68, 0.28), "s": Color(0.26, 0.74, 0.72), "m": 0.90, "r": 0.26},
]

const WEAPON_ARCHETYPES: Dictionary = {
	"survey_pick": {"shafts": ["WShaft_wrapped", "WShaft_fluted", "WShaft_bone"], "heads": ["WHead_pick_curved", "WHead_pick_double"]},
	"breach_maul": {"shafts": ["WShaft_fluted", "WShaft_wrapped"], "heads": ["WHead_maul_flanged", "WHead_maul_spiked"]},
	"monolith_hammer": {"shafts": ["WShaft_fluted", "WShaft_bone"], "heads": ["WHead_maul_monolith", "WHead_maul_spiked"]},
	"tuning_stave": {"shafts": ["WShaft_polearm", "WShaft_bone"], "heads": ["WHead_stave_fork"]},
	"fissure_glaive": {"shafts": ["WShaft_polearm", "WShaft_fluted"], "heads": ["WHead_glaive_crescent", "WHead_glaive_serrated"]},
	"runed_waraxe": {"shafts": ["WShaft_wrapped", "WShaft_fluted", "WShaft_bone"], "heads": ["WHead_axe_twin", "WHead_axe_bearded"]},
}

const GUARDS: Array[String] = ["WGuard_collar", "WGuard_wings", "WGuard_rings", "WGuard_spiked"]
const POMMELS: Array[String] = ["WPommel_orb", "WPommel_spike", "WPommel_ring", "WPommel_crystal"]
const HELM_ADDS: Array[String] = ["HAdd_horns_curved", "HAdd_crest_plume", "HAdd_crown_spires", "HAdd_goggles", "HAdd_crystal_tiara", "HAdd_halo_rivets"]
const CHEST_PAULDRONS: Array[String] = ["CPauld_domed", "CPauld_spiked", "CPauld_tusked", "CPauld_crystals"]
const CHEST_BACKS: Array[String] = ["CBack_twin_tanks", "CBack_crystal_rack", "CBack_draped_mantle", "CBack_lantern_pack"]
const CHEST_CORES: Array[String] = ["CCore_crystal", "CCore_gauge"]


## Builds a deterministic procedural 3D visual node for any equipped item!
static func build_item_node(item: Dictionary, base_kit: Node3D, parts_kit: Node3D) -> Node3D:
	var slot := String(item.get("slot", ""))
	var base_id := String(item.get("base_id", ""))
	if base_id.is_empty():
		return null

	var rng := RandomNumberGenerator.new()
	rng.seed = _derive_seed(item)

	var rarity := String(item.get("rarity", "normal"))
	var ilvl := maxi(1, int(item.get("item_level", 1)))
	var theme := _detect_affix_theme(item)
	var palette := _pick_palette(base_id, rarity, rng)
	var mats := _create_material_set(palette, theme["color"], rarity, ilvl)

	var root := Node3D.new()
	root.name = "ProcGear_%s_%s" % [slot, base_id]

	if slot == "weapon":
		_build_weapon(root, base_id, rarity, ilvl, theme, mats, base_kit, parts_kit, rng)
	elif slot == "helm":
		_build_helm(root, base_id, rarity, ilvl, theme, mats, base_kit, parts_kit, rng)
	elif slot == "chest":
		_build_chest(root, base_id, rarity, ilvl, theme, mats, base_kit, parts_kit, rng)
	elif slot == "gloves":
		_build_limb_piece(root, "Glove_" + base_id, rarity, ilvl, mats, base_kit)
	elif slot == "boots":
		_build_limb_piece(root, "Boot_" + base_id, rarity, ilvl, mats, base_kit)

	return root


static func _build_weapon(
	root: Node3D,
	base_id: String,
	rarity: String,
	ilvl: int,
	theme: Dictionary,
	mats: Dictionary,
	base_kit: Node3D,
	parts_kit: Node3D,
	rng: RandomNumberGenerator,
) -> void:
	# Crossbows keep the horizontal prod geometry aligned to ShootCrossbow, plus procedural finish & affix sight!
	if base_id == "harpoon_bow" or parts_kit == null:
		var base_w := _clone_part(base_kit, "Weapon_" + base_id)
		if base_w != null:
			root.add_child(base_w)
			_apply_subtle_tint(base_w, mats["primary_color"], rarity)
		if rarity != "normal" or ilvl >= 3:
			_add_point_glow(root, theme["color"], Vector3(0.0, 0.0, 1.05), 0.55 if rarity == "unique" else 0.40)
		return

	var arch: Dictionary = WEAPON_ARCHETYPES.get(base_id, WEAPON_ARCHETYPES["runed_waraxe"])
	var shafts: Array = arch["shafts"]
	var heads: Array = arch["heads"]

	var shaft_name := String(shafts[rng.randi_range(0, shafts.size() - 1)])
	var head_name := String(heads[rng.randi_range(0, heads.size() - 1)])
	var guard_name := GUARDS[rng.randi_range(0, GUARDS.size() - 1)]
	var pommel_name := POMMELS[rng.randi_range(0, POMMELS.size() - 1)]

	var is_pole := shaft_name == "WShaft_polearm"
	var head_shift := Vector3(0.0, 0.0, 0.16) if (is_pole and not head_name.begins_with("WHead_glaive") and head_name != "WHead_stave_fork") else Vector3.ZERO
	var head_scale := rng.randf_range(0.95, 1.14) + (0.06 if rarity == "unique" else (0.03 if rarity == "rare" else 0.0))

	for part_spec in [
		[shaft_name, Vector3.ZERO, Vector3.ONE],
		[guard_name, head_shift, Vector3.ONE],
		[pommel_name, Vector3(0.0, 0.0, -0.14) if is_pole else Vector3.ZERO, Vector3.ONE],
		[head_name, head_shift, Vector3(head_scale, head_scale, head_scale)],
	]:
		var pn := _clone_part(parts_kit, String(part_spec[0]))
		if pn != null:
			pn.position = part_spec[1]
			pn.scale = part_spec[2]
			_reskin_part(pn, mats)
			root.add_child(pn)

	# Affix-reactive glowing rune/crystal crest on Magic, Rare, Unique, or high-ilvl weapons!
	var want_mod := rarity in ["magic", "rare", "unique"] or ilvl >= 4 or String(theme["id"]) != "neutral"
	if want_mod:
		var mod_name := "WMod_crystal_prism"
		match String(theme["id"]):
			"quake":
				mod_name = "WMod_magma_crest"
			"harmonic":
				mod_name = "WMod_crystal_prism"
			"precision":
				mod_name = "WMod_rune_fangs"
			_:
				mod_name = "WMod_relic_halo" if rarity == "unique" else "WMod_magma_crest"
		var mn := _clone_part(parts_kit, mod_name)
		if mn != null:
			mn.position = head_shift + (Vector3(0.0, 0.0, 0.24) if head_name.begins_with("WHead_glaive") else Vector3.ZERO)
			_reskin_part(mn, mats)
			root.add_child(mn)
		var energy := 0.65 if rarity == "unique" else (0.48 if rarity == "rare" else 0.34)
		_add_point_glow(root, theme["color"], Vector3(0.0, 0.0, 1.25), energy)


static func _build_helm(
	root: Node3D,
	base_id: String,
	rarity: String,
	ilvl: int,
	theme: Dictionary,
	mats: Dictionary,
	base_kit: Node3D,
	parts_kit: Node3D,
	rng: RandomNumberGenerator,
) -> void:
	var base_h := _clone_part(base_kit, "Helm_" + base_id)
	if base_h != null:
		root.add_child(base_h)
		_apply_subtle_tint(base_h, mats["primary_color"], rarity)

	# Subtle crest plume only on simple miners_hood (keep lamp_helm, diving bell, crown, mask & tricorne pure!)
	if parts_kit != null and base_id == "miners_hood" and (rarity in ["rare", "unique"] or ilvl >= 5):
		var hn := _clone_part(parts_kit, "HAdd_crest_plume")
		if hn != null:
			hn.scale = Vector3(0.84, 0.84, 0.84)
			_reskin_part(hn, mats)
			root.add_child(hn)

	if base_id in ["lamp_helm", "verdigris_diving_helm", "ossuary_crown"] or rarity == "unique":
		var col: Color = Color(0.32, 0.96, 0.56) if base_id == "ossuary_crown" else (theme["color"] if rarity == "unique" else Color(1.0, 0.78, 0.34))
		_add_point_glow(root, col, Vector3(0.0, 0.22, 0.42), 0.55)


static func _build_chest(
	root: Node3D,
	base_id: String,
	rarity: String,
	ilvl: int,
	theme: Dictionary,
	mats: Dictionary,
	base_kit: Node3D,
	parts_kit: Node3D,
	rng: RandomNumberGenerator,
) -> void:
	# Each sculpted Chest_<base_id> already carries its matched anatomical cuirass & layered pauldrons!
	# Never double-stack extra pauldrons on top of existing pauldrons!
	var base_c := _clone_part(base_kit, "Chest_" + base_id)
	if base_c != null:
		root.add_child(base_c)
		_apply_subtle_tint(base_c, mats["primary_color"], rarity)

	if parts_kit == null:
		return

	# Optional compact back silhouette ONLY on Rare/Unique chests that do not already carry built-in back gear
	if base_id not in ["dredger_harness", "archivist_mantle"] and (rarity in ["rare", "unique"] or ilvl >= 6):
		var back_pool := ["CBack_crystal_rack", "CBack_lantern_pack"]
		var bn := _clone_part(parts_kit, back_pool[rng.randi_range(0, back_pool.size() - 1)])
		if bn != null:
			bn.scale = Vector3(0.78, 0.78, 0.78)
			bn.position = Vector3(0.0, 0.0, -0.04)
			_reskin_part(bn, mats)
			root.add_child(bn)

	# Subtle glowing chest emblem ONLY on Rare/Unique chests that lack a built-in chest core
	if base_id in ["padded_vest", "shoring_plate"] and rarity in ["rare", "unique"]:
		var cn := _clone_part(parts_kit, CHEST_CORES[rng.randi_range(0, CHEST_CORES.size() - 1)])
		if cn != null:
			cn.scale = Vector3(0.82, 0.82, 0.82)
			_reskin_part(cn, mats)
			root.add_child(cn)


static func _build_limb_piece(root: Node3D, mesh_name: String, rarity: String, _ilvl: int, mats: Dictionary, base_kit: Node3D) -> void:
	var n := _clone_part(base_kit, mesh_name)
	if n != null:
		root.add_child(n)
		_apply_subtle_tint(n, mats["primary_color"], rarity)


# --- Helpers -----------------------------------------------------------------------------

static func _derive_seed(item: Dictionary) -> int:
	if item.has("visual_seed") and int(item["visual_seed"]) != 0:
		return int(item["visual_seed"])
	return hash([
		int(item.get("uid", 0)),
		String(item.get("base_id", "")),
		String(item.get("name", "")),
		int(item.get("item_level", 1)),
		String(item.get("rarity", "normal")),
	])


static func _detect_affix_theme(item: Dictionary) -> Dictionary:
	var scores := {"quake": 0.0, "harmonic": 0.0, "precision": 0.0, "guard": 0.0}
	var all_mods: Array = []
	all_mods.append_array(item.get("modifiers", []))
	var ench: Variant = item.get("enchantment", {})
	if ench is Dictionary and ench.has("modifier"):
		all_mods.append(ench["modifier"])

	for m: Dictionary in all_mods:
		var key := String(m.get("key", ""))
		var tag := String(m.get("skill_tag", ""))
		if tag == "quake" or key == "might" or key == "damage_flat":
			scores["quake"] += 2.0 if tag == "quake" else 1.0
		elif tag == "harmonic" or key == "resonance" or key == "energy_regen_pct" or key == "max_energy":
			scores["harmonic"] += 2.0 if tag == "harmonic" else 1.0
		elif tag == "precision" or key == "dexterity" or key == "crit_chance" or key == "crit_damage":
			scores["precision"] += 2.0 if tag == "precision" else 1.0
		elif key == "grit" or key == "max_health" or key == "damage_taken_pct":
			scores["guard"] += 1.0

	var best_id := "neutral"
	var best_v := 0.5
	for k: String in scores:
		if float(scores[k]) > best_v:
			best_v = float(scores[k])
			best_id = k

	match best_id:
		"quake":
			return {"id": "quake", "color": Color(1.0, 0.54, 0.16)}
		"harmonic":
			return {"id": "harmonic", "color": Color(0.28, 0.94, 1.0)}
		"precision":
			return {"id": "precision", "color": Color(0.38, 0.96, 0.52)}
		"guard":
			return {"id": "guard", "color": Color(0.98, 0.78, 0.34)}
	return {"id": "neutral", "color": Color(0.92, 0.76, 0.42)}


static func _pick_palette(base_id: String, rarity: String, rng: RandomNumberGenerator) -> Dictionary:
	if rarity == "unique" and rng.randf() < 0.60:
		return PALETTES[7]  # gilded_relic
	if base_id.contains("verdigris") or base_id.contains("dredger"):
		return PALETTES[1] if rng.randf() < 0.65 else PALETTES[5]
	if base_id.contains("ossuary") or base_id.contains("stalker"):
		return PALETTES[4] if rng.randf() < 0.65 else PALETTES[3]
	if base_id.contains("archivist"):
		return PALETTES[6] if rng.randf() < 0.70 else PALETTES[5]
	if base_id.contains("fissure"):
		return PALETTES[2] if rng.randf() < 0.70 else PALETTES[0]
	return PALETTES[rng.randi_range(0, PALETTES.size() - 2)]


static func _create_material_set(palette: Dictionary, glow_col: Color, rarity: String, ilvl: int) -> Dictionary:
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = palette["p"]
	pmat.metallic = float(palette["m"])
	pmat.roughness = float(palette["r"])

	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.94, 0.76, 0.30) if rarity in ["rare", "unique"] else palette["s"]
	smat.metallic = 0.86 if rarity in ["rare", "unique"] else 0.72
	smat.roughness = 0.28 if rarity in ["rare", "unique"] else 0.40

	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.30, 0.20, 0.13)
	gmat.roughness = 0.85

	var emat := StandardMaterial3D.new()
	emat.albedo_color = glow_col.lightened(0.25)
	emat.emission_enabled = true
	emat.emission = glow_col
	emat.emission_energy_multiplier = 1.45 + (0.45 if rarity == "unique" else 0.0) + minf(0.35, float(ilvl) * 0.035)
	emat.roughness = 0.18

	return {
		"PartPrimary": pmat,
		"PartSecondary": smat,
		"PartGrip": gmat,
		"PartGlow": emat,
		"primary_color": palette["p"],
	}


static func _reskin_part(node: Node, mats: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var sm := mi.mesh.surface_get_material(si)
				if sm != null and mats.has(sm.resource_name):
					mi.set_surface_override_material(si, mats[sm.resource_name])
				elif sm != null:
					var nm := sm.resource_name
					if nm.contains("Primary"):
						mi.set_surface_override_material(si, mats["PartPrimary"])
					elif nm.contains("Secondary"):
						mi.set_surface_override_material(si, mats["PartSecondary"])
					elif nm.contains("Grip"):
						mi.set_surface_override_material(si, mats["PartGrip"])
					elif nm.contains("Glow"):
						mi.set_surface_override_material(si, mats["PartGlow"])
	for child in node.get_children():
		_reskin_part(child, mats)


static func _apply_subtle_tint(node: Node, tint: Color, rarity: String) -> void:
	if rarity == "normal" or rarity == "common" or rarity.is_empty():
		return
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.metallic = 0.82
	mat.roughness = 0.30
	mat.rim_enabled = true
	mat.rim = 0.50
	match rarity:
		"magic":
			mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.08)
			mat.rim_tint = 0.75
		"rare":
			mat.albedo_color = Color(0.95, 0.74, 0.24, 0.10)
			mat.rim_tint = 0.82
		"unique":
			mat.albedo_color = Color(0.28, 0.88, 0.84, 0.12)
			mat.rim_tint = 0.90
			mat.emission_enabled = true
			mat.emission = Color(0.20, 0.72, 0.68)
			mat.emission_energy_multiplier = 0.20
		_:
			return
	_set_overlay_rec(node, mat)


static func _set_overlay_rec(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = mat
	for child in node.get_children():
		_set_overlay_rec(child, mat)


static func _clone_part(kit: Node3D, prop_name: String) -> Node3D:
	if kit == null:
		return null
	var src := kit.find_child(prop_name, true, false) as Node3D
	if src == null:
		return null
	var copy := src.duplicate() as Node3D
	copy.position = Vector3.ZERO
	copy.rotation = Vector3.ZERO
	return copy


static func _add_point_glow(parent: Node3D, col: Color, pos: Vector3, energy: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = 4.6
	l.position = pos
	parent.add_child(l)

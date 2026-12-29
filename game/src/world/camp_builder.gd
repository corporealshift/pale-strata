class_name CampBuilder
extends RefCounted
## Builds Chalkhead Camp (floor_number = 0): an atmospheric cliffside surface outpost
## perched on the Pale Shelf with a roaring campfire, expedition tents, Enchanter's Anvil,
## persistent Camp Stash, Archivist lore fire (rho-ready), and the ruined stairwell
## descending into Stratum I — Chalk Foundations.

const KIT_PATH := "res://assets/models/stratum1_kit.glb"
const NPC_KIT := "res://assets/models/npc_kit.glb"


static func build() -> StratumFloor:
	var floor_map := StratumFloor.new()
	floor_map.name = "ChalkheadCamp"
	floor_map.floor_number = 0
	floor_map.item_level = 1

	var rect := Rect2(-10.5, -9.0, 21.0, 18.0)
	floor_map.rooms.append({"rect": rect, "kind": {"id": "camp"}})
	floor_map.start_room = 0
	floor_map.anchor_room = 0
	floor_map.exit_room = 0
	floor_map.build_navigation()

	var flagstone := _make_stone("stone_flagstone", 1.15, 0.88, 0.30, Color(1.04, 0.96, 0.84))
	var stone := _make_stone("stone_pillar", 1.1, 0.90, 0.30, Color(0.92, 0.88, 0.80))
	var slate := _make_stone("stone_pillar", 1.15, 0.80, 0.34, Color(0.64, 0.70, 0.78))

	# Main cliffside plateau slab + collider
	var body := StaticBody3D.new()
	body.position = Vector3(0.0, -1.5, 0.0)
	body.collision_layer = StratumFloor.LAYER_SOLID
	body.collision_mask = 0
	var bcol := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(rect.size.x, 3.0, rect.size.y)
	bcol.shape = bshape
	body.add_child(bcol)
	floor_map.add_child(body)

	# Tiled surface courtyard floor (<= 4.5m per tile for Forward Mobile 8-light budget)
	for cx in range(5):
		for cz in range(4):
			var w := rect.size.x / 5.0
			var h := rect.size.y / 4.0
			var box := BoxMesh.new()
			box.size = Vector3(w, 3.0, h)
			var mi := MeshInstance3D.new()
			mi.mesh = box
			mi.material_override = flagstone
			mi.position = Vector3(rect.position.x + w * (cx + 0.5), -1.5, rect.position.y + h * (cz + 0.5))
			floor_map.add_child(mi)

	# Contrasting slate center plaza ring around the roaring campfire
	var plaza := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9.2, 7.6)
	plaza.mesh = pm
	plaza.material_override = slate
	plaza.position = Vector3(0.0, 0.01, 0.4)
	floor_map.add_child(plaza)

	# Invisible chasm safety rails along all 4 cliff edges
	for r_spec in [
		[Vector3(0.0, 1.5, rect.position.y), Vector3(rect.size.x, 3.0, 0.6)],
		[Vector3(0.0, 1.5, rect.end.y), Vector3(rect.size.x, 3.0, 0.6)],
		[Vector3(rect.position.x, 1.5, 0.0), Vector3(0.6, 3.0, rect.size.y)],
		[Vector3(rect.end.x, 1.5, 0.0), Vector3(0.6, 3.0, rect.size.y)],
	]:
		var rb := StaticBody3D.new()
		rb.position = r_spec[0]
		rb.collision_layer = StratumFloor.LAYER_RAIL
		rb.collision_mask = 0
		var rc := CollisionShape3D.new()
		var rs := BoxShape3D.new()
		rs.size = r_spec[1]
		rc.shape = rs
		rb.add_child(rc)
		floor_map.add_child(rb)

	var kit := (load(KIT_PATH) as PackedScene).instantiate()
	var npc_kit := (load(NPC_KIT) as PackedScene).instantiate()

	# Ruined perimeter cliffside battlements on North & West (leaving grand open cliff vistas!)
	for nx in [-7.2, -3.6, 3.6, 7.2]:
		var wall_name := "CloisterArcadeWall" if absf(nx) < 5.0 else "BreachedWall"
		_place_kit(floor_map, kit, wall_name, Vector3(nx, 0.0, rect.position.y - 0.3), 0.0)
	for nz in [-5.4, -1.8, 1.8, 5.4]:
		var w_name := "BreachedWall" if absf(nz) < 3.0 else "CastleButtressWall"
		_place_kit(floor_map, kit, w_name, Vector3(rect.position.x - 0.3, 0.0, nz), 90.0)
	# Low weathered cliffside curb along South & East edges
	for ex in [-6.5, 0.0, 6.5]:
		var curb := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(6.2, 0.56, 0.72)
		curb.mesh = cm
		curb.material_override = stone
		curb.position = Vector3(ex, 0.14, rect.end.y + 0.22)
		floor_map.add_child(curb)
	for ez in [-5.0, 0.0, 5.0]:
		var curb := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.72, 0.56, 5.6)
		curb.mesh = cm
		curb.material_override = stone
		curb.position = Vector3(rect.end.x + 0.22, 0.14, ez)
		floor_map.add_child(curb)

	# 1. Central Roaring Campfire + Archivist Orin lore/rumor station (rho-ready!)
	var fire_pos := Vector3(0.0, 0.0, 0.4)
	_place_kit(floor_map, kit, "CampfirePit", fire_pos, 18.0)
	_add_post(floor_map, fire_pos, 1.0)
	var fire_light := OmniLight3D.new()
	fire_light.light_color = Color(1.0, 0.62, 0.24)
	fire_light.light_energy = 4.4
	fire_light.omni_range = 15.0
	fire_light.omni_attenuation = 1.15
	fire_light.position = fire_pos + Vector3(0.0, 1.4, 0.0)
	floor_map.add_child(fire_light)
	var archivist := CampStation3D.new()
	archivist.position = Vector3(1.6, 0.0, 1.6)
	archivist.setup("archivist", "Archivist Orin", "SPEAK / REST", Color(0.95, 0.84, 0.58), 2.1, 3.0)
	floor_map.add_child(archivist)
	floor_map.extra_interactables.append(archivist)
	var orin_npc := _place_npc(floor_map, npc_kit, "NPC_ArchivistOrin", Vector3(2.2, 0.0, 1.1), -42.0, "archivist", 0.3)
	if orin_npc != null:
		archivist.linked_npc = orin_npc
		orin_npc.set_ambient_lines(_overheard("orin"), "Archivist Orin", "orin")

	# Expedition Lead — Maren Tolliver (manages deployed Archivist Guild specialists & delve tasks!)
	var lead_st := CampStation3D.new()
	lead_st.position = Vector3(-2.6, 0.0, 2.6)
	lead_st.setup("expedition_lead", "Maren · Expedition Lead", "SPEAK · QUESTS", Color(0.95, 0.84, 0.58), 2.2, 3.0)
	floor_map.add_child(lead_st)
	floor_map.extra_interactables.append(lead_st)
	var maren_npc := _place_npc(floor_map, npc_kit, "NPC_MarenLead", Vector3(-3.1, 0.0, 2.1), 35.0, "idle", 1.4)
	if maren_npc != null:
		lead_st.linked_npc = maren_npc
		maren_npc.set_ambient_lines(_overheard("maren"), "Maren Tolliver", "expedition_lead")
		maren_npc.set_quest_marker(GameState.delve.get_member_quest_state("expedition_lead"))
	var fire_sparks := WorldParticles.create_forge_sparks(Color(1.0, 0.60, 0.20))
	fire_sparks.position = fire_pos + Vector3(0.0, 0.8, 0.0)
	floor_map.add_child(fire_sparks)

	# 2. North Grand Ruined Archway — Descent Gate into active Ruin (turns golden when Delve Cleared!)
	var rid := GameState.delve.current_ruin_id if GameState.delve != null else "chalk_foundations"
	var ruin_name := String(DelveTracker.get_ruin_def(rid).get("name", "Chalk Foundations"))
	var ruin_cleared := GameState.delve != null and GameState.delve.is_cleared(rid)
	var gate_pos := Vector3(0.0, 0.0, -7.2)
	_place_kit(floor_map, kit, "MegalithArch", gate_pos, 0.0)
	_place_kit(floor_map, kit, "TatteredBanner", Vector3(-3.4, 0.0, -8.5), 0.0)
	_place_kit(floor_map, kit, "TatteredBanner", Vector3(3.4, 0.0, -8.5), 0.0)
	for sgn in [-2.6, 2.6]:
		_place_kit(floor_map, kit, "AncientBrazier", Vector3(sgn, 0.0, -6.2), 0.0)
		var bl := OmniLight3D.new()
		bl.light_color = Color(1.0, 0.86, 0.36) if ruin_cleared else Color(1.0, 0.62, 0.24)
		bl.light_energy = 3.6 if ruin_cleared else 2.6
		bl.omni_range = 10.0 if ruin_cleared else 8.0
		bl.position = Vector3(sgn, 1.5, -6.2)
		floor_map.add_child(bl)
	var gate_station := CampStation3D.new()
	gate_station.position = Vector3(0.0, 0.0, -6.4)
	if ruin_cleared:
		gate_station.setup("camp_descent", "%s · DELVE CLEARED" % ruin_name, "ENTER CLEARED RUIN / FAST TRAVEL", Color(1.0, 0.86, 0.40), 3.6, 3.4)
		# Golden Guild Victory Obelisk & celebratory banner right beside the archway
		var trophy_pos := Vector3(0.0, 0.0, -3.2)
		var plinth := MeshInstance3D.new()
		var pm_cyl := CylinderMesh.new()
		pm_cyl.top_radius = 0.42
		pm_cyl.bottom_radius = 0.56
		pm_cyl.height = 1.05
		plinth.mesh = pm_cyl
		plinth.material_override = stone
		plinth.position = trophy_pos + Vector3(0.0, 0.52, 0.0)
		floor_map.add_child(plinth)
		var crystal := MeshInstance3D.new()
		var cm_prism := CylinderMesh.new()
		cm_prism.top_radius = 0.02
		cm_prism.bottom_radius = 0.26
		cm_prism.height = 0.92
		cm_prism.radial_segments = 6
		crystal.mesh = cm_prism
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(1.0, 0.88, 0.44)
		cmat.emission_enabled = true
		cmat.emission = Color(1.0, 0.82, 0.32)
		cmat.emission_energy_multiplier = 2.4
		crystal.material_override = cmat
		crystal.position = trophy_pos + Vector3(0.0, 1.52, 0.0)
		floor_map.add_child(crystal)
		var banner_lbl := Label3D.new()
		banner_lbl.text = "%s\nDELVE COMPLETE" % ruin_name.to_upper()
		banner_lbl.font_size = 34
		banner_lbl.pixel_size = 0.008
		banner_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		banner_lbl.modulate = Color(1.0, 0.88, 0.44)
		banner_lbl.outline_size = 10
		banner_lbl.outline_modulate = Color(0.06, 0.05, 0.03, 0.96)
		banner_lbl.position = trophy_pos + Vector3(0.0, 2.55, 0.0)
		floor_map.add_child(banner_lbl)
		var v_sparks := WorldParticles.create_forge_sparks(Color(1.0, 0.86, 0.38))
		v_sparks.position = trophy_pos + Vector3(0.0, 1.4, 0.0)
		floor_map.add_child(v_sparks)
		_add_post(floor_map, trophy_pos, 0.65)
	else:
		gate_station.setup("camp_descent", "%s · Fast Travel" % ruin_name, "DESCEND / FAST TRAVEL", Color(0.45, 0.90, 1.0), 3.4, 3.4)
	floor_map.add_child(gate_station)
	floor_map.extra_interactables.append(gate_station)

	# South trailhead leading back out onto The Pale Shelf Overworld!
	var south_trail := CampStation3D.new()
	south_trail.position = Vector3(0.0, 0.0, 7.6)
	south_trail.setup("to_overworld", "The Pale Shelf", "RETURN TO OVERWORLD", Color(0.95, 0.84, 0.56), 2.8, 3.2)
	floor_map.add_child(south_trail)
	floor_map.extra_interactables.append(south_trail)

	# 3. West Wing — Expedition Tent & Sera's Lithic Enchanting Anvil (+ Tonic Apothecary)
	_place_kit(floor_map, kit, "CampTent", Vector3(-6.8, 0.0, -3.6), 32.0)
	_add_post(floor_map, Vector3(-6.8, 0.0, -3.6), 1.8)
	var anvil_pos := Vector3(-5.2, 0.0, 1.2)
	_place_kit(floor_map, kit, "EnchanterAnvil", anvil_pos, 22.0)
	_add_post(floor_map, anvil_pos, 0.9)
	var ench_light := OmniLight3D.new()
	ench_light.light_color = Color(0.36, 0.88, 1.0)
	ench_light.light_energy = 2.0
	ench_light.omni_range = 6.5
	ench_light.position = anvil_pos + Vector3(0.0, 1.6, 0.0)
	floor_map.add_child(ench_light)
	var enchanter := CampStation3D.new()
	enchanter.position = anvil_pos
	enchanter.setup("enchanter", "Sera · Enchanter & Tonics", "SPEAK / ENCHANT", Color(0.46, 0.90, 1.0), 2.2, 3.0)
	floor_map.add_child(enchanter)
	floor_map.extra_interactables.append(enchanter)
	var sera_npc := _place_npc(floor_map, npc_kit, "NPC_SeraSmith", anvil_pos + Vector3(-1.1, 0.0, -0.5), 62.0, "smith", 0.9)
	if sera_npc != null:
		enchanter.linked_npc = sera_npc
		sera_npc.set_ambient_lines(_overheard("sera"), "Sera", "lithic_enchanter")
		sera_npc.set_quest_marker(GameState.delve.get_member_quest_state("lithic_enchanter"))

	# 3b. Lithic Crucible Basin — Combine, Fuse & Ascend gear between delves!
	var cruc_pos := Vector3(-3.8, 0.0, -3.0)
	_place_kit(floor_map, kit, "EnchanterAnvil", cruc_pos, -40.0)
	_add_post(floor_map, cruc_pos, 0.88)
	var cruc_light := OmniLight3D.new()
	cruc_light.light_color = Color(0.96, 0.74, 0.28)
	cruc_light.light_energy = 2.4
	cruc_light.omni_range = 7.0
	cruc_light.position = cruc_pos + Vector3(0.0, 1.6, 0.0)
	floor_map.add_child(cruc_light)
	var cruc_st := CampStation3D.new()
	cruc_st.position = cruc_pos
	cruc_st.setup("crucible", "Lithic Crucible", "COMBINE / FUSE GEAR", Color(0.98, 0.78, 0.34), 2.2, 3.0)
	floor_map.add_child(cruc_st)
	floor_map.extra_interactables.append(cruc_st)

	# 4. East Wing — Expedition Supply Tent, Weapon Rack & Persistent Camp Stash Chest!
	_place_kit(floor_map, kit, "CampTent", Vector3(6.6, 0.0, -3.4), -35.0)
	_add_post(floor_map, Vector3(6.6, 0.0, -3.4), 1.8)
	var stash_light := OmniLight3D.new()
	stash_light.light_color = Color(1.0, 0.76, 0.38)
	stash_light.light_energy = 1.9
	stash_light.omni_range = 7.5
	stash_light.position = Vector3(5.6, 1.8, 0.5)
	floor_map.add_child(stash_light)
	var rack_pos := Vector3(7.4, 0.0, 1.8)
	_place_kit(floor_map, kit, "WeaponRack", rack_pos, -90.0)
	_add_post(floor_map, rack_pos, 0.85)
	var rack_station := CampStation3D.new()
	rack_station.position = rack_pos
	rack_station.setup("weapon_rack", "Spare Gear Rack", "TAKE SPARE PICK", Color(0.86, 0.78, 0.62), 2.1, 2.7)
	floor_map.add_child(rack_station)
	floor_map.extra_interactables.append(rack_station)
	var stash_pos := Vector3(5.2, 0.0, 2.2)
	_place_kit(floor_map, kit, "TreasureChestClosed", stash_pos, -25.0)
	_add_post(floor_map, stash_pos, 0.85)
	var stash_station := CampStation3D.new()
	stash_station.position = stash_pos
	stash_station.setup("stash", "Camp Stash", "OPEN STASH", Color(1.0, 0.82, 0.36), 1.8, 2.9)
	floor_map.add_child(stash_station)
	floor_map.extra_interactables.append(stash_station)

	# Overgrown cliffside props, gnarled courtyard tree, moss & distant ruined skyline outside camp!
	_place_kit(floor_map, kit, "RuinedCourtyardTree", Vector3(-6.4, 0.0, 5.4), 45.0)
	_add_post(floor_map, Vector3(-6.4, 0.0, 5.4), 0.85)
	_place_kit(floor_map, kit, "RuinedTable", Vector3(3.2, 0.0, 5.2), -15.0)
	_add_post(floor_map, Vector3(3.2, 0.0, 5.2), 0.95)
	for fpos in [Vector3(-4.0, 0.0, -7.8), Vector3(4.5, 0.0, -7.6), Vector3(-8.4, 0.0, 3.5), Vector3(6.2, 0.0, 5.8)]:
		_place_kit(floor_map, kit, "MossyFernClump", fpos, fpos.x * 23.0)
	_place_kit(floor_map, kit, "MossySoilPatch", Vector3(-4.5, 0.0, 4.4), 15.0)
	_place_kit(floor_map, kit, "MossySoilPatch", Vector3(5.2, 0.0, -0.8), 110.0)

	# Dramatic cliffside exterior ruins looming across the Pale Shelf canyon!
	_place_kit_scaled(floor_map, kit, "OuterCastleWallSpan", Vector3(-4.0, -3.5, -22.0), 8.0, Vector3(1.2, 1.2, 1.2))
	_place_kit_scaled(floor_map, kit, "DistantRuinedTower", Vector3(11.0, -2.8, -21.0), 35.0, Vector3(1.3, 1.45, 1.3))
	_place_kit_scaled(floor_map, kit, "DistantRuinedTower", Vector3(-22.0, -3.2, -10.0), 120.0, Vector3(1.15, 1.25, 1.15))
	_place_kit(floor_map, kit, "CliffsideOutcrop", Vector3(-13.5, -0.5, 2.0), 90.0)
	_place_kit(floor_map, kit, "CliffsideOutcrop", Vector3(0.0, -0.6, -12.5), 10.0)

	# 5. Physically spawn ALL other deployed Archivist Guild crew & unlocked specialists!
	_spawn_deployed_specialists(floor_map, npc_kit)

	# Leave abyss open below the cliffside camp so the painted citadel chasm vista shines through!
	kit.free()
	npc_kit.free()
	return floor_map


static func _spawn_deployed_specialists(floor_map: StratumFloor, npc_kit: Node3D) -> void:
	var model_for_member := {
		"field_smith": "NPC_Miner",
		"merchant": "NPC_QuartermasterBram",
		"tonic_brewer": "NPC_Herbalist",
		"master_mason": "NPC_Miner",
		"bone_reader": "NPC_Scholar",
		"metallurgist": "NPC_SeraSmith",
		"cartographer": "NPC_Townsman",
		"hydrologist": "NPC_Scholar",
	}
	var spot_overrides := {
		"field_smith": Vector3(-3.8, 0.0, 5.6),
		"merchant": Vector3(3.8, 0.0, -2.2),
		"tonic_brewer": Vector3(6.8, 0.0, -0.2),
		"master_mason": Vector3(-7.6, 0.0, 6.2),
		"bone_reader": Vector3(7.6, 0.0, 5.2),
		"metallurgist": Vector3(-7.2, 0.0, -6.2),
		"cartographer": Vector3(7.6, 0.0, -6.2),
		"hydrologist": Vector3(2.8, 0.0, 6.4),
	}
	var idx := 0
	for member: Dictionary in GameState.delve.get_deployed_crew():
		var mid := String(member.get("id", ""))
		if mid == "expedition_lead" or mid == "lithic_enchanter" or mid.is_empty():
			continue
		var pos: Vector3 = spot_overrides.get(mid, Vector3.ZERO)
		if pos == Vector3.ZERO:
			var raw_spot: Array = member.get("camp_spot", [0.0, 0.0])
			pos = Vector3(clampf(float(raw_spot[0]), -8.5, 8.5), 0.0, clampf(float(raw_spot[1]), -6.5, 6.8))
		var to_fire := Vector3(0.0, 0.0, 0.4) - pos
		var yaw_deg := rad_to_deg(atan2(to_fire.x, to_fire.z))
		var model_name := String(model_for_member.get(mid, "NPC_Scholar"))
		var style := "archivist" if (mid == "bone_reader" or mid == "hydrologist" or mid == "tonic_brewer") else "idle"
		var npc := _place_npc(floor_map, npc_kit, model_name, pos, yaw_deg, style, 0.7 + float(idx) * 1.1)
		var col := Color(String(member.get("color_hex", "#e8c474")))
		var full_name := String(member.get("name", mid))
		var short_name := full_name.split(" ")[0] if full_name.contains(" ") and not full_name.begins_with("Old ") else full_name
		var st := CampStation3D.new()
		st.position = pos + to_fire.normalized() * 0.75
		st.setup(
			"crew_" + mid,
			"%s · %s" % [short_name, String(member.get("role", "Specialist"))],
			"SPEAK · QUESTS",
			col,
			2.12,
			2.9
		)
		st.linked_npc = npc
		floor_map.add_child(st)
		floor_map.extra_interactables.append(st)
		if npc != null:
			var greet := String(member.get("greeting", ""))
			var barks: Array[String] = []
			if not greet.is_empty():
				barks.append(greet)
			barks.append_array(_overheard(mid))
			npc.set_ambient_lines(barks, String(member.get("name", mid)), mid)
			npc.set_quest_marker(GameState.delve.get_member_quest_state(mid))
		idx += 1


static func _overheard(speaker: String) -> Array[String]:
	return DataLoader.get_ambient_lines(speaker, String(GameState.delve.get_current_act().get("id", "")), "camp")


static func _place_npc(floor_map: StratumFloor, kit: Node3D, prop: String, pos: Vector3, yaw: float, style: String, phase: float) -> TownNpc3D:
	var model := TownNpc3D.instantiate_npc_model(prop, kit)
	if model == null:
		return null
	var npc := TownNpc3D.new()
	npc.position = pos
	npc.setup(model, yaw, style, phase)
	floor_map.add_child(npc)
	_add_post(floor_map, pos, 0.42)
	return npc


static func _make_stone(stem: String, normal_scale: float, roughness: float, uv_scale: float, tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/%s_albedo.png" % stem)
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/%s_normal.png" % stem)
	mat.normal_scale = normal_scale
	mat.roughness_texture = load("res://assets/textures/%s_roughness.png" % stem)
	mat.roughness = roughness
	mat.albedo_color = tint
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	return mat


static func _add_post(floor_map: StratumFloor, pos: Vector3, radius: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos + Vector3(0.0, 1.75, 0.0)
	body.collision_layer = StratumFloor.LAYER_SOLID
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 3.5
	col.shape = cyl
	body.add_child(col)
	floor_map.add_child(body)
	floor_map.add_prop(pos, radius)


static func _place_kit(floor_map: StratumFloor, kit: Node3D, prop: String, pos: Vector3, yaw: float) -> void:
	_place_kit_scaled(floor_map, kit, prop, pos, yaw, Vector3.ONE)


static func _place_kit_scaled(floor_map: StratumFloor, kit: Node3D, prop: String, pos: Vector3, yaw: float, sc: Vector3) -> void:
	var src := kit.find_child(prop, true, false) as Node3D
	if src == null:
		return
	var copy := src.duplicate() as Node3D
	copy.position = pos
	copy.rotation_degrees.y = yaw
	copy.scale = sc
	floor_map.add_child(copy)

class_name TownBuilder
extends RefCounted
## Builds Chalkhead Settlement (floor_number = -2): a sprawling, lived-in 64m x 54m Frontier Town
## nestled on continuous Pale Shelf semi-arid steppe terrain stretching to the horizon on all sides.
## Five distinct, architecturally unmistakable quarters radiate from the Central Well Square:
##   1. North Civic & Guild Quarter — Grand Archivist Guild Hall, Survey Board, Chapel & North Gate
##   2. West Craft Courtyard        — Sera's Open-Front Blacksmith Smithy, Lithic Crucible & Supply Barn
##   3. East Chalkhead Market       — Festive Bunting Arches, Covered Market Pavilion & 5 Varied Stalls
##   4. South Tavern & Residential  — "The Sunken Flask" Tavern, Mira's Apothecary & 6 Distinct Homes
##   5. Central Well Square         — Calcified Town Well, Lanterns & Strolling Townsfolk

const OW_KIT := "res://assets/models/overworld_kit.glb"
const S1_KIT := "res://assets/models/stratum1_kit.glb"
const NPC_KIT := "res://assets/models/npc_kit.glb"
const TOWN_KIT := "res://assets/models/town_buildings.glb"
const CLUTTER_KIT := "res://assets/models/village_clutter.glb"


static func build() -> StratumFloor:
	var floor_map := StratumFloor.new()
	floor_map.name = "ChalkheadTown"
	floor_map.floor_number = -2
	floor_map.item_level = 1

	# Generous 64m x 54m frontier town footprint with distinct spacious districts!
	var rect := Rect2(-32.0, -27.0, 64.0, 54.0)
	floor_map.rooms.append({"rect": rect, "kind": {"id": "town"}})
	floor_map.start_room = 0
	floor_map.anchor_room = 0
	floor_map.exit_room = 0
	floor_map.build_navigation()

	var flagstone := _make_stone("stone_flagstone", 1.05, 0.88, 0.26, Color(1.02, 0.96, 0.86))
	var road_stone := _make_stone("stone_pillar", 0.95, 0.84, 0.30, Color(0.76, 0.77, 0.76))
	var market_stone := _make_stone("stone_flagstone", 0.95, 0.86, 0.32, Color(0.96, 0.86, 0.72))
	var stone := _make_stone("stone_pillar", 1.05, 0.90, 0.28, Color(0.88, 0.84, 0.76))
	var steppe_earth := _make_steppe_ground("terrain_soil", Color(0.92, 0.88, 0.80), 0.14)
	var outer_meadow := _make_steppe_ground("terrain_grass", Color(0.88, 0.90, 0.82), 0.11)

	# -------------------------------------------------------------------------
	# CONTINUOUS HORIZON TERRAIN (280m x 280m solid semi-arid steppe on all sides)
	# -------------------------------------------------------------------------
	var horizon_plane := MeshInstance3D.new()
	var hpm := PlaneMesh.new()
	hpm.size = Vector2(280.0, 280.0)
	horizon_plane.mesh = hpm
	horizon_plane.material_override = outer_meadow
	horizon_plane.position = Vector3(0.0, -0.06, 0.0)
	floor_map.add_child(horizon_plane)

	var apron := MeshInstance3D.new()
	var apm := PlaneMesh.new()
	apm.size = Vector2(96.0, 86.0)
	apron.mesh = apm
	apron.material_override = steppe_earth
	apron.position = Vector3(0.0, -0.03, 0.0)
	floor_map.add_child(apron)

	# Main town walkable ground collider
	var body := StaticBody3D.new()
	body.position = Vector3(0.0, -1.5, 0.0)
	body.collision_layer = StratumFloor.LAYER_SOLID
	body.collision_mask = 0
	var bcol := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(rect.size.x + 8.0, 3.0, rect.size.y + 8.0)
	bcol.shape = bshape
	body.add_child(bcol)
	floor_map.add_child(body)

	# Tiled town cobblestone ground (<= 4.5m per tile for Forward Mobile 8-light cap)
	var cols := 15
	var rows := 13
	var tw := rect.size.x / float(cols)
	var th := rect.size.y / float(rows)
	for cx in range(cols):
		for cz in range(rows):
			var tile := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(tw + 0.04, th + 0.04)
			tile.mesh = pm
			tile.material_override = flagstone
			tile.position = Vector3(rect.position.x + tw * (cx + 0.5), 0.0, rect.position.y + th * (cz + 0.5))
			floor_map.add_child(tile)

	# Broad paved avenues: North-South main thoroughfare, East-West Market/Smithy street, South Homes lane
	for road_spec in [
		[Vector2(6.0, 102.0), Vector3(0.0, 0.014, -10.0), road_stone],
		[Vector2(56.0, 5.4), Vector3(0.0, 0.014, 1.2), road_stone],
		[Vector2(48.0, 4.0), Vector3(0.0, 0.013, 15.8), road_stone],
		[Vector2(15.0, 13.5), Vector3(0.0, 0.018, 1.0), road_stone],
		[Vector2(18.5, 18.0), Vector3(17.5, 0.017, 1.2), market_stone],
	]:
		var rd := MeshInstance3D.new()
		var rdm := PlaneMesh.new()
		rdm.size = road_spec[0] as Vector2
		rd.mesh = rdm
		rd.material_override = road_spec[2] as Material
		rd.position = road_spec[1] as Vector3
		floor_map.add_child(rd)

	# Invisible walkable boundary rails keeping the player smoothly inside town streets
	for r_spec in [
		[Vector3(0.0, 1.5, rect.position.y), Vector3(rect.size.x, 3.0, 0.8)],
		[Vector3(0.0, 1.5, rect.end.y), Vector3(rect.size.x, 3.0, 0.8)],
		[Vector3(rect.position.x, 1.5, 0.0), Vector3(0.8, 3.0, rect.size.y)],
		[Vector3(rect.end.x, 1.5, 0.0), Vector3(0.8, 3.0, rect.size.y)],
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

	var ow_kit := (load(OW_KIT) as PackedScene).instantiate()
	var s1_kit := (load(S1_KIT) as PackedScene).instantiate()
	var npc_kit := (load(NPC_KIT) as PackedScene).instantiate()
	var town_kit := (load(TOWN_KIT) as PackedScene).instantiate() if ResourceLoader.exists(TOWN_KIT) else null
	var clutter_kit := (load(CLUTTER_KIT) as PackedScene).instantiate() if ResourceLoader.exists(CLUTTER_KIT) else null

	# Weathered stone frontier boundary walls along North & West (leaving North Road open)
	for nx in [-29.0, -25.0, -21.0, -17.0, -13.0, -9.2, 9.2, 13.0, 17.0, 21.0, 25.0, 29.0]:
		var wprop := "CastleButtressWall" if (int(absf(nx)) % 2 == 0) else "CloisterArcadeWall"
		_place_kit_scaled(floor_map, s1_kit, wprop, Vector3(nx, 0.0, rect.position.y - 0.35), 0.0, Vector3(1.0, 0.72, 1.0))
	for nz in [-24.0, -20.0, -16.0, -12.0, -8.0, -4.0, 0.0, 4.0, 8.0, 12.0, 16.0, 20.0, 24.0]:
		var wprop := "CastleButtressWall" if (int(absf(nz)) % 2 == 1) else "CloisterArcadeWall"
		_place_kit_scaled(floor_map, s1_kit, wprop, Vector3(rect.position.x - 0.35, 0.0, nz), 90.0, Vector3(1.0, 0.72, 1.0))
	# Low rustic stone village curbs on South & East (keeps isometric sightline 100% open!)
	for ex in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		var curb := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(11.4, 0.62, 0.85)
		curb.mesh = cm
		curb.material_override = stone
		curb.position = Vector3(ex, 0.22, rect.end.y + 0.30)
		floor_map.add_child(curb)
	for ez in [-20.0, -10.0, 0.0, 10.0, 20.0]:
		var curb := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.85, 0.62, 9.4)
		curb.mesh = cm
		curb.material_override = stone
		curb.position = Vector3(rect.end.x + 0.30, 0.22, ez)
		floor_map.add_child(curb)

	# =========================================================================
	# 1. CENTRAL WELL PLAZA — Coursed Limestone Town Well & Wrought-Iron Lamps
	# =========================================================================
	var well_pos := Vector3(0.0, 0.0, 1.0)
	if clutter_kit != null:
		_place_kit(floor_map, clutter_kit, "TownWellHero", well_pos, 18.0)
	else:
		_place_kit(floor_map, ow_kit, "CalcifiedWell", well_pos, 18.0)
	_add_post(floor_map, well_pos, 1.65)
	_add_light(floor_map, well_pos + Vector3(0.0, 1.85, 0.0), Color(0.28, 0.88, 1.0), 3.0, 10.5)
	var well_st := CampStation3D.new()
	well_st.position = well_pos + Vector3(0.0, 0.0, 1.8)
	well_st.setup("town_well", "Calcified Town Well", "INSPECT WELL", Color(0.42, 0.90, 1.0), 2.3, 3.0)
	floor_map.add_child(well_st)
	floor_map.extra_interactables.append(well_st)

	# Ornate wrought-iron village streetlamps framing the Central Well Square!
	for lamp_spec in [
		[Vector3(-6.4, 0.0, -4.6), 45.0],
		[Vector3(6.4, 0.0, -4.6), -45.0],
		[Vector3(-6.4, 0.0, 6.6), 135.0],
		[Vector3(6.4, 0.0, 6.6), -135.0],
	]:
		var lpos: Vector3 = lamp_spec[0]
		var lyaw: float = float(lamp_spec[1])
		if clutter_kit != null:
			_place_kit(floor_map, clutter_kit, "VillageStreetLamp", lpos, lyaw)
		else:
			_place_kit(floor_map, s1_kit, "AncientBrazier", lpos, 0.0)
		_add_post(floor_map, lpos, 0.45)
		_add_light(floor_map, lpos + Vector3(0.0, 2.95, 0.0), Color(1.0, 0.72, 0.32), 2.3, 9.5)

	if clutter_kit != null:
		# Avenue streetlamps & carved stone flower planters framing the plaza approaches
		for ave_lamp in [
			[Vector3(-3.8, 0.0, -14.0), 90.0],
			[Vector3(3.8, 0.0, -14.0), -90.0],
			[Vector3(-3.8, 0.0, 13.8), 90.0],
			[Vector3(3.8, 0.0, 13.8), -90.0],
		]:
			var ap: Vector3 = ave_lamp[0]
			_place_kit(floor_map, clutter_kit, "VillageStreetLamp", ap, float(ave_lamp[1]))
			_add_post(floor_map, ap, 0.40)
			_add_light(floor_map, ap + Vector3(0.0, 2.95, 0.0), Color(1.0, 0.74, 0.34), 1.9, 8.5)
		for pl_spec in [
			[Vector3(-7.6, 0.0, -6.2), 0.0],
			[Vector3(7.6, 0.0, -6.2), 0.0],
			[Vector3(-7.6, 0.0, 7.6), 0.0],
			[Vector3(7.6, 0.0, 7.6), 0.0],
		]:
			_place_kit(floor_map, clutter_kit, "StoneFlowerPlanter", pl_spec[0] as Vector3, float(pl_spec[1]))
			_add_post(floor_map, pl_spec[0] as Vector3, 0.65)

	_place_kit(floor_map, npc_kit, "VillageSignpost", Vector3(-4.5, 0.0, 7.6), 28.0)
	_add_post(floor_map, Vector3(-4.5, 0.0, 7.6), 0.45)

	# =========================================================================
	# 2. NORTH CIVIC & ARCHIVIST GUILD QUARTER + NORTH GATEHOUSE
	# =========================================================================
	var gate_pos := Vector3(0.0, 0.0, -25.4)
	_place_kit_scaled(floor_map, ow_kit, "TownGateArch", gate_pos, 0.0, Vector3(1.18, 1.18, 1.18))
	_add_post(floor_map, gate_pos + Vector3(-3.8, 0.0, 0.0), 1.3)
	_add_post(floor_map, gate_pos + Vector3(3.8, 0.0, 0.0), 1.3)
	_add_light(floor_map, gate_pos + Vector3(0.0, 3.6, 1.8), Color(1.0, 0.72, 0.34), 3.4, 13.5)
	var gate_st := CampStation3D.new()
	gate_st.position = Vector3(0.0, 0.0, -23.2)
	gate_st.setup("to_overworld", "The Pale Shelf", "ENTER OVERWORLD", Color(0.95, 0.84, 0.54), 3.8, 3.6)
	floor_map.add_child(gate_st)
	floor_map.extra_interactables.append(gate_st)

	if town_kit != null:
		_place_kit(floor_map, town_kit, "GateWatchTower", Vector3(-6.4, 0.0, -25.2), 0.0)
		_add_box_blocker(floor_map, Vector3(-6.4, 0.0, -25.2), Vector3(3.8, 4.0, 3.8))
		_place_kit(floor_map, town_kit, "GateWatchTower", Vector3(6.4, 0.0, -25.2), 0.0)
		_add_box_blocker(floor_map, Vector3(6.4, 0.0, -25.2), Vector3(3.8, 4.0, 3.8))
	_place_npc(floor_map, npc_kit, "NPC_TownGuard", Vector3(-3.8, 0.0, -23.0), 16.0, "idle", 1.1)
	_place_npc(floor_map, npc_kit, "NPC_TownGuard", Vector3(3.8, 0.0, -23.0), -16.0, "idle", 2.4)
	_place_kit(floor_map, npc_kit, "GuildBannerPost", Vector3(-4.8, 0.0, -21.2), 10.0)
	_place_kit(floor_map, npc_kit, "GuildBannerPost", Vector3(4.8, 0.0, -21.2), -10.0)

	# GRAND ARCHIVIST GUILD HALL — Iconic Flagship Building of Chalkhead!
	var hall_pos := Vector3(-14.6, 0.0, -15.4)
	if town_kit != null:
		_place_kit(floor_map, town_kit, "ArchivistGuildHall", hall_pos, 18.0)
	else:
		_place_kit_scaled(floor_map, ow_kit, "GuildHallBuilding", hall_pos, 18.0, Vector3(1.15, 1.15, 1.15))
	_add_box_blocker(floor_map, hall_pos, Vector3(10.2, 5.2, 7.2))
	_add_light(floor_map, hall_pos + Vector3(0.4, 4.8, 4.2), Color(0.76, 0.88, 1.0), 1.8, 13.0)
	_add_light(floor_map, hall_pos + Vector3(0.0, 9.6, 0.0), Color(0.36, 0.90, 1.0), 2.2, 10.0)
	_place_kit(floor_map, npc_kit, "GuildBannerPost", Vector3(-9.4, 0.0, -13.2), 20.0)
	_place_kit(floor_map, npc_kit, "GuildBannerPost", Vector3(-19.2, 0.0, -10.2), 18.0)

	var board_pos := Vector3(-8.8, 0.0, -9.2)
	if clutter_kit != null:
		_place_kit(floor_map, clutter_kit, "SurveyBoardHero", board_pos, 26.0)
		_place_kit(floor_map, clutter_kit, "StoneFlowerPlanter", Vector3(-18.6, 0.0, -11.6), 18.0)
		_place_kit(floor_map, clutter_kit, "VillageCrateCluster", Vector3(-8.0, 0.0, -15.2), -24.0)
		_add_post(floor_map, Vector3(-8.0, 0.0, -15.2), 0.85)
	else:
		_place_kit(floor_map, ow_kit, "SurveyBoard", board_pos, 26.0)
	_add_post(floor_map, board_pos, 0.95)
	var board_st := CampStation3D.new()
	board_st.position = board_pos + Vector3(0.6, 0.0, 1.1)
	board_st.setup("survey_board", "Archivist Survey Board", "GUILD DIRECTIVES", Color(0.96, 0.84, 0.50), 2.3, 3.0)
	floor_map.add_child(board_st)
	floor_map.extra_interactables.append(board_st)

	var orin_st := CampStation3D.new()
	orin_st.position = Vector3(-13.2, 0.0, -9.2)
	orin_st.setup("archivist", "Archivist Orin · Guild Hall", "SPEAK / STORY", Color(0.95, 0.86, 0.60), 2.3, 3.1)
	floor_map.add_child(orin_st)
	floor_map.extra_interactables.append(orin_st)
	var orin_npc := _place_npc(floor_map, npc_kit, "NPC_ArchivistOrin", Vector3(-13.2, 0.0, -10.0), 20.0, "archivist", 0.2)
	if orin_npc != null:
		orin_st.linked_npc = orin_npc
		orin_npc.set_ambient_lines([
			"The well gave chalk again this morning. Come speak with me.",
			"Follow the broken aqueduct north — the Guild needs eyes underground.",
			"Check the Survey Board whenever you lose the thread.",
		], "Archivist Orin", "orin")
		if not GameState.delve.is_scouted("chalk_foundations"):
			orin_npc.set_quest_marker("offer")
	var sch1 := _place_npc(floor_map, npc_kit, "NPC_Scholar", Vector3(-17.4, 0.0, -9.6), 36.0, "archivist", 1.3)
	if sch1 != null:
		sch1.set_ambient_lines([
			"Three cistern maps, and none of them agree on Floor 1.",
			"Every ruin hides old Guild-worth relics in its dark corners.",
		])
	var sch2 := _place_npc(floor_map, npc_kit, "NPC_Scholar", Vector3(-10.8, 0.0, -11.4), -12.0, "idle", 2.5)
	if sch2 != null:
		sch2.set_ambient_lines([
			"Orin hasn't slept since the town well started humming.",
			"If the Shelf settles another inch, the cellar steps won't meet.",
		])

	# North-East: Archivist Sanctuary Chapel & Guild Waystone
	var way_pos := Vector3(7.6, 0.0, -19.2)
	_place_kit(floor_map, ow_kit, "TrailCairn", way_pos, -25.0)
	_add_post(floor_map, way_pos, 0.78)
	_add_light(floor_map, way_pos + Vector3(0.0, 2.0, 0.0), Color(0.40, 0.88, 1.0), 2.6, 8.5)
	var way_st := CampStation3D.new()
	way_st.position = way_pos
	way_st.setup("camp_descent", "Guild Waystone", "FAST TRAVEL", Color(0.45, 0.90, 1.0), 2.4, 3.0)
	floor_map.add_child(way_st)
	floor_map.extra_interactables.append(way_st)

	if town_kit != null:
		var chap_pos := Vector3(17.8, 0.0, -17.6)
		_place_kit(floor_map, town_kit, "ArchivistChapel", chap_pos, -22.0)
		_add_box_blocker(floor_map, chap_pos, Vector3(5.8, 4.5, 7.2))
		_add_light(floor_map, chap_pos + Vector3(-2.4, 3.0, 4.2), Color(0.44, 0.86, 1.0), 3.0, 11.5)
		_place_npc(floor_map, npc_kit, "NPC_Scholar", chap_pos + Vector3(-2.6, 0.0, 4.8), -26.0, "archivist", 2.2)

	# =========================================================================
	# 3. WEST BLACKSMITH'S SMITHY & CRAFT COURTYARD
	# =========================================================================
	var smithy_pos := Vector3(-18.2, 0.0, 1.2)
	if town_kit != null:
		_place_kit(floor_map, town_kit, "BlacksmithSmithy", smithy_pos, 90.0)
		_add_box_blocker(floor_map, smithy_pos + Vector3(-0.6, 0.0, 0.0), Vector3(5.6, 4.0, 7.6))
	else:
		_place_kit_scaled(floor_map, ow_kit, "SmithForge", smithy_pos, 90.0, Vector3(1.15, 1.15, 1.15))
		_add_post(floor_map, smithy_pos, 1.8)
	# Warm roaring forge glow + rising ember sparks + tall chimney smoke!
	_add_light(floor_map, smithy_pos + Vector3(0.5, 2.2, 1.9), Color(1.0, 0.50, 0.16), 4.2, 13.0)
	_add_light(floor_map, smithy_pos + Vector3(3.4, 2.5, 0.0), Color(1.0, 0.68, 0.28), 2.4, 10.0)
	var f_sparks := WorldParticles.create_forge_sparks(Color(1.0, 0.56, 0.14))
	f_sparks.position = smithy_pos + Vector3(-0.45, 1.65, 2.05)
	floor_map.add_child(f_sparks)
	var f_smoke := WorldParticles.create_chimney_smoke()
	f_smoke.position = smithy_pos + Vector3(-1.35, 8.25, 2.05)
	floor_map.add_child(f_smoke)
	var ench_st := CampStation3D.new()
	ench_st.position = smithy_pos + Vector3(4.6, 0.0, 0.4)
	ench_st.setup("enchanter", "Sera's Smithy · Forge & Tonics", "SPEAK / FORGE", Color(1.0, 0.68, 0.34), 2.6, 3.4)
	floor_map.add_child(ench_st)
	floor_map.extra_interactables.append(ench_st)
	var sera_npc := _place_npc(floor_map, npc_kit, "NPC_SeraSmith", smithy_pos + Vector3(2.45, 0.0, 1.05), 90.0, "smith", 0.7)
	if sera_npc != null:
		ench_st.linked_npc = sera_npc
		sera_npc.set_ambient_lines([
			"Hold your blade up to your ear. Stone speaks if you listen.",
			"Salvage junk gear for Strata Shards — I'll etch real glyphs into it.",
			"Husks crack low and spitters crack high.",
		], "Sera", "sera")
	var miner1 := _place_npc(floor_map, npc_kit, "NPC_Miner", smithy_pos + Vector3(4.5, 0.0, -2.7), 115.0, "idle", 1.8)
	if miner1 != null:
		miner1.set_ambient_lines([
			"Sera's forge rings straight through the chalk.",
			"Smash old crates down in the ruins — people hid good brass behind 'em.",
		])
	# Rich Smithy Courtyard clutter: hero anvil aligned at exact 0.78m hammer-strike distance right in front of Sera!
	if clutter_kit != null:
		for sclut in [
			["SmithyAnvilStation", smithy_pos + Vector3(3.23, 0.0, 1.05), 90.0, 0.62],
			["SmithyGrindstone", Vector3(-12.2, 0.0, -1.2), -34.0, 0.65],
			["SmithyBellows", Vector3(-16.2, 0.0, 5.8), 78.0, 0.72],
			["SmithyWeaponRack", Vector3(-12.0, 0.0, 4.6), 76.0, 0.78],
			["FirewoodShelter", Vector3(-19.2, 0.0, 7.8), 10.0, 0.95],
			["VillageCrateCluster", Vector3(-20.2, 0.0, -4.8), 42.0, 0.85],
		]:
			_place_kit(floor_map, clutter_kit, String(sclut[0]), sclut[1] as Vector3, float(sclut[2]))
			_add_post(floor_map, sclut[1] as Vector3, float(sclut[3]))

	# Glowing Lithic Crucible right in the Smithy workyard
	var cruc_pos := Vector3(-13.0, 0.0, 6.8)
	_place_kit(floor_map, s1_kit, "EnchanterAnvil", cruc_pos, -24.0)
	_add_post(floor_map, cruc_pos, 0.92)
	_add_light(floor_map, cruc_pos + Vector3(0.0, 1.8, 0.0), Color(0.95, 0.72, 0.28), 3.0, 9.5)
	var c_sparks := WorldParticles.create_forge_sparks(Color(0.38, 0.94, 1.0))
	c_sparks.position = cruc_pos + Vector3(0.0, 1.15, 0.0)
	floor_map.add_child(c_sparks)
	var cruc_st := CampStation3D.new()
	cruc_st.position = cruc_pos
	cruc_st.setup("crucible", "Lithic Crucible", "COMBINE / FUSE GEAR", Color(0.98, 0.78, 0.34), 2.3, 3.1)
	floor_map.add_child(cruc_st)
	floor_map.extra_interactables.append(cruc_st)

	# Expedition Supply Barn Depot north-west of the Smithy
	if town_kit != null:
		var depot_pos := Vector3(-24.8, 0.0, -7.8)
		_place_kit(floor_map, town_kit, "SupplyBarnDepot", depot_pos, 86.0)
		_add_box_blocker(floor_map, depot_pos, Vector3(4.2, 3.5, 6.2))
		_add_light(floor_map, depot_pos + Vector3(2.4, 2.4, 0.0), Color(1.0, 0.72, 0.30), 2.6, 9.5)
		_place_npc(floor_map, npc_kit, "NPC_Miner", depot_pos + Vector3(2.8, 0.0, 1.4), 78.0, "smith", 0.3)

	# =========================================================================
	# 4. EAST GRAND CHALKHEAD MARKET QUARTER — Covered Pavilion & Bustling Bazaar!
	# =========================================================================
	if town_kit != null:
		# Festive Bunting Arches welcoming shoppers into the Market Quarter!
		_place_kit(floor_map, town_kit, "MarketBuntingArch", Vector3(9.0, 0.0, 1.2), 90.0)
		_add_post(floor_map, Vector3(9.0, 0.0, -1.7), 0.32)
		_add_post(floor_map, Vector3(9.0, 0.0, 4.1), 0.32)
		_add_light(floor_map, Vector3(9.0, 3.4, 1.2), Color(1.0, 0.78, 0.38), 2.4, 9.0)

		_place_kit(floor_map, town_kit, "MarketBuntingArch", Vector3(17.4, 0.0, -8.8), 0.0)
		_add_post(floor_map, Vector3(14.5, 0.0, -8.8), 0.32)
		_add_post(floor_map, Vector3(20.3, 0.0, -8.8), 0.32)

		# Grand Covered Market Pavilion anchoring the East Bazaar!
		var pav_pos := Vector3(23.2, 0.0, 1.2)
		_place_kit(floor_map, town_kit, "MarketPavilion", pav_pos, -90.0)
		_add_box_blocker(floor_map, pav_pos, Vector3(5.6, 4.2, 8.8))
		_add_light(floor_map, pav_pos + Vector3(-3.2, 3.0, -1.8), Color(1.0, 0.76, 0.34), 3.0, 11.5)
		_add_light(floor_map, pav_pos + Vector3(-3.2, 3.0, 1.8), Color(1.0, 0.76, 0.34), 3.0, 11.5)

		# 5 Varied Market Stalls (Produce, Dyed Cloth, Expedition Tools) forming a real Bazaar!
		for mspec in [
			["MarketStallProduce", Vector3(13.6, 0.0, -5.2), -6.0, "NPC_Townswoman", Vector3(0.0, 0.0, 1.65), 0.6],
			["MarketStallCloth", Vector3(19.6, 0.0, -5.4), -14.0, "NPC_Townsman", Vector3(-0.3, 0.0, 1.65), 1.9],
			["MarketStallTools", Vector3(13.8, 0.0, 7.6), -174.0, "NPC_Miner", Vector3(0.0, 0.0, -1.65), 1.2],
			["MarketStallProduce", Vector3(19.8, 0.0, 7.8), -164.0, "NPC_Townswoman", Vector3(-0.3, 0.0, -1.65), 2.7],
			["MarketStallCloth", Vector3(9.4, 0.0, -8.6), -28.0, "NPC_Townswoman", Vector3(0.8, 0.0, 1.55), 0.9],
		]:
			var mp: Vector3 = mspec[1]
			var myaw: float = float(mspec[2])
			_place_kit(floor_map, town_kit, String(mspec[0]), mp, myaw)
			_add_box_blocker(floor_map, mp, Vector3(3.4, 2.6, 1.8))
			_place_npc(floor_map, npc_kit, String(mspec[3]), mp + (mspec[4] as Vector3), myaw, "idle", float(mspec[5]))
			_add_light(floor_map, mp + Vector3(0.0, 2.6, 0.0), Color(1.0, 0.76, 0.38), 1.6, 7.0)

		# Market Quartermaster Bram presiding at the Covered Market Pavilion!
		var merch_st := CampStation3D.new()
		merch_st.position = Vector3(19.2, 0.0, 1.2)
		merch_st.setup("merchant_town", "Quartermaster Bram · Market Hall", "SPEAK / TONICS", Color(1.0, 0.82, 0.42), 2.5, 3.2)
		floor_map.add_child(merch_st)
		floor_map.extra_interactables.append(merch_st)
		var bram_npc := _place_npc(floor_map, npc_kit, "NPC_QuartermasterBram", Vector3(19.8, 0.0, 0.3), -88.0, "idle", 1.8)
		if bram_npc != null:
			merch_st.linked_npc = bram_npc
			bram_npc.set_ambient_lines([
				"Tonics, flasks, rope! The rope's not for sale, it holds up the stall.",
				"Water's dearer than ale now. Drink a tonic before the fight!",
				"Everything here's been underground at least once.",
			], "Quartermaster Bram", "bram")
		# Market shoppers browsing the stalls!
		var shop1 := _place_npc(floor_map, npc_kit, "NPC_Townsman", Vector3(15.2, 0.0, -2.6), -165.0, "idle", 0.4)
		if shop1 != null:
			shop1.set_ambient_lines([
				"Prices climb every day the aqueduct stays bone-dry.",
				"Heard the Guild's hiring delvers to survey the Chalk Foundations.",
			])
		var shop2 := _place_npc(floor_map, npc_kit, "NPC_Townswoman", Vector3(16.8, 0.0, 4.6), 12.0, "idle", 2.1)
		if shop2 != null:
			shop2.set_ambient_lines([
				"Fresh figs from the lower terrace — while the wells still hold!",
				"Don't step near the northern gate without a flask or two.",
			])
		# Bustling Market Quarter clutter: spoked handcarts, tiered produce, Greek pottery, draped cloth rack & planters!
		if clutter_kit != null:
			for mclut in [
				["MarketHandcart", Vector3(11.4, 0.0, -1.8), 24.0, 0.95],
				["MarketHandcart", Vector3(22.6, 0.0, -6.2), -122.0, 0.95],
				["MarketProduceDisplay", Vector3(16.6, 0.0, -5.4), -10.0, 0.85],
				["MarketPotteryStand", Vector3(16.8, 0.0, 7.8), 172.0, 0.85],
				["MarketClothRack", Vector3(21.8, 0.0, 6.0), -68.0, 0.80],
				["VillageCrateCluster", Vector3(19.4, 0.0, 3.2), -35.0, 0.80],
				["StoneFlowerPlanter", Vector3(10.2, 0.0, 5.4), 90.0, 0.65],
				["StoneFlowerPlanter", Vector3(10.2, 0.0, -3.2), 90.0, 0.65],
			]:
				_place_kit(floor_map, clutter_kit, String(mclut[0]), mclut[1] as Vector3, float(mclut[2]))
				_add_post(floor_map, mclut[1] as Vector3, float(mclut[3]))

	# Town Stash & Guild Gear Rack on the inner edge of the Market Square
	var stash_pos := Vector3(12.2, 0.0, 3.4)
	_place_kit(floor_map, s1_kit, "TreasureChestClosed", stash_pos, -45.0)
	_add_post(floor_map, stash_pos, 0.90)
	_add_light(floor_map, stash_pos + Vector3(-0.6, 1.6, 0.0), Color(1.0, 0.80, 0.36), 2.2, 7.5)
	var stash_st := CampStation3D.new()
	stash_st.position = stash_pos
	stash_st.setup("stash", "Town Stash", "OPEN TOWN STASH", Color(1.0, 0.82, 0.36), 2.1, 3.0)
	floor_map.add_child(stash_st)
	floor_map.extra_interactables.append(stash_st)

	var rack_pos := Vector3(15.4, 0.0, 4.6)
	_place_kit(floor_map, s1_kit, "WeaponRack", rack_pos, -110.0)
	_add_post(floor_map, rack_pos, 0.90)
	var rack_st := CampStation3D.new()
	rack_st.position = rack_pos
	rack_st.setup("weapon_rack", "Guild Gear Rack", "TAKE SPARE PICK", Color(0.86, 0.78, 0.62), 2.2, 2.9)
	floor_map.add_child(rack_st)
	floor_map.extra_interactables.append(rack_st)

	# =========================================================================
	# 5. SOUTH QUARTER — TAVERN, APOTHECARY & FRONTIER RESIDENTIAL HOMES!
	#    Oriented toward the default SE isometric camera so every mullioned facade,
	#    awning, porch, tavern patio & herb counter is proudly visible on approach!
	# =========================================================================
	if town_kit != null:
		# "The Sunken Flask" 2-story Tavern & Innkeeper — facing EAST (+X) onto the South Commons!
		var tav_pos := Vector3(-18.6, 0.0, 14.8)
		_place_kit(floor_map, town_kit, "TavernInn", tav_pos, 86.0)
		_add_box_blocker(floor_map, tav_pos, Vector3(5.6, 4.2, 7.6))
		_add_light(floor_map, tav_pos + Vector3(3.8, 2.6, 0.2), Color(1.0, 0.68, 0.28), 3.4, 12.0)
		var t_smoke := WorldParticles.create_chimney_smoke()
		t_smoke.position = tav_pos + Vector3(-1.4, 7.6, -3.0)
		floor_map.add_child(t_smoke)
		var inn_npc := _place_npc(floor_map, npc_kit, "NPC_Innkeeper", tav_pos + Vector3(3.7, 0.0, -0.3), 86.0, "idle", 0.5)
		var inn_st := CampStation3D.new()
		inn_st.position = tav_pos + Vector3(4.4, 0.0, -0.3)
		inn_st.setup("innkeeper", "The Sunken Flask · Innkeeper", "REST & HEAR NEWS", Color(1.0, 0.78, 0.40), 2.5, 3.2)
		inn_st.linked_npc = inn_npc
		floor_map.add_child(inn_st)
		floor_map.extra_interactables.append(inn_st)
		if inn_npc != null:
			inn_npc.set_ambient_lines([
				"Warm hearth, dry benches — come refill your flasks!",
				"Folks say the ground under Chalkhead hums like a bell at midnight.",
				"Archivist Orin's looking for someone brave enough to head north.",
			], "Innkeeper", "innkeeper")

		# Mira's Apothecary Shop & Herbalist — facing SOUTH-EAST (+Z) directly toward the camera!
		var apoth_pos := Vector3(11.4, 0.0, 12.0)
		_place_kit(floor_map, town_kit, "ApothecaryHouse", apoth_pos, 14.0)
		_add_box_blocker(floor_map, apoth_pos, Vector3(5.2, 3.6, 4.6))
		_add_light(floor_map, apoth_pos + Vector3(0.8, 2.2, 3.4), Color(0.38, 0.92, 0.86), 2.8, 10.0)
		var a_smoke := WorldParticles.create_chimney_smoke()
		a_smoke.position = apoth_pos + Vector3(-1.6, 5.0, -1.2)
		floor_map.add_child(a_smoke)
		var mira_npc := _place_npc(floor_map, npc_kit, "NPC_Herbalist", apoth_pos + Vector3(0.6, 0.0, 3.4), 16.0, "archivist", 1.4)
		var herb_st := CampStation3D.new()
		herb_st.position = apoth_pos + Vector3(0.6, 0.0, 4.0)
		herb_st.setup("apothecary_town", "Mira · Apothecary", "SPEAK / TONICS", Color(0.46, 0.94, 0.84), 2.4, 3.1)
		herb_st.linked_npc = mira_npc
		floor_map.add_child(herb_st)
		floor_map.extra_interactables.append(herb_st)
		if mira_npc != null:
			mira_npc.set_ambient_lines([
				"Sage, chalk-root, and brightwater — tonics keep delvers walking.",
				"Drink Stone Skin before a Guardian chamber, not after!",
			], "Mira · Apothecary", "mira")

		# FRONTIER RESIDENTIAL HOMES QUARTER — 6 Distinct Inhabited Town Homes!
		var homes: Array[Array] = [
			["TownHouseTwoStory", Vector3(-24.0, 0.0, 22.8), 72.0, Vector3(5.4, 4.5, 6.2), 6.9, "NPC_Townswoman", Vector3(3.6, 0.0, 0.8)],
			["LimestoneCottage", Vector3(-12.4, 0.0, 23.0), 18.0, Vector3(5.6, 3.6, 4.6), 4.8, "", Vector3.ZERO],
			["CraftsmanHome", Vector3(-4.2, 0.0, 22.6), 8.0, Vector3(6.8, 3.8, 5.0), 5.2, "NPC_Townsman", Vector3(-0.4, 0.0, 3.4)],
			["TownHouseTwoStory", Vector3(5.4, 0.0, 22.6), -12.0, Vector3(6.2, 4.5, 5.0), 6.9, "NPC_Townswoman", Vector3(-0.8, 0.0, 3.4)],
			["LimestoneCottage", Vector3(15.6, 0.0, 22.6), -18.0, Vector3(5.6, 3.6, 4.6), 4.8, "", Vector3.ZERO],
			["CraftsmanHome", Vector3(25.2, 0.0, 15.8), -114.0, Vector3(6.8, 3.8, 5.0), 5.2, "NPC_Townsman", Vector3(-3.8, 0.0, -1.4)],
		]
		for hi in range(homes.size()):
			var hspec: Array = homes[hi]
			var hpos: Vector3 = hspec[1]
			var hyaw: float = float(hspec[2])
			_place_kit(floor_map, town_kit, String(hspec[0]), hpos, hyaw)
			_add_box_blocker(floor_map, hpos, hspec[3] as Vector3)
			_add_light(floor_map, hpos + Vector3(0.0, 2.2, 2.8 if hpos.z > 18.0 else 0.0), Color(1.0, 0.72, 0.34), 1.8, 8.5)
			var h_smoke := WorldParticles.create_chimney_smoke()
			h_smoke.position = hpos + Vector3(0.0, float(hspec[4]), 0.0)
			floor_map.add_child(h_smoke)
			var res_npc: String = String(hspec[5])
			if not res_npc.is_empty():
				_place_npc(floor_map, npc_kit, res_npc, hpos + (hspec[6] as Vector3), hyaw, "idle", 0.7 * float(hi + 1))

		# Lived-in Tavern East Patio, Apothecary Herb Garden & Residential Lane Clutter!
		if clutter_kit != null:
			for hclut in [
				["TavernTableSet", Vector3(-12.2, 0.0, 12.2), 86.0, 0.95],
				["TavernTableSet", Vector3(-12.0, 0.0, 17.6), 92.0, 0.95],
				["AleKegCradle", Vector3(-14.8, 0.0, 18.8), 86.0, 0.75],
				["StoneFlowerPlanter", Vector3(7.6, 0.0, 14.2), 14.0, 0.65],
				["StoneFlowerPlanter", Vector3(14.8, 0.0, 13.8), 14.0, 0.65],
				["MarketPotteryStand", Vector3(15.2, 0.0, 11.4), 22.0, 0.80],
				["FirewoodShelter", Vector3(-17.8, 0.0, 20.6), 72.0, 0.95],
				["FirewoodShelter", Vector3(10.4, 0.0, 21.8), 8.0, 0.95],
				["StoneFlowerPlanter", Vector3(-2.4, 0.0, 18.2), 0.0, 0.65],
				["StoneFlowerPlanter", Vector3(2.4, 0.0, 18.2), 0.0, 0.65],
				["VillageCrateCluster", Vector3(20.6, 0.0, 15.8), -108.0, 0.85],
			]:
				_place_kit(floor_map, clutter_kit, String(hclut[0]), hclut[1] as Vector3, float(hclut[2]))
				_add_post(floor_map, hclut[1] as Vector3, float(hclut[3]))

	# Warm community campfire in South Commons between Tavern Patio and Main Road
	var hearth_pos := Vector3(-7.6, 0.0, 13.4)
	_place_kit(floor_map, s1_kit, "CampfirePit", hearth_pos, 22.0)
	_add_post(floor_map, hearth_pos, 1.0)
	_add_light(floor_map, hearth_pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.62, 0.24), 2.8, 10.5)

	# =========================================================================
	# 6. LIVING STROLLING TOWNSFOLK (6 villagers walking across all districts!)
	# =========================================================================
	var walk1 := _place_strolling_npc(floor_map, npc_kit, "NPC_Townswoman", [
		Vector3(-4.2, 0.0, 3.8), Vector3(4.6, 0.0, 3.8), Vector3(4.6, 0.0, -2.6), Vector3(-4.2, 0.0, -2.6)
	], 1.35, 0.4)
	if walk1 != null:
		walk1.set_ambient_lines([
			"Did you hear the well humming again? Gives me chills.",
			"Archivist Orin's up by the Guild Hall if you're taking contracts.",
		])
	var walk2 := _place_strolling_npc(floor_map, npc_kit, "NPC_Townsman", [
		Vector3(2.8, 0.0, 13.5), Vector3(2.8, 0.0, -14.0), Vector3(-2.6, 0.0, -14.0), Vector3(-2.6, 0.0, 13.5)
	], 1.50, 1.8)
	if walk2 != null:
		walk2.set_ambient_lines([
			"The dry aqueduct leads straight north into the old Chalk Foundations.",
			"Watch your footing outside the gate — stalkers prowl the ridge.",
		])
	var walk3 := _place_strolling_npc(floor_map, npc_kit, "NPC_Miner", [
		Vector3(-12.5, 0.0, 1.2), Vector3(-4.5, 0.0, 1.2), Vector3(-4.5, 0.0, 9.2), Vector3(-10.5, 0.0, 9.2)
	], 1.25, 2.7)
	if walk3 != null:
		walk3.set_ambient_lines([
			"Pick's sharp, pack's light — only way to come back up.",
			"Sera can fuse duplicate gear at the Lithic Crucible.",
		])
	var walk4 := _place_strolling_npc(floor_map, npc_kit, "NPC_Scholar", [
		Vector3(-9.5, 0.0, -5.0), Vector3(8.5, 0.0, -5.0), Vector3(11.0, 0.0, -10.5), Vector3(-9.5, 0.0, -10.5)
	], 1.20, 3.5)
	if walk4 != null:
		walk4.set_ambient_lines([
			"Every secret uncovered on Floor 1 convinces another specialist to join camp!",
			"The Ancients sealed their chambers behind old rubble and crates.",
		])
	# Market Quarter shoppers strolling between the Pavilion & Market Stalls!
	var walk5 := _place_strolling_npc(floor_map, npc_kit, "NPC_Townswoman", [
		Vector3(11.5, 0.0, -1.5), Vector3(17.8, 0.0, -1.5), Vector3(17.8, 0.0, 4.4), Vector3(11.5, 0.0, 4.4)
	], 1.20, 1.1)
	if walk5 != null:
		walk5.set_ambient_lines([
			"Bram's selling tonics at the pavilion, and Mira brews down south.",
			"Have you seen the Town Stash? Keeps your spare relics safe.",
		])
	# South Homes Lane neighbor walking past Tavern, Homes & Apothecary!
	var walk6 := _place_strolling_npc(floor_map, npc_kit, "NPC_Townsman", [
		Vector3(-11.0, 0.0, 18.2), Vector3(10.5, 0.0, 18.2), Vector3(10.5, 0.0, 16.0), Vector3(-11.0, 0.0, 16.0)
	], 1.30, 2.2)
	if walk6 != null:
		walk6.set_ambient_lines([
			"Evening at The Sunken Flask beats another night watching the ridge.",
			"Three chimneys cracked last week when the Shelf shifted.",
		])

	# Village garden timber fences, wildflowers, shade trees, wagons & sunlit pollen!
	for fspec in [
		[Vector3(-17.8, 0.0, 19.6), 12.0],
		[Vector3(10.2, 0.0, 19.8), -8.0],
		[Vector3(20.6, 0.0, 19.6), -18.0],
		[Vector3(13.2, 0.0, -12.8), 14.0],
		[Vector3(-23.8, 0.0, 7.6), 88.0],
	]:
		_place_kit(floor_map, npc_kit, "TimberFenceSpan", fspec[0] as Vector3, float(fspec[1]))
	var pollen := WorldParticles.create_surface_pollen()
	pollen.position = Vector3(0.0, 2.2, 0.0)
	floor_map.add_child(pollen)

	for mpatch in [
		[Vector3(-20.5, 0.015, 8.8), 25.0, 1.40, true],
		[Vector3(9.6, 0.015, 18.6), -40.0, 1.35, true],
		[Vector3(-12.2, 0.015, 22.8), 55.0, 1.30, false],
		[Vector3(10.5, 0.015, -14.8), 110.0, 1.25, true],
		[Vector3(-8.4, 0.015, -21.0), 15.0, 1.20, true],
	]:
		var sc: float = float(mpatch[2])
		_place_kit_scaled(floor_map, ow_kit, "OverworldMossPatch" if bool(mpatch[3]) else "OverworldEarthPatch", mpatch[0] as Vector3, float(mpatch[1]), Vector3(sc, 1.0, sc))

	for gtree in [
		[Vector3(-26.8, 0.0, 7.6), 35.0, 1.12],
		[Vector3(27.5, 0.0, -8.8), -70.0, 1.08],
		[Vector3(-24.2, 0.0, -19.8), 15.0, 1.04],
		[Vector3(24.6, 0.0, 23.0), 110.0, 1.06],
		[Vector3(-14.6, 0.0, 23.2), -25.0, 1.02],
		[Vector3(26.8, 0.0, -19.2), 62.0, 1.00],
	]:
		var gpos: Vector3 = gtree[0]
		var gsc: float = float(gtree[2])
		_place_kit_scaled(floor_map, ow_kit, "AncientGnarledTree", gpos, float(gtree[1]), Vector3(gsc, gsc, gsc))
		_add_post(floor_map, gpos, 0.80)

	for tpos in [Vector3(-27.8, 0.0, -14.2), Vector3(28.4, 0.0, 8.8), Vector3(-28.4, 0.0, 22.8), Vector3(28.0, 0.0, 22.4)]:
		_place_kit(floor_map, ow_kit, "ScrubCypress", tpos, tpos.x * 31.0)
		_add_post(floor_map, tpos, 0.62)

	for bpos in [Vector3(-29.2, 0.0, -0.8), Vector3(29.4, 0.0, -2.6), Vector3(-28.6, 0.0, -23.6), Vector3(28.8, 0.0, -23.8)]:
		_place_kit_scaled(floor_map, ow_kit, "MossyBoulderCluster", bpos, bpos.x * 23.0, Vector3(0.95, 0.95, 0.95))
		_add_post(floor_map, bpos, 1.05)

	for wpos in [Vector3(-22.2, 0.0, -1.8), Vector3(11.8, 0.0, -21.4), Vector3(27.0, 0.0, 6.2)]:
		_place_kit(floor_map, ow_kit, "RuinedSupplyWagon", wpos, wpos.z * 11.0)
		_add_post(floor_map, wpos, 1.35)
	_place_kit(floor_map, ow_kit, "WeatheredObelisk", Vector3(-6.8, 0.0, -16.8), 18.0)
	_add_post(floor_map, Vector3(-6.8, 0.0, -16.8), 0.85)
	_place_kit(floor_map, ow_kit, "SubsidenceCrack", Vector3(2.2, 0.0, 14.2), 18.0)

	for fl_pos in [
		Vector3(-19.5, 0.0, 9.6), Vector3(-16.2, 0.0, 19.2), Vector3(9.2, 0.0, 19.6),
		Vector3(16.6, 0.0, 17.8), Vector3(-5.0, 0.0, -21.8), Vector3(4.8, 0.0, -21.8),
		Vector3(-26.2, 0.0, -2.0), Vector3(25.6, 0.0, -11.8), Vector3(-24.8, 0.0, -13.2),
		Vector3(11.4, 0.0, -13.2), Vector3(-9.2, 0.0, 16.2), Vector3(7.4, 0.0, 16.4),
	]:
		_place_kit(floor_map, ow_kit, "FloweringScrubBush" if fl_pos.x < 0.0 else "WildGrassTuft", fl_pos, fl_pos.z * 27.0)
	for ag_pos in [Vector3(-9.5, 0.0, 24.4), Vector3(9.8, 0.0, 24.2), Vector3(-26.4, 0.0, -12.6), Vector3(11.2, 0.0, -23.8), Vector3(-4.2, 0.0, -23.4), Vector3(4.2, 0.0, -23.4)]:
		_place_kit(floor_map, ow_kit, "PlateauAgave", ag_pos, ag_pos.x * 41.0)

	# =========================================================================
	# 7. SURROUNDING COUNTRYSIDE & ROLLING FRONTIER OUTSKIRTS (ALL 4 SIDES!)
	# =========================================================================
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261226

	for i in range(48):
		var ang := TAU * float(i) / 48.0 + rng.randf_range(-0.08, 0.08)
		var rad := rng.randf_range(40.0, 68.0)
		var op := Vector3(cos(ang) * rad * 1.15, -0.01, sin(ang) * rad)
		var osc := rng.randf_range(1.6, 2.8)
		_place_kit_scaled(floor_map, ow_kit, "OverworldMossPatch" if (i % 2 == 0) else "OverworldEarthPatch", op, rng.randf_range(0.0, 360.0), Vector3(osc, 1.0, osc))

	_place_kit_scaled(floor_map, ow_kit, "DryAqueductSpan", Vector3(-18.0, 0.0, -42.0), 14.0, Vector3(1.25, 1.25, 1.25))
	_place_kit_scaled(floor_map, ow_kit, "DryAqueductSpan", Vector3(20.0, 0.0, -40.0), -18.0, Vector3(1.20, 1.20, 1.20))
	_place_kit_scaled(floor_map, ow_kit, "NaturalStoneArch", Vector3(0.0, 0.0, -38.0), 0.0, Vector3(1.25, 1.20, 1.25))

	# Outer frontier homesteads beyond the walls using our varied cottage/home architecture!
	for out_h in [
		["LimestoneCottage", Vector3(-40.0, 0.0, -26.0), 28.0],
		["CraftsmanHome", Vector3(-42.0, 0.0, 6.0), 82.0],
		["TownHouseTwoStory", Vector3(41.0, 0.0, -20.0), -42.0],
		["LimestoneCottage", Vector3(42.0, 0.0, 12.0), -75.0],
		["CraftsmanHome", Vector3(-18.0, 0.0, 37.0), 14.0],
		["LimestoneCottage", Vector3(20.0, 0.0, 36.0), -22.0],
	]:
		if town_kit != null:
			_place_kit(floor_map, town_kit, String(out_h[0]), out_h[1] as Vector3, float(out_h[2]))
		else:
			_place_kit(floor_map, ow_kit, "FrontierHouse", out_h[1] as Vector3, float(out_h[2]))

	for i in range(32):
		var ang := TAU * float(i) / 32.0 + rng.randf_range(-0.07, 0.07)
		var rx := cos(ang) * rng.randf_range(44.0, 64.0)
		var rz := sin(ang) * rng.randf_range(38.0, 56.0)
		if absf(rx) < 7.2:
			continue
		var msc := rng.randf_range(1.25, 2.35)
		var prop := "LayeredMesaRock" if (i % 3 == 0) else ("LimestoneCrag" if (i % 3 == 1) else "MossyBoulderCluster")
		_place_kit_scaled(floor_map, ow_kit, prop, Vector3(rx, -0.05, rz), rng.randf_range(0.0, 360.0), Vector3(msc, msc, msc))

	for i in range(56):
		var ang := TAU * float(i) / 56.0 + rng.randf_range(-0.06, 0.06)
		var rx := cos(ang) * rng.randf_range(36.0, 58.0)
		var rz := sin(ang) * rng.randf_range(31.0, 50.0)
		if absf(rx) < 6.0 and rz < -24.0:
			continue
		var tsc := rng.randf_range(0.95, 1.55)
		var tprop := "AncientGnarledTree" if (i % 3 == 0) else "ScrubCypress"
		_place_kit_scaled(floor_map, ow_kit, tprop, Vector3(rx, -0.04, rz), rng.randf_range(0.0, 360.0), Vector3(tsc, tsc, tsc))

	for i in range(64):
		var ang := TAU * float(i) / 64.0 + rng.randf_range(-0.08, 0.08)
		var rx := cos(ang) * rng.randf_range(35.0, 54.0)
		var rz := sin(ang) * rng.randf_range(30.0, 48.0)
		var fsc := rng.randf_range(1.0, 1.65)
		var fprop := "FloweringScrubBush" if (i % 3 == 0) else ("WildGrassTuft" if (i % 3 == 1) else "PlateauAgave")
		_place_kit_scaled(floor_map, ow_kit, fprop, Vector3(rx, -0.03, rz), rng.randf_range(0.0, 360.0), Vector3(fsc, fsc, fsc))

	ow_kit.free()
	s1_kit.free()
	npc_kit.free()
	if town_kit != null:
		town_kit.free()
	if clutter_kit != null:
		clutter_kit.free()
	return floor_map


static func _place_npc(floor_map: StratumFloor, kit: Node3D, prop: String, pos: Vector3, yaw: float, style: String, phase: float) -> TownNpc3D:
	var model := TownNpc3D.instantiate_npc_model(prop, kit)
	if model == null:
		return null
	var npc := TownNpc3D.new()
	npc.position = pos
	npc.setup(model, yaw, style, phase)
	floor_map.add_child(npc)
	_add_post(floor_map, pos, 0.45)
	return npc


static func _place_strolling_npc(floor_map: StratumFloor, kit: Node3D, prop: String, waypoints: Array[Vector3], speed: float, phase: float) -> TownNpc3D:
	if waypoints.is_empty():
		return null
	var model := TownNpc3D.instantiate_npc_model(prop, kit)
	if model == null:
		return null
	var npc := TownNpc3D.new()
	npc.position = waypoints[0]
	npc.setup(model, 0.0, "idle", phase)
	npc.set_patrol_points(waypoints, speed)
	floor_map.add_child(npc)
	return npc


static func _make_steppe_ground(stem: String, tint: Color, uv_scale: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var alb_path := "res://assets/textures/%s_albedo.png" % stem
	if ResourceLoader.exists(alb_path):
		mat.albedo_texture = load(alb_path)
		mat.albedo_color = tint
	else:
		mat.albedo_color = Color(0.38, 0.40, 0.28)
	var nrm_path := "res://assets/textures/%s_normal.png" % stem
	if ResourceLoader.exists(nrm_path):
		mat.normal_enabled = true
		mat.normal_texture = load(nrm_path)
		mat.normal_scale = 0.65
	mat.roughness = 0.94
	mat.metallic = 0.0
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	return mat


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


static func _add_light(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.position = pos
	parent.add_child(l)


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


static func _add_box_blocker(floor_map: StratumFloor, pos: Vector3, sz: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos + Vector3(0.0, sz.y * 0.5, 0.0)
	body.collision_layer = StratumFloor.LAYER_SOLID
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
	body.add_child(col)
	floor_map.add_child(body)
	floor_map.add_prop(pos, maxf(sz.x, sz.z) * 0.45)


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

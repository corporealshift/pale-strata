class_name TownBuilder
extends RefCounted
## Builds Chalkhead Settlement (floor_number = -2): a sprawling, grounded Frontier Town
## nestled on continuous Pale Shelf steppe terrain stretching to the horizon on every side
## (zero chasm void, zero floating slab). Features Central Market Square & Calcified Well,
## Archivist Guild Hall & Survey Board, Sera's Lithic Forge, the glowing Lithic Crucible,
## Quartermaster Bram's Stall, Permanent Town Stash, Guild Gear Rack, Frontier Cottages,
## Guild Waystone, and the North Gatehouse leading out onto The Pale Shelf Overworld.

const OW_KIT := "res://assets/models/overworld_kit.glb"
const S1_KIT := "res://assets/models/stratum1_kit.glb"
const NPC_KIT := "res://assets/models/npc_kit.glb"
const TOWN_KIT := "res://assets/models/town_buildings.glb"


static func build() -> StratumFloor:
	var floor_map := StratumFloor.new()
	floor_map.name = "ChalkheadTown"
	floor_map.floor_number = -2
	floor_map.item_level = 1

	# Spacious 48m x 40m frontier town footprint (~3x previous area!)
	var rect := Rect2(-24.0, -20.0, 48.0, 40.0)
	floor_map.rooms.append({"rect": rect, "kind": {"id": "town"}})
	floor_map.start_room = 0
	floor_map.anchor_room = 0
	floor_map.exit_room = 0
	floor_map.build_navigation()

	var flagstone := _make_stone("stone_flagstone", 1.05, 0.88, 0.26, Color(1.02, 0.96, 0.86))
	var road_stone := _make_stone("stone_pillar", 0.95, 0.84, 0.30, Color(0.78, 0.79, 0.78))
	var stone := _make_stone("stone_pillar", 1.05, 0.90, 0.28, Color(0.88, 0.84, 0.76))
	var steppe_earth := _make_ground_meadow(Color(0.42, 0.44, 0.30), 0.24)
	var outer_meadow := _make_ground_meadow(Color(0.32, 0.38, 0.25), 0.18)

	# -------------------------------------------------------------------------
	# CONTINUOUS HORIZON TERRAIN (240m x 240m solid steppe covering EVERY direction!)
	# -------------------------------------------------------------------------
	var horizon_plane := MeshInstance3D.new()
	var hpm := PlaneMesh.new()
	hpm.size = Vector2(240.0, 240.0)
	horizon_plane.mesh = hpm
	horizon_plane.material_override = outer_meadow
	horizon_plane.position = Vector3(0.0, -0.06, 0.0)
	floor_map.add_child(horizon_plane)

	# Warm inner dirt/grass border apron seamlessly blending town cobblestones into the steppe
	var apron := MeshInstance3D.new()
	var apm := PlaneMesh.new()
	apm.size = Vector2(76.0, 68.0)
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
	var cols := 11
	var rows := 9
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

	# Broad paved avenues: North-South main road (extending out past the North Gate!) & East-West craft/market lane
	var ns_road := MeshInstance3D.new()
	var nsm := PlaneMesh.new()
	nsm.size = Vector2(5.6, 86.0)
	ns_road.mesh = nsm
	ns_road.material_override = road_stone
	ns_road.position = Vector3(0.0, 0.014, -8.0)
	floor_map.add_child(ns_road)

	var ew_road := MeshInstance3D.new()
	var ewm := PlaneMesh.new()
	ewm.size = Vector2(44.0, 5.2)
	ew_road.mesh = ewm
	ew_road.material_override = road_stone
	ew_road.position = Vector3(0.0, 0.014, 1.5)
	floor_map.add_child(ew_road)

	# Grand Central Market Square paving around the Calcified Town Well
	var plaza := MeshInstance3D.new()
	var plm := PlaneMesh.new()
	plm.size = Vector2(15.5, 13.5)
	plaza.mesh = plm
	plaza.material_override = road_stone
	plaza.position = Vector3(0.0, 0.018, 1.2)
	floor_map.add_child(plaza)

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

	# Low weathered village boundary walls along North & West (leaving open road north) & low curbs South/East
	for nx in [-21.0, -17.0, -13.0, -9.0, -5.8, 5.8, 9.0, 13.0, 17.0, 21.0]:
		var wprop := "CastleButtressWall" if (int(absf(nx)) % 2 == 0) else "CloisterArcadeWall"
		_place_kit_scaled(floor_map, s1_kit, wprop, Vector3(nx, 0.0, rect.position.y - 0.35), 0.0, Vector3(1.0, 0.72, 1.0))
	for nz in [-17.0, -13.0, -9.0, -5.0, -1.0, 3.0, 7.0, 11.0, 15.0, 18.5]:
		var wprop := "CastleButtressWall" if (int(absf(nz)) % 2 == 1) else "CloisterArcadeWall"
		_place_kit_scaled(floor_map, s1_kit, wprop, Vector3(rect.position.x - 0.35, 0.0, nz), 90.0, Vector3(1.0, 0.72, 1.0))
	# Low rustic stone village curbs on South & East (keeps isometric sightline 100% unobstructed!)
	for ex in [-18.0, -9.0, 9.0, 18.0]:
		var curb := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(8.4, 0.62, 0.85)
		curb.mesh = cm
		curb.material_override = stone
		curb.position = Vector3(ex, 0.22, rect.end.y + 0.30)
		floor_map.add_child(curb)
	for ez in [-15.0, -7.5, 0.0, 7.5, 15.0]:
		var curb := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.85, 0.62, 7.0)
		curb.mesh = cm
		curb.material_override = stone
		curb.position = Vector3(rect.end.x + 0.30, 0.22, ez)
		floor_map.add_child(curb)

	# =========================================================================
	# 1. CENTRAL MARKET SQUARE — Calcified Dry Well (Act I Story Hook)
	# =========================================================================
	var well_pos := Vector3(0.0, 0.0, 1.2)
	_place_kit(floor_map, ow_kit, "CalcifiedWell", well_pos, 18.0)
	_add_post(floor_map, well_pos, 1.60)
	_add_light(floor_map, well_pos + Vector3(0.0, 1.85, 0.0), Color(0.28, 0.88, 1.0), 3.0, 10.0)
	var well_st := CampStation3D.new()
	well_st.position = well_pos + Vector3(0.0, 0.0, 1.7)
	well_st.setup("town_well", "Calcified Town Well", "INSPECT WELL", Color(0.42, 0.90, 1.0), 2.3, 3.0)
	floor_map.add_child(well_st)
	floor_map.extra_interactables.append(well_st)

	# Market plaza lanterns framing the four corners of the central square
	for lpos in [Vector3(-6.2, 0.0, -4.4), Vector3(6.2, 0.0, -4.4), Vector3(-6.2, 0.0, 6.8), Vector3(6.2, 0.0, 6.8)]:
		_place_kit(floor_map, s1_kit, "AncientBrazier", lpos, 0.0)
		_add_post(floor_map, lpos, 0.55)
		_add_light(floor_map, lpos + Vector3(0.0, 1.7, 0.0), Color(1.0, 0.68, 0.28), 2.2, 9.0)

	# =========================================================================
	# 2. NORTH GATEHOUSE & GUILD WAYSTONE — Road to The Pale Shelf Overworld
	# =========================================================================
	var gate_pos := Vector3(0.0, 0.0, -18.8)
	_place_kit_scaled(floor_map, ow_kit, "TownGateArch", gate_pos, 0.0, Vector3(1.15, 1.15, 1.15))
	_add_post(floor_map, gate_pos + Vector3(-3.6, 0.0, 0.0), 1.3)
	_add_post(floor_map, gate_pos + Vector3(3.6, 0.0, 0.0), 1.3)
	_add_light(floor_map, gate_pos + Vector3(0.0, 3.5, 1.6), Color(1.0, 0.72, 0.34), 3.4, 13.0)
	var gate_st := CampStation3D.new()
	gate_st.position = Vector3(0.0, 0.0, -16.8)
	gate_st.setup("to_overworld", "The Pale Shelf", "ENTER OVERWORLD", Color(0.95, 0.84, 0.54), 3.8, 3.6)
	floor_map.add_child(gate_st)
	floor_map.extra_interactables.append(gate_st)

	var way_pos := Vector3(6.4, 0.0, -14.2)
	_place_kit(floor_map, ow_kit, "TrailCairn", way_pos, -25.0)
	_add_post(floor_map, way_pos, 0.78)
	_add_light(floor_map, way_pos + Vector3(0.0, 2.0, 0.0), Color(0.40, 0.88, 1.0), 2.6, 8.5)
	var way_st := CampStation3D.new()
	way_st.position = way_pos
	way_st.setup("camp_descent", "Guild Waystone", "FAST TRAVEL", Color(0.45, 0.90, 1.0), 2.4, 3.0)
	floor_map.add_child(way_st)
	floor_map.extra_interactables.append(way_st)

	# =========================================================================
	# 3. NORTH-WEST — Archivist Guild Hall, Survey Board & Archivist Orin
	# =========================================================================
	var hall_pos := Vector3(-13.8, 0.0, -12.2)
	_place_kit_scaled(floor_map, ow_kit, "GuildHallBuilding", hall_pos, 16.0, Vector3(1.12, 1.12, 1.12))
	_add_box_blocker(floor_map, hall_pos, Vector3(8.0, 4.2, 5.8))
	_add_light(floor_map, hall_pos + Vector3(0.8, 2.8, 3.6), Color(1.0, 0.74, 0.38), 3.0, 11.0)

	var board_pos := Vector3(-8.4, 0.0, -7.8)
	_place_kit(floor_map, ow_kit, "SurveyBoard", board_pos, 26.0)
	_add_post(floor_map, board_pos, 0.95)
	var board_st := CampStation3D.new()
	board_st.position = board_pos + Vector3(0.5, 0.0, 1.0)
	board_st.setup("survey_board", "Archivist Survey Board", "GUILD DIRECTIVES", Color(0.96, 0.84, 0.50), 2.3, 3.0)
	floor_map.add_child(board_st)
	floor_map.extra_interactables.append(board_st)

	var orin_st := CampStation3D.new()
	orin_st.position = Vector3(-12.6, 0.0, -6.8)
	orin_st.setup("archivist", "Archivist Orin", "SPEAK / REST", Color(0.95, 0.86, 0.60), 2.2, 3.0)
	floor_map.add_child(orin_st)
	floor_map.extra_interactables.append(orin_st)
	_place_npc(floor_map, npc_kit, "NPC_ArchivistOrin", Vector3(-12.6, 0.0, -7.5), 24.0, "archivist", 0.2)

	# North Gatehouse Twin Fortified Watchtowers, Frontier Sentries, Banners & Village Signpost!
	if town_kit != null:
		_place_kit(floor_map, town_kit, "GateWatchTower", Vector3(-6.2, 0.0, -18.5), 0.0)
		_add_box_blocker(floor_map, Vector3(-6.2, 0.0, -18.5), Vector3(3.8, 4.0, 3.8))
		_place_kit(floor_map, town_kit, "GateWatchTower", Vector3(6.2, 0.0, -18.5), 0.0)
		_add_box_blocker(floor_map, Vector3(6.2, 0.0, -18.5), Vector3(3.8, 4.0, 3.8))
	_place_npc(floor_map, npc_kit, "NPC_TownGuard", Vector3(-3.8, 0.0, -16.8), 16.0, "idle", 1.1)
	_place_npc(floor_map, npc_kit, "NPC_TownGuard", Vector3(3.8, 0.0, -16.8), -16.0, "idle", 2.4)
	_place_npc(floor_map, npc_kit, "NPC_Scholar", Vector3(-9.8, 0.0, -10.5), 34.0, "archivist", 0.9)
	_place_kit(floor_map, npc_kit, "GuildBannerPost", Vector3(-4.8, 0.0, -15.2), 10.0)
	_place_kit(floor_map, npc_kit, "GuildBannerPost", Vector3(4.8, 0.0, -15.2), -10.0)
	_place_kit(floor_map, npc_kit, "GuildBannerPost", Vector3(-8.8, 0.0, -12.6), 20.0)
	_place_kit(floor_map, npc_kit, "VillageSignpost", Vector3(-4.2, 0.0, 7.6), 28.0)
	_add_post(floor_map, Vector3(-4.2, 0.0, 7.6), 0.45)
	_add_light(floor_map, Vector3(-3.8, 2.3, 7.6), Color(1.0, 0.76, 0.34), 1.8, 7.5)

	# =========================================================================
	# 4. WEST CRAFT COURTYARD — Sera's Forge & The Lithic Crucible
	# =========================================================================
	var forge_pos := Vector3(-16.2, 0.0, 2.6)
	_place_kit_scaled(floor_map, ow_kit, "SmithForge", forge_pos, 78.0, Vector3(1.10, 1.10, 1.10))
	_add_post(floor_map, forge_pos, 1.70)
	_add_light(floor_map, forge_pos + Vector3(1.5, 2.0, 0.0), Color(1.0, 0.56, 0.22), 3.6, 11.5)
	var ench_st := CampStation3D.new()
	ench_st.position = forge_pos + Vector3(2.2, 0.0, 0.3)
	ench_st.setup("enchanter", "Sera · Forge & Tonics", "ENCHANT / TONICS", Color(0.46, 0.90, 1.0), 2.4, 3.2)
	floor_map.add_child(ench_st)
	floor_map.extra_interactables.append(ench_st)
	_place_npc(floor_map, npc_kit, "NPC_SeraSmith", forge_pos + Vector3(2.15, 0.0, -1.0), 68.0, "smith", 0.7)
	var f_sparks := WorldParticles.create_forge_sparks(Color(1.0, 0.62, 0.20))
	f_sparks.position = forge_pos + Vector3(0.4, 1.35, 0.0)
	floor_map.add_child(f_sparks)
	var f_smoke := WorldParticles.create_chimney_smoke()
	f_smoke.position = forge_pos + Vector3(-0.3, 3.1, 0.0)
	floor_map.add_child(f_smoke)

	var cruc_pos := Vector3(-12.2, 0.0, 5.2)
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

	# =========================================================================
	# 5. EAST MARKET STREET — Quartermaster Stall, Town Stash & Gear Rack
	# =========================================================================
	var stall_pos := Vector3(14.8, 0.0, -3.6)
	_place_kit_scaled(floor_map, ow_kit, "MerchantStall", stall_pos, -74.0, Vector3(1.08, 1.08, 1.08))
	_add_post(floor_map, stall_pos, 1.60)
	_add_light(floor_map, stall_pos + Vector3(-1.6, 2.3, 0.0), Color(1.0, 0.72, 0.32), 2.8, 10.5)
	var merch_st := CampStation3D.new()
	merch_st.position = stall_pos + Vector3(-2.0, 0.0, 0.4)
	merch_st.setup("enchanter", "Quartermaster Bram", "BUY TONICS / IMBUE", Color(1.0, 0.82, 0.42), 2.4, 3.1)
	floor_map.add_child(merch_st)
	floor_map.extra_interactables.append(merch_st)
	_place_npc(floor_map, npc_kit, "NPC_QuartermasterBram", stall_pos + Vector3(-1.3, 0.0, -0.9), -72.0, "idle", 1.8)

	var stash_pos := Vector3(13.4, 0.0, 5.2)
	_place_kit(floor_map, s1_kit, "TreasureChestClosed", stash_pos, -45.0)
	_add_post(floor_map, stash_pos, 0.90)
	_add_light(floor_map, stash_pos + Vector3(-0.6, 1.6, 0.0), Color(1.0, 0.80, 0.36), 2.2, 7.5)
	var stash_st := CampStation3D.new()
	stash_st.position = stash_pos
	stash_st.setup("stash", "Town Stash", "OPEN TOWN STASH", Color(1.0, 0.82, 0.36), 2.1, 3.0)
	floor_map.add_child(stash_st)
	floor_map.extra_interactables.append(stash_st)

	var rack_pos := Vector3(16.6, 0.0, 8.8)
	_place_kit(floor_map, s1_kit, "WeaponRack", rack_pos, -110.0)
	_add_post(floor_map, rack_pos, 0.90)
	var rack_st := CampStation3D.new()
	rack_st.position = rack_pos
	rack_st.setup("weapon_rack", "Guild Gear Rack", "TAKE SPARE PICK", Color(0.86, 0.78, 0.62), 2.2, 2.9)
	floor_map.add_child(rack_st)
	floor_map.extra_interactables.append(rack_st)

	# =========================================================================
	# 6. BUSTLING TOWN DISTRICTS: TAVERN, APOTHECARY, CHAPEL, DEPOT, MARKET & TOWNSFOLK!
	# =========================================================================
	if town_kit != null:
		# South-West District: "The Sunken Flask" 2-story Tavern & Innkeeper!
		var tav_pos := Vector3(-12.8, 0.0, 15.2)
		_place_kit(floor_map, town_kit, "TavernInn", tav_pos, 174.0)
		_add_box_blocker(floor_map, tav_pos, Vector3(7.6, 4.2, 5.4))
		_add_light(floor_map, tav_pos + Vector3(0.6, 2.6, -3.6), Color(1.0, 0.68, 0.28), 3.4, 12.0)
		var t_smoke := WorldParticles.create_chimney_smoke()
		t_smoke.position = tav_pos + Vector3(-2.6, 7.6, -1.2)
		floor_map.add_child(t_smoke)
		_place_npc(floor_map, npc_kit, "NPC_Innkeeper", tav_pos + Vector3(0.9, 0.0, -3.5), 174.0, "idle", 0.5)
		var inn_st := CampStation3D.new()
		inn_st.position = tav_pos + Vector3(0.9, 0.0, -4.1)
		inn_st.setup("innkeeper", "The Sunken Flask · Innkeeper", "REST & HEAR NEWS", Color(1.0, 0.78, 0.40), 2.5, 3.2)
		floor_map.add_child(inn_st)
		floor_map.extra_interactables.append(inn_st)

		# South-East District: Mira's Apothecary Shop & Herbalist!
		var apoth_pos := Vector3(12.6, 0.0, 13.8)
		_place_kit(floor_map, town_kit, "ApothecaryHouse", apoth_pos, -158.0)
		_add_box_blocker(floor_map, apoth_pos, Vector3(5.2, 3.6, 4.6))
		_add_light(floor_map, apoth_pos + Vector3(-1.0, 2.2, -3.2), Color(0.38, 0.92, 0.86), 2.8, 10.0)
		var a_smoke := WorldParticles.create_chimney_smoke()
		a_smoke.position = apoth_pos + Vector3(1.4, 5.0, -1.0)
		floor_map.add_child(a_smoke)
		_place_npc(floor_map, npc_kit, "NPC_Herbalist", apoth_pos + Vector3(-1.0, 0.0, -3.4), -154.0, "archivist", 1.4)
		var herb_st := CampStation3D.new()
		herb_st.position = apoth_pos + Vector3(-1.0, 0.0, -4.0)
		herb_st.setup("enchanter", "Mira · Apothecary", "BUY TONICS / IMBUE", Color(0.46, 0.94, 0.84), 2.4, 3.1)
		floor_map.add_child(herb_st)
		floor_map.extra_interactables.append(herb_st)

		# North-East Quarter: Archivist Sanctuary Chapel & Scribe!
		var chap_pos := Vector3(15.6, 0.0, -12.6)
		_place_kit(floor_map, town_kit, "ArchivistChapel", chap_pos, -28.0)
		_add_box_blocker(floor_map, chap_pos, Vector3(5.8, 4.5, 7.2))
		_add_light(floor_map, chap_pos + Vector3(-2.4, 3.0, 3.6), Color(0.44, 0.86, 1.0), 3.0, 11.5)
		_place_npc(floor_map, npc_kit, "NPC_Scholar", chap_pos + Vector3(-2.8, 0.0, 4.4), -32.0, "archivist", 2.2)

		# West Excavation Yard: Open Timber Supply Barn Depot & Miners!
		var depot_pos := Vector3(-18.2, 0.0, -3.6)
		_place_kit(floor_map, town_kit, "SupplyBarnDepot", depot_pos, 86.0)
		_add_box_blocker(floor_map, depot_pos, Vector3(4.2, 3.5, 6.2))
		_add_light(floor_map, depot_pos + Vector3(2.4, 2.4, 0.0), Color(1.0, 0.72, 0.30), 2.6, 9.5)
		_place_npc(floor_map, npc_kit, "NPC_Miner", depot_pos + Vector3(2.8, 0.0, 1.4), 78.0, "smith", 0.3)
		_place_npc(floor_map, npc_kit, "NPC_Miner", Vector3(-14.0, 0.0, 5.4), 48.0, "idle", 1.9)

		# Bustling Market Square Striped Merchant Stalls!
		for mspec in [
			[Vector3(9.4, 0.0, -6.4), -34.0, "NPC_Townswoman", 1.1],
			[Vector3(8.6, 0.0, 7.6), -142.0, "NPC_Townsman", 2.3],
			[Vector3(-8.4, 0.0, -2.6), 42.0, "NPC_Townswoman", 0.4],
		]:
			var mp: Vector3 = mspec[0]
			_place_kit(floor_map, town_kit, "MarketCanopyStall", mp, float(mspec[1]))
			_add_box_blocker(floor_map, mp, Vector3(3.4, 2.6, 1.8))
			_place_npc(floor_map, npc_kit, String(mspec[2]), mp + Vector3(0.0, 0.0, 1.5 if mp.z < 0.0 else -1.5), float(mspec[1]), "idle", float(mspec[3]))

	# Additional Frontier Cottages filling out the village perimeter blocks
	var inner_houses: Array[Array] = [
		[Vector3(19.6, 0.0, 1.8), -90.0, 0.98],
		[Vector3(19.4, 0.0, 15.8), -58.0, 1.00],
		[Vector3(-20.6, 0.0, 14.8), 46.0, 0.95],
	]
	for hspec in inner_houses:
		var hpos: Vector3 = hspec[0]
		var hsc: float = float(hspec[2])
		_place_kit_scaled(floor_map, ow_kit, "FrontierHouse", hpos, float(hspec[1]), Vector3(hsc, hsc, hsc))
		_add_box_blocker(floor_map, hpos, Vector3(5.0 * hsc, 3.6, 4.2 * hsc))
		var h_smoke := WorldParticles.create_chimney_smoke()
		h_smoke.position = hpos + Vector3(0.8, 4.2 * hsc, -0.4)
		floor_map.add_child(h_smoke)

	# 4 Living Strolling Townsfolk walking leisurely routes around Market Square, Well & Tavern!
	_place_strolling_npc(floor_map, npc_kit, "NPC_Townswoman", [
		Vector3(-4.2, 0.0, 3.8), Vector3(4.4, 0.0, 3.8), Vector3(4.8, 0.0, -2.6), Vector3(-4.2, 0.0, -2.6)
	], 1.35, 0.4)
	_place_strolling_npc(floor_map, npc_kit, "NPC_Townsman", [
		Vector3(2.8, 0.0, 9.6), Vector3(2.8, 0.0, -9.5), Vector3(-2.6, 0.0, -9.5), Vector3(-2.6, 0.0, 9.6)
	], 1.50, 1.8)
	_place_strolling_npc(floor_map, npc_kit, "NPC_Miner", [
		Vector3(-12.5, 0.0, 1.2), Vector3(-4.5, 0.0, 1.2), Vector3(-4.5, 0.0, 9.2), Vector3(-10.8, 0.0, 9.2)
	], 1.25, 2.7)
	_place_strolling_npc(floor_map, npc_kit, "NPC_Scholar", [
		Vector3(-9.5, 0.0, -4.5), Vector3(8.5, 0.0, -4.5), Vector3(11.0, 0.0, -7.8), Vector3(-9.5, 0.0, -7.8)
	], 1.20, 3.5)

	# Village garden timber fences & sunlit drifting pollen motes!
	for fspec in [
		[Vector3(-19.5, 0.0, 10.2), 82.0],
		[Vector3(17.8, 0.0, 12.2), 86.0],
		[Vector3(11.4, 0.0, -9.2), 14.0],
	]:
		_place_kit(floor_map, npc_kit, "TimberFenceSpan", fspec[0] as Vector3, float(fspec[1]))
	var pollen := WorldParticles.create_surface_pollen()
	pollen.position = Vector3(0.0, 2.2, 0.0)
	floor_map.add_child(pollen)

	# Warm community campfire in South Commons
	var hearth_pos := Vector3(-6.4, 0.0, 13.8)
	_place_kit(floor_map, s1_kit, "CampfirePit", hearth_pos, 22.0)
	_add_post(floor_map, hearth_pos, 1.0)
	_add_light(floor_map, hearth_pos + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.62, 0.24), 2.8, 10.5)

	# Inner gardens, moss/earth patches, gnarled shade trees, boulders, wagons & wildflowers
	for mpatch in [
		[Vector3(-16.5, 0.015, 8.8), 25.0, 1.35, true],
		[Vector3(9.6, 0.015, 14.5), -40.0, 1.40, true],
		[Vector3(-11.2, 0.015, 16.0), 55.0, 1.30, false],
		[Vector3(9.8, 0.015, -10.8), 110.0, 1.25, true],
		[Vector3(-7.4, 0.015, -15.6), 15.0, 1.15, true],
	]:
		var sc: float = float(mpatch[2])
		_place_kit_scaled(floor_map, ow_kit, "OverworldMossPatch" if bool(mpatch[3]) else "OverworldEarthPatch", mpatch[0] as Vector3, float(mpatch[1]), Vector3(sc, 1.0, sc))

	for gtree in [
		[Vector3(-20.4, 0.0, 9.2), 35.0, 1.12],
		[Vector3(20.6, 0.0, -7.8), -70.0, 1.04],
		[Vector3(-9.5, 0.0, -16.8), 15.0, 0.96],
		[Vector3(17.6, 0.0, 17.8), 110.0, 1.06],
		[Vector3(-4.8, 0.0, 17.8), -25.0, 1.00],
	]:
		var gpos: Vector3 = gtree[0]
		var gsc: float = float(gtree[2])
		_place_kit_scaled(floor_map, ow_kit, "AncientGnarledTree", gpos, float(gtree[1]), Vector3(gsc, gsc, gsc))
		_add_post(floor_map, gpos, 0.80)

	for tpos in [Vector3(-19.8, 0.0, -5.8), Vector3(19.6, 0.0, 11.4), Vector3(-6.2, 0.0, 17.6), Vector3(6.6, 0.0, 17.4)]:
		_place_kit(floor_map, ow_kit, "ScrubCypress", tpos, tpos.x * 31.0)
		_add_post(floor_map, tpos, 0.62)

	for bpos in [Vector3(-21.2, 0.0, -0.8), Vector3(21.4, 0.0, 7.6), Vector3(-19.6, 0.0, -16.6), Vector3(21.0, 0.0, -16.8)]:
		_place_kit_scaled(floor_map, ow_kit, "MossyBoulderCluster", bpos, bpos.x * 23.0, Vector3(0.95, 0.95, 0.95))
		_add_post(floor_map, bpos, 1.05)

	for wpos in [Vector3(-19.2, 0.0, 6.2), Vector3(11.4, 0.0, -15.4)]:
		_place_kit(floor_map, ow_kit, "RuinedSupplyWagon", wpos, wpos.z * 11.0)
		_add_post(floor_map, wpos, 1.35)
	_place_kit(floor_map, ow_kit, "WeatheredObelisk", Vector3(-6.4, 0.0, -11.4), 18.0)
	_add_post(floor_map, Vector3(-6.4, 0.0, -11.4), 0.85)
	_place_kit(floor_map, ow_kit, "SubsidenceCrack", Vector3(2.2, 0.0, 15.8), 18.0)

	# Inner village wildflowers, grass tufts, agaves & ferns
	for fl_pos in [
		Vector3(-15.5, 0.0, 9.6), Vector3(-12.6, 0.0, 14.2), Vector3(8.6, 0.0, 14.8),
		Vector3(11.2, 0.0, 11.8), Vector3(-5.0, 0.0, -15.8), Vector3(4.8, 0.0, -15.8),
		Vector3(-19.2, 0.0, -2.0), Vector3(18.6, 0.0, -8.8), Vector3(-17.8, 0.0, -8.2),
		Vector3(8.8, 0.0, -9.2), Vector3(-9.2, 0.0, 12.2), Vector3(7.4, 0.0, 11.4),
	]:
		_place_kit(floor_map, ow_kit, "FloweringScrubBush" if fl_pos.x < 0.0 else "WildGrassTuft", fl_pos, fl_pos.z * 27.0)
	for ag_pos in [Vector3(-7.5, 0.0, 15.8), Vector3(7.8, 0.0, 15.6), Vector3(-19.4, 0.0, -9.6), Vector3(10.2, 0.0, -16.8), Vector3(-4.2, 0.0, -17.4), Vector3(4.2, 0.0, -17.4)]:
		_place_kit(floor_map, ow_kit, "PlateauAgave", ag_pos, ag_pos.x * 41.0)

	# =========================================================================
	# 7. SURROUNDING COUNTRYSIDE & ROLLING FRONTIER OUTSKIRTS (ALL 4 SIDES!)
	# Guarantees continuous grounded terrain, trees, mesas, cottages & aqueducts
	# everywhere past the town walls so you NEVER see void or "behind" the town!
	# =========================================================================
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261226

	# Outer meadow & ochre earth scatter patches all around the outskirts
	for i in range(44):
		var ang := TAU * float(i) / 44.0 + rng.randf_range(-0.08, 0.08)
		var rad := rng.randf_range(31.0, 56.0)
		var op := Vector3(cos(ang) * rad * 1.15, -0.01, sin(ang) * rad)
		var osc := rng.randf_range(1.6, 2.8)
		_place_kit_scaled(floor_map, ow_kit, "OverworldMossPatch" if (i % 2 == 0) else "OverworldEarthPatch", op, rng.randf_range(0.0, 360.0), Vector3(osc, 1.0, osc))

	# Outer frontier homesteads & ancient aqueducts framing the valley beyond the walls
	_place_kit_scaled(floor_map, ow_kit, "DryAqueductSpan", Vector3(-16.0, 0.0, -34.0), 14.0, Vector3(1.25, 1.25, 1.25))
	_place_kit_scaled(floor_map, ow_kit, "DryAqueductSpan", Vector3(18.0, 0.0, -32.0), -18.0, Vector3(1.20, 1.20, 1.20))
	_place_kit_scaled(floor_map, ow_kit, "NaturalStoneArch", Vector3(0.0, 0.0, -30.0), 0.0, Vector3(1.25, 1.20, 1.25))
	for out_h in [
		[Vector3(-32.0, 0.0, -24.0), 25.0, 1.15],
		[Vector3(-34.0, 0.0, 4.0), 82.0, 1.10],
		[Vector3(33.0, 0.0, -18.0), -42.0, 1.12],
		[Vector3(34.0, 0.0, 10.0), -75.0, 1.08],
		[Vector3(-16.0, 0.0, 30.0), 14.0, 1.05],
		[Vector3(18.0, 0.0, 29.0), -22.0, 1.08],
	]:
		var sc: float = float(out_h[2])
		_place_kit_scaled(floor_map, ow_kit, "FrontierHouse", out_h[0] as Vector3, float(out_h[1]), Vector3(sc, sc, sc))

	# Ring of layered mesas, limestone crags, mossy boulders, gnarled trees & cypress groves on ALL 4 sides!
	for i in range(28):
		var ang := TAU * float(i) / 28.0 + rng.randf_range(-0.07, 0.07)
		var rx := cos(ang) * rng.randf_range(34.0, 52.0)
		var rz := sin(ang) * rng.randf_range(29.0, 46.0)
		# Keep North & South roads clear
		if absf(rx) < 6.8:
			continue
		var msc := rng.randf_range(1.25, 2.25)
		var prop := "LayeredMesaRock" if (i % 3 == 0) else ("LimestoneCrag" if (i % 3 == 1) else "MossyBoulderCluster")
		_place_kit_scaled(floor_map, ow_kit, prop, Vector3(rx, -0.05, rz), rng.randf_range(0.0, 360.0), Vector3(msc, msc, msc))

	for i in range(52):
		var ang := TAU * float(i) / 52.0 + rng.randf_range(-0.06, 0.06)
		var rx := cos(ang) * rng.randf_range(27.5, 48.0)
		var rz := sin(ang) * rng.randf_range(23.5, 42.0)
		if absf(rx) < 5.5 and rz < -18.0:
			continue
		var tsc := rng.randf_range(0.95, 1.55)
		var tprop := "AncientGnarledTree" if (i % 3 == 0) else "ScrubCypress"
		_place_kit_scaled(floor_map, ow_kit, tprop, Vector3(rx, -0.04, rz), rng.randf_range(0.0, 360.0), Vector3(tsc, tsc, tsc))

	for i in range(60):
		var ang := TAU * float(i) / 60.0 + rng.randf_range(-0.08, 0.08)
		var rx := cos(ang) * rng.randf_range(26.0, 44.0)
		var rz := sin(ang) * rng.randf_range(22.0, 38.0)
		var fsc := rng.randf_range(1.0, 1.65)
		var fprop := "FloweringScrubBush" if (i % 3 == 0) else ("WildGrassTuft" if (i % 3 == 1) else "PlateauAgave")
		_place_kit_scaled(floor_map, ow_kit, fprop, Vector3(rx, -0.03, rz), rng.randf_range(0.0, 360.0), Vector3(fsc, fsc, fsc))

	ow_kit.free()
	s1_kit.free()
	npc_kit.free()
	if town_kit != null:
		town_kit.free()
	return floor_map


static func _place_npc(floor_map: StratumFloor, kit: Node3D, prop: String, pos: Vector3, yaw: float, style: String, phase: float) -> void:
	var src := kit.find_child(prop, true, false) as Node3D
	if src == null:
		return
	var npc := TownNpc3D.new()
	npc.position = pos
	npc.setup(src.duplicate() as Node3D, yaw, style, phase)
	floor_map.add_child(npc)
	_add_post(floor_map, pos, 0.45)


static func _place_strolling_npc(floor_map: StratumFloor, kit: Node3D, prop: String, waypoints: Array[Vector3], speed: float, phase: float) -> void:
	var src := kit.find_child(prop, true, false) as Node3D
	if src == null or waypoints.is_empty():
		return
	var npc := TownNpc3D.new()
	npc.position = waypoints[0]
	npc.setup(src.duplicate() as Node3D, 0.0, "idle", phase)
	npc.set_patrol_points(waypoints, speed)
	floor_map.add_child(npc)


static func _make_ground_meadow(tint: Color, uv_scale: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.96
	mat.metallic = 0.0
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/stone_pillar_normal.png")
	mat.normal_scale = 0.22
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

class_name OverworldBuilder
extends RefCounted
## Builds The Pale Shelf Overworld (floor_number = -1): an open-ish wind-scoured
## limestone frontier region with dry ancient aqueducts, glowing subsidence fissures,
## roving surface monster packs, trail cairns, shrines/chests, and 2 discoverable ruin
## entrances (Stratum I: Chalk Foundations main delve + Collapsed Cistern side ruin).

const OW_KIT := "res://assets/models/overworld_kit.glb"
const S1_KIT := "res://assets/models/stratum1_kit.glb"
const NPC_KIT := "res://assets/models/npc_kit.glb"
const TILE: float = 4.5


static func build(run_seed: int, player: Player3D) -> StratumFloor:
	var floor_map := StratumFloor.new()
	floor_map.name = "PaleShelfOverworld"
	floor_map.floor_number = -1
	floor_map.item_level = 1
	floor_map.player = player

	# 5 interconnected open-air plateau zones stitched by wide stone causeways:
	#   0: South Gate Trailhead (return to Chalkhead Settlement)
	#   1: Dry Aqueduct Crossing (central crossroads, broken aqueduct spans & fissures)
	#   2: East Subsidence Overlook (treasure chest, shrine & Collapsed Cistern side ruin)
	#   3: West Broken Ridge (limestone crags, roving stalker pack, leading north)
	#   4: Chalk Foundations Ruin Approach (grand sunken entrance to Stratum I!)
	var zone_rects: Array[Rect2] = [
		Rect2(-9.0, 14.0, 18.0, 12.0),   # 0: South Trailhead
		Rect2(-13.0, -4.0, 26.0, 15.0),  # 1: Dry Aqueduct Crossing
		Rect2(16.0, -7.0, 18.0, 16.0),   # 2: East Subsidence Overlook
		Rect2(-29.0, -18.0, 15.0, 18.0), # 3: West Broken Ridge
		Rect2(-11.0, -34.0, 22.0, 16.0), # 4: Chalk Foundations Ruin Approach
	]
	for zr in zone_rects:
		floor_map.rooms.append({"rect": zr, "kind": {"id": "overworld"}})
	floor_map.start_room = 0
	floor_map.anchor_room = 1
	floor_map.exit_room = 4

	# Wide surface road connectors linking the 5 plateau zones cleanly
	var links: Array[Dictionary] = [
		{"a": 0, "b": 1, "center": Vector3(0.0, 0.0, 12.5), "size": Vector2(6.0, 3.6), "along_x": false},
		{"a": 1, "b": 2, "center": Vector3(14.5, 0.0, 2.0), "size": Vector2(3.6, 6.0), "along_x": true},
		{"a": 1, "b": 3, "center": Vector3(-13.5, 0.0, -1.5), "size": Vector2(3.6, 5.8), "along_x": true},
		{"a": 3, "b": 4, "center": Vector3(-12.5, 0.0, -19.5), "size": Vector2(4.2, 5.4), "along_x": true},
		{"a": 1, "b": 4, "center": Vector3(0.0, 0.0, -11.0), "size": Vector2(5.4, 14.4), "along_x": false},
	]
	for lnk in links:
		var c: Vector3 = lnk["center"]
		var sz: Vector2 = lnk["size"]
		var along_x: bool = bool(lnk["along_x"])
		var ra_idx: int = int(lnk["a"])
		var rb_idx: int = int(lnk["b"])
		var ra: Rect2 = zone_rects[ra_idx]
		var rb: Rect2 = zone_rects[rb_idx]
		var pa := Vector3(clampf(c.x, ra.position.x + 1.5, ra.end.x - 1.5), 0.0, clampf(c.z, ra.position.y + 1.5, ra.end.y - 1.5))
		var pb := Vector3(clampf(c.x, rb.position.x + 1.5, rb.end.x - 1.5), 0.0, clampf(c.z, rb.position.y + 1.5, rb.end.y - 1.5))
		var ends := {ra_idx: pa, rb_idx: pb}
		floor_map.bridges.append({
			"rect": Rect2(c.x - sz.x * 0.5, c.z - sz.y * 0.5, sz.x, sz.y),
			"center": c,
			"along_x": along_x,
			"ends": ends,
		})
		floor_map.add_lane(pa, 2.2)
		floor_map.add_lane(pb, 2.2)
	floor_map.build_navigation()

	var plateau_mat := _make_stone("stone_flagstone", 1.10, 0.90, 0.24, Color(0.96, 0.91, 0.80))
	var road_mat := _make_stone("stone_pillar", 1.0, 0.86, 0.30, Color(0.76, 0.77, 0.74))
	var curb_mat := _make_stone("stone_pillar", 1.15, 0.92, 0.30, Color(0.84, 0.80, 0.72))
	var steppe_mat := StandardMaterial3D.new()
	steppe_mat.albedo_color = Color(0.37, 0.40, 0.28)
	steppe_mat.roughness = 0.96
	steppe_mat.metallic = 0.0
	steppe_mat.normal_enabled = true
	steppe_mat.normal_texture = load("res://assets/textures/stone_pillar_normal.png")
	steppe_mat.normal_scale = 0.22
	steppe_mat.uv1_triplanar = true
	steppe_mat.uv1_world_triplanar = true
	steppe_mat.uv1_scale = Vector3.ONE * 0.18

	# Continuous Pale Shelf ground plane stretching seamlessly to the horizon (no floating dungeon void!)
	var outer_ground := MeshInstance3D.new()
	var ogm := PlaneMesh.new()
	ogm.size = Vector2(260.0, 260.0)
	outer_ground.mesh = ogm
	outer_ground.material_override = steppe_mat
	outer_ground.position = Vector3(0.0, -0.06, -4.0)
	floor_map.add_child(outer_ground)

	# Build tiled walkable slabs + perimeter safety rails for each zone
	for zi in range(zone_rects.size()):
		var zr: Rect2 = zone_rects[zi]
		_build_tiled_slab(floor_map, zr, plateau_mat)
		_build_zone_rails(floor_map, zr, links, zi, curb_mat)

	# Build connecting stone road causeways + cliff bridge spans
	for lnk in links:
		var c: Vector3 = lnk["center"]
		var sz: Vector2 = lnk["size"]
		var r := Rect2(c.x - sz.x * 0.5, c.z - sz.y * 0.5, sz.x, sz.y)
		_build_tiled_slab(floor_map, r, road_mat)
		var along_x: bool = bool(lnk["along_x"])
		for sgn in [-1.0, 1.0]:
			if along_x:
				_add_collider(floor_map, Vector3(c.x, 1.5, c.z + sgn * (sz.y * 0.5 + 0.25)), Vector3(sz.x, 3.0, 0.5), StratumFloor.LAYER_RAIL)
			else:
				_add_collider(floor_map, Vector3(c.x + sgn * (sz.x * 0.5 + 0.25), 1.5, c.z), Vector3(0.5, 3.0, sz.y), StratumFloor.LAYER_RAIL)

	var ow_kit := (load(OW_KIT) as PackedScene).instantiate()
	var s1_kit := (load(S1_KIT) as PackedScene).instantiate()
	var npc_kit := (load(NPC_KIT) as PackedScene).instantiate()

	# --- Zone 0: South Gate Trailhead (Return to Chalkhead Settlement) ---
	var town_gate_pos := Vector3(0.0, 0.0, 24.4)
	_place_kit(floor_map, ow_kit, "TownGateArch", town_gate_pos, 180.0)
	_add_light(floor_map, Vector3(0.0, 3.2, 23.0), Color(1.0, 0.74, 0.36), 3.0, 11.0)
	var to_town := CampStation3D.new()
	to_town.position = Vector3(0.0, 0.0, 23.2)
	to_town.setup("to_town", "Chalkhead Settlement", "RETURN TO TOWN", Color(0.96, 0.86, 0.58), 3.4, 3.4)
	floor_map.add_child(to_town)
	floor_map.extra_interactables.append(to_town)

	# Trail cairns guiding the player's eye north along the road!
	for cpos in [Vector3(-3.2, 0.0, 17.5), Vector3(3.4, 0.0, 8.5), Vector3(-3.4, 0.0, -7.5), Vector3(13.5, 0.0, 4.5), Vector3(-11.5, 0.0, -16.5)]:
		_place_kit(floor_map, ow_kit, "TrailCairn", cpos, cpos.x * 19.0)
		_add_post(floor_map, cpos, 0.65)
		_add_light(floor_map, cpos + Vector3(0.0, 2.1, 0.0), Color(1.0, 0.68, 0.28), 2.2, 8.0)

	# --- Zone 1: Dry Aqueduct Crossing (iconic monumental surface arches & glowing fissures!) ---
	_place_kit(floor_map, ow_kit, "DryAqueductSpan", Vector3(-6.2, 0.0, 3.0), 0.0)
	_place_kit(floor_map, ow_kit, "DryAqueductSpan", Vector3(6.2, 0.0, 3.0), 0.0)
	for ap in [Vector3(-9.4, 0.0, 3.0), Vector3(-3.0, 0.0, 3.0), Vector3(3.0, 0.0, 3.0), Vector3(9.4, 0.0, 3.0)]:
		_add_post(floor_map, ap, 0.85)
	_place_kit(floor_map, ow_kit, "SubsidenceCrack", Vector3(-6.5, 0.0, 7.2), 18.0)
	_place_kit(floor_map, ow_kit, "SubsidenceCrack", Vector3(5.8, 0.0, -1.2), -24.0)
	_add_light(floor_map, Vector3(5.8, 0.8, -1.2), Color(0.26, 0.88, 1.0), 2.0, 6.5)

	# --- Zone 2: East Subsidence Overlook (Shrine, Chest & Collapsed Cistern Side Ruin) ---
	_place_kit(floor_map, ow_kit, "SubsidenceCrack", Vector3(22.0, 0.0, 4.2), 32.0)
	_place_kit(floor_map, ow_kit, "RuinEntrancePortal", Vector3(26.0, 0.0, -5.2), 0.0)
	_add_post(floor_map, Vector3(23.6, 0.0, -5.2), 0.9)
	_add_post(floor_map, Vector3(28.4, 0.0, -5.2), 0.9)
	_add_light(floor_map, Vector3(26.0, 2.6, -4.0), Color(0.28, 0.90, 1.0), 3.0, 10.0)
	var side_ruin := CampStation3D.new()
	side_ruin.position = Vector3(26.0, 0.0, -3.5)
	side_ruin.setup("ruin_cistern", "Collapsed Cistern · Ruin", "SCOUT RUIN (FLOOR 1)", Color(0.45, 0.92, 1.0), 3.4, 3.4)
	floor_map.add_child(side_ruin)
	floor_map.extra_interactables.append(side_ruin)

	var chest := TreasureChest3D.new()
	chest.position = Vector3(30.2, 0.0, 4.4)
	chest.interact_point = chest.position
	chest.rotation_degrees.y = -45.0
	floor_map.add_child(chest)
	floor_map.extra_interactables.append(chest)
	_add_post(floor_map, chest.position, 0.8)

	# --- Zone 3: West Broken Ridge (Crags, Shrine & Overgrown Ruins) ---
	var shrine := Shrine3D.new()
	shrine.shrine_type = "resonant"
	shrine.position = Vector3(-22.5, 0.0, -9.5)
	shrine.interact_point = shrine.position
	floor_map.add_child(shrine)
	floor_map.extra_interactables.append(shrine)
	_add_post(floor_map, shrine.position, 0.95)
	_place_kit(floor_map, ow_kit, "DryAqueductSpan", Vector3(-21.5, 0.0, -14.5), 25.0)
	_place_kit(floor_map, ow_kit, "SubsidenceCrack", Vector3(-20.0, 0.0, -4.5), -18.0)

	# --- Zone 4: Chalk Foundations Ruin Approach (Main Stratum I Delve Entrance!) ---
	var ruin_pos := Vector3(0.0, 0.0, -31.8)
	_place_kit(floor_map, ow_kit, "RuinEntrancePortal", ruin_pos, 0.0)
	_add_post(floor_map, ruin_pos + Vector3(-2.35, 0.0, 0.0), 0.9)
	_add_post(floor_map, ruin_pos + Vector3(2.35, 0.0, 0.0), 0.9)
	_add_light(floor_map, ruin_pos + Vector3(0.0, 2.8, 1.6), Color(0.32, 0.92, 1.0), 3.6, 12.0)
	for sgn in [-4.0, 4.0]:
		_place_kit(floor_map, s1_kit, "AncientBrazier", Vector3(sgn, 0.0, -29.8), 0.0)
		_add_light(floor_map, Vector3(sgn, 1.6, -29.8), Color(1.0, 0.62, 0.24), 2.6, 8.0)
	var main_ruin := CampStation3D.new()
	main_ruin.position = Vector3(0.0, 0.0, -29.6)
	var unlocked := GameState.delve.is_scouted("chalk_foundations") or not GameState.attuned_floors.is_empty()
	var main_prompt := "ENTER DELVE CAMP / STRATUM I" if unlocked else "SCOUT CHALK FOUNDATIONS (FLOOR 1)"
	main_ruin.setup("ruin_chalk_foundations", "Stratum I · Chalk Foundations", main_prompt, Color(0.42, 0.94, 1.0), 3.6, 3.6)
	floor_map.add_child(main_ruin)
	floor_map.extra_interactables.append(main_ruin)

	# Natural wilderness dressing: organic turf/soil patches, stratified mesa rock formations,
	# natural stone arches, ancient gnarled trees, wildflowers, agaves, steppe grasses, obelisks,
	# ruined supply wagons, and rare breakable expedition crates!
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "overworld_pale_shelf"])

	# 1. Layered organic meadow turf & sun-baked ochre earth ground patches across all 5 zones!
	var turf_spots: Array[Array] = [
		[Vector3(-5.8, 0.01, 18.2), 15.0, 1.05, true],
		[Vector3(5.6, 0.01, 17.5), 110.0, 1.15, false],
		[Vector3(-8.5, 0.01, 6.2), 35.0, 1.35, true],
		[Vector3(7.4, 0.01, 7.6), -25.0, 1.25, false],
		[Vector3(-4.2, 0.01, -1.5), 75.0, 1.10, false],
		[Vector3(9.2, 0.01, -1.8), 145.0, 1.30, true],
		[Vector3(21.5, 0.01, 5.2), 20.0, 1.45, true],
		[Vector3(29.0, 0.01, 1.0), 88.0, 1.30, false],
		[Vector3(21.0, 0.01, -3.5), -40.0, 1.25, true],
		[Vector3(-24.0, 0.01, -12.5), 55.0, 1.45, true],
		[Vector3(-18.5, 0.01, -3.5), 130.0, 1.25, false],
		[Vector3(-6.8, 0.01, -24.5), 25.0, 1.30, true],
		[Vector3(6.8, 0.01, -24.0), -65.0, 1.35, false],
	]
	for ts in turf_spots:
		var pname := "OverworldMossPatch" if bool(ts[3]) else "OverworldEarthPatch"
		var sc: float = float(ts[2])
		_place_kit_scaled(floor_map, ow_kit, pname, ts[0] as Vector3, float(ts[1]), Vector3(sc, 1.0, sc))

	# 2. Iconic Geological Rock Formations: Layered Mesa Spires, Natural Stone Arches & Mossy Boulders!
	_place_kit_scaled(floor_map, ow_kit, "NaturalStoneArch", Vector3(0.0, 0.0, -11.0), 0.0, Vector3(1.05, 1.05, 1.05))
	_place_kit_scaled(floor_map, ow_kit, "NaturalStoneArch", Vector3(14.5, 0.0, 2.0), 90.0, Vector3(0.92, 0.95, 0.92))

	var mesa_spots: Array[Array] = [
		[Vector3(-8.2, 0.0, 22.0), 22.0, 0.95],
		[Vector3(8.0, 0.0, 21.2), -45.0, 0.90],
		[Vector3(-11.4, 0.0, 8.8), 65.0, 1.15],
		[Vector3(11.6, 0.0, -2.8), -30.0, 1.10],
		[Vector3(19.2, 0.0, 7.6), 115.0, 1.15],
		[Vector3(32.5, 0.0, 6.4), -18.0, 1.20],
		[Vector3(-27.2, 0.0, -16.0), 42.0, 1.25],
		[Vector3(-26.8, 0.0, -2.0), 150.0, 1.10],
		[Vector3(-9.6, 0.0, -29.2), -55.0, 1.15],
		[Vector3(9.8, 0.0, -28.0), 38.0, 1.15],
	]
	for ms in mesa_spots:
		var msc: float = float(ms[2])
		var mpos: Vector3 = ms[0]
		_place_kit_scaled(floor_map, ow_kit, "LayeredMesaRock", mpos, float(ms[1]), Vector3(msc, msc, msc))
		_add_post(floor_map, mpos, 1.65 * msc)

	var boulder_spots: Array[Vector3] = [
		Vector3(-6.2, 0.0, 15.2), Vector3(6.6, 0.0, 16.0), Vector3(-9.8, 0.0, -2.5),
		Vector3(9.2, 0.0, 8.8), Vector3(17.8, 0.0, -5.2), Vector3(31.5, 0.0, -2.5),
		Vector3(-16.5, 0.0, -15.6), Vector3(-16.8, 0.0, -7.2), Vector3(-7.6, 0.0, -20.2),
		Vector3(7.8, 0.0, -20.6),
	]
	for bp in boulder_spots:
		var bsc := rng.randf_range(0.82, 1.25)
		_place_kit_scaled(floor_map, ow_kit, "MossyBoulderCluster", bp, rng.randf_range(0.0, 360.0), Vector3(bsc, bsc, bsc))
		_add_post(floor_map, bp, 1.05 * bsc)

	# 3. Ancient Gnarled Plateau Trees & Windswept Scrub Cypresses!
	var gnarled_spots: Array[Vector3] = [
		Vector3(-7.2, 0.0, 16.8), Vector3(8.4, 0.0, 7.2), Vector3(23.2, 0.0, 6.8),
		Vector3(-23.5, 0.0, -14.2), Vector3(-8.4, 0.0, -22.5), Vector3(8.5, 0.0, -22.2),
	]
	for gp in gnarled_spots:
		var gsc := rng.randf_range(0.88, 1.18)
		_place_kit_scaled(floor_map, ow_kit, "AncientGnarledTree", gp, rng.randf_range(0.0, 360.0), Vector3(gsc, gsc, gsc))
		_add_post(floor_map, gp, 0.80)

	var cypress_spots: Array[Vector3] = [
		Vector3(7.0, 0.0, 14.8), Vector3(-10.8, 0.0, 2.2), Vector3(18.2, 0.0, -4.4),
		Vector3(31.8, 0.0, 1.8), Vector3(-17.8, 0.0, -13.2), Vector3(-25.8, 0.0, -8.5),
		Vector3(6.6, 0.0, -31.0), Vector3(-6.8, 0.0, -30.5),
	]
	for tp in cypress_spots:
		var tsc := rng.randf_range(0.85, 1.22)
		_place_kit_scaled(floor_map, ow_kit, "ScrubCypress", tp, tp.z * 37.0, Vector3(tsc, tsc, tsc))
		_add_post(floor_map, tp, 0.62)

	# 4. Storytelling Surface Goodies: Ruined Watchtower, Way-Shrines, Aqueduct Waterfalls,
	#    Weathered Obelisks, Abandoned Guild Supply Wagons, Wind Pollen & Breakable Crates!
	var wt_pos := Vector3(-15.2, -0.02, -23.2)
	_place_kit_scaled(floor_map, ow_kit, "OverworldMossPatch", wt_pos + Vector3(0.0, 0.01, 0.0), 18.0, Vector3(2.2, 1.0, 2.2))
	_place_kit_scaled(floor_map, npc_kit, "RuinedWatchtower", wt_pos, 26.0, Vector3(1.08, 1.08, 1.08))
	_add_post(floor_map, wt_pos, 2.55)
	_add_light(floor_map, wt_pos + Vector3(0.0, 8.2, 0.0), Color(1.0, 0.68, 0.24), 4.2, 16.0)

	# Seam-blending rocky outcrops, turf mounds, gnarled trees & scrub along the outer steppe
	# pockets between Zones 0–4 so the plateau blends organically into the Pale Shelf wilderness!
	for seam_p in [
		[Vector3(-9.0, -0.03, -9.8), "OverworldMossPatch", 2.3, 18.0],
		[Vector3(-10.5, -0.03, -12.5), "LayeredMesaRock", 1.35, 35.0],
		[Vector3(-7.2, -0.03, -13.6), "MossyBoulderCluster", 1.25, 110.0],
		[Vector3(-11.2, -0.03, -8.2), "AncientGnarledTree", 1.18, 42.0],
		[Vector3(-8.5, -0.03, -15.2), "ScrubCypress", 1.20, 74.0],
		[Vector3(-6.2, -0.03, -9.4), "FloweringScrubBush", 1.25, 25.0],
		[Vector3(-12.8, -0.03, -11.0), "FloweringScrubBush", 1.15, 160.0],
		[Vector3(8.5, -0.03, -10.5), "OverworldEarthPatch", 2.2, -30.0],
		[Vector3(9.4, -0.03, -12.8), "LayeredMesaRock", 1.45, -22.0],
		[Vector3(7.0, -0.03, -8.8), "MossyBoulderCluster", 1.20, 68.0],
		[Vector3(11.4, -0.03, -9.6), "AncientGnarledTree", 1.25, -45.0],
		[Vector3(8.8, -0.03, -16.5), "ScrubCypress", 1.25, 12.0],
		[Vector3(12.2, -0.03, -14.2), "FloweringScrubBush", 1.20, 88.0],
		[Vector3(-12.5, -0.03, 9.8), "OverworldMossPatch", 2.0, 44.0],
		[Vector3(-13.8, -0.03, 12.5), "MossyBoulderCluster", 1.35, 15.0],
		[Vector3(-11.8, -0.03, 15.8), "AncientGnarledTree", 1.15, 92.0],
		[Vector3(12.5, -0.03, 11.2), "OverworldMossPatch", 2.1, -18.0],
		[Vector3(13.8, -0.03, 13.8), "LayeredMesaRock", 1.30, 52.0],
		[Vector3(11.6, -0.03, 16.5), "ScrubCypress", 1.22, -60.0],
		[Vector3(-19.2, -0.03, -21.8), "MossyBoulderCluster", 1.35, 32.0],
		[Vector3(-16.5, -0.03, -26.8), "AncientGnarledTree", 1.28, 125.0],
		[Vector3(-13.2, -0.03, -26.2), "FloweringScrubBush", 1.15, 18.0],
	]:
		var sp_sc: float = float(seam_p[2])
		var sp_name := String(seam_p[1])
		var sp_scale := Vector3(sp_sc, 1.0, sp_sc) if sp_name.ends_with("Patch") else Vector3(sp_sc, sp_sc, sp_sc)
		_place_kit_scaled(floor_map, ow_kit, sp_name, seam_p[0] as Vector3, float(seam_p[3]), sp_scale)

	# Roadside Way-Shrine Alcoves & Village Signpost at the Dry Aqueduct Crossroads
	_place_kit(floor_map, npc_kit, "WayShrineAlcove", Vector3(9.4, 0.0, 17.5), -32.0)
	_add_post(floor_map, Vector3(9.4, 0.0, 17.5), 1.1)
	_add_light(floor_map, Vector3(9.0, 1.4, 17.2), Color(1.0, 0.72, 0.30), 2.2, 7.5)
	_place_kit(floor_map, npc_kit, "VillageSignpost", Vector3(-4.2, 0.0, 14.8), 18.0)
	_add_post(floor_map, Vector3(-4.2, 0.0, 14.8), 0.45)

	# Cascading mineral spring water falling off the ancient Dry Aqueduct into shimmering pools!
	for w_pos in [Vector3(-6.2, 0.0, 2.2), Vector3(6.4, 0.0, 2.2)]:
		var fall := RuinWater.create_wall_leak(3.8, 0.0)
		fall.position = w_pos + Vector3(0.0, 0.0, -0.4)
		floor_map.add_child(fall)
		var pool := RuinWater.create_puddle(3.6, 2.8)
		pool.position = w_pos + Vector3(0.0, 0.01, 1.4)
		floor_map.add_child(pool)
		_add_light(floor_map, w_pos + Vector3(0.0, 1.2, 0.6), Color(0.32, 0.88, 1.0), 1.8, 6.5)

	# Sunlit drifting plateau pollen motes across the open shelf
	var ow_pollen := WorldParticles.create_surface_pollen()
	ow_pollen.position = Vector3(0.0, 2.4, 0.0)
	floor_map.add_child(ow_pollen)

	for opos in [Vector3(-4.8, 0.0, 11.2), Vector3(18.2, 0.0, 1.8), Vector3(-19.5, 0.0, -16.8)]:
		_place_kit(floor_map, ow_kit, "WeatheredObelisk", opos, opos.x * 19.0)
		_add_post(floor_map, opos, 0.85)
	for wpos in [Vector3(5.6, 0.0, 18.8), Vector3(-21.2, 0.0, -3.2)]:
		_place_kit(floor_map, ow_kit, "RuinedSupplyWagon", wpos, wpos.z * 23.0)
		_add_post(floor_map, wpos, 1.35)
	for crate_pos in [Vector3(4.2, 0.0, 17.5), Vector3(28.5, 0.0, 3.2), Vector3(-20.2, 0.0, -12.0), Vector3(5.2, 0.0, -25.2)]:
		var is_barrel := rng.randf() < 0.45
		var src := s1_kit.find_child("BreakableBarrel" if is_barrel else "BreakableCrate", true, false) as Node3D
		if src != null:
			var vis := src.duplicate() as Node3D
			vis.rotation_degrees.y = rng.randf_range(0.0, 360.0)
			var brk := BreakableProp3D.new()
			brk.position = crate_pos
			brk.setup(vis, "barrel" if is_barrel else "crate")
			floor_map.add_child(brk)
			floor_map.add_prop(crate_pos, 0.52)

	# 5. Rich Organic Surface Flora Scatter: Wild Grass Tufts, Flowering Scrub Bushes, Agaves & Ferns!
	for zi in range(zone_rects.size()):
		var zr: Rect2 = zone_rects[zi]
		var inner := zr.grow(-1.2)
		# Scatter ~16 flora clusters per zone, clustering naturally near edges, trees, and rocks!
		for fi in range(18):
			var fx := rng.randf_range(inner.position.x, inner.end.x)
			var fz := rng.randf_range(inner.position.y, inner.end.y)
			# Keep central road corridors inviting and clear
			if absf(fx) < 2.4 and fz > -28.0 and fz < 22.0 and rng.randf() < 0.72:
				continue
			var fpos := Vector3(fx, 0.0, fz)
			var r_pick := rng.randf()
			var yaw := rng.randf_range(0.0, 360.0)
			if r_pick < 0.42:
				var sc := rng.randf_range(0.75, 1.35)
				_place_kit_scaled(floor_map, ow_kit, "WildGrassTuft", fpos, yaw, Vector3(sc, sc, sc))
			elif r_pick < 0.66:
				var sc := rng.randf_range(0.70, 1.15)
				_place_kit_scaled(floor_map, ow_kit, "FloweringScrubBush", fpos, yaw, Vector3(sc, sc, sc))
			elif r_pick < 0.84:
				var sc := rng.randf_range(0.75, 1.25)
				_place_kit_scaled(floor_map, ow_kit, "PlateauAgave", fpos, yaw, Vector3(sc, sc, sc))
			else:
				var sc := rng.randf_range(0.85, 1.35)
				_place_kit_scaled(floor_map, s1_kit, "MossyFernClump", fpos, yaw, Vector3(sc, sc, sc))

	# Distant dramatic ruins & towering rock formations grounded on the surrounding Pale Shelf steppe
	_place_kit_scaled(floor_map, s1_kit, "DistantRuinedTower", Vector3(-24.0, -0.06, -38.0), 30.0, Vector3(1.5, 1.6, 1.5))
	_place_kit_scaled(floor_map, ow_kit, "DryAqueductSpan", Vector3(22.0, -0.06, -30.0), -20.0, Vector3(1.4, 1.4, 1.4))
	_place_kit_scaled(floor_map, ow_kit, "LayeredMesaRock", Vector3(16.0, -0.06, -36.0), 70.0, Vector3(2.2, 2.4, 2.2))
	_place_kit_scaled(floor_map, ow_kit, "LayeredMesaRock", Vector3(-36.0, -0.06, -24.0), -35.0, Vector3(2.0, 2.2, 2.0))
	_place_kit_scaled(floor_map, s1_kit, "OuterCastleWallSpan", Vector3(-38.0, -0.06, -6.0), 75.0, Vector3(1.3, 1.3, 1.3))
	for out_p in [
		[Vector3(-22.0, -0.04, 16.0), "LayeredMesaRock", 1.8],
		[Vector3(24.0, -0.04, 18.0), "LayeredMesaRock", 1.7],
		[Vector3(-38.0, -0.04, 8.0), "AncientGnarledTree", 1.4],
		[Vector3(42.0, -0.04, 2.0), "LayeredMesaRock", 2.0],
		[Vector3(38.0, -0.04, -16.0), "AncientGnarledTree", 1.35],
		[Vector3(-26.0, -0.04, -30.0), "ScrubCypress", 1.5],
		[Vector3(18.0, -0.04, 24.0), "ScrubCypress", 1.4],
		[Vector3(-18.0, -0.04, 28.0), "MossyBoulderCluster", 1.6],
	]:
		var sc: float = float(out_p[2])
		_place_kit_scaled(floor_map, ow_kit, String(out_p[1]), out_p[0] as Vector3, (out_p[0] as Vector3).x * 13.0, Vector3(sc, sc, sc))

	# Populate surface roaming monster packs with Blood-Moor pacing:
	#   - Zone 0 (Town Gate) & southern Dry Aqueducts stay peaceful so stepping out of Town feels open!
	#   - 1 light 2-mob introductory scout pair north of the aqueducts
	#   - Moderate skirmishes out on the East Overlook & West Ridge
	#   - Guard pack protecting the North Stratum I Ruin Entrance
	var packs: Array[Dictionary] = [
		{"pos": Vector3(2.5, 0.0, -2.0), "kinds": ["husk", "stalker"], "elite": false},
		{"pos": Vector3(24.5, 0.0, 0.8), "kinds": ["husk", "spitter", "arbalest"], "elite": true},
		{"pos": Vector3(-22.5, 0.0, -9.5), "kinds": ["stalker", "acolyte"], "elite": false},
		{"pos": Vector3(0.0, 0.0, -25.5), "kinds": ["dredger", "acolyte", "arbalest"], "elite": true},
	]
	for pk in packs:
		var center: Vector3 = pk["pos"]
		var kinds: Array = pk["kinds"]
		var want_elite: bool = bool(pk.get("elite", false))
		for i in range(kinds.size()):
			var ang := TAU * float(i) / float(maxi(1, kinds.size())) + rng.randf_range(-0.3, 0.3)
			var off := Vector3(cos(ang) * 2.1, 0.0, sin(ang) * 2.1)
			var e := _spawn_surface_enemy(floor_map, String(kinds[i]), center + off, want_elite and i == 0, rng)
			if e != null:
				floor_map.enemies.append(e)

	ow_kit.free()
	s1_kit.free()
	npc_kit.free()
	return floor_map


static func _spawn_surface_enemy(floor_map: StratumFloor, kind: String, pos: Vector3, make_elite: bool = false, rng: RandomNumberGenerator = null) -> Node3D:
	var enemy: Node3D
	var count := floor_map.enemies.size()
	match kind:
		"husk":
			enemy = CalcifiedHusk3D.new()
			enemy.name = "SurfaceHusk_%d" % count
		"stalker":
			var st := ChalkStalker3D.new()
			st.flank_side = 1.0 if count % 2 == 0 else -1.0
			enemy = st
			enemy.name = "SurfaceStalker_%d" % count
		"spitter":
			enemy = QuartzSpitter3D.new()
			enemy.name = "SurfaceSpitter_%d" % count
		"dredger":
			enemy = VerdigrisDredger3D.new()
			enemy.name = "SurfaceDredger_%d" % count
		"acolyte":
			enemy = ChalkAcolyte3D.new()
			enemy.name = "SurfaceAcolyte_%d" % count
		"colossus":
			enemy = ShaleColossus3D.new()
			enemy.name = "SurfaceColossus_%d" % count
		"arbalest":
			enemy = MarrowArbalest3D.new()
			enemy.name = "SurfaceArbalest_%d" % count
		_:
			return null
	enemy.position = pos + Vector3(0.0, 0.08, 0.0)
	enemy.set("target_player", floor_map.player)
	enemy.set("floor_map", floor_map)
	enemy.set("hp_mult", 0.92)
	enemy.set("damage_mult", 1.25)
	if make_elite:
		var erng := rng if rng != null else RandomNumberGenerator.new()
		EliteModifiers.promote(enemy, erng)
	floor_map.add_child(enemy)
	return enemy


static func _build_tiled_slab(floor_map: StratumFloor, rect: Rect2, mat: StandardMaterial3D) -> void:
	var c := rect.get_center()
	_add_collider(floor_map, Vector3(c.x, -1.5, c.y), Vector3(rect.size.x, 3.0, rect.size.y), StratumFloor.LAYER_SOLID)
	var nx := maxi(1, ceili(rect.size.x / TILE))
	var nz := maxi(1, ceili(rect.size.y / TILE))
	var w := rect.size.x / float(nx)
	var h := rect.size.y / float(nz)
	for ix in range(nx):
		for iz in range(nz):
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(w, 3.0, h)
			mi.mesh = bm
			mi.material_override = mat
			mi.position = Vector3(rect.position.x + w * (ix + 0.5), -1.5, rect.position.y + h * (iz + 0.5))
			floor_map.add_child(mi)


static func _build_zone_rails(floor_map: StratumFloor, rect: Rect2, links: Array[Dictionary], zi: int, curb_mat: StandardMaterial3D) -> void:
	# Build cliffside rails on all 4 sides, leaving clean openings where road links connect!
	var sides: Array[Dictionary] = [
		{"along_x": true, "from": rect.position.x, "to": rect.end.x, "edge": rect.position.y, "out": -1.0},
		{"along_x": true, "from": rect.position.x, "to": rect.end.x, "edge": rect.end.y, "out": 1.0},
		{"along_x": false, "from": rect.position.y, "to": rect.end.y, "edge": rect.position.x, "out": -1.0},
		{"along_x": false, "from": rect.position.y, "to": rect.end.y, "edge": rect.end.x, "out": 1.0},
	]
	for sd in sides:
		var along_x: bool = bool(sd["along_x"])
		var edge: float = float(sd["edge"])
		var spans: Array[Vector2] = [Vector2(float(sd["from"]), float(sd["to"]))]
		for lnk in links:
			if int(lnk["a"]) != zi and int(lnk["b"]) != zi:
				continue
			var lc: Vector3 = lnk["center"]
			var lsz: Vector2 = lnk["size"]
			var l_min := (lc.z - lsz.y * 0.5) if along_x else (lc.x - lsz.x * 0.5)
			var l_max := (lc.z + lsz.y * 0.5) if along_x else (lc.x + lsz.x * 0.5)
			if edge >= l_min - 0.8 and edge <= l_max + 0.8:
				var cut_min := (lc.x - lsz.x * 0.5) if along_x else (lc.z - lsz.y * 0.5)
				var cut_max := (lc.x + lsz.x * 0.5) if along_x else (lc.z + lsz.y * 0.5)
				var next_spans: Array[Vector2] = []
				for sp in spans:
					if cut_max <= sp.x or cut_min >= sp.y:
						next_spans.append(sp)
					else:
						if cut_min > sp.x + 0.3:
							next_spans.append(Vector2(sp.x, cut_min))
						if cut_max < sp.y - 0.3:
							next_spans.append(Vector2(cut_max, sp.y))
				spans = next_spans
		for sp in spans:
			var slen := sp.y - sp.x
			if slen < 0.35:
				continue
			var mid := (sp.x + sp.y) * 0.5
			var pos := Vector3(mid, 1.5, edge) if along_x else Vector3(edge, 1.5, mid)
			var sz := Vector3(slen, 3.0, 0.55) if along_x else Vector3(0.55, 3.0, slen)
			_add_collider(floor_map, pos, sz, StratumFloor.LAYER_RAIL)
			# Subtle low rocky cliff lip so chasm edges read clearly
			var lip := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(slen, 0.44, 0.65) if along_x else Vector3(0.65, 0.44, slen)
			lip.mesh = bm
			lip.material_override = curb_mat
			lip.position = Vector3(mid, 0.14, edge + float(sd["out"]) * 0.22) if along_x else Vector3(edge + float(sd["out"]) * 0.22, 0.14, mid)
			floor_map.add_child(lip)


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


static func _add_collider(floor_map: StratumFloor, pos: Vector3, sz: Vector3, layer: int) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	col.shape = sh
	body.add_child(col)
	floor_map.add_child(body)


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

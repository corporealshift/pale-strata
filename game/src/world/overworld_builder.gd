class_name OverworldBuilder
extends RefCounted
## Builds The Pale Shelf Overworld (floor_number = -1): a sprawling ~168m x 160m
## semi-arid Colorado-meets-Greece highland wilderness with continuous sculpted
## natural terrain (zero indoor floor tiles!), winding dusty limestone footpaths,
## stratified ochre-and-chalk canyon cliffs, Mediterranean olive groves, slender
## dark cypresses, sagebrush & wild lavender, a broken aqueduct waterfall & creek
## gorge, a hilltop ruined watchtower, classical fluted columns, and 2 cliffside
## temple ruin entrances (Stratum I: Chalk Foundations & Collapsed Cistern).

const WILD_KIT := "res://assets/models/wilderness_kit.glb"
const OW_KIT := "res://assets/models/overworld_kit.glb"
const S1_KIT := "res://assets/models/stratum1_kit.glb"
const NPC_KIT := "res://assets/models/npc_kit.glb"
const TERRAIN_SHADER := "res://assets/shaders/terrain_splat.gdshader"
const STREAM_SHADER := "res://assets/shaders/mountain_stream.gdshader"

## 9 expansive interconnected wilderness clearings (X in [-78, +78], Z in [-82, +70])
const ZONES: Array[Dictionary] = [
	{"id": "trailhead",  "rect": Rect2(-18.0,  46.0, 36.0, 24.0), "name": "Chalkhead Trailhead"},
	{"id": "foothills",  "rect": Rect2(-26.0,  16.0, 50.0, 28.0), "name": "Sunlit Olive Foothills"},
	{"id": "aqueduct",   "rect": Rect2(-10.0, -14.0, 42.0, 28.0), "name": "Broken Aqueduct Gorge"},
	{"id": "west_canyon","rect": Rect2(-64.0, -12.0, 36.0, 30.0), "name": "West Cypress Canyon"},
	{"id": "watchtower", "rect": Rect2(-66.0, -46.0, 38.0, 32.0), "name": "Watchtower Bluff"},
	{"id": "east_olive", "rect": Rect2( 34.0, -14.0, 38.0, 34.0), "name": "East Olive Terraces"},
	{"id": "cistern",    "rect": Rect2( 32.0, -50.0, 40.0, 32.0), "name": "Collapsed Cistern Cove"},
	{"id": "crossroads", "rect": Rect2(-24.0, -52.0, 50.0, 30.0), "name": "Ancient Column Crossroads"},
	{"id": "ruin_north", "rect": Rect2(-26.0, -82.0, 52.0, 28.0), "name": "Chalk Foundations Cliff"},
]

## Wide natural valley passes linking the 9 regions (notice: NO straight line from Trailhead to North Ruin!
## A massive central canyon ridge forces exploration west via Watchtower Bluff or east via the Aqueduct Gorge!)
const PASSES: Array[Dictionary] = [
	{"a": 0, "b": 1, "center": Vector3(  0.0, 0.0,  45.0), "size": Vector2(12.0,  8.0), "along_x": false},
	{"a": 1, "b": 2, "center": Vector3(  8.0, 0.0,  15.0), "size": Vector2(14.0,  8.0), "along_x": false},
	{"a": 1, "b": 3, "center": Vector3(-27.0, 0.0,  16.0), "size": Vector2(10.0, 11.0), "along_x": true},
	{"a": 3, "b": 4, "center": Vector3(-48.0, 0.0, -13.0), "size": Vector2(12.0,  9.0), "along_x": false},
	{"a": 2, "b": 5, "center": Vector3( 33.0, 0.0,   4.0), "size": Vector2( 9.0, 12.0), "along_x": true},
	{"a": 5, "b": 6, "center": Vector3( 52.0, 0.0, -16.0), "size": Vector2(12.0,  9.0), "along_x": false},
	{"a": 2, "b": 7, "center": Vector3( 10.0, 0.0, -18.0), "size": Vector2(12.0, 12.0), "along_x": false},
	{"a": 4, "b": 7, "center": Vector3(-26.0, 0.0, -34.0), "size": Vector2(11.0, 12.0), "along_x": true},
	{"a": 6, "b": 7, "center": Vector3( 29.0, 0.0, -36.0), "size": Vector2(11.0, 12.0), "along_x": true},
	{"a": 7, "b": 8, "center": Vector3( -4.0, 0.0, -53.0), "size": Vector2(14.0,  9.0), "along_x": false},
]

## Winding organic footpaths (polylines painted cleanly into the terrain shader's dusty soil channel!)
const TRAIL_PATHS: Array[Array] = [
	# South Gate -> Foothills -> Aqueduct Gorge -> Column Crossroads -> Chalk Foundations Ruin
	[
		Vector2(0.0, 68.0), Vector2(1.5, 56.0), Vector2(-1.0, 44.0), Vector2(3.5, 32.0),
		Vector2(9.0, 21.0), Vector2(8.0, 8.0), Vector2(4.0, -2.0), Vector2(11.0, -14.0),
		Vector2(10.0, -26.0), Vector2(1.0, -37.0), Vector2(-4.0, -49.0), Vector2(-1.5, -62.0),
		Vector2(0.0, -75.0),
	],
	# Foothills Fork -> West Cypress Canyon -> Watchtower Bluff -> Column Crossroads
	[
		Vector2(2.0, 32.0), Vector2(-12.0, 26.0), Vector2(-26.0, 17.0), Vector2(-42.0, 8.0),
		Vector2(-49.0, -4.0), Vector2(-48.0, -18.0), Vector2(-44.0, -31.0), Vector2(-28.0, -34.0),
		Vector2(-12.0, -36.0), Vector2(1.0, -37.0),
	],
	# Aqueduct Gorge -> East Olive Terraces -> Collapsed Cistern Cove -> Column Crossroads
	[
		Vector2(9.0, 6.0), Vector2(24.0, 5.0), Vector2(40.0, 4.0), Vector2(53.0, -4.0),
		Vector2(52.0, -19.0), Vector2(50.0, -34.0), Vector2(52.0, -45.0),
	],
	[
		Vector2(50.0, -34.0), Vector2(34.0, -36.0), Vector2(16.0, -36.0), Vector2(1.0, -37.0),
	],
]

## Rocky mountain creek bed running cleanly out of the eastern cliff gorge beneath the Broken Aqueduct & arched footbridge!
const CREEK_PATH: Array[Vector2] = [
	Vector2(30.0, -17.0), Vector2(24.0, -12.0), Vector2(18.0, -6.0), Vector2(11.0, 0.0), Vector2(2.0, 4.0), Vector2(-10.0, 8.5), Vector2(-18.0, 11.5),
]
const BRIDGE_CENTER := Vector3(5.74, 0.0, 2.34)
const BRIDGE_YAW_DEG := 114.0


static func build(run_seed: int, player: Player3D) -> StratumFloor:
	var floor_map := StratumFloor.new()
	floor_map.name = "PaleShelfOverworld"
	floor_map.floor_number = -1
	floor_map.item_level = 1
	floor_map.player = player

	for zdef in ZONES:
		floor_map.rooms.append({"rect": zdef["rect"], "kind": {"id": "overworld", "zone": zdef["id"]}})
	floor_map.start_room = 0
	floor_map.anchor_room = 2
	floor_map.exit_room = 8

	for lnk in PASSES:
		var c: Vector3 = lnk["center"]
		var sz: Vector2 = lnk["size"]
		var along_x: bool = bool(lnk["along_x"])
		var ra_idx: int = int(lnk["a"])
		var rb_idx: int = int(lnk["b"])
		var ra: Rect2 = ZONES[ra_idx]["rect"]
		var rb: Rect2 = ZONES[rb_idx]["rect"]
		var pa := Vector3(clampf(c.x, ra.position.x + 2.0, ra.end.x - 2.0), 0.0, clampf(c.z, ra.position.y + 2.0, ra.end.y - 2.0))
		var pb := Vector3(clampf(c.x, rb.position.x + 2.0, rb.end.x - 2.0), 0.0, clampf(c.z, rb.position.y + 2.0, rb.end.y - 2.0))
		floor_map.bridges.append({
			"rect": Rect2(c.x - sz.x * 0.5, c.z - sz.y * 0.5, sz.x, sz.y),
			"center": c,
			"along_x": along_x,
			"ends": {ra_idx: pa, rb_idx: pb},
		})
		floor_map.add_lane(pa, 2.5)
		floor_map.add_lane(pb, 2.5)
	floor_map.build_navigation()

	# 1. CONTINUOUS SCULPTED NATURAL TERRAIN (230m x 230m multi-layer splat shader — ZERO floor tiles!)
	_build_sculpted_terrain(floor_map)

	# 2. Load 3D Wilderness & Architectural Kits
	var wild_kit := _try_load_kit(WILD_KIT)
	var ow_kit := _try_load_kit(OW_KIT)
	var s1_kit := _try_load_kit(S1_KIT)
	var npc_kit := _try_load_kit(NPC_KIT)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "pale_shelf_colorado_greece_v2"])

	# =========================================================================
	# LANDMARK 0: CHALKHEAD TRAILHEAD (South Gate Return to Town — Safe Zone)
	# =========================================================================
	var town_gate_pos := Vector3(0.0, 0.0, 66.5)
	_place_kit_scaled(floor_map, ow_kit, "TownGateArch", town_gate_pos, 180.0, Vector3(1.15, 1.15, 1.15))
	_add_light(floor_map, Vector3(0.0, 3.4, 64.5), Color(1.0, 0.78, 0.42), 2.8, 12.0)
	var to_town := CampStation3D.new()
	to_town.position = Vector3(0.0, 0.0, 64.6)
	to_town.setup("to_town", "Chalkhead Settlement", "RETURN TO TOWN", Color(0.98, 0.88, 0.60), 3.6, 3.6)
	floor_map.add_child(to_town)
	floor_map.extra_interactables.append(to_town)
	floor_map.add_lane(Vector3(0.0, 0.0, 60.0), 3.2)

	_place_kit(floor_map, npc_kit, "VillageSignpost", Vector3(-4.8, 0.0, 54.5), 24.0)
	_add_post(floor_map, Vector3(-4.8, 0.0, 54.5), 0.45)
	_place_kit(floor_map, npc_kit, "WayShrineAlcove", Vector3(8.5, 0.0, 56.0), -34.0)
	_add_post(floor_map, Vector3(8.5, 0.0, 56.0), 1.1)

	# Guiding roadside stone cairns at every major wilderness fork!
	for cpos in [
		Vector3(4.2, 0.0, 44.5), Vector3(-6.0, 0.0, 29.0), Vector3(13.5, 0.0, 15.0),
		Vector3(-25.5, 0.0, 12.5), Vector3(-42.5, 0.0, -12.5), Vector3(33.5, 0.0, 8.5),
		Vector3(46.5, 0.0, -16.5), Vector3(-10.5, 0.0, -35.5), Vector3(3.5, 0.0, -52.5),
	]:
		_place_kit(floor_map, ow_kit, "TrailCairn", cpos, cpos.x * 17.0)
		_add_post(floor_map, cpos, 0.60)
		_add_light(floor_map, cpos + Vector3(0.0, 2.0, 0.0), Color(1.0, 0.72, 0.34), 1.6, 7.5)

	# =========================================================================
	# LANDMARK 1: SUNLIT OLIVE FOOTHILLS (Supply Wagon & First Fork)
	# =========================================================================
	_place_kit(floor_map, ow_kit, "RuinedSupplyWagon", Vector3(11.5, 0.0, 36.5), -28.0)
	_add_post(floor_map, Vector3(11.5, 0.0, 36.5), 1.35)
	_place_kit(floor_map, wild_kit, "FlutedColumnFallen", Vector3(-13.5, 0.0, 25.0), 42.0)
	_add_post(floor_map, Vector3(-13.5, 0.0, 25.0), 1.0)

	# =========================================================================
	# LANDMARK 2: BROKEN AQUEDUCT, FLOWING MOUNTAIN STREAM & ARCHED FOOTBRIDGE
	# =========================================================================
	_place_kit_scaled(floor_map, ow_kit, "DryAqueductSpan", Vector3(15.5, 0.0, -6.5), -26.0, Vector3(1.22, 1.25, 1.22))
	_place_kit_scaled(floor_map, ow_kit, "DryAqueductSpan", Vector3(26.5, 0.0, -11.5), -26.0, Vector3(1.18, 1.22, 1.18))
	for ap in [Vector3(12.0, 0.0, -5.0), Vector3(19.0, 0.0, -8.2), Vector3(23.5, 0.0, -10.2), Vector3(29.5, 0.0, -13.0)]:
		_add_post(floor_map, ap, 0.90)

	# Sparkling mineral waterfall pouring from the broken aqueduct arch straight into the carved stream!
	var wf := RuinWater.create_wall_leak(5.6, -26.0)
	wf.position = Vector3(20.8, -0.32, -8.2)
	wf.scale = Vector3(1.85, 1.08, 1.65)
	floor_map.add_child(wf)
	_add_light(floor_map, Vector3(20.8, 1.6, -7.2), Color(0.45, 0.92, 1.0), 2.2, 9.5)

	# Continuous flowing sunlit mountain stream mesh recessed cleanly inside the carved streambed!
	_build_mountain_stream(floor_map, wild_kit, rng)

	# Gracefully arched weathered Greek stone footbridge spanning PERPENDICULAR across the stream,
	# aligned dead-on with the footpath, with real walkable sloped deck collision (zero clipping!)
	_build_arched_bridge(floor_map, wild_kit)

	var gorge_shrine := Shrine3D.new()
	gorge_shrine.shrine_type = "mending"
	gorge_shrine.position = Vector3(24.5, 0.0, 4.5)
	gorge_shrine.interact_point = gorge_shrine.position
	floor_map.add_child(gorge_shrine)
	floor_map.shrines.append(gorge_shrine)
	floor_map.extra_interactables.append(gorge_shrine)
	_add_post(floor_map, gorge_shrine.position, 0.95)

	# =========================================================================
	# LANDMARK 3 & 4: WEST CYPRESS CANYON & WATCHTOWER BLUFF
	# =========================================================================
	var wt_pos := Vector3(-55.5, 0.0, -35.5)
	_place_kit_scaled(floor_map, wild_kit, "HillWatchtower", wt_pos, 26.0, Vector3(1.18, 1.18, 1.18))
	_add_post(floor_map, wt_pos, 2.75)
	_add_light(floor_map, wt_pos + Vector3(0.0, 8.6, 0.0), Color(1.0, 0.72, 0.30), 3.6, 16.0)
	_place_kit(floor_map, s1_kit, "CampfirePit", wt_pos + Vector3(5.6, 0.0, 4.2), 18.0)
	_add_post(floor_map, wt_pos + Vector3(5.6, 0.0, 4.2), 0.95)
	_add_light(floor_map, wt_pos + Vector3(5.6, 1.4, 4.2), Color(1.0, 0.62, 0.24), 2.4, 9.5)
	_place_kit(floor_map, ow_kit, "WeatheredObelisk", Vector3(-39.5, 0.0, -24.5), 14.0)
	_add_post(floor_map, Vector3(-39.5, 0.0, -24.5), 0.85)

	var west_chest := TreasureChest3D.new()
	west_chest.position = Vector3(-58.0, 0.0, -22.5)
	west_chest.interact_point = west_chest.position
	west_chest.rotation_degrees.y = 40.0
	floor_map.add_child(west_chest)
	floor_map.chests.append(west_chest)
	floor_map.extra_interactables.append(west_chest)
	_add_post(floor_map, west_chest.position, 0.85)

	# =========================================================================
	# LANDMARK 5 & 6: EAST OLIVE TERRACES & COLLAPSED CISTERN SIDE RUIN
	# =========================================================================
	_place_kit(floor_map, ow_kit, "SubsidenceCrack", Vector3(44.5, 0.0, 9.0), 22.0)
	_place_kit(floor_map, wild_kit, "FlutedColumnStanding", Vector3(60.0, 0.0, 5.5), 0.0)
	_add_post(floor_map, Vector3(60.0, 0.0, 5.5), 0.65)
	_place_kit(floor_map, wild_kit, "FlutedColumnFallen", Vector3(56.5, 0.0, 1.5), -35.0)
	_add_post(floor_map, Vector3(56.5, 0.0, 1.5), 0.95)
	_place_kit(floor_map, npc_kit, "WayShrineAlcove", Vector3(64.0, 0.0, -6.5), -78.0)
	_add_post(floor_map, Vector3(64.0, 0.0, -6.5), 1.1)

	# Collapsed Cistern — Cliffside Greek Temple Portico carved right into the eastern limestone cliff!
	var cis_pos := Vector3(52.0, 0.0, -45.5)
	if wild_kit != null and wild_kit.find_child("TemplePorticoHero", true, false) != null:
		_place_kit_scaled(floor_map, wild_kit, "TemplePorticoHero", cis_pos, 0.0, Vector3(0.95, 0.95, 0.95))
	else:
		_place_kit(floor_map, ow_kit, "RuinEntrancePortal", cis_pos, 0.0)
	_add_post(floor_map, cis_pos + Vector3(-2.6, 0.0, 0.0), 1.0)
	_add_post(floor_map, cis_pos + Vector3(2.6, 0.0, 0.0), 1.0)
	_add_light(floor_map, cis_pos + Vector3(0.0, 2.8, 3.2), Color(0.32, 0.90, 1.0), 3.0, 11.0)
	var side_ruin := CampStation3D.new()
	side_ruin.position = cis_pos + Vector3(0.0, 0.0, 4.5)
	side_ruin.setup("ruin_cistern", "Collapsed Cistern · Side Ruin", "ENTER COLLAPSED CISTERN", Color(0.45, 0.92, 1.0), 3.8, 3.8)
	floor_map.add_child(side_ruin)
	floor_map.extra_interactables.append(side_ruin)
	floor_map.add_lane(side_ruin.position, 2.6)

	var east_chest := TreasureChest3D.new()
	east_chest.position = Vector3(65.5, 0.0, -34.0)
	east_chest.interact_point = east_chest.position
	east_chest.rotation_degrees.y = -65.0
	floor_map.add_child(east_chest)
	floor_map.chests.append(east_chest)
	floor_map.extra_interactables.append(east_chest)
	_add_post(floor_map, east_chest.position, 0.85)

	# =========================================================================
	# LANDMARK 7: ANCIENT COLUMN CROSSROADS (Classical Ruins & Resonant Shrine)
	# =========================================================================
	for col_spec in [
		[Vector3(-12.0, 0.0, -44.0), "FlutedColumnStanding", 0.0],
		[Vector3(-7.5, 0.0, -46.5), "FlutedColumnFallen", 28.0],
		[Vector3(12.5, 0.0, -42.5), "FlutedColumnStanding", 0.0],
		[Vector3(16.0, 0.0, -38.0), "FlutedColumnFallen", -48.0],
		[Vector3(5.5, 0.0, -28.0), "FlutedColumnFallen", 62.0],
	]:
		_place_kit(floor_map, wild_kit, String(col_spec[1]), col_spec[0] as Vector3, float(col_spec[2]))
		_add_post(floor_map, col_spec[0] as Vector3, 0.85)

	var north_shrine := Shrine3D.new()
	north_shrine.shrine_type = "resonant"
	north_shrine.position = Vector3(-15.5, 0.0, -30.0)
	north_shrine.interact_point = north_shrine.position
	floor_map.add_child(north_shrine)
	floor_map.shrines.append(north_shrine)
	floor_map.extra_interactables.append(north_shrine)
	_add_post(floor_map, north_shrine.position, 0.95)

	# =========================================================================
	# LANDMARK 8: CHALK FOUNDATIONS CLIFFSIDE TEMPLE ENTRANCE (Stratum I Main Delve!)
	# =========================================================================
	var ruin_pos := Vector3(0.0, 0.0, -75.5)
	if wild_kit != null and wild_kit.find_child("TemplePorticoHero", true, false) != null:
		_place_kit_scaled(floor_map, wild_kit, "TemplePorticoHero", ruin_pos, 0.0, Vector3(1.15, 1.15, 1.15))
	else:
		_place_kit_scaled(floor_map, ow_kit, "RuinEntrancePortal", ruin_pos, 0.0, Vector3(1.25, 1.25, 1.25))
	_add_post(floor_map, ruin_pos + Vector3(-3.8, 0.0, 0.0), 1.2)
	_add_post(floor_map, ruin_pos + Vector3(3.8, 0.0, 0.0), 1.2)
	_add_light(floor_map, ruin_pos + Vector3(0.0, 3.2, 4.2), Color(0.36, 0.94, 1.0), 3.4, 13.0)
	for sgn in [-6.8, 6.8]:
		_place_kit(floor_map, s1_kit, "AncientBrazier", Vector3(sgn, 0.0, -70.5), 0.0)
		_add_light(floor_map, Vector3(sgn, 1.6, -70.5), Color(1.0, 0.66, 0.28), 2.4, 8.5)
		_place_kit(floor_map, wild_kit, "FlutedColumnStanding", Vector3(sgn * 1.45, 0.0, -66.0), 0.0)
		_add_post(floor_map, Vector3(sgn * 1.45, 0.0, -66.0), 0.68)

	var main_ruin := CampStation3D.new()
	main_ruin.position = Vector3(0.0, 0.0, -69.2)
	var unlocked := GameState.delve.is_scouted("chalk_foundations") or not GameState.attuned_floors.is_empty()
	var main_prompt := "ENTER DELVE CAMP / STRATUM I" if unlocked else "SCOUT CHALK FOUNDATIONS (FLOOR 1)"
	main_ruin.setup("ruin_chalk_foundations", "Stratum I · Chalk Foundations", main_prompt, Color(0.42, 0.94, 1.0), 4.0, 4.0)
	floor_map.add_child(main_ruin)
	floor_map.extra_interactables.append(main_ruin)
	floor_map.add_lane(main_ruin.position, 3.0)

	# Breakable expedition supply crates scattered at scenic wilderness outposts
	for crate_pos in [
		Vector3(9.5, 0.0, 35.2), Vector3(-36.5, 0.0, 5.0), Vector3(-48.0, 0.0, -32.0),
		Vector3(46.0, 0.0, 12.0), Vector3(58.5, 0.0, -38.0), Vector3(-11.5, 0.0, -63.0),
	]:
		var is_barrel := rng.randf() < 0.45
		var src := s1_kit.find_child("BreakableBarrel" if is_barrel else "BreakableCrate", true, false) as Node3D if s1_kit != null else null
		if src != null:
			var vis := src.duplicate() as Node3D
			vis.rotation_degrees.y = rng.randf_range(0.0, 360.0)
			var brk := BreakableProp3D.new()
			brk.position = crate_pos
			brk.setup(vis, "barrel" if is_barrel else "crate")
			floor_map.add_child(brk)
			floor_map.add_prop(crate_pos, 0.52)

	# =========================================================================
	# 3. MONUMENTAL COLORADO-GREEK STRATIFIED CLIFFS, CANYON RIM & ROCK FORMATIONS
	# =========================================================================
	_place_canyon_cliffs_and_flora(floor_map, wild_kit, ow_kit, rng)

	# Drifting golden sunlit highland pollen motes
	var ow_pollen := WorldParticles.create_surface_pollen()
	ow_pollen.position = Vector3(0.0, 2.4, 0.0)
	floor_map.add_child(ow_pollen)

	# =========================================================================
	# 4. BALANCED DIABLO-2 ACT-1 WILDERNESS PACING (NO IMPOSSIBLE WALLS AT LV.1!)
	#    - Trailhead (Z > 44): completely peaceful!
	#    - Foothills: 1 lone low-HP Husk scout, then a soft 2-mob pair (hp_mult 0.50-0.58)
	#    - Mid-wilderness valleys: approachable 2-mob packs (hp_mult 0.62-0.68)
	#    - Ruin Approaches: fair 2-3 mob guards (hp_mult 0.72-0.76, NO Lv.1 Dredger elite!)
	# =========================================================================
	var packs: Array[Dictionary] = [
		# Foothills intro skirmishes (gentle, rewarding early XP & loot!)
		{"pos": Vector3(-5.5, 0.0, 34.0),  "kinds": ["husk"],                   "hp": 0.48, "elite": false},
		{"pos": Vector3(13.5, 0.0, 23.0),  "kinds": ["husk", "stalker"],        "hp": 0.56, "elite": false},
		# Broken Aqueduct & Creek Gorge
		{"pos": Vector3(2.5, 0.0, -5.5),   "kinds": ["husk", "stalker"],        "hp": 0.62, "elite": false},
		# West Cypress Canyon
		{"pos": Vector3(-46.0, 0.0, 4.0),  "kinds": ["stalker", "spitter"],     "hp": 0.64, "elite": false},
		# Watchtower Bluff
		{"pos": Vector3(-44.0, 0.0, -32.0),"kinds": ["husk", "stalker", "spitter"], "hp": 0.66, "elite": false},
		# East Olive Terraces
		{"pos": Vector3(52.0, 0.0, 4.0),   "kinds": ["husk", "spitter"],        "hp": 0.64, "elite": false},
		# Collapsed Cistern Cove approach (fair starter guard!)
		{"pos": Vector3(49.0, 0.0, -36.0), "kinds": ["husk", "spitter"],        "hp": 0.70, "elite": false},
		# Ancient Column Crossroads
		{"pos": Vector3(0.0, 0.0, -36.0),  "kinds": ["stalker", "acolyte"],     "hp": 0.70, "elite": false},
		# Chalk Foundations Ruin Approach (balanced Lv.2-3 welcoming guard — NOT a Dredger brick wall!)
		{"pos": Vector3(-2.0, 0.0, -64.5), "kinds": ["husk", "stalker", "spitter"], "hp": 0.74, "elite": false},
	]
	for pk in packs:
		var center: Vector3 = pk["pos"]
		var kinds: Array = pk["kinds"]
		var hp_m: float = float(pk.get("hp", 0.68))
		var want_elite: bool = bool(pk.get("elite", false))
		for i in range(kinds.size()):
			var ang := TAU * float(i) / float(maxi(1, kinds.size())) + rng.randf_range(-0.3, 0.3)
			var off := Vector3(cos(ang) * 2.4, 0.0, sin(ang) * 2.4) if kinds.size() > 1 else Vector3.ZERO
			var e := _spawn_surface_enemy(floor_map, String(kinds[i]), center + off, hp_m, want_elite and i == 0, rng)
			if e != null:
				floor_map.enemies.append(e)

	if wild_kit != null:
		wild_kit.free()
	if ow_kit != null:
		ow_kit.free()
	if s1_kit != null:
		s1_kit.free()
	if npc_kit != null:
		npc_kit.free()
	return floor_map


# --- Sculpted Continuous Terrain Mesh & Organic Cliff Collision --------------------------

static func _build_sculpted_terrain(floor_map: StratumFloor) -> void:
	const MIN_X := -116.0
	const MAX_X := 116.0
	const MIN_Z := -122.0
	const MAX_Z := 110.0
	const N := 156
	var dx := (MAX_X - MIN_X) / float(N)
	var dz := (MAX_Z - MIN_Z) / float(N)

	# Precompute heights & splat weights across the 117x117 grid
	var heights := PackedFloat32Array()
	var colors := PackedColorArray()
	heights.resize((N + 1) * (N + 1))
	colors.resize((N + 1) * (N + 1))

	for iz in range(N + 1):
		var z := MIN_Z + float(iz) * dz
		for ix in range(N + 1):
			var x := MIN_X + float(ix) * dx
			var idx := iz * (N + 1) + ix
			var wd := _signed_walkable_dist(x, z)
			var h := _terrain_height(x, z, wd)
			heights[idx] = h

			var td := _dist_to_trails(Vector2(x, z))
			var trail_w := clampf(1.0 - smoothstep(1.8, 4.4, td), 0.0, 1.0)
			if h > 0.35:
				trail_w *= clampf(1.0 - (h - 0.35) * 1.4, 0.0, 1.0)

			var rock_w := clampf(smoothstep(0.15, 1.6, h), 0.0, 1.0)
			# Natural limestone bedrock shelves peeking through the hills & canyon edges
			var shelf_n := _fbm2(x * 0.07 + 4.1, z * 0.07 - 2.3)
			if wd > -3.5 and shelf_n > 0.56:
				rock_w = maxf(rock_w, smoothstep(0.56, 0.78, shelf_n) * 0.82)

			var cd := _dist_to_polyline(Vector2(x, z), CREEK_PATH)
			var creek_w := clampf(1.0 - smoothstep(2.2, 7.5, cd), 0.0, 1.0)
			colors[idx] = Color(trail_w, rock_w, creek_w, 1.0)

	# Build indexed Triangle Mesh via SurfaceTool with smooth analytical terrain normals
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(N + 1):
		var z := MIN_Z + float(iz) * dz
		for ix in range(N + 1):
			var x := MIN_X + float(ix) * dx
			var idx := iz * (N + 1) + ix
			var h := heights[idx]
			var hl := heights[iz * (N + 1) + maxi(0, ix - 1)]
			var hr := heights[iz * (N + 1) + mini(N, ix + 1)]
			var hd := heights[maxi(0, iz - 1) * (N + 1) + ix]
			var hu := heights[mini(N, iz + 1) * (N + 1) + ix]
			var nrm := Vector3((hl - hr) / (2.0 * dx), 1.0, (hd - hu) / (2.0 * dz)).normalized()
			st.set_normal(nrm)
			st.set_color(colors[idx])
			st.set_uv(Vector2(x * 0.12, z * 0.12))
			st.add_vertex(Vector3(x, h, z))

	for iz in range(N):
		for ix in range(N):
			var i0 := iz * (N + 1) + ix
			var i1 := i0 + 1
			var i2 := i0 + (N + 1)
			var i3 := i2 + 1
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)

	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load(TERRAIN_SHADER)
	mat.set_shader_parameter("soil_albedo", load("res://assets/textures/terrain_soil_albedo.png"))
	mat.set_shader_parameter("soil_normal", load("res://assets/textures/terrain_soil_normal.png"))
	mat.set_shader_parameter("soil_roughness", load("res://assets/textures/terrain_soil_roughness.png"))
	mat.set_shader_parameter("grass_albedo", load("res://assets/textures/terrain_grass_albedo.png"))
	mat.set_shader_parameter("grass_normal", load("res://assets/textures/terrain_grass_normal.png"))
	mat.set_shader_parameter("grass_roughness", load("res://assets/textures/terrain_grass_roughness.png"))
	mat.set_shader_parameter("cliff_albedo", load("res://assets/textures/terrain_cliff_albedo.png"))
	mat.set_shader_parameter("cliff_normal", load("res://assets/textures/terrain_cliff_normal.png"))
	mat.set_shader_parameter("cliff_roughness", load("res://assets/textures/terrain_cliff_roughness.png"))

	var terrain_mi := MeshInstance3D.new()
	terrain_mi.name = "PaleShelfTerrain"
	terrain_mi.mesh = mesh
	terrain_mi.material_override = mat
	floor_map.add_child(terrain_mi)

	# Continuous walkable ground physics floor (zero gaps anywhere!)
	_add_collider(floor_map, Vector3(0.0, -1.5, -6.0), Vector3(240.0, 3.0, 240.0), StratumFloor.LAYER_SOLID)

	# Organic cliff-foot collision wall matching the exact sculpted hillside contours!
	const COL_STEP := 3.5
	var c_cols := int((MAX_X - MIN_X) / COL_STEP)
	var c_rows := int((MAX_Z - MIN_Z) / COL_STEP)
	var cliff_body := StaticBody3D.new()
	cliff_body.name = "OrganicCliffWalls"
	cliff_body.collision_layer = StratumFloor.LAYER_RAIL
	cliff_body.collision_mask = 0
	for rz in range(c_rows):
		var z := MIN_Z + (float(rz) + 0.5) * COL_STEP
		var run_start := -1
		for rx in range(c_cols + 1):
			var blocked := false
			if rx < c_cols:
				var x := MIN_X + (float(rx) + 0.5) * COL_STEP
				var wd := _signed_walkable_dist(x, z)
				# Block only cells outside the walkable valley perimeter (leaving interior 100% free!)
				blocked = wd > 0.65 and wd < 9.0
			if blocked and run_start < 0:
				run_start = rx
			elif not blocked and run_start >= 0:
				var span_len := float(rx - run_start) * COL_STEP
				var cx := MIN_X + (float(run_start) + float(rx - run_start) * 0.5) * COL_STEP
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(span_len, 4.0, COL_STEP)
				cs.shape = bs
				cs.position = Vector3(cx, 2.0, z)
				cliff_body.add_child(cs)
				run_start = -1
	floor_map.add_child(cliff_body)


## Signed distance to the union of walkable wilderness valleys & passes (<= 0 inside walkable ground).
## Adds organic sinusoidal wiggle so valley edges curve like natural Colorado canyons, never boxes!
static func _signed_walkable_dist(x: float, z: float) -> float:
	var wx := x + sin(z * 0.11) * 2.4 + cos(z * 0.23) * 1.1
	var wz := z + cos(x * 0.10) * 2.4 + sin(x * 0.21) * 1.1
	var best := INF
	for zdef in ZONES:
		var r: Rect2 = zdef["rect"]
		best = minf(best, _sd_box(wx, wz, r))
	for lnk in PASSES:
		var c: Vector3 = lnk["center"]
		var sz: Vector2 = lnk["size"]
		var r := Rect2(c.x - sz.x * 0.5, c.z - sz.y * 0.5, sz.x, sz.y)
		best = minf(best, _sd_box(wx, wz, r))
	return best


static func _sd_box(x: float, z: float, r: Rect2) -> float:
	var c := r.get_center()
	var e := r.size * 0.5
	var qx := absf(x - c.x) - e.x
	var qz := absf(z - c.y) - e.y
	return Vector2(maxf(qx, 0.0), maxf(qz, 0.0)).length() + minf(maxf(qx, qz), 0.0)


static func _terrain_height(x: float, z: float, walk_dist: float) -> float:
	# Carve a natural rocky mountain streambed channel along CREEK_PATH (y = -1.15m trough, sloped rocky banks!)
	var cd := _dist_to_polyline(Vector2(x, z), CREEK_PATH)
	var creek_carve := (1.0 - smoothstep(1.65, 4.35, cd)) * 1.18
	if walk_dist <= 0.1:
		return -creek_carve
	# Dramatic terraced Colorado-Greek limestone cliff ledges rising outside the valleys!
	var ramp := smoothstep(0.1, 13.5, walk_dist)
	var macro := _fbm2(x * 0.035 + 1.7, z * 0.035 - 3.1)
	var detail := _fbm2(x * 0.11 - 5.2, z * 0.11 + 2.8)
	var raw_h := ramp * (4.2 + macro * 8.5 + detail * 2.4)
	# Subtle geological terrace stepping (sedimentary rock strata shelves!)
	var step_h := floorf(raw_h / 2.2) * 2.2 + smoothstep(0.0, 2.2, fmod(raw_h, 2.2)) * 2.2
	return lerpf(raw_h, step_h, 0.42) - creek_carve * clampf(1.0 - ramp * 1.2, 0.0, 1.0)


## Builds a continuous, smoothly subdivided curved mountain stream ribbon following CREEK_PATH
## at y = -0.32m (tucked cleanly beneath both carved rocky banks), framed by river boulders & stream blockers.
static func _build_mountain_stream(floor_map: StratumFloor, wild_kit: Node3D, rng: RandomNumberGenerator) -> void:
	# Subdivide CREEK_PATH via Catmull-Rom-style smooth interpolation for graceful bends
	var pts: Array[Vector2] = []
	for i in range(CREEK_PATH.size() - 1):
		var p0: Vector2 = CREEK_PATH[maxi(0, i - 1)]
		var p1: Vector2 = CREEK_PATH[i]
		var p2: Vector2 = CREEK_PATH[i + 1]
		var p3: Vector2 = CREEK_PATH[mini(CREEK_PATH.size() - 1, i + 2)]
		var sub_steps := 8
		for s in range(sub_steps):
			var t := float(s) / float(sub_steps)
			var t2 := t * t
			var t3 := t2 * t
			var q := 0.5 * (
				(2.0 * p1)
				+ (-p0 + p2) * t
				+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			)
			pts.append(q)
	pts.append(CREEK_PATH[CREEK_PATH.size() - 1])

	const WATER_Y := -0.32
	const HALF_W := 3.15  # extends ~0.6m into each carved bank so edges tuck cleanly into rock!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dist_acc := 0.0
	for i in range(pts.size()):
		var p := pts[i]
		if i > 0:
			dist_acc += pts[i - 1].distance_to(p)
		var tang: Vector2
		if i == 0:
			tang = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			tang = (pts[i] - pts[i - 1]).normalized()
		else:
			tang = (pts[i + 1] - pts[i - 1]).normalized()
		var right := Vector2(-tang.y, tang.x)
		var left_p := p - right * HALF_W
		var right_p := p + right * HALF_W

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, dist_acc * 0.45))
		st.add_vertex(Vector3(left_p.x, WATER_Y, left_p.y))

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, dist_acc * 0.45))
		st.add_vertex(Vector3(right_p.x, WATER_Y, right_p.y))

	for i in range(pts.size() - 1):
		var a := i * 2
		var b := a + 1
		var c := a + 2
		var d := a + 3
		st.add_index(a)
		st.add_index(b)
		st.add_index(c)
		st.add_index(b)
		st.add_index(d)
		st.add_index(c)

	st.generate_tangents()
	var smesh := st.commit()
	var smat := ShaderMaterial.new()
	smat.shader = load(STREAM_SHADER)
	var stream_mi := MeshInstance3D.new()
	stream_mi.name = "AqueductMountainStream"
	stream_mi.mesh = smesh
	stream_mi.material_override = smat
	stream_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor_map.add_child(stream_mi)

	# Natural rocky riverbank boulders & invisible stream-channel rail blockers (leaving bridge open!)
	var river_body := StaticBody3D.new()
	river_body.name = "MountainStreamBanks"
	river_body.collision_layer = StratumFloor.LAYER_RAIL
	river_body.collision_mask = 0
	var bridge_2d := Vector2(BRIDGE_CENTER.x, BRIDGE_CENTER.z)
	for i in range(0, pts.size() - 1, 2):
		var p := pts[i]
		var tang := (pts[mini(pts.size() - 1, i + 2)] - pts[i]).normalized()
		var right := Vector2(-tang.y, tang.x)
		# Keep the arched bridge crossing wide open for player & enemies!
		if p.distance_to(bridge_2d) > 3.4:
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(2.8, 3.0, 3.8)
			cs.shape = bs
			cs.position = Vector3(p.x, 1.0, p.y)
			cs.rotation.y = -atan2(tang.y, tang.x)
			river_body.add_child(cs)
		# Place weathered limestone scree rocks tucked along the carved banks!
		if i % 4 == 0 and p.distance_to(bridge_2d) > 4.6:
			for side: float in [-1.0, 1.0]:
				var bp: Vector2 = p + right * (side * rng.randf_range(3.3, 4.5))
				if _dist_to_trails(bp) < 2.8:
					continue
				var bsc := rng.randf_range(0.55, 1.05)
				var rname := "LimestoneScreeA" if rng.randf() < 0.5 else "LimestoneScreeB"
				_place_kit_scaled(floor_map, wild_kit, rname, Vector3(bp.x, -0.18, bp.y), rng.randf_range(0.0, 360.0), Vector3(bsc, bsc * 0.78, bsc))
	floor_map.add_child(river_body)


## Places the Greek stone arched footbridge perpendicular across the carved stream along the main trail,
## with a real multi-segment sloped walkable deck collider & parapet side rails so feet track the arch cleanly!
static func _build_arched_bridge(floor_map: StratumFloor, wild_kit: Node3D) -> void:
	const SC := Vector3(1.14, 0.86, 1.06)
	var bpos := BRIDGE_CENTER + Vector3(0.0, -0.04, 0.0)
	_place_kit_scaled(floor_map, wild_kit, "StoneFootbridge", bpos, BRIDGE_YAW_DEG, SC)

	# Build matching smooth multi-segment walkable deck & side parapet collision in bridge-local frame
	var bridge_root := Node3D.new()
	bridge_root.name = "ArchedBridgePhysics"
	bridge_root.position = bpos
	bridge_root.rotation_degrees.y = BRIDGE_YAW_DEG
	floor_map.add_child(bridge_root)

	var deck_body := StaticBody3D.new()
	deck_body.collision_layer = StratumFloor.LAYER_SOLID
	deck_body.collision_mask = 0
	bridge_root.add_child(deck_body)

	var rail_body := StaticBody3D.new()
	rail_body.collision_layer = StratumFloor.LAYER_RAIL
	rail_body.collision_mask = 0
	bridge_root.add_child(rail_body)

	# Matches build_stone_footbridge() arch: x in [-4.2, +4.2] * SC.x, top surface y = (sin(t*pi)*0.72 + 0.15) * SC.y
	var steps := 10
	for i in range(steps):
		var t0 := float(i) / float(steps)
		var t1 := float(i + 1) / float(steps)
		var x0 := (-4.2 + t0 * 8.4) * SC.x
		var x1 := (-4.2 + t1 * 8.4) * SC.x
		var y0 := (sin(t0 * PI) * 0.72 + 0.14) * SC.y
		var y1 := (sin(t1 * PI) * 0.72 + 0.14) * SC.y
		var cx := 0.5 * (x0 + x1)
		var cy := 0.5 * (y0 + y1)
		var seg_len := Vector2(x1 - x0, y1 - y0).length() + 0.14
		var slope_ang := atan2(y1 - y0, x1 - x0)

		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(seg_len, 0.36, 4.1 * SC.z)
		cs.shape = bs
		cs.position = Vector3(cx, cy - 0.18, 0.0)
		cs.rotation.z = slope_ang
		deck_body.add_child(cs)

	# Low parapet side rails keeping player & enemies cleanly on the stone bridge deck
	for sz_sign: float in [-1.0, 1.0]:
		var rcs := CollisionShape3D.new()
		var rbs := BoxShape3D.new()
		rbs.size = Vector3(8.4 * SC.x, 2.2, 0.52)
		rcs.shape = rbs
		rcs.position = Vector3(0.0, 1.2, sz_sign * 2.15 * SC.z)
		rail_body.add_child(rcs)


static func _dist_to_trails(p: Vector2) -> float:
	var best := INF
	for poly in TRAIL_PATHS:
		best = minf(best, _dist_to_polyline(p, poly))
	return best


static func _dist_to_polyline(p: Vector2, pts: Array) -> float:
	var best := INF
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ab := b - a
		var l2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / maxf(0.0001, l2), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


static func _hash2(ix: int, iz: int) -> float:
	var n := sin(float(ix) * 127.1 + float(iz) * 311.7) * 43758.5453
	return n - floorf(n)


static func _vnoise2(x: float, z: float) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - float(ix)
	var fz := z - float(iz)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(ix, iz)
	var b := _hash2(ix + 1, iz)
	var c := _hash2(ix, iz + 1)
	var d := _hash2(ix + 1, iz + 1)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz)


static func _fbm2(x: float, z: float) -> float:
	return _vnoise2(x, z) * 0.55 + _vnoise2(x * 2.05 + 13.1, z * 2.05 - 7.4) * 0.30 + _vnoise2(x * 4.1 - 3.7, z * 4.1 + 19.2) * 0.15


# --- Cliffs, Mediterranean Olive Groves, Cypresses, Sagebrush & Lavender ----------------

static func _place_canyon_cliffs_and_flora(floor_map: StratumFloor, wild_kit: Node3D, ow_kit: Node3D, rng: RandomNumberGenerator) -> void:
	var has_hero_cliff := wild_kit != null and wild_kit.find_child("CliffFormationHero", true, false) != null

	# 1. Iconic Stratified Cliff Formations ringing canyon bends, ridge islands & ruin cliff walls!
	var cliff_anchors: Array[Array] = [
		# Central canyon ridge blocking straight shot from Foothills to Chalk Foundations!
		[Vector3(-19.5, 0.0, -5.5), 18.0, 1.35, true],
		[Vector3(-16.0, 0.0, -14.0), -24.0, 1.25, true],
		[Vector3(-25.0, 0.0, -14.5), 44.0, 1.40, false],
		# Framing Chalk Foundations Northern Cliff Wall (behind & flanking the Greek temple entrance!)
		[Vector3(-14.5, 0.0, -83.0), 12.0, 1.65, true],
		[Vector3( 14.5, 0.0, -83.0), -16.0, 1.65, true],
		[Vector3(  0.0, 1.2, -88.5), 4.0, 1.95, false],
		[Vector3(-28.5, 0.0, -72.0), 68.0, 1.45, true],
		[Vector3( 28.5, 0.0, -70.0), -62.0, 1.45, true],
		# Framing Collapsed Cistern Eastern Cliff Amphitheater
		[Vector3( 41.0, 0.0, -52.0), 16.0, 1.45, true],
		[Vector3( 64.5, 0.0, -52.0), -20.0, 1.50, true],
		[Vector3( 52.0, 0.8, -56.5), 6.0, 1.75, false],
		[Vector3( 75.0, 0.0, -34.0), -84.0, 1.55, true],
		# Framing West Cypress Canyon & Watchtower Bluff
		[Vector3(-68.0, 0.0, 4.0), 84.0, 1.50, true],
		[Vector3(-70.0, 0.0, -24.0), 96.0, 1.55, true],
		[Vector3(-64.0, 0.0, -50.0), 22.0, 1.60, false],
		[Vector3(-36.0, 0.0, -52.0), -14.0, 1.40, true],
		# Framing Broken Aqueduct Gorge & South Trailhead canyon shoulders
		[Vector3( 31.5, 0.0, -15.0), -36.0, 1.40, true],
		[Vector3(-23.0, 0.0, 56.0), 75.0, 1.35, true],
		[Vector3( 23.0, 0.0, 56.0), -72.0, 1.35, true],
		[Vector3( 30.0, 0.0, 26.0), -48.0, 1.40, false],
		[Vector3(-34.0, 0.0, 32.0), 42.0, 1.35, true],
	]
	for ca in cliff_anchors:
		var pos: Vector3 = ca[0]
		var yaw: float = float(ca[1])
		var sc: float = float(ca[2])
		var use_hero: bool = bool(ca[3]) and has_hero_cliff
		var cname := "CliffFormationHero" if use_hero else ("CliffWallTall" if sc > 1.5 else "CliffWallWide")
		_place_kit_scaled(floor_map, wild_kit, cname, pos + Vector3(0.0, -0.35, 0.0), yaw, Vector3(sc, sc, sc))

	# 2. Organic Wilderness Scatter across all 9 regions: Olive Groves, Slender Cypresses, Scree,
	#    Sagebrush, Wild Lavender, Golden Scrub & Tall Dry Highland Grass!
	for zi in range(ZONES.size()):
		var zr: Rect2 = ZONES[zi]["rect"]
		var inner := zr.grow(-2.2)

		# 2a. Gnarled Mediterranean Olive Trees (4–6 per region, keeping footpaths wide & open!)
		var olive_variants: Array[String] = ["MediterraneanOliveA", "MediterraneanOliveB", "MediterraneanOliveC"]
		var olive_count := 4 if zi == 0 else rng.randi_range(5, 7)
		for _oi in range(olive_count):
			var pt := _pick_wild_spot(floor_map, inner, 3.8, 2.2, rng)
			if pt != Vector3.INF:
				var sc := rng.randf_range(0.88, 1.24)
				var tname := olive_variants[rng.randi_range(0, olive_variants.size() - 1)]
				_place_kit_scaled(floor_map, wild_kit, tname, pt, rng.randf_range(0.0, 360.0), Vector3(sc, sc, sc))
				_add_post(floor_map, pt, 0.72)

		# 2b. Tall Slender Dark Cypresses (clustering near cliffs, ruins & canyon walls!)
		var cyp_count := rng.randi_range(4, 7)
		for _ci in range(cyp_count):
			var pt := _pick_wild_spot(floor_map, inner, 4.4, 1.8, rng)
			if pt != Vector3.INF:
				var sc := rng.randf_range(0.85, 1.28)
				var cname := "TallCypressA" if rng.randf() < 0.55 else "TallCypressB"
				_place_kit_scaled(floor_map, wild_kit, cname, pt, rng.randf_range(0.0, 360.0), Vector3(sc, sc, sc))
				_add_post(floor_map, pt, 0.55)

		# 2c. Angular Stratified Limestone Scree & Boulders (edge outcrops & natural cover)
		for _ri in range(rng.randi_range(4, 6)):
			var pt := _pick_wild_spot(floor_map, inner, 3.6, 1.6, rng)
			if pt != Vector3.INF:
				var sc := rng.randf_range(0.75, 1.35)
				var rname := "LimestoneScreeA" if rng.randf() < 0.5 else "LimestoneScreeB"
				_place_kit_scaled(floor_map, wild_kit, rname, pt, rng.randf_range(0.0, 360.0), Vector3(sc, sc, sc))
				_add_post(floor_map, pt, 0.95 * sc)

		# 2d. Abundant Semi-Arid Low Flora (non-blocking — sagebrush, wild lavender, golden scrub & dry grass!)
		for _fi in range(28):
			var fx := rng.randf_range(inner.position.x, inner.end.x)
			var fz := rng.randf_range(inner.position.y, inner.end.y)
			# Keep dirt trails and the carved mountain stream bed completely clear of grass clumps!
			if _dist_to_trails(Vector2(fx, fz)) < 2.25 or _dist_to_polyline(Vector2(fx, fz), CREEK_PATH) < 4.5:
				continue
			var fpos := Vector3(fx, 0.0, fz)
			var pick := rng.randf()
			var yaw := rng.randf_range(0.0, 360.0)
			if pick < 0.40:
				var sc := rng.randf_range(0.85, 1.45)
				_place_kit_scaled(floor_map, wild_kit, "DryHighlandGrass", fpos, yaw, Vector3(sc, sc, sc))
			elif pick < 0.64:
				var sc := rng.randf_range(0.75, 1.25)
				_place_kit_scaled(floor_map, wild_kit, "SagebrushClump", fpos, yaw, Vector3(sc, sc, sc))
			elif pick < 0.82:
				var sc := rng.randf_range(0.75, 1.20)
				_place_kit_scaled(floor_map, wild_kit, "LavenderScrub", fpos, yaw, Vector3(sc, sc, sc))
			else:
				var sc := rng.randf_range(0.72, 1.18)
				_place_kit_scaled(floor_map, wild_kit, "GoldenScrubBush", fpos, yaw, Vector3(sc, sc, sc))

	# 3. Scenic Ridge-Top Cypresses, Olives & Distant Cliff Outcrops atop the surrounding hills!
	for _hi in range(46):
		var hx := rng.randf_range(-96.0, 96.0)
		var hz := rng.randf_range(-102.0, 88.0)
		var wd := _signed_walkable_dist(hx, hz)
		if wd < 3.5 or wd > 24.0:
			continue
		var hy := _terrain_height(hx, hz, wd)
		var hpos := Vector3(hx, hy - 0.18, hz)
		var r := rng.randf()
		var sc := rng.randf_range(0.95, 1.45)
		if r < 0.45:
			_place_kit_scaled(floor_map, wild_kit, "TallCypressA" if rng.randf() < 0.6 else "TallCypressB", hpos, rng.randf_range(0.0, 360.0), Vector3(sc, sc, sc))
		elif r < 0.78:
			_place_kit_scaled(floor_map, wild_kit, "MediterraneanOliveA" if rng.randf() < 0.5 else "MediterraneanOliveB", hpos, rng.randf_range(0.0, 360.0), Vector3(sc, sc, sc))
		else:
			_place_kit_scaled(floor_map, wild_kit, "CliffLedgeLow" if has_hero_cliff else "LimestoneScreeA", hpos, rng.randf_range(0.0, 360.0), Vector3(sc, sc, sc))


static func _pick_wild_spot(floor_map: StratumFloor, rect: Rect2, min_trail_dist: float, clearance: float, rng: RandomNumberGenerator) -> Vector3:
	for _attempt in range(10):
		var x := rng.randf_range(rect.position.x, rect.end.x)
		var z := rng.randf_range(rect.position.y, rect.end.y)
		if _dist_to_trails(Vector2(x, z)) < min_trail_dist:
			continue
		if _dist_to_polyline(Vector2(x, z), CREEK_PATH) < 5.4:
			continue
		var pt := Vector3(x, 0.0, z)
		if floor_map.is_clear_for_spawn(pt, clearance):
			return pt
	return Vector3.INF


# --- Enemy Spawning & Node Helpers -------------------------------------------------------

static func _spawn_surface_enemy(floor_map: StratumFloor, kind: String, pos: Vector3, hp_mult: float, make_elite: bool = false, rng: RandomNumberGenerator = null) -> Node3D:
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
	enemy.set("hp_mult", hp_mult)
	floor_map.add_child(enemy)
	if make_elite and rng != null:
		EliteModifiers.promote(enemy, rng)
	return enemy


static func _try_load_kit(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	return ps.instantiate() if ps != null else null


static func _add_collider(floor_map: StratumFloor, pos: Vector3, sz: Vector3, layer: int) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = sz
	col.shape = shape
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


static func _add_light(parent: Node3D, pos: Vector3, col: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.25
	l.position = pos
	parent.add_child(l)


static func _place_kit(floor_map: StratumFloor, kit: Node3D, prop: String, pos: Vector3, yaw: float) -> void:
	_place_kit_scaled(floor_map, kit, prop, pos, yaw, Vector3.ONE)


static func _place_kit_scaled(floor_map: StratumFloor, kit: Node3D, prop: String, pos: Vector3, yaw: float, sc: Vector3) -> void:
	if kit == null:
		return
	var src := kit.find_child(prop, true, false) as Node3D
	if src == null:
		return
	var copy := src.duplicate() as Node3D
	copy.position = pos
	copy.rotation_degrees.y = yaw
	copy.scale = sc
	floor_map.add_child(copy)

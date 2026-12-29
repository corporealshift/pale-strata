class_name StratumGenerator
extends RefCounted
## Builds a richly varied, overgrown ruined cliffside castle floor for Stratum I.
##
## Features 8 distinct castle room themes (Gatehouse Entry, Cathedral Nave, Overgrown
## Cloister, Flooded Cistern, Crystalline Incursion, Ruined Library/Study, Guardhouse
## Armory, and Sanctum/Guardian Keep) with contrasting floor inlays, shattered overhead
## vault ribs, Gothic rose windows, open cloister arcades, iron sewer grates, portcullises,
## tattered banners, giant crystal incursions, ancient ruined furniture, lacy cobwebs,
## dust drifts, rare smashable barrels/crates, leaking waterfalls, and multi-layered
## cliffside castle vistas outside the broken walls.
##
## Preserves 100% of StratumFloor's navigation, FloorPopulation, and GroundLoot contracts.

const KIT_PATH := "res://assets/models/stratum1_kit.glb"
const KIT2_PATH := "res://assets/models/stratum2_kit.glb"
const CHASM_GAP: float = 7.0
const PASSAGE_GAP: float = 2.2
const BRIDGE_LENGTH: float = 7.2
const PASSAGE_LENGTH: float = 2.5
const BRIDGE_HALF_WIDTH: float = 2.2
## Walkable half width between bridge/passage parapets.
const LANE_HALF: float = 1.74
## Closest a doorway's centre line may come to a room corner.
const DOOR_CORNER: float = 3.6
## How far inside a room its doorway point sits, clear of the arch columns.
const DOOR_INSET: float = 1.9
const SLAB_DEPTH: float = 3.0
## Floors are cut into tiles this size because the mobile renderer lights each mesh with at
## most 8 OmniLights.
const TILE: float = 4.5
const HIGH_WALL: float = 4.1
const WALL_BAY_WIDTH: float = 3.6
const STAIR_OPENING := Vector2(2.8, 4.2)
const DIRECTIONS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1)]
const SOUTH := Vector2i(0, 1)
const START_KIND := {"id": "entry", "pillars": 4, "quartz": 1, "braziers": 2, "rubble": 2}
const EXIT_KIND := {"id": "descent", "pillars": 4, "quartz": 2, "braziers": 2, "rubble": 2}
const GUARDIAN_KIND := {"id": "guardian_hall", "pillars": 4, "quartz": 2, "braziers": 2, "rubble": 3}

var _config: Dictionary
var _rng := RandomNumberGenerator.new()
var _floor: StratumFloor
var _kit: Node3D
var _kit2: Node3D
var _is_stratum2: bool = false
var _is_cistern_ruin: bool = false
var _biome_id: String = "chalk_foundations"
var _flagstone: StandardMaterial3D
var _stone: StandardMaterial3D
var _damp_stone: StandardMaterial3D
var _slate_floor: StandardMaterial3D
var _warm_stone: StandardMaterial3D
# Room index -> Array of sides (Vector2i) that already carry a connection
var _used_sides: Array = []
# Room index -> visual architectural theme string
var _themes: Array[String] = []
# { a, b, dir: Vector2i, line: float, gap: float, is_bridge: bool }
var _links: Array[Dictionary] = []
var _hole := Rect2()
var _secret_walls_placed: int = 0
var _shrines_placed: int = 0
var _chests_placed: int = 0
## Crates added to every furnished room by the floor's anomaly
var _extra_crates: int = 0


static func get_config() -> Dictionary:
	return DataLoader.get_stratum_def("pale_shelf", "chalk_foundations").get("dungeon", {})


static func get_max_floor() -> int:
	if GameState.delve != null and not GameState.delve.current_ruin_id.is_empty():
		return DelveTracker.get_last_floor(GameState.delve.current_ruin_id)
	return DelveTracker.get_deepest_built_floor()


static func is_final_floor(floor_number: int) -> bool:
	return floor_number >= get_max_floor()


static func is_guardian_floor(floor_number: int) -> bool:
	if GameState.delve != null and not GameState.delve.current_ruin_id.is_empty():
		return DelveTracker.is_boss_floor(GameState.delve.current_ruin_id, floor_number)
	if floor_number == get_max_floor():
		return true
	return floor_number % int(get_config().get("guardian_every", 4)) == 0


## Only Floor 1 (Survey Anchor) and Boss Floors carry fast-travel Anchors; intermediate
## non-boss floors have no checkpoint, raising tension between boss tiers.
static func has_anchor_floor(floor_number: int) -> bool:
	return floor_number == 1 or is_guardian_floor(floor_number)


static func generate(floor_number: int, run_seed: int) -> StratumFloor:
	return StratumGenerator.new()._generate(floor_number, run_seed)


func _generate(floor_number: int, run_seed: int) -> StratumFloor:
	_config = get_config()
	var rid := GameState.delve.current_ruin_id if GameState.delve != null else "chalk_foundations"
	var rdef := DelveTracker.get_ruin_def(rid)
	_biome_id = String(rdef.get("biome", rid))
	_is_stratum2 = floor_number >= 5 or _biome_id in ["sluice_vaults", "sunken_spillway"]
	_is_cistern_ruin = (_biome_id == "collapsed_cistern")
	_rng.seed = hash([run_seed, floor_number, _biome_id])
	var anomaly := StrataAnomalies.get_def(StrataAnomalies.pick(run_seed, rid, floor_number))
	_extra_crates = int(anomaly.get("extra_crates", 0))
	_floor = StratumFloor.new()
	_floor.name = "StratumFloor_%d" % floor_number
	_floor.floor_number = floor_number
	_floor.item_level = ItemGenerator.level_for_floor(floor_number)

	while not _plan_layout():
		pass
	_finish_layout()
	_assign_themes()

	_build_materials()
	_kit = (load(KIT_PATH) as PackedScene).instantiate()
	var k2_scene := load(KIT2_PATH) as PackedScene
	if k2_scene != null:
		_kit2 = k2_scene.instantiate()
	for i in range(_floor.rooms.size()):
		_build_room_shell(i)
	for link in _links:
		_build_link(link)
	_build_descent()
	if has_anchor_floor(floor_number):
		_build_anchor()
	for i in range(_floor.rooms.size()):
		_decorate_room(i)
	_build_exterior_vistas()
	_build_abyss()
	_curse_chests(run_seed)
	_kit.free()
	if _kit2 != null:
		_kit2.free()
		_kit2 = null
	return _floor


# --- Layout & Theme Assignment --------------------------------------------------------

func _plan_layout() -> bool:
	_floor.rooms.clear()
	_links.clear()
	_used_sides.clear()
	# Ruined Gatehouse Entry Courtyard
	_add_room(Rect2(-7.0, -6.0, 14.0, 12.0), START_KIND)
	var main_rooms := mini(
		int(_config["main_rooms"]) + int(_config["main_rooms_per_floor"]) * (_floor.floor_number - 1),
		int(_config["max_main_rooms"])
	)
	var chasm_count := 0
	for i in range(1, main_rooms):
		var is_last := i == main_rooms - 1
		var kind := _pick_kind()
		var size := _sized_for_kind(kind)
		if is_last:
			kind = GUARDIAN_KIND if is_guardian_floor(_floor.floor_number) else EXIT_KIND
			size = Vector2(20.0, 17.0) if kind == GUARDIAN_KIND else Vector2(16.0, 14.0)

		var want_bridge := (is_last and chasm_count == 0) or (i == 2) or (_rng.randf() < 0.36)
		if not _attach_room(i - 1, size, kind, is_last, want_bridge):
			if not _attach_room(i - 1, size, kind, is_last, not want_bridge):
				return false
			else:
				want_bridge = not want_bridge
		if want_bridge:
			chasm_count += 1
	_floor.exit_room = main_rooms - 1
	_floor.anchor_room = main_rooms - 2

	var side_rooms := mini(
		int(_config["side_rooms"]) + int(_floor.floor_number / 2.0), int(_config["max_side_rooms"])
	)
	for i in range(side_rooms):
		var skind := _pick_kind()
		var want_bridge := _rng.randf() < 0.28
		if not _attach_room(_rng.randi_range(0, main_rooms - 3), _sized_for_kind(skind), skind, false, want_bridge):
			_attach_room(_rng.randi_range(0, main_rooms - 3), _sized_for_kind(skind), skind, false, not want_bridge)
	return true


func _add_room(rect: Rect2, kind: Dictionary) -> void:
	_floor.rooms.append({"rect": rect, "kind": kind})
	_used_sides.append([])


func _assign_themes() -> void:
	_themes.clear()
	var prev_theme := ""
	for i in range(_floor.rooms.size()):
		var kind_id := String(_floor.rooms[i]["kind"].get("id", ""))
		var theme := "cathedral_nave"
		match kind_id:
			"entry":
				theme = "gatehouse_entry"
			"descent":
				theme = "sanctum_descent"
			"guardian_hall":
				theme = "guardian_keep"
			"collapsed_cistern":
				theme = "flooded_cistern"
			"crystal_grotto":
				theme = "crystalline_incursion"
			"pillar_hall":
				var opts: Array[String] = ["cathedral_nave", "guardhouse_armory", "overgrown_cloister"]
				theme = opts[_rng.randi_range(0, opts.size() - 1)]
				if theme == prev_theme:
					theme = opts[(opts.find(theme) + 1) % opts.size()]
			"brazier_vault":
				var opts2: Array[String] = ["library_study", "overgrown_cloister", "guardhouse_armory"]
				theme = opts2[_rng.randi_range(0, opts2.size() - 1)]
				if theme == prev_theme:
					theme = opts2[(opts2.find(theme) + 1) % opts2.size()]
		_themes.append(theme)
		prev_theme = theme


func _sized_for_kind(kind: Dictionary) -> Vector2:
	var kid := String(kind.get("id", ""))
	match kid:
		"pillar_hall":
			if _rng.randf() < 0.5:
				return Vector2(_rng.randf_range(16.5, 20.5), _rng.randf_range(10.0, 12.0))
			return Vector2(_rng.randf_range(10.0, 12.0), _rng.randf_range(15.5, 19.0))
		"collapsed_cistern":
			return Vector2(_rng.randf_range(14.5, 17.5), _rng.randf_range(13.0, 16.0))
		"brazier_vault":
			return Vector2(_rng.randf_range(14.5, 17.5), _rng.randf_range(12.5, 15.0))
		"crystal_grotto":
			return Vector2(_rng.randf_range(11.5, 14.5), _rng.randf_range(11.0, 13.5))
	return Vector2(_rng.randi_range(22, 31) * 0.5, _rng.randi_range(20, 27) * 0.5)


func _pick_kind() -> Dictionary:
	var kinds: Array = _config["room_kinds"]
	var weights: PackedFloat32Array = []
	for kind: Dictionary in kinds:
		weights.append(float(kind["weight"]))
	return kinds[_rng.rand_weighted(weights)]


func _attach_room(from: int, size: Vector2, kind: Dictionary, keep_north_free: bool, is_bridge: bool) -> bool:
	var origin: Rect2 = _floor.rooms[from]["rect"]
	var gap := CHASM_GAP if is_bridge else PASSAGE_GAP
	for attempt in range(24):
		var dir := DIRECTIONS[_rng.rand_weighted([4.0, 3.0, 1.0, 2.0])]
		if _used_sides[from].has(dir) or (keep_north_free and dir == SOUTH):
			continue
		var rect := Rect2(Vector2.ZERO, size)
		var line: float
		if dir.x != 0:
			var lo := origin.position.y + DOOR_CORNER
			var hi := origin.end.y - DOOR_CORNER
			if hi < lo:
				continue
			line = _rng.randf_range(lo, hi)
			rect.position.x = origin.end.x + gap if dir.x > 0 else origin.position.x - gap - size.x
			rect.position.y = line - _rng.randf_range(DOOR_CORNER, maxf(DOOR_CORNER, size.y - DOOR_CORNER))
		else:
			var lo := origin.position.x + DOOR_CORNER
			var hi := origin.end.x - DOOR_CORNER
			if hi < lo:
				continue
			line = _rng.randf_range(lo, hi)
			rect.position.y = origin.end.y + gap if dir.y > 0 else origin.position.y - gap - size.y
			rect.position.x = line - _rng.randf_range(DOOR_CORNER, maxf(DOOR_CORNER, size.x - DOOR_CORNER))
		if not _fits(rect, from):
			continue
		_add_room(rect, kind)
		var added := _floor.rooms.size() - 1
		_used_sides[from].append(dir)
		_used_sides[added].append(-dir)
		_links.append({
			"a": from,
			"b": added,
			"dir": dir,
			"line": line,
			"gap": gap,
			"is_bridge": is_bridge,
		})
		return true
	return false


func _fits(rect: Rect2, linked_room: int) -> bool:
	for i in range(_floor.rooms.size()):
		if i != linked_room and rect.grow(3.8).intersects(_floor.rooms[i]["rect"]):
			return false
	return true


func _finish_layout() -> void:
	for link in _links:
		var dir: Vector2i = link["dir"]
		var gap: float = float(link["gap"])
		var rect_a: Rect2 = _floor.rooms[link["a"]]["rect"]
		var along_x := dir.x != 0
		var edge: float
		if along_x:
			edge = rect_a.end.x if dir.x > 0 else rect_a.position.x
		else:
			edge = rect_a.end.y if dir.y > 0 else rect_a.position.y
		var sign_dir := float(dir.x + dir.y)
		var mid := edge + sign_dir * gap * 0.5
		var half := Vector2(gap * 0.5, LANE_HALF) if along_x else Vector2(LANE_HALF, gap * 0.5)
		var center := Vector2(mid, link["line"]) if along_x else Vector2(link["line"], mid)
		var step := Vector3(dir.x, 0.0, dir.y) * (gap * 0.5 + DOOR_INSET)
		var center3 := Vector3(center.x, 0.0, center.y)
		var ends := {link["a"]: center3 - step, link["b"]: center3 + step}
		_floor.bridges.append({
			"rect": Rect2(center - half, half * 2.0), "center": center3, "along_x": along_x, "ends": ends,
		})
		for room: int in ends:
			_floor.add_lane(ends[room], 2.0)
	_floor.build_navigation()

	var exit_rect: Rect2 = _floor.rooms[_floor.exit_room]["rect"]
	_hole = Rect2(
		Vector2(exit_rect.get_center().x - STAIR_OPENING.x * 0.5, exit_rect.position.y + 1.3), STAIR_OPENING
	)


# --- Materials & Floor Inlays ---------------------------------------------------------

func _build_materials() -> void:
	_flagstone = _make_stone("stone_flagstone", 1.15, 0.88, 0.32)
	_stone = _make_stone("stone_pillar", 1.1, 0.90, 0.30)
	_damp_stone = _make_stone("stone_flagstone", 1.25, 0.66, 0.32)
	_damp_stone.albedo_color = Color(0.70, 0.80, 0.75)
	_slate_floor = _make_stone("stone_pillar", 1.20, 0.78, 0.36)
	_slate_floor.albedo_color = Color(0.58, 0.66, 0.76)
	_warm_stone = _make_stone("stone_flagstone", 1.15, 0.86, 0.30)
	_warm_stone.albedo_color = Color(1.02, 0.94, 0.82)
	if _biome_id == "singing_ossuary":
		# Singing Ossuary side ruin: pale bone-lavender limestone & violet slate vaults!
		_flagstone.albedo_color = Color(0.76, 0.72, 0.84)
		_stone.albedo_color = Color(0.66, 0.60, 0.76)
		_damp_stone.albedo_color = Color(0.56, 0.50, 0.68)
		_slate_floor.albedo_color = Color(0.46, 0.40, 0.60)
		_warm_stone.albedo_color = Color(0.84, 0.78, 0.90)
	elif _biome_id == "kiln_shaft":
		# Kiln Shaft side ruin: scorched bronze-ochre masonry & soot-darkened slag stone!
		_flagstone.albedo_color = Color(0.78, 0.64, 0.54)
		_stone.albedo_color = Color(0.66, 0.52, 0.44)
		_damp_stone.albedo_color = Color(0.56, 0.42, 0.36)
		_slate_floor.albedo_color = Color(0.44, 0.34, 0.30)
		_warm_stone.albedo_color = Color(0.92, 0.74, 0.54)
	elif _is_stratum2:
		# Stratum II — Copper Root / Sluice Vaults / Sunken Spillway: wet oxidized verdigris-basalt!
		_flagstone.albedo_color = Color(0.64, 0.78, 0.74)
		_flagstone.roughness = 0.74
		_stone.albedo_color = Color(0.56, 0.72, 0.68)
		_damp_stone.albedo_color = Color(0.46, 0.68, 0.62)
		_slate_floor.albedo_color = Color(0.42, 0.58, 0.56)
		_warm_stone.albedo_color = Color(0.78, 0.72, 0.58)
	elif _is_cistern_ruin:
		# Flooded Collapsed Cistern side ruin: slick cool rain-soaked limestone!
		_flagstone.albedo_color = Color(0.74, 0.84, 0.86)
		_flagstone.roughness = 0.62


func _make_stone(stem: String, normal_scale: float, roughness: float, uv_scale: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/%s_albedo.png" % stem)
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/%s_normal.png" % stem)
	mat.normal_scale = normal_scale
	mat.roughness_texture = load("res://assets/textures/%s_roughness.png" % stem)
	mat.roughness = roughness
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	return mat


func _build_room_shell(index: int) -> void:
	var rect: Rect2 = _floor.rooms[index]["rect"]
	var theme: String = _themes[index]
	var center := rect.get_center()
	_add_collider(
		Vector3(center.x, -SLAB_DEPTH * 0.5, center.y),
		Vector3(rect.size.x, SLAB_DEPTH, rect.size.y), StratumFloor.LAYER_SOLID
	)

	var floor_mat := _flagstone
	match theme:
		"flooded_cistern":
			floor_mat = _damp_stone
		"crystalline_incursion", "sanctum_descent", "guardian_keep":
			floor_mat = _slate_floor
		"overgrown_cloister", "gatehouse_entry":
			floor_mat = _warm_stone
		"library_study":
			floor_mat = _flagstone

	if index == _floor.exit_room:
		for part: Rect2 in [
			Rect2(rect.position, Vector2(_hole.position.x - rect.position.x, rect.size.y)),
			Rect2(Vector2(_hole.end.x, rect.position.y), Vector2(rect.end.x - _hole.end.x, rect.size.y)),
			Rect2(Vector2(_hole.position.x, rect.position.y), Vector2(_hole.size.x, _hole.position.y - rect.position.y)),
			Rect2(Vector2(_hole.position.x, _hole.end.y), Vector2(_hole.size.x, rect.end.y - _hole.end.y)),
		]:
			_add_floor_tiles(part, floor_mat)
	else:
		_add_floor_tiles(rect, floor_mat)

	# Contrasting flush stone floor inlays (mosaic runners, courtyard borders, sanctum carpets!)
	_add_floor_inlay(index, rect, theme)

	for dir in DIRECTIONS:
		_build_side(index, rect, dir)


func _add_floor_inlay(index: int, rect: Rect2, theme: String) -> void:
	if index == _floor.exit_room:
		# Framed pale stone inner sanctum rug south of the descent stair opening
		var inset := Rect2(rect.position.x + 2.6, _hole.end.y + 0.6, rect.size.x - 5.2, maxf(2.0, rect.end.y - _hole.end.y - 3.0))
		if inset.size.x > 2.5 and inset.size.y > 2.2:
			_add_inlay_strip(inset, _warm_stone)
		return
	match theme:
		"cathedral_nave":
			# Contrasting dark slate cathedral center aisle runner!
			var along_x := rect.size.x >= rect.size.y
			var runner: Rect2
			if along_x:
				runner = Rect2(rect.position.x + 1.4, rect.get_center().y - 1.75, rect.size.x - 2.8, 3.5)
			else:
				runner = Rect2(rect.get_center().x - 1.75, rect.position.y + 1.4, 3.5, rect.size.y - 2.8)
			_add_inlay_strip(runner, _slate_floor)
		"library_study", "guardhouse_armory":
			# Inner recessed weathered border rug
			var inner := rect.grow(-2.4)
			if inner.size.x > 3.0 and inner.size.y > 3.0:
				_add_inlay_strip(inner, _slate_floor if theme == "guardhouse_armory" else _warm_stone)
		"gatehouse_entry":
			var inner := rect.grow(-2.2)
			_add_inlay_strip(inner, _flagstone)


func _add_inlay_strip(rect: Rect2, mat: Material) -> void:
	var c := rect.get_center()
	var pm := PlaneMesh.new()
	pm.size = rect.size
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.position = Vector3(c.x, 0.008, c.y)
	_floor.add_child(mi)


func _add_floor_tiles(rect: Rect2, mat: Material) -> void:
	if rect.size.x <= 0.05 or rect.size.y <= 0.05:
		return
	var columns := ceili(rect.size.x / TILE)
	var rows := ceili(rect.size.y / TILE)
	var size := Vector2(rect.size.x / columns, rect.size.y / rows)
	for column in range(columns):
		for row in range(rows):
			var center := rect.position + size * Vector2(column + 0.5, row + 0.5)
			_add_box(
				Vector3(center.x, -SLAB_DEPTH * 0.5, center.y), Vector3(size.x, SLAB_DEPTH, size.y), mat
			)


# --- Perimeter Castle Walls, Vault Ribs, Windows, Banners & Waterfalls ----------------

func _pick_wall_bay(theme: String, bay_idx: int) -> String:
	var r := _rng.randf()
	match theme:
		"cathedral_nave", "sanctum_descent", "guardian_keep":
			if r < 0.34:
				return "GothicRoseWall"
			if r < 0.62:
				return "CastleWindowWall"
			if r < 0.78:
				return "BreachedWall"
			return "CastleButtressWall"
		"overgrown_cloister":
			if r < 0.44:
				return "CloisterArcadeWall"
			if r < 0.78:
				return "BreachedWall"
			return "CastleWindowWall"
		"flooded_cistern":
			if r < 0.42:
				return "IronGrateWall"
			if r < 0.68:
				return "BreachedWall"
			if r < 0.85:
				return "CastleButtressWall"
			return "CastleWindowWall"
		"crystalline_incursion":
			if r < 0.42:
				return "BreachedWall"
			if r < 0.68:
				return "CastleWindowWall"
			return "CastleButtressWall"
		"library_study", "guardhouse_armory":
			if r < 0.42:
				return "CastleButtressWall"
			if r < 0.72:
				return "CastleWindowWall"
			if r < 0.88:
				return "GothicRoseWall"
			return "BreachedWall"
		_:
			# gatehouse_entry: dramatic mix of battlements, Gothic window, and open cliff breach!
			if bay_idx == 1:
				return "BreachedWall"
			if r < 0.38:
				return "CastleWindowWall"
			if r < 0.68:
				return "CastleButtressWall"
			return "CloisterArcadeWall"


func _build_side(index: int, rect: Rect2, dir: Vector2i) -> void:
	var along_x := dir.y != 0
	var from := rect.position.x if along_x else rect.position.y
	var to := rect.end.x if along_x else rect.end.y
	var edge: float
	if along_x:
		edge = rect.end.y if dir.y > 0 else rect.position.y
	else:
		edge = rect.end.x if dir.x > 0 else rect.position.x
	var outward := float(dir.x + dir.y)
	var is_high := outward < 0.0
	var theme: String = _themes[index]

	var door := INF
	var door_is_bridge := true
	for link in _links:
		if (link["a"] == index and link["dir"] == dir) or (link["b"] == index and link["dir"] == -dir):
			door = link["line"]
			door_is_bridge = bool(link["is_bridge"])

	var wall_spans: Array[Vector2] = [Vector2(from - 0.45, to + 0.45)]
	var rail_spans: Array[Vector2] = [Vector2(from, to)]
	if door != INF:
		wall_spans = [Vector2(from - 0.45, door - BRIDGE_HALF_WIDTH), Vector2(door + BRIDGE_HALF_WIDTH, to + 0.45)]
		rail_spans = [Vector2(from, door - LANE_HALF), Vector2(door + LANE_HALF, to)]
		if door_is_bridge:
			for side: float in [-1.0, 1.0]:
				var pos := _on_side(along_x, door + side * 3.95, edge + outward * 0.2, -2.6)
				_place_prop("CliffLedge", pos, 90.0 if along_x else 0.0)

	for span in rail_spans:
		if span.y - span.x < 0.2:
			continue
		_add_collider(
			_on_side(along_x, (span.x + span.y) * 0.5, edge, 1.5),
			_side_size(along_x, span.y - span.x, 0.5, 3.0), StratumFloor.LAYER_RAIL
		)

	var shafts_on_wall := 0
	var leaks_on_wall := 0
	var banners_on_wall := 0
	var wall_yaw := 0.0 if along_x else 90.0

	for span in wall_spans:
		var span_len := span.y - span.x
		if span_len < 0.6:
			continue
		if is_high:
			var pieces := maxi(1, roundi(span_len / WALL_BAY_WIDTH))
			var seg_len := span_len / pieces
			for i in range(pieces):
				var mid := span.x + seg_len * (i + 0.5)
				var base_pos := _on_side(along_x, mid, edge + outward * 0.35, 0.0)
				var scale_x := seg_len / WALL_BAY_WIDTH
				var bay_prop := _pick_wall_bay(theme, i)
				# 1 Cracked Secret Wall per floor on a room >= 1 North/West solid bay!
				if index >= 1 and _secret_walls_placed < 1 and bay_prop == "CastleButtressWall" and _rng.randf() < 0.35:
					_secret_walls_placed += 1
					_place_secret_wall(base_pos, wall_yaw, along_x, seg_len, edge, outward, mid)
					continue

				_place_prop_scaled(bay_prop, base_pos, wall_yaw, Vector3(scale_x, 1.0, 1.0))

				var col_h := 1.2 if bay_prop == "BreachedWall" else HIGH_WALL
				var col_pos := _on_side(along_x, mid, edge + outward * 0.35, col_h * 0.5)
				_add_collider(col_pos, _side_size(along_x, seg_len, 0.95, col_h), StratumFloor.LAYER_SOLID)

				# Shattered overhead stone vault ribs springing inward from cathedral & keep bays!
				if theme in ["cathedral_nave", "sanctum_descent", "guardian_keep", "library_study"] and i % 2 == 0 and bay_prop != "BreachedWall":
					var rib_pos := _on_side(along_x, mid - seg_len * 0.42, edge - outward * 0.08, 0.0)
					_place_prop("VaultRibArch", rib_pos, wall_yaw)

				# Pale overcast sky-light shafts pouring inward through open arches, rose windows & breaches!
				var is_open := bay_prop in ["BreachedWall", "CastleWindowWall", "GothicRoseWall", "CloisterArcadeWall"]
				if is_open and shafts_on_wall < 1 and _rng.randf() < 0.62:
					shafts_on_wall += 1
					var shaft := RuinWater.create_sky_shaft(wall_yaw, minf(2.7, seg_len * 0.72))
					shaft.position = _on_side(along_x, mid, edge + outward * 0.1, 0.0)
					_floor.add_child(shaft)

				# Tattered crimson / slate medieval castle banners hanging from solid stone walls!
				var bay_has_banner := false
				if bay_prop == "CastleButtressWall" and banners_on_wall < 1 and theme in ["gatehouse_entry", "cathedral_nave", "guardhouse_armory", "library_study", "sanctum_descent", "guardian_keep"] and _rng.randf() < 0.70:
					banners_on_wall += 1
					bay_has_banner = true
					var b_name := "TatteredBannerSlate" if theme == "guardhouse_armory" or _rng.randf() < 0.35 else "TatteredBanner"
					var b_pos := _on_side(along_x, mid, edge - outward * 0.16, 0.0)
					_place_prop(b_name, b_pos, wall_yaw)

				# Cascading ivy vines over walls that have a solid upper crown (never floating in a breach gap!)
				if bay_prop != "BreachedWall" and _rng.randf() < (0.72 if theme in ["overgrown_cloister", "flooded_cistern"] else 0.48):
					var vine_pos := _on_side(along_x, mid, edge - outward * 0.12, 0.0)
					_place_prop_scaled("OvergrownVines", vine_pos, wall_yaw, Vector3(scale_x * 0.92, 1.0, 1.0))
				elif bay_prop == "BreachedWall" and _rng.randf() < 0.75:
					var sill_fern := _on_side(along_x, mid + _rng.randf_range(-0.7, 0.7), edge - outward * 0.45, 0.0)
					var fsc := _rng.randf_range(0.85, 1.35)
					_place_prop_scaled("MossyFernClump", sill_fern, _rng.randf_range(0.0, 360.0), Vector3(fsc, fsc, fsc))

				# Leaking aqueduct water spout OR water gushing straight through an IronGrateWall!
				var max_leaks := 2 if theme == "flooded_cistern" else 1
				var leak_chance := 0.90 if theme in ["flooded_cistern", "gatehouse_entry"] else 0.38
				var can_leak := (not bay_has_banner) and (bay_prop in ["CastleButtressWall", "IronGrateWall"] or (bay_prop == "BreachedWall" and leaks_on_wall == 0))
				if can_leak and leaks_on_wall < max_leaks and _rng.randf() < leak_chance:
					leaks_on_wall += 1
					var spout_y := 1.65 if bay_prop == "IronGrateWall" else (_rng.randf_range(2.45, 3.05) if bay_prop == "CastleButtressWall" else _rng.randf_range(1.65, 2.15))
					if bay_prop != "IronGrateWall":
						var spout_pos := _on_side(along_x, mid, edge - outward * 0.08, spout_y)
						_place_prop("WallWaterSpout", spout_pos, wall_yaw)
					var leak := RuinWater.create_wall_leak(spout_y - 0.14, wall_yaw)
					leak.position = _on_side(along_x, mid, edge - outward * 0.05, 0.0)
					_floor.add_child(leak)
					# Lush marsh reeds & ferns thriving right beside the falling water!
					var r_off := _on_side(along_x, mid + _rng.randf_range(-0.85, 0.85), edge - outward * 0.78, 0.0)
					_place_prop("RuinReeds" if _rng.randf() < 0.65 else "MossyFernClump", r_off, _rng.randf_range(0.0, 360.0))

				# Delicate cobwebs tucked into upper wall corners & quiet stone recesses!
				if bay_prop in ["CastleButtressWall", "IronGrateWall", "CastleWindowWall"] and _rng.randf() < (0.68 if theme in ["library_study", "crystalline_incursion", "cathedral_nave"] else 0.38):
					var web := RuinWater.create_cobweb(_rng.randf_range(1.15, 1.65), wall_yaw + _rng.randf_range(-24.0, 24.0), 14.0)
					web.position = _on_side(along_x, mid + _rng.randf_range(-1.1, 1.1), edge - outward * 0.34, _rng.randf_range(2.45, 3.25))
					_floor.add_child(web)
		else:
			# Camera-facing South / East edges: low ruined stepped curbs (<= 0.72m so sightlines stay crisp!)
			var pieces := maxi(1, roundi(span_len / 3.2))
			var seg_len := span_len / pieces
			for i in range(pieces):
				var mid := span.x + seg_len * (i + 0.5)
				var height := _rng.randf_range(0.24, 0.38) if _rng.randf() < 0.38 else _rng.randf_range(0.54, 0.72)
				var pos := _on_side(along_x, mid, edge + outward * 0.30, (height - 0.3) * 0.5)
				var size := _side_size(along_x, seg_len - 0.06, 0.88, height + 0.3)
				_add_box(pos, size, _damp_stone if _rng.randf() < 0.38 else _stone)
				_add_collider(pos, size, StratumFloor.LAYER_SOLID)


func _on_side(along_x: bool, along: float, across: float, y: float) -> Vector3:
	return Vector3(along, y, across) if along_x else Vector3(across, y, along)


func _side_size(along_x: bool, length: float, thickness: float, height: float) -> Vector3:
	return Vector3(length, height, thickness) if along_x else Vector3(thickness, height, length)


func _build_link(link: Dictionary) -> void:
	var bridge := _floor.bridges[_links.find(link)]
	var center: Vector3 = bridge["center"]
	var along_x: bool = bridge["along_x"]
	var is_bridge: bool = bool(link["is_bridge"])
	var gap: float = float(link["gap"])
	var solid := StratumFloor.LAYER_SOLID

	if is_bridge:
		_place_prop("CliffBridge", center, 0.0 if along_x else 90.0)
		_add_collider(
			center + Vector3(0.0, -0.5, 0.0), _side_size(along_x, BRIDGE_LENGTH, BRIDGE_HALF_WIDTH * 2.0, 1.0), solid
		)
		for side: float in [-2.02, 2.02]:
			var offset := Vector3(0.0, 1.5, side) if along_x else Vector3(side, 1.5, 0.0)
			_add_collider(center + offset, _side_size(along_x, BRIDGE_LENGTH, 0.56, 3.0), StratumFloor.LAYER_RAIL)
	else:
		_place_prop("CastlePassage", center, 0.0 if along_x else 90.0)
		_add_collider(
			center + Vector3(0.0, -0.5, 0.0), _side_size(along_x, PASSAGE_LENGTH, BRIDGE_HALF_WIDTH * 2.0, 1.0), solid
		)
		for side: float in [-2.04, 2.04]:
			var offset := Vector3(0.0, 1.5, side) if along_x else Vector3(side, 1.5, 0.0)
			_add_collider(center + offset, _side_size(along_x, PASSAGE_LENGTH, 0.62, 3.0), solid)

	var dir: Vector2i = link["dir"]
	var arch := center if not is_bridge else center + Vector3(dir.x, 0.0, dir.y) * (gap * 0.5 + 0.6)
	var arch_yaw := 90.0 if along_x else 0.0
	_place_prop("MegalithArch", arch, arch_yaw)
	for side: float in [-2.15, 2.15]:
		var offset := Vector3(0.0, 1.5, side) if along_x else Vector3(side, 1.5, 0.0)
		_add_collider(arch + offset, Vector3(1.3, 3.0, 1.3), solid)
		_floor.add_prop(arch + offset, 0.8)

	# Raised rusted iron castle portcullis teeth inside half of the interior archways!
	if _rng.randf() < 0.52:
		_place_prop("IronPortcullis", arch, arch_yaw)

	# Lacy cobweb stretched in the upper archway corner!
	if _rng.randf() < 0.65:
		var web := RuinWater.create_cobweb(1.35, arch_yaw, 8.0)
		var side_s := 1.15 if _rng.randf() < 0.5 else -1.15
		var woff := Vector3(0.0, 3.15, side_s) if along_x else Vector3(side_s, 3.15, 0.0)
		web.position = arch + woff
		_floor.add_child(web)

	# Overgrown mossy ferns hugging the archway entrance
	if _rng.randf() < 0.72:
		var side_sign := 1.0 if _rng.randf() < 0.5 else -1.0
		var fern_off := Vector3(0.0, 0.0, side_sign * 1.48) if along_x else Vector3(side_sign * 1.48, 0.0, 0.0)
		_place_prop("MossyFernClump", arch + fern_off, _rng.randf_range(0.0, 360.0))


func _build_descent() -> void:
	var shaft := DescentShaft3D.new()
	shaft.name = "DescentShaft"
	shaft.opening = STAIR_OPENING
	shaft.stone_material = _stone
	shaft.next_floor = 0 if is_final_floor(_floor.floor_number) else _floor.floor_number + 1
	shaft.is_stratum_end = is_final_floor(_floor.floor_number)
	var already_cleared := GameState.delve != null and GameState.delve.is_cleared(GameState.delve.current_ruin_id)
	shaft.sealed = is_guardian_floor(_floor.floor_number) and not already_cleared
	var center := _hole.get_center()
	shaft.position = Vector3(center.x, 0.0, center.y)
	shaft.interact_point = Vector3(center.x, 0.0, _hole.end.y + 0.8)
	_floor.add_child(shaft)
	_floor.descent = shaft
	_add_collider(
		shaft.position + Vector3(0.0, 1.5, 0.0), Vector3(_hole.size.x, 3.0, _hole.size.y), StratumFloor.LAYER_RAIL
	)
	for z: float in [-1.0, 1.0]:
		_floor.add_prop(shaft.position + Vector3(0.0, 0.0, z), 1.9)
	_floor.add_lane(shaft.interact_point, 1.6)
	for side: float in [-2.3, 2.3]:
		_place_brazier(Vector3(center.x + side, 0.0, _hole.end.y - 0.3))


func _build_anchor() -> void:
	var anchor := StratumAnchor3D.new()
	anchor.name = "StratumAnchor"
	anchor.stone_material = _stone
	anchor.position = _floor.get_room_center(_floor.anchor_room)
	anchor.interact_point = anchor.position
	_floor.add_child(anchor)
	_floor.anchor = anchor
	_add_post(anchor.position, 1.2)
	_floor.add_lane(anchor.position + Vector3(0.0, 0.0, 2.0), 1.2)


# --- Theme-Driven Interior Landmarks, Furniture, Giant Crystals & Breakables ----------

func _decorate_room(index: int) -> void:
	var rect: Rect2 = _floor.rooms[index]["rect"]
	var kind: Dictionary = _floor.rooms[index]["kind"]
	var theme: String = _themes[index]
	var center2 := rect.get_center()
	if index == _floor.start_room:
		_floor.add_lane(_floor.get_room_center(index), 2.1)
	elif index == _floor.exit_room and is_guardian_floor(_floor.floor_number):
		_floor.add_lane(_floor.get_room_center(index), 3.4)

	# 1. Architectural Pillars / Colonnades
	if theme == "cathedral_nave" and (rect.size.x > 14.0 or rect.size.y > 14.0):
		var along_x := rect.size.x >= rect.size.y
		var span := rect.size.x if along_x else rect.size.y
		var count := maxi(2, int(span / 4.8))
		for i in range(count):
			var u := (float(i) + 0.5) / float(count)
			var along_v := lerpf(rect.position.x + 2.4, rect.end.x - 2.4, u) if along_x else lerpf(rect.position.y + 2.4, rect.end.y - 2.4, u)
			for side_v: float in [rect.position.y + 2.2, rect.end.y - 2.2] if along_x else [rect.position.x + 2.2, rect.end.x - 2.2]:
				var pt := Vector3(along_v, 0.0, side_v) if along_x else Vector3(side_v, 0.0, along_v)
				if _floor.is_clear_for_spawn(pt, 0.75):
					var p_name := "BrokenPillar" if _rng.randf() < 0.30 else "CarvedPillar"
					_place_prop(p_name, pt, 90.0 * _rng.randi_range(0, 3))
					_add_post(pt, 0.65)
	else:
		var corners: Array[Vector3] = []
		for x: float in [rect.position.x + 2.5, rect.end.x - 2.5]:
			for z: float in [rect.position.y + 2.4, rect.end.y - 2.4]:
				corners.append(Vector3(x, 0.0, z))
		var placed := 0
		var first := _rng.randi_range(0, 3)
		for i in range(4):
			var corner := corners[(first + i) % 4]
			if placed < int(kind["pillars"]) and _floor.is_clear_for_spawn(corner, 0.7):
				var broken_chance := 0.68 if theme in ["flooded_cistern", "overgrown_cloister"] else 0.35
				var p_name := "BrokenPillar" if _rng.randf() < broken_chance else "CarvedPillar"
				_place_prop(p_name, corner, 90.0 * _rng.randi_range(0, 3))
				_add_post(corner, 0.65)
				placed += 1

	# 2. THEME-SPECIFIC LANDMARKS, FURNITURE & GIANT CRYSTAL INCURSIONS!
	match theme:
		"overgrown_cloister":
			# Courtyard centerpiece: twisted ancient dead tree OR overflowing octagonal stone fountain!
			var off := Vector3(center2.x + _rng.randf_range(-1.6, 1.6), 0.0, center2.y + _rng.randf_range(-1.4, 1.4))
			if _floor.is_clear_for_spawn(off, 1.85):
				if _rng.randf() < 0.52:
					_place_prop("RuinedCourtyardTree", off, _rng.randf_range(0.0, 360.0))
					_add_post(off, 0.78)
				else:
					_place_prop("RuinedFountain", off, _rng.randf_range(0.0, 360.0))
					var fw := RuinWater.create_fountain_water()
					fw.position = off
					_floor.add_child(fw)
					_add_post(off, 1.32)
					_place_prop("RuinReeds", off + Vector3(1.25, 0.0, 0.85), _rng.randf_range(0.0, 360.0))
			# Mossy earth patches breaking through courtyard stones
			for i in range(3):
				var mp := Vector3(_rng.randf_range(rect.position.x + 2.2, rect.end.x - 2.2), 0.0, _rng.randf_range(rect.position.y + 2.2, rect.end.y - 2.2))
				_place_prop("MossySoilPatch", mp, _rng.randf_range(0.0, 360.0))
			_try_place_wall_prop(rect, "FallenStatue", 1.5, 1.15, true)

		"cathedral_nave":
			# Ruined dark-oak cathedral pew benches + carved tomb + bookshelf + cobwebs!
			for i in range(2):
				var pspot := _find_wall_spot(rect, 2.2, 1.15)
				if pspot != Vector3.INF and Vector2(pspot.x, pspot.z).distance_to(center2) >= 2.2:
					_place_prop("RuinedPewBench", pspot, 0.0 if _rng.randf() < 0.5 else 90.0)
					_add_post(pspot, 0.88)
			_try_place_wall_prop(rect, "StoneSarcophagus", 1.7, 1.20, true)
			_try_place_high_wall_furniture(rect, "RuinedBookshelf", 0.85)
			_scatter_dust_patches(rect, 2)

		"library_study":
			# Ancient abandoned library: bookshelves lining high walls, tilted study table, pews, dust & cobwebs!
			_try_place_high_wall_furniture(rect, "RuinedBookshelf", 0.85)
			_try_place_high_wall_furniture(rect, "RuinedBookshelf", 0.85)
			var tspot := Vector3(center2.x + _rng.randf_range(-2.2, 2.2), 0.0, center2.y + _rng.randf_range(-1.8, 1.8))
			if Vector2(tspot.x, tspot.z).distance_to(center2) < 1.0:
				tspot.x += 2.4
			if _floor.is_clear_for_spawn(tspot, 1.45):
				_place_prop("RuinedTable", tspot, _rng.randf_range(-18.0, 18.0))
				_add_post(tspot, 0.95)
				var web := RuinWater.create_cobweb(1.05, _rng.randf_range(0.0, 360.0), 22.0)
				web.position = tspot + Vector3(0.4, 0.72, 0.2)
				_floor.add_child(web)
			_try_place_wall_prop(rect, "RuinedPewBench", 1.5, 1.0, true)
			_scatter_dust_patches(rect, 3)

		"guardhouse_armory":
			# Medieval guardhouse: weapon racks against walls, study/map table, jagged broken interior cover!
			_try_place_high_wall_furniture(rect, "WeaponRack", 0.78)
			_try_place_high_wall_furniture(rect, "WeaponRack", 0.78)
			_try_place_wall_prop(rect, "RuinedTable", 1.8, 1.15, true)
			_try_place_interior_partition(rect, center2)
			_scatter_dust_patches(rect, 2)

		"crystalline_incursion":
			# BIGGER CRYSTAL INCURSIONS! Towering 3.5-4.2m glowing crystal monolith bursts + ancient tombs!
			var g_count := 2 if rect.size.x >= 13.0 else 1
			for gi in range(g_count):
				var gspot := _find_wall_spot(rect, 1.65, 1.55)
				if gspot != Vector3.INF:
					_place_giant_crystal(gspot)
			_try_place_wall_prop(rect, "StoneSarcophagus", 1.8, 1.25, true)
			_try_place_wall_prop(rect, "FallenStatue", 1.6, 1.15, true)
			_scatter_dust_patches(rect, 2)

		"flooded_cistern":
			# Flooded ruined aqueduct basin with mossy soil, fallen statue, giant crystal outcrop, and reeds!
			var big_pool := RuinWater.create_puddle(rect.size.x * 0.62, rect.size.y * 0.56)
			big_pool.position = Vector3(center2.x + _rng.randf_range(-1.0, 1.0), 0.0, center2.y + _rng.randf_range(-1.0, 1.0))
			_floor.add_child(big_pool)
			_try_place_wall_prop(rect, "FallenStatue", 1.7, 1.15, true)
			_try_place_interior_partition(rect, center2)
			for ri in range(4):
				var rspot := _find_wall_spot(rect, 1.1, 0.5)
				if rspot != Vector3.INF:
					_place_prop("RuinReeds", rspot, _rng.randf_range(0.0, 360.0))
			for mi in range(2):
				var mp := Vector3(_rng.randf_range(rect.position.x + 2.0, rect.end.x - 2.0), 0.0, _rng.randf_range(rect.position.y + 2.0, rect.end.y - 2.0))
				_place_prop("MossySoilPatch", mp, _rng.randf_range(0.0, 360.0))

		"gatehouse_entry":
			# Memorable arrival courtyard: ancient study table or weapon rack, mossy soil, cobwebs, & 1 starter barrel cache!
			_try_place_high_wall_furniture(rect, "WeaponRack" if _rng.randf() < 0.5 else "RuinedBookshelf", 0.80)
			_try_place_wall_prop(rect, "FallenStatue", 1.55, 1.10, true)
			var mp := Vector3(rect.position.x + 2.4, 0.0, rect.end.y - 2.2)
			_place_prop("MossySoilPatch", mp, _rng.randf_range(0.0, 360.0))
			_scatter_dust_patches(rect, 2)

		"sanctum_descent", "guardian_keep":
			# Grand boss/exit sanctum: massive crystal incursion in far corner, ancient tombs & dusty corners!
			var gspot := _find_wall_spot(rect, 1.8, 1.65)
			if gspot != Vector3.INF:
				_place_giant_crystal(gspot)
			_try_place_wall_prop(rect, "StoneSarcophagus", 1.7, 1.20, true)
			_scatter_dust_patches(rect, 2)

	# 3. Occasional towering GiantCrystalIncursion breaking into non-crystal rooms too (rarely, 22%)!
	if theme not in ["crystalline_incursion", "sanctum_descent", "guardian_keep", "gatehouse_entry"] and _rng.randf() < 0.24:
		var gspot := _find_wall_spot(rect, 1.65, 1.6)
		if gspot != Vector3.INF:
			_place_giant_crystal(gspot)

	# 4. RARE Breakable Barrels & Crates (1 small cache in entry + ~32% of rooms, 1-3 props max!)
	var want_breakables := (index == _floor.start_room) or (theme in ["guardhouse_armory", "library_study"] and _rng.randf() < 0.55) or (_rng.randf() < 0.24)
	if want_breakables:
		_place_breakable_cache(rect, 2 if index == _floor.start_room else _rng.randi_range(1, 3))
		for i in range(_extra_crates):
			_place_breakable_cache(rect, 1)

	# 4b. D1/D2 Strata Shrines (1-2 per floor) & Reliquary Chests (1-2 per floor)!
	if index >= 1 and index != _floor.exit_room and _shrines_placed < 2 and (_shrines_placed == 0 or _rng.randf() < 0.42):
		var sspot := _find_wall_spot(rect, 1.8, 1.4)
		if sspot != Vector3.INF:
			_place_shrine(sspot)
			_shrines_placed += 1
	if index >= 1 and _chests_placed < 2 and (_rng.randf() < 0.45 or (index == _floor.rooms.size() - 1 and _chests_placed == 0)):
		var cspot := _find_wall_spot(rect, 1.4, 1.1)
		if cspot != Vector3.INF:
			_place_chest(cspot, false)
			_chests_placed += 1

	# 5. Shimmering puddles, gnarled roots, ferns & marsh reeds
	var extra_puddles := 3 if theme == "flooded_cistern" else _rng.randi_range(1, 2)
	for i in range(extra_puddles):
		var px := _rng.randf_range(rect.position.x + 2.2, rect.end.x - 2.2)
		var pz := _rng.randf_range(rect.position.y + 2.2, rect.end.y - 2.2)
		var p := RuinWater.create_puddle(_rng.randf_range(2.2, 4.0), _rng.randf_range(1.8, 3.4))
		p.position = Vector3(px, 0.0, pz)
		_floor.add_child(p)

	var root_count := 3 if theme in ["crystalline_incursion", "flooded_cistern", "overgrown_cloister"] else 2
	for i in range(root_count):
		if _rng.randf() < 0.55:
			var rx := _rng.randf_range(rect.position.x + 2.0, rect.end.x - 2.0)
			var rpos := Vector3(rx, 0.0, rect.position.y + 0.12)
			if _floor.is_clear_for_spawn(rpos + Vector3(0.0, 0.0, 0.8), 0.6):
				_place_prop("GnarledRoots", rpos, _rng.randf_range(-18.0, 18.0))
		else:
			var rz := _rng.randf_range(rect.position.y + 2.0, rect.end.y - 2.0)
			var rpos := Vector3(rect.position.x + 0.12, 0.0, rz)
			if _floor.is_clear_for_spawn(rpos + Vector3(0.8, 0.0, 0.0), 0.6):
				_place_prop("GnarledRoots", rpos, 90.0 + _rng.randf_range(-18.0, 18.0))

	var fern_count := _rng.randi_range(5, 8) if theme in ["flooded_cistern", "overgrown_cloister"] else _rng.randi_range(3, 5)
	for i in range(fern_count):
		var fspot := _find_wall_spot(rect, 0.78, 0.45)
		if fspot != Vector3.INF:
			var sc := _rng.randf_range(0.75, 1.35)
			var foliage := "RuinReeds" if (theme == "flooded_cistern" and _rng.randf() < 0.45) else "MossyFernClump"
			_place_prop_scaled(foliage, fspot, _rng.randf_range(0.0, 360.0), Vector3(sc, sc, sc))

	# 6. Quartz clusters, warm flickering iron braziers, and tumbled stone rubble
	for i in range(int(kind["quartz"])):
		var spot := _find_wall_spot(rect, 1.0, 1.1)
		if spot != Vector3.INF:
			_place_crystal(spot)
	var brazier_count := maxi(int(kind["braziers"]), 1 if theme in ["library_study", "cathedral_nave", "guardhouse_armory"] else 0)
	for i in range(brazier_count):
		var spot := _find_wall_spot(rect, 1.4, 1.1)
		if spot != Vector3.INF:
			_place_brazier(spot)
	for i in range(int(kind["rubble"])):
		var spot := _find_wall_spot(rect, 1.1, 0.8)
		if spot != Vector3.INF:
			_place_prop("StoneRubble", spot, _rng.randf_range(0.0, 360.0))

	# 7. Interactive Volatile Crystal Clusters, Wall Sconces, Stratum II Copper Root Props & Spores!
	if _kit2 != null:
		# Volatile exploding crystal hazards in room 1 + ~50% of deeper combat rooms (tactical AoE traps!)
		if index >= 1 and (index == 1 or _rng.randf() < 0.50):
			var vspot := _find_wall_spot(rect, 2.0, 0.95)
			if vspot != Vector3.INF:
				_place_volatile_crystal(vspot)

		# Flickering wrought-iron wall sconces along north/west high walls
		if _rng.randf() < 0.75:
			var sx := _rng.randf_range(rect.position.x + 2.8, rect.end.x - 2.8)
			var sc_pos := Vector3(sx, 2.25, rect.position.y + 0.08)
			_place_prop2("WallSconce", sc_pos, 0.0, Vector3.ONE)
			var scol := Color(0.32, 0.96, 0.66) if _is_stratum2 else Color(1.0, 0.64, 0.24)
			_add_light(sc_pos + Vector3(0.0, 0.35, 0.55), scol, 1.85, 6.8)

		# Stratum II — Copper Root signature industrial aqueduct architecture & glowing fungal colonies!
		if _is_stratum2 or _is_cistern_ruin:
			if _is_stratum2:
				var arch_pos := Vector3(center2.x, 0.0, rect.position.y + 1.55)
				_place_prop2("CopperPipeArch", arch_pos, 0.0, Vector3.ONE)
				var grate := _find_wall_spot(rect, 2.6, 0.65)
				if grate != Vector3.INF:
					_place_prop2("CopperGrateInlay", grate, 0.0, Vector3.ONE)
				var pspot := _find_wall_spot(rect, 1.5, 0.95)
				if pspot != Vector3.INF:
					_place_prop2("CopperConduitPillar", pspot, _rng.randf_range(0.0, 360.0), Vector3.ONE)
					_add_post(pspot, 0.65)
					_add_light(pspot + Vector3(0.0, 2.0, 0.0), Color(0.24, 0.95, 0.66), 2.1, 7.5)
				for fi in range(_rng.randi_range(2, 4)):
					var fsp := _find_wall_spot(rect, 1.0, 0.75)
					if fsp != Vector3.INF:
						var fsc := _rng.randf_range(0.95, 1.45)
						_place_prop2("PhosphorFungusCluster", fsp, _rng.randf_range(0.0, 360.0), Vector3(fsc, fsc, fsc))
						_add_light(fsp + Vector3(0.0, 1.0, 0.0), Color(0.24, 0.96, 0.64), 2.0, 7.0)
			if _rng.randf() < 0.65:
				var sw := _find_wall_spot(rect, 1.8, 1.45)
				if sw != Vector3.INF:
					_place_prop2("SluiceWheel", sw, 0.0 if _rng.randf() < 0.5 else 90.0, Vector3.ONE)
					_add_post(sw, 1.25)
			if _rng.randf() < 0.55:
				var vp := _find_wall_spot(rect, 1.4, 0.85)
				if vp != Vector3.INF:
					_place_prop2("BronzeValvePedestal", vp, _rng.randf_range(0.0, 360.0), Vector3.ONE)
					_add_post(vp, 0.55)

		# Subtle floating glowing dungeon spores (cyan in Stratum I, emerald in Stratum II!)
		if _is_stratum2 or theme in ["crystalline_incursion", "overgrown_cloister", "flooded_cistern"]:
			var sp_col := Color(0.28, 0.96, 0.66) if _is_stratum2 else Color(0.32, 0.88, 1.0)
			var spores := WorldParticles.create_dungeon_spores(sp_col)
			spores.position = Vector3(center2.x, 1.6, center2.y)
			_floor.add_child(spores)


func _try_place_high_wall_furniture(rect: Rect2, prop_name: String, inset: float) -> void:
	for _attempt in range(8):
		var on_north := _rng.randf() < 0.55
		var pos: Vector3
		var yaw: float
		if on_north:
			pos = Vector3(_rng.randf_range(rect.position.x + 2.4, rect.end.x - 2.4), 0.0, rect.position.y + inset)
			yaw = 0.0
		else:
			pos = Vector3(rect.position.x + inset, 0.0, _rng.randf_range(rect.position.y + 2.4, rect.end.y - 2.4))
			yaw = 90.0
		if _floor.is_clear_for_spawn(pos, 1.15):
			_place_prop(prop_name, pos, yaw)
			_add_post(pos, 0.78)
			# Drape a lacy cobweb over old forgotten castle furniture!
			if _rng.randf() < 0.72:
				var web := RuinWater.create_cobweb(1.05, yaw + 18.0, 16.0)
				web.position = pos + Vector3(0.45, 1.85, 0.32) if on_north else pos + Vector3(0.32, 1.85, 0.45)
				_floor.add_child(web)
			return


func _try_place_wall_prop(rect: Rect2, prop_name: String, inset: float, radius: float, random_rot: bool) -> void:
	var spot := _find_wall_spot(rect, inset, radius)
	if spot != Vector3.INF:
		_place_prop(prop_name, spot, _rng.randf_range(0.0, 360.0) if random_rot else 0.0)
		_add_post(spot, radius * 0.76)


func _try_place_interior_partition(rect: Rect2, center2: Vector2) -> void:
	if rect.size.x < 13.5 and rect.size.y < 13.5:
		return
	for _attempt in range(4):
		var px := _rng.randf_range(rect.position.x + 3.2, rect.end.x - 3.2)
		var pz := _rng.randf_range(rect.position.y + 3.0, rect.end.y - 3.0)
		var ppt := Vector3(px, 0.0, pz)
		if Vector2(px, pz).distance_to(center2) >= 2.8 and _floor.is_clear_for_spawn(ppt, 1.85):
			var pyaw := 0.0 if _rng.randf() < 0.5 else 90.0
			_place_prop("RuinedInteriorWall", ppt, pyaw)
			var col_sz := Vector3(2.45, 2.2, 0.85) if pyaw == 0.0 else Vector3(0.85, 2.2, 2.45)
			_add_collider(ppt + Vector3(0.0, 1.1, 0.0), col_sz, StratumFloor.LAYER_SOLID)
			_floor.add_prop(ppt, 1.35)
			return


func _place_breakable_cache(rect: Rect2, count: int) -> void:
	var anchor := _find_wall_spot(rect, 1.35, 1.25)
	if anchor == Vector3.INF:
		return
	var offsets: Array[Vector3] = [Vector3.ZERO, Vector3(0.95, 0.0, 0.25), Vector3(0.25, 0.0, 0.95)]
	for i in range(mini(count, offsets.size())):
		var spot: Vector3 = anchor + offsets[i]
		if not rect.grow(-0.9).has_point(Vector2(spot.x, spot.z)):
			continue
		if not _floor.is_clear_for_spawn(spot, 0.55):
			continue
		var is_barrel := _rng.randf() < 0.62
		var kit_name := "BreakableBarrel" if is_barrel else "BreakableCrate"
		var src := _kit.find_child(kit_name, true, false) as Node3D
		if src == null:
			continue
		var vis := src.duplicate() as Node3D
		vis.rotation_degrees.y = _rng.randf_range(0.0, 360.0)
		var bp := BreakableProp3D.new()
		bp.position = spot
		bp.setup(vis, "barrel" if is_barrel else "crate")
		_floor.add_child(bp)
		_floor.add_prop(spot, 0.52)


func _scatter_dust_patches(rect: Rect2, count: int) -> void:
	for _i in range(count):
		var spot := _find_wall_spot(rect, 1.5, 0.5)
		if spot != Vector3.INF:
			var dp := RuinWater.create_dust_patch(_rng.randf_range(2.2, 3.8), _rng.randf_range(1.8, 3.2))
			dp.position = spot
			_floor.add_child(dp)


func _find_wall_spot(rect: Rect2, inset: float, radius: float) -> Vector3:
	for attempt in range(12):
		var dir := DIRECTIONS[_rng.randi_range(0, 3)]
		var x := _rng.randf_range(rect.position.x + inset, rect.end.x - inset)
		var z := _rng.randf_range(rect.position.y + inset, rect.end.y - inset)
		if dir.x != 0:
			x = rect.end.x - inset if dir.x > 0 else rect.position.x + inset
		else:
			z = rect.end.y - inset if dir.y > 0 else rect.position.y + inset
		var spot := Vector3(x, 0.0, z)
		if _floor.is_clear_for_spawn(spot, radius):
			return spot
	return Vector3.INF


func _place_crystal(pos: Vector3) -> void:
	_place_prop("QuartzCluster", pos, _rng.randf_range(0.0, 360.0))
	_add_post(pos, 0.45)
	var col := Color(0.24, 0.96, 0.64) if _is_stratum2 else Color(0.26, 0.88, 1.0)
	var light := _add_light(pos + Vector3(0.0, 0.85, 0.0), col, 1.75, 6.2)
	light.omni_attenuation = 1.5
	_floor.crystal_lights.append(light)
	var haze := CrystalHaze.create_cluster_haze()
	haze.position = pos + Vector3(0.0, 0.62, 0.0)
	_floor.add_child(haze)


func _place_giant_crystal(pos: Vector3) -> void:
	var sc := _rng.randf_range(0.92, 1.22)
	_place_prop_scaled("GiantCrystalIncursion", pos, _rng.randf_range(0.0, 360.0), Vector3(sc, sc, sc))
	_add_post(pos, 1.15 * sc)
	var col := Color(0.20, 0.96, 0.62) if _is_stratum2 else Color(0.22, 0.90, 1.0)
	var light := _add_light(pos + Vector3(0.0, 1.85, 0.0), col, 2.8, 9.5)
	light.omni_attenuation = 1.35
	_floor.crystal_lights.append(light)
	var haze := CrystalHaze.create_cluster_haze()
	haze.position = pos + Vector3(0.0, 1.55, 0.0)
	haze.scale = Vector3(1.85, 1.85, 1.85)
	_floor.add_child(haze)


func _place_brazier(pos: Vector3) -> void:
	_place_prop("AncientBrazier", pos, 0.0)
	_add_post(pos, 0.45)
	_add_light(pos + Vector3(0.0, 1.45, 0.0), Color(1.0, 0.62, 0.24), 2.8, 8.0).omni_attenuation = 1.4


func _place_shrine(pos: Vector3) -> void:
	var src := _kit.find_child("StrataShrine", true, false) as Node3D
	if src == null:
		return
	var types := ["mending", "fracture", "resonant", "blood_chalk"]
	var kind: String = types[_rng.randi_range(0, types.size() - 1)]
	var shrine := Shrine3D.new()
	shrine.position = pos
	shrine.setup(src.duplicate() as Node3D, kind)
	_floor.add_child(shrine)
	_floor.shrines.append(shrine)
	_floor.extra_interactables.append(shrine)
	_add_post(pos, 0.95)


## Uses its own dice, so a floor keeps its shape whether or not its chests are cursed.
func _curse_chests(run_seed: int) -> void:
	var config: Dictionary = DataLoader.encounters["cursed_chest"]
	if _floor.floor_number < int(config["first_floor"]):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, _floor.floor_number, "cursed_chests"])
	for chest in _floor.chests:
		if rng.randf() < float(config["chance"]) and not chest.is_secret:
			chest.curse()


func _place_chest(pos: Vector3, is_secret: bool) -> TreasureChest3D:
	var closed_src := _kit.find_child("TreasureChestClosed", true, false) as Node3D
	var open_src := _kit.find_child("TreasureChestOpen", true, false) as Node3D
	if closed_src == null or open_src == null:
		return null
	var chest := TreasureChest3D.new()
	chest.position = pos
	chest.setup(closed_src.duplicate() as Node3D, open_src.duplicate() as Node3D, is_secret)
	_floor.add_child(chest)
	_floor.chests.append(chest)
	_floor.extra_interactables.append(chest)
	if not is_secret:
		_add_post(pos, 0.72)
	return chest


func _place_secret_wall(base_pos: Vector3, wall_yaw: float, along_x: bool, seg_len: float, edge: float, outward: float, mid: float) -> void:
	var src := _kit.find_child("CrackedSecretWall", true, false) as Node3D
	if src == null:
		return
	# Hidden reliquary chest revealed right inside the shattered breach when broken by a heavy strike!
	var chest_pos := _on_side(along_x, mid, edge - outward * 0.45, 0.0)
	var chest := _place_chest(chest_pos, true)
	var vis := src.duplicate() as Node3D
	vis.scale = Vector3(seg_len / WALL_BAY_WIDTH, 1.0, 1.0)
	var sw := SecretWall3D.new()
	sw.position = base_pos
	sw.rotation_degrees.y = wall_yaw
	sw.setup(vis, Vector3(seg_len, HIGH_WALL, 0.95), chest)
	_floor.add_child(sw)


# --- Multi-Layered Outdoor Cliffside Castle Vistas ------------------------------------

func _build_exterior_vistas() -> void:
	var placed_vistas: Array[Vector2] = []
	for room in _floor.rooms:
		var rect: Rect2 = room["rect"]
		# 1. Craggy cliffside rock shelves + windswept dead trees right outside breached North/West walls!
		for c_off: Vector2 in [
			Vector2(rect.get_center().x + _rng.randf_range(-2.5, 2.5), rect.position.y - 3.2),
			Vector2(rect.position.x - 3.2, rect.get_center().y + _rng.randf_range(-2.5, 2.5)),
		]:
			if _rng.randf() < 0.55:
				var clear_c := true
				for other in _floor.rooms:
					if (other["rect"] as Rect2).grow(2.2).has_point(c_off):
						clear_c = false
						break
				if clear_c:
					_place_prop("CliffsideOutcrop", Vector3(c_off.x, -0.4, c_off.y), _rng.randf_range(0.0, 360.0))

		# 2. Monumental ruined towers & sweeping outer castle aqueduct walls looming in the canyon mist!
		for idx_side in range(2):
			var offset: Vector2
			var wall_yaw: float
			if idx_side == 0:
				offset = Vector2(rect.get_center().x + _rng.randf_range(-3.5, 3.5), rect.position.y - _rng.randf_range(11.0, 17.5))
				wall_yaw = _rng.randf_range(-16.0, 16.0)
			else:
				offset = Vector2(rect.position.x - _rng.randf_range(11.0, 17.5), rect.get_center().y + _rng.randf_range(-3.5, 3.5))
				wall_yaw = 90.0 + _rng.randf_range(-16.0, 16.0)

			if _rng.randf() > 0.80:
				continue
			var clear := true
			for other in _floor.rooms:
				if (other["rect"] as Rect2).grow(5.8).has_point(offset):
					clear = false
					break
			for prev in placed_vistas:
				if prev.distance_to(offset) < 11.5:
					clear = false
					break
			if not clear:
				continue
			placed_vistas.append(offset)
			var sc := _rng.randf_range(0.85, 1.35)
			var y_off := _rng.randf_range(-5.0, -1.2)
			if _rng.randf() < 0.45:
				_place_prop_scaled("OuterCastleWallSpan", Vector3(offset.x, y_off, offset.y), wall_yaw, Vector3(sc, sc, sc))
			else:
				_place_prop_scaled(
					"DistantRuinedTower",
					Vector3(offset.x, y_off, offset.y),
					_rng.randf_range(0.0, 360.0),
					Vector3(sc, sc * _rng.randf_range(0.95, 1.32), sc)
				)


func _build_abyss() -> void:
	# Leave the abyss open below the cliffside castle so the painted panoramic canyon vista
	# shines cleanly through broken walls, Gothic windows, and chasm drops!
	pass


# --- Node Helpers ---------------------------------------------------------------------

func _add_box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = box
	inst.material_override = mat
	inst.position = pos
	_floor.add_child(inst)


func _add_collider(pos: Vector3, size: Vector3, layer: int) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_add_body(pos, shape, layer)


func _add_post(pos: Vector3, radius: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 3.5
	_add_body(pos + Vector3(0.0, 1.75, 0.0), shape, StratumFloor.LAYER_SOLID)
	_floor.add_prop(pos, radius)


func _add_body(pos: Vector3, shape: Shape3D, layer: int) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	_floor.add_child(body)


func _place_prop(prop: String, pos: Vector3, yaw_degrees: float) -> void:
	_place_prop_scaled(prop, pos, yaw_degrees, Vector3.ONE)


func _place_prop_scaled(prop: String, pos: Vector3, yaw_degrees: float, prop_scale: Vector3) -> void:
	var source := _kit.find_child(prop, true, false) as Node3D
	if source == null:
		push_error("StratumGenerator: kit has no '%s'" % prop)
		return
	var copy := source.duplicate() as Node3D
	copy.position = pos
	copy.rotation_degrees.y = yaw_degrees
	copy.scale = prop_scale
	_floor.add_child(copy)


func _place_prop2(prop: String, pos: Vector3, yaw_degrees: float, prop_scale: Vector3) -> void:
	if _kit2 == null:
		return
	var source := _kit2.find_child(prop, true, false) as Node3D
	if source == null:
		return
	var copy := source.duplicate() as Node3D
	copy.position = pos
	copy.rotation_degrees.y = yaw_degrees
	copy.scale = prop_scale
	_floor.add_child(copy)


func _place_volatile_crystal(pos: Vector3) -> void:
	if _kit2 == null:
		return
	var src := _kit2.find_child("VolatileCrystalNode", true, false) as Node3D
	if src == null:
		return
	var vis := src.duplicate() as Node3D
	vis.rotation_degrees.y = _rng.randf_range(0.0, 360.0)
	var vc := VolatileCrystal3D.new()
	vc.position = pos
	vc.setup_volatile(vis, _floor.floor_number)
	_floor.add_child(vc)
	_floor.add_prop(pos, 0.65)


func _add_light(pos: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.position = pos
	_floor.add_child(light)
	return light

class_name WorldMapModal
extends Control
## Full-screen paused map overlay. Opens from the minimap tap (or M key).
## Overworld view: zones, passes, landmarks, ruin portals with status.
## Dungeon view: full-floor room graph with discovered rooms, bridges, icons.

signal closed

var _dim: ColorRect
var _title: Label
var _subtitle: Label
var _map_area: Control
var _close_btn: Button
var _floor_map: StratumFloor
var _player: Node3D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func _build_ui() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.01, 0.015, 0.025, 0.88)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	var frame := PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 22.0
	frame.offset_right = -22.0
	frame.offset_top = 18.0
	frame.offset_bottom = -18.0
	frame.add_theme_stylebox_override("panel", UiKit.panel_ornate(18.0))
	add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	frame.add_child(vbox)

	# Header row
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	_title = UiKit.heading("MAP", 26, UiKit.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)

	_close_btn = UiKit.button("CLOSE", Vector2(114.0, 44.0), 15)
	_close_btn.pressed.connect(close)
	header.add_child(_close_btn)

	_subtitle = UiKit.label("", 14, UiKit.DIM)
	vbox.add_child(_subtitle)
	vbox.add_child(UiKit.divider())

	# Map drawing area
	_map_area = Control.new()
	_map_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_area.draw.connect(_on_map_draw)
	vbox.add_child(_map_area)


func open(floor_map: StratumFloor, player: Node3D) -> void:
	_floor_map = floor_map
	_player = player
	visible = true
	get_tree().paused = true
	get_tree().quit_on_go_back = false
	_refresh_header()
	_map_area.queue_redraw()


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	get_tree().set_deferred("quit_on_go_back", true)
	closed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		close()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _refresh_header() -> void:
	if _floor_map == null:
		_title.text = "MAP"
		_subtitle.text = ""
		return
	var fn: int = _floor_map.floor_number
	if fn == -1:
		_title.text = "THE PALE SHELF  ·  ATLAS"
		_subtitle.text = "Tap CLOSE or press Escape to return"
	elif fn == -2:
		_title.text = "CHALKHEAD TOWN"
		_subtitle.text = "Settlement — walk north onto The Pale Shelf"
	elif fn == 0:
		_title.text = "CHALKHEAD CAMP"
		_subtitle.text = "Forward base camp"
	else:
		_title.text = GameState.current_stratum_name.to_upper()
		var ruin := DelveTracker.get_ruin_def(GameState.delve.current_ruin_id)
		var next_boss: int = DelveTracker.get_next_boss_floor(GameState.delve.current_ruin_id, fn)
		var sub := "Boss Checkpoint" if _floor_map.anchor != null and fn > 1 else ("Survey Anchor Floor" if fn == 1 else "No Anchor on this floor")
		if next_boss > 0:
			sub += "  ·  Next boss: Floor %d" % next_boss
		else:
			sub += "  ·  Deepest floor of this run"
		_subtitle.text = sub
	_map_area.queue_redraw()


func _on_map_draw() -> void:
	if _floor_map == null:
		return
	var area_size: Vector2 = _map_area.size
	if area_size.x < 10.0 or area_size.y < 10.0:
		return
	var fn: int = _floor_map.floor_number
	if fn == -1:
		_draw_overworld(area_size)
	else:
		_draw_dungeon(area_size)


## --- Overworld view -----------------------------------------------------------------------
func _draw_overworld(area_size: Vector2) -> void:
	# Compute world bounds from zones
	var all_zones: Array[Dictionary] = OverworldBuilder.get_zones()
	var world_bounds := Rect2()
	for z in all_zones:
		var r: Rect2 = z["rect"]
		if world_bounds.size == Vector2.ZERO:
			world_bounds = r
		else:
			world_bounds = world_bounds.merge(r)
	world_bounds = world_bounds.grow(12.0)


	var scale_x: float = area_size.x / world_bounds.size.x
	var scale_y: float = area_size.y / world_bounds.size.y
	var s: float = minf(scale_x, scale_y) * 0.92
	var center := world_bounds.get_center()

	# Helper: world (x,z) -> screen position
	var to_screen := func(wx: float, wz: float) -> Vector2:
		return (Vector2(wx, wz) - center) * s + area_size * 0.5

	# Draw passes (footpaths between zones)
	var passes: Array = OverworldBuilder._passes if OverworldBuilder._passes.size() > 0 else []
	if passes.is_empty():
		passes = DataLoader.pale_shelf.get("passes", [])
	for pass_data in passes:
		var pa: Variant = pass_data.get("a", "")
		var pb: Variant = pass_data.get("b", "")
		var pcenter: Variant = pass_data.get("center", null)
		if pcenter == null:
			continue
		var cx: float = 0.0
		var cz: float = 0.0
		if pcenter is Vector3:
			cx = (pcenter as Vector3).x
			cz = (pcenter as Vector3).z
		elif pcenter is Array and (pcenter as Array).size() >= 2:
			cx = float((pcenter as Array)[0])
			cz = float((pcenter as Array)[1])
		var sp: Vector2 = to_screen.call(cx, cz)
		_map_area.draw_circle(sp, 3.0, Color(0.55, 0.50, 0.40, 0.6))

	# Draw zones (handcrafted + wild)
	for z in all_zones:
		var r: Rect2 = z["rect"]
		var tl: Vector2 = to_screen.call(r.position.x, r.position.y)
		var br: Vector2 = to_screen.call(r.end.x, r.end.y)
		var r2 := Rect2(tl, br - tl)
		var zone_id: String = String(z["id"])
		# Check if the room for this zone is discovered
		var zone_idx: int = -1
		for i in range(all_zones.size()):
			if String(all_zones[i]["id"]) == zone_id:
				zone_idx = i
				break
		var explored: bool = zone_idx >= 0 and _floor_map.discovered_rooms.get(zone_idx, false)
		var fill := Color(0.22, 0.24, 0.20, 0.7) if explored else Color(0.10, 0.11, 0.13, 0.5)
		var border := Color(0.50, 0.48, 0.38, 0.7) if explored else Color(0.25, 0.26, 0.28, 0.4)
		_map_area.draw_rect(r2, fill, true)
		_map_area.draw_rect(r2, border, false, 1.2)
		# Zone name
		var font := ThemeDB.fallback_font
		var zname := String(z.get("name", zone_id))
		var label_pos := r2.get_center() + Vector2(-font.get_string_size(zname, HORIZONTAL_ALIGNMENT_CENTER, -1, 11).x * 0.5, 4.0)
		_map_area.draw_string(font, label_pos, zname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.80, 0.78, 0.70, 0.9) if explored else Color(0.40, 0.42, 0.44, 0.5))

	# Draw landmarks
	for lm in DataLoader.landmarks:
		var lpos: Array = lm["pos"]
		var lscreen: Vector2 = to_screen.call(float(lpos[0]), float(lpos[1]))
		var found: bool = GameState.found_landmarks.has(String(lm["id"]))
		var lcolor := Color(1.0, 0.90, 0.62, 0.95) if found else Color(0.40, 0.40, 0.42, 0.40)
		_map_area.draw_circle(lscreen, 4.5, lcolor)
		if found:
			var lname := String(lm.get("name", lm["id"]))
			var font3 := ThemeDB.fallback_font
			var lls := font3.get_string_size(lname, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
			_map_area.draw_string(font3, lscreen + Vector2(-lls.x * 0.5, 14.0), lname, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.88, 0.65, 0.85))

	# Draw ruin portals with status
	var ruins: Array = DelveTracker.get_ruins()
	for ruin in ruins:
		var rid: String = String(ruin["id"])
		var station_id: String = String(ruin.get("overworld_station", ""))
		if station_id.is_empty():
			continue
		# Find the station position on the overworld
		var station_pos := _find_station_pos(station_id)
		if station_pos.x == 9999.0:
			continue
		var rsp: Vector2 = to_screen.call(station_pos.x, station_pos.z)
		var status: String = "Unscouted"
		if GameState.delve.is_cleared(rid):
			status = "Cleared"
		elif GameState.delve.is_scouted(rid):
			status = "Scouted"
		elif GameState.delve.is_discovered(rid):
			status = "Discovered"
		var scolor := Color(0.36, 0.94, 1.0, 0.98) if status != "Unscouted" else Color(0.50, 0.50, 0.55, 0.50)
		# Diamond shape for ruin portal
		var pts := PackedVector2Array([
			rsp + Vector2(0, -6.0), rsp + Vector2(6.0, 0),
			rsp + Vector2(0, 6.0), rsp + Vector2(-6.0, 0)
		])
		_map_area.draw_colored_polygon(pts, scolor)
		# Ruin name + status + floor range
		var font4 := ThemeDB.fallback_font
		var rname := String(ruin.get("name", rid))
		var rls := font4.get_string_size(rname, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
		_map_area.draw_string(font4, rsp + Vector2(-rls.x * 0.5, 16.0), rname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.90, 0.92, 0.95, 0.90))
		var sls := font4.get_string_size(status, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
		_map_area.draw_string(font4, rsp + Vector2(-sls.x * 0.5, 28.0), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, scolor)
		var raw_range: Variant = ruin.get("floor_range", [])
		var range_text := ""
		if raw_range is Array and raw_range.size() == 2:
			range_text = "Floors %d-%d" % [int(raw_range[0]), int(raw_range[1])]
		elif ruin.has("floors"):
			range_text = "%d Floors" % int(ruin["floors"])
		if not range_text.is_empty():
			var frls := font4.get_string_size(range_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 9)
			_map_area.draw_string(font4, rsp + Vector2(-frls.x * 0.5, 38.0), range_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.70, 0.72, 0.75, 0.75))

	# Draw player marker
	if is_instance_valid(_player):
		var pp: Vector2 = to_screen.call(_player.global_position.x, _player.global_position.z)
		_map_area.draw_circle(pp, 5.0, Color(1.0, 0.95, 0.78, 1.0))
		_map_area.draw_circle(pp, 3.0, Color(1.0, 0.85, 0.40, 1.0))


## Find the world position of a camp station by id.
func _find_station_pos(station_id: String) -> Vector3:
	if _floor_map == null:
		return Vector3(9999.0, 0.0, 9999.0)
	for ex in _floor_map.extra_interactables:
		if ex is CampStation3D:
			var cs := ex as CampStation3D
			if cs.station_id == station_id:
				return cs.global_position
	return Vector3(9999.0, 0.0, 9999.0)


## --- Dungeon view --------------------------------------------------------------------------
func _draw_dungeon(area_size: Vector2) -> void:
	if _floor_map == null or _floor_map.rooms.is_empty():
		return

	# Compute bounds
	var bounds := _floor_map.rooms[0]["rect"] as Rect2
	for room in _floor_map.rooms:
		bounds = bounds.merge(room["rect"])
	bounds = bounds.grow(5.0)

	var scale_x: float = area_size.x / bounds.size.x
	var scale_y: float = area_size.y / bounds.size.y
	var s: float = minf(scale_x, scale_y) * 0.90
	var center := bounds.get_center()

	var to_screen := func(wx: float, wz: float) -> Vector2:
		return (Vector2(wx, wz) - center) * s + area_size * 0.5

	# Draw bridges first (behind rooms)
	for bridge in _floor_map.bridges:
		var ends: Dictionary = bridge["ends"]
		for room_idx: int in ends:
			var other_pts: Array = []
			for other_idx: int in ends:
				if other_idx != room_idx:
					other_pts.append(ends[other_idx])
			if other_pts.is_empty():
				continue
			for op in other_pts:
				var a: Vector3 = ends[room_idx]
				var b: Vector3 = op
				var sa: Vector2 = to_screen.call(a.x, a.z)
				var sb: Vector2 = to_screen.call(b.x, b.z)
				_map_area.draw_line(sa, sb, Color(0.35, 0.33, 0.28, 0.5), 2.0)

	# Draw rooms
	for i in range(_floor_map.rooms.size()):
		var room_rect: Rect2 = _floor_map.rooms[i]["rect"]
		var discovered: bool = _floor_map.discovered_rooms.get(i, false)
		var tl: Vector2 = to_screen.call(room_rect.position.x, room_rect.position.y)
		var br: Vector2 = to_screen.call(room_rect.end.x, room_rect.end.y)
		var r := Rect2(tl, br - tl)
		var fill := Color(0.22, 0.20, 0.18, 0.80) if discovered else Color(0.08, 0.08, 0.10, 0.30)
		var border := Color(0.60, 0.55, 0.42, 0.7) if discovered else Color(0.25, 0.25, 0.28, 0.25)
		_map_area.draw_rect(r, fill, true)
		_map_area.draw_rect(r, border, false, 1.5)

		# Room label for discovered rooms
		if discovered:
			var font := ThemeDB.fallback_font
			var kind: Dictionary = _floor_map.rooms[i].get("kind", {})
			var kind_id: String = String(kind.get("id", ""))
			var label := ""
			if i == _floor_map.start_room:
				label = "START"
			elif i == _floor_map.exit_room:
				label = "DESCENT"
			elif i == _floor_map.anchor_room and _floor_map.anchor != null:
				label = "ANCHOR"
			elif is_instance_valid(_floor_map.guardian) and _floor_map.guardian is StratumGuardian3D:
				var g_room: int = _floor_map.area_at(_floor_map.guardian.global_position)
				if g_room == i:
					label = "BOSS"
			if not label.is_empty():
				var lls := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
				_map_area.draw_string(font, r.get_center() + Vector2(-lls.x * 0.5, 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.90, 0.85, 0.70, 0.90))

	# Draw shrines
	for shrine in _floor_map.shrines:
		if is_instance_valid(shrine) and not shrine.used:
			var sh_room: int = _floor_map.area_at(shrine.global_position)
			if _floor_map.discovered_rooms.get(sh_room, false):
				var sp: Vector2 = to_screen.call(shrine.global_position.x, shrine.global_position.z)
				_map_area.draw_circle(sp, 4.0, Color(0.75, 0.48, 1.0, 0.95))

	# Draw chests
	for chest in _floor_map.chests:
		if is_instance_valid(chest) and chest.visible and not chest.opened:
			var ch_room: int = _floor_map.area_at(chest.global_position)
			if _floor_map.discovered_rooms.get(ch_room, false):
				var cp: Vector2 = to_screen.call(chest.global_position.x, chest.global_position.z)
				_map_area.draw_rect(Rect2(cp - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color(1.0, 0.80, 0.30, 0.95), true)

	# Draw anchor
	if _floor_map.anchor != null and _floor_map.discovered_rooms.get(_floor_map.anchor_room, false):
		var ap: Vector2 = to_screen.call(_floor_map.anchor.global_position.x, _floor_map.anchor.global_position.z)
		var pts := PackedVector2Array([
			ap + Vector2(0, -5.0), ap + Vector2(5.0, 0),
			ap + Vector2(0, 5.0), ap + Vector2(-5.0, 0)
		])
		_map_area.draw_colored_polygon(pts, Color(0.36, 0.90, 1.0, 0.96))

	# Draw descent
	if _floor_map.descent != null and _floor_map.discovered_rooms.get(_floor_map.exit_room, false):
		var dp: Vector2 = to_screen.call(_floor_map.descent.global_position.x, _floor_map.descent.global_position.z)
		_map_area.draw_rect(Rect2(dp - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Color(1.0, 0.76, 0.28, 0.96), true)

	# Draw player
	if is_instance_valid(_player):
		var pp: Vector2 = to_screen.call(_player.global_position.x, _player.global_position.z)
		var fwd := Vector2(0.0, -1.0)
		var f3: Variant = _player.get("facing_dir")
		if f3 is Vector3 and Vector2(f3.x, f3.z).length() > 0.05:
			fwd = Vector2(f3.x, f3.z).normalized()
		var right := Vector2(-fwd.y, fwd.x)
		var tri := PackedVector2Array([
			pp + fwd * 6.0,
			pp - fwd * 4.0 + right * 4.0,
			pp - fwd * 4.0 - right * 4.0,
		])
		_map_area.draw_colored_polygon(tri, Color(1.0, 0.95, 0.78, 1.0))

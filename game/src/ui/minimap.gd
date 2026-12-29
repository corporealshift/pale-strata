extends Control
class_name DungeonMinimap
## Translucent Diablo-style fog-of-war minimap. Tracks discovered rooms, bridges,
## Stratum Anchor, Descent Stairs, Shrines, Chests, and player facing chevron.

const LOCAL_VIEW := Vector2(150.0, 106.0)

var floor_map: StratumFloor
var player: Node3D
var expanded: bool = false

var _update_accum: float = 0.0
var _bounds := Rect2()
## The part of the world being shown
var _view := Rect2()


func _ready() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(178.0, 134.0)
	size = Vector2(178.0, 134.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_floor(new_floor: StratumFloor, p_player: Node3D) -> void:
	floor_map = new_floor
	player = p_player
	if floor_map != null and not floor_map.rooms.is_empty():
		_bounds = floor_map.rooms[0]["rect"]
		for r in floor_map.rooms:
			_bounds = _bounds.merge(r["rect"])
		_bounds = _bounds.grow(4.5)
		_reveal_around_player()
	queue_redraw()


func toggle_expanded() -> void:
	expanded = not expanded
	var target := (Vector2(420.0, 330.0) if floor_map != null and floor_map.floor_number == -1 else Vector2(300.0, 224.0)) if expanded else Vector2(178.0, 134.0)
	custom_minimum_size = target
	size = target
	queue_redraw()


func _process(delta: float) -> void:
	if floor_map == null or not is_instance_valid(player):
		return
	_update_accum += delta
	if _update_accum >= 0.14:
		_update_accum = 0.0
		_reveal_around_player()
		queue_redraw()


func _reveal_around_player() -> void:
	if floor_map == null or not is_instance_valid(player):
		return
	var area := floor_map.area_at(player.global_position)
	if area >= 0 and area < floor_map.rooms.size():
		floor_map.discovered_rooms[area] = true
		# Also softly reveal directly linked neighboring rooms once at doorway
		for b in floor_map.bridges:
			var ends: Dictionary = b["ends"]
			if ends.has(area):
				for other_room: int in ends:
					if other_room != area and player.global_position.distance_to(ends[area]) < 7.5:
						floor_map.discovered_rooms[other_room] = true
	else:
		# Standing on a bridge/passage reveals both rooms it connects
		var b_idx := area - floor_map.rooms.size()
		if b_idx >= 0 and b_idx < floor_map.bridges.size():
			for r_idx: int in floor_map.bridges[b_idx]["ends"]:
				floor_map.discovered_rooms[r_idx] = true


## The Pale Shelf is far too big for the small map, so that shows what is around the player and
## the enlarged one shows everything.
func _update_view() -> void:
	_view = _bounds
	if floor_map.floor_number == -1 and not expanded and is_instance_valid(player):
		var at := Vector2(player.global_position.x, player.global_position.z)
		_view = Rect2(at - LOCAL_VIEW * 0.5, LOCAL_VIEW)


func _world_to_map(wx: float, wz: float) -> Vector2:
	if _view.size.x <= 0.1 or _view.size.y <= 0.1:
		return size * 0.5
	var pad := 14.0
	var avail := size - Vector2(pad * 2.0, pad * 2.0)
	var scale_f := minf(avail.x / _view.size.x, avail.y / _view.size.y)
	var draw_sz := _view.size * scale_f
	var origin := (size - draw_sz) * 0.5
	return origin + Vector2(wx - _view.position.x, wz - _view.position.y) * scale_f


func _draw() -> void:
	# Carved slate & tarnished-brass minimap bezel
	var bg_rect := Rect2(Vector2.ZERO, size)
	draw_rect(bg_rect, Color(0.035, 0.048, 0.072, 0.78), true)
	draw_rect(bg_rect.grow(-1.0), Color(0.10, 0.09, 0.07, 0.95), false, 2.0)
	draw_rect(bg_rect.grow(-2.5), Color(0.68, 0.56, 0.34, 0.88), false, 1.8)
	draw_rect(bg_rect.grow(-5.0), Color(0.36, 0.30, 0.20, 0.55), false, 1.0)
	# Ornate brass corner ticks
	var ccol := Color(0.88, 0.74, 0.46, 0.95)
	for corner: Array in [[0.0, 0.0, 1.0, 1.0], [size.x, 0.0, -1.0, 1.0], [0.0, size.y, 1.0, -1.0], [size.x, size.y, -1.0, -1.0]]:
		var cx := float(corner[0]) + float(corner[2]) * 2.0
		var cy := float(corner[1]) + float(corner[3]) * 2.0
		draw_line(Vector2(cx, cy), Vector2(cx + float(corner[2]) * 10.0, cy), ccol, 2.2)
		draw_line(Vector2(cx, cy), Vector2(cx, cy + float(corner[3]) * 10.0), ccol, 2.2)

	if floor_map == null or floor_map.rooms.is_empty():
		return

	_update_view()
	var pad := 14.0
	var avail := size - Vector2(pad * 2.0, pad * 2.0)
	var scale_f := minf(avail.x / maxf(1.0, _view.size.x), avail.y / maxf(1.0, _view.size.y))

	var is_overworld := floor_map.floor_number == -1

	# Draw discovered bridges/passages first
	for b in floor_map.bridges:
		var any_disc := false
		for r_idx: int in b["ends"]:
			if floor_map.discovered_rooms.get(r_idx, false):
				any_disc = true
		if not any_disc:
			continue
		var br: Rect2 = b["rect"]
		var tl := _world_to_map(br.position.x, br.position.y)
		var r2 := Rect2(tl, br.size * scale_f)
		var b_col := Color(0.50, 0.44, 0.30, 0.72) if is_overworld else Color(0.32, 0.39, 0.48, 0.72)
		draw_rect(r2, b_col, true)

	# Draw discovered rooms / wilderness valleys
	for i in range(floor_map.rooms.size()):
		if not floor_map.discovered_rooms.get(i, false):
			continue
		var rr: Rect2 = floor_map.rooms[i]["rect"]
		var tl := _world_to_map(rr.position.x, rr.position.y)
		var r2 := Rect2(tl, rr.size * scale_f)
		var fill := Color(0.20, 0.25, 0.32, 0.80)
		var border := Color(0.62, 0.68, 0.76, 0.75)
		if is_overworld:
			fill = Color(0.30, 0.34, 0.22, 0.80)
			border = Color(0.76, 0.68, 0.48, 0.65)
		elif floor_map.floor_number == 0:
			fill = Color(0.28, 0.24, 0.19, 0.82)
		elif i == floor_map.exit_room:
			fill = Color(0.26, 0.22, 0.30, 0.85)
		draw_rect(r2, fill, true)
		draw_rect(r2, border, false, 1.2)

	# On the Overworld, draw discovered ruin entrances & Town Gate clearly!
	if is_overworld:
		for landmark: Dictionary in DataLoader.landmarks:
			if GameState.found_landmarks.has(landmark["id"]):
				draw_circle(_world_to_map(landmark["pos"][0], landmark["pos"][1]), 2.6, Color(1.0, 0.90, 0.62, 0.95))
		for ex in floor_map.extra_interactables:
			if ex is CampStation3D:
				var cs := ex as CampStation3D
				var r_idx := floor_map.area_at(cs.global_position)
				if not floor_map.discovered_rooms.get(r_idx, false):
					continue
				var ep := _world_to_map(cs.global_position.x, cs.global_position.z)
				if cs.station_id == "to_town":
					draw_rect(Rect2(ep - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), Color(0.98, 0.84, 0.44, 0.96), true)
				elif cs.station_id == "waystone":
					draw_arc(ep, 3.6, 0.0, TAU, 12, Color(0.66, 0.88, 1.0, 0.95), 1.6)
				elif cs.station_id.begins_with("ruin_"):
					var dpts := PackedVector2Array([ep + Vector2(0, -5.0), ep + Vector2(5.0, 0), ep + Vector2(0, 5.0), ep + Vector2(-5.0, 0)])
					draw_colored_polygon(dpts, Color(0.36, 0.94, 1.0, 0.98))

	# Icons for discovered Shrines, Chests, Anchor, Descent Stairs
	for sh in floor_map.shrines:
		if is_instance_valid(sh) and not sh.used:
			var r_idx := floor_map.area_at(sh.global_position)
			if floor_map.discovered_rooms.get(r_idx, false):
				var p := _world_to_map(sh.global_position.x, sh.global_position.z)
				draw_circle(p, 3.2, Color(0.75, 0.48, 1.0, 0.95))

	for ch in floor_map.chests:
		if is_instance_valid(ch) and ch.visible and not ch.opened:
			var r_idx := floor_map.area_at(ch.global_position)
			if floor_map.discovered_rooms.get(r_idx, false):
				var p := _world_to_map(ch.global_position.x, ch.global_position.z)
				draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), Color(1.0, 0.80, 0.30, 0.95), true)

	# Draw spotted Floor 1 Relics & discovered Delve Task Objects in cyan-gold (never spoil unspotted secrets!)
	for ex in floor_map.extra_interactables:
		if ex is RuinSecret3D and is_instance_valid(ex):
			var rs := ex as RuinSecret3D
			if rs.get_prompt().is_empty():
				continue
			var r_idx := floor_map.area_at(rs.global_position)
			var is_disc: bool = floor_map.discovered_rooms.get(r_idx, false)
			var show_pin := (is_disc and rs.is_task_object) or (not rs.is_task_object and rs.discovered)
			if show_pin:
				var rp := _world_to_map(rs.global_position.x, rs.global_position.z)
				var rpts := PackedVector2Array([rp + Vector2(0, -4.0), rp + Vector2(4.0, 0), rp + Vector2(0, 4.0), rp + Vector2(-4.0, 0)])
				draw_colored_polygon(rpts, Color(0.42, 0.96, 1.0, 0.98))

	if floor_map.anchor != null and floor_map.discovered_rooms.get(floor_map.anchor_room, false):
		var ap := _world_to_map(floor_map.anchor.global_position.x, floor_map.anchor.global_position.z)
		var pts := PackedVector2Array([ap + Vector2(0, -4.5), ap + Vector2(4.5, 0), ap + Vector2(0, 4.5), ap + Vector2(-4.5, 0)])
		draw_colored_polygon(pts, Color(0.36, 0.90, 1.0, 0.96))

	if floor_map.descent != null and floor_map.discovered_rooms.get(floor_map.exit_room, false):
		var dp := _world_to_map(floor_map.descent.global_position.x, floor_map.descent.global_position.z)
		draw_rect(Rect2(dp - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Color(1.0, 0.76, 0.28, 0.96), true)

	# Player position & facing chevron
	if is_instance_valid(player):
		var pp := _world_to_map(player.global_position.x, player.global_position.z)
		var fwd := Vector2(0.0, -1.0)
		var f3: Variant = player.get("facing_dir")
		if f3 is Vector3 and Vector2(f3.x, f3.z).length() > 0.05:
			fwd = Vector2(f3.x, f3.z).normalized()
		var right := Vector2(-fwd.y, fwd.x)
		var tri := PackedVector2Array([
			pp + fwd * 5.5,
			pp - fwd * 3.8 + right * 3.6,
			pp - fwd * 3.8 - right * 3.6,
		])
		draw_colored_polygon(tri, Color(1.0, 0.95, 0.78, 1.0))

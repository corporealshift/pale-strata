class_name FeatTreeCanvas
extends Control
## Draws one class's feat tree and reports taps on it.

signal feat_pressed(perk_id: String)

const COLUMN: float = 236.0
const ROW: float = 104.0
const TOP: float = 104.0
const NODE_SPACING: float = 77.0
const RADIUS: float = 23.0
const TAP_RADIUS: float = 38.0
const TIERS: int = 6
const TAKEN := Color(1.0, 0.80, 0.36)
const OPEN := Color(0.62, 0.68, 0.78)
const LOCKED := Color(0.25, 0.28, 0.34)

## perk id -> centre of its node
var positions: Dictionary = {}
var selected: String = ""

var _class_id: String = ""
var _press_at: Vector2 = Vector2.INF


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS


func setup(class_id: String) -> void:
	_class_id = class_id
	positions = layout(class_id)
	custom_minimum_size = Vector2(COLUMN * DataLoader.get_branches(class_id).size(), TOP + ROW * TIERS - 34.0)


## Branch feats stand under their branch, each as near its parents as the row allows.
## Confluences hang between the branches they join.
static func layout(class_id: String) -> Dictionary:
	var result: Dictionary = {}
	var branches: Array = DataLoader.get_branches(class_id).map(func(branch: Dictionary) -> String: return branch["id"])
	var width := COLUMN * branches.size()
	for tier in range(1, TIERS + 1):
		var y := TOP + ROW * (tier - 1)
		for column in range(branches.size() + 1):
			var branch: String = branches[column] if column < branches.size() else "confluence"
			var middle := COLUMN * (column + 0.5)
			var wanted: Dictionary = {}
			for perk_id: String in DataLoader.perks_by_id:
				var perk: Dictionary = DataLoader.perks_by_id[perk_id]
				if perk["owner_class"] == class_id and perk["branch"] == branch and int(perk["tier"]) == tier:
					var xs: Array = perk["requires_perks"].filter(func(id: String) -> bool: return result.has(id)).map(func(id: String) -> float: return result[id].x)
					wanted[perk_id] = middle if xs.is_empty() else xs.reduce(func(a: float, b: float) -> float: return a + b) / xs.size()
			var row: Array = wanted.keys()
			row.sort_custom(func(a: String, b: String) -> bool: return wanted[a] < wanted[b] or (wanted[a] == wanted[b] and a < b))
			if branch != "confluence":
				for i in range(row.size()):
					result[row[i]] = Vector2(middle + (i - (row.size() - 1) * 0.5) * NODE_SPACING, y)
				continue
			var x := 0.0
			for i in range(row.size()):
				var room_after := (row.size() - 1 - i) * NODE_SPACING * 1.3
				x = clampf(wanted[row[i]], x + NODE_SPACING * (1.3 if i > 0 else 0.6), width - NODE_SPACING * 0.6 - room_after)
				result[row[i]] = Vector2(x, y)
	return result


func get_feat_at(point: Vector2) -> String:
	for perk_id: String in positions:
		if (positions[perk_id] as Vector2).distance_to(point - Vector2(0.0, 8.0)) <= TAP_RADIUS:
			return perk_id
	return ""


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if click.pressed:
		_press_at = click.global_position
	elif _press_at.distance_to(click.global_position) < 14.0:
		var perk_id := get_feat_at(click.position)
		if not perk_id.is_empty():
			feat_pressed.emit(perk_id)


func _draw() -> void:
	var font := get_theme_default_font()
	var branches := DataLoader.get_branches(_class_id)
	for i in range(branches.size()):
		var color := Color(String(branches[i]["color_hex"]))
		var area := Rect2(COLUMN * i + 4.0, 0.0, COLUMN - 8.0, size.y)
		draw_rect(area, Color(color, 0.045))
		draw_rect(Rect2(area.position, Vector2(area.size.x, 4.0)), color)
		_draw_centered(font, String(branches[i]["name"]).to_upper(), COLUMN * (i + 0.5), 28.0, 17, color)
		_draw_centered(font, String(branches[i]["motto"]), COLUMN * (i + 0.5), 48.0, 12, UiKit.DIM)

	for perk_id: String in positions:
		var perk := DataLoader.get_perk_def(perk_id)
		for parent: String in perk["requires_perks"]:
			_draw_link(parent, perk_id, false)
		for parent: String in perk.get("requires_any", []):
			# Many feats share these, so only the ones that matter right now are shown.
			if selected == perk_id or selected == parent or (GameState.get_perk_rank(parent) > 0 and GameState.get_perk_rank(perk_id) > 0):
				_draw_link(parent, perk_id, true)
	for perk_id: String in positions:
		_draw_feat(font, perk_id)


func _draw_link(parent: String, child: String, dashed: bool) -> void:
	var from: Vector2 = positions[parent]
	var to: Vector2 = positions[child]
	var has_parent := GameState.get_perk_rank(parent) > 0
	var color := LOCKED
	if has_parent:
		color = TAKEN if GameState.get_perk_rank(child) > 0 else OPEN
	if selected == child or selected == parent:
		color = color.lightened(0.25)
	elif DataLoader.get_perk_def(parent)["branch"] != DataLoader.get_perk_def(child)["branch"]:
		# Links across branches pass over other feats, so they stay faint until they matter.
		color.a = 0.75 if color == TAKEN else 0.38
	var width := 3.0 if has_parent else 2.0
	if dashed:
		draw_dashed_line(from, to, color, width, 7.0)
	else:
		draw_line(from, to, color, width, true)


func _draw_feat(font: Font, perk_id: String) -> void:
	var perk := DataLoader.get_perk_def(perk_id)
	var center: Vector2 = positions[perk_id]
	var rank := GameState.get_perk_rank(perk_id)
	var max_rank := int(perk["max_rank"])
	var is_open := GameState.get_perk_lock_reason(perk_id).is_empty()
	var branch_color := DataLoader.get_branch_color(perk)
	var border := TAKEN if rank > 0 else (OPEN if is_open else LOCKED)
	var fill := Color(0.10, 0.115, 0.15).lerp(branch_color, 0.42 if rank > 0 else (0.16 if is_open else 0.04))
	var is_keystone: bool = perk.get("keystone", false)
	var corners := 0
	if is_keystone:
		corners = 6
	elif perk["branch"] == "confluence":
		corners = 4
	var radius := RADIUS + (5.0 if corners > 0 else 0.0)

	if selected == perk_id:
		_draw_shape(center, radius + 7.0, corners, Color(1.0, 1.0, 1.0, 0.22))
	elif is_open and rank < max_rank and GameState.unspent_perk_points > 0:
		_draw_shape(center, radius + 5.0, corners, Color(branch_color, 0.30))
	_draw_shape(center, radius + 2.5, corners, border)
	_draw_shape(center, radius, corners, fill)
	if is_keystone:
		_draw_shape(center, radius - 4.0, corners, border)
		_draw_shape(center, radius - 5.5, corners, fill)

	var ink := UiKit.TEXT if rank > 0 or is_open else Color(0.46, 0.48, 0.53)
	_draw_centered(font, get_initials(String(perk["name"])), center.x, center.y + 6.0, 16, ink)
	for i in range(max_rank if max_rank > 1 else 0):
		var pip := center + Vector2((i - (max_rank - 1) * 0.5) * 10.0, radius + 1.0)
		draw_circle(pip, 4.5, Color(0.06, 0.07, 0.10))
		draw_circle(pip, 3.2, TAKEN if i < rank else LOCKED)
	var y := center.y + radius + 17.0
	for line in split_name(String(perk["name"])):
		_draw_centered(font, line, center.x, y, 12, ink)
		y += 13.0


func _draw_shape(center: Vector2, radius: float, corners: int, color: Color) -> void:
	if corners == 0:
		draw_circle(center, radius, color, true, -1.0, true)
		return
	var points: PackedVector2Array = []
	for i in range(corners):
		points.append(center + Vector2.UP.rotated(TAU * i / corners) * radius)
	draw_colored_polygon(points, color)


func _draw_centered(font: Font, text: String, x: float, y: float, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string_outline(font, Vector2(x - width * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0.07, 0.08, 0.11))
	draw_string(font, Vector2(x - width * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


static func get_initials(feat_name: String) -> String:
	var letters := ""
	for word in feat_name.trim_prefix("The ").split(" "):
		if letters.length() < 2 and not word in ["the", "of", "in", "and"]:
			letters += word.left(1).to_upper()
	return letters


## Two lines of about equal length, or one for a short name.
static func split_name(feat_name: String) -> PackedStringArray:
	var words := feat_name.split(" ")
	if words.size() < 2 or feat_name.length() < 11:
		return [feat_name]
	var best: PackedStringArray = []
	for i in range(1, words.size()):
		var lines: PackedStringArray = [" ".join(words.slice(0, i)), " ".join(words.slice(i))]
		if best.is_empty() or maxi(lines[0].length(), lines[1].length()) < maxi(best[0].length(), best[1].length()):
			best = lines
	return best

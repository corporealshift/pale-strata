class_name FeatTreePage
extends HBoxContainer
## FEATS tab: the class's five branches side by side, first tier at the top. Confluence feats sit
## between the branches they join. Tap a feat to read it on the right, and take it there.

signal feat_taken(perk_id: String)

var _tree: FeatTreeCanvas
var _scroll: ScrollContainer
var _points: Label
var _name: Label
var _kind: Label
var _text: RichTextLabel
var _button: Button
var _shown_class: String = ""


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.scroll_deadzone = 10
	add_child(_scroll)
	_tree = FeatTreeCanvas.new()
	_tree.feat_pressed.connect(select)
	_scroll.add_child(_tree)

	var card := PanelContainer.new()
	card.custom_minimum_size.x = 312.0
	var style := UiKit.box(Color(0.09, 0.105, 0.14), Color(0.40, 0.35, 0.24), 2, 10)
	style.set_content_margin_all(14.0)
	card.add_theme_stylebox_override("panel", style)
	add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	_points = UiKit.label("", 16, UiKit.GOLD)
	column.add_child(_points)
	column.add_child(HSeparator.new())
	_name = UiKit.label("", 21, UiKit.TEXT)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_name)
	_kind = UiKit.label("", 13, UiKit.DIM)
	column.add_child(_kind)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.mouse_filter = Control.MOUSE_FILTER_PASS
	_text.add_theme_font_size_override("normal_font_size", 15)
	_text.add_theme_color_override("default_color", UiKit.TEXT)
	column.add_child(_text)
	_button = UiKit.button("", Vector2(0.0, 58.0), 17)
	_button.pressed.connect(_on_take_pressed)
	column.add_child(_button)


func refresh() -> void:
	if _shown_class != GameState.active_class_id:
		_shown_class = GameState.active_class_id
		_tree.setup(_shown_class)
		_scroll.scroll_horizontal = 0
		_scroll.scroll_vertical = 0
		_tree.selected = _tree.positions.keys()[0]
	_tree.queue_redraw()
	_refresh_card()


func select(perk_id: String) -> void:
	_tree.selected = perk_id
	refresh()


func get_selected() -> String:
	return _tree.selected


func _on_take_pressed() -> void:
	if GameState.take_perk(_tree.selected):
		AudioManager.play_sfx("level_up", 0.05, -8.0)
		feat_taken.emit(_tree.selected)
	refresh()


func _refresh_card() -> void:
	var perk := DataLoader.get_perk_def(_tree.selected)
	var rank := GameState.get_perk_rank(_tree.selected)
	var max_rank := int(perk["max_rank"])
	var points := GameState.unspent_perk_points
	_points.text = "%d feat point%s to spend" % [points, "" if points == 1 else "s"]
	_points.modulate.a = 1.0 if points > 0 else 0.55
	_name.text = String(perk["name"])
	var color := DataLoader.get_branch_color(perk)
	_name.add_theme_color_override("font_color", color.lightened(0.25))
	_kind.text = "%s  ·  Rank %d / %d" % [_describe_place(perk), rank, max_rank]

	var lines: PackedStringArray = [String(perk["description"])]
	if not (perk["modifiers"] as Array).is_empty() and (rank > 0 or max_rank > 1):
		lines.append("")
		if rank > 0:
			lines.append(_paint("Now: " + _describe_modifiers(perk, rank), UiKit.GOOD))
		if rank < max_rank:
			lines.append(_paint("Rank %d: " % (rank + 1) + _describe_modifiers(perk, rank + 1), UiKit.DIM))
	var needs := _describe_needs(perk)
	if not needs.is_empty():
		lines.append("")
		lines.append_array(needs)
	_text.text = "\n".join(lines)

	var reason := GameState.get_perk_lock_reason(_tree.selected)
	_button.disabled = not reason.is_empty() or points <= 0
	if not reason.is_empty():
		_button.text = reason
	elif points <= 0:
		_button.text = "No feat points"
	else:
		_button.text = "UNLOCK" if rank == 0 else "RANK UP"
	UiKit.set_highlight(_button, not _button.disabled)


static func _paint(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]


static func _describe_place(perk: Dictionary) -> String:
	if perk.get("keystone", false):
		return "%s keystone" % DataLoader.get_branch_def(perk).get("name", "")
	return "Confluence" if perk["branch"] == "confluence" else String(DataLoader.get_branch_def(perk).get("name", ""))


static func _describe_modifiers(perk: Dictionary, rank: int) -> String:
	var parts: PackedStringArray = []
	for modifier: Dictionary in perk["modifiers"]:
		parts.append(ItemText.describe(ItemText.modifier_id(modifier), float(modifier["value"]) * rank))
	return ", ".join(parts)


## One line per condition, ticked off when it is met.
static func _describe_needs(perk: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = []
	var tick := func(met: bool, text: String) -> void:
		lines.append(_paint(("[b]+[/b] " if met else "[b]-[/b] ") + text, UiKit.GOOD if met else UiKit.BAD))
	if int(perk["min_level"]) > 1:
		tick.call(GameState.character_level >= int(perk["min_level"]), "Level %d" % int(perk["min_level"]))
	for required: String in perk["requires_perks"]:
		tick.call(GameState.get_perk_rank(required) > 0, String(DataLoader.get_perk_def(required)["name"]))
	var options: Array = perk.get("requires_any", [])
	if not options.is_empty():
		var names := options.map(func(id: String) -> String: return String(DataLoader.get_perk_def(id)["name"]))
		tick.call(options.any(func(id: String) -> bool: return GameState.get_perk_rank(id) > 0), "One of: " + ", ".join(names))
	return lines

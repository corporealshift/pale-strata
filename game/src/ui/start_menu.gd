extends CanvasLayer
class_name StartMenu
## Atmospheric dark-fantasy Game Start Menu over the live 3D ruined cliffside backdrop.
## Supports Continue, New Delve (slot picker, then class picker), and Load / Delete across
## 3 save slots.

signal continue_requested(slot: int)
signal new_delve_requested(slot: int, start_at_town: bool, class_id: String)

const PANEL_WIDTH: float = 560.0
const CLASS_PANEL_WIDTH: float = 1120.0
const STAT_BAR_MAX: float = 14.0

var _root: Control
var _main_box: VBoxContainer
var _slots_box: VBoxContainer
var _slots_list: VBoxContainer
var _slots_title: Label
var _continue_btn: Button
var _mode_new: bool = false

var _panel: PanelContainer
var _heading: VBoxContainer
var _class_box: VBoxContainer
var _class_title: Label
var _class_cards: Dictionary = {}
var _begin_btn: Button
var _new_slot: int = 1
var _class_id: String = "delver"


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func open() -> void:
	visible = true
	_show_main()


func close() -> void:
	visible = false


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# Subtle vignette gradient framing the live 3D ruined castle backdrop
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.03, 0.05, 0.56)
	_root.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel := PanelContainer.new()
	_panel = panel
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	panel.add_theme_stylebox_override("panel", UiKit.panel_ornate(26.0))
	center.add_child(panel)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	panel.add_child(stack)

	_heading = VBoxContainer.new()
	_heading.add_theme_constant_override("separation", 6)
	stack.add_child(_heading)

	var crest_tex := UiKit.icon_tex("res://assets/ui/title_crest.png")
	if crest_tex != null:
		var crest := TextureRect.new()
		crest.texture = crest_tex
		crest.custom_minimum_size = Vector2(0.0, 136.0)
		crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_heading.add_child(crest)

	var title := UiKit.heading("PALE STRATA", 42, Color(0.97, 0.90, 0.72))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.add_child(title)

	var sub := UiKit.label("DESCEND THE BURIED LAYERS  ·  ACT I", 13, UiKit.CYAN)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.add_child(sub)

	_heading.add_child(UiKit.divider())

	# Main menu buttons
	_main_box = VBoxContainer.new()
	_main_box.add_theme_constant_override("separation", 12)
	stack.add_child(_main_box)

	_continue_btn = UiKit.button("CONTINUE", Vector2(0.0, 68.0), 19)
	UiKit.set_highlight(_continue_btn, true)
	_continue_btn.pressed.connect(func() -> void:
		var recent := SaveManager.get_most_recent_slot()
		if recent > 0:
			continue_requested.emit(recent)
	)
	_main_box.add_child(_continue_btn)

	var new_btn := UiKit.button("NEW DELVE  (CHALKHEAD TOWN)", Vector2(0.0, 60.0), 17)
	new_btn.pressed.connect(func() -> void:
		_mode_new = true
		_show_slots()
	)
	_main_box.add_child(new_btn)

	var load_btn := UiKit.button("LOAD / MANAGE SAVES", Vector2(0.0, 56.0), 16)
	load_btn.pressed.connect(func() -> void:
		_mode_new = false
		_show_slots()
	)
	_main_box.add_child(load_btn)

	var foot := UiKit.label("3 Classes  ·  3 Save Slots", 13, UiKit.DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main_box.add_child(foot)

	# Save slot picker sub-panel
	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 10)
	_slots_box.visible = false
	stack.add_child(_slots_box)

	_slots_title = UiKit.heading("SELECT SAVE SLOT", 20, UiKit.GOLD)
	_slots_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slots_box.add_child(_slots_title)

	_slots_list = VBoxContainer.new()
	_slots_list.add_theme_constant_override("separation", 8)
	_slots_box.add_child(_slots_list)

	var back_btn := UiKit.button("BACK", Vector2(0.0, 48.0), 15)
	back_btn.pressed.connect(_show_main)
	_slots_box.add_child(back_btn)

	_build_class_picker(stack)


func _show_page(page: Control) -> void:
	for box: Control in [_main_box, _slots_box, _class_box]:
		box.visible = box == page
	_heading.visible = page != _class_box
	_panel.custom_minimum_size.x = CLASS_PANEL_WIDTH if page == _class_box else PANEL_WIDTH
	_panel.reset_size.call_deferred()


func _show_main() -> void:
	_show_page(_main_box)
	var recent := SaveManager.get_most_recent_slot()
	if recent > 0:
		var info := SaveManager.get_slot_summary(recent)
		_continue_btn.visible = true
		_continue_btn.text = "CONTINUE  —  SLOT %d\n%s Lv.%d  ·  %s  ·  %dg" % [
			recent, info["class_name"], info["level"], info["floor_label"], info["gold"]
		]
	else:
		_continue_btn.visible = false


func _show_slots() -> void:
	_show_page(_slots_box)
	_slots_title.text = "CHOOSE SLOT FOR NEW DELVE" if _mode_new else "LOAD SAVED DELVE"
	for c in _slots_list.get_children():
		c.queue_free()

	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		var info := SaveManager.get_slot_summary(slot)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var text := "SLOT %d  —  Empty" % slot
		if not info.is_empty():
			text = "SLOT %d  —  %s Lv.%d  ·  %s  ·  %dg" % [
				slot, info["class_name"], info["level"], info["floor_label"], info["gold"]
			]
		var btn := UiKit.button(text, Vector2(0.0, 58.0), 15)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if _mode_new:
			btn.pressed.connect(_show_classes.bind(slot))
		else:
			btn.disabled = info.is_empty()
			btn.pressed.connect(func() -> void: continue_requested.emit(slot))
		row.add_child(btn)

		if not info.is_empty():
			var del_btn := UiKit.button("DEL", Vector2(72.0, 58.0), 13)
			del_btn.add_theme_color_override("font_color", Color(0.95, 0.45, 0.42))
			del_btn.pressed.connect(func() -> void:
				SaveManager.delete_slot(slot)
				_show_slots()
			)
			row.add_child(del_btn)
		_slots_list.add_child(row)


# --- Class picker ------------------------------------------------------------------------

func _build_class_picker(stack: VBoxContainer) -> void:
	_class_box = VBoxContainer.new()
	_class_box.add_theme_constant_override("separation", 14)
	_class_box.visible = false
	stack.add_child(_class_box)

	_class_title = UiKit.heading("", 22, UiKit.GOLD)
	_class_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_class_box.add_child(_class_title)
	_class_box.add_child(UiKit.divider())

	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 14)
	_class_box.add_child(cards)
	for class_id: String in DataLoader.classes_by_id:
		cards.add_child(_build_class_card(class_id))

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	_class_box.add_child(actions)
	var back := UiKit.button("BACK", Vector2(200.0, 64.0), 16)
	back.pressed.connect(_show_slots)
	actions.add_child(back)
	_begin_btn = UiKit.button("", Vector2(0.0, 64.0), 19)
	_begin_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.set_highlight(_begin_btn, true)
	_begin_btn.pressed.connect(_begin_new_delve)
	actions.add_child(_begin_btn)


## The whole card is one button; its text and bars sit on top and let touches through.
func _build_class_card(class_id: String) -> Button:
	var def := DataLoader.get_class_def(class_id)
	var accent := Color(String(def["accent_hex"]))
	var card := Button.new()
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = Vector2(0.0, 470.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.pressed.connect(_select_class.bind(class_id))
	_class_cards[class_id] = card

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	card.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	margin.add_child(column)

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 12)
	column.add_child(head_row)
	head_row.add_child(UiKit.make_portrait_badge(class_id, String(def["name"]), 84.0, accent))
	var head_text := VBoxContainer.new()
	head_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head_text.add_theme_constant_override("separation", 2)
	head_row.add_child(head_text)
	head_text.add_child(UiKit.heading(String(def["name"]), 26, accent))
	var ep := UiKit.prose(String(def["epithet"]), 13, UiKit.DIM)
	ep.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head_text.add_child(ep)

	var identity := _add_wrapped(column, String(def.get("identity", def["description"])), 14, UiKit.TEXT)
	# Room for four lines, so the stat bars line up across the cards.
	identity.custom_minimum_size.y = 84.0
	for stat: String in GameState.STAT_IDS:
		column.add_child(_build_stat_row(stat, int(def["base_stats"][stat]), accent))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var weapon: Dictionary = DataLoader.item_bases_by_id.get(def.get("starter_weapon", ""), {})
	_add_wrapped(column, "Weapon:  %s" % weapon.get("name", "None"), 15, UiKit.GOLD)
	var skills: PackedStringArray = []
	for skill_id: String in [def["primary_skill"]] + def["starting_skills"]:
		skills.append(String(DataLoader.get_skill_def(skill_id).get("name", skill_id)))
	_add_wrapped(column, "Skills:  %s" % ", ".join(skills), 15, UiKit.TEXT)
	_add_wrapped(column, "  ·  ".join(PackedStringArray(def.get("strengths", []))), 14, accent)
	_ignore_mouse(margin)
	return card


func _build_stat_row(stat: String, value: int, accent: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var caption := UiKit.label(stat.capitalize(), 14, UiKit.DIM)
	caption.custom_minimum_size.x = 86.0
	row.add_child(caption)
	var bar := UiKit.make_bar(accent, Vector2(0.0, 11.0))
	bar.max_value = STAT_BAR_MAX
	bar.value = value
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var number := UiKit.label(str(value), 15, UiKit.TEXT)
	number.custom_minimum_size.x = 24.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	return row


func _add_wrapped(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var line := UiKit.label(text, font_size, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(line)
	return line


func _ignore_mouse(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child is Control:
			_ignore_mouse(child)


func _show_classes(slot: int) -> void:
	_new_slot = slot
	_show_page(_class_box)
	var info := SaveManager.get_slot_summary(slot)
	if info.is_empty():
		_class_title.text = "CHOOSE YOUR CLASS  ·  SLOT %d" % slot
		_class_title.add_theme_color_override("font_color", UiKit.GOLD)
	else:
		_class_title.text = "THIS REPLACES SLOT %d  ·  %s Lv.%d" % [slot, info["class_name"], info["level"]]
		_class_title.add_theme_color_override("font_color", UiKit.BAD)
	_select_class(_class_id)


func _select_class(class_id: String) -> void:
	_class_id = class_id
	for id: String in _class_cards:
		var chosen := id == class_id
		var accent := Color(String(DataLoader.get_class_def(id)["accent_hex"]))
		UiKit.set_button_colors(
			_class_cards[id],
			accent.darkened(0.82) if chosen else Color(0.085, 0.10, 0.13),
			accent if chosen else Color(0.26, 0.28, 0.34)
		)
	_begin_btn.text = "BEGIN AS %s" % String(DataLoader.get_class_def(class_id)["name"]).to_upper()


func _begin_new_delve() -> void:
	# A listener from before the class picker takes two arguments and would reject three. Call
	# it the old way so New Delve still works; it always starts a Delver.
	for connection in new_delve_requested.get_connections():
		var listener: Callable = connection["callable"]
		if listener.get_argument_count() == 2:
			push_warning("StartMenu: the new_delve_requested listener ignores the chosen class")
			listener.call(_new_slot, true)
			return
	new_delve_requested.emit(_new_slot, true, _class_id)

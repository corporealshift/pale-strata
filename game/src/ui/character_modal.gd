extends Control
class_name CharacterModal
## Full-screen touch modal with a Character tab (stat points + perks) and a Loadout tab
## (which 4 unlocked skills sit on the combat bar). Pauses the game while open.

enum Tab { CHARACTER, LOADOUT }

const STAT_BLURBS: Dictionary = {
	"might": "Physical damage",
	"dexterity": "Precision damage, critical chance",
	"resonance": "Harmonic damage, energy and regen",
	"grit": "Maximum health",
}
const TEXT := Color(0.93, 0.90, 0.83)
const DIM := Color(0.64, 0.66, 0.70)
const GOLD := Color(1.0, 0.82, 0.40)

var _tab: Tab = Tab.CHARACTER
var _selected_slot: int = 0
var _pending_perk_id: String = ""

var _title: Label
var _tab_buttons: Dictionary = {}
var _character_page: Control
var _loadout_page: Control

var _points_label: Label
var _stat_values: Dictionary = {}
var _stat_buttons: Dictionary = {}
var _derived_label: Label
var _perk_header: Label
var _perk_cards: Dictionary = {}

var _slot_buttons: Array[Button] = []
var _primary_label: Label
var _loadout_hint: Label
var _skill_cards: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Already in the tree here, so offsets must be reset too or the size stays zero.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func open(tab: Tab) -> void:
	_pending_perk_id = ""
	_selected_slot = maxi(0, GameState.active_skill_slots.find(""))
	_set_hint("Pick a slot, then tap a skill to place it there.", DIM)
	visible = true
	get_tree().paused = true
	# While open, Android Back closes this modal instead of quitting the game.
	get_tree().quit_on_go_back = false
	_show_tab(tab)


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	# Deferred: the same Back press is still being handled and would quit the game.
	get_tree().set_deferred("quit_on_go_back", true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		close()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


# --- Layout ------------------------------------------------------------------------

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.04, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(1080.0, 640.0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var panel_style := _box(Color(0.075, 0.085, 0.11, 0.98), Color(0.42, 0.37, 0.28), 2, 10)
	panel_style.set_content_margin_all(20.0)
	panel.add_theme_stylebox_override("panel", panel_style)
	add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)
	_add_tab_button(header, Tab.CHARACTER, "CHARACTER")
	_add_tab_button(header, Tab.LOADOUT, "LOADOUT")
	_title = _label("", 18, TEXT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(_title)
	var close_btn := _button("CLOSE", Vector2(120.0, 56.0))
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	_character_page = _build_character_page()
	column.add_child(_character_page)
	_loadout_page = _build_loadout_page()
	column.add_child(_loadout_page)


func _add_tab_button(parent: Control, tab: Tab, text: String) -> void:
	var btn := _button(text, Vector2(170.0, 56.0))
	btn.pressed.connect(_show_tab.bind(tab))
	parent.add_child(btn)
	_tab_buttons[tab] = btn


func _build_character_page() -> Control:
	var page := HBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 24)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 430.0
	left.add_theme_constant_override("separation", 10)
	page.add_child(left)
	_points_label = _label("", 18, GOLD)
	left.add_child(_points_label)

	for stat in GameState.STAT_IDS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		left.add_child(row)
		var names := VBoxContainer.new()
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.alignment = BoxContainer.ALIGNMENT_CENTER
		names.add_theme_constant_override("separation", 0)
		names.add_child(_label(stat.capitalize(), 18, TEXT))
		names.add_child(_label(String(STAT_BLURBS[stat]), 13, DIM))
		row.add_child(names)
		var value := _label("", 26, TEXT)
		value.custom_minimum_size.x = 48.0
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		_stat_values[stat] = value
		var plus := _button("+", Vector2(64.0, 60.0), 26)
		plus.pressed.connect(func() -> void:
			GameState.spend_stat_point(stat)
			_refresh()
		)
		row.add_child(plus)
		_stat_buttons[stat] = plus

	_derived_label = _label("", 15, DIM)
	_derived_label.add_theme_constant_override("line_spacing", 6)
	left.add_child(_derived_label)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	page.add_child(right)
	_perk_header = _label("", 18, GOLD)
	right.add_child(_perk_header)

	var list := _scroll_list(right)
	for perk_id: String in DataLoader.perks_by_id:
		if GameState.is_perk_in_pool(perk_id):
			_perk_cards[perk_id] = _add_card(list, _on_perk_pressed.bind(perk_id))
	return page


func _build_loadout_page() -> Control:
	var page := VBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 12)

	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 10)
	page.add_child(slots)
	for i in range(GameState.ACTIVE_SLOT_COUNT):
		var btn := _button("", Vector2(0.0, 76.0))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_slot_pressed.bind(i))
		slots.add_child(btn)
		_slot_buttons.append(btn)

	_primary_label = _label("", 14, DIM)
	page.add_child(_primary_label)
	_loadout_hint = _label("", 16, DIM)
	page.add_child(_loadout_hint)

	var list := _scroll_list(page)
	for skill_id: String in DataLoader.skills_by_id:
		if skill_id != GameState.primary_skill_id:
			_skill_cards[skill_id] = _add_card(list, _on_skill_pressed.bind(skill_id))
	return page


func _scroll_list(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	parent.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	return list


## A name + detail card with one action button. Everything uses MOUSE_FILTER_PASS so a
## finger drag that starts on a card still scrolls the list.
func _add_card(list: Control, action: Callable) -> Dictionary:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var style := _box(Color(0.11, 0.125, 0.16), Color(0.22, 0.24, 0.29), 1, 6)
	style.set_content_margin_all(10.0)
	style.content_margin_right = 18.0
	card.add_theme_stylebox_override("panel", style)
	list.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var texts := VBoxContainer.new()
	texts.mouse_filter = Control.MOUSE_FILTER_PASS
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	row.add_child(texts)
	var name_label := _label("", 17, TEXT)
	texts.add_child(name_label)
	var detail_label := _label("", 14, DIM)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(detail_label)
	var btn := _button("", Vector2(150.0, 56.0))
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(action)
	row.add_child(btn)
	return {"card": card, "name": name_label, "detail": detail_label, "button": btn}


# --- Actions --------------------------------------------------------------------------

func _show_tab(tab: Tab) -> void:
	_tab = tab
	_pending_perk_id = ""
	_refresh()


## Perks are permanent, so the first tap arms the button and the second one confirms.
func _on_perk_pressed(perk_id: String) -> void:
	if _pending_perk_id == perk_id:
		_pending_perk_id = ""
		GameState.take_perk(perk_id)
	else:
		_pending_perk_id = perk_id
	_refresh()


func _on_slot_pressed(slot: int) -> void:
	_selected_slot = slot
	_refresh()


func _on_skill_pressed(skill_id: String) -> void:
	if GameState.equip_skill(_selected_slot, skill_id):
		_set_hint("%s placed in slot %d." % [_skill_name(skill_id), _selected_slot + 1], GOLD)
	_refresh()


# --- Refresh ------------------------------------------------------------------------------

func _refresh() -> void:
	_character_page.visible = _tab == Tab.CHARACTER
	_loadout_page.visible = _tab == Tab.LOADOUT
	for tab: Tab in _tab_buttons:
		_set_highlight(_tab_buttons[tab], tab == _tab)
	_title.text = "%s  ·  Level %d  ·  %d / %d XP" % [
		String(DataLoader.get_class_def(GameState.active_class_id).get("name", "")),
		GameState.character_level, GameState.character_xp, GameState.character_xp_needed,
	]
	if _tab == Tab.CHARACTER:
		_refresh_character()
	else:
		_refresh_loadout()


func _refresh_character() -> void:
	var points := GameState.unspent_stat_points
	_points_label.text = "Stat points: %d" % points
	_points_label.modulate = Color.WHITE if points > 0 else Color(1.0, 1.0, 1.0, 0.55)
	for stat: String in _stat_values:
		_stat_values[stat].text = str(GameState.get_stat(stat))
		_stat_buttons[stat].disabled = points <= 0
	_derived_label.text = "Health %d      Energy %d  (+%.1f / s)\nCritical chance %.1f%%      Critical damage %d%%\n%s damage %d" % [
		roundi(GameState.max_health), roundi(GameState.max_energy), GameState.energy_regen_per_sec,
		GameState.crit_chance * 100.0, roundi(GameState.crit_multiplier * 100.0),
		_skill_name(GameState.primary_skill_id), roundi(GameState.get_skill_damage(GameState.primary_skill_id)),
	]

	var perk_points := GameState.unspent_perk_points
	_perk_header.text = "Perk picks: %d" % perk_points
	_perk_header.modulate = Color.WHITE if perk_points > 0 else Color(1.0, 1.0, 1.0, 0.55)
	for perk_id: String in _perk_cards:
		var perk := DataLoader.get_perk_def(perk_id)
		var card: Dictionary = _perk_cards[perk_id]
		var lock_reason := GameState.get_perk_lock_reason(perk_id)
		var rank := GameState.get_perk_rank(perk_id)
		card["name"].text = "%s   %d / %d" % [String(perk["name"]), rank, int(perk.get("max_rank", 1))]
		card["name"].add_theme_color_override("font_color", GOLD if rank > 0 else TEXT)
		card["detail"].text = String(perk.get("description", ""))
		var btn: Button = card["button"]
		btn.disabled = perk_points <= 0 or not lock_reason.is_empty()
		if not lock_reason.is_empty():
			btn.text = lock_reason
		else:
			btn.text = "CONFIRM" if _pending_perk_id == perk_id else "TAKE"
		_set_highlight(btn, _pending_perk_id == perk_id)


func _refresh_loadout() -> void:
	for i in range(_slot_buttons.size()):
		var slot_skill := GameState.active_skill_slots[i]
		var slot_text := "Empty"
		if not slot_skill.is_empty():
			slot_text = "%s  R%d" % [_skill_name(slot_skill), int(GameState.get_skill_state(slot_skill)["rank"])]
		_slot_buttons[i].text = "SLOT %d\n%s" % [i + 1, slot_text]
		_set_highlight(_slot_buttons[i], i == _selected_slot)
	_primary_label.text = "Primary attack: %s  R%d" % [
		_skill_name(GameState.primary_skill_id),
		int(GameState.get_skill_state(GameState.primary_skill_id)["rank"]),
	]

	for skill_id: String in _skill_cards:
		var card: Dictionary = _skill_cards[skill_id]
		var unlocked := GameState.is_skill_unlocked(skill_id)
		card["card"].visible = unlocked
		if not unlocked:
			continue
		var sdef := DataLoader.get_skill_def(skill_id)
		var state := GameState.get_skill_state(skill_id)
		card["name"].text = "%s   Rank %d   %d / %d XP" % [
			_skill_name(skill_id), int(state["rank"]), int(state["xp"]), int(state["xp_needed"])
		]
		card["name"].add_theme_color_override("font_color", Color(String(sdef.get("color_hex", "#ffffff"))))
		card["detail"].text = "%s  %s\n%d damage  ·  %d energy  ·  %.1fs cooldown" % [
			String(sdef.get("owner_class", "")).capitalize() + ".", String(sdef.get("description", "")),
			roundi(GameState.get_skill_damage(skill_id)), int(sdef.get("energy_cost", 0)),
			GameState.get_skill_cooldown(skill_id),
		]
		var missing := GameState.get_missing_requirements(skill_id)
		var slot := GameState.active_skill_slots.find(skill_id)
		var btn: Button = card["button"]
		btn.disabled = not missing.is_empty() or slot == _selected_slot
		if not missing.is_empty():
			btn.text = "Needs\n%s" % missing.replace(", ", "\n")
		elif slot >= 0:
			btn.text = "IN SLOT %d" % (slot + 1)
		else:
			btn.text = "EQUIP"


# --- Small helpers ----------------------------------------------------------------------------

func _skill_name(skill_id: String) -> String:
	return String(DataLoader.get_skill_def(skill_id).get("name", skill_id))


func _set_hint(text: String, color: Color) -> void:
	_loadout_hint.text = text
	_loadout_hint.add_theme_color_override("font_color", color)


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, min_size: Vector2, font_size: int = 16) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.52, 0.56))
	btn.add_theme_stylebox_override("disabled", _box(Color(0.09, 0.10, 0.125), Color(0.19, 0.20, 0.24), 1, 8))
	_set_highlight(btn, false)
	return btn


func _set_highlight(btn: Button, highlighted: bool) -> void:
	var border := GOLD if highlighted else Color(0.40, 0.43, 0.50)
	var fill := Color(0.27, 0.22, 0.12) if highlighted else Color(0.15, 0.17, 0.215)
	var style := _box(fill, border, 2, 8)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", _box(fill.lightened(0.12), border, 2, 8))


func _box(fill: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style

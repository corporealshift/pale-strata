class_name CodexPage
extends HBoxContainer
## Codex tab: a list on the left (monsters or journals), the selected entry on the right.
## Call setup() with the campaign's CodexTracker, then refresh() whenever the page is shown.

enum Section { BESTIARY, LORE }

const LIST_WIDTH: float = 400.0
const UNKNOWN := "? ? ?"

var _codex: CodexTracker
var _section: Section = Section.BESTIARY
# Section -> the id shown on the right
var _selected: Dictionary = {}

var _section_buttons: Dictionary = {}
var _summary: Label
var _list_scroll: ScrollContainer
var _list: VBoxContainer
var _detail_scroll: ScrollContainer
var _detail: VBoxContainer


func setup(codex: CodexTracker) -> void:
	_codex = codex


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 20)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = LIST_WIDTH
	left.add_theme_constant_override("separation", 10)
	add_child(left)
	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 10)
	left.add_child(toggles)
	for section: Section in [Section.BESTIARY, Section.LORE]:
		var btn := UiKit.button("", Vector2(0.0, 54.0), 16)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_show_section.bind(section))
		toggles.add_child(btn)
		_section_buttons[section] = btn
	_summary = UiKit.label("", 14, UiKit.DIM)
	left.add_child(_summary)
	_list_scroll = _add_scroll(left)
	_list = _add_column(_list_scroll, 8)

	_detail_scroll = _add_scroll(self)
	_detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail = _add_column(_detail_scroll, 10)


func refresh() -> void:
	if _codex == null:
		return
	if not _selected.has(_section):
		_selected[_section] = _get_first_entry()
	if _section == Section.LORE:
		_codex.mark_read(_selected[_section])
	var unread := _codex.get_unread_count()
	_section_buttons[Section.BESTIARY].text = "BESTIARY"
	_section_buttons[Section.LORE].text = "LORE  (%d new)" % unread if unread > 0 else "LORE"
	for section: Section in _section_buttons:
		UiKit.set_highlight(_section_buttons[section], section == _section)
	_clear(_list)
	_clear(_detail)
	if _section == Section.BESTIARY:
		_build_bestiary()
	else:
		_build_lore()


func _show_section(section: Section) -> void:
	_section = section
	_list_scroll.scroll_vertical = 0
	_detail_scroll.scroll_vertical = 0
	refresh()


func _select(id: String) -> void:
	_selected[_section] = id
	_detail_scroll.scroll_vertical = 0
	refresh()


## The first unread journal, or the top of the list.
func _get_first_entry() -> String:
	if _section == Section.BESTIARY:
		return CodexTracker.get_bestiary()[0]["id"]
	var first := ""
	for entry: Dictionary in CodexTracker.get_lore():
		if _codex.is_unread(entry["id"]):
			return entry["id"]
		if first.is_empty() and _codex.is_lore_unlocked(entry["id"]):
			first = entry["id"]
	return first


# --- Bestiary ------------------------------------------------------------------------------

func _build_bestiary() -> void:
	var beasts := CodexTracker.get_bestiary()
	var met := 0
	for beast: Dictionary in beasts:
		var kills := _codex.get_kill_count(beast["id"])
		met += 1 if kills > 0 else 0
		_add_row(
			beast["id"], String(beast["name"]) if kills > 0 else UNKNOWN,
			"%d slain" % kills if kills > 0 else "Not yet fought",
			Color(String(beast["color_hex"])) if kills > 0 else UiKit.DIM
		)
	_summary.text = "%d of %d monsters fought" % [met, beasts.size()]

	var chosen := CodexTracker.get_beast(_selected[Section.BESTIARY])
	var kills := _codex.get_kill_count(chosen["id"])
	if kills == 0:
		_add_text(UNKNOWN, 25, UiKit.DIM)
		_add_text("The Guild has nothing written down. Bring one down and there will be.", 16, UiKit.DIM)
		return
	_add_text(String(chosen["name"]), 25, Color(String(chosen["color_hex"])))
	_add_text("%s  ·  %d slain" % [chosen["title"], kills], 15, UiKit.DIM)
	_add_badges("Weak to", chosen["id"], true)
	_add_badges("Resists", chosen["id"], false)
	_add_section("Habitat", String(chosen["habitat"]))
	_add_section("Field notes", String(chosen["field_notes"]))
	if _codex.is_studied(chosen["id"]):
		_add_section("How to fight it", String(chosen["tactics"]))
	else:
		_add_text(
			"Fight %d more to learn how to beat it." % (int(chosen["study_kills"]) - kills), 15, UiKit.DIM
		)


## Damage types come from the combat table, so the page can never disagree with the fight.
func _add_badges(caption: String, kind: String, weak: bool) -> void:
	var row := HFlowContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	var label := UiKit.label(caption, 15, UiKit.GOOD if weak else UiKit.BAD)
	label.custom_minimum_size.x = 70.0
	row.add_child(label)
	var multipliers: Dictionary = DamageAffinities.ENEMY_MULT[kind]
	for type: String in multipliers:
		var percent := roundi((float(multipliers[type]) - 1.0) * 100.0)
		if (percent > 0) != weak:
			continue
		var badge := PanelContainer.new()
		badge.mouse_filter = Control.MOUSE_FILTER_PASS
		var color := DamageAffinities.get_type_color(type)
		var style := UiKit.box(color.darkened(0.78), color.darkened(0.25), 1, 6)
		style.content_margin_left = 10.0
		style.content_margin_right = 10.0
		style.content_margin_top = 4.0
		style.content_margin_bottom = 4.0
		badge.add_theme_stylebox_override("panel", style)
		badge.add_child(UiKit.label("%s %+d%%" % [DamageAffinities.get_type_label(type), percent], 14, color))
		row.add_child(badge)
	if row.get_child_count() == 1:
		row.add_child(UiKit.label("Nothing", 15, UiKit.DIM))
	_detail.add_child(row)


# --- Lore ----------------------------------------------------------------------------------

func _build_lore() -> void:
	var entries := CodexTracker.get_lore()
	var found := 0
	for entry: Dictionary in entries:
		var known := _codex.is_lore_unlocked(entry["id"])
		if known:
			found += 1
		var note := String(entry["topic"]) if known else String(entry["unlock"]["hint"])
		if _codex.is_unread(entry["id"]):
			note = "NEW  ·  " + note
		_add_row(entry["id"], String(entry["title"]) if known else UNKNOWN, note, UiKit.GOLD if known else UiKit.DIM)
	_summary.text = "%d of %d journals found" % [found, entries.size()]

	var chosen := CodexTracker.get_lore_entry(_selected[Section.LORE])
	if chosen.is_empty():
		_add_text("No journals yet.", 16, UiKit.DIM)
	elif not _codex.is_lore_unlocked(chosen["id"]):
		_add_text(UNKNOWN, 25, UiKit.DIM)
		_add_text("To find this journal: %s." % chosen["unlock"]["hint"], 16, UiKit.TEXT)
	else:
		_add_text(String(chosen["title"]), 25, UiKit.GOLD)
		_add_text("%s  ·  %s" % [chosen["author"], chosen["topic"]], 15, UiKit.DIM)
		_add_text(String(chosen["text"]), 18, UiKit.TEXT)


# --- Building blocks -----------------------------------------------------------------------

func _add_row(id: String, title: String, note: String, color: Color) -> void:
	var btn := UiKit.button("  %s\n  %s" % [title, note], Vector2(0.0, 64.0), 15)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.clip_text = true
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", color)
	btn.add_theme_color_override("font_pressed_color", color)
	# Lets a drag that starts on a row scroll the list.
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	UiKit.set_highlight(btn, id == _selected.get(_section, ""))
	btn.pressed.connect(_select.bind(id))
	_list.add_child(btn)


func _add_section(heading: String, text: String) -> void:
	_add_text(heading, 15, UiKit.GOLD)
	_add_text(text, 17, UiKit.TEXT)


func _add_text(text: String, font_size: int, color: Color) -> void:
	var line := UiKit.label(text, font_size, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(line)


static func _add_scroll(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	parent.add_child(scroll)
	return scroll


static func _add_column(scroll: ScrollContainer, separation: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", separation)
	scroll.add_child(column)
	return column


static func _clear(column: VBoxContainer) -> void:
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()

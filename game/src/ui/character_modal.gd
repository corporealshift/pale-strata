extends Control
class_name CharacterModal
## Upgraded full-screen dark-fantasy touch sheet:
##   - CHARACTER: 3-column sheet (Stat cards, Combat/Affinities Ledger, Perks with rank pips)
##   - SKILLS: Visual 5-slot combat bar diagram + Skill Grimoire with XP bars & damage-type tags
##   - GEAR: Slot-bag inventory & salvage (GearPage)
##   - ENCHANT: Lithic Enchanting & Strata Tonics (EnchantPage)
##   - CRUCIBLE: Lithic Crucible — Fuse, Ascend, Transmute Gear & Brew Elixirs (CruciblePage)
##   - STASH: 24-slot persistent Camp Stash (StashPage)
## Plus SAVE & TITLE shortcut in header. Pauses gameplay while open.

signal title_menu_requested

enum Tab { CHARACTER, FEATS, LOADOUT, GEAR, ENCHANT, CRUCIBLE, STASH, CODEX }

const STAT_META: Dictionary = {
	"might": {"blurb": "Physical & Quake power", "color": Color(0.95, 0.56, 0.30)},
	"dexterity": {"blurb": "Precision & critical chance", "color": Color(0.66, 0.88, 0.44)},
	"resonance": {"blurb": "Harmonic power & energy regen", "color": Color(0.38, 0.88, 0.98)},
	"grit": {"blurb": "Maximum health & guard", "color": Color(0.92, 0.44, 0.44)},
}

var _tab: Tab = Tab.CHARACTER
var _selected_slot: int = 0

var _title: Label
var _tab_buttons: Dictionary = {}
var _character_page: Control
var _feat_page: FeatTreePage
var _loadout_page: Control
var _gear_page: GearPage
var _enchant_page: EnchantPage
var _crucible_page: CruciblePage
var _stash_page: StashPage
var _codex_page: CodexPage

var _xp_bar: ProgressBar
var _xp_label: Label
var _sheet_portrait: TextureRect
var _points_label: Label
var _stat_values: Dictionary = {}
var _stat_buttons: Dictionary = {}
var _ledger_vitals: Label
var _ledger_affinities: Label
var _ledger_buffs: Label
var _feat_button: Button
var _feat_list: Label

var _primary_slot_card: PanelContainer
var _primary_slot_lbl: Label
var _slot_cards: Array[Dictionary] = []
var _clear_slot_btn: Button
var _loadout_hint: Label
var _skill_cards: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func open(tab: Tab) -> void:
	_selected_slot = maxi(0, GameState.active_skill_slots.find(""))
	_set_hint("Tap a slot above, then tap a skill below to equip or swap.", UiKit.DIM)
	visible = true
	get_tree().paused = true
	get_tree().quit_on_go_back = false
	_show_tab(tab)


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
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
	dim.color = Color(0.015, 0.02, 0.035, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(1180.0, 672.0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_stylebox_override("panel", UiKit.panel_ornate(18.0))
	add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	column.add_child(header)
	_add_tab_button(header, Tab.CHARACTER, "HERO")
	_add_tab_button(header, Tab.FEATS, "FEATS")
	_add_tab_button(header, Tab.LOADOUT, "SKILLS")
	_add_tab_button(header, Tab.GEAR, "GEAR")
	_add_tab_button(header, Tab.ENCHANT, "ENCHANT")
	_add_tab_button(header, Tab.CRUCIBLE, "CRUCIBLE")
	_add_tab_button(header, Tab.STASH, "STASH")
	_add_tab_button(header, Tab.CODEX, "CODEX")

	_title = UiKit.heading("", 15, UiKit.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(_title)

	var menu_btn := UiKit.button("MENU", Vector2(82.0, 44.0), 13)
	menu_btn.pressed.connect(func() -> void:
		SaveManager.auto_save()
		close()
		title_menu_requested.emit()
	)
	header.add_child(menu_btn)

	var close_btn := UiKit.button("CLOSE", Vector2(84.0, 44.0), 13)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	column.add_child(UiKit.divider())

	_character_page = _build_character_page()
	column.add_child(_character_page)
	_feat_page = FeatTreePage.new()
	_feat_page.feat_taken.connect(func(_perk_id: String) -> void: SaveManager.auto_save())
	column.add_child(_feat_page)
	_loadout_page = _build_loadout_page()
	column.add_child(_loadout_page)
	_gear_page = GearPage.new()
	column.add_child(_gear_page)
	_enchant_page = EnchantPage.new()
	column.add_child(_enchant_page)
	_crucible_page = CruciblePage.new()
	column.add_child(_crucible_page)
	_stash_page = StashPage.new()
	column.add_child(_stash_page)
	_codex_page = CodexPage.new()
	_codex_page.setup(GameState.codex)
	column.add_child(_codex_page)


func _add_tab_button(parent: Control, tab: Tab, text: String) -> void:
	var btn := UiKit.button(text, Vector2(74.0, 44.0), 12)
	btn.pressed.connect(_show_tab.bind(tab))
	parent.add_child(btn)
	_tab_buttons[tab] = btn


# --- Upgraded 3-Column Character Sheet --------------------------------------------

func _build_character_page() -> Control:
	var page := HBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 16)

	# Column 1: Level XP Bar & 4 Tactile Stat Cards
	var col1 := VBoxContainer.new()
	col1.custom_minimum_size.x = 340.0
	col1.add_theme_constant_override("separation", 8)
	page.add_child(col1)

	var xp_box := _make_subpanel(Color(0.095, 0.11, 0.145), Color(0.32, 0.29, 0.22))
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 10)
	xp_box.add_child(xp_row)

	var p_frame := PanelContainer.new()
	p_frame.custom_minimum_size = Vector2(58.0, 58.0)
	p_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var psb := UiKit.box(Color(0.05, 0.06, 0.08), UiKit.BRASS, 2, 6)
	psb.set_content_margin_all(2.0)
	p_frame.add_theme_stylebox_override("panel", psb)
	_sheet_portrait = TextureRect.new()
	_sheet_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sheet_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	p_frame.add_child(_sheet_portrait)
	xp_row.add_child(p_frame)

	var xp_v := VBoxContainer.new()
	xp_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_v.add_theme_constant_override("separation", 5)
	xp_row.add_child(xp_v)
	_xp_label = UiKit.heading("", 15, UiKit.GOLD)
	xp_v.add_child(_xp_label)
	_xp_bar = _make_bar(Color(0.92, 0.72, 0.28), 12.0)
	xp_v.add_child(_xp_bar)
	col1.add_child(xp_box)

	_points_label = UiKit.label("", 16, UiKit.GOLD)
	col1.add_child(_points_label)

	for stat in GameState.STAT_IDS:
		var meta: Dictionary = STAT_META[stat]
		var card := _make_subpanel(Color(0.095, 0.11, 0.145), (meta["color"] as Color).darkened(0.45))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var stripe := ColorRect.new()
		stripe.custom_minimum_size = Vector2(4.0, 48.0)
		stripe.color = meta["color"]
		row.add_child(stripe)

		var names := VBoxContainer.new()
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.alignment = BoxContainer.ALIGNMENT_CENTER
		names.add_theme_constant_override("separation", 1)
		names.add_child(UiKit.label(stat.capitalize(), 17, UiKit.TEXT))
		names.add_child(UiKit.label(String(meta["blurb"]), 12, UiKit.DIM))
		row.add_child(names)

		var value := UiKit.label("", 22, meta["color"])
		value.custom_minimum_size.x = 68.0
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		_stat_values[stat] = value

		var plus := UiKit.button("+", Vector2(54.0, 50.0), 24)
		plus.pressed.connect(func() -> void:
			GameState.spend_stat_point(stat)
			SaveManager.auto_save()
			_refresh()
		)
		row.add_child(plus)
		_stat_buttons[stat] = plus
		col1.add_child(card)

	# Column 2: Combat Ledger, Damage Type Bonuses & Enemy Matchup Reference
	var col2 := VBoxContainer.new()
	col2.custom_minimum_size.x = 340.0
	col2.add_theme_constant_override("separation", 10)
	page.add_child(col2)

	var v_panel := _make_subpanel(Color(0.09, 0.105, 0.14), Color(0.26, 0.30, 0.38))
	var v_box := VBoxContainer.new()
	v_box.add_theme_constant_override("separation", 6)
	v_panel.add_child(v_box)
	v_box.add_child(UiKit.label("COMBAT PROFILE", 15, UiKit.GOLD))
	_ledger_vitals = UiKit.label("", 14, UiKit.TEXT)
	_ledger_vitals.add_theme_constant_override("line_spacing", 5)
	v_box.add_child(_ledger_vitals)
	col2.add_child(v_panel)

	var a_panel := _make_subpanel(Color(0.09, 0.105, 0.14), Color(0.24, 0.32, 0.38))
	var a_box := VBoxContainer.new()
	a_box.add_theme_constant_override("separation", 6)
	a_panel.add_child(a_box)
	a_box.add_child(UiKit.label("STRATA AFFINITIES & WEAKNESSES", 14, Color(0.48, 0.88, 0.98)))
	_ledger_affinities = UiKit.label("", 13, UiKit.DIM)
	_ledger_affinities.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ledger_affinities.add_theme_constant_override("line_spacing", 4)
	a_box.add_child(_ledger_affinities)
	col2.add_child(a_panel)

	var b_panel := _make_subpanel(Color(0.09, 0.105, 0.14), Color(0.30, 0.27, 0.20))
	var b_box := VBoxContainer.new()
	b_box.add_theme_constant_override("separation", 4)
	b_panel.add_child(b_box)
	b_box.add_child(UiKit.label("ACTIVE BUFFS & CURRENCY", 14, UiKit.GOLD))
	_ledger_buffs = UiKit.label("", 13, UiKit.TEXT)
	_ledger_buffs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ledger_buffs.add_theme_constant_override("line_spacing", 4)
	b_box.add_child(_ledger_buffs)
	col2.add_child(b_panel)

	# Column 3: Feats taken so far, and the way to the tree
	var col3 := VBoxContainer.new()
	col3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col3.add_theme_constant_override("separation", 8)
	page.add_child(col3)
	_feat_button = UiKit.button("", Vector2(0.0, 58.0), 16)
	_feat_button.pressed.connect(_show_tab.bind(Tab.FEATS))
	col3.add_child(_feat_button)
	_feat_list = UiKit.label("", 14, UiKit.TEXT)
	_feat_list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feat_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feat_list.add_theme_constant_override("line_spacing", 5)
	_scroll_list(col3).add_child(_feat_list)
	return page


# --- Upgraded Visual Skill Slots & Grimoire ---------------------------------------

func _build_loadout_page() -> Control:
	var page := VBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)

	# Visual 5-Slot Combat Bar (Primary + Slots 1-4)
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 10)
	page.add_child(bar_row)

	# Primary Attack visual card
	_primary_slot_card = _make_subpanel(Color(0.11, 0.10, 0.08), Color(0.88, 0.64, 0.30))
	_primary_slot_card.custom_minimum_size = Vector2(180.0, 96.0)
	_primary_slot_lbl = UiKit.label("", 13, UiKit.TEXT)
	_primary_slot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_primary_slot_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_primary_slot_card.add_child(_primary_slot_lbl)
	bar_row.add_child(_primary_slot_card)

	_slot_cards.clear()
	for i in range(GameState.ACTIVE_SLOT_COUNT):
		var slot_btn := Button.new()
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_btn.custom_minimum_size = Vector2(0.0, 96.0)
		slot_btn.focus_mode = Control.FOCUS_NONE
		slot_btn.pressed.connect(_on_slot_pressed.bind(i))
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 2)
		var bar_top := ColorRect.new()
		bar_top.custom_minimum_size = Vector2(0.0, 4.0)
		bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var head := UiKit.label("SLOT %d" % (i + 1), 11, UiKit.DIM)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sname := UiKit.label("Empty", 16, UiKit.TEXT)
		sname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sname.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var meta := UiKit.label("", 12, UiKit.DIM)
		meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(bar_top)
		v.add_child(head)
		v.add_child(sname)
		v.add_child(meta)
		slot_btn.add_child(v)
		bar_row.add_child(slot_btn)
		_slot_cards.append({"btn": slot_btn, "stripe": bar_top, "name": sname, "meta": meta})

	var hint_row := HBoxContainer.new()
	hint_row.add_theme_constant_override("separation", 12)
	page.add_child(hint_row)
	_loadout_hint = UiKit.label("", 14, UiKit.DIM)
	_loadout_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_row.add_child(_loadout_hint)
	_clear_slot_btn = UiKit.button("CLEAR SLOT", Vector2(126.0, 40.0), 13)
	_clear_slot_btn.pressed.connect(func() -> void:
		if GameState.clear_skill_slot(_selected_slot):
			SaveManager.auto_save()
			_set_hint("Cleared Slot %d." % (_selected_slot + 1), UiKit.DIM)
			_refresh()
	)
	hint_row.add_child(_clear_slot_btn)

	# Scrollable Skill Grimoire with XP progress bars & affinity matchup badges
	var list := _scroll_list(page)
	for skill_id: String in DataLoader.skills_by_id:
		_skill_cards[skill_id] = _add_skill_card(list, _on_skill_pressed.bind(skill_id))
	return page


func _make_subpanel(_bg: Color, _border: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.card_recessed(10.0))
	return p


func _make_bar(fill_col: Color, h: float) -> ProgressBar:
	return UiKit.make_bar(fill_col, Vector2(0.0, h))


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


func _add_card(list: Control, action: Callable) -> Dictionary:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var style := UiKit.box(Color(0.105, 0.12, 0.155), Color(0.22, 0.24, 0.29), 1, 6)
	style.set_content_margin_all(10.0)
	card.add_theme_stylebox_override("panel", style)
	list.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var texts := VBoxContainer.new()
	texts.mouse_filter = Control.MOUSE_FILTER_PASS
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	row.add_child(texts)
	var name_label := UiKit.label("", 16, UiKit.TEXT)
	texts.add_child(name_label)
	var detail_label := UiKit.label("", 13, UiKit.DIM)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(detail_label)
	var btn := UiKit.button("", Vector2(118.0, 50.0), 13)
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(action)
	row.add_child(btn)
	return {"card": card, "name": name_label, "detail": detail_label, "button": btn}


func _add_skill_card(list: Control, action: Callable) -> Dictionary:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel", UiKit.card_recessed(10.0))
	list.add_child(card)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	var icon_frame := PanelContainer.new()
	icon_frame.custom_minimum_size = Vector2(58.0, 58.0)
	icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var if_sb := UiKit.box(Color(0.05, 0.06, 0.08), UiKit.BRASS, 2, 8)
	if_sb.set_content_margin_all(2.0)
	icon_frame.add_theme_stylebox_override("panel", if_sb)
	var icon_rect := TextureRect.new()
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_frame.add_child(icon_rect)
	row.add_child(icon_frame)

	var stripe := ColorRect.new()
	stripe.custom_minimum_size = Vector2(3.0, 58.0)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe.visible = false
	row.add_child(stripe)

	var texts := VBoxContainer.new()
	texts.mouse_filter = Control.MOUSE_FILTER_PASS
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 3)
	row.add_child(texts)

	var top_line := HBoxContainer.new()
	top_line.mouse_filter = Control.MOUSE_FILTER_PASS
	top_line.add_theme_constant_override("separation", 10)
	texts.add_child(top_line)

	var name_label := UiKit.label("", 16, UiKit.TEXT)
	top_line.add_child(name_label)
	var type_badge := UiKit.label("", 12, UiKit.GOLD)
	top_line.add_child(type_badge)

	var detail_label := UiKit.label("", 13, UiKit.DIM)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(detail_label)

	var xp_bar := _make_bar(Color(0.45, 0.85, 0.95), 6.0)
	texts.add_child(xp_bar)

	# Lithic Rune selector row (3 unlockable behavior-modifying glyphs per skill!)
	var rune_row := HBoxContainer.new()
	rune_row.mouse_filter = Control.MOUSE_FILTER_PASS
	rune_row.add_theme_constant_override("separation", 6)
	texts.add_child(rune_row)

	var rune_desc := UiKit.label("", 12, Color(0.76, 0.84, 0.92))
	rune_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rune_desc.visible = false
	texts.add_child(rune_desc)

	var btn := UiKit.button("", Vector2(142.0, 54.0), 13)
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(action)
	row.add_child(btn)
	return {
		"card": card, "stripe": stripe, "icon": icon_rect, "icon_frame": icon_frame,
		"name": name_label, "badge": type_badge,
		"detail": detail_label, "xp_bar": xp_bar, "rune_row": rune_row,
		"rune_desc": rune_desc, "button": btn,
	}


# --- Actions --------------------------------------------------------------------------

func _show_tab(tab: Tab) -> void:
	var in_hub := GameState.is_safe_hub()
	if not in_hub and (tab == Tab.ENCHANT or tab == Tab.CRUCIBLE or tab == Tab.STASH):
		tab = Tab.GEAR
	_tab = tab
	_gear_page.reset_selection()
	_refresh()


func _on_slot_pressed(slot: int) -> void:
	_selected_slot = slot
	_refresh()


func _on_skill_pressed(skill_id: String) -> void:
	if GameState.equip_skill(_selected_slot, skill_id):
		SaveManager.auto_save()
		_set_hint("%s placed in Slot %d." % [_skill_name(skill_id), _selected_slot + 1], UiKit.GOLD)
	_refresh()


func _on_rune_pressed(skill_id: String, rune_id: String) -> void:
	var cur := GameState.get_equipped_rune_id(skill_id)
	var target := "" if cur == rune_id else rune_id
	if GameState.equip_skill_rune(skill_id, target):
		AudioManager.play_sfx("skill_cast_crystal", 0.06, -5.0)
		SaveManager.auto_save()
		if target.is_empty():
			_set_hint("Removed Lithic Rune from %s." % _skill_name(skill_id), UiKit.DIM)
		else:
			var rdef := DataLoader.get_skill_rune_def(skill_id, target)
			_set_hint(
				"Carved %s into %s!" % [String(rdef.get("name", target)), _skill_name(skill_id)],
				Color(String(rdef.get("color_hex", "#ffd870")))
			)
	else:
		var rdef := DataLoader.get_skill_rune_def(skill_id, rune_id)
		_set_hint(
			"%s unlocks at %s Rank %d." % [
				String(rdef.get("name", rune_id)), _skill_name(skill_id), int(rdef.get("unlock_rank", 2))
			],
			UiKit.BAD
		)
	_refresh()


# --- Refresh ------------------------------------------------------------------------------

func _refresh() -> void:
	var in_hub := GameState.is_safe_hub()
	if not in_hub and (_tab == Tab.ENCHANT or _tab == Tab.CRUCIBLE or _tab == Tab.STASH):
		_tab = Tab.GEAR
	_tab_buttons[Tab.ENCHANT].visible = in_hub
	_tab_buttons[Tab.CRUCIBLE].visible = in_hub
	_tab_buttons[Tab.STASH].visible = in_hub
	_character_page.visible = _tab == Tab.CHARACTER
	_feat_page.visible = _tab == Tab.FEATS
	_loadout_page.visible = _tab == Tab.LOADOUT
	_gear_page.visible = _tab == Tab.GEAR
	_enchant_page.visible = in_hub and _tab == Tab.ENCHANT
	_crucible_page.visible = in_hub and _tab == Tab.CRUCIBLE
	_stash_page.visible = in_hub and _tab == Tab.STASH
	_codex_page.visible = _tab == Tab.CODEX
	for tab: Tab in _tab_buttons:
		UiKit.set_highlight(_tab_buttons[tab], tab == _tab)
	_title.text = "%s · Lv.%d · Slot %d" % [
		String(DataLoader.get_class_def(GameState.active_class_id).get("name", "")),
		GameState.character_level,
		GameState.active_save_slot,
	]
	match _tab:
		Tab.CHARACTER:
			_refresh_character()
		Tab.FEATS:
			_feat_page.refresh()
		Tab.LOADOUT:
			_refresh_loadout()
		Tab.GEAR:
			_gear_page.refresh()
		Tab.ENCHANT:
			_enchant_page.refresh()
		Tab.CRUCIBLE:
			_crucible_page.refresh()
		Tab.STASH:
			_stash_page.refresh()
		Tab.CODEX:
			_codex_page.refresh()


func _refresh_character() -> void:
	if is_instance_valid(_sheet_portrait):
		_sheet_portrait.texture = UiKit.portrait_tex(GameState.active_class_id)
	_xp_label.text = "Level %d  ·  %d/%d XP" % [GameState.character_level, GameState.character_xp, GameState.character_xp_needed]
	_xp_bar.max_value = GameState.character_xp_needed
	_xp_bar.value = GameState.character_xp

	var points := GameState.unspent_stat_points
	_points_label.text = "Unspent Stat Points: %d" % points
	_points_label.modulate = Color.WHITE if points > 0 else Color(1.0, 1.0, 1.0, 0.55)
	for stat: String in _stat_values:
		var gear_bonus := GameState.get_total_stat(stat) - GameState.get_stat(stat)
		_stat_values[stat].text = str(GameState.get_stat(stat)) + (" (+%d)" % gear_bonus if gear_bonus > 0 else "")
		_stat_buttons[stat].disabled = points <= 0

	var spd_pct := roundi((1.0 + GameState.get_modifier("move_speed_pct")) * 100.0)
	_ledger_vitals.text = "Health:  %d / %d\nEnergy:  %d / %d  (+%.1f/s)\nCrit Chance:  %.1f%%   ·   Crit Mult:  %d%%\nMove Speed:  %d%%\n%s Avg Hit:  %d" % [
		roundi(GameState.health), roundi(GameState.max_health),
		roundi(GameState.energy), roundi(GameState.max_energy), GameState.energy_regen_per_sec,
		GameState.crit_chance * 100.0, roundi(GameState.crit_multiplier * 100.0),
		spd_pct,
		_skill_name(GameState.primary_skill_id), roundi(GameState.get_skill_damage(GameState.primary_skill_id)),
	]

	var q_bon := roundi((GameState.get_modifier("damage_pct") + GameState.get_modifier("damage_pct:quake")) * 100.0)
	var h_bon := roundi((GameState.get_modifier("damage_pct") + GameState.get_modifier("damage_pct:harmonic")) * 100.0)
	var p_bon := roundi((GameState.get_modifier("damage_pct") + GameState.get_modifier("damage_pct:precision")) * 100.0)
	_ledger_affinities.text = "Bonuses: Quake %+d%% · Harmonic %+d%% · Precision %+d%%\n• Husk / Colossus: Weak QUAKE / Resists PRECISION\n• Spitter / Acolyte: Weak PHYSICAL / Resists HARMONIC\n• Stalker / Arbalest: Weak PRECISION & PHYSICAL\n• Dredger / Guardian: Weak HARMONIC / Resists PHYSICAL" % [
		q_bon, h_bon, p_bon
	]

	var buff_lines: PackedStringArray = []
	for b: Dictionary in GameState.active_buffs:
		buff_lines.append("• %s (%ds left)" % [String(b["label"]), ceili(float(b["remaining"]))])
	var buff_txt := "\n".join(buff_lines) if not buff_lines.is_empty() else "No active tonic or shrine buffs."
	_ledger_buffs.text = "Gold: %dg   ·   Strata Shards: %d\n%s" % [GameState.gold, GameState.inventory.shards, buff_txt]

	var feat_points := GameState.unspent_perk_points
	_feat_button.text = "OPEN FEAT TREE" if feat_points <= 0 else "OPEN FEAT TREE  ·  %d TO SPEND" % feat_points
	UiKit.set_highlight(_feat_button, feat_points > 0)
	var feats: PackedStringArray = []
	for perk_id: String in GameState.perk_ranks:
		var perk := DataLoader.get_perk_def(perk_id)
		if not perk.is_empty():
			feats.append("%s  %d/%d" % [perk["name"], GameState.get_perk_rank(perk_id), int(perk["max_rank"])])
	_feat_list.text = "\n".join(feats) if not feats.is_empty() else "No feats yet. Every level brings a point, and so does every Guardian you bring down for the first time."


func _refresh_loadout() -> void:
	var p_id := GameState.primary_skill_id
	var p_state := GameState.get_skill_state(p_id)
	var p_type := DamageAffinities.get_skill_damage_type(p_id)
	var p_rune := GameState.get_equipped_rune(p_id)
	var p_rune_tag := "" if p_rune.is_empty() else " · %s" % String(p_rune.get("name", ""))
	_primary_slot_lbl.text = "PRIMARY\n%s  R%d%s\n[%s] · %d dmg" % [
		_skill_name(p_id), int(p_state["rank"]), p_rune_tag, DamageAffinities.get_type_label(p_type), roundi(GameState.get_skill_damage(p_id))
	]

	for i in range(_slot_cards.size()):
		var sc: Dictionary = _slot_cards[i]
		var sid := GameState.active_skill_slots[i]
		var btn: Button = sc["btn"]
		var stripe: ColorRect = sc["stripe"]
		var nlbl: Label = sc["name"]
		var mlbl: Label = sc["meta"]
		var is_sel := i == _selected_slot
		if sid.is_empty():
			stripe.color = Color(0.28, 0.30, 0.36)
			nlbl.text = "Empty Slot"
			nlbl.add_theme_color_override("font_color", UiKit.DIM)
			mlbl.text = "Tap a skill below"
		else:
			var sdef := DataLoader.get_skill_def(sid)
			var st := GameState.get_skill_state(sid)
			var col := GameState.get_skill_color(sid)
			var dtype := DamageAffinities.get_skill_damage_type(sid)
			var rdef := GameState.get_equipped_rune(sid)
			stripe.color = col
			nlbl.text = "%s  R%d%s" % [String(sdef.get("short_label", sid)), int(st["rank"]), " ◆" if not rdef.is_empty() else ""]
			nlbl.add_theme_color_override("font_color", col)
			mlbl.text = "[%s] · %d EN · %.1fs" % [
				DamageAffinities.get_type_label(dtype), roundi(GameState.get_skill_energy_cost(sid)), GameState.get_skill_cooldown(sid)
			]
		var bg := Color(0.14, 0.16, 0.22) if is_sel else Color(0.09, 0.105, 0.14)
		var border := UiKit.GOLD if is_sel else Color(0.25, 0.28, 0.35)
		var stbox := UiKit.box(bg, border, 2 if is_sel else 1, 8)
		btn.add_theme_stylebox_override("normal", stbox)
		btn.add_theme_stylebox_override("hover", stbox)
		btn.add_theme_stylebox_override("pressed", stbox)

	_clear_slot_btn.disabled = GameState.active_skill_slots[_selected_slot].is_empty()

	for skill_id: String in _skill_cards:
		var card: Dictionary = _skill_cards[skill_id]
		var is_primary := skill_id == GameState.primary_skill_id
		var show := GameState.is_skill_unlocked(skill_id)
		card["card"].visible = show
		if not show:
			continue
		var sdef := DataLoader.get_skill_def(skill_id)
		var state := GameState.get_skill_state(skill_id)
		var rank := int(state["rank"])
		var bonus_ranks := GameState.get_bonus_skill_ranks(skill_id)
		var col := GameState.get_skill_color(skill_id)
		var dtype := DamageAffinities.get_skill_damage_type(skill_id)
		card["stripe"].color = col
		if card.has("icon"):
			(card["icon"] as TextureRect).texture = SkillButton._resolve_skill_icon(skill_id)
		if card.has("icon_frame"):
			var fsb := UiKit.box(Color(0.05, 0.06, 0.08), col.lerp(UiKit.BRASS, 0.35), 2, 8)
			fsb.set_content_margin_all(2.0)
			(card["icon_frame"] as PanelContainer).add_theme_stylebox_override("panel", fsb)
		card["name"].text = "%s  ·  Rank %d%s" % [
			_skill_name(skill_id), rank, " (+%d)" % bonus_ranks if bonus_ranks else ""
		]
		card["name"].add_theme_color_override("font_color", col)
		card["badge"].text = "[%s]%s" % [DamageAffinities.get_type_label(dtype), "  PRIMARY" if is_primary else ""]
		card["badge"].add_theme_color_override("font_color", DamageAffinities.get_type_color(dtype))
		card["detail"].text = "%s  (%d dmg · %d EN · %.1fs CD · %d/%d XP)\n%s  ·  %s" % [
			String(sdef.get("description", "")),
			roundi(GameState.get_skill_damage(skill_id)),
			roundi(GameState.get_skill_energy_cost(skill_id)),
			GameState.get_skill_cooldown(skill_id),
			int(state["xp"]),
			int(state["xp_needed"]),
			GameState.get_skill_affinity_tag(skill_id),
			DamageAffinities.get_hint(dtype),
		]
		var xpb: ProgressBar = card["xp_bar"]
		xpb.max_value = maxi(1, int(state["xp_needed"]))
		xpb.value = int(state["xp"])

		# Populate Lithic Rune selector pills for this skill
		var rune_row: HBoxContainer = card["rune_row"]
		for c in rune_row.get_children():
			c.queue_free()
			rune_row.remove_child(c)
		var runes := DataLoader.get_skill_runes(skill_id)
		var active_rid := GameState.get_equipped_rune_id(skill_id)
		var active_rdef: Dictionary = {}
		if not runes.is_empty():
			var rlbl := UiKit.label("RUNES:", 11, UiKit.DIM)
			rlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			rune_row.add_child(rlbl)
			for rdef: Dictionary in runes:
				var rid := String(rdef["id"])
				var req_r := int(rdef.get("unlock_rank", 2))
				var unlocked := rank >= req_r
				var equipped := active_rid == rid
				if equipped:
					active_rdef = rdef
				var rcol := Color(String(rdef.get("color_hex", "#ffd870")))
				var ptxt := ("◆ %s" % String(rdef["name"])) if equipped else (String(rdef["name"]) if unlocked else "R%d · %s" % [req_r, String(rdef["name"])])
				var rbtn := UiKit.button(ptxt, Vector2(0.0, 32.0), 12)
				rbtn.mouse_filter = Control.MOUSE_FILTER_PASS
				rbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if equipped:
					var st := UiKit.box(Color(rcol.r * 0.24, rcol.g * 0.24, rcol.b * 0.24, 0.95), rcol, 2, 6)
					st.set_content_margin_all(4.0)
					rbtn.add_theme_stylebox_override("normal", st)
					rbtn.add_theme_stylebox_override("hover", st)
					rbtn.add_theme_stylebox_override("pressed", st)
					rbtn.add_theme_color_override("font_color", rcol.lightened(0.25))
				elif not unlocked:
					rbtn.modulate = Color(1.0, 1.0, 1.0, 0.52)
				rbtn.pressed.connect(_on_rune_pressed.bind(skill_id, rid))
				rune_row.add_child(rbtn)
		var rdesc: Label = card["rune_desc"]
		if not active_rdef.is_empty():
			rdesc.visible = true
			rdesc.text = "◆ %s: %s" % [String(active_rdef["name"]), String(active_rdef.get("summary", ""))]
			rdesc.add_theme_color_override("font_color", Color(String(active_rdef.get("color_hex", "#ffd870"))))
		elif not runes.is_empty():
			var next_r := int(runes[0].get("unlock_rank", 2))
			rdesc.visible = true
			rdesc.text = (
				"Tap an unlocked Rune above to alter this skill's behavior."
				if rank >= next_r
				else "Use this skill in combat to reach Rank %d and unlock its first Lithic Rune." % next_r
			)
			rdesc.add_theme_color_override("font_color", UiKit.DIM)
		else:
			rdesc.visible = false

		var missing := GameState.get_missing_requirements(skill_id)
		var slot := GameState.active_skill_slots.find(skill_id)
		var btn: Button = card["button"]
		if is_primary:
			btn.disabled = true
			btn.text = "PRIMARY\nATTACK"
		else:
			btn.disabled = not missing.is_empty() or slot == _selected_slot
			if not missing.is_empty():
				btn.text = "Needs\n%s" % missing.replace(", ", "\n")
			elif slot >= 0:
				btn.text = "IN SLOT %d" % (slot + 1)
			else:
				btn.text = "EQUIP -> S%d" % (_selected_slot + 1)


func _skill_name(skill_id: String) -> String:
	return String(DataLoader.get_skill_def(skill_id).get("name", skill_id))


func _set_hint(text: String, color: Color) -> void:
	_loadout_hint.text = text
	_loadout_hint.add_theme_color_override("font_color", color)

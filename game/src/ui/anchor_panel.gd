extends Control
class_name AnchorPanel
## Travel menu at an attuned Stratum Anchor: one button per attuned floor. Pauses the game.

signal travel_requested(floor_number: int)

var _list: GridContainer
var _ruin_bar: HBoxContainer
var _ruin_label: Label
var _hint: Label
var _selected_ruin_id: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.04, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(660.0, 0.0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_stylebox_override("panel", UiKit.panel_ornate(24.0))
	add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := UiKit.heading("Stratum Fast Travel", 24, UiKit.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_btn := UiKit.button("CLOSE", Vector2(114.0, 48.0), 14)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)
	column.add_child(UiKit.divider())
	_hint = UiKit.label("", 15, UiKit.DIM)
	column.add_child(_hint)

	_ruin_bar = HBoxContainer.new()
	_ruin_bar.add_theme_constant_override("separation", 8)
	column.add_child(_ruin_bar)

	_ruin_label = UiKit.label("", 15, Color(0.46, 0.90, 1.0))
	column.add_child(_ruin_label)

	_list = GridContainer.new()
	_list.columns = 4
	_list.add_theme_constant_override("h_separation", 12)
	_list.add_theme_constant_override("v_separation", 12)
	column.add_child(_list)


func open() -> void:
	var unlocked_ruins := GameState.get_fast_travel_ruins()
	var current_rid := GameState.delve.current_ruin_id if GameState.delve != null else "chalk_foundations"
	if unlocked_ruins.has(current_rid):
		_selected_ruin_id = current_rid
	elif not unlocked_ruins.is_empty():
		_selected_ruin_id = unlocked_ruins[0]
	else:
		_selected_ruin_id = current_rid
	_rebuild()
	visible = true
	get_tree().paused = true
	# While open, Android Back closes this panel instead of quitting the game.
	get_tree().quit_on_go_back = false


func _rebuild() -> void:
	for child in _ruin_bar.get_children():
		child.free()
	for child in _list.get_children():
		child.free()

	var unlocked_ruins := GameState.get_fast_travel_ruins()
	_ruin_bar.visible = unlocked_ruins.size() > 1
	if unlocked_ruins.size() > 1:
		for rid in unlocked_ruins:
			var rdef := DelveTracker.get_ruin_def(rid)
			var rname := String(rdef.get("name", rid))
			if GameState.delve != null and GameState.delve.is_cleared(rid):
				rname += " ✓"
			var tab := UiKit.button(rname, Vector2(0.0, 44.0), 14)
			tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if rid == _selected_ruin_id:
				tab.add_theme_color_override("font_color", UiKit.GOLD)
				tab.disabled = true
			tab.pressed.connect(func() -> void:
				_selected_ruin_id = rid
				_rebuild()
			)
			_ruin_bar.add_child(tab)

	var rid := _selected_ruin_id
	var ruin_def := DelveTracker.get_ruin_def(rid)
	var ruin_name := String(ruin_def.get("name", "Chalk Foundations"))
	var is_side := String(ruin_def.get("kind", "main")) == "side"
	var max_floor := DelveTracker.get_last_floor(rid)
	var attuned := GameState.get_attuned_floors(rid)
	var active_rid := GameState.delve.current_ruin_id if GameState.delve != null else "chalk_foundations"
	var same_ruin := (rid == active_rid)
	var is_cleared := GameState.delve != null and GameState.delve.is_cleared(rid)

	_ruin_label.visible = not unlocked_ruins.is_empty()
	if _ruin_label.visible:
		var cleared_tag := "  ·  DELVE CLEARED (EMPTY)" if is_cleared else ""
		_ruin_label.text = "%s  ·  %d Floors  ·  %d Attuned Checkpoint%s%s" % [
			ruin_name, max_floor, attuned.size(), "" if attuned.size() == 1 else "s", cleared_tag
		]
		_ruin_label.add_theme_color_override("font_color", UiKit.GOLD if is_cleared else UiKit.CYAN)

	var town_btn := UiKit.button("Chalkhead\nTown", Vector2(144.0, 68.0), 15)
	town_btn.disabled = GameState.current_floor == -2
	town_btn.pressed.connect(_travel.bind(-2, ""))
	_list.add_child(town_btn)

	var ow_btn := UiKit.button("Pale Shelf\nOverworld", Vector2(144.0, 68.0), 15)
	ow_btn.disabled = GameState.current_floor == -1
	ow_btn.pressed.connect(_travel.bind(-1, ""))
	_list.add_child(ow_btn)

	var ruin_unlocked := (GameState.delve != null and GameState.delve.is_scouted(rid)) or not attuned.is_empty()
	if ruin_unlocked:
		var camp_btn := UiKit.button("Delve Camp\n(%s)" % ruin_name.split(" ")[-1], Vector2(144.0, 68.0), 14)
		camp_btn.disabled = GameState.current_floor == 0 and same_ruin
		camp_btn.pressed.connect(_travel.bind(0, rid))
		_list.add_child(camp_btn)

	var floors_to_show: Array[int] = []
	for f in attuned:
		if f >= 1 and f <= max_floor and not floors_to_show.has(f):
			floors_to_show.append(f)
	if GameState.current_floor == 0 and same_ruin and not floors_to_show.has(1):
		floors_to_show.append(1)
	floors_to_show.sort()

	for floor_number in floors_to_show:
		var sub := "Checkpoint"
		if floor_number == 1:
			sub = "Entrance" if not attuned.has(1) else "Survey Anchor"
		elif floor_number == max_floor:
			sub = "Side Boss" if is_side else "Capstone Boss"
		elif DelveTracker.is_boss_floor(rid, floor_number):
			sub = "Tier %d Boss" % DelveTracker.get_boss_tier(rid, floor_number)
		var btn := UiKit.button("Floor %d\n%s" % [floor_number, sub], Vector2(144.0, 68.0), 15)
		btn.disabled = floor_number == GameState.current_floor and same_ruin
		btn.pressed.connect(_travel.bind(floor_number, rid))
		_list.add_child(btn)
	_hint.text = "Each ruin tracks its own attuned checkpoints (Floor 1 Survey & Boss Floors)."


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	# Deferred: the same Back press is still being handled and would quit the game.
	get_tree().set_deferred("quit_on_go_back", true)


func _travel(floor_number: int, ruin_id: String = "") -> void:
	if not ruin_id.is_empty() and GameState.delve != null and GameState.delve.current_ruin_id != ruin_id:
		GameState.delve.enter_ruin(ruin_id)
		GameState._sync_active_attuned_floors()
	close()
	travel_requested.emit(floor_number)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		close()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()

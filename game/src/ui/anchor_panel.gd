extends Control
class_name AnchorPanel
## Travel menu at an attuned Stratum Anchor: one button per attuned floor. Pauses the game.

signal travel_requested(floor_number: int)

var _list: GridContainer
var _hint: Label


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
	panel.custom_minimum_size = Vector2(620.0, 0.0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := UiKit.box(Color(0.075, 0.085, 0.11, 0.98), Color(0.42, 0.37, 0.28), 2, 10)
	style.set_content_margin_all(24.0)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := UiKit.label("Stratum Fast Travel", 22, UiKit.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_btn := UiKit.button("CLOSE", Vector2(120.0, 56.0))
	close_btn.pressed.connect(close)
	header.add_child(close_btn)
	_hint = UiKit.label("", 15, UiKit.DIM)
	column.add_child(_hint)
	_list = GridContainer.new()
	_list.columns = 4
	_list.add_theme_constant_override("h_separation", 12)
	_list.add_theme_constant_override("v_separation", 12)
	column.add_child(_list)


func open() -> void:
	for child in _list.get_children():
		child.free()
	var max_floor := StratumGenerator.get_max_floor()
	var town_btn := UiKit.button("Chalkhead\nTown", Vector2(138.0, 68.0), 15)
	town_btn.disabled = GameState.current_floor == -2
	town_btn.pressed.connect(_travel.bind(-2))
	_list.add_child(town_btn)

	var ow_btn := UiKit.button("Pale Shelf\nOverworld", Vector2(138.0, 68.0), 15)
	ow_btn.disabled = GameState.current_floor == -1
	ow_btn.pressed.connect(_travel.bind(-1))
	_list.add_child(ow_btn)

	if not GameState.attuned_floors.is_empty():
		var camp_btn := UiKit.button("Delve Camp\n(Ruin)", Vector2(138.0, 68.0), 15)
		camp_btn.disabled = GameState.current_floor == 0
		camp_btn.pressed.connect(_travel.bind(0))
		_list.add_child(camp_btn)

	var floors_to_show: Array[int] = []
	for f in GameState.attuned_floors:
		if f >= 1 and f <= max_floor and not floors_to_show.has(f):
			floors_to_show.append(f)
	if GameState.current_floor == 0 and not floors_to_show.has(1):
		floors_to_show.append(1)
	floors_to_show.sort()
	var rid := GameState.delve.current_ruin_id if GameState.delve != null else "chalk_foundations"
	var ruin_def := DelveTracker.get_ruin_def(rid)
	var is_side := String(ruin_def.get("kind", "main")) == "side"
	for floor_number in floors_to_show:
		var sub := "Checkpoint"
		if floor_number == 1:
			sub = "Entrance" if not GameState.attuned_floors.has(1) else "Survey Anchor"
		elif floor_number == max_floor:
			sub = "Side Boss" if is_side else "Capstone Boss"
		elif DelveTracker.is_boss_floor(rid, floor_number):
			sub = "Tier %d Boss" % DelveTracker.get_boss_tier(rid, floor_number)
		var btn := UiKit.button("Floor %d\n%s" % [floor_number, sub], Vector2(138.0, 68.0), 15)
		btn.disabled = floor_number == GameState.current_floor
		btn.pressed.connect(_travel.bind(floor_number))
		_list.add_child(btn)
	_hint.text = "Fast travel between Chalkhead Town, The Pale Shelf, Delve Camp, Floor 1 Survey, and attuned Boss Checkpoints."
	visible = true
	get_tree().paused = true
	# While open, Android Back closes this panel instead of quitting the game.
	get_tree().quit_on_go_back = false


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	# Deferred: the same Back press is still being handled and would quit the game.
	get_tree().set_deferred("quit_on_go_back", true)


func _travel(floor_number: int) -> void:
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

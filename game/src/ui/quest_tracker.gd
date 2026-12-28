extends Control
class_name QuestTracker
## The Guild's side of the HUD: a small collapsible objective strip under the vitals, and a
## popup with two pages. The Survey Board page shows the campaign, the Guild Crew page shows
## the camp's tasks and pays out finished ones.
##
## Fills the screen but only takes touches on the strip's header and inside the open popup.

signal panel_closed

enum Page { BOARD, CREW }

const STRIP_WIDTH: float = 300.0
const HEADER_HEIGHT: float = 34.0
const MAX_TASK_LINES: int = 3
const NOTICE_SECONDS: float = 6.0
const TASK_COLOR := Color(0.80, 0.82, 0.86)

## Top-left corner of the strip. The default sits below the HUD's tonic buttons.
var strip_position: Vector2 = Vector2(24.0, 204.0)

var _tracker: DelveTracker
var _expanded: bool = true
var _header_touch: int = -1
var _refresh_queued: bool = false
var _notices: Array[Dictionary] = []
var _notice_left: float = 0.0

var _strip: PanelContainer
var _header: Label
var _goal: Label
var _task_lines: Array[Label] = []
var _notice: Label

var _panel: Control
var _panel_title: Label
var _page: Page = Page.BOARD
var _page_buttons: Dictionary = {}
var _scroll: ScrollContainer
var _list: VBoxContainer
var _message: Label


func setup(tracker: DelveTracker) -> void:
	_tracker = tracker
	_tracker.changed.connect(_queue_refresh)
	_tracker.task_completed.connect(func(task: Dictionary, member: Dictionary) -> void:
		_push_notice("%s done  ·  See %s at camp" % [task["name"], member["name"]], UiKit.GOOD)
	)
	_tracker.lead_completed.connect(func(lead: Dictionary) -> void:
		_push_notice(String(lead["finding"]), UiKit.GOLD)
	)
	var town := GameState.town_quests
	town.changed.connect(_queue_refresh)
	town.quest_ready.connect(func(quest: Dictionary) -> void:
		_push_notice("%s done  ·  See %s in town" % [quest["name"], TownQuestTracker.get_npc_name(quest["npc"])], UiKit.GOOD)
	)
	_queue_refresh()


func _ready() -> void:
	# The popup pauses the game, so this has to keep running.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_strip()
	_build_panel()


# --- Objective strip -----------------------------------------------------------------------

func _build_strip() -> void:
	_strip = PanelContainer.new()
	_strip.position = strip_position
	_strip.custom_minimum_size.x = STRIP_WIDTH
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiKit.box(Color(0.05, 0.06, 0.08, 0.62), Color(0.42, 0.37, 0.28, 0.55), 1, 6)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_bottom = 6.0
	_strip.add_theme_stylebox_override("panel", style)
	add_child(_strip)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 3)
	_strip.add_child(column)
	_header = UiKit.label("", 13, UiKit.GOLD)
	_header.custom_minimum_size.y = HEADER_HEIGHT
	_header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(_header)
	_notice = _add_line(column, UiKit.GOOD)
	_goal = _add_line(column, UiKit.TEXT)
	for i in range(MAX_TASK_LINES + 1):
		_task_lines.append(_add_line(column, TASK_COLOR))


func _add_line(column: VBoxContainer, color: Color) -> Label:
	var line := UiKit.label("", 13, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = STRIP_WIDTH - 20.0
	line.visible = false
	column.add_child(line)
	return line


static func _set_line(line: Label, text: String, color: Color) -> void:
	line.text = text
	line.visible = not text.is_empty()
	line.add_theme_color_override("font_color", color)


## Many things can change in one frame, so the text is rebuilt once at the end of it.
func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	if _tracker == null or not is_inside_tree():
		return
	_refresh_strip()
	if _panel.visible:
		_build_page()


func _refresh_strip() -> void:
	var act := _tracker.get_current_act()
	_header.text = "%s   %s" % ["-" if _expanded else "+", String(act.get("name", ""))]
	var lead := _tracker.get_current_lead()
	var goal := String(act.get("closing", "")) if lead.is_empty() else String(lead["objective"]["text"])
	if not lead.is_empty() and not _tracker.get_lead_progress(lead).is_empty():
		goal += "  %s" % _tracker.get_lead_progress(lead)
	_set_line(_goal, goal if _expanded else "", UiKit.TEXT)

	var lines: Array[Dictionary] = []
	if _expanded:
		lines = _get_task_lines()
	for i in range(_task_lines.size()):
		if i < lines.size():
			_set_line(_task_lines[i], lines[i]["text"], lines[i]["color"])
		else:
			_set_line(_task_lines[i], "", TASK_COLOR)
	_fit_strip()


## Rewards to collect first, then tasks for this floor, then the rest.
func _get_task_lines() -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	var claimable := _tracker.get_claimable_tasks()
	if not claimable.is_empty():
		lines.append({
			"text": "%d reward%s waiting at camp" % [claimable.size(), "" if claimable.size() == 1 else "s"],
			"color": UiKit.GOOD,
		})
	var here: Array[Dictionary] = []
	var elsewhere: Array[Dictionary] = []
	var unaccepted_count := 0
	for entry in _tracker.get_open_tasks():
		if not bool(entry.get("accepted", false)):
			unaccepted_count += 1
			continue
		var floors: Array = entry["task"]["objective"]["floors"]
		var is_here := _tracker.current_floor >= int(floors[0]) and _tracker.current_floor <= int(floors[1])
		(here if is_here else elsewhere).append(entry)
	# In the dungeon only this floor's tasks matter; on the surface show what is ahead.
	var shown := here if _tracker.current_floor > 0 else elsewhere
	for entry in shown.slice(0, MAX_TASK_LINES):
		lines.append({"text": _get_objective_text(entry), "color": Color(String(entry["member"]["color_hex"]))})
	var town := GameState.town_quests
	for quest: Dictionary in town.get_active():
		if lines.size() < MAX_TASK_LINES:
			lines.append({"text": town.get_objective_text(quest), "color": Color(0.95, 0.84, 0.58)})
	if lines.is_empty() and unaccepted_count > 0 and _tracker.current_floor <= 0:
		lines.append({
			"text": "%d crew quest%s available at Camp (!)" % [unaccepted_count, "" if unaccepted_count == 1 else "s"],
			"color": UiKit.GOLD,
		})
	var hidden := shown.size() - MAX_TASK_LINES
	if hidden > 0 and lines.size() < _task_lines.size():
		lines.append({"text": "+%d more" % hidden, "color": UiKit.DIM})
	return lines


static func _get_objective_text(entry: Dictionary) -> String:
	var task: Dictionary = entry["task"]
	var target := DelveTracker.get_target(task)
	var text := String(task["objective"]["text"])
	return text if target == 1 else "%s  %d / %d" % [text, int(entry["progress"]), target]


## Containers grow by themselves but do not shrink back when lines are hidden.
func _fit_strip() -> void:
	_strip.reset_size.call_deferred()


func _get_header_rect() -> Rect2:
	return Rect2(_strip.global_position, Vector2(_strip.size.x, HEADER_HEIGHT)).grow(4.0)


## True when the strip owns this touch, so world taps and the joystick should ignore it.
func blocks_touch(canvas_pos: Vector2) -> bool:
	return is_visible_in_tree() and _get_header_rect().has_point(canvas_pos)


func toggle_strip() -> void:
	_expanded = not _expanded
	_refresh_strip()


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or get_tree().paused:
		return
	if touch.pressed and _header_touch < 0 and blocks_touch(touch.position):
		_header_touch = touch.index
		get_viewport().set_input_as_handled()
	elif not touch.pressed and touch.index == _header_touch:
		_header_touch = -1
		get_viewport().set_input_as_handled()
		if blocks_touch(touch.position):
			toggle_strip()


# --- Notices -------------------------------------------------------------------------------

## Notices show in the strip, one at a time, even while it is collapsed.
func _push_notice(text: String, color: Color) -> void:
	_notices.append({"text": text, "color": color})


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if _notice_left > 0.0:
		_notice_left -= delta
		if _notice_left > 0.0:
			return
		_set_line(_notice, "", UiKit.GOOD)
		_fit_strip()
	if not _notices.is_empty():
		var next: Dictionary = _notices.pop_front()
		_set_line(_notice, next["text"], next["color"])
		_notice_left = NOTICE_SECONDS
		_fit_strip()


# --- Popup ---------------------------------------------------------------------------------

func _build_panel() -> void:
	_panel = Control.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.visible = false
	add_child(_panel)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.04, 0.80)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(dim)

	var frame := PanelContainer.new()
	frame.anchor_left = 0.5
	frame.anchor_right = 0.5
	frame.anchor_bottom = 1.0
	frame.offset_left = -470.0
	frame.offset_right = 470.0
	frame.offset_top = 28.0
	frame.offset_bottom = -28.0
	var style := UiKit.box(Color(0.075, 0.085, 0.11, 0.98), Color(0.42, 0.37, 0.28), 2, 10)
	style.set_content_margin_all(22.0)
	frame.add_theme_stylebox_override("panel", style)
	_panel.add_child(frame)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	frame.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	column.add_child(top)
	_panel_title = UiKit.label("", 21, UiKit.GOLD)
	_panel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_panel_title)
	for page: Page in [Page.BOARD, Page.CREW]:
		var tab := UiKit.button("SURVEY BOARD" if page == Page.BOARD else "GUILD CREW", Vector2(158.0, 54.0), 15)
		tab.pressed.connect(_show_page.bind(page))
		top.add_child(tab)
		_page_buttons[page] = tab
	var close_button := UiKit.button("CLOSE", Vector2(110.0, 54.0), 15)
	close_button.pressed.connect(close_panel)
	top.add_child(close_button)

	_message = UiKit.label("", 15, UiKit.BAD)
	_message.visible = false
	column.add_child(_message)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	_scroll.add_child(_list)


## For the town's Survey Board.
func open_survey_board() -> void:
	_open(Page.BOARD)


## For the camp's Expedition Lead.
func open_guild_crew() -> void:
	_open(Page.CREW)


func is_panel_open() -> bool:
	return _panel.visible


func _open(page: Page) -> void:
	_panel.visible = true
	get_tree().paused = true
	# While open, Android Back closes this popup instead of quitting the game.
	get_tree().quit_on_go_back = false
	_show_page(page)


func close_panel() -> void:
	if not _panel.visible:
		return
	_panel.visible = false
	get_tree().paused = false
	# Deferred: the same Back press is still being handled and would quit the game.
	get_tree().set_deferred("quit_on_go_back", true)
	panel_closed.emit()


func _show_page(page: Page) -> void:
	_page = page
	_message.visible = false
	_scroll.scroll_vertical = 0
	for id: Page in _page_buttons:
		UiKit.set_highlight(_page_buttons[id], id == page)
	_build_page()


func _build_page() -> void:
	for child in _list.get_children():
		child.queue_free()
		_list.remove_child(child)
	if _page == Page.BOARD:
		_panel_title.text = "Archivist Survey Board"
		_build_board()
	else:
		_panel_title.text = "%s  ·  Crew" % DelveTracker.get_ruin_def(_tracker.current_ruin_id).get("name", "")
		_build_crew()


func _build_board() -> void:
	var act := _tracker.get_current_act()
	var current := _tracker.get_current_lead()
	var intro := _add_card()
	_add_text(intro, String(act.get("name", "")), 18, UiKit.GOLD)
	_add_text(intro, String(act.get("summary" if not current.is_empty() else "closing", "")), 15, UiKit.TEXT)

	if not current.is_empty():
		var card := _add_card(UiKit.GOLD)
		_add_text(card, String(current["name"]), 17, UiKit.TEXT)
		_add_text(card, String(current["brief"]), 15, UiKit.DIM)
		_add_text(
			card, ("%s  %s" % [current["objective"]["text"], _tracker.get_lead_progress(current)]).strip_edges(),
			15, UiKit.GOLD
		)
	_add_campaign_card(act)

	for ruin: Dictionary in DelveTracker.get_ruins():
		if _tracker.is_discovered(ruin["id"]):
			_add_ruin_card(ruin)

	for lead: Dictionary in act.get("leads", []):
		if _tracker.is_lead_complete(lead):
			var done := _add_card()
			_add_text(done, "%s  ·  Reported" % lead["name"], 15, UiKit.GOOD)
			_add_text(done, String(lead["finding"]), 14, UiKit.DIM)


## One line per act: finished, current with its lead count, or still ahead.
func _add_campaign_card(current_act: Dictionary) -> void:
	var card := _add_card()
	var acts: Array = DelveTracker.get_data().get("acts", [])
	var current_index := acts.find(current_act)
	for i in range(acts.size()):
		var act: Dictionary = acts[i]
		var done: int = act["leads"].filter(_tracker.is_lead_complete).size()
		var total: int = act["leads"].size()
		if i <= current_index and done == total:
			_add_text(card, "%s  ·  Complete" % act["name"], 15, UiKit.GOOD)
		elif i == current_index:
			_add_text(card, "%s  ·  Lead %d of %d" % [act["name"], done + 1, total], 15, UiKit.GOLD)
		else:
			var status := "Not yet begun" if DelveTracker.is_act_open(act) else "No way down yet"
			_add_text(card, "%s  ·  %s" % [act["name"], status], 15, UiKit.DIM)


func _add_ruin_card(ruin: Dictionary) -> void:
	var ruin_id := String(ruin["id"])
	var card := _add_card()
	var status := "Unscouted  ·  Attune the Floor 1 Anchor"
	if _tracker.is_cleared(ruin_id):
		status = "Cleared"
	elif _tracker.is_guardian_killed(ruin_id):
		status = "Guardian down  ·  The way below is open"
	elif _tracker.is_scouted(ruin_id):
		status = "Delve open"
	_add_text(card, "%s  ·  %s" % [ruin["name"], status], 16, UiKit.TEXT)
	_add_text(
		card, "%s  ·  %d floors  ·  Deepest reached: %d" % [
			"Side ruin" if ruin.get("kind", "") == "side" else "Main descent",
			DelveTracker.get_last_floor(ruin_id), _tracker.get_deepest_floor(ruin_id),
		], 14, UiKit.GOLD
	)
	_add_text(card, String(ruin["lore"]), 14, UiKit.DIM)
	var secrets := _tracker.get_secrets(ruin_id)
	_add_text(card, "Floor 1 secrets  %d / %d" % [mini(secrets.size(), int(ruin["secret_count"])), int(ruin["secret_count"])], 14, UiKit.TEXT)
	for secret_id: String in secrets:
		var secret := DelveTracker.get_secret_def(secret_id)
		_add_text(card, "%s: %s" % [secret["name"], secret["lore"]], 14, Color(String(secret["color_hex"])))


func _build_crew() -> void:
	var ruin := DelveTracker.get_ruin_def(_tracker.current_ruin_id)
	if not _tracker.is_scouted(_tracker.current_ruin_id):
		_add_text(
			_add_card(), "No camp here yet. Attune the Floor 1 Anchor in %s and the crew will follow." % ruin["name"],
			15, UiKit.TEXT
		)
		return
	var tasks := _tracker.get_tasks()
	for member in _tracker.get_deployed_crew():
		var card := _add_card(Color(String(member["color_hex"]), 0.6))
		_add_text(card, "%s  ·  %s" % [member["name"], member["role"]], 17, Color(String(member["color_hex"])))
		_add_text(card, "\"%s\"" % member["greeting"], 14, UiKit.DIM)
		var own := tasks.filter(func(entry: Dictionary) -> bool: return entry["member"] == member)
		for entry: Dictionary in own:
			_add_task_row(card, entry)
		if own.is_empty():
			_add_text(card, "Nothing for you in this ruin yet.", 14, UiKit.DIM)
	var missing := int(ruin["secret_count"]) - _tracker.get_secrets(_tracker.current_ruin_id).size()
	if missing > 0:
		_add_text(
			_add_card(), "%d secret%s still hidden on Floor 1. Each one brings another specialist." % [
				missing, " is" if missing == 1 else "s are"
			], 15, UiKit.DIM
		)


func _add_task_row(card: VBoxContainer, entry: Dictionary) -> void:
	var task: Dictionary = entry["task"]
	var is_done := int(entry["progress"]) >= DelveTracker.get_target(task)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 2)
	row.add_child(text)
	_add_text(text, String(task["name"]), 16, UiKit.DIM if entry["claimed"] else UiKit.TEXT)
	if entry["claimed"]:
		_add_text(text, "Done and paid", 14, UiKit.GOOD)
		return
	_add_text(text, String(task["brief"]), 14, UiKit.DIM)
	var floors: Array = task["objective"]["floors"]
	var where := "Floor %d" % int(floors[0])
	if int(floors[0]) != int(floors[1]):
		where = "Floors %d-%d" % [int(floors[0]), int(floors[1])]
	var objective := _get_objective_text(entry)
	if task["objective"]["type"] == "salvage":
		objective += "  ·  Anywhere"
	elif task["objective"]["type"] != "reach_floor":
		objective += "  ·  %s" % where
	_add_text(text, objective, 14, UiKit.GOOD if is_done else UiKit.GOLD)
	_add_text(text, "Reward: %s" % DelveTracker.get_reward_text(task), 14, UiKit.TEXT)
	if is_done:
		var claim := UiKit.button("CLAIM", Vector2(120.0, 56.0), 16)
		claim.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		UiKit.set_highlight(claim, true)
		claim.pressed.connect(_claim.bind(String(task["id"])))
		row.add_child(claim)
	elif not bool(entry.get("accepted", false)):
		var accept := UiKit.button("ACCEPT", Vector2(120.0, 52.0), 15)
		accept.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		UiKit.set_highlight(accept, true)
		accept.pressed.connect(func() -> void:
			if _tracker.accept_task(_tracker.current_ruin_id, String(task["id"])):
				AudioManager.play_sfx("skill_guard", 0.05, -4.5)
		)
		row.add_child(accept)


func _claim(task_id: String) -> void:
	var problem := _tracker.claim_reward(_tracker.current_ruin_id, task_id)
	_message.text = problem
	_message.visible = not problem.is_empty()
	if problem.is_empty():
		AudioManager.play_sfx("loot_drop", 0.05, -3.0)


func _add_card(border: Color = Color(0.24, 0.26, 0.31)) -> VBoxContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var style := UiKit.box(Color(0.11, 0.125, 0.155), border, 1, 8)
	style.set_content_margin_all(14.0)
	card.add_theme_stylebox_override("panel", style)
	_list.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	return column


func _add_text(parent: Control, text: String, font_size: int, color: Color) -> void:
	var line := UiKit.label(text, font_size, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(line)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _panel != null:
		close_panel()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if _panel.visible and key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_panel()

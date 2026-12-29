class_name NpcDialogueModal
extends Control
## Story-driven NPC conversation, quest acceptance/turn-in, and guided field briefing modal.
## Pauses the world cleanly like CharacterModal and supports Android Back / Escape dismissal.

signal quest_state_changed
signal closed

var _frame: PanelContainer
var _portrait_host: Control
var _speaker_name: Label
var _speaker_role: Label
var _accent_bar: ColorRect
var _notice_label: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _footer: HBoxContainer

var _active_member: Dictionary = {}
var _active_tracker: DelveTracker
var _active_story_line: String = ""
var _service_label: String = ""
var _service_cb: Callable = Callable()
var _close_cb: Callable = Callable()
# True while a specialist's service page is shown instead of their assignments
var _show_service: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.02, 0.035, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	_frame = PanelContainer.new()
	_frame.anchor_left = 0.5
	_frame.anchor_right = 0.5
	_frame.anchor_top = 0.5
	_frame.anchor_bottom = 0.5
	_frame.offset_left = -460.0
	_frame.offset_right = 460.0
	_frame.offset_top = -315.0
	_frame.offset_bottom = 315.0
	_frame.add_theme_stylebox_override("panel", UiKit.panel_ornate(24.0))
	add_child(_frame)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_frame.add_child(col)

	# Header bar with painted NPC portrait, carved speaker title, role badge & close button
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	col.add_child(top)

	_portrait_host = CenterContainer.new()
	_portrait_host.custom_minimum_size = Vector2(76.0, 76.0)
	_portrait_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_portrait_host)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_box.add_theme_constant_override("separation", 2)
	top.add_child(title_box)

	_speaker_name = UiKit.heading("", 25, UiKit.GOLD)
	title_box.add_child(_speaker_name)
	_speaker_role = UiKit.label("", 13, UiKit.DIM)
	title_box.add_child(_speaker_role)

	var close_btn := UiKit.button("CLOSE", Vector2(104.0, 48.0), 14)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(close_modal)
	top.add_child(close_btn)

	_accent_bar = ColorRect.new()
	_accent_bar.custom_minimum_size = Vector2(0.0, 2.0)
	_accent_bar.color = UiKit.GOLD
	_accent_bar.visible = false
	col.add_child(_accent_bar)
	col.add_child(UiKit.divider())

	_notice_label = UiKit.label("", 14, UiKit.GOOD)
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_label.visible = false
	col.add_child(_notice_label)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)

	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	_scroll.add_child(_body)

	_footer = HBoxContainer.new()
	_footer.alignment = BoxContainer.ALIGNMENT_END
	_footer.add_theme_constant_override("separation", 12)
	col.add_child(_footer)


func open_crew_member(
	member: Dictionary,
	tracker: DelveTracker,
	story_line: String = "",
	service_label: String = "",
	service_cb: Callable = Callable()
) -> void:
	_active_member = member
	_active_tracker = tracker
	_active_story_line = story_line
	_service_label = service_label
	_service_cb = service_cb
	_close_cb = Callable()
	_show_service = false
	_notice_label.visible = false
	_open_base()
	_rebuild_crew_view()


func open_story_npc(
	speaker: String,
	role: String,
	accent: Color,
	dialogue_lines: Array[String],
	lead_card: Dictionary = {},
	service_label: String = "",
	service_cb: Callable = Callable(),
	secondary_label: String = "",
	secondary_cb: Callable = Callable()
) -> void:
	_active_member = {}
	_active_tracker = null
	_close_cb = Callable()
	_notice_label.visible = false
	_open_base()
	_set_header(speaker, role, accent)
	_clear_body_and_footer()

	var speech_card := _add_card(Color(accent.r, accent.g, accent.b, 0.55), Color(0.10, 0.115, 0.145))
	for i in range(dialogue_lines.size()):
		var txt := dialogue_lines[i]
		if txt.is_empty():
			continue
		if i == 0:
			_add_prose(speech_card, "\"%s\"" % txt, 16, UiKit.TEXT)
		else:
			_add_text(speech_card, txt, 14, UiKit.DIM)

	if not lead_card.is_empty():
		var lc := _add_card(UiKit.GOLD, Color(0.125, 0.115, 0.095))
		_add_text(lc, String(lead_card.get("tag", "CURRENT GUILD LEAD")), 12, UiKit.GOLD)
		_add_text(lc, String(lead_card.get("title", "")), 18, UiKit.TEXT)
		var brief := String(lead_card.get("brief", ""))
		if not brief.is_empty():
			_add_text(lc, brief, 14, Color(0.84, 0.82, 0.78))
		var obj := String(lead_card.get("objective", ""))
		if not obj.is_empty():
			_add_text(lc, "Objective: %s" % obj, 15, UiKit.GOLD)

	if not secondary_label.is_empty() and secondary_cb.is_valid():
		var sec_btn := UiKit.button(secondary_label, Vector2(185.0, 52.0), 15)
		sec_btn.pressed.connect(func() -> void:
			close_modal()
			secondary_cb.call()
		)
		_footer.add_child(sec_btn)

	if not service_label.is_empty() and service_cb.is_valid():
		var svc_btn := UiKit.button(service_label, Vector2(210.0, 52.0), 15)
		UiKit.set_highlight(svc_btn, true)
		svc_btn.pressed.connect(func() -> void:
			close_modal()
			service_cb.call()
		)
		_footer.add_child(svc_btn)

	var bye := UiKit.button("FAREWELL", Vector2(138.0, 52.0), 15)
	bye.pressed.connect(close_modal)
	_footer.add_child(bye)


func open_tutorial_briefing(
	title: String,
	subtitle: String,
	accent: Color,
	sections: Array[Dictionary],
	button_label: String = "UNDERSTOOD",
	on_close: Callable = Callable()
) -> void:
	_active_member = {}
	_active_tracker = null
	_close_cb = on_close
	_notice_label.visible = false
	_open_base()
	_set_header(title, subtitle, accent)
	_clear_body_and_footer()

	for sec in sections:
		var s_col := Color(String(sec.get("color_hex", ""))) if sec.has("color_hex") else accent
		var card := _add_card(Color(s_col.r, s_col.g, s_col.b, 0.55), Color(0.10, 0.118, 0.15))
		var heading := String(sec.get("heading", ""))
		if not heading.is_empty():
			_add_text(card, heading, 16, s_col)
		var body_txt := String(sec.get("body", ""))
		if not body_txt.is_empty():
			_add_text(card, body_txt, 15, UiKit.TEXT)

	var ok_btn := UiKit.button(button_label, Vector2(210.0, 54.0), 16)
	UiKit.set_highlight(ok_btn, true)
	ok_btn.pressed.connect(close_modal)
	_footer.add_child(ok_btn)


func _rebuild_crew_view() -> void:
	if _active_member.is_empty() or _active_tracker == null:
		return
	var accent := Color(String(_active_member.get("color_hex", "#e8c474")))
	var member_id := String(_active_member.get("id", ""))
	_set_header(String(_active_member.get("name", "Crew")), String(_active_member.get("role", "Archivist Guild")), accent)
	_clear_body_and_footer()

	var service := SpecialistServicesPanel.get_service(member_id)
	if not service.is_empty():
		_add_page_switch(String(service["tab"]))
	if _show_service:
		var panel := SpecialistServicesPanel.new()
		_body.add_child(panel)
		panel.notice.connect(_show_notice)
		panel.setup(member_id, accent)
		_add_farewell()
		return

	# Narrative greeting & act-aware field remark
	var speech := _add_card(Color(accent.r, accent.g, accent.b, 0.55), Color(0.10, 0.115, 0.145))
	var greet := String(_active_member.get("greeting", ""))
	if not greet.is_empty():
		_add_prose(speech, "\"%s\"" % greet, 16, UiKit.TEXT)
	if not _active_story_line.is_empty() and _active_story_line != greet:
		_add_prose(speech, "\"%s\"" % _active_story_line, 14, Color(0.84, 0.80, 0.72))

	# Quests offered / active / ready to turn in
	var entries := _active_tracker.get_tasks_for_member(member_id)
	if entries.is_empty():
		var empty_card := _add_card()
		_add_text(empty_card, "No active assignments for this ruin right now. Check back as we push into deeper strata.", 14, UiKit.DIM)
	else:
		for entry in entries:
			_add_quest_card(entry, accent)

	# Footer action buttons
	if not _service_label.is_empty() and _service_cb.is_valid():
		var svc_btn := UiKit.button(_service_label, Vector2(210.0, 52.0), 15)
		UiKit.set_highlight(svc_btn, true)
		svc_btn.pressed.connect(func() -> void:
			close_modal()
			_service_cb.call()
		)
		_footer.add_child(svc_btn)
	_add_farewell()


func _add_farewell() -> void:
	var done_btn := UiKit.button("FAREWELL", Vector2(138.0, 52.0), 15)
	done_btn.pressed.connect(close_modal)
	_footer.add_child(done_btn)


## Two buttons above a specialist's page: their assignments, and what they do for you.
func _add_page_switch(service_name: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_body.add_child(row)
	for page: Array in [["ASSIGNMENTS", false], [service_name, true]]:
		var btn := UiKit.button(page[0], Vector2(0.0, 50.0), 15)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		UiKit.set_highlight(btn, _show_service == page[1])
		btn.pressed.connect(func() -> void:
			_show_service = page[1]
			_notice_label.visible = false
			_scroll.scroll_vertical = 0
			_rebuild_crew_view()
		)
		row.add_child(btn)


func _add_quest_card(entry: Dictionary, accent: Color) -> void:
	var task: Dictionary = entry["task"]
	var task_id := String(task["id"])
	var progress := int(entry["progress"])
	var target := DelveTracker.get_target(task)
	var state := "offer"
	if bool(entry["claimed"]):
		state = "done"
	elif progress >= target:
		state = "turnin"
	elif bool(entry.get("accepted", false)):
		state = "active"

	var floors: Array = task["objective"]["floors"]
	var where := "Floor %d" % int(floors[0])
	if int(floors[0]) != int(floors[1]):
		where = "Floors %d-%d" % [int(floors[0]), int(floors[1])]
	var objective := String(task["objective"]["text"])
	if target > 1:
		objective += "  (%d / %d)" % [progress, target]
	if task["objective"]["type"] == "salvage":
		objective += "  ·  Anywhere"
	elif task["objective"]["type"] != "reach_floor":
		objective += "  ·  %s" % where

	var ruin_id := _active_tracker.current_ruin_id
	var reward := DelveTracker.get_reward_text(task)
	_body.add_child(_make_quest_card(
		task, state, objective, reward, accent,
		func() -> void:
			if _active_tracker.accept_task(ruin_id, task_id):
				_after_accept(String(task["name"]))
				_rebuild_crew_view(),
		func() -> void:
			if _after_claim(_active_tracker.claim_reward(ruin_id, task_id), "Claimed %s!" % reward):
				_rebuild_crew_view()
	))


## Adds what this townsperson wants done, below the greeting of an open story conversation.
func show_town_quests(npc_id: String) -> void:
	var quests := GameState.town_quests.get_quests_of(npc_id)
	if quests.is_empty() or _body.get_child_count() == 0:
		return
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_theme_constant_override("separation", 10)
	_body.add_child(box)
	_body.move_child(box, 1)
	_fill_town_quests(box, npc_id)


func _fill_town_quests(box: VBoxContainer, npc_id: String) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var tracker := GameState.town_quests
	for quest: Dictionary in tracker.get_quests_of(npc_id):
		var quest_id := String(quest["id"])
		box.add_child(_make_quest_card(
			quest, tracker.get_state(quest), tracker.get_objective_text(quest),
			TownQuestTracker.get_reward_text(quest), _accent_bar.color,
			func() -> void:
				if tracker.accept(quest_id):
					_after_accept(String(quest["name"]))
					_fill_town_quests.call_deferred(box, npc_id),
			func() -> void:
				var thanks := "\"%s\"\nReceived %s." % [quest["thanks"], TownQuestTracker.get_reward_text(quest)]
				if _after_claim(tracker.claim(quest_id), thanks):
					_fill_town_quests.call_deferred(box, npc_id)
		))


func _after_accept(quest_name: String) -> void:
	AudioManager.play_sfx("skill_guard", 0.04, -4.0)
	_show_notice("Quest Accepted: %s" % quest_name, UiKit.GOLD)
	SaveManager.auto_save()
	quest_state_changed.emit()


## True when the reward was paid; otherwise the problem is shown.
func _after_claim(problem: String, thanks: String) -> bool:
	if not problem.is_empty():
		_show_notice(problem, UiKit.BAD)
		return false
	AudioManager.play_sfx("loot_drop", 0.04, -2.5)
	_show_notice(thanks, UiKit.GOOD)
	SaveManager.auto_save()
	quest_state_changed.emit()
	return true


## state is "offer", "active", "turnin" or "done".
func _make_quest_card(
	quest: Dictionary, state: String, objective: String, reward: String, accent: Color,
	on_accept: Callable, on_claim: Callable
) -> PanelContainer:
	var status_text := "NEW QUEST (!)"
	var status_col := UiKit.GOLD
	var border := Color(accent, 0.82)
	match state:
		"done":
			status_text = "COMPLETED"
			status_col = UiKit.GOOD
			border = Color(0.24, 0.27, 0.32)
		"turnin":
			status_text = "READY TO TURN IN (?)"
			status_col = Color(0.46, 0.96, 0.62)
			border = status_col
		"active":
			status_text = "IN PROGRESS (?)"
			status_col = Color(0.62, 0.86, 1.0)
			border = Color(0.36, 0.56, 0.72)
	var is_done := state == "done"

	var card := _make_card(border, Color(0.115, 0.13, 0.165))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 14)
	card.get_child(0).add_child(row)

	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_PASS
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)
	var head_row := HBoxContainer.new()
	head_row.mouse_filter = Control.MOUSE_FILTER_PASS
	head_row.add_theme_constant_override("separation", 10)
	info.add_child(head_row)
	_add_text(head_row, String(quest["name"]), 17, UiKit.DIM if is_done else UiKit.TEXT)
	head_row.add_child(UiKit.label(status_text, 12, status_col))
	_add_text(info, String(quest["brief"]), 14, UiKit.DIM if is_done else Color(0.86, 0.84, 0.78))
	if is_done:
		return card

	_add_text(info, objective, 14, status_col if state == "turnin" else UiKit.GOLD)
	_add_text(info, "Reward: %s" % reward, 14, Color(0.95, 0.90, 0.76))
	if state == "active":
		return card
	var btn := UiKit.button("TURN IN" if state == "turnin" else "ACCEPT QUEST", Vector2(150.0, 56.0), 15)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	UiKit.set_highlight(btn, true)
	btn.pressed.connect(on_claim if state == "turnin" else on_accept)
	row.add_child(btn)
	return card


func _show_notice(text: String, col: Color) -> void:
	_notice_label.text = text
	_notice_label.add_theme_color_override("font_color", col)
	_notice_label.visible = true


func _open_base() -> void:
	visible = true
	_scroll.scroll_vertical = 0
	get_tree().paused = true
	get_tree().quit_on_go_back = false


func close_modal() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	get_tree().set_deferred("quit_on_go_back", true)
	var cb := _close_cb
	_close_cb = Callable()
	closed.emit()
	if cb.is_valid():
		cb.call()


func _resolve_portrait_id(title: String) -> String:
	var low := title.to_lower()
	if "orin" in low:
		return "orin"
	if "mira" in low:
		return "mira"
	if "maren" in low:
		return "maren"
	if "innkeeper" in low or "sunken flask" in low:
		return "innkeeper"
	if "sera" in low:
		return "sera"
	if "bram" in low:
		return "bram"
	return ""


func _set_header(title: String, role: String, accent: Color) -> void:
	_speaker_name.text = title
	_speaker_name.add_theme_color_override("font_color", accent)
	_speaker_role.text = role
	_accent_bar.color = Color(accent.r, accent.g, accent.b, 0.72)
	if _portrait_host != null:
		for c in _portrait_host.get_children():
			c.queue_free()
		var pid := _resolve_portrait_id(title)
		_portrait_host.add_child(UiKit.make_portrait_badge(pid, title, 74.0, accent))


func _clear_body_and_footer() -> void:
	for c in _body.get_children():
		c.queue_free()
		_body.remove_child(c)
	for c in _footer.get_children():
		c.queue_free()
		_footer.remove_child(c)


func _add_card(border: Color = Color(0.24, 0.27, 0.33), bg: Color = Color(0.105, 0.12, 0.15)) -> VBoxContainer:
	var card := _make_card(border, bg)
	_body.add_child(card)
	return card.get_child(0)


func _make_card(border: Color, bg: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var tint := Color(1.0, 0.98, 0.94, 1.0) if border == UiKit.GOLD else Color.WHITE
	card.add_theme_stylebox_override("panel", UiKit.card_recessed(14.0, tint))
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	return card


func _add_prose(parent: Control, text: String, font_size: int, color: Color) -> void:
	var lbl := UiKit.prose(text, font_size, color)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(lbl)


func _add_text(parent: Control, text: String, font_size: int, color: Color) -> void:
	var lbl := UiKit.label(text, font_size, color)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(lbl)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		close_modal()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_modal()

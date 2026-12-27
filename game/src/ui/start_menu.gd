extends CanvasLayer
class_name StartMenu
## Atmospheric dark-fantasy Game Start Menu over the live 3D ruined cliffside backdrop.
## Supports Continue, New Delve (with slot picker), and Load / Delete across 3 save slots.

signal continue_requested(slot: int)
signal new_delve_requested(slot: int, start_at_camp: bool)

var _root: Control
var _main_box: VBoxContainer
var _slots_box: VBoxContainer
var _slots_list: VBoxContainer
var _slots_title: Label
var _continue_btn: Button
var _mode_new: bool = false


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
	panel.custom_minimum_size = Vector2(560.0, 0.0)
	var style := UiKit.box(Color(0.06, 0.075, 0.10, 0.92), Color(0.56, 0.48, 0.34), 2, 12)
	style.set_content_margin_all(28.0)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	panel.add_child(stack)

	var title := UiKit.label("PALE STRATA", 40, Color(0.95, 0.88, 0.72))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(title)

	var sub := UiKit.label("DESCEND THE BURIED LAYERS  ·  STRATUM I", 14, Color(0.58, 0.76, 0.86))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(sub)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 2.0)
	divider.color = Color(0.46, 0.40, 0.30, 0.65)
	stack.add_child(divider)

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

	var foot := UiKit.label("Class: The Delver (Monolith Pick-Hammer)  ·  3 Save Slots", 13, UiKit.DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main_box.add_child(foot)

	# Save slot picker sub-panel
	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 10)
	_slots_box.visible = false
	stack.add_child(_slots_box)

	_slots_title = UiKit.label("SELECT SAVE SLOT", 17, UiKit.GOLD)
	_slots_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slots_box.add_child(_slots_title)

	_slots_list = VBoxContainer.new()
	_slots_list.add_theme_constant_override("separation", 8)
	_slots_box.add_child(_slots_list)

	var back_btn := UiKit.button("BACK", Vector2(0.0, 48.0), 15)
	back_btn.pressed.connect(_show_main)
	_slots_box.add_child(back_btn)


func _show_main() -> void:
	_main_box.visible = true
	_slots_box.visible = false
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
	_main_box.visible = false
	_slots_box.visible = true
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
			btn.pressed.connect(func() -> void: new_delve_requested.emit(slot, true))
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

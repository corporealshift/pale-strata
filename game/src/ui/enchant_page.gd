extends HBoxContainer
class_name EnchantPage
## Lithic Enchanting & Strata Tonic Apothecary panel.
## Imbue gear with salvaged Strata Shards + Gold, and stock up on tactical Tonics.

var _selected_uid: int = -1
var _currency_label: Label
var _item_list: VBoxContainer
var _selected_header: Label
var _ench_list: VBoxContainer
var _tonic_list: VBoxContainer
var _feedback: Label


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 18)

	# Left column: Equipped & bag items eligible for enchanting
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 400.0
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	add_child(left)

	_currency_label = UiKit.label("", 17, UiKit.GOLD)
	left.add_child(_currency_label)
	left.add_child(UiKit.label("Tap an equipped or bag item to imbue:", 14, UiKit.DIM))

	var scroll_items := ScrollContainer.new()
	scroll_items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_items.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll_items)
	_item_list = VBoxContainer.new()
	_item_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_item_list.add_theme_constant_override("separation", 6)
	scroll_items.add_child(_item_list)

	# Right column: Enchantment recipes + Tonic apothecary
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	add_child(right)

	_selected_header = UiKit.label("Select an item on the left", 17, UiKit.GOLD)
	right.add_child(_selected_header)

	_feedback = UiKit.label("", 14, Color(0.45, 0.90, 1.0))
	right.add_child(_feedback)

	var scroll_ench := ScrollContainer.new()
	scroll_ench.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_ench.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll_ench)
	_ench_list = VBoxContainer.new()
	_ench_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ench_list.add_theme_constant_override("separation", 6)
	scroll_ench.add_child(_ench_list)

	var sep := UiKit.label("STRATA TONICS (BUY WITH GOLD)", 15, UiKit.GOLD)
	right.add_child(sep)
	_tonic_list = VBoxContainer.new()
	_tonic_list.add_theme_constant_override("separation", 6)
	right.add_child(_tonic_list)


func refresh() -> void:
	_currency_label.text = "Shards: %d   ·   Gold: %d" % [GameState.inventory.shards, GameState.gold]

	for c in _item_list.get_children():
		c.queue_free()

	var all_items: Array[Dictionary] = []
	for slot: String in DataLoader.item_slots:
		if GameState.inventory.equipped.has(slot):
			all_items.append({"item": GameState.inventory.equipped[slot], "where": "EQUIPPED"})
	for item: Dictionary in GameState.inventory.bag:
		all_items.append({"item": item, "where": "BAG"})

	var sel_item := GameState.inventory.find_any(_selected_uid)
	if sel_item.is_empty() and not all_items.is_empty():
		_selected_uid = int(all_items[0]["item"]["uid"])
		sel_item = all_items[0]["item"]

	if all_items.is_empty():
		_item_list.add_child(UiKit.label("No gear yet. Defeat foes or open chests to find items.", 14, UiKit.DIM))
	else:
		for entry in all_items:
			var it: Dictionary = entry["item"]
			var uid := int(it["uid"])
			var ench_tag := ""
			if it.has("enchantment") and it["enchantment"] is Dictionary:
				ench_tag = "  ✦ %s" % String(it["enchantment"].get("name", ""))
			var btn := UiKit.button(
				"[%s] %s (%s)%s" % [entry["where"], String(it["name"]), String(it["slot"]).capitalize(), ench_tag],
				Vector2(0.0, 52.0),
				14
			)
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.add_theme_color_override("font_color", ItemText.rarity_color(it))
			UiKit.set_highlight(btn, uid == _selected_uid)
			btn.pressed.connect(func() -> void:
				_selected_uid = uid
				_feedback.text = ""
				refresh()
			)
			_item_list.add_child(btn)

	for c in _ench_list.get_children():
		c.queue_free()

	if sel_item.is_empty():
		_selected_header.text = "No item selected"
	else:
		_selected_header.text = "Imbue: %s (%s)" % [String(sel_item["name"]), String(sel_item["slot"]).capitalize()]
		var item_slot := String(sel_item.get("slot", ""))
		for ench_id: String in DataLoader.enchantments_by_id:
			var edef: Dictionary = DataLoader.enchantments_by_id[ench_id]
			if not (edef.get("slots", []) as Array).has(item_slot):
				continue
			var card := PanelContainer.new()
			var st := UiKit.box(Color(0.10, 0.12, 0.16), Color(0.24, 0.28, 0.34), 1, 6)
			st.set_content_margin_all(8.0)
			card.add_theme_stylebox_override("panel", st)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			card.add_child(row)
			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.add_child(UiKit.label("✦ %s" % String(edef["name"]), 15, Color(0.48, 0.90, 1.0)))
			info.add_child(UiKit.label("%s  ·  %d Shards, %dg" % [
				String(edef["description"]), int(edef["shard_cost"]), int(edef["gold_cost"])
			], 13, UiKit.DIM))
			row.add_child(info)
			var reason := GameState.can_enchant_item(sel_item, ench_id)
			var btn := UiKit.button("IMBUE" if reason.is_empty() else reason, Vector2(138.0, 46.0), 14)
			btn.disabled = not reason.is_empty()
			btn.pressed.connect(func() -> void:
				if GameState.enchant_item(_selected_uid, ench_id):
					AudioManager.play_sfx("level_up", 0.04, -5.0)
					SaveManager.auto_save()
					_feedback.text = "Imbued %s with %s!" % [String(sel_item["name"]), String(edef["name"])]
					refresh()
			)
			row.add_child(btn)
			_ench_list.add_child(card)

	for c in _tonic_list.get_children():
		c.queue_free()
	for tid: String in DataLoader.tonics_by_id:
		var tdef: Dictionary = DataLoader.tonics_by_id[tid]
		var count := GameState.get_tonic_count(tid)
		var cap := int(tdef.get("max_stack", 3))
		var cost := int(tdef.get("gold_cost", 30))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl := UiKit.label("%s (%d/%d) — %s" % [String(tdef["name"]), count, cap, String(tdef["description"])], 13, Color(String(tdef.get("color_hex", "#ffffff"))))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lbl)
		var b_btn := UiKit.button("BUY %dg" % cost if count < cap else "FULL", Vector2(118.0, 42.0), 13)
		b_btn.disabled = count >= cap or GameState.gold < cost
		b_btn.pressed.connect(func() -> void:
			if GameState.buy_tonic(tid):
				AudioManager.play_sfx("loot_drop", 0.08, -6.0)
				SaveManager.auto_save()
				_feedback.text = "Bought %s!" % String(tdef["name"])
				refresh()
		)
		row.add_child(b_btn)
		_tonic_list.add_child(row)

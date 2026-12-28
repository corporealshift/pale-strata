extends HBoxContainer
class_name StashPage
## Persistent 24-slot Camp Stash paired with Carried Bag for one-tap store/withdraw.
## One button changes the order of both lists. The order is only for show.

enum Order { FOUND, SLOT, RARITY, LEVEL }

const ORDER_NAMES: Dictionary = {
	Order.FOUND: "AS FOUND", Order.SLOT: "BY SLOT", Order.RARITY: "BY RARITY", Order.LEVEL: "BY LEVEL",
}

var _order: Order = Order.FOUND
var _order_btn: Button

var _stash_header: Label
var _bag_header: Label
var _stash_list: VBoxContainer
var _bag_list: VBoxContainer


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 18)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	add_child(left)
	_stash_header = UiKit.label("CAMP STASH", 17, UiKit.GOLD)
	_stash_header.custom_minimum_size.y = 48.0
	_stash_header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left.add_child(_stash_header)
	var s1 := ScrollContainer.new()
	s1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s1.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(s1)
	_stash_list = VBoxContainer.new()
	_stash_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stash_list.add_theme_constant_override("separation", 6)
	s1.add_child(_stash_list)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	add_child(right)
	var top := HBoxContainer.new()
	right.add_child(top)
	_bag_header = UiKit.label("CARRIED BAG", 17, UiKit.TEXT)
	_bag_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_bag_header)
	_order_btn = UiKit.button("", Vector2(190.0, 48.0), 14)
	_order_btn.pressed.connect(func() -> void:
		_order = ((_order + 1) % Order.size()) as Order
		refresh()
	)
	top.add_child(_order_btn)
	var s2 := ScrollContainer.new()
	s2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(s2)
	_bag_list = VBoxContainer.new()
	_bag_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bag_list.add_theme_constant_override("separation", 6)
	s2.add_child(_bag_list)


func refresh() -> void:
	var inv := GameState.inventory
	_stash_header.text = "CAMP STASH  (%d / %d)" % [inv.stash.size(), Inventory.STASH_SIZE]
	_bag_header.text = "CARRIED BAG  (%d / %d)" % [inv.bag.size(), Inventory.BAG_SIZE]

	_order_btn.text = "SORT: %s" % ORDER_NAMES[_order]

	for c in _stash_list.get_children():
		c.queue_free()
	for c in _bag_list.get_children():
		c.queue_free()

	if inv.stash.is_empty():
		_stash_list.add_child(UiKit.label("Empty stash. Store spare relics or alternate gear here.", 14, UiKit.DIM))
	else:
		for item in _in_order(inv.stash):
			_stash_list.add_child(_make_row(item, "TAKE", func() -> void:
				if inv.take_from_stash(int(item["uid"])):
					SaveManager.auto_save()
					refresh()
			))

	if inv.bag.is_empty():
		_bag_list.add_child(UiKit.label("Carried bag is empty.", 14, UiKit.DIM))
	else:
		for item in _in_order(inv.bag):
			_bag_list.add_child(_make_row(item, "STORE", func() -> void:
				if inv.move_to_stash(int(item["uid"])):
					SaveManager.auto_save()
					refresh()
			))


func _in_order(items: Array[Dictionary]) -> Array[Dictionary]:
	var sorted := items.duplicate()
	var rarities := DataLoader.rarities_by_id.keys()
	var rank := func(item: Dictionary) -> Array:
		var slot := DataLoader.item_slots.find(item["slot"])
		var rarity := -rarities.find(item["rarity"])
		var level := -int(item["item_level"])
		match _order:
			Order.SLOT:
				return [slot, rarity, level]
			Order.RARITY:
				return [rarity, level, slot]
		return [level, rarity, slot]
	if _order != Order.FOUND:
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			# The uid settles ties, so equal items never swap places.
			return rank.call(a) + [int(a["uid"])] < rank.call(b) + [int(b["uid"])]
		)
	return sorted


func _make_row(item: Dictionary, btn_text: String, action: Callable) -> Control:
	var card := PanelContainer.new()
	var st := UiKit.box(Color(0.10, 0.115, 0.15), Color(0.24, 0.27, 0.33), 1, 6)
	st.set_content_margin_all(8.0)
	card.add_theme_stylebox_override("panel", st)
	# Lets a drag that starts on a row scroll the list.
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(UiKit.label(ItemText.display_name(item), 15, ItemText.rarity_color(item)))
	col.add_child(UiKit.label(ItemText.type_line(item), 12, UiKit.DIM))
	var set_lines := ItemText.set_lines(item, GameState.inventory.equipped)
	if not set_lines.is_empty():
		col.add_child(UiKit.label(set_lines[0]["text"], 12, ItemText.SET_COLOR))
	row.add_child(col)
	var btn := UiKit.button(btn_text, Vector2(96.0, 44.0), 14)
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.pressed.connect(action)
	row.add_child(btn)
	return card

extends HBoxContainer
class_name GearPage
## Gear tab of the character modal: worn gear, the slot bag, and a detail panel that
## compares the selected bag item with what is worn in the same slot.

const BAG_COLUMNS: int = 6

# Exactly one of these is set while something is selected.
var _selected_uid: int = -1
var _selected_slot: String = ""
# Salvaging a rare or relic, or a whole rarity, needs a second tap: "" or the armed action
var _armed: String = ""

var _worn_tiles: Dictionary = {}
var _bag_tiles: Array[ItemTile] = []
var _bag_label: Label
var _shard_label: Label
var _name_label: Label
var _detail: RichTextLabel
var _equip_btn: Button
var _salvage_btn: Button
var _bulk_btn: Button
var _bulk_magic_btn: Button


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 22)

	var worn := VBoxContainer.new()
	worn.add_theme_constant_override("separation", 10)
	add_child(worn)
	worn.add_child(UiKit.label("Worn", 18, UiKit.GOLD))
	var worn_grid := GridContainer.new()
	worn_grid.columns = 2
	worn_grid.add_theme_constant_override("h_separation", 12)
	worn_grid.add_theme_constant_override("v_separation", 8)
	worn.add_child(worn_grid)
	for slot in DataLoader.item_slots:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var tile := ItemTile.new()
		tile.pressed.connect(_select_worn.bind(slot))
		cell.add_child(tile)
		var caption := UiKit.label(String(DataLoader.item_slot_names[slot]), 13, UiKit.DIM)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(caption)
		worn_grid.add_child(cell)
		_worn_tiles[slot] = tile

	var bag := VBoxContainer.new()
	bag.add_theme_constant_override("separation", 10)
	add_child(bag)
	_bag_label = UiKit.label("", 18, UiKit.GOLD)
	bag.add_child(_bag_label)
	var bag_grid := GridContainer.new()
	bag_grid.columns = BAG_COLUMNS
	bag_grid.add_theme_constant_override("h_separation", 8)
	bag_grid.add_theme_constant_override("v_separation", 8)
	bag.add_child(bag_grid)
	for i in range(Inventory.BAG_SIZE):
		var tile := ItemTile.new()
		tile.pressed.connect(_select_bag.bind(i))
		bag_grid.add_child(tile)
		_bag_tiles.append(tile)
	_shard_label = UiKit.label("", 15, UiKit.DIM)
	bag.add_child(_shard_label)
	_bulk_btn = UiKit.button("", Vector2(0.0, 52.0))
	_bulk_btn.pressed.connect(_on_bulk_salvage.bind(false))
	bag.add_child(_bulk_btn)
	_bulk_magic_btn = UiKit.button("", Vector2(0.0, 52.0))
	_bulk_magic_btn.pressed.connect(_on_bulk_salvage.bind(true))
	bag.add_child(_bulk_magic_btn)

	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 10)
	add_child(detail)
	_name_label = UiKit.label("", 20, UiKit.TEXT)
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_name_label)
	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_theme_font_size_override("normal_font_size", 15)
	_detail.add_theme_color_override("default_color", UiKit.TEXT)
	detail.add_child(_detail)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	detail.add_child(actions)
	_equip_btn = UiKit.button("", Vector2(0.0, 60.0))
	_equip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_btn.pressed.connect(_on_equip)
	actions.add_child(_equip_btn)
	_salvage_btn = UiKit.button("", Vector2(0.0, 60.0))
	_salvage_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_salvage_btn.pressed.connect(_on_salvage)
	actions.add_child(_salvage_btn)


func reset_selection() -> void:
	_selected_slot = ""
	_armed = ""
	var bag := GameState.inventory.bag
	# The newest find is usually what the player opened the bag for.
	_selected_uid = int(bag.back()["uid"]) if not bag.is_empty() else -1


# --- Actions ------------------------------------------------------------------------

func _select_bag(index: int) -> void:
	var bag := GameState.inventory.bag
	_selected_slot = ""
	_selected_uid = int(bag[index]["uid"]) if index < bag.size() else -1
	_armed = ""
	refresh()


func _select_worn(slot: String) -> void:
	_selected_uid = -1
	_selected_slot = slot
	_armed = ""
	refresh()


func _on_equip() -> void:
	_armed = ""
	if _selected_uid >= 0:
		var slot := String(GameState.inventory.find_in_bag(_selected_uid)["slot"])
		if GameState.equip_item(_selected_uid):
			_selected_uid = -1
			_selected_slot = slot
	elif GameState.inventory.unequip(_selected_slot):
		_selected_uid = int(GameState.inventory.bag.back()["uid"])
		_selected_slot = ""
	refresh()


func _on_salvage() -> void:
	var item := GameState.inventory.find_in_bag(_selected_uid)
	if String(item["rarity"]) in ["rare", "unique"] and _armed != "item":
		_armed = "item"
	else:
		_armed = ""
		GameState.inventory.salvage(_selected_uid)
		_selected_uid = -1
	refresh()


func _on_bulk_salvage(with_magic: bool) -> void:
	var mode := "bulk_magic" if with_magic else "bulk"
	if _armed != mode:
		_armed = mode
	else:
		_armed = ""
		GameState.inventory.salvage_all("normal")
		if with_magic:
			GameState.inventory.salvage_all("magic")
	refresh()


## Total shards the bag's given rarities would give up right now.
func _bulk_shards(rarities: Array) -> int:
	var total := 0
	for item: Dictionary in GameState.inventory.bag:
		if rarities.has(String(item["rarity"])):
			total += ItemText.salvage_value(item)
	return total


# --- Refresh ---------------------------------------------------------------------------

func refresh() -> void:
	var inventory := GameState.inventory
	for slot: String in _worn_tiles:
		_worn_tiles[slot].show_item(inventory.equipped.get(slot, {}), slot == _selected_slot, true, slot)
	for i in range(_bag_tiles.size()):
		var item: Dictionary = inventory.bag[i] if i < inventory.bag.size() else {}
		var usable := item.is_empty() or GameState.get_item_missing_requirements(item).is_empty()
		_bag_tiles[i].show_item(item, not item.is_empty() and int(item["uid"]) == _selected_uid, usable)
	_bag_label.text = "Bag  %d / %d" % [inventory.bag.size(), Inventory.BAG_SIZE]
	var camp_hint := "   ·   Town/Camp only: Stash / Enchant / Shop" if not GameState.is_safe_hub() else ""
	_shard_label.text = "Gold: %d    Strata shards: %d%s" % [GameState.gold, inventory.shards, camp_hint]

	var normal_count := inventory.count_rarity("normal")
	var magic_count := inventory.count_rarity("magic")
	_bulk_btn.disabled = normal_count == 0
	_bulk_btn.visible = GameState.is_safe_hub()
	_bulk_magic_btn.visible = GameState.is_safe_hub() and magic_count > 0
	if _armed == "bulk":
		_bulk_btn.text = "CONFIRM: SALVAGE %d NORMAL (+%d SHARDS)" % [normal_count, _bulk_shards(["normal"])]
	else:
		_bulk_btn.text = "SALVAGE ALL NORMAL (%d · +%d)" % [normal_count, _bulk_shards(["normal"])]
	UiKit.set_highlight(_bulk_btn, _armed == "bulk")
	if _armed == "bulk_magic":
		_bulk_magic_btn.text = "CONFIRM: SALVAGE %d NORMAL + %d MAGIC (+%d)" % [normal_count, magic_count, _bulk_shards(["normal", "magic"])]
	else:
		_bulk_magic_btn.text = "SALVAGE NORMAL + MAGIC (%d+%d · +%d)" % [normal_count, magic_count, _bulk_shards(["normal", "magic"])]
	UiKit.set_highlight(_bulk_magic_btn, _armed == "bulk_magic")
	_refresh_detail()


func _refresh_detail() -> void:
	var inventory := GameState.inventory
	var from_bag := _selected_uid >= 0
	var item: Dictionary = (
		inventory.find_in_bag(_selected_uid) if from_bag else inventory.equipped.get(_selected_slot, {})
	)
	_equip_btn.visible = not item.is_empty()
	_salvage_btn.visible = from_bag and not item.is_empty()
	if item.is_empty():
		_name_label.text = "Nothing selected" if _selected_slot.is_empty() else "Empty slot"
		_name_label.add_theme_color_override("font_color", UiKit.DIM)
		_detail.text = "Tap an item to see what it does."
		return

	_name_label.text = ItemText.display_name(item)
	_name_label.add_theme_color_override("font_color", ItemText.rarity_color(item))
	var missing := GameState.get_item_missing_requirements(item) if from_bag else ""
	_detail.text = _build_detail(item, from_bag, missing)
	if from_bag:
		_equip_btn.text = "EQUIP"
		_equip_btn.disabled = not missing.is_empty()
		_salvage_btn.text = "CONFIRM" if _armed == "item" else "SALVAGE  +%d" % ItemText.salvage_value(item)
		UiKit.set_highlight(_salvage_btn, _armed == "item")
	else:
		_equip_btn.disabled = inventory.is_full()
		_equip_btn.text = "BAG IS FULL" if inventory.is_full() else "TAKE OFF"


func _build_detail(item: Dictionary, from_bag: bool, missing: String) -> String:
	var lines: PackedStringArray = [_tint(ItemText.type_line(item), UiKit.DIM)]
	if not missing.is_empty():
		lines.append(_tint("Needs %s, not counting gear" % missing, UiKit.BAD))
	lines.append("")
	var totals := ItemText.totals(item)
	for id: String in totals:
		lines.append(ItemText.describe(id, totals[id]))
	if from_bag:
		var worn_now: Dictionary = GameState.inventory.equipped.get(String(item["slot"]), {})
		if not worn_now.is_empty():
			var strip := ItemText.delta_strip(worn_now, item)
			if strip.is_empty():
				lines.append(_tint("vs equipped: no difference", UiKit.DIM))
			else:
				var parts: PackedStringArray = []
				for entry: Dictionary in strip:
					parts.append(_tint(String(entry["text"]), UiKit.GOOD if bool(entry["good"]) else UiKit.BAD))
				lines.append(_tint("vs equipped:  ", UiKit.DIM) + " · ".join(parts))
	var set_lines := ItemText.set_lines(item, GameState.inventory.equipped)
	if not set_lines.is_empty():
		lines.append("")
	for line in set_lines:
		lines.append(_tint(line["text"], ItemText.SET_COLOR if line["active"] else UiKit.DIM))
	var flavor := String(item.get("flavor", ""))
	if not flavor.is_empty():
		lines.append("")
		lines.append(_tint("[i]%s[/i]" % flavor, UiKit.DIM))

	if from_bag:
		lines.append("")
		var worn: Dictionary = GameState.inventory.equipped.get(item["slot"], {})
		if worn.is_empty():
			lines.append(_tint("Nothing worn in this slot", UiKit.DIM))
		else:
			lines.append(_tint("Compared with %s (level %d)" % [ItemText.display_name(worn), int(worn["item_level"])], UiKit.DIM))
			var deltas := ItemText.compare(worn, item)
			if deltas.is_empty():
				lines.append("No difference")
			_append_changes(lines, deltas)
		var set_changes := SetBonuses.get_swap_changes(GameState.inventory.equipped, item)
		if not set_changes.is_empty():
			lines.append(_tint("Set bonuses if equipped", UiKit.DIM))
			_append_changes(lines, set_changes)
	return "\n".join(lines)


func _append_changes(lines: PackedStringArray, changes: Dictionary) -> void:
	for id: String in changes:
		var color := UiKit.GOOD if ItemText.is_improvement(id, changes[id]) else UiKit.BAD
		lines.append(_tint(ItemText.describe(id, changes[id]), color))


func _tint(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]

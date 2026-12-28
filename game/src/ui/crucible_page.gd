extends HBoxContainer
class_name CruciblePage
## The Lithic Crucible (Town & Camp only):
## Select 1–3 bag items to Ascend (+2 Lv), Fuse 2 items into a merged hybrid,
## or Transmute 3 items into a guaranteed Rare / Unique Relic — plus brew Grand Elixirs
## by combining 2 different Strata Tonics!

var _selected_uids: Array[int] = []
var _currency_label: Label
var _bag_tiles: Array[ItemTile] = []
var _slot_tiles: Array[ItemTile] = []
var _recipe_title: Label
var _recipe_desc: Label
var _result_box: RichTextLabel
var _combine_btn: Button
var _clear_btn: Button
var _elixir_btn: Button
var _last_result_item: Dictionary = {}
var _last_feedback: String = ""


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 20)

	# Left column: Bag item picker grid (tap items to add/remove from Crucible slots!)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	add_child(left)
	_currency_label = UiKit.label("", 16, UiKit.GOLD)
	left.add_child(_currency_label)
	left.add_child(UiKit.label("Tap 1–3 bag items to place into the Crucible:", 13, UiKit.DIM))

	var bag_grid := GridContainer.new()
	bag_grid.columns = 6
	bag_grid.add_theme_constant_override("h_separation", 7)
	bag_grid.add_theme_constant_override("v_separation", 7)
	left.add_child(bag_grid)
	for i in range(Inventory.BAG_SIZE):
		var tile := ItemTile.new()
		tile.pressed.connect(_toggle_bag_index.bind(i))
		bag_grid.add_child(tile)
		_bag_tiles.append(tile)

	# Tonic combination bar at bottom-left
	var elixir_row := HBoxContainer.new()
	elixir_row.add_theme_constant_override("separation", 8)
	left.add_child(elixir_row)
	var el_lbl := UiKit.label("Combine 2 different Tonics -> Grand Strata Elixir:", 13, Color(0.75, 0.92, 0.55))
	el_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elixir_row.add_child(el_lbl)
	_elixir_btn = UiKit.button("BREW ELIXIR", Vector2(168.0, 46.0), 13)
	_elixir_btn.pressed.connect(_on_brew_elixir)
	elixir_row.add_child(_elixir_btn)

	# Right column: 3 Crucible Input Sockets, Live Recipe Card, Result Preview & Transmute Button
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	add_child(right)

	right.add_child(UiKit.label("CRUCIBLE SOCKETS (1 = ASCEND · 2 = FUSE · 3 = TRANSMUTE)", 13, Color(0.54, 0.88, 0.98)))
	var sock_row := HBoxContainer.new()
	sock_row.add_theme_constant_override("separation", 12)
	right.add_child(sock_row)
	for si in range(3):
		var stile := ItemTile.new()
		stile.pressed.connect(_remove_socket.bind(si))
		sock_row.add_child(stile)
		_slot_tiles.append(stile)
	_clear_btn = UiKit.button("CLEAR", Vector2(94.0, 74.0), 14)
	_clear_btn.pressed.connect(func() -> void:
		_selected_uids.clear()
		refresh()
	)
	sock_row.add_child(_clear_btn)

	_recipe_title = UiKit.label("", 19, UiKit.GOLD)
	right.add_child(_recipe_title)
	_recipe_desc = UiKit.label("", 14, UiKit.TEXT)
	_recipe_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_recipe_desc)

	_result_box = RichTextLabel.new()
	_result_box.bbcode_enabled = true
	_result_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_result_box.add_theme_font_size_override("normal_font_size", 14)
	_result_box.add_theme_color_override("default_color", UiKit.TEXT)
	right.add_child(_result_box)

	_combine_btn = UiKit.button("COMBINE", Vector2(0.0, 62.0), 17)
	UiKit.set_highlight(_combine_btn, true)
	_combine_btn.pressed.connect(_on_combine)
	right.add_child(_combine_btn)


func reset_selection() -> void:
	_selected_uids.clear()
	_last_feedback = ""


func _toggle_bag_index(idx: int) -> void:
	var bag := GameState.inventory.bag
	if idx >= bag.size():
		return
	var uid := int(bag[idx]["uid"])
	if _selected_uids.has(uid):
		_selected_uids.erase(uid)
	elif _selected_uids.size() < 3:
		_selected_uids.append(uid)
	_last_feedback = ""
	refresh()


func _remove_socket(sock_idx: int) -> void:
	if sock_idx < _selected_uids.size():
		_selected_uids.remove_at(sock_idx)
		refresh()


func _on_combine() -> void:
	var res := ItemCombiner.execute(_selected_uids)
	if res.is_empty():
		return
	AudioManager.play_sfx("crucible_transmute", 0.04, -2.5)
	_selected_uids.clear()
	_last_result_item = res["item"]
	_last_feedback = String(res["text"])
	refresh()


func _on_brew_elixir() -> void:
	if ItemCombiner.brew_grand_elixir():
		AudioManager.play_sfx("skill_cast_crystal", 0.05, -4.0)
		_last_result_item = {}
		_last_feedback = "Brewed Grand Strata Elixir! (+Armor, +Damage, +Crit, +Energy Regen for 40s)"
		refresh()


func refresh() -> void:
	# Prune stale UIDs if bag changed
	for i in range(_selected_uids.size() - 1, -1, -1):
		if GameState.inventory.find_in_bag(_selected_uids[i]).is_empty():
			_selected_uids.remove_at(i)

	var inv := GameState.inventory
	_currency_label.text = "Shards: %d   ·   Gold: %d   ·   Bag: %d/%d" % [inv.shards, GameState.gold, inv.bag.size(), Inventory.BAG_SIZE]

	for i in range(_bag_tiles.size()):
		var item: Dictionary = inv.bag[i] if i < inv.bag.size() else {}
		var is_sel := (not item.is_empty()) and _selected_uids.has(int(item["uid"]))
		_bag_tiles[i].show_item(item, is_sel, true)

	var sel_items: Array[Dictionary] = []
	for si in range(3):
		if si < _selected_uids.size():
			var it := inv.find_in_bag(_selected_uids[si])
			sel_items.append(it)
			_slot_tiles[si].show_item(it, true, true)
		else:
			_slot_tiles[si].show_item({}, false, true)

	var rec := ItemCombiner.describe_recipe(sel_items)
	_recipe_title.text = String(rec["title"])
	var cost_txt := ""
	if int(rec["shards"]) > 0 or int(rec["gold"]) > 0:
		cost_txt = "\nCost: %d Shards%s" % [int(rec["shards"]), (", %dg" % int(rec["gold"])) if int(rec["gold"]) > 0 else ""]
	_recipe_desc.text = String(rec["desc"]) + cost_txt

	var err := ItemCombiner.can_execute(_selected_uids)
	_combine_btn.disabled = not err.is_empty()
	_combine_btn.text = String(rec["btn"]) if err.is_empty() else err
	_clear_btn.disabled = _selected_uids.is_empty()

	var el_err := ItemCombiner.can_brew_grand_elixir()
	_elixir_btn.disabled = not el_err.is_empty()
	_elixir_btn.text = "BREW ELIXIR" if el_err.is_empty() else el_err

	# Show either the newly forged item stats or a preview of selected items!
	var lines: PackedStringArray = []
	if not _last_feedback.is_empty():
		lines.append("[color=#7ce88c]%s[/color]\n" % _last_feedback)
	if not _last_result_item.is_empty() and sel_items.is_empty():
		var col := ItemText.rarity_color(_last_result_item).to_html(false)
		lines.append("[color=#%s]%s[/color]" % [col, ItemText.display_name(_last_result_item)])
		lines.append("[color=#99a0ad]%s[/color]" % ItemText.type_line(_last_result_item))
		var totals := ItemText.totals(_last_result_item)
		for id: String in totals:
			lines.append("• " + ItemText.describe(id, totals[id]))
	elif not sel_items.is_empty():
		for idx in range(sel_items.size()):
			var it := sel_items[idx]
			var col := ItemText.rarity_color(it).to_html(false)
			lines.append("Slot %d: [color=#%s]%s[/color] (Lv %d %s)" % [idx + 1, col, ItemText.display_name(it), int(it["item_level"]), String(it["slot"]).capitalize()])
			var totals := ItemText.totals(it)
			var mods: PackedStringArray = []
			for id: String in totals:
				mods.append(ItemText.describe(id, totals[id]))
			lines.append("   " + " · ".join(mods))
	else:
		lines.append("[color=#99a0ad]Recipes:\n• 1 Item + 6 Shards + 60g -> Ascend (+2 Item Level)\n• 2 Items + 3 Shards + 25g -> Fuse Hybrid (merges stats + upgrades rarity)\n• 3 Items + 2 Shards -> Transmute into a fresh Rare (3 Rares -> Relic!)\n• 2 Different Tonics -> Grand Strata Elixir[/color]")
	_result_box.text = "\n".join(lines)

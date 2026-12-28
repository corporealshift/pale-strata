class_name SpecialistServicesPanel
extends VBoxContainer
## The service page of a specialist's conversation: tempering, reforging, survey charts, camp
## blessings or the field still. Which one is shown follows from camp_services.json.

## A result worth telling the player about.
signal notice(text: String, color: Color)

var _member_id: String = ""
var _accent: Color = UiKit.GOLD


## The service this crew member offers, with a "kind", or {} for those who only have work.
static func get_service(member_id: String) -> Dictionary:
	for kind: String in ["temper", "reforge", "survey_chart", "field_still"]:
		var entry: Dictionary = DataLoader.camp_services.get(kind, {})
		if entry.get("member", "") == member_id:
			return entry.merged({"kind": kind})
	for blessing: Dictionary in DataLoader.blessings_by_id.values():
		if blessing["member"] == member_id:
			return blessing.merged({"kind": "blessing"})
	return {}


func setup(member_id: String, accent: Color) -> void:
	_member_id = member_id
	_accent = accent
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 10)
	refresh()


func refresh() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var service := get_service(_member_id)
	if service.is_empty():
		return
	var intro := _add_card(_accent)
	intro.add_child(_text(String(service["name"]), 18, _accent))
	intro.add_child(_text("\"%s\"" % service["pitch"], 14, Color(0.84, 0.80, 0.72)))
	intro.add_child(_text(
		"You have %dg and %d Strata Shards." % [GameState.gold, GameState.inventory.shards], 14, UiKit.DIM
	))
	match String(service["kind"]):
		"temper":
			_build_temper()
		"reforge":
			_build_reforge()
		"survey_chart":
			_add_offer(
				String(service["name"]), String(service["description"]), "%dg" % int(service["gold"]),
				GameState.can_buy_survey_chart(), GameState.pending_survey_chart, func() -> void:
					if GameState.buy_survey_chart():
						_done("Survey Chart ready. It opens on the next charted floor you enter.")
			)
		"blessing":
			_build_blessing(service)
		"field_still":
			_add_offer("In Your Pack", String(service["description"]), "", "Active", true, Callable())


func _build_temper() -> void:
	var worn := GameState.inventory.equipped
	if worn.is_empty():
		_add_card().add_child(_text("Wear something first. I only work on gear that is being used.", 15, UiKit.DIM))
	for slot in DataLoader.item_slots:
		if not worn.has(slot):
			continue
		var item: Dictionary = worn[slot]
		var level := ItemServices.get_temper(item)
		var detail := "Fully tempered"
		if ItemServices.get_core_modifier(item).is_empty():
			detail = "Nothing here will take a temper"
		elif level < ItemServices.max_temper():
			detail = "+%d  →  +%d     %s" % [level, level + 1, _describe(ItemServices.get_temper_modifiers(item, level + 1))]
		var current := _describe(ItemServices.get_temper_modifiers(item))
		if not current.is_empty():
			detail = "Now: %s\n%s" % [current, detail]
		var uid := int(item["uid"])
		_add_item_row(item, detail, "TEMPER", ItemServices.get_temper_cost(item), ItemServices.can_temper(item), func() -> void:
			if ItemServices.temper(uid):
				_done("%s is tempered." % ItemText.display_name(GameState.inventory.find_any(uid)))
		)


func _build_reforge() -> void:
	var items: Array = GameState.inventory.equipped.values() + GameState.inventory.bag
	items = items.filter(func(item: Dictionary) -> bool: return not ItemServices.get_reforgeable(item).is_empty())
	if items.is_empty():
		_add_card().add_child(_text("Nothing you carry has a word in it. Bring me magic gear or better.", 15, UiKit.DIM))
	for item: Dictionary in items:
		var lines: PackedStringArray = []
		for index in ItemServices.get_reforgeable(item):
			var modifier: Dictionary = item["modifiers"][index]
			lines.append(ItemText.describe(ItemText.modifier_id(modifier), float(modifier["value"])))
		var uid := int(item["uid"])
		_add_item_row(
			item, "One of these changes:  " + "  ·  ".join(lines), "REFORGE",
			ItemServices.get_reforge_cost(item), ItemServices.can_reforge(item), func() -> void:
				var rng := RandomNumberGenerator.new()
				rng.randomize()
				var result := ItemServices.reforge(uid, rng)
				if not result.is_empty():
					_done("%s:   %s   →   %s" % [ItemText.display_name(result["item"]), result["before"], result["after"]])
		)


func _build_blessing(service: Dictionary) -> void:
	var blessing_id := String(service["id"])
	var active := GameState.camp_blessing == blessing_id
	var current := DataLoader.get_blessing_def(GameState.camp_blessing)
	var text := "%s Lasts until you come back to camp or town, or fall." % service["description"]
	if not current.is_empty() and not active:
		text += "\nReplaces %s." % current["name"]
	_add_offer(
		String(service["name"]), text, "%dg" % int(service["gold"]), GameState.can_buy_blessing(blessing_id), active,
		func() -> void:
			if GameState.buy_blessing(blessing_id):
				_done("%s is on you for the next delve." % service["name"])
	)


# --- Rows ---------------------------------------------------------------------------------

func _add_offer(title: String, text: String, price: String, problem: String, owned: bool, action: Callable) -> void:
	var row := _add_row(UiKit.GOOD if owned else _accent)
	var info := row.get_child(0)
	info.add_child(_text(title, 17, UiKit.TEXT))
	info.add_child(_text(text, 14, Color(0.86, 0.84, 0.78)))
	_add_button(row, "BUY  %s" % price, problem, action)


func _add_item_row(
	item: Dictionary, detail: String, verb: String, cost: Dictionary, problem: String, action: Callable
) -> void:
	var row := _add_row(ItemText.rarity_color(item).darkened(0.25))
	var tile := ItemTile.new()
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.show_item(item, false, true)
	row.add_child(tile)
	row.move_child(tile, 0)
	var info := row.get_child(1)
	info.add_child(_text(ItemText.display_name(item), 16, ItemText.rarity_color(item)))
	info.add_child(_text(detail, 14, Color(0.86, 0.84, 0.78)))
	_add_button(row, "%s\n%dg · %d Shards" % [verb, int(cost["gold"]), int(cost["shards"])], problem, action)


func _add_button(row: HBoxContainer, text: String, problem: String, action: Callable) -> void:
	var btn := UiKit.button(text if problem.is_empty() else problem.to_upper(), Vector2(168.0, 58.0), 14)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.disabled = not problem.is_empty()
	UiKit.set_highlight(btn, problem.is_empty())
	if action.is_valid():
		btn.pressed.connect(action)
	row.add_child(btn)


func _done(text: String) -> void:
	AudioManager.play_sfx("anvil_strike" if _member_id == "metallurgist" else "crucible_transmute", 0.04, -4.0)
	SaveManager.auto_save()
	notice.emit(text, UiKit.GOOD)
	# The button that was pressed is part of what gets rebuilt.
	refresh.call_deferred()


func _describe(modifiers: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	for modifier in modifiers:
		parts.append(ItemText.describe(ItemText.modifier_id(modifier), float(modifier["value"])))
	return ", ".join(parts)


func _add_row(border: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 14)
	_add_card(border).add_child(row)
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_PASS
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)
	return row


func _add_card(border: Color = Color(0.24, 0.27, 0.33)) -> VBoxContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var style := UiKit.box(Color(0.105, 0.12, 0.15), Color(border, 0.6), 1, 9)
	style.set_content_margin_all(12.0)
	card.add_theme_stylebox_override("panel", style)
	add_child(card)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_theme_constant_override("separation", 5)
	card.add_child(box)
	return box


func _text(text: String, font_size: int, color: Color) -> Label:
	var result := UiKit.label(text, font_size, color)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return result

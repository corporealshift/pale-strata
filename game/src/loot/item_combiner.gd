class_name ItemCombiner
extends RefCounted
## The Lithic Crucible (Diablo 2 Horadric Cube-inspired item transmutation & fusion):
##   - FUSE 2 GEAR ITEMS: merges affixes from both into a stronger, higher-ilvl hybrid!
##   - TRANSMUTE 3 GEAR ITEMS: forges a fresh Rare (or guaranteed Relic from 3 Rares!) at max ilvl + 1.
##   - ASCEND 1 GEAR ITEM: spends Shards + Gold to boost its item_level by +2 & rescale stats.
##   - COMBINE 2 TONICS: brews a Grand Strata Elixir combining every tonic buff at +50% duration!

const FUSE_SHARDS: int = 3
const FUSE_GOLD: int = 25
const TRANSMUTE_SHARDS: int = 2
const ASCEND_SHARDS: int = 6
const ASCEND_GOLD: int = 60


static func describe_recipe(selected_items: Array[Dictionary]) -> Dictionary:
	var n := selected_items.size()
	if n == 1:
		var it := selected_items[0]
		var lv := int(it.get("item_level", 1))
		return {
			"id": "ascend",
			"title": "ASCEND ITEM  (Lv %d -> Lv %d)" % [lv, lv + 2],
			"desc": "Infuses %s with raw strata essence, raising its Item Level by +2 and scaling all stats upward." % String(it["name"]),
			"shards": ASCEND_SHARDS,
			"gold": ASCEND_GOLD,
			"btn": "ASCEND (+2 LV)",
		}
	if n == 2:
		var a := selected_items[0]
		var b := selected_items[1]
		var next_lv := maxi(int(a["item_level"]), int(b["item_level"])) + 1
		var next_rar := _step_rarity_two(String(a["rarity"]), String(b["rarity"]))
		var rar_name := String(DataLoader.rarities_by_id[next_rar]["name"])
		return {
			"id": "fuse",
			"title": "FUSE 2 ITEMS  ->  Lv %d %s Hybrid" % [next_lv, rar_name],
			"desc": "Melts %s into %s, merging the strongest modifiers from BOTH items at Level %d (%s)!" % [
				String(b["name"]), String(a["name"]), next_lv, rar_name
			],
			"shards": FUSE_SHARDS,
			"gold": FUSE_GOLD,
			"btn": "FUSE ITEMS",
		}
	if n == 3:
		var max_lv := maxi(int(selected_items[0]["item_level"]), maxi(int(selected_items[1]["item_level"]), int(selected_items[2]["item_level"]))) + 1
		var all_rare := true
		for it in selected_items:
			if String(it["rarity"]) not in ["rare", "unique"]:
				all_rare = false
		var target_rar := "unique" if all_rare else "rare"
		var rname := String(DataLoader.rarities_by_id[target_rar]["name"])
		return {
			"id": "transmute",
			"title": "TRANSMUTE 3  ->  Lv %d %s" % [max_lv, rname],
			"desc": "Consumes all 3 items to forge a brand-new Level %d %s%s." % [
				max_lv, rname, " (3 Rares guarantee a Relic!)" if all_rare else ""
			],
			"shards": TRANSMUTE_SHARDS,
			"gold": 0,
			"btn": "TRANSMUTE 3",
		}
	return {
		"id": "",
		"title": "LITHIC CRUCIBLE",
		"desc": "Select 1 item to Ascend (+2 Lv), 2 items to Fuse their stats into a hybrid, or 3 items to Transmute into a Rare / Relic.",
		"shards": 0,
		"gold": 0,
		"btn": "SELECT 1-3 ITEMS",
	}


static func can_execute(selected_uids: Array[int]) -> String:
	var items := _resolve_bag_items(selected_uids)
	if items.size() != selected_uids.size() or items.is_empty() or items.size() > 3:
		return "Select 1 to 3 bag items"
	var rec := describe_recipe(items)
	if GameState.inventory.shards < int(rec["shards"]):
		return "Need %d Shards" % int(rec["shards"])
	if GameState.gold < int(rec["gold"]):
		return "Need %dg" % int(rec["gold"])
	return ""


## Executes the active Crucible combination. Returns { "item": Dictionary, "text": String } or {}.
static func execute(selected_uids: Array[int]) -> Dictionary:
	if not can_execute(selected_uids).is_empty():
		return {}
	var items := _resolve_bag_items(selected_uids)
	var rec := describe_recipe(items)
	GameState.inventory.shards -= int(rec["shards"])
	GameState.gold -= int(rec["gold"])

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var result_item: Dictionary = {}
	var msg := ""

	match String(rec["id"]):
		"ascend":
			result_item = _ascend(items[0])
			msg = "Ascended %s to Level %d!" % [String(result_item["name"]), int(result_item["item_level"])]
		"fuse":
			result_item = _fuse_two(items[0], items[1], rng)
			msg = "Fused %s (Lv %d %s)!" % [
				String(result_item["name"]),
				int(result_item["item_level"]),
				String(DataLoader.rarities_by_id[result_item["rarity"]]["name"]),
			]
		"transmute":
			var max_lv := maxi(int(items[0]["item_level"]), maxi(int(items[1]["item_level"]), int(items[2]["item_level"]))) + 1
			var all_rare := true
			for it in items:
				if String(it["rarity"]) not in ["rare", "unique"]:
					all_rare = false
			var forced := "unique" if all_rare else "rare"
			result_item = ItemGenerator.roll(max_lv, rng, forced)
			msg = "Transmuted %s (Lv %d %s)!" % [
				String(result_item["name"]),
				int(result_item["item_level"]),
				String(DataLoader.rarities_by_id[result_item["rarity"]]["name"]),
			]

	if result_item.is_empty():
		return {}

	# The best temper that went in comes out again.
	var temper := 0
	for it in items:
		temper = maxi(temper, ItemServices.get_temper(it))
	if temper > 0:
		result_item[ItemServices.TEMPER_KEY] = temper

	# Remove consumed items from bag cleanly
	for uid in selected_uids:
		_remove_bag_uid(uid)
	GameState.inventory.add(result_item)
	GameState.gold_changed.emit()
	SaveManager.auto_save()
	return {"item": result_item, "text": msg}


static func can_brew_grand_elixir() -> String:
	var have := 0
	for tid: String in ["stone_skin", "resonance_surge", "piercing_sight"]:
		if GameState.get_tonic_count(tid) > 0:
			have += 1
	if have < 2:
		return "Need 2 different Tonics"
	if GameState.get_tonic_count("grand_elixir") >= 3:
		return "Grand Elixir full (3/3)"
	return ""


static func brew_grand_elixir() -> bool:
	if not can_brew_grand_elixir().is_empty():
		return false
	var spent := 0
	for tid: String in ["stone_skin", "resonance_surge", "piercing_sight"]:
		if GameState.get_tonic_count(tid) > 0 and spent < 2:
			GameState.tonics[tid] = GameState.get_tonic_count(tid) - 1
			spent += 1
	GameState.grant_tonic("grand_elixir", 1)
	SaveManager.auto_save()
	return true


static func _ascend(item: Dictionary) -> Dictionary:
	var copy := item.duplicate(true)
	var old_lv := maxi(1, int(copy.get("item_level", 1)))
	var new_lv := old_lv + 2
	copy["item_level"] = new_lv
	var scaled_mods: Array = []
	for m: Dictionary in copy.get("modifiers", []):
		var mc := m.duplicate(true)
		var key := String(mc["key"])
		var is_affix := String(mc.get("source", "")) not in ["base", "unique"]
		var old_v := float(mc["value"])
		var base_mult := _flat_mult(old_lv, is_affix)
		var new_mult := _flat_mult(new_lv, is_affix)
		if ItemGenerator.SCALED_FLAT_KEYS.has(key):
			mc["value"] = maxf(old_v + 1.0, roundf(old_v * (new_mult / maxf(0.1, base_mult))))
		elif ItemGenerator.SCALED_PCT_KEYS.has(key):
			var p_step := 0.02 if not is_affix else 0.01
			var dir := -1.0 if old_v < 0.0 else 1.0
			var nv := snappedf(old_v + dir * p_step, 0.01)
			if key == "damage_taken_pct":
				nv = maxf(-0.26, nv)
			elif key == "crit_chance":
				nv = minf(0.18, nv)
			elif key == "cooldown_pct":
				nv = maxf(-0.16, nv)
			elif key == "move_speed_pct":
				nv = minf(0.28, nv)
			mc["value"] = nv
		scaled_mods.append(mc)
	copy["modifiers"] = scaled_mods
	if not String(copy["name"]).begins_with("Ascended "):
		copy["name"] = "Ascended " + String(copy["name"])
	return copy


static func _fuse_two(a: Dictionary, b: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var next_lv := maxi(int(a["item_level"]), int(b["item_level"])) + 1
	var next_rar := _step_rarity_two(String(a["rarity"]), String(b["rarity"]))
	if String(a["rarity"]) in ["rare", "unique"] and String(b["rarity"]) in ["rare", "unique"] and rng.randf() < 0.28:
		var relic := ItemGenerator.roll(next_lv, rng, "unique")
		if not relic.is_empty():
			return relic

	var base_def: Dictionary = DataLoader.item_bases_by_id.get(String(a["base_id"]), {})
	var fused := {
		"base_id": String(a["base_id"]),
		"slot": String(a["slot"]),
		"rarity": next_rar,
		"item_level": next_lv,
		"name": "Forged %s" % String(base_def.get("name", a["name"])),
		"unique_id": "",
		"modifiers": [],
	}
	# Fresh scaled base stats for the new higher item_level
	for bm: Dictionary in base_def.get("modifiers", []):
		var bc := bm.duplicate(true)
		bc["value"] = ItemGenerator._scale_value(String(bc["key"]), float(bc["value"]), next_lv, false)
		bc["source"] = "base"
		fused["modifiers"].append(bc)

	# Merge non-base modifiers from BOTH input items (up to 5 distinct fused affixes!)
	var seen_keys: Dictionary = {}
	var extra_mods: Array[Dictionary] = []
	for src_item in [a, b]:
		for m: Dictionary in src_item.get("modifiers", []):
			if String(m.get("source", "")) == "base":
				continue
			var mid := ItemText.modifier_id(m)
			if seen_keys.has(mid):
				# Boost existing shared affix slightly for synergy!
				var idx: int = seen_keys[mid]
				var ex := extra_mods[idx]
				var key := String(ex["key"])
				if ItemGenerator.SCALED_FLAT_KEYS.has(key):
					ex["value"] = roundf(float(ex["value"]) + float(m["value"]) * 0.45)
				elif ItemGenerator.SCALED_PCT_KEYS.has(key):
					ex["value"] = snappedf(float(ex["value"]) + float(m["value"]) * 0.35, 0.01)
			else:
				var mc := m.duplicate(true)
				seen_keys[mid] = extra_mods.size()
				extra_mods.append(mc)

	# Guarantee at least 2 affixes on Magic or 4 on Rare by rolling bonus affixes if needed!
	var min_aff := 4 if next_rar == "rare" else 2
	if extra_mods.size() < min_aff:
		var bonus_item := ItemGenerator.roll(next_lv, rng, next_rar)
		for bm: Dictionary in bonus_item.get("modifiers", []):
			if String(bm.get("source", "")) == "base":
				continue
			var mid := ItemText.modifier_id(bm)
			if not seen_keys.has(mid) and extra_mods.size() < min_aff:
				seen_keys[mid] = extra_mods.size()
				extra_mods.append(bm.duplicate(true))

	for em in extra_mods.slice(0, 5):
		fused["modifiers"].append(em)

	# Carry over enchantment if either item was enchanted
	if a.has("enchantment"):
		fused["enchantment"] = (a["enchantment"] as Dictionary).duplicate(true)
	elif b.has("enchantment"):
		fused["enchantment"] = (b["enchantment"] as Dictionary).duplicate(true)
	return fused


static func _step_rarity_two(ra: String, rb: String) -> String:
	var order := {"normal": 0, "magic": 1, "rare": 2, "unique": 3}
	var top := maxi(int(order.get(ra, 0)), int(order.get(rb, 0)))
	if top <= 0:
		return "magic"
	return "rare"


static func _flat_mult(ilvl: int, is_affix: bool) -> float:
	var lv := maxf(0.0, float(ilvl - 1))
	return (1.0 + ItemGenerator.AFFIX_FLAT_GROWTH * lv) if is_affix else (1.0 + ItemGenerator.BASE_FLAT_GROWTH * lv + ItemGenerator.BASE_FLAT_QUAD * lv * lv)


static func _resolve_bag_items(uids: Array[int]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for uid in uids:
		var it := GameState.inventory.find_in_bag(uid)
		if not it.is_empty():
			out.append(it)
	return out


static func _remove_bag_uid(uid: int) -> void:
	for i in range(GameState.inventory.bag.size() - 1, -1, -1):
		if int(GameState.inventory.bag[i]["uid"]) == uid:
			GameState.inventory.bag.remove_at(i)
			GameState.inventory.changed.emit()
			return

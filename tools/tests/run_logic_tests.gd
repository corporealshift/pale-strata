extends SceneTree
## Headless logic tests. Run from the repository root:
##   godot --headless --path game -s ../tools/tests/run_logic_tests.gd
## Exits 0 when everything passes, 1 otherwise. Options go after "--":
##   --only=loot          run only the groups whose name contains "loot"
##   --require-wiring     fail if the hooks in docs/INTEGRATION_NOTES.md are missing
##
## This script must not name game classes: it compiles before the autoloads exist, so they
## are loaded at run time. Saves go to a separate user folder, never to the player's own.

const TEST_USER_DIR := "pale_strata_logic_tests"
const STATS: Array[String] = ["might", "dexterity", "resonance", "grit"]
const DAMAGE_TAGS: Array[String] = ["quake", "harmonic", "precision", "physical"]
const AIM_MODES: Array[String] = ["cone", "line", "self", "harpoon_bolt", "ground_point"]
const RARITIES: Array[String] = ["normal", "magic", "rare", "unique"]
const MAX_ITEM_LEVEL: int = 16


## Collects engine errors and warnings, so a push_error anywhere fails the test that caused it.
class ErrorLog extends Logger:
	var messages: Array[String] = []

	func _log_error(
		_function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, _error_type: int, _backtraces: Array[ScriptBacktrace]
	) -> void:
		var message := "%s (%s:%d)" % [rationale if not rationale.is_empty() else code, file, line]
		if not messages.has(message):
			messages.append(message)


var _log := ErrorLog.new()
var _passed: int = 0
var _failed: int = 0
var _group: String = ""

var data: Node
var state: Node
var Generator: GDScript
var Combiner: GDScript
var Sets: GDScript
var Text: GDScript
var Delve: GDScript
var Codex: GDScript
var Bag: GDScript


func _initialize() -> void:
	OS.add_logger(_log)
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting("application/config/custom_user_dir_name", TEST_USER_DIR)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	if not OS.get_user_data_dir().ends_with(TEST_USER_DIR):
		printerr("Refusing to run: saves would go to %s" % OS.get_user_data_dir())
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	data = root.get_node("DataLoader")
	state = root.get_node("GameState")
	Generator = load("res://src/loot/item_generator.gd")
	Combiner = load("res://src/loot/item_combiner.gd")
	Sets = load("res://src/loot/set_bonuses.gd")
	Text = load("res://src/loot/item_text.gd")
	Delve = load("res://src/core/delve_tracker.gd")
	Codex = load("res://src/core/codex_tracker.gd")
	Bag = load("res://src/loot/inventory.gd")

	var only := ""
	var require_wiring := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg == "--require-wiring":
			require_wiring = true

	var groups: Dictionary = {
		"data files": _test_data_files,
		"classes and skills": _test_classes_and_skills,
		"perks": _test_perks,
		"loot generator": _test_generator,
		"loot affixes and enchantments": _test_affixes_and_enchantments,
		"loot sets": _test_sets,
		"loot crucible": _test_crucible,
		"loot inventory": _test_inventory,
		"loot perks and salvage": _test_find_and_salvage,
		"delve content": _test_delve_content,
		"delve campaign": _test_campaign,
		"delve saves": _test_delve_saves,
		"codex": _test_codex,
		"dialogue": _test_dialogue,
		"services tempering": _test_tempering,
		"services reforging": _test_reforging,
		"services camp": _test_camp_services,
		"town quests": _test_town_quests,
		"act transitions": _test_act_transitions,
		"ambient lines": _test_ambient_lines,
		"elites": _test_elites,
		"bosses": _test_bosses,
		"anomalies": _test_anomalies,
		"cursed chests": _test_cursed_chests,
		"new skills": _test_new_skills,
		"feat trees": _test_feat_trees,
		"pale shelf": _test_pale_shelf,
		"landmarks": _test_landmarks,
		"feat page": _test_feat_page,
		"feat respec": _test_feat_respec,
		"skill runes": _test_skill_runes,
		"act 1 dungeons and ecology": _test_act1_dungeons,
		"balance": _test_balance,
		"audio assets": _test_audio_assets,
		"delta strip": _test_delta_strip,
		"ruin overworld stations": _test_ruin_overworld_stations,
	}
	_group = "scripts"
	_check(_log.messages.is_empty(), "every script loads: %s" % "; ".join(_log.messages))
	for group: String in groups:
		if not only.is_empty() and not group.contains(only):
			continue
		_group = group
		var failed_before := _failed
		var passed_before := _passed
		_log.messages.clear()
		groups[group].call()
		_check(_log.messages.is_empty(), "no engine errors: %s" % "; ".join(_log.messages))
		print("%s  %s  (%d checks)" % [
			"ok  " if _failed == failed_before else "FAIL", group, _passed + _failed - passed_before - failed_before
		])

	_report_wiring(require_wiring)
	print("\n%d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("  FAIL [%s] %s" % [_group, what])


func _equal(actual: Variant, expected: Variant, what: String) -> void:
	_check(actual == expected, "%s: expected %s, got %s" % [what, expected, actual])


func _rng(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


## A value after a trip through a save file: every number comes back as a float.
func _through_json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))


# --- Data ----------------------------------------------------------------------------------

func _test_data_files() -> void:
	for file in DirAccess.get_files_at("res://data"):
		if file.ends_with(".json"):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/" + file))
			_check(parsed is Dictionary, "%s is a JSON object" % file)
	data.reload_all()
	Delve._data = {}
	Codex._data = {}
	_check(not Delve.get_data().is_empty(), "delve_crew.json loads")
	_check(not Codex.get_data().is_empty(), "lore_codex.json loads")
	_check(_log.messages.is_empty(), "every file passes its validator")

	# The validators themselves have to notice mistakes.
	_expect_errors("a bad modifier key", func() -> void:
		data._validate_modifiers("test", [{"key": "no_such_key"}])
	)
	_expect_errors("a bad task", func() -> void:
		Delve._validate({"crew": [{"id": "x", "tasks": [{"id": "t", "objective": {"type": "nap"}}]}]})
	)
	_expect_errors("an unknown monster", func() -> void:
		Codex._validate({"bestiary": [{"id": "kitten"}]})
	)
	_expect_errors("a set with a missing piece", func() -> void:
		var set_def: Dictionary = data.sets_by_id["dredgers_rig"]
		var pieces: Array = set_def["pieces"]
		set_def["pieces"] = pieces.slice(1)
		data._validate_sets()
		set_def["pieces"] = pieces
	)


func _expect_errors(what: String, action: Callable) -> void:
	var before := _log.messages.duplicate()
	action.call()
	_check(_log.messages.size() > before.size(), "the validator reports %s" % what)
	_log.messages = before


func _test_classes_and_skills() -> void:
	_equal(data.classes_by_id.keys(), ["delver", "resonant", "surveyor"], "class ids")
	for class_id: String in data.classes_by_id:
		var def: Dictionary = data.classes_by_id[class_id]
		var weapon: Dictionary = Generator.make_starter_weapon(class_id)
		_equal(weapon.get("base_id"), def["starter_weapon"], "%s starter weapon" % class_id)
		_equal(weapon.get("slot"), "weapon", "%s starter weapon slot" % class_id)
		var needs: Dictionary = data.item_bases_by_id[def["starter_weapon"]].get("requirements", {})
		for skill_id: String in [def["primary_skill"]] + def["starting_skills"]:
			_equal(data.skills_by_id[skill_id]["owner_class"], class_id, "%s owns %s" % [class_id, skill_id])
			needs = needs.merged(data.skills_by_id[skill_id]["requirements"])
			for stat: String in data.skills_by_id[skill_id]["requirements"]:
				_check(
					int(def["base_stats"][stat]) >= int(data.skills_by_id[skill_id]["requirements"][stat]),
					"%s can use %s from the start" % [class_id, skill_id]
				)
		for stat: String in data.item_bases_by_id[def["starter_weapon"]].get("requirements", {}):
			_check(int(def["base_stats"][stat]) >= int(needs[stat]), "%s can hold its weapon" % class_id)
		var learnable: Array = data.skills_by_id.values().filter(func(s: Dictionary) -> bool:
			return s["owner_class"] == class_id and not ([def["primary_skill"]] + def["starting_skills"]).has(s["id"])
		)
		_check(learnable.size() >= 2, "%s has skills left to find" % class_id)

		state.init_character(class_id)
		_equal(state.active_class_id, class_id, "init_character")
		_check(state.get_skill_damage(def["primary_skill"]) > 10.0, "%s primary does damage" % class_id)
	state.init_character("delver")

	var labels: Array[String] = []
	for skill_id: String in data.skills_by_id:
		var skill: Dictionary = data.skills_by_id[skill_id]
		for key: String in ["name", "short_label", "description", "color_hex", "cooldown", "energy_cost", "range"]:
			_check(skill.has(key), "%s has %s" % [skill_id, key])
		_check(AIM_MODES.has(skill["aim_mode"]), "%s aim_mode" % skill_id)
		_check(skill["tags"].any(func(tag: String) -> bool: return DAMAGE_TAGS.has(tag)), "%s has a damage type" % skill_id)
		_check(float(skill["base_damage"]) > 0.0 and float(skill["tablet_weight"]) > 0.0, "%s numbers" % skill_id)
		for stat: String in skill["scaling"].keys() + skill["requirements"].keys():
			_check(STATS.has(stat), "%s uses stat %s" % [skill_id, stat])
		_check(not labels.has(skill["short_label"]) and skill["short_label"].length() <= 7, "%s short label" % skill_id)
		labels.append(skill["short_label"])


func _test_perks() -> void:
	_check(data.perks_by_id.size() >= 18, "at least 18 perks")
	for class_id: String in data.classes_by_id:
		state.init_character(class_id)
		state.character_level = 60
		state.unspent_perk_points = 200
		# Keep taking whatever is offered: every perk in the pool must become reachable.
		var progress := true
		while progress:
			progress = false
			for perk_id: String in data.perks_by_id:
				if state.is_perk_in_pool(perk_id) and state.take_perk(perk_id):
					progress = true
		var pool: Array = data.perks_by_id.keys().filter(state.is_perk_in_pool)
		_check(pool.size() >= 12, "%s has a real choice of perks" % class_id)
		for perk_id: String in pool:
			_equal(state.get_perk_rank(perk_id), int(data.perks_by_id[perk_id]["max_rank"]), "%s masters %s" % [class_id, perk_id])
		_check(state.max_health > 50.0, "%s survives its own perks" % class_id)
	state.init_character("delver")


# --- Loot ----------------------------------------------------------------------------------

func _test_generator() -> void:
	state.init_character("delver")
	var problems: Dictionary = {}
	var seen_uniques: Dictionary = {}
	for level in range(1, MAX_ITEM_LEVEL + 1):
		for rarity in RARITIES + ([""] as Array[String]):
			for i in range(40):
				var run_seed := hash([level, rarity, i])
				var item: Dictionary = Generator.roll(level, _rng(run_seed), rarity)
				if item.get("name", "").is_empty():
					problems["empty name at level %d %s" % [level, rarity]] = true
				if not data.item_slots.has(item.get("slot", "")):
					problems["bad slot"] = true
				if rarity != "" and item.get("rarity") != rarity:
					problems["asked for %s, got %s at level %d" % [rarity, item.get("rarity"), level]] = true
				if not (item.get("visual_seed") is int) or item["visual_seed"] <= 0 or item["visual_seed"] > 0xFFFFFFFF:
					problems["bad visual_seed %s" % item.get("visual_seed")] = true
				if not (item.get("set_id") is String) or not (item.get("flavor") is String):
					problems["set_id or flavor missing"] = true
				if item != Generator.roll(level, _rng(run_seed), rarity):
					problems["same seed, different item"] = true
				if item["rarity"] == "unique":
					seen_uniques[item["unique_id"]] = true
					if item["flavor"].is_empty():
						problems["%s has no flavor" % item["unique_id"]] = true
				for modifier: Dictionary in item["modifiers"]:
					if is_zero_approx(float(modifier["value"])) or not data.MODIFIER_KEYS.has(modifier["key"]):
						problems["bad modifier %s" % modifier] = true
	_check(problems.is_empty(), "every roll is valid: %s" % [problems.keys()])
	for i in range(3000):
		seen_uniques[Generator.roll(MAX_ITEM_LEVEL, _rng(i), "unique")["unique_id"]] = true
	_equal(seen_uniques.size(), data.uniques_by_id.size(), "every relic can drop")

	var seeds: Dictionary = {}
	for i in range(200):
		seeds[Generator.roll(5, _rng(i))["visual_seed"]] = true
	_equal(seeds.size(), 200, "different items look different")
	_equal(Generator.make_starter_pick(), Generator.make_starter_pick(), "starter pick is deterministic")
	_check(Generator.make_starter_pick()["visual_seed"] is int, "starter pick has a visual_seed")

	var plain: Array = data.uniques_by_id.values().filter(func(u: Dictionary) -> bool: return not u.has("set_id"))
	for base_id: String in data.item_bases_by_id:
		_check(plain.any(func(u: Dictionary) -> bool: return u["base_id"] == base_id), "%s has a relic" % base_id)
	# Damage reduction adds up across slots and the game stops at -80%, so even the best
	# armor out of thousands must stay below that on its own.
	var best: Dictionary = {}
	for i in range(8000):
		var item: Dictionary = Generator.roll(MAX_ITEM_LEVEL, _rng(i), "rare" if i % 2 == 0 else "unique")
		best[item["slot"]] = minf(float(Text.totals(item).get("damage_taken_pct", 0.0)), best.get(item["slot"], 0.0))
	var total := 0.0
	for slot: String in best:
		total += best[slot]
	_check(total > -0.8 and total < -0.4, "best armor takes %d%% damage" % roundi(total * 100.0))
	# Drawbacks keep their size; benefits grow.
	var low: Dictionary = Generator._make_unique(data.uniques_by_id["last_argument"], 7)
	var high: Dictionary = Generator._make_unique(data.uniques_by_id["last_argument"], 16)
	_equal(Text.totals(low)["max_health_pct"], Text.totals(high)["max_health_pct"], "a drawback does not scale")
	_check(Text.totals(high)["crit_damage"] > Text.totals(low)["crit_damage"], "a benefit scales")


func _test_affixes_and_enchantments() -> void:
	for affix: Dictionary in data.affixes_by_id.values():
		var last_level := 0
		for tier: Dictionary in affix["tiers"]:
			_check(float(tier["min"]) <= float(tier["max"]), "%s tier range" % affix["id"])
			_check(int(tier["min_level"]) > last_level, "%s tiers climb" % affix["id"])
			last_level = int(tier["min_level"])
		_check(last_level <= MAX_ITEM_LEVEL, "%s tiers are reachable" % affix["id"])
		for slot: String in affix["slots"]:
			_check(data.item_slots.has(slot), "%s slot %s" % [affix["id"], slot])
	for key: String in data.MODIFIER_KEYS:
		_check(not Text.describe(key, 1.0).ends_with(key), "%s has player-facing text" % key)

	_check(data.enchantments_by_id.size() >= 12, "at least 12 glyphs")
	state.init_character("delver")
	var inventory: RefCounted = state.inventory
	for slot: String in data.item_slots:
		var fits: Array = data.enchantments_by_id.values().filter(func(e: Dictionary) -> bool: return e["slots"].has(slot))
		_check(fits.size() >= 3, "%s has glyphs to choose from" % slot)
	for ench_id: String in data.enchantments_by_id:
		var glyph: Dictionary = data.enchantments_by_id[ench_id]
		var item: Dictionary = _roll_for_slot(glyph["slots"][0])
		inventory.add(item)
		inventory.shards = int(glyph["shard_cost"])
		state.gold = int(glyph["gold_cost"])
		_check(state.enchant_item(item["uid"], ench_id), "%s can be imbued" % ench_id)
		_equal([inventory.shards, state.gold], [0, 0], "%s costs what it says" % ench_id)
		inventory.salvage(item["uid"])


func _roll_for_slot(slot: String) -> Dictionary:
	for i in range(500):
		var item: Dictionary = Generator.roll(5, _rng(i), "magic")
		if item["slot"] == slot:
			return item
	return {}


func _test_sets() -> void:
	var expected: Dictionary = {
		"dredgers_rig": {"max_health_pct": 0.18, "damage_taken_pct": -0.10, "damage_pct:quake": 0.35, "health_on_hit": 8.0},
		"survey_regalia": {"energy_regen_pct": 0.30, "cooldown_pct": -0.12, "damage_pct:harmonic": 0.38, "energy_on_kill": 10.0},
		"ossuary_kit": {"crit_chance": 0.12, "move_speed_pct": 0.14, "crit_damage": 0.50, "damage_pct:precision": 0.30},
		"choir_vestments": {"energy_regen_pct": 0.25, "cooldown_pct": -0.10, "damage_pct:harmonic": 0.32, "energy_on_kill": 12.0},
		"kiln_plate": {"might": 6.0, "damage_taken_pct": -0.06, "damage_pct:quake": 0.30, "health_on_hit": 7.0},
	}
	_equal(data.sets_by_id.keys(), expected.keys(), "set ids")
	for set_id: String in expected:
		var pieces: Array[Dictionary] = []
		for unique: Dictionary in data.uniques_by_id.values():
			if unique.get("set_id", "") == set_id:
				pieces.append(Generator._make_unique(unique, 6))
		_equal(pieces.size(), 3, "%s has 3 pieces" % set_id)
		var equipped: Dictionary = {}
		_equal(Sets.compute_active(equipped), [], "nothing worn, nothing active")
		equipped[pieces[0]["slot"]] = pieces[0]
		_equal(Sets.get_modifiers(equipped).size(), 0, "%s: 1 piece gives nothing" % set_id)
		_equal(Sets.compute_active(equipped)[0]["count"], 1, "%s: 1 piece is counted" % set_id)
		equipped[pieces[1]["slot"]] = pieces[1]
		var two: Dictionary = Text.totals({"modifiers": Sets.get_modifiers(equipped)})
		_equal(two, _first(expected[set_id], 2), "%s: 2-piece bonus" % set_id)
		var gain: Dictionary = Sets.get_swap_changes(equipped, pieces[2])
		_equal(gain.keys(), expected[set_id].keys().slice(2), "%s: preview of the third piece" % set_id)
		equipped[pieces[2]["slot"]] = pieces[2]
		_equal(Text.totals({"modifiers": Sets.get_modifiers(equipped)}), expected[set_id], "%s: 3-piece bonus" % set_id)
		_check(Text.set_lines(pieces[0], equipped)[0]["text"].ends_with("(3/3)"), "%s: text shows (3/3)" % set_id)
		_equal(
			Text.totals({"modifiers": Sets.get_modifiers(_through_json(equipped))}), expected[set_id],
			"%s: bonus survives a save" % set_id
		)
		# An ordinary item on the same base is not a set piece.
		equipped[pieces[2]["slot"]] = Generator._make_item(data.item_bases_by_id[pieces[2]["base_id"]], "rare", 6)
		_equal(Sets.compute_active(equipped)[0]["count"], 2, "%s: a plain base does not count" % set_id)


func _first(source: Dictionary, count: int) -> Dictionary:
	var result: Dictionary = {}
	for key: String in source.keys().slice(0, count):
		result[key] = source[key]
	return result


func _test_crucible() -> void:
	state.init_character("delver")
	var inventory: RefCounted = state.inventory
	for round_index in range(60):
		var rng := _rng(round_index)
		for count in [1, 2, 3]:
			inventory.bag.clear()
			inventory.shards = 50
			state.gold = 500
			var uids: Array[int] = []
			var items: Array[Dictionary] = []
			var rarity: String = RARITIES[rng.randi_range(0, 3)]
			for i in range(count):
				var item: Dictionary = Generator.roll(rng.randi_range(1, 12), rng, rarity)
				inventory.add(item)
				uids.append(item["uid"])
				items.append(item)
			inventory.add(Generator.roll(3, rng, "normal"))
			var bystander: Dictionary = inventory.bag.back()
			var recipe: Dictionary = Combiner.describe_recipe(items)
			var result: Dictionary = Combiner.execute(uids)
			var label := "%s x%d (round %d)" % [rarity, count, round_index]
			if result.is_empty():
				_check(false, "%s succeeds" % label)
				continue
			var made: Dictionary = result["item"]
			var ok: bool = (
				inventory.bag.size() == 2 and inventory.bag.has(bystander) and inventory.bag.has(made)
				and inventory.shards == 50 - int(recipe["shards"]) and state.gold == 500 - int(recipe["gold"])
				and made["visual_seed"] is int and made.has("set_id") and not String(made["name"]).is_empty()
				and not uids.has(int(made["uid"]))
			)
			_check(ok, "%s keeps bag and currency in order" % label)
			if count == 1:
				_equal(made["visual_seed"], items[0]["visual_seed"], "%s: ascending keeps the look" % label)
				_equal(made["set_id"], items[0]["set_id"], "%s: ascending keeps the set" % label)
				_equal(int(made["item_level"]), int(items[0]["item_level"]) + 2, "%s: +2 levels" % label)
	inventory.shards = 0
	var broke: Dictionary = inventory.bag[0]
	_equal(Combiner.execute([int(broke["uid"])] as Array[int]), {}, "no shards, no recipe")
	_check(inventory.bag.has(broke), "a refused recipe eats nothing")


func _test_inventory() -> void:
	var bag: RefCounted = Bag.new()
	for i in range(10):
		bag.add(Generator.roll(1 + i, _rng(i)))
	bag.equip(bag.bag[0]["uid"])
	bag.move_to_stash(bag.bag[0]["uid"])
	var copy: RefCounted = Bag.new()
	copy.from_dict(_through_json(bag.to_dict()))
	for pair: Array in [[bag.bag, copy.bag], [bag.stash, copy.stash], [bag.equipped.values(), copy.equipped.values()]]:
		_equal(pair[1].size(), pair[0].size(), "saved item count")
		for i in range(pair[0].size()):
			_check(pair[1][i]["visual_seed"] is int, "a loaded visual_seed is an int again")
			_equal(pair[1][i]["visual_seed"], pair[0][i]["visual_seed"], "visual_seed survives a save")
	# Items from saves made before these fields existed get them, and always the same ones.
	var old: Dictionary = _through_json(bag.to_dict())
	for item: Dictionary in old["bag"]:
		for key: String in ["visual_seed", "set_id", "flavor"]:
			item.erase(key)
	var seeds: Array = []
	for attempt in range(2):
		copy.from_dict(old.duplicate(true))
		seeds.append(copy.bag.map(func(item: Dictionary) -> int: return item["visual_seed"]))
	_equal(seeds[0], seeds[1], "old items always get the same look")
	_check(copy.bag.all(func(item: Dictionary) -> bool: return item.has("set_id") and item.has("flavor")), "old items are completed")


func _test_find_and_salvage() -> void:
	state.init_character("surveyor")
	var plain := _count_relics()
	var relic: Dictionary = Generator.roll(5, _rng(1), "unique")
	var value: int = Text.salvage_value(relic)
	state.character_level = 10
	state.unspent_perk_points = 5
	for perk_id: String in ["relic_seeker", "relic_seeker", "relic_seeker", "crucible_savant", "crucible_savant"]:
		_check(state.take_perk(perk_id), "take %s" % perk_id)
	var lucky := _count_relics()
	_check(lucky > plain * 1.3 and lucky < plain * 2.0, "Relic Seeker finds more relics (%d, then %d)" % [plain, lucky])
	_equal(Text.salvage_value(relic), roundi(value * 1.5), "Crucible Savant raises salvage")
	state.init_character("delver")


func _count_relics() -> int:
	var rng := _rng(77)
	var count := 0
	for i in range(12000):
		if Generator.roll(5, rng)["rarity"] == "unique":
			count += 1
	return count


# --- Campaign ------------------------------------------------------------------------------

func _test_delve_content() -> void:
	var crew: Array = Delve.get_data()["crew"]
	_equal(Delve.get_data()["acts"].map(func(act: Dictionary) -> int: return act["leads"].size()), [5, 4, 4], "leads per act")
	for id: String in ["metallurgist", "cartographer", "hydrologist"]:
		_check(Delve.get_crew_def(id).get("tasks", []).size() in [2, 3, 4], "%s has tasks" % id)
	var spots: Array = []
	for member: Dictionary in crew:
		var spot := Vector2(member["camp_spot"][0], member["camp_spot"][1])
		for other: Vector2 in spots:
			_check(spot.distance_to(other) > 1.5, "%s has room at camp" % member["name"])
		spots.append(spot)
	# Whatever the run, each specialist's secret is in one of the ruins.
	for run_seed in range(200):
		var hidden: Dictionary = {}
		for ruin: Dictionary in Delve.get_ruins():
			var secrets: Array = Delve.roll_secrets(ruin["id"], run_seed)
			if secrets.size() != int(ruin["secret_count"]) or not secrets.all(func(s: String) -> bool: return secrets.count(s) == 1):
				_check(false, "run %d: %s hides %s" % [run_seed, ruin["id"], secrets])
			for secret_id: String in secrets:
				hidden[secret_id] = true
		if hidden.size() != Delve.get_data()["secrets"].size():
			_check(false, "run %d leaves out a secret" % run_seed)
	_equal(Delve.roll_secrets("chalk_foundations", 5), Delve.roll_secrets("chalk_foundations", 5), "secrets are fixed per run")
	var cistern_rewards: Array = []
	for member: Dictionary in crew:
		for task: Dictionary in member["tasks"]:
			if task.get("ruins", []) == ["collapsed_cistern"]:
				cistern_rewards.append(task["reward"].get("gear", ""))
	_check(cistern_rewards.has("unique") and cistern_rewards.has("rare"), "the cistern pays a Relic and a Rare")


## Plays the whole campaign through the same calls the game makes, first on a world with 4
## floors and then on one with 8.
func _test_campaign() -> void:
	# Without Stratum II nobody may be sent to floors that are not there.
	Delve._deepest_built_floor = 4
	var delve: RefCounted = _new_delve()
	_play_act_one(delve)
	_equal(delve.get_current_act()["id"], "act_1", "Act II stays shut until its floors exist")
	_equal(delve.get_current_lead(), {}, "Act I is complete")
	delve.current_ruin_id = "chalk_foundations"
	for entry: Dictionary in delve.get_tasks():
		_check(int(entry["task"]["objective"]["floors"][1]) <= 4, "%s is on a floor that exists" % entry["task"]["id"])

	Delve._deepest_built_floor = 8
	delve = _new_delve()
	var finished: Array[String] = []
	delve.lead_completed.connect(func(lead: Dictionary) -> void: finished.append(lead["id"]))
	_play_act_one(delve)
	_equal(delve.get_current_act()["id"], "act_2", "Act II opens after Act I")
	_check(not _offers(delve, "collapsed_cistern", "chart_the_descent"), "the cistern has no Floor 3 task")
	_check(_offers(delve, "chalk_foundations", "follow_the_root"), "deep tasks open once the first Guardian falls")
	for floor_number in range(1, 9):
		_play_floor(delve, "chalk_foundations", floor_number)
	_equal(delve.get_current_act()["id"], "act_3", "Act III opens after Act II")
	_play_floor(delve, "chalk_foundations", 8)
	_equal(delve.get_current_lead(), {}, "the campaign can be finished")
	_equal(delve.get_current_act()["id"], "act_3", "and rests on its last act")
	_equal(finished.size(), 13, "every lead reported once: %s" % [finished])

	state.init_character("delver")
	var claimed := 0
	for ruin: Dictionary in Delve.get_ruins():
		for entry: Dictionary in delve.get_tasks(ruin["id"]):
			_equal(entry["progress"], Delve.get_target(entry["task"]), "%s can be finished" % entry["task"]["id"])
			state.inventory.bag.clear()
			_equal(delve.claim_reward(ruin["id"], entry["task"]["id"]), "", "%s pays out" % entry["task"]["id"])
			var gear := String(entry["task"]["reward"].get("gear", ""))
			if not gear.is_empty():
				_equal(state.inventory.bag[0]["rarity"], gear, "%s reward" % entry["task"]["id"])
			claimed += 1
	_check(claimed >= 20, "%d tasks across the campaign" % claimed)

	Delve._deepest_built_floor = 0


func _new_delve() -> RefCounted:
	var delve: RefCounted = Delve.new()
	delve.reset()
	return delve


func _offers(delve: RefCounted, ruin_id: String, task_id: String) -> bool:
	return delve.get_tasks(ruin_id).any(func(entry: Dictionary) -> bool: return entry["task"]["id"] == task_id)


func _play_act_one(delve: RefCounted) -> void:
	for floor_number in range(1, 5):
		_play_floor(delve, "chalk_foundations", floor_number)
	for floor_number in [1, 2]:
		_play_floor(delve, "collapsed_cistern", floor_number)


func _play_floor(delve: RefCounted, ruin_id: String, floor_number: int) -> void:
	delve.current_ruin_id = ruin_id
	delve.discover_ruin(ruin_id)
	delve.record_floor_reached(floor_number)
	if floor_number == 1:
		for secret_id: String in Delve.roll_secrets(ruin_id, 11):
			delve.record_secret(secret_id)
		delve.record_scout_complete()
	for i in range(30):
		for kind: String in Delve.ENEMY_KINDS:
			if kind != "any":
				delve.record_kill(kind, floor_number)
	for object_id: String in delve.get_objects_for_floor(floor_number):
		for i in range(int(delve.get_objects_for_floor(floor_number).get(object_id, 0))):
			delve.record_object(object_id, floor_number)
	# The same number of objects again, as on a second visit.
	for object_id: String in delve.get_objects_for_floor(floor_number):
		for i in range(4):
			delve.record_object(object_id, floor_number)
	delve.record_salvage(3)
	if floor_number == Delve.get_last_floor(ruin_id) or floor_number % 4 == 0:
		delve.record_kill("guardian", floor_number)


func _test_delve_saves() -> void:
	var delve: RefCounted = _new_delve()
	_play_act_one(delve)
	var saved: Dictionary = _through_json(delve.to_dict())
	var copy: RefCounted = Delve.new()
	copy.from_dict(saved)
	_equal(_through_json(copy.to_dict()), saved, "a save comes back unchanged")
	_equal(copy.get_current_lead(), delve.get_current_lead(), "same lead after loading")

	# Version 1 only stored that a guardian had fallen.
	copy.from_dict({"version": 1, "current_ruin_id": "collapsed_cistern", "ruins": {
		"chalk_foundations": {"discovered": true, "scouted": true, "guardian_killed": true, "deepest_floor": 4.0,
			"secrets": ["resonance_conduit", "gone"], "tasks": {"chart_the_descent": {"progress": 1.0, "claimed": true}}},
		"collapsed_cistern": {"discovered": true, "scouted": true, "guardian_killed": true, "deepest_floor": 4.0},
	}})
	_equal(copy.get_guardian_kills("chalk_foundations", 4), 1, "old chalk guardian")
	_equal(copy.get_guardian_kills("collapsed_cistern", 2), 1, "old cistern guardian counts as its last floor")
	_equal(copy.get_secrets("chalk_foundations"), ["resonance_conduit"], "unknown secrets are dropped")
	_check(copy.is_claimed("chalk_foundations", "chart_the_descent"), "old tasks stay claimed")
	for junk: Dictionary in [{}, {"ruins": 5}, {"ruins": {"chalk_foundations": {"secrets": 3, "tasks": [], "guardians": "x"}}}]:
		copy.from_dict(junk)
		_check(not copy.is_scouted("chalk_foundations"), "junk loads as a new campaign")

	# The whole game's save, through GameState.
	state.init_character("resonant")
	state.delve.from_dict(saved)
	var game_save: Dictionary = _through_json(state.to_save_dict())
	state.init_character("delver")
	state.load_save_dict(game_save)
	_equal(state.active_class_id, "resonant", "class survives a save")
	_equal(_through_json(state.delve.to_dict()), saved, "campaign survives a save")
	state.init_character("delver")


func _test_codex() -> void:
	_equal(Codex.get_bestiary().size(), 12, "monsters")
	_check(Codex.get_lore().size() >= 12, "at least 12 journals")
	for beast: Dictionary in Codex.get_bestiary():
		for key: String in ["name", "title", "habitat", "field_notes", "tactics", "color_hex"]:
			_check(not String(beast.get(key, "")).is_empty(), "%s has %s" % [beast["id"], key])
	var delve: RefCounted = _new_delve()
	var codex: RefCounted = Codex.new()
	codex.bind(delve)
	codex.reset()
	_check(codex.is_lore_unlocked("the_dry_well"), "the first journal is there from the start")
	_check(not codex.is_studied("husk") and codex.get_kill_count("husk") == 0, "nothing fought yet")
	for i in range(5):
		delve.record_kill("husk", 1)
	delve.record_kill("nonsense", 1)
	_equal(codex.get_kill_count("husk"), 5, "kills arrive through the campaign")
	_check(codex.is_studied("husk"), "five kills are enough to study a husk")

	Delve._deepest_built_floor = 8
	_play_act_one(delve)
	for floor_number in range(1, 9):
		_play_floor(delve, "chalk_foundations", floor_number)
	_play_floor(delve, "chalk_foundations", 8)
	# The four deep and side ruins, so their journals can be earned here too.
	for side_ruin: String in ["sluice_vaults", "sunken_spillway", "singing_ossuary", "kiln_shaft"]:
		_play_floor(delve, side_ruin, 1)
	for entry: Dictionary in Codex.get_lore():
		_check(codex.is_lore_unlocked(entry["id"]), "%s can be unlocked" % entry["id"])

	codex.mark_read("the_dry_well")
	var saved: Dictionary = _through_json(codex.to_dict())
	var copy: RefCounted = Codex.new()
	copy.from_dict(saved)
	_equal(_through_json(copy.to_dict()), saved, "a save comes back unchanged")
	_check(not copy.is_unread("the_dry_well") and copy.is_unread("green_light"), "read marks survive a save")
	copy.from_dict({"kills": [], "unlocked": 4, "unread": {}})
	_equal(copy.get_kill_count("husk"), 0, "junk loads as an empty codex")
	# A save from before the codex: bind to a campaign already under way.
	var late: RefCounted = Codex.new()
	late.bind(delve)
	late.from_dict({})
	_check(late.is_lore_unlocked("green_light"), "earlier progress still unlocks journals")
	Delve._deepest_built_floor = 0


func _test_dialogue() -> void:
	var speakers: Dictionary = data.camp_rumors["speakers"]
	_equal(speakers.keys(), ["orin", "sera", "bram", "maren"], "speakers")
	var acts: Array = Delve.get_data()["acts"].map(func(act: Dictionary) -> String: return act["id"])
	for speaker: String in speakers:
		for line: Dictionary in speakers[speaker]["lines"]:
			_check(not String(line["text"]).is_empty(), "%s says something" % speaker)
			_check(line.get("acts", []).all(func(id: String) -> bool: return acts.has(id)), "%s line acts" % speaker)
			_check(line.get("zones", []).all(func(z: String) -> bool: return data.camp_rumors["zones"].has(z)), "%s line zones" % speaker)
		var home: String = {"orin": "town", "sera": "camp", "bram": "town", "maren": "camp"}[speaker]
		for act: String in acts:
			_check(not data.get_dialogue(speaker, act, home).is_empty(), "%s has a line for %s" % [speaker, act])
	_check(data.get_dialogue("orin", "act_1", "town") != data.get_dialogue("orin", "act_1", "town"), "lines take turns")
	_equal(data.get_dialogue("nobody", "act_1", "town"), "", "an unknown speaker is silent")


# --- Wiring --------------------------------------------------------------------------------

## Hooks in files this branch does not own; see docs/INTEGRATION_NOTES.md.
func _report_wiring(required: bool) -> void:
	_group = "wiring"
	var hooks: Dictionary = {}
	state.init_character("surveyor")
	hooks["class starter weapon"] = state.inventory.equipped.get("weapon", {}).get("base_id") == "harpoon_bow"
	state.inventory.equipped.clear()
	state._recompute_derived(false)
	var bare_health: float = state.max_health
	var bare_taken: float = state.get_modifier("damage_taken_pct")
	for unique_id: String in ["dredgers_yoke", "dredgers_ballast"]:
		var item: Dictionary = Generator._make_unique(data.uniques_by_id[unique_id], 1)
		item["modifiers"] = []
		state.inventory.equipped[item["slot"]] = item
	state._recompute_derived(false)
	hooks["set bonuses"] = state.max_health > bare_health and state.get_modifier("damage_taken_pct") < bare_taken
	state.inventory.equipped.clear()
	state._modifiers = {"energy_on_hit": 3.0}
	state.energy = 0.0
	state.register_hit()
	hooks["energy per hit"] = is_equal_approx(state.energy, 3.0)
	state._modifiers = {"tonic_duration_pct": 0.5}
	state.tonics["stone_skin"] = 1
	state.use_tonic("stone_skin")
	hooks["tonic duration"] = float(state.active_buffs[-1]["duration"]) > float(data.tonics_by_id["stone_skin"]["duration"])
	hooks["codex saved"] = state.to_save_dict().has("codex")
	hooks["cistern floors"] = _get_cistern_max_floor() == 2
	state.init_character("delver")
	print("")
	for hook: String in hooks:
		print("%s  wiring: %s" % ["ok  " if hooks[hook] else "TODO", hook])
		if required:
			_check(hooks[hook], hook)


func _get_cistern_max_floor() -> int:
	state.delve.current_ruin_id = "collapsed_cistern"
	return load("res://src/world/stratum_generator.gd").get_max_floor()


# --- Camp services -------------------------------------------------------------------------

func _test_tempering() -> void:
	var Services: GDScript = load("res://src/loot/item_services.gd")
	state.init_character("delver")
	var weapon: Dictionary = state.inventory.equipped["weapon"]
	var uid := int(weapon["uid"])
	_equal(Services.can_temper(weapon), "Need %dg" % Services.get_temper_cost(weapon)["gold"], "no gold, no temper")
	_check(not Services.temper(uid) and Services.get_temper(weapon) == 0, "a refused temper changes nothing")
	var damage: float = state.get_skill_damage("rending_cleave")
	for level in range(1, 4):
		var cost: Dictionary = Services.get_temper_cost(weapon)
		state.gold = int(cost["gold"])
		state.inventory.shards = int(cost["shards"])
		_check(Services.temper(uid), "temper to +%d" % level)
		_equal([state.gold, state.inventory.shards], [0, 0], "+%d costs what it says" % level)
		_equal(weapon["temper_level"], level, "+%d is stored" % level)
		_check(state.get_skill_damage("rending_cleave") > damage, "+%d hits harder" % level)
		damage = state.get_skill_damage("rending_cleave")
		_check(Text.display_name(weapon).ends_with("+%d" % level), "+%d is in the name" % level)
	state.gold = 9999
	state.inventory.shards = 999
	_check(not Services.temper(uid) and weapon["temper_level"] == 3, "+3 is the limit")

	# The bonus is a share of the base stat: 10% per rank on weapons, 12% on armor.
	for base_id: String in data.item_bases_by_id:
		var item: Dictionary = Generator._make_item(data.item_bases_by_id[base_id], "normal", 9)
		_check(not Services.get_core_modifier(item).is_empty(), "%s can be tempered" % base_id)
		var core: Dictionary = Services.get_core_modifier(item)
		var share := 0.30 if item["slot"] == "weapon" else 0.36
		var gain: float = Services.get_temper_modifiers(item, 3)[0]["value"]
		_check(absf(gain - float(core["value"]) * share) <= 2.0, "%s +3 adds %s to %s" % [base_id, gain, core["value"]])
	var chest: Dictionary = Generator._make_item(data.item_bases_by_id["shoring_plate"], "rare", 5)
	state.inventory.add(chest)
	state.stats["grit"] = 20
	state.equip_item(chest["uid"])
	var health: float = state.max_health
	_check(Services.temper(chest["uid"]) and state.max_health > health, "tempered armor adds health at once")

	# Saves and the Crucible keep it; junk in a save is brought back into range.
	var copy: RefCounted = Bag.new()
	copy.from_dict(_through_json(state.inventory.to_dict()))
	_check(copy.equipped["weapon"]["temper_level"] is int and copy.equipped["weapon"]["temper_level"] == 3, "+3 survives a save")
	chest["temper_level"] = 40.0
	Generator.fill_identity(chest)
	_equal(chest["temper_level"], 3, "a broken temper is limited")
	for count in [1, 2, 3]:
		state.init_character("delver")
		state.inventory.shards = 50
		state.gold = 500
		var uids: Array[int] = []
		for i in range(count):
			var item: Dictionary = Generator.roll(4, _rng(i), "magic")
			if i == 0:
				item["temper_level"] = 2
			state.inventory.add(item)
			uids.append(item["uid"])
		_equal(Combiner.execute(uids)["item"].get("temper_level"), 2, "the Crucible keeps +2 with %d items" % count)
	_check(not Generator.roll(4, _rng(1), "magic").has("temper_level"), "drops are untempered")
	_equal(Services.get_temper({}), 0, "old items count as +0")


func _test_reforging() -> void:
	var Services: GDScript = load("res://src/loot/item_services.gd")
	state.init_character("delver")
	var problems: Dictionary = {}
	var changed := 0
	for i in range(900):
		var rarity: String = ["magic", "rare", "unique"][i % 3]
		var item: Dictionary = Generator.roll(1 + i % MAX_ITEM_LEVEL, _rng(i), rarity)
		state.inventory.bag.clear()
		state.inventory.add(item)
		var before: Array = item["modifiers"].duplicate(true)
		var cost: Dictionary = Services.get_reforge_cost(item)
		state.gold = int(cost["gold"])
		state.inventory.shards = int(cost["shards"])
		var result: Dictionary = Services.reforge(item["uid"], _rng(i))
		if result.is_empty():
			problems["%s refused: %s" % [item["name"], before]] = true
			continue
		if [state.gold, state.inventory.shards] != [0, 0]:
			problems["wrong price"] = true
		var differences := 0
		var seen: Dictionary = {}
		for m in range(before.size()):
			var now: Dictionary = item["modifiers"][m]
			if now != before[m]:
				differences += 1
				var affix: Dictionary = data.affixes_by_id.get(now["source"], {})
				if affix.is_empty() or not affix["slots"].has(item["slot"]) or int(affix["tiers"][0]["min_level"]) > int(item["item_level"]):
					problems["%s is not a valid affix here" % now] = true
				if before[m]["source"] == "base" or not Text.is_improvement(before[m]["key"], before[m]["value"]):
					problems["replaced %s" % before[m]] = true
				for other: Dictionary in before:
					if other != before[m] and other["source"] != "base" and other["key"] == now["key"]:
						problems["%s is on the item twice" % now["key"]] = true
				if result["before"] == result["after"]:
					problems["the message shows no change"] = true
			seen[m] = true
		if differences != 1:
			problems["%d modifiers changed" % differences] = true
		if rarity == "magic" and not String(item["name"]).contains(String(data.item_bases_by_id[item["base_id"]]["name"])):
			problems["bad name %s" % item["name"]] = true
		changed += 1
	_check(problems.is_empty(), "reforging is always valid: %s" % [problems.keys()])
	_equal(changed, 900, "reforged")
	var plain: Dictionary = Generator.roll(3, _rng(1), "normal")
	state.inventory.bag.clear()
	state.inventory.add(plain)
	state.gold = 999
	state.inventory.shards = 99
	_equal(Services.reforge(plain["uid"], _rng(1)), {}, "normal gear has nothing to reforge")
	_equal(state.gold, 999, "a refusal is free")
	state.init_character("delver")


func _recruit(member_id: String) -> void:
	for secret: Dictionary in Delve.get_data()["secrets"]:
		if secret["summons"] == member_id:
			state.delve.record_secret(secret["id"])
	state.delve.record_scout_complete()


func _test_camp_services() -> void:
	var Panel: GDScript = load("res://src/ui/specialist_services_panel.gd")
	for secret: Dictionary in Delve.get_data()["secrets"]:
		if secret["summons"] != "lithic_enchanter":
			_check(not Panel.get_service(secret["summons"]).is_empty(), "%s offers a service" % secret["summons"])

	# Survey charts
	state.init_character("delver")
	state.gold = 0
	_check(not state.buy_survey_chart(), "a chart costs gold")
	state.gold = 500
	_check(state.buy_survey_chart() and state.pending_survey_chart and state.gold < 500, "buy a chart")
	_check(not state.buy_survey_chart(), "one chart at a time")
	for floor_number in [-2, -1, 0, 1]:
		_check(not state.consume_survey_chart(floor_number), "floor %d does not use the chart" % floor_number)
	state.load_save_dict(_through_json(state.to_save_dict()))
	_check(state.pending_survey_chart, "the chart survives a save")
	_check(state.consume_survey_chart(2) and not state.pending_survey_chart, "Floor 2 uses it up")
	_check(not state.consume_survey_chart(3), "and only once")
	state.buy_survey_chart()
	state.delve.record_scout_complete()
	_check(state.consume_survey_chart(1), "a surveyed Floor 1 can be charted")

	# Blessings
	state.init_character("delver")
	state.gold = 1000
	var health: float = state.max_health
	var regen: float = state.energy_regen_per_sec
	state.enter_floor(0)
	_check(state.buy_blessing("masonry_ward"), "buy the ward")
	_check(is_equal_approx(state.max_health, health * 1.15), "+15% health")
	_check(is_equal_approx(state.get_modifier("damage_taken_pct"), -0.18), "+18% armor")
	_check(not state.buy_blessing("masonry_ward"), "already active")
	_check(state.buy_blessing("spring_rations"), "swap for rations")
	_check(is_equal_approx(state.max_health, health), "the ward is gone")
	_check(is_equal_approx(state.energy_regen_per_sec, regen * 1.25) and is_equal_approx(state.get_modifier("move_speed_pct"), 0.12), "rations work")
	state.enter_floor(-1)
	state.enter_floor(0)
	_equal(state.camp_blessing, "spring_rations", "unused, it waits")
	state.enter_floor(2)
	state.enter_floor(3)
	_equal(state.camp_blessing, "spring_rations", "it lasts the whole delve")
	state.load_save_dict(_through_json(state.to_save_dict()))
	_equal(state.camp_blessing, "spring_rations", "it survives a save")
	_check(state.get_modifier("move_speed_pct") > 0.1, "and still works")
	state.enter_floor(0)
	_equal([state.camp_blessing, state.get_modifier("move_speed_pct")], ["", 0.0], "camp ends it")
	state.buy_blessing("masonry_ward")
	state.enter_floor(2)
	state.on_player_died()
	_equal([state.camp_blessing, state.get_modifier("damage_taken_pct")], ["", 0.0], "so does death")

	# Ibbet's flask
	state.init_character("delver")
	_equal(state.health_flask_max, 3, "three flasks alone")
	_recruit("tonic_brewer")
	_equal([state.health_flask_max, state.health_flask_charges], [4, 4], "four with Ibbet")
	state.load_save_dict(_through_json(state.to_save_dict()))
	_equal([state.health_flask_max, state.health_flask_charges], [4, 4], "and after loading")

	# A save from before any of this
	var old: Dictionary = _through_json(state.to_save_dict())
	for key: String in ["pending_survey_chart", "camp_blessing", "camp_blessing_in_use"]:
		old.erase(key)
	state.load_save_dict(old)
	_equal([state.pending_survey_chart, state.camp_blessing], [false, ""], "old saves load without services")
	old["camp_blessing"] = "gone"
	state.load_save_dict(old)
	_equal(state.camp_blessing, "", "an unknown blessing is dropped")
	state.init_character("delver")


# --- Chalkhead Town ------------------------------------------------------------------------

func _test_town_quests() -> void:
	var Quests: GDScript = load("res://src/core/town_quest_tracker.gd")
	Quests._data = {}
	var quests: Array = Quests.get_quests()
	_check(quests.size() >= 5, "%d town quests" % quests.size())
	for npc: String in ["orin", "sera", "bram", "mira", "innkeeper"]:
		_check(quests.any(func(q: Dictionary) -> bool: return q["npc"] == npc), "%s has a quest" % npc)
	for quest: Dictionary in quests:
		for key: String in ["name", "brief", "thanks"]:
			_check(not String(quest.get(key, "")).is_empty(), "%s has %s" % [quest["id"], key])
		_check(not Quests.get_reward_text(quest).is_empty(), "%s shows its reward" % quest["id"])
	_expect_errors("a bad town quest", func() -> void:
		Quests._validate({"quests": [{"id": "x", "npc": "nobody", "objective": {"type": "nap"}}]})
	)

	state.init_character("delver")
	var town: RefCounted = state.town_quests
	var delve: RefCounted = state.delve
	Delve._deepest_built_floor = 8
	_equal(state.get_npc_marker("orin", -2), "offer", "Orin starts with a !")
	_equal(state.get_npc_marker("bram", -2), "offer", "so does Bram")
	for i in range(8):
		delve.record_kill("stalker", -1)
	_equal(town.get_progress("roadside_scavengers"), 0, "kills before accepting do not count")
	_check(town.accept("roadside_scavengers") and not town.accept("roadside_scavengers"), "accepted once")
	_equal(state.get_npc_marker("bram", -2), "active", "a grey ? while working")
	delve.record_kill("stalker", 2)
	delve.record_kill("spitter", -1)
	_equal(town.get_progress("roadside_scavengers"), 0, "wrong place or wrong enemy")
	var ready: Array = []
	var listener := func(quest: Dictionary) -> void: ready.append(quest["id"])
	town.quest_ready.connect(listener)
	for i in range(9):
		delve.record_kill("husk", -1)
	_equal(ready, ["roadside_scavengers"], "reported ready once")
	_equal(state.get_npc_marker("bram", -2), "turnin", "a gold ? to turn in")
	_equal(town.claim("quiet_the_cellar_tremors"), "Nothing to claim", "nothing for free")
	state.gold = 0
	state.tonics["stone_skin"] = 0
	_equal(town.claim("roadside_scavengers"), "", "Bram pays")
	_equal([state.gold, state.get_tonic_count("stone_skin")], [130, 1], "what he promised")
	_equal(town.claim("roadside_scavengers"), "Nothing to claim", "and only once")

	# Salvage, scouting and the two ways to quiet the cellar
	town.accept("clean_ore_from_the_ridge")
	state.inventory.salvaged.emit(4)
	_equal(town.get_progress("clean_ore_from_the_ridge"), 4, "salvage counts")
	town.accept("chalk_root_and_cistern_moss")
	delve.current_ruin_id = "collapsed_cistern"
	delve.record_kill("acolyte", 1)
	delve.current_ruin_id = "chalk_foundations"
	delve.record_kill("acolyte", 2)
	delve.record_kill("acolyte", 1)
	_equal(town.get_progress("chalk_root_and_cistern_moss"), 2, "moss grows in both places")
	town.accept("quiet_the_cellar_tremors")
	delve.record_kill("husk", 2)
	_equal(town.get_progress("quiet_the_cellar_tremors"), 1, "one step at a time")

	# Halfway through, a save brings everything back.
	var saved: Dictionary = _through_json(state.to_save_dict())
	state.load_save_dict(saved)
	_equal(_through_json(state.to_save_dict())["town_quests"], saved["town_quests"], "town quests survive a save")
	_equal(town.get_state(Quests.get_quest_def("roadside_scavengers")), "done", "a paid quest stays paid")
	delve.record_kill("guardian", 4)
	_equal(state.get_npc_marker("innkeeper", -2), "turnin", "the Guardian settles the cellar")
	delve.current_ruin_id = "collapsed_cistern"
	delve.record_scout_complete()
	_check(town.accept("echoes_in_the_dry_channel"), "accept late")
	_equal(state.get_npc_marker("orin", -2), "turnin", "a survey already done counts")
	var points: int = state.unspent_perk_points
	town.claim("echoes_in_the_dry_channel")
	_equal(state.unspent_perk_points, points + 1, "Orin pays a feat point")
	state.inventory.bag.clear()
	for i in range(Bag.BAG_SIZE):
		state.inventory.add(Generator.roll(1, _rng(i), "normal"))
	_equal(town.claim("quiet_the_cellar_tremors"), "Your bag is full", "a full bag")
	state.inventory.bag.clear()
	_equal(town.claim("quiet_the_cellar_tremors"), "", "room again")
	_equal(state.inventory.bag[0]["rarity"], "rare", "the innkeeper's rare")

	# Later acts
	_equal(town.get_state(Quests.get_quest_def("the_downhill_side")), "", "Act II quests wait")
	_play_act_one(delve)
	_equal(town.get_state(Quests.get_quest_def("the_downhill_side")), "offer", "and open with Act II")
	for floor_number in range(1, 9):
		_play_floor(delve, "chalk_foundations", floor_number)
	_check(town.accept("last_orders"), "Act III quest")
	_equal(town.get_progress("last_orders"), 0, "asks for a new kill")
	delve.record_kill("guardian", 8)
	_equal(town.claim("last_orders"), "", "which is all it takes")
	town.quest_ready.disconnect(listener)

	var old: Dictionary = _through_json(state.to_save_dict())
	old.erase("town_quests")
	state.load_save_dict(old)
	_equal(town.get_npc_state("bram"), "offer", "old saves can start every quest")
	old["town_quests"] = {"roadside_scavengers": {"progress": 400.0}, "gone": {"progress": 1}, "last_orders": 3}
	state.load_save_dict(old)
	_equal(town.get_progress("roadside_scavengers"), 8, "progress is limited")
	_equal(town.to_dict().size(), 1, "junk is dropped")
	state.init_character("delver")
	Delve._deepest_built_floor = 0


func _test_act_transitions() -> void:
	Delve._deepest_built_floor = 8
	var delve: RefCounted = _new_delve()
	_equal(delve.take_act_briefing(), {}, "nothing to tell at the start")
	_play_act_one(delve)
	var first: Dictionary = delve.take_act_briefing()
	_equal([first["finished"]["id"], first["next"]["id"]], ["act_1", "act_2"], "Act I to Act II")
	_check(not first["finished"]["closing"].is_empty() and not first["next"]["summary"].is_empty(), "with a story")
	_equal(delve.take_act_briefing(), {}, "told once")
	var copy: RefCounted = Delve.new()
	copy.from_dict(_through_json(delve.to_dict()))
	_equal(copy.take_act_briefing(), {}, "not again after loading")
	for floor_number in range(1, 9):
		_play_floor(delve, "chalk_foundations", floor_number)
	var second: Dictionary = delve.take_act_briefing()
	_equal([second["finished"]["id"], second["next"]["id"]], ["act_2", "act_3"], "Act II to Act III")
	_play_floor(delve, "chalk_foundations", 8)
	var last: Dictionary = delve.take_act_briefing()
	_equal([last["finished"]["id"], last["next"]], ["act_3", {}], "and an ending")
	_equal(delve.take_act_briefing(), {}, "that is all")
	Delve._deepest_built_floor = 4
	delve = _new_delve()
	_play_act_one(delve)
	_equal(delve.take_act_briefing(), {}, "no promise of an act that cannot be played")
	Delve._deepest_built_floor = 0


func _test_ambient_lines() -> void:
	var acts: Array = Delve.get_data()["acts"].map(func(act: Dictionary) -> String: return act["id"])
	var groups: Dictionary = data.camp_rumors["ambient"]
	for group: String in ["villager", "scholar", "miner", "shopper", "guard", "innkeeper", "mira"]:
		for act: String in acts:
			_check(data.get_ambient_lines(group, act, "town").size() >= 2, "%s talks in %s" % [group, act])
		_check(data.get_ambient_lines(group, "act_1", "town") != data.get_ambient_lines(group, "act_3", "town"), "%s notices the acts" % group)
	for member: Dictionary in Delve.get_data()["crew"]:
		if not member["id"] in ["expedition_lead", "lithic_enchanter"]:
			for act: String in acts:
				_check(not data.get_dialogue(member["id"], act, "camp").is_empty(), "%s has a line for %s" % [member["id"], act])
	for group: String in groups:
		for line: Dictionary in groups[group]:
			_check(line.get("acts", []).all(func(id: String) -> bool: return acts.has(id)), "%s line acts" % group)
			_check(String(line["text"]).length() <= 110, "%s fits a bubble: %s" % [group, line["text"]])


# --- Elites and bosses -----------------------------------------------------------------------

func _test_elites() -> void:
	var Elites: GDScript = load("res://src/combat/elite_modifiers.gd")
	var Husk: GDScript = load("res://src/entities/enemy_husk_3d.gd")
	var Stalker: GDScript = load("res://src/entities/enemy_stalker_3d.gd")
	var config: Dictionary = Elites.get_config()
	_equal(config["modifiers"].size(), 5, "five modifiers")
	for i in range(30):
		_equal(Elites.roll_count(1, _rng(i)), 0, "no elites on Floor 1")
		_check(Elites.roll_count(2, _rng(i)) in [1, 2] and Elites.roll_count(8, _rng(i)) == 2, "one or two deeper down")
	_equal([Elites.get_modifier_count(2), Elites.get_modifier_count(4), Elites.get_modifier_count(5)], [1, 1, 2], "modifiers by depth")
	for info: Dictionary in config["modifiers"]:
		var stalker: Node3D = Stalker.new()
		var given: Array = Elites.promote(stalker, _rng(1), 1, [info["id"]])
		_equal(given, [info["id"]], "%s can be forced" % info["id"])
		_equal(Elites.get_title(stalker), "%s Chalk Stalker" % info["name"], "nameplate")
		_check(Elites.is_elite(stalker) and Elites.promote(stalker, _rng(1)).is_empty(), "promoted once")
		_equal(Delve.kind_of(stalker), "stalker", "still a stalker for quests")
		_equal(stalker.status.xp_mult, 2.0, "double XP")
		_check(is_equal_approx(stalker.scale.x, 1.18), "a head taller")
		stalker.free()
	for i in range(12):
		var husk: Node3D = Husk.new()
		var pair: Array = Elites.promote(husk, _rng(i), 2)
		_check(pair.size() == 2 and pair[0] != pair[1], "two different modifiers")
		_check(not pair.has("calcified"), "no Calcified Calcified Husk")
		husk.free()

	var plain: Node3D = Stalker.new()
	var fast: Node3D = Stalker.new()
	var stone: Node3D = Stalker.new()
	var warded: Node3D = Stalker.new()
	Elites.promote(fast, _rng(1), 1, ["frenzied"])
	Elites.promote(stone, _rng(1), 1, ["calcified"])
	Elites.promote(warded, _rng(1), 1, ["harmonic_ward"])
	_equal([plain.status.get_move_mult(), fast.status.haste], [1.0, 1.25], "Frenzied is 25% faster")
	_check(is_equal_approx(stone.hp_mult / fast.hp_mult, 1.45), "Calcified has 45% more health")
	plain.status.take_hit(5.0, true)
	_check(plain.status.staggers(), "heavy hits stagger")
	stone.status.take_hit(5.0, true)
	_check(not stone.status.staggers(), "but not a Calcified one")
	stone.status.take_hit(5.0, true)
	stone.status.take_hit(5.0, true)
	_check(stone.status.staggers(), "until the third")
	warded.status.ward_up = true
	_check(warded.status.get_type_mult("physical") < 0.5, "a ward turns iron aside")
	_equal(warded.status.get_type_mult("harmonic"), 1.0, "but not a harmonic strike")
	plain.status.apply_sunder(0.2, 5.0)
	_check(is_equal_approx(plain.status.take_hit(10.0, false), 12.0), "sundered armor")
	for enemy: Node3D in [plain, fast, stone, warded]:
		enemy.free()


func _test_bosses() -> void:
	var Guardian: GDScript = load("res://src/entities/enemy_guardian_3d.gd")
	var titles: Array = []
	for spec: Array in [["collapsed_cistern", 2, "Warden"], ["chalk_foundations", 4, "Guardian"], ["chalk_foundations", 8, "Sovereign"]]:
		var boss: Dictionary = Guardian.get_boss(spec[0], spec[1])
		_check(String(boss["title"]).contains(spec[2]), "%s Floor %d is the %s" % spec)
		_check(not String(boss["subtitle"]).is_empty() and not titles.has(boss["title"]), "its own name")
		titles.append(boss["title"])
		for attack: String in boss["attacks"]:
			_check(Guardian.ATTACKS.has(attack), "%s knows %s" % [boss["id"], attack])
		_check(boss["attacks"].values().any(func(phase: float) -> bool: return phase == 1.0), "something to do in phase 1")
		var last := 1.0
		for wave: Dictionary in boss.get("summons", []):
			_check(float(wave["at"]) < last, "waves come in order")
			last = float(wave["at"])
			for kind: String in wave["kinds"]:
				_check(Delve.ENEMY_KINDS.has(kind), "%s summons %s" % [boss["id"], kind])
	_equal(Guardian.get_boss("somewhere_new", 3)["id"], "stratum_guardian", "unknown ruins get the classic boss")
	_equal(Guardian.get_boss("collapsed_cistern", 2)["scale"], 0.88, "a smaller Warden")
	_equal(Guardian.get_boss("chalk_foundations", 8)["scale"], 1.18, "a larger Sovereign")
	_equal(Guardian.get_boss("chalk_foundations", 8)["summons"].map(func(w: Dictionary) -> float: return w["at"]), [0.6, 0.3], "waves at 60% and 30%")
	# The four sculpted bosses each carry their signature mechanic, and the side-dungeon
	# stand-ins for two of them carry the sluice torrent too.
	var signatures := {
		"verdigris_leviathan": "sluice_surge", "sluice_breaker": "sluice_surge", "cistern_warden": "sluice_surge",
		"ossuary_choir_warden": "choir_totems", "spillway_cantor": "choir_totems",
		"furnace_houndmaster": "slag_fissures", "kiln_forged_warden": "slag_fissures",
		"bedrock_architect": "calcify_pulse", "first_seal_sovereign": "calcify_pulse",
	}
	for boss_id: String in signatures:
		var attack: String = signatures[boss_id]
		_check(Guardian.ATTACKS.has(attack), "%s is defined" % attack)
		var entry: Dictionary = {}
		for candidate: Dictionary in data.encounters["bosses"]:
			if candidate["id"] == boss_id:
				entry = candidate
		_check(not entry.is_empty() and (entry["attacks"] as Dictionary).has(attack), "%s carries %s" % [boss_id, attack])
	_equal(Guardian.CHOIR_WARD_MULT, 0.55, "the choir ward takes 45% off damage")
	_equal(Guardian.SLAG_POOL_RADIUS, 2.2, "slag pools are 2.2 m across the radius")
	_check(Guardian.SLUICE_LANE_LENGTH >= 10.0 and Guardian.SLUICE_LANE_WIDTH >= 3.0, "the torrent lane is wide and long")
	_check(Guardian.CALCIFY_OUTER > Guardian.CALCIFY_INNER and Guardian.CALCIFY_DELAY > 0.0, "the pulse has an inner blast and a waiting outer ring")
	# Deep-floor drops stay inside the level range the affix tables were tested for.
	_equal(Generator.MAX_ITEM_LEVEL, MAX_ITEM_LEVEL, "the game's drop cap matches the tested range")
	_check(Generator.level_for_floor(15) <= MAX_ITEM_LEVEL, "Floor 15 drops clamp to level %d" % MAX_ITEM_LEVEL)
	_check(Generator.level_for_floor(1) == 1 and Generator.level_for_floor(8) == 15, "early floors keep their own level curve")


# --- Floors 1-15 combat pacing ------------------------------------------------------------------

## A properly leveled character must kill a representative enemy in a fair fight at every
## audited floor, and deep-floor hits must never one-shot them. Floors 1-4 keep their punch.
func _test_balance() -> void:
	var Population: GDScript = load("res://src/world/floor_population.gd")
	var Math: GDScript = load("res://src/combat/combat_math.gd")
	var husk_hp: float = 112.0
	var husk_hit: float = 18.0
	var levels := {1: 2, 4: 5, 8: 9, 12: 13, 15: 16}
	for class_id: String in ["delver", "surveyor", "resonant"]:
		for floor_number: int in levels:
			state.init_character(class_id)
			var level: int = levels[floor_number]
			var xp := 0
			for lvl in range(1, level):
				xp += Math.character_xp_needed(lvl)
			state.grant_character_xp(xp)
			# A properly leveled delver spends points; grit stands in for the tankiest sane build.
			while state.unspent_stat_points > 0:
				state.spend_stat_point("grit")
			_equal(state.character_level, level, "%s Lv.%d on Floor %d" % [class_id, level, floor_number])
			var ehp: float = state.max_health
			var dmg: float = state.get_skill_damage(state.primary_skill_id)
			var cooldown := maxf(state.get_skill_cooldown(state.primary_skill_id), state.get_skill_energy_cost(state.primary_skill_id) / maxf(1.0, state.energy_regen_per_sec))
			var dps: float = dmg / cooldown
			var enemy_hp: float = husk_hp * Population.get_hp_multiplier(floor_number)
			var enemy_hit: float = husk_hit * Population.get_damage_multiplier(floor_number)
			var ttk: float = enemy_hp / dps
			_check(ttk > 1.0 and ttk < 40.0, "%s Floor %d: a husk dies in %.1fs — quick but never instant, never a sponge" % [class_id, floor_number, ttk])
			_check(enemy_hit <= ehp * 0.85, "%s Floor %d: a %d hit does not one-shot %d EHP" % [class_id, floor_number, roundi(enemy_hit), roundi(ehp)])
			if floor_number >= 9:
				_check(enemy_hit <= ehp * 0.75, "%s Floor %d: deep hits stay under three quarters of EHP" % [class_id, floor_number])
			# Damage must keep climbing with depth even while item levels clamp at 16.
			if floor_number > 1:
				_check(enemy_hit > husk_hit * Population.get_damage_multiplier(floor_number - 1), "Floor %d hits harder than Floor %d" % [floor_number, floor_number - 1])
	state.init_character("delver")
	# The enemy HP curve must stay below a 40 s sponge even for the tankiest standard enemy.
	var colossus_hp: float = 235.0
	_check(colossus_hp * Population.get_hp_multiplier(15) < 2600.0, "a Floor 15 colossus stays under 2600 HP")


# --- Audio assets -----------------------------------------------------------------------------

## Every cue and ambience bed AudioManager names must exist on disk, and every ruin biome
## must map to a bed that is actually registered.
func _test_audio_assets() -> void:
	var Audio: GDScript = load("res://src/audio/audio_manager.gd")
	for cue: String in Audio.SOUND_FILES:
		for fname: String in Audio.SOUND_FILES[cue]:
			_check(FileAccess.file_exists("res://assets/audio/" + fname), "%s exists for cue %s" % [fname, cue])
	for env: String in Audio.AMBIENCE_FILES:
		_check(FileAccess.file_exists("res://assets/audio/" + String(Audio.AMBIENCE_FILES[env])), "ambience bed for %s exists" % env)
	for ruin_id: String in Audio.BIOME_ENVIRONMENT:
		_check(Audio.AMBIENCE_FILES.has(String(Audio.BIOME_ENVIRONMENT[ruin_id])), "biome %s maps to a registered bed" % ruin_id)
	for cue in ["skitterer_scurry", "skitterer_burst", "wraith_drain", "cantor_chime", "hound_lunge"]:
		_check(Audio.SOUND_FILES.has(cue), "the %s cue is registered" % cue)


# --- Anomalies and cursed chests -------------------------------------------------------------

func _test_anomalies() -> void:
	var Anomalies: GDScript = load("res://src/world/strata_anomalies.gd")
	var counts: Dictionary = {}
	for run in range(400):
		var id: String = Anomalies.pick(run, "chalk_foundations", 3)
		counts[id] = int(counts.get(id, 0)) + 1
		_check(Anomalies.pick(run, "chalk_foundations", 1).is_empty(), "Floor 1 is always ordinary")
	_check(counts[""] > 200 and counts[""] < 280, "about 40%% of floors: %s" % counts)
	_equal(counts.size(), 5, "all four appear")
	_equal(Anomalies.pick(9, "chalk_foundations", 4), Anomalies.pick(9, "chalk_foundations", 4), "the same after reloading")
	var differs := range(40).any(func(run: int) -> bool:
		return Anomalies.pick(run, "chalk_foundations", 2) != Anomalies.pick(run, "collapsed_cistern", 2)
	)
	_check(differs, "each ruin has its own")

	state.init_character("delver")
	var damage: float = state.get_skill_damage("seismic_slam")
	var cost: float = state.get_skill_energy_cost("seismic_slam")
	var regen: float = state.energy_regen_per_sec
	state.set_floor_anomaly("resonant_tremors")
	_check(is_equal_approx(state.get_skill_damage("seismic_slam"), damage * 1.2), "Resonant Tremors: +20% damage")
	_check(is_equal_approx(state.energy_regen_per_sec, regen * 1.15), "+15% energy")
	_equal(Anomalies.get_value("enemy_speed", 1.0), 1.15, "and faster enemies")
	state.set_floor_anomaly("thin_strata")
	_check(is_equal_approx(state.get_skill_energy_cost("seismic_slam"), cost * 0.85), "Thin Strata: cheaper skills")
	state.set_floor_anomaly("rich_quartz_veins")
	_equal([state.scale_found_gold(100), state.scale_found_shards(4)], [150, 6], "Rich Quartz Veins: half as much again")
	state.set_floor_anomaly("dense_calcification")
	state.character_xp = 0
	state.register_kill(40)
	_equal(state.character_xp, 50, "Dense Calcification: +25% XP")
	_equal(state.to_save_dict().has("floor_anomaly"), false, "not saved")
	state.set_floor_anomaly("")
	_check(is_equal_approx(state.get_skill_damage("seismic_slam"), damage), "gone with the floor")


func _test_cursed_chests() -> void:
	var Builder: GDScript = load("res://src/world/stratum_generator.gd")
	var Population: GDScript = load("res://src/world/floor_population.gd")
	state.init_character("delver")
	var total := 0
	var cursed := 0
	for run in range(14):
		var built: Node3D = Builder.generate(3, run)
		for chest: Node3D in built.chests:
			if chest.is_secret:
				_check(not chest.cursed, "hidden chests are never cursed")
			else:
				total += 1
				cursed += int(chest.cursed)
			if chest.cursed:
				_equal(chest.get_prompt(), "BREAK THE SEAL", "its prompt warns")
		if run < 2:
			var again: Node3D = Builder.generate(3, run)
			_equal(
				built.chests.map(func(c: Node3D) -> Array: return [c.position, c.cursed]),
				again.chests.map(func(c: Node3D) -> Array: return [c.position, c.cursed]), "the same chests are cursed"
			)
			again.free()
		built.free()
	_check(cursed > 0 and cursed < total * 0.6, "%d of %d chests cursed" % [cursed, total])
	var first: Node3D = Builder.generate(1, 3)
	_check(not first.chests.any(func(c: Node3D) -> bool: return c.cursed), "none on Floor 1")
	first.free()
	for floor_number in range(2, 9):
		var guards: Array = Population.pick_guards(floor_number, 4, _rng(floor_number))
		_check(guards.size() == 4 and guards.all(func(k: String) -> bool: return Delve.ENEMY_KINDS.has(k)), "guards for Floor %d" % floor_number)


# --- Skills with effects -----------------------------------------------------------------------

func _test_new_skills() -> void:
	var roster := {
		"delver": ["battering_charge", "shatterbrand", "aftershock_totem"],
		"resonant": ["chain_resonance", "void_cadence", "monolith_beacon"],
		"surveyor": ["shale_mine", "grapple_vault", "piercing_barrage"],
	}
	for class_id: String in roster:
		state.init_character(class_id)
		for skill_id: String in roster[class_id]:
			_equal(data.get_skill_def(skill_id).get("owner_class"), class_id, "%s belongs to %s" % [skill_id, class_id])
			_check(state.get_skill_energy_cost(skill_id) < float(data.get_skill_def(skill_id)["energy_cost"]), "%s is cheaper for its class" % skill_id)
			_check(not state.is_skill_unlocked(skill_id), "%s has to be learned" % skill_id)
		var learned: Array = []
		var listener := func(skill_id: String, _slot: int) -> void: learned.append(skill_id)
		state.skill_unlocked.connect(listener)
		state.grant_character_xp(100000)
		state.skill_unlocked.disconnect(listener)
		_equal(learned, roster[class_id], "%s learns them by levelling" % class_id)
		var old: Dictionary = _through_json(state.to_save_dict())
		old["unlocked_skills"] = [state.primary_skill_id]
		state.load_save_dict(old)
		_check(roster[class_id].all(state.is_skill_unlocked), "an old %s save catches up" % class_id)
	_expect_errors("a bad skill effect", func() -> void:
		data.skills_by_id["seismic_slam"]["effect"] = {"type": "sing"}
		data._validate_skills()
	)
	data.skills_by_id["seismic_slam"].erase("effect")
	_expect_errors("a modifier for a skill that is not there", func() -> void:
		data._validate_modifiers("test", [{"key": "damage_pct", "skill": "yodel", "value": 1}])
	)
	state.init_character("delver")
	state.apply_stacking_buff("t", "Test", 5.0, [{"key": "damage_pct", "value": 0.1}], 3, 1)
	for i in range(5):
		state.apply_stacking_buff("t", "Test", 5.0, [{"key": "damage_pct", "value": 0.1}], 3, 1)
	_check(is_equal_approx(state.get_modifier("damage_pct"), 0.3), "buffs stack up to their limit")
	_equal(state.active_buffs.size(), 1, "as one buff")
	state.init_character("delver")


# --- Feat trees --------------------------------------------------------------------------------

func _test_feat_trees() -> void:
	var canvas: GDScript = load("res://src/ui/feat_tree_canvas.gd")
	for class_id: String in ["delver", "resonant", "surveyor"]:
		_equal(data.get_branches(class_id).size(), 5, "%s has five branches" % class_id)
		var feats: Array = data.perks_by_id.values().filter(func(perk: Dictionary) -> bool: return perk["owner_class"] == class_id)
		_check(feats.size() >= 40, "%s has %d feats" % [class_id, feats.size()])
		for branch: Dictionary in data.get_branches(class_id):
			var mine: Array = feats.filter(func(perk: Dictionary) -> bool: return perk["branch"] == branch["id"])
			_check(mine.any(func(perk: Dictionary) -> bool: return perk["tier"] == 1), "%s has a way in" % branch["id"])
			_equal(mine.filter(func(perk: Dictionary) -> bool: return perk.get("keystone", false)).size(), 1, "%s ends in one keystone" % branch["id"])
		for perk: Dictionary in feats:
			var is_deep := int(perk["tier"]) >= 5
			_check(not is_deep or perk.get("requires_any", []).size() >= 1 or perk["requires_perks"].any(func(id: String) -> bool:
				return data.perks_by_id[id]["branch"] == "confluence"), "%s is behind a confluence" % perk["id"])
			_check(not (perk["modifiers"] as Array).is_empty() or perk.has("triggers") or perk.has("fusions"), "%s does something" % perk["id"])
			if perk["branch"] == "confluence":
				var joined: Dictionary = {}
				for parent: String in perk["requires_perks"]:
					joined[data.perks_by_id[parent]["branch"]] = true
				_check(joined.size() >= 2, "%s joins two branches" % perk["id"])
		var spots: Dictionary = canvas.layout(class_id)
		_equal(spots.size(), feats.size(), "every %s feat has a place" % class_id)
		var closest := INF
		for a: String in spots:
			for b: String in spots:
				if a < b:
					closest = minf(closest, spots[a].distance_to(spots[b]))
		_check(closest >= 76.0, "%s feats are a finger apart (%.0f)" % [class_id, closest])
		_check(spots.values().all(func(at: Vector2) -> bool: return at.x >= 38.0 and at.x <= canvas.COLUMN * 5 - 38.0), "none hangs over the edge")

	for bad: Array in [
		["unknown trigger", {"triggers": [{"on": "sneeze", "effects": [{"type": "nova"}]}]}],
		["unknown effect", {"triggers": [{"on": "hit", "effects": [{"type": "confetti"}]}]}],
		["unknown fusion skill", {"fusions": [{"first": "yodel", "then": "quake", "effects": [{"type": "nova"}]}]}],
		["parent below", {"requires_perks": ["living_bastion"]}],
	]:
		var original: Dictionary = data.perks_by_id["long_fault"]
		data.perks_by_id["long_fault"] = original.merged(bad[1], true)
		_expect_errors("a feat with an %s" % bad[0], data._validate_perks)
		data.perks_by_id["long_fault"] = original

	# Skill feats touch their own skill and no other.
	state.init_character("surveyor")
	state.character_level = 10
	state.unspent_perk_points = 20
	for perk_id: String in ["packed_charge", "double_fuse"]:
		_check(state.take_perk(perk_id), "take %s" % perk_id)
	var effects: GDScript = load("res://src/combat/skill_effects.gd")
	_equal(effects.get_count("shale_mine"), 2, "Double Fuse tosses two charges")
	_equal(effects.get_count("piercing_barrage"), 5, "and leaves the fan alone")
	_equal(state.get_perk_lock_reason("sap_master"), "Needs Sapper's Line", "a keystone names what is missing")
	state.take_perk("sappers_line")
	_equal(state.get_perk_lock_reason("sap_master"), "Needs a confluence", "then asks for a confluence")
	for perk_id: String in ["light_pack", "rope_work", "trip_line", "sap_master"]:
		_check(state.take_perk(perk_id), "take %s" % perk_id)
	_equal(effects.get_count("shale_mine"), 3, "Sap-Master adds a third")
	_equal(state.get_feat_rules("fusions").size(), 1, "Trip Line is ready to fuse")
	_check(is_equal_approx(state.get_skill_modifier("shale_mine", "sunder_on_hit"), 0.2), "traps shred armor")
	_check(is_zero_approx(state.get_skill_modifier("barbed_bolt", "sunder_on_hit")), "bolts do not")
	state.init_character("delver")
	_equal(state.get_feat_rules("fusions").size(), 0, "a new character starts without rules")


func _test_feat_page() -> void:
	state.init_character("delver")
	state.character_level = 3
	state.unspent_perk_points = 2
	var page: Control = load("res://src/ui/feat_tree_page.gd").new()
	root.add_child(page)
	page.refresh()
	var canvas: Control = page._tree
	for perk_id: String in canvas.positions:
		_equal(canvas.get_feat_at(canvas.positions[perk_id]), perk_id, "tapping %s finds it" % perk_id)
		page.select(perk_id)
		_check(not page._text.text.is_empty() and not page._button.text.is_empty(), "%s can be read" % perk_id)
	page.select("tectonic_juggernaut")
	_check(page._button.disabled and page._text.text.contains("One of: The Last Shift, Avalanche"), "the keystone lists what it needs")
	page.select("breach_breaker")
	_equal(page._button.text, "UNLOCK", "an open feat can be unlocked")
	page._button.pressed.emit()
	_equal(state.get_perk_rank("breach_breaker"), 1, "and the button does it")
	_equal(page._button.text, "RANK UP", "then ranks up")
	_check(page._text.text.contains("Now: ") and page._text.text.contains("Rank 2: "), "showing now and next")
	page._button.pressed.emit()
	_equal(page._button.text, "No feat points", "until points run out")
	state.init_character("resonant")
	page.refresh()
	_equal(data.get_perk_def(page.get_selected())["owner_class"], "resonant", "another class gets its own tree")
	page.free()


func _test_feat_respec() -> void:
	state.init_character("delver")
	state.character_level = 4
	state.unspent_perk_points = 4
	for perk_id: String in ["breach_breaker", "breach_breaker", "long_fault"]:
		_check(state.take_perk(perk_id), "take %s" % perk_id)
	var bonus: float = state.get_skill_modifier("seismic_slam", "range_pct")
	_check(bonus > 0.0, "the feat works")
	_equal(state.get_respec_cost(), 150, "50 gold and 25 a level")
	state.gold = 149
	_check(not state.respec_feats(), "not without the gold")
	_equal(state.get_perk_rank("long_fault"), 1, "and nothing is lost")
	state.gold = 200
	_check(state.respec_feats(), "with the gold")
	_equal([state.gold, state.unspent_perk_points, state.perk_ranks.size()], [50, 4, 0], "every point comes back")
	_check(is_zero_approx(state.get_skill_modifier("seismic_slam", "range_pct")), "and the feat stops working")
	state.gold = 1000
	_check(not state.respec_feats(), "nothing to pay for twice")
	# Guardians teach something the first time.
	state.init_character("delver")
	state.delve.discover_ruin("chalk_foundations")
	var before: int = state.unspent_perk_points
	state.delve.record_guardian_killed(2)
	_equal(state.unspent_perk_points, before + 2, "the first kill pays two feat points")
	state.delve.record_guardian_killed(2)
	_equal(state.unspent_perk_points, before + 2, "the second does not")
	state.init_character("delver")


# --- The Pale Shelf ----------------------------------------------------------------------------

func _test_pale_shelf() -> void:
	var builder: GDScript = load("res://src/world/overworld_builder.gd")
	var zones: Array = builder.get_zones()
	_check(zones.size() >= 25, "%d valleys" % zones.size())
	var area := 0.0
	var ids: Dictionary = {}
	for zone: Dictionary in zones:
		area += zone["rect"].get_area()
		ids[zone["id"]] = true
	_equal(ids.size(), zones.size(), "each valley has its own id")
	_check(area > 11264.0 * 3.0, "three times the ground there was (%d m2)" % area)
	var kits: Dictionary = {}
	for kit: Array in [["wild", "wilderness_kit"], ["ow", "overworld_kit"], ["s1", "stratum1_kit"], ["npc", "npc_kit"]]:
		kits[kit[0]] = load("res://assets/models/%s.glb" % kit[1]).instantiate()
	var tracker: GDScript = load("res://src/core/delve_tracker.gd")
	for zone: Dictionary in zones:
		_check(builder.BOUNDS.grow(-24.0).encloses(zone["rect"]), "%s is well inside the terrain" % zone["id"])
		if not zone.has("wild"):
			continue
		_check(not zone["wild"]["landmarks"].is_empty(), "%s has something to find" % zone["id"])
		for prop: Array in zone["wild"]["props"]:
			var kit: Node = kits[prop[0].get_slice(":", 0)]
			_check(kit.find_child(prop[0].get_slice(":", 1), true, false) != null, "%s exists" % prop[0])
		for pack: Dictionary in zone["wild"]["packs"]:
			for kind: String in pack["kinds"]:
				_check(tracker.ENEMY_KINDS.has(kind), "%s is an enemy" % kind)
	for kit: Node in kits.values():
		kit.free()


func _test_landmarks() -> void:
	state.init_character("delver")
	_check(data.landmarks.size() >= 20, "%d landmarks" % data.landmarks.size())
	var quest: Dictionary = state.town_quests.get_quest_def("the_map_is_wrong")
	var first: Dictionary = data.landmarks[0]
	var gold: int = state.gold
	_check(state.find_landmark(first["id"]), "a landmark is found")
	_equal(state.gold, gold + int(first["gold"]), "and pays")
	_check(not state.find_landmark(first["id"]), "once")
	_equal(state.gold, gold + int(first["gold"]), "only")
	_check(not state.find_landmark("atlantis"), "not one that does not exist")
	_check(state.town_quests.accept(quest["id"]), "Orin's map quest is offered")
	_equal(state.town_quests.get_progress(quest["id"]), 1, "landmarks found earlier count")
	for i in range(1, 6):
		state.find_landmark(data.landmarks[i]["id"])
	_equal(state.town_quests.get_state(quest), "turnin", "six finish it")
	state.explore_zone("moonwell")
	var saved: Dictionary = _through_json(state.to_save_dict())
	state.init_character("delver")
	_equal(state.found_landmarks.size(), 0, "a new character has found nothing")
	saved["found_landmarks"].append("atlantis")
	state.load_save_dict(saved)
	_equal(state.found_landmarks.size(), 6, "landmarks are saved, unknown ones dropped")
	_check(state.explored_zones.has("moonwell"), "so are valleys")
	saved.erase("found_landmarks")
	saved.erase("explored_zones")
	state.load_save_dict(saved)
	_equal(state.found_landmarks.size(), 0, "old saves load without them")
	state.init_character("delver")


# --- Skill Runes -------------------------------------------------------------------------------

func _test_skill_runes() -> void:
	state.init_character("delver")
	# Every skill in skills.json has 3 unique Lithic Runes unlocking at Ranks 2, 3, and 5
	for skill_id: String in data.skills_by_id:
		var runes: Array = data.get_skill_runes(skill_id)
		_equal(runes.size(), 3, "%s has 3 runes" % skill_id)
		var ranks: Array = runes.map(func(r: Dictionary) -> int: return int(r.get("unlock_rank", 0)))
		_equal(ranks, [2, 3, 5], "%s rune unlock ranks are [2, 3, 5]" % skill_id)

	# Rank 1 skill cannot equip its Rank 2 rune yet
	_check(not state.is_rune_unlocked("seismic_slam", "ss_undertow"), "Rank 2 rune locked at Rank 1")
	_check(not state.equip_skill_rune("seismic_slam", "ss_undertow"), "cannot equip locked rune")

	# Raise Seismic Slam to Rank 3 -> Rank 2 & Rank 3 runes unlock, Rank 5 stays locked
	state.skill_progress["seismic_slam"]["rank"] = 3
	_check(state.is_rune_unlocked("seismic_slam", "ss_undertow"), "Undertow unlocked at Rank 3")
	_check(state.is_rune_unlocked("seismic_slam", "ss_cracked_seam"), "Cracked Seam unlocked at Rank 3")
	_check(not state.is_rune_unlocked("seismic_slam", "ss_fault_pillar"), "Bedrock Eruption still locked at Rank 3")

	var base_dmg: float = state.get_skill_damage("seismic_slam")
	var base_echo: float = state.get_skill_modifier("seismic_slam", "echo")
	var base_sunder: float = state.get_skill_modifier("seismic_slam", "sunder_on_hit")

	# Equip Undertow: adds pull trigger + slow + -10% damage only on seismic_slam
	_check(state.equip_skill_rune("seismic_slam", "ss_undertow"), "equip Undertow rune")
	_equal(state.get_equipped_rune_id("seismic_slam"), "ss_undertow", "Undertow recorded")
	_check(state.get_skill_damage("seismic_slam") < base_dmg, "Undertow applies -10% damage trade-off")
	_check(state.get_skill_modifier("seismic_slam", "slow_on_hit") >= 0.34, "Undertow applies slow_on_hit")
	_equal(state.get_skill_modifier("rending_cleave", "slow_on_hit"), 0.0, "rune modifier stays scoped to its skill")
	var has_pull_trig := false
	for rule: Dictionary in state.get_feat_rules("triggers"):
		if String(rule.get("key", "")).begins_with("rune/seismic_slam/ss_undertow"):
			has_pull_trig = true
	_check(has_pull_trig, "Undertow registers its cast pull trigger in SkillEffects rules")

	# Swap to Cracked Seam: adds sunder + echo, restores base damage
	_check(state.equip_skill_rune("seismic_slam", "ss_cracked_seam"), "swap to Cracked Seam")
	_check(absf(state.get_skill_damage("seismic_slam") - base_dmg) < 0.01, "damage restored on swap")
	_check(state.get_skill_modifier("seismic_slam", "echo") > base_echo + 0.35, "Cracked Seam adds echo")
	_check(state.get_skill_modifier("seismic_slam", "sunder_on_hit") > base_sunder + 0.20, "Cracked Seam adds sunder")

	# Primary skill rune also works & changes skill color
	state.skill_progress["rending_cleave"]["rank"] = 2
	var default_col: Color = state.get_skill_color("rending_cleave")
	_check(state.equip_skill_rune("rending_cleave", "rc_serrated"), "equip primary skill rune")
	_check(state.get_skill_color("rending_cleave") != default_col, "equipped rune tints skill color")

	# Save / Load round-trip + backward compatibility
	var saved: Dictionary = _through_json(state.to_save_dict())
	state.init_character("delver")
	_equal(state.get_equipped_rune_id("seismic_slam"), "", "new character clears equipped runes")
	state.load_save_dict(saved)
	_equal(state.get_equipped_rune_id("seismic_slam"), "ss_cracked_seam", "equipped rune restored from save")
	_equal(state.get_equipped_rune_id("rending_cleave"), "rc_serrated", "primary rune restored from save")

	# Unequip restores baseline cleanly
	_check(state.equip_skill_rune("seismic_slam", ""), "unequip rune")
	_equal(state.get_equipped_rune_id("seismic_slam"), "", "rune cleared")
	_equal(state.get_skill_modifier("seismic_slam", "echo"), base_echo, "echo restored to baseline")

	# Legacy save without equipped_runes loads cleanly
	saved.erase("equipped_runes")
	state.load_save_dict(saved)
	_equal(state.get_equipped_rune_id("seismic_slam"), "", "old saves load cleanly without equipped_runes")
	state.init_character("delver")


# --- Act I Dungeons, Boss-Only Anchors, Ecology & New Monsters --------------------------------

func _test_act1_dungeons() -> void:
	var Gen: GDScript = load("res://src/world/stratum_generator.gd")
	var Eco: GDScript = load("res://src/world/dungeon_ecology.gd")
	var Aff: GDScript = load("res://src/combat/damage_affinities.gd")
	var Boss: GDScript = load("res://src/entities/enemy_guardian_3d.gd")

	Delve._deepest_built_floor = 0
	var expected_ruins := [
		"chalk_foundations", "sluice_vaults", "sunken_spillway",
		"collapsed_cistern", "singing_ossuary", "kiln_shaft",
	]
	for rid: String in expected_ruins:
		var rdef: Dictionary = Delve.get_ruin_def(rid)
		_check(not rdef.is_empty(), "ruin %s exists" % rid)
		_check(not String(rdef.get("overworld_station", "")).is_empty(), "%s has overworld_station" % rid)
		_check((rdef.get("ecology", []) as Array).size() >= 5, "%s defines gradual ecology" % rid)

	# Main dungeons roll 10-15 floors split into 3 Boss Tiers of 3-5 floors each across seeds
	var chalk_totals := {}
	for seed_i in range(1, 35):
		for rid: String in ["chalk_foundations", "sluice_vaults", "sunken_spillway"]:
			var lay: Dictionary = Delve.get_ruin_layout(rid, seed_i)
			var total := int(lay["total_floors"])
			var fr: Array = Delve.get_ruin_def(rid)["floor_range"]
			_check(total >= int(fr[0]) and total <= int(fr[1]), "%s seed %d total %d in range" % [rid, seed_i, total])
			var tiers: Array = lay["tiers"]
			_equal(tiers.size(), 3, "%s seed %d has 3 boss tiers" % [rid, seed_i])
			var bosses: Array = lay["boss_floors"]
			_equal(bosses.size(), 3, "%s seed %d has 3 boss floors" % [rid, seed_i])
			_equal(int(bosses[2]), total, "%s seed %d final boss on last floor" % [rid, seed_i])
			for t: Dictionary in tiers:
				var span := int(t["last"]) - int(t["first"]) + 1
				_check(span >= 3 and span <= 5, "%s tier %d span %d in [3..5]" % [rid, int(t["tier"]), span])
				var bdef: Dictionary = Boss.get_boss(rid, int(t["boss_floor"]))
				_check(not String(bdef.get("title", "")).is_empty(), "%s tier %d has named boss" % [rid, int(t["tier"])])
			if rid == "chalk_foundations":
				chalk_totals[total] = true
	_check(chalk_totals.size() >= 4, "chalk_foundations varies floor count across seeds (%s)" % [chalk_totals.keys()])
	_equal(Delve.get_ruin_layout("chalk_foundations", 77), Delve.get_ruin_layout("chalk_foundations", 77), "layout deterministic per seed")

	# Boss-only Anchors: Floor 1 + Boss Floors ONLY!
	state.init_character("delver")
	state.run_seed = 42
	state.delve.current_ruin_id = "chalk_foundations"
	var chalk_lay: Dictionary = Delve.get_ruin_layout("chalk_foundations", 42)
	var chalk_bosses: Array = chalk_lay["boss_floors"]
	for f in range(1, int(chalk_lay["total_floors"]) + 1):
		var want_anchor: bool = (f == 1) or chalk_bosses.has(f)
		_equal(Gen.has_anchor_floor(f), want_anchor, "floor %d anchor == %s" % [f, str(want_anchor)])

	# Side dungeons: 3-5 floors + boosted loot/unique multipliers
	for side_id: String in ["singing_ossuary", "kiln_shaft"]:
		var rdef: Dictionary = Delve.get_ruin_def(side_id)
		_check(float(rdef.get("loot_rarity_mult", 1.0)) >= 1.5, "%s boosts loot rarity" % side_id)
		_check(float(rdef.get("unique_chance_mult", 1.0)) >= 2.0, "%s boosts unique chance" % side_id)
		var lay: Dictionary = Delve.get_ruin_layout(side_id, 42)
		_check(int(lay["total_floors"]) >= 3 and int(lay["total_floors"]) <= 5, "%s rolls 3-5 floors" % side_id)

	# Gradual Ecology transitions across normalized depth 0.0 -> 1.0
	var early_w: Dictionary = Eco.get_weights("chalk_foundations", 1, 13)
	var mid_w: Dictionary = Eco.get_weights("chalk_foundations", 7, 13)
	var deep_w: Dictionary = Eco.get_weights("chalk_foundations", 13, 13)
	_check(float(early_w.get("husk", 0.0)) > float(deep_w.get("husk", 0.0)), "husks fade in deep floors")
	_check(float(early_w.get("skitterer", 0.0)) > float(deep_w.get("skitterer", 0.0)), "skitterers fade in deep floors")
	_check(float(mid_w.get("wraith", 0.0)) > 0.0, "wraiths mix into mid floors")
	_check(float(deep_w.get("cantor", 0.0)) > float(early_w.get("cantor", 0.0)), "cantors emerge in deep floors")
	_check(float(deep_w.get("hound", 0.0)) > float(early_w.get("hound", 0.0)), "kiln hounds emerge in deep floors")

	# All 4 new monsters exist in affinities, enemy kinds, and 3D model assets
	for nk: String in ["skitterer", "wraith", "cantor", "hound"]:
		_check(Delve.ENEMY_KINDS.has(nk), "%s in ENEMY_KINDS" % nk)
		_check(Aff.ENEMY_MULT.has(nk), "%s in DamageAffinities" % nk)
	for glb: String in [
		"salt_skitterer.glb", "cistern_wraith.glb", "choir_cantor.glb", "kiln_hound.glb",
		"arch_calcinator.glb", "drowned_regulator.glb", "choir_sovereign.glb", "slag_colossus.glb",
	]:
		_check(ResourceLoader.exists("res://assets/models/%s" % glb), "3D model %s exists" % glb)

	# Tier-gated quests & guaranteed Named Unique + Feat Point rewards
	state.init_character("delver")
	state.run_seed = 42
	var d: RefCounted = state.delve
	d.enter_ruin("singing_ossuary")
	d.record_secret("ossuary_slab")
	d.record_scout_complete()
	var oss_last: int = Delve.get_last_floor("singing_ossuary")
	d.record_floor_reached(oss_last)
	d.record_guardian_killed(oss_last)
	var fp_before: int = state.unspent_perk_points
	state.inventory.bag.clear()
	_equal(d.claim_reward("singing_ossuary", "choir_of_the_unlisted"), "", "Singing Ossuary quest pays out")
	_equal(state.inventory.bag[0]["unique_id"], "face_of_the_choir", "awards named Unique Face of the Choir")
	_equal(state.unspent_perk_points, fp_before + 1, "awards +1 Bonus Feat Point")

	# Main dungeon Tier 3 quest stays locked until Tier 2 Boss falls, then unlocks!
	d.enter_ruin("chalk_foundations")
	d.record_secret("resonance_conduit")
	d.record_scout_complete()
	_check(not _offers(d, "chalk_foundations", "unseal_the_calcinator"), "Tier 3 Capstone locked before Tier 2 Boss")
	var b1: int = int(chalk_bosses[0])
	var b2: int = int(chalk_bosses[1])
	var b3: int = int(chalk_bosses[2])
	d.record_guardian_killed(b1)
	_check(_offers(d, "chalk_foundations", "cut_the_taproot"), "Tier 2 Boss quest unlocks after Tier 1 Boss")
	_check(not _offers(d, "chalk_foundations", "unseal_the_calcinator"), "Tier 3 Capstone still locked before Tier 2 Boss")
	d.record_guardian_killed(b2)
	_check(_offers(d, "chalk_foundations", "unseal_the_calcinator"), "Tier 3 Capstone unlocks after Tier 2 Boss")
	d.record_guardian_killed(b3)
	state.inventory.bag.clear()
	_equal(d.claim_reward("chalk_foundations", "unseal_the_calcinator"), "", "Tier 3 Capstone claims cleanly")
	_equal(state.inventory.bag[0]["unique_id"], "ribs_of_the_shelf", "Capstone awards Ribs of the Shelf")

	# Per-ruin attuned checkpoints: isolated per ruin + save/load + legacy migration
	state.init_character("delver")
	state.delve.enter_ruin("chalk_foundations")
	state.attune_floor(1)
	state.attune_floor(4)
	_check(state.is_floor_attuned(4, "chalk_foundations"), "Floor 4 attuned in Chalk Foundations")
	_check(not state.is_floor_attuned(4, "sluice_vaults"), "Floor 4 NOT leaked to Sluice Vaults")
	_check(not state.is_floor_attuned(1, "kiln_shaft"), "Floor 1 NOT leaked to Kiln Shaft")
	state.delve.enter_ruin("kiln_shaft")
	state.attune_floor(3)
	_equal(state.get_attuned_floors("kiln_shaft"), [3], "Kiln Shaft tracks its own checkpoint")
	_equal(state.get_attuned_floors("chalk_foundations"), [1, 4], "Chalk Foundations keeps its checkpoints")
	_equal(state.get_fast_travel_ruins(), ["chalk_foundations", "kiln_shaft"], "fast travel lists unlocked ruins")
	var saved_attuned: Dictionary = _through_json(state.to_save_dict())
	state.init_character("delver")
	state.load_save_dict(saved_attuned)
	_equal(state.get_attuned_floors("chalk_foundations"), [1, 4], "Chalk Foundations checkpoints survive save")
	_equal(state.get_attuned_floors("kiln_shaft"), [3], "Kiln Shaft checkpoints survive save")
	_check(not state.is_floor_attuned(4, "sluice_vaults"), "Sluice Vaults stays unattuned after load")
	# Legacy save migration (flat attuned_floors only, no attuned_floors_by_ruin)
	saved_attuned.erase("attuned_floors_by_ruin")
	saved_attuned["attuned_floors"] = [1, 4]
	state.init_character("delver")
	state.load_save_dict(saved_attuned)
	_equal(state.get_attuned_floors("chalk_foundations"), [1, 4], "legacy checkpoints migrate to Chalk Foundations")
	_check(not state.is_floor_attuned(4, "sluice_vaults"), "legacy checkpoints do not leak to Sluice Vaults")
	state.init_character("delver")

func _test_delta_strip() -> void:
	# Test ItemText.delta_strip helper for gear comparison
	var make := func(dmg: float, hp: float, crit: float) -> Dictionary:
		return {"modifiers": [
			{"key": "damage_flat", "value": dmg},
			{"key": "max_health", "value": hp},
			{"key": "crit_chance", "value": crit},
		]}
	var worn: Dictionary = make.call(10.0, 100.0, 0.05)
	var better: Dictionary = make.call(15.0, 120.0, 0.08)
	var worse: Dictionary = make.call(5.0, 80.0, 0.03)
	var identical: Dictionary = make.call(10.0, 100.0, 0.05)

	# Identical items should return empty strip
	var empty: Array = Text.delta_strip(worn, identical)
	_equal(empty.size(), 0, "delta_strip returns empty for identical items")

	# Better item should show gains
	var gains: Array = Text.delta_strip(worn, better)
	_check(gains.size() >= 3, "delta_strip shows multiple gains")
	var has_dmg_gain := false
	var has_hp_gain := false
	for entry: Dictionary in gains:
		if "DMG" in String(entry["text"]) and bool(entry["good"]):
			has_dmg_gain = true
		if "HP" in String(entry["text"]) and bool(entry["good"]):
			has_hp_gain = true
	_check(has_dmg_gain, "delta_strip shows DMG gain as good")
	_check(has_hp_gain, "delta_strip shows HP gain as good")

	# Worse item should show losses
	var losses: Array = Text.delta_strip(worn, worse)
	_check(losses.size() >= 3, "delta_strip shows multiple losses")
	var has_dmg_loss := false
	for entry: Dictionary in losses:
		if "DMG" in String(entry["text"]) and not bool(entry["good"]):
			has_dmg_loss = true
	_check(has_dmg_loss, "delta_strip shows DMG loss as bad")


func _test_ruin_overworld_stations() -> void:
	# Verify all ruins have valid overworld_station references
	var ruins: Array = Delve.get_ruins()
	for ruin: Dictionary in ruins:
		var rid: String = String(ruin["id"])
		var station: String = String(ruin.get("overworld_station", ""))
		_check(not station.is_empty(), "ruin %s has overworld_station" % rid)

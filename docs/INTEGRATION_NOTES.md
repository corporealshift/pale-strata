# Integration notes: `overnight/claude-systems-content`

Everything below goes in files this branch does not own. All of it was applied to a scratch merge
of this branch with `overnight/antigravity-3d-world` at `4dd403f`. That merge had no conflicts,
passed the logic tests with `--require-wiring`, and ran through all 8 floors and the cistern.

**The game runs without any of this.** Until the hooks are in, New Delve always starts a Delver
(and logs a warning), set bonuses are shown but not applied, and there is no Codex tab.

Check the result with:

```bash
godot --headless --path game --import --quit
godot --headless --path game -s ../tools/tests/run_logic_tests.gd -- --require-wiring
```

On this branch alone six hooks are listed as `TODO`, which does not fail the run. One of them, "cistern
floors", is already done on `antigravity-3d-world` and turns green with the merge.

---

## Required

### `game/src/core/game_state.gd`

1. Codex. Next to `var delve`, at the start of `init_character("delver")` in `_ready()`, and after
   `delve.reset()` in `init_character()`:

```gdscript
var codex: CodexTracker = CodexTracker.new()

	codex.bind(delve)          # _ready(), before init_character("delver")

	codex.reset()              # init_character(), right after delve.reset()
```

2. Codex saves. In `to_save_dict()`, and in `load_save_dict()` **after** the `delve` block:

```gdscript
		"codex": codex.to_dict(),

	var codex_dict: Variant = data.get("codex", {})
	codex.from_dict(codex_dict if codex_dict is Dictionary else {})
```

3. Class starter weapon, in `init_character()`:

```gdscript
	var starter_pick := ItemGenerator.make_starter_weapon(class_id)
```

4. Set bonuses, in `_recompute_derived()` between the equipment loop and the buff loop:

```gdscript
	_add_modifiers(SetBonuses.get_modifiers(inventory.equipped), 1)
```

5. `energy_on_hit` (Voltaic Filament glyph, several relics), at the end of `register_hit()`:

```gdscript
	var charge := get_modifier("energy_on_hit")
	if charge > 0.0:
		energy = minf(max_energy, energy + charge)
		stats_changed.emit()
```

6. `tonic_duration_pct` (Slow Sip perk), in `use_tonic()`:

```gdscript
		float(tdef.get("duration", 25.0)) * (1.0 + get_modifier("tonic_duration_pct")),
```

7. Ruin name, in `enter_floor()`. The cistern is otherwise titled "Chalk Foundations":

```gdscript
		var ruin := DelveTracker.get_ruin_def(delve.current_ruin_id)
		var max_f := StratumGenerator.get_max_floor()
		current_stratum_name = "%s · Floor %d / %d" % [ruin.get("name", "Stratum I"), floor_number, max_f]
```

### `game/src/world/main_3d.gd`

1. Class picker. The signal now carries the class id:

```gdscript
func _on_new_delve(slot: int, start_at_town: bool, class_id: String) -> void:
	GameState.active_save_slot = slot
	GameState.init_character(class_id)
```

2. **Campaign blocker without this.** Attuned floors are shared by both ruins, so after Chalk
   Foundations the cistern's Floor 1 Anchor is already lit and the cistern can never be scouted.
   In `_load_floor()`:

```gdscript
		_floor.anchor.set_attuned(
			GameState.attuned_floors.has(floor_number)
			and (floor_number != 1 or GameState.delve.is_scouted(GameState.delve.current_ruin_id))
		)
```

3. Guardian falls, in `_connect_guardian()`. Stratum I now ends on Floor 4, but the last floor is
   8 (or 2 in the cistern):

```gdscript
		var ruin := DelveTracker.get_ruin_def(GameState.delve.current_ruin_id)
		if ruin["kind"] == "main" and _floor.floor_number == 4:
			GameState.stratum_1_cleared = true
		if _floor.descent.is_stratum_end:
			# ... unchanged, but without "stratum_1_cleared = true", and with this toast text:
			# "%s CLEARED! Claim your hoard & step into the Golden Ascent" % String(ruin["name"]).to_upper()
```

4. Weapon rack, in `_use_camp_station()`:

```gdscript
				var spare := ItemGenerator.make_starter_weapon(GameState.active_class_id)
				# ... and the toast: "Equipped %s from the Guild Rack" % spare["name"]
```

### `game/src/ui/character_modal.gd`

1. Codex tab. Seven tabs fit if the tab buttons go from 108 to 94 px wide.

```gdscript
enum Tab { CHARACTER, LOADOUT, GEAR, ENCHANT, CRUCIBLE, STASH, CODEX }
var _codex_page: CodexPage

	_add_tab_button(header, Tab.CODEX, "CODEX")      # _build(), after STASH

	_codex_page = CodexPage.new()                    # _build(), after _stash_page
	_codex_page.setup(GameState.codex)
	column.add_child(_codex_page)

	_codex_page.visible = _tab == Tab.CODEX          # _refresh()
		Tab.CODEX:                                   # _refresh(), in the match
			_codex_page.refresh()
```

2. Perk and skill cards. They are built once, for the Delver the game boots with, so other classes
   see the Delver's perks. Build a card for every perk and skill (drop the `if` around both
   `_add_card` / `_add_skill_card` lines) and hide them on refresh instead:

```gdscript
		var card: Dictionary = _perk_cards[perk_id]
		card["card"].visible = GameState.is_perk_in_pool(perk_id)

		var card: Dictionary = _skill_cards[skill_id]
		card["card"].visible = skill_id != GameState.primary_skill_id
```

---

## Optional

**Orin's lines follow the act and the place** (`main_3d.gd`, `"archivist"`; `_rumor_idx` can go).
`sera`, `bram` and `maren` work the same way:

```gdscript
			var zone := "town" if GameState.current_floor == -2 else "camp"
			var said := DataLoader.get_dialogue("orin", GameState.delve.get_current_act()["id"], zone)
			var line := "Rested & restored." if said.is_empty() else "Orin: \"%s\"" % said
```

**Toast for a new journal** (`main_3d.gd`, `_ready()`). Loading a save re-reports old journals, so
keep the title-menu check:

```gdscript
	GameState.codex.lore_unlocked.connect(func(entry: Dictionary) -> void:
		if not _in_title_menu:
			_hud.show_toast("Codex  ·  %s" % entry["title"], UiKit.GOLD, MobileHUD.ToastPriority.PICKUP)
	)
```

**Not written or tested, only suggested:**

- `player_3d.gd`: also play `ShootCrossbow` when the skill's own `aim_mode` is `harpoon_bolt`, so
  Volley Shot does not use the cleave animation.
- `ruin_secret_3d.gd`: `slag_crucible`, `sounding_chart`, `tide_register` and the `copper_valve`
  object use the plain survey plate shape. They work, but could have their own.
- Checkpoints above Floor 1 are still shared by both ruins: attuning Floor 2 in one lights it in
  the other. Storing attuned floors per ruin would fix it.
- Only Maren stands in the delve camp. `GameState.delve.get_deployed_crew()` lists everyone who
  should be there, and each `camp_spot` was checked against the current camp props. Their tasks and
  rewards already work from the Guild Crew panel.

---

## What the 3D side can rely on

- **`item["visual_seed"]`** is an `int` from 0 to 2³²−1 on every item, and stays the same through
  saves, Ascend and equipping. Items from old saves and Crucible fusions get one when they enter the
  bag. Starter weapons of one kind all share a seed.
- **`item["set_id"]`** is `""`, `dredgers_rig`, `survey_regalia` or `ossuary_kit`. Set pieces have
  rarity `unique`; use `ItemText.rarity_color(item)` to get their emerald.
- **`DelveTracker.get_last_floor(ruin_id)`** gives a ruin's last floor. Acts II and III and all
  Floor 5–8 tasks appear once `StratumGenerator.get_max_floor()` reaches 8 in the main ruin.
- `DelveTracker.enemy_killed(kind, floor)` fires for every kill. The codex uses it, so it needs no
  hook of its own.

## Behaviour changes to know about

- **Damage reduction on gear no longer grows with item level**, and Ascend no longer raises it.
  It used to add up past the game's 80% limit with three deep armor pieces. Items already in a save
  keep their old values.
- Relic drawbacks also keep their written size at every item level.
- Specialists work at both ruins' camps once found, because some of their tasks are in the other one.
- Version 1 campaign saves load; a fallen guardian counts as Floor 4 (Floor 2 in the cistern).

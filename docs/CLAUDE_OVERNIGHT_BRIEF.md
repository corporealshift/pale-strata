# Pale Strata — Overnight Parallel Development Brief (Claude Code)

> **Goal:** Build out deep Diablo 2 / Diablo 1 RPG systems, all 3 playable classes, expanded loot/sets/uniques, Stratum II progression data, Bestiary & Lore Codex, and automated headless tests — while **Antigravity** works in parallel on Procedural 3D Weapons & Armor, Living Town NPCs, Stratum II 3D Biome/Props, Combat VFX, Audio, and Android Vulkan QA.
>
> **Branch / Worktree:** Work in the dedicated git worktree `/home/kyle/Projects/pale-strata-claude` on branch `overnight/claude-systems-content` (branched cleanly from the same baseline commit as Antigravity's `overnight/antigravity-3d-world`). Keep commits small, logical, and well-tested so both branches merge cleanly via PR.

---

## 1. Strict File Ownership (Zero Merge Conflicts!)

To guarantee a zero-conflict PR merge tomorrow morning, **only edit/create files in your column below**:

### Claude Code Owns (Edit & Create Freely)
- **Data (`game/data/`):**
  - `game/data/classes.json` (all 3 classes: `delver`, `resonant`, `surveyor`)
  - `game/data/skills.json`
  - `game/data/perks.json`
  - `game/data/affixes.json`
  - `game/data/items.json`
  - `game/data/enchantments.json`
  - `game/data/delve_crew.json`
  - `game/data/camp_rumors.json`
  - `game/data/lore_codex.json` **(NEW)**
- **RPG Systems & Loot (`game/src/core/`, `game/src/loot/`, `game/src/combat/`):**
  - `game/src/core/data_loader.gd`
  - `game/src/core/delve_tracker.gd`
  - `game/src/core/codex_tracker.gd` **(NEW)**
  - `game/src/combat/combat_math.gd`
  - `game/src/loot/item_generator.gd`
  - `game/src/loot/set_bonuses.gd` **(NEW)**
  - `game/src/loot/item_text.gd`
  - `game/src/loot/inventory.gd`
- **UI Pages (`game/src/ui/`):**
  - `game/src/ui/start_menu.gd` (add 3-class picker on New Delve!)
  - `game/src/ui/gear_page.gd` (display Set Bonuses & visual flavor / lore quotes)
  - `game/src/ui/enchant_page.gd` (surface expanded rune/glyph catalog)
  - `game/src/ui/stash_page.gd` (filter/sort or set-bonus tooltips)
  - `game/src/ui/quest_tracker.gd` (Act I–III + side-ruin clarity)
  - `game/src/ui/codex_page.gd` **(NEW — Bestiary + Lore Journal touch UI)**
- **Automated Tests (`tools/tests/`):**
  - `tools/tests/run_logic_tests.gd` **(NEW — headless Godot test runner)**

### Do NOT Edit (Owned by Antigravity on `overnight/antigravity-3d-world`)
- `game/src/entities/*` (including `player_3d.gd`, `procedural_gear_3d.gd`, all `enemy_*_3d.gd`)
- `game/src/world/*` (including `main_3d.gd`, `town_builder.gd`, `overworld_builder.gd`, `camp_builder.gd`, `stratum_generator.gd`, `floor_population.gd`, `ground_loot.gd`)
- `game/src/vfx/*`
- `game/src/audio/*`
- `game/src/ui/character_modal.gd`, `game/src/ui/hud.gd`, `game/src/ui/crucible_page.gd`, `game/src/ui/minimap.gd`
- `game/src/core/game_state.gd` *(Read-only contract! If you need a new hook like `codex` or `set_bonuses` in `GameState` or a `CODEX` tab in `CharacterModal`, document the exact 3–5 line wiring snippet in `docs/INTEGRATION_NOTES.md` and keep your classes completely standalone so Antigravity/merge integrates cleanly!)*
- `game/data/strata.json` & `game/data/tonics.json` *(Antigravity owns Stratum II biome config & room/pack tables here.)*
- `tools/blender_3d/*`, `tools/audio_gen/*`, `game/assets/*`

---

## 2. Deliverables (Priority Order)

### A. Make All 3 Classes Playable (`delver`, `resonant`, `surveyor`)
`game/data/classes.json` already defines **Delver**, **Resonant**, and **Surveyor**. Flesh them out into genuinely distinct ARPG builds:
1. **`game/data/classes.json`**: Add starter weapon (`starter_weapon`: `"survey_pick"`, `"tuning_stave"`, `"harpoon_bow"`) and starter armor hints plus clear build identity copy.
2. **`game/data/skills.json`**: Ensure every class's `primary_skill` and `starting_skills` exist and work with `Player3D`'s existing aim/cast modes (`cone`, `line`, `self`, `harpoon_bolt`, `heavy`, `guard`, `dash`), AND add **6–8 new unlockable skills** across the 3 classes (e.g. *Whirlwind Cleave*, *Tectonic Spire*, *Resonance Nova*, *Crystal Aegis*, *Phase Blink*, *Volley Shot*, *Caltrop Trap*, *Shatter Lance*).
   - Keep every skill grounded in existing JSON fields (`id`, `name`, `short_label`, `owner_class`, `tags`, `aim_mode`, `range`, `energy_cost`, `cooldown`, `base_damage`, `stat_scaling`, `knockback`, `color_hex`, `tablet_weight`, `description`, optional `heavy`/`guard`/`dash`).
3. **`game/data/perks.json`**: Expand to **18+ build-defining perks** (universal + class-specific trees with prerequisites & capstones: e.g. Quake Mastery, Harmonic Overcharge, Precision Lifesteal, Guard Retaliation, Relic Seeker, Tonic Efficiency, Crucible Savant).
4. **`game/src/ui/start_menu.gd`**: Upgrade the **New Delve** flow with a clean, tactile **3-Class Picker** (Delver / Resonant / Surveyor cards showing epithet, base stats, primary weapon/skill, and accent color). Emit `new_delve_requested(slot, start_at_town, class_id)` (or keep backward-compatible default `class_id := "delver"` so existing callers don't break!).

### B. Deep Loot Economy: `visual_seed`, Item Sets, 15+ Unique Relics & Tiered Affixes (ilvl 1–16)
1. **Deterministic `visual_seed` in `game/src/loot/item_generator.gd` (CRITICAL CONTRACT FOR ANTIGRAVITY'S PROCEDURAL 3D GEAR!):**
   - Every item returned by `ItemGenerator.roll()` and `make_starter_pick()` MUST include `"visual_seed": int` (generated via `rng.randi()`).
   - Also support `"set_id": String` (empty `""` for non-set items) and optional `"flavor": String` (short atmospheric quote for Uniques/Sets).
   - Add a helper `ItemGenerator.make_starter_weapon(class_id: String) -> Dictionary` using each class's `starter_weapon`.
2. **Item Sets (`game/src/loot/set_bonuses.gd` + `game/data/items.json`):**
   - Define **3 iconic 3-piece Strata Gear Sets** in `items.json` (`"sets": [...]` and `"set_id"` on matching set uniques/items, or rollable set rarity/entries):
     - **Verdigris Dredger's Rig** (`verdigris_diving_helm` + `dredger_harness` + `dredger_greaves`) — 2pc: +18% Max Health & -10% dmg taken; 3pc: +35% Quake dmg & +8 HP on hit.
     - **Archivist's Survey Regalia** (`surveyor_tricorne` + `archivist_mantle` + `crystal_gauntlets`) — 2pc: +30% Energy Regen & -12% cooldowns; 3pc: +38% Harmonic dmg & +10 Energy on kill.
     - **Ossuary Stalker's Kit** (`ossuary_crown` + `stalker_carapace` + `shaft_runners`) — 2pc: +12% Crit Chance & +14% Move Speed; 3pc: +50% Crit Damage & +30% Precision dmg.
   - Implement `class_name SetBonuses` (`compute_active(equipped: Dictionary) -> Array[Dictionary]` and `get_modifiers(equipped: Dictionary) -> Array[Dictionary]`) so `GameState` can pull set modifiers cleanly in 2 lines during integration, and `ItemText` / `GearPage` display active `(2/3)` / `(3/3)` set bonus lines in emerald-gold!
3. **12+ New Unique Relics (`game/data/items.json`):**
   - Add memorable, build-warping Uniques spanning **all 25 gear bases** (including `fissure_glaive`, `runed_waraxe`, `verdigris_diving_helm`, `ossuary_crown`, `surveyor_tricorne`, `archivist_mantle`, `dredger_harness`, `stalker_carapace`, `crystal_gauntlets`, `dredger_greaves`) across `min_level` 1 to 14!
4. **Expanded Affixes & Enchantments (`game/data/affixes.json`, `game/data/enchantments.json`):**
   - Extend affix tiers cleanly through `ilvl 16` (supporting Stratum II — Copper Root, Floors 5–8!) and add deeper stat varieties (skill-tag damage, energy/health on hit & kill, cooldown reduction, crit damage, armor/damage-reduction, light radius, move speed).
   - Expand `enchantments.json` to **12+ distinct Lithic Glyphs** (including deep Copper Root / Voltaic / Siphoning glyphs) and ensure `enchant_page.gd` scrolls cleanly on mobile.

### C. Act I–III Campaign Expansion, Specialists & Side Ruin (`delve_crew.json`, `camp_rumors.json`)
1. Expand **`game/data/delve_crew.json`**:
   - Keep existing Act I (*The Dry Aqueducts*) intact and add full **Act II (*The Sinking Shelf — Stratum II: Copper Root, Floors 5–8*)** and **Act III (*The First Builders' Seal*)** campaign leads!
   - Add **3 new discoverable Guild Specialists** (each summoned by a new Floor 1–5 ruin secret, with 2–3 tailored tasks and great rewards):
     - e.g. **Tallow (Lithic Metallurgist)** — tasks around Salvaging/Crucible/Dredgers
     - **Vesper (Cartographer)** — tasks around exploring deep floors & Collapsed Cistern
     - **Haldor (Hydrologist)** — tasks around aqueduct sluices & Copper Root valves
   - Ensure `DelveTracker.ENEMY_KINDS` and `_validate()` accept both existing kinds AND new enemies (`dredger`, `acolyte`, `colossus`, `arbalest`) cleanly!
   - Make `collapsed_cistern` a rich 2-floor side ruin with its own secrets, tasks, and guaranteed Relic/Rare payout.
2. Expand **`game/data/camp_rumors.json`**:
   - Add act-aware and zone-aware dialogue lines for Archivist Orin, Sera, Bram, and Maren (clean JSON structured for future `rho` LLM prompt injection).

### D. Bestiary & Lore Codex (`lore_codex.json`, `codex_tracker.gd`, `codex_page.gd`)
1. **`game/data/lore_codex.json` (NEW)**:
   - **Bestiary section**: entries for all 8 monsters (`husk`, `stalker`, `spitter`, `dredger`, `acolyte`, `colossus`, `arbalest`, `guardian`) with anatomical field notes, strata habitat, and tactical weaknesses/resistances!
   - **Strata Lore section**: 12+ geological & Archivist Guild field journals covering the Dry Aqueducts, Subsidence, Copper Root sluices, and the First Builders — unlocking automatically as the player discovers ruins, finds secrets, kills enemy types, or descends floors.
2. **`game/src/core/codex_tracker.gd` (NEW — `class_name CodexTracker`)**:
   - Pure `RefCounted` tracker (same clean architecture as `DelveTracker`!) with `record_kill(kind)`, `unlock_lore(entry_id)`, `get_kill_count(kind)`, `to_dict()`, `from_dict()`.
3. **`game/src/ui/codex_page.gd` (NEW — `class_name CodexPage`)**:
   - Crisp mobile-friendly 2-column touch UI (matching `UiKit` dark-fantasy theme) with **BESTIARY** and **LORE** sub-toggles, kill counts, weakness badges, and readable field notes.

### E. Automated Headless Logic Test Suite (`tools/tests/run_logic_tests.gd`)
Write a standalone headless Godot test runner (`godot --headless --path game -s ../tools/tests/run_logic_tests.gd`) that verifies with exit code `0`:
1. Every JSON data file loads cleanly via `DataLoader` with zero schema errors or broken cross-references (`class -> primary_skill/starting_skills/starter_weapon`, `unique -> base_id`, `set -> base_ids`, `delve_crew -> secrets/objects/crew/acts`, `lore_codex` IDs).
2. `ItemGenerator.roll()` succeeds across `ilvl 1..16` and all rarities (`normal`, `magic`, `rare`, `unique`), always producing a non-empty `name`, valid `slot`, and deterministic `visual_seed`.
3. `SetBonuses` activates 2-piece and 3-piece bonuses accurately.
4. `ItemCombiner` Ascend / Fuse / Transmute recipes succeed and conserve bag/currency invariants.
5. `DelveTracker` and `CodexTracker` serialize & deserialize cleanly via `to_dict()` / `from_dict()`.

---

## 3. Handoff & Verification Checklist Before Finishing
1. Run `godot --headless --path game -s ../tools/tests/run_logic_tests.gd` and verify **100% pass with 0 errors**.
2. Run `godot --headless --path game --quit` to verify zero GDScript parse errors across the project.
3. Document any tiny wiring hooks needed in Antigravity-owned files (`game_state.gd`, `character_modal.gd`, `main_3d.gd`) in `docs/INTEGRATION_NOTES.md` (exact 3–10 line snippets).
4. Commit cleanly on `overnight/claude-systems-content` so we can review and merge both PRs smoothly in the morning!

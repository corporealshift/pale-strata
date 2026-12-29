# Claude Overnight Brief — Boss Mechanics, Audio, Floors 9–15 Balance & Phone QoL

> **Repo:** `/home/kyle/Projects/pale-strata` (work on a new branch off `main`, e.g. `feat/overnight-bosses-and-polish`, in `/home/kyle/Projects/pale-strata-claude`).
> **Scope:** Pure GDScript, JSON data, UI, procedural WAV audio synthesis (`tools/audio_gen/generate_sfx.py`), and headless tests. **Do NOT touch Blender scripts, `.glb` models, or textures** — we will do any 3D/biome art & Vulkan visual QA after merging.
> **Explicitly out of scope tonight:** Do NOT build any `rho` scenario loader/overlay system (holding off on `rho` for now).

---

## Baseline State on `main` (Commit `8144a68`)

Act I now includes:
- **6 Act I Dungeons** (`game/data/delve_crew.json` & `game/data/pale_shelf.json`):
  - **3 Main Story Dungeons** (10–15 random floors per run seed, split into 3 Boss Tiers of 3–5 floors each, with tier-gated quest waves): `chalk_foundations`, `sluice_vaults`, `sunken_spillway`.
  - **3 High-Reward Side Dungeons** (boosted loot rarity & Unique chance, guaranteed Named Unique + 1 Bonus Feat Point quests): `collapsed_cistern` (2 floors), `singing_ossuary` (3–5 floors), `kiln_shaft` (3–5 floors).
- **Boss-Only Fast-Travel Anchors** (`StratumGenerator.has_anchor_floor`) tracked **per ruin** (`GameState.attuned_floors_by_ruin`) with a Ruin Switcher bar in `AnchorPanel`.
- **4 New 3D Monsters** (`skitterer`, `wraith`, `cantor`, `hound`) driven by gradual depth ecology (`DungeonEcology`).
- **4 New Unique Sculpted 3D Boss Models** (`arch_calcinator.glb`, `drowned_regulator.glb`, `choir_sovereign.glb`, `slag_colossus.glb`) wired into `game/data/encounters.json` and `game/src/entities/enemy_guardian_3d.gd`.
- **84 Lithic Skill Runes** (`game/data/skill_runes.json`, 3 per skill unlocking at Ranks 2/3/5) + **123-feat visual tree**.
- **Tests:** `4,761 passed, 0 failed` in `tools/tests/run_logic_tests.gd -- --require-wiring`, and `SMOKE_DONE errors=0` in `--smoke-floors`.

---

## Mandatory Guardrails

1. **Headless verification before every milestone commit:**
   - Whenever you add any new `.gd` file (with `class_name`) or new `.wav` file, run `godot --headless --path game --import` first so `.uid` and `.import` files are generated, and **commit the `.uid` and `.import` files alongside the new files**.
   - Run `godot --headless --path game -s ../tools/tests/run_logic_tests.gd -- --require-wiring` — must finish with `0 failed` and zero unexpected engine errors.
   - Run `godot --headless --path game -- --smoke-floors` — must finish with `SMOKE_DONE errors=0`.
2. **Preserve existing tests & save compatibility:**
   - Keep `DelveTracker._deepest_built_floor` override behavior intact (4 / 8 cap in `_test_campaign()`), and keep `collapsed_cistern` at 2 floors.
   - Any new save fields must default cleanly when loading older saves.
3. **Never hide `_hud` in `--visual-inspect`** and never touch `docs/models_raw/`.
4. **Keep commits clean and atomic** (one logical commit per track).

---

## Track 1: Signature Arena Mechanics for the 4 New Bosses + Floors 9–15 Balance

Right now all 12 bosses in `game/data/encounters.json` share the same 6 base attacks (`cleave`, `slam`, `volley`, `sweep`, `cone`, `nova`, `ring`) in `game/src/entities/enemy_guardian_3d.gd`. Let's make our 4 unique sculpted bosses *play* as distinctly as they look!

### 1A. Four Data-Driven Signature Boss Mechanics (`encounters.json` + `enemy_guardian_3d.gd`)
Add clean, data-driven attack entries to `ATTACKS` in `enemy_guardian_3d.gd` (validated by `DataLoader` / tests) and wire them into the flagship bosses in `encounters.json`:

1. **`sluice_surge`** (*The Drowned Regulator* / *Sluice-Breaker* / *Collapsed Cistern Warden*):
   - Telegraphs a wide directional torrent lane (`width ~3.6m`, `length ~11m`) along `_attack_dir`, then fires a fast pressurized aqua wave + bolt barrage that deals damage **and pushes the player back** cleanly (clamped to floor bounds via `floor_map.clamp_to_floor`).
2. **`choir_totems`** (*The Choir Sovereign* / *Spillway Cantor*):
   - Summons **2 (Phase 2) or 3 (Phase 3)** stationary destructible crystal totems (`ChoirTotem3D` or lightweight `CharacterBody3D` node on enemy layer 4 so player attacks/skills hit and break them!) positioned around the boss hall.
   - While at least 1 totem stands, the boss gains a glowing lavender harmonic ward (`-45%` damage taken) and visibly pulses a beam/ring; shattering a totem drops a burst of Energy (`+15 EN`) and breaks the ward when all totems fall. Max 3 active totems at once; clean them up automatically when the boss resets or dies.
3. **`slag_fissures`** (*The Slag Colossus* / *Kiln-Forged Warden*):
   - Slams the floor and spawns **3–4 persistent glowing molten slag pools** (`radius ~2.2m`, lasting `6.5s`, with clear orange-red telegraph fill for `0.9s` before igniting) around the player's recent position and arena lanes. Standing inside a live pool ticks fire/physical damage every `0.5s` (forgiving grace tick so dodging feels fair). Clean up pools on boss reset/death.
4. **`calcify_pulse`** (*The Arch-Calcinator* / *The Pale Conduit*):
   - Two-stage crystalline shockwave: an inner blast (`0..4.5m`) followed `0.85s` later by an outer ring (`4.5..9.5m`) — rewarding players who dodge *out*, then step *back in* for a punish window!

### 1B. Floors 9–15 Combat, XP & Item-Level Pacing Audit
- Audit `game/data/strata.json` (`enemy_hp_per_floor`, `enemy_damage_per_floor`, `item_level_per_floor`) and `game/src/world/floor_population.gd` / `game/src/loot/item_generator.gd` across **Floors 1 through 15**.
- Ensure:
  - Floors 1–4 keep their current punchy early difficulty (do not soften Floors 1–4).
  - Floors 9–15 scale smoothly without HP becoming a 3-minute damage sponge OR damage 1-shotting a properly geared Lv.10–16 character.
  - Item levels and affix tiers scale cleanly up to Floor 15 (`MAX_ITEM_LEVEL` in `run_logic_tests.gd` is `16` — ensure Floor 15 drops stay cleanly within valid affix/base scaling bounds!).
- Add a headless balance sanity test in `tools/tests/run_logic_tests.gd` simulating expected player DPS/EHP vs enemy HP/damage across Floors 1, 4, 8, 12, and 15 for all 3 classes (`delver`, `surveyor`, `resonant`).

---

## Track 2: Procedural Audio for the 4 New Monsters & 3 New Dungeon Biomes

Extend `tools/audio_gen/generate_sfx.py` and `game/src/audio/audio_manager.gd`:

1. **New Monster SFX** (generated cleanly as compact mono 16-bit `.wav` files in `game/assets/audio/`, run `--import` and commit `.wav` + `.wav.import`):
   - `skitterer_scurry.wav` & `skitterer_burst.wav` — crisp chitinous click + gritty chalk-dust pop on death.
   - `wraith_drain.wav` — eerie watery harmonic siphon sweep when Cistern Wraith drains Energy.
   - `cantor_chime.wav` — resonant liturgical bell + lavender chord when Choir Cantor casts *Choir Ward*.
   - `hound_lunge.wav` — low metallic bronze growl + furnace hiss on Kiln Hound lunge telegraph/charge.
   - Wire these into `enemy_skitterer_3d.gd`, `enemy_wraith_3d.gd`, `enemy_cantor_3d.gd`, and `enemy_kiln_hound_3d.gd` (replacing generic fallbacks).
2. **Biome-Specific Dungeon Ambience** (`audio_manager.gd`):
   - Generate 3 atmospheric loopable `.wav` beds:
     - `ambience_sluice.wav` — cavernous dripping water & distant aqueduct rush (`sluice_vaults`, `collapsed_cistern`, `sunken_spillway`).
     - `ambience_ossuary.wav` — hollow cathedral stone air with subtle distant harmonic hum (`singing_ossuary`).
     - `ambience_kiln.wav` — warm underground stone rumble & soft furnace ember crackle (`kiln_shaft`).
   - Update `AudioManager.set_environment(floor_number)` (or add optional `biome_id` parameter with default `""`, reading `GameState.delve.current_ruin_id` cleanly) so entering each dungeon swaps cleanly to its biome soundscape!
   - Add existence checks for all new `.wav` files in `_run_smoke_floors()` / `run_logic_tests.gd`.

---

## Track 3: Phone Playtest QoL Upgrades

Make playing on a phone touchscreen feel crisp, fast, and informative:

1. **Gear Comparison Deltas & Bulk Quick-Salvage (`character_modal.gd` & `item_text.gd`)**:
   - When inspecting any unequipped item in the **Gear** tab, show a compact **vs. Equipped** comparison strip right below its stats (e.g., `DMG +14`, `HP -18`, `CRIT +4%` in crisp green/red colors via a pure helper in `ItemText` that can be unit-tested!).
   - In safe hubs (Town & Camp), add a clean **Salvage All Normal** button (and **Salvage Normal + Magic** when Magic items exist in bag), showing total Shard preview before/on tap. Never salvage equipped items, Stash items, or Rare/Unique items!
2. **Full-Screen Pale Shelf Atlas & Dungeon Map Modal (`minimap.gd`, `hud.gd`, new `world_map_modal.gd`)**:
   - Make tapping the top-right minimap open a clean, paused **Full-Screen Map Modal** (`WorldMapModal`) with a CLOSE button (and Android Back / Escape support):
     - **In the Overworld (`floor == -1`):** Renders all 25 Pale Shelf valleys (explored vs fogged), footpaths, Waystones, Landmarks, player marker, and **all 6 Act I Ruin Portals** labeled with name + status (`Unscouted`, `Scouted`, `Cleared`) + floor range!
     - **In a Dungeon (`floor >= 1`):** Renders a large, readable full-floor room graph showing discovered rooms, bridges, Boss/Descent room, Survey/Boss Anchor (when present), Shrines, Chests, and current Floor / Next Boss Floor header.
3. **Bestiary Vulnerabilities & Skill Rune HUD Pips**:
   - In `codex_modal.gd` (or wherever the Bestiary tab is built), display each studied monster's **Damage Affinities** from `DamageAffinities.ENEMY_MULT` (e.g., `Weak: QUAKE 1.45× · Resist: PRECISION 0.65×`) so players can inspect enemy weaknesses in-game!
   - In `hud.gd`, show a crisp colored corner pip/dot (tinted to the equipped rune's `color_hex`) + subtle rune short-tag on active skill buttons when a Lithic Skill Rune is slotted, so your build visibly reflects on the touch controls.

---

## Track 4: Expanded Act I–III Content, Town Quests & Two New Unique Sets

1. **New Side-Ruin Unique Armor Sets & Endgame Uniques (`game/data/items.json`)**:
   - Add **2 new 3-piece Unique Armor Sets** (verified against `DataLoader._validate_sets` & `run_logic_tests.gd`):
     - **`choir_vestments`** (*Vestments of the Singing Choir* — helm/chest/gloves or boots/amulets matching existing valid base IDs, 2pc + 3pc Harmonic/Energy/Cooldown bonuses themed around *The Singing Ossuary*).
     - **`kiln_plate`** (*Kiln-Forged Foundry Plate* — 3 pieces themed around *The Kiln Shaft*, 2pc + 3pc Quake/Armor/Burn-thorns/Might bonuses).
   - Add **4 standalone Named Uniques** with `min_level` 9–14 so Floors 9–15 drops have fresh chase relics for Delver, Surveyor, and Resonant.
2. **Richer World Continuity (`camp_rumors.json`, `town_quests.json`, `lore_codex.json`)**:
   - Add 3 new **Chalkhead Town Quests** pointing players toward the new Act I dungeons (*The Sluice Vaults*, *The Singing Ossuary*, *The Kiln Shaft*) with gold/shard/rare rewards.
   - Add **4 new Codex Lore Journals** unlocked by entering/clearing *The Sluice Vaults*, *The Sunken Spillway*, *The Singing Ossuary*, and *The Kiln Shaft* (ensure existing `_test_codex()` stays 100% passing — check lines 647–686 of `run_logic_tests.gd`!).
   - Add fresh town/camp rumor lines reacting to the Sluice Vaults, Singing Ossuary, and Kiln Shaft.

---

## Deliverable Checklist

Before wrapping up:
1. Run `godot --headless --path game --import` so all new `.gd.uid` and `.wav.import` files exist and are committed.
2. Run `godot --headless --path game -s ../tools/tests/run_logic_tests.gd -- --require-wiring` → **0 failed**.
3. Run `godot --headless --path game -- --smoke-floors` → **`SMOKE_DONE errors=0`**.
4. Leave a concise summary at the end of your final response listing:
   - Branch name & commit list
   - Exact test count (`passed, 0 failed`)
   - Any new files or UI modals we should inspect in live Vulkan before deploying the next APK.

# Claude Overnight Brief — Campaign Depth, Specialist Services & Elite Encounters

**Target branch:** Create a new branch off `main`: `git checkout -b feat/campaign-depth-and-elites main`  
**Scope:** Pure GDScript gameplay systems, JSON content/narrative, UI extensions, and automated tests. **Do NOT modify `.glb` 3D models, textures, or Blender scripts.**

---

## Current Baseline on `main` (Just Shipped)
- **Hidden Floor 1 Secrets & Survey Tutorial** (`ruin_secret_3d.gd`, `minimap.gd`, `main_3d.gd`): Floor 1 relics tuck into deep corners behind smashable crates, stay hidden on the minimap until spotted within `5.2m`, and trigger guided tutorial briefings on Floor 1 entry & first secret discovery. Completing the Floor 1 Survey transitions the player directly to Delve Camp (`floor 0`).
- **Overhead 3D NPC Chat Bubbles & `!`/`?` Quest Markers** (`town_npc_3d.gd`, `town_builder.gd`, `camp_builder.gd`): All NPCs support `say(text, duration, accent)`, rate-limited proximity `set_ambient_lines(...)`, and `set_quest_marker("offer" | "active" | "turnin" | "")`.
- **Story Quest Dialogue Modal & Physically Spawned Camp Crew** (`npc_dialogue_modal.gd`, `delve_tracker.gd`, `camp_builder.gd`): All deployed Archivist Guild crew & unlocked specialists physically spawn at Camp with `CampStation3D` stations (`crew_<member_id>`), explicit quest acceptance (`accept_task` / `is_task_accepted`), and full narrative quest cards.
- **Test Baseline:** `1587 passed, 0 failed` in `tools/tests/run_logic_tests.gd -- --require-wiring`, and `SMOKE_DONE errors=0` in `--smoke-floors`.

---

## Workstream 1 — Unique Camp Specialist Services (Make Every Recruited Specialist Matter)

Right now recruiting specialists via Floor 1 secrets spawns them at Camp with quests, but most don't offer unique mechanics. Wire each deployed specialist into `NpcDialogueModal` (either inline service cards inside their dialogue modal or a dedicated clean tab/panel launched from their footer button) so every single Floor 1 secret visibly powers up your delves:

1. **Tallow (Lithic Metallurgist) — Gear Tempering (`+1` to `+3`)**
   - Spend Gold + Strata Shards to temper any equipped weapon or armor piece up to `+3` (stored on the item dict as `"temper_level": 1..3`, preserved across saves & Crucible/Equip).
   - Each temper rank boosts the item's core base stat (e.g., `+10%` weapon damage or `+12%` armor / max HP per rank) and displays clearly in item tooltips & Gear list (`+1`, `+2`, `+3`).
2. **Old Wen (Bone-Reader) — Affix Reforging**
   - Spend Gold + Strata Shards to reroll one random non-implicit affix on a Magic/Rare/Unique item (respecting valid affix pools in `affixes.json`, never duplicating an existing affix key on the item).
   - Display a clear before/after result message in the UI.
3. **Vesper (Cartographer) — Next-Floor Survey Charts**
   - Buy a **Survey Chart** (Gold) before descending; stored on `GameState` as `pending_survey_chart: bool` (persisted cleanly in saves).
   - When entering the next dungeon floor (`floor_number >= 2` or scouted Floor 1), consuming the chart reveals all rooms, shrines, and chests on `DungeonMinimap` immediately (never spoils unspotted Floor 1 secrets while un-scouted!) and pops a crisp toast.
4. **Corwin Ashlar (Master Mason) & Haldor (Hydrologist) — Pre-Delve Camp Blessings**
   - Buy one active **Camp Blessing** at a time (persists until you return to Camp/Town or die, shown in `_buff_strip` on the HUD):
     - **Corwin's Masonry Ward:** `+18% Armor` & `+15% Max HP` for the delve.
     - **Haldor's Spring Rations:** `+25% Energy Regen` & `+12% Move Speed` for the delve.
5. **Ibbet Marl (Tonic Brewer) — Field Still & Flask Bonus**
   - While Ibbet is deployed at Camp, grant a passive **`+1 Max Health Flask`** charge (or allow buying discounted tonic bundles & a temporary **Field Distillation** tonic duration boost `+25%`).

**Files to touch:** `game/src/core/game_state.gd`, `game/src/core/save_manager.gd`, `game/src/loot/` (item temper & affix reforge helpers), `game/src/ui/npc_dialogue_modal.gd`, `game/src/ui/minimap.gd`, `game/src/world/main_3d.gd`.

---

## Workstream 2 — Chalkhead Town Story Quests, Act Transitions & Living Chatter

Make Chalkhead Town and the three-act campaign feel truly alive from Act I through Act III:

1. **Data-Driven Town Side Quests (`game/data/town_quests.json` or section in `delve_crew.json`)**
   - Add 5–7 handcrafted story quests offered directly by **Chalkhead Town NPCs** (with `!` / `?` overhead markers and full narrative briefs in `NpcDialogueModal`):
     - **Archivist Orin:** *"Echoes in the Dry Channel"* (Overworld / Collapsed Cistern scouting & lore)
     - **Sera (Smithy):** *"Clean Ore from the Ridge"* (hunt Overworld enemies or salvage gear for quality shards)
     - **Quartermaster Bram (Market Hall):** *"Roadside Scavengers"* (clear hostile Stalkers/Husks on the Pale Shelf Overworld road)
     - **Mira (Apothecary):** *"Chalk-Root & Cistern Moss"* (delve into Collapsed Cistern or Floor 2 to gather samples / fell enemies)
     - **Innkeeper (The Sunken Flask):** *"Quiet the Cellar Tremors"* (defeat enemies on Floor 1–2 or clear the Floor 4 Guardian so the town stops shaking)
   - Track acceptance, progress, and turn-in cleanly in `DelveTracker` (or a dedicated `TownQuestTracker` owned by `GameState` & serialized in `SaveManager`), and refresh Town NPC `!`/`?` markers dynamically.
2. **Act Transition Story Briefings (`Act I → Act II → Act III`)**
   - When the player completes the final lead of Act I (*The Dry Aqueducts*) and enters Act II (*The Subsidence*), or Act II → Act III, trigger a dramatic, one-time `NpcDialogueModal.open_tutorial_briefing(...)` story card summarizing what just changed in the world (using `closing` + next act `summary` from `delve_crew.json`) — persisted via `seen_tutorials` so it never replays.
3. **Act-Reactive Ambient Chat Bubbles**
   - Pull act-aware & zone-aware lines from `game/data/camp_rumors.json` (and expand `camp_rumors.json` with fresh Act I / II / III lines for villagers, Innkeeper, Mira, and unlocked specialists) when `TownBuilder` / `CampBuilder` set ambient lines so townsfolk react as Chalkhead's foundations begin to settle!

**Files to touch:** `game/data/camp_rumors.json`, `game/data/delve_crew.json` (or `game/data/town_quests.json`), `game/src/core/delve_tracker.gd`, `game/src/core/data_loader.gd`, `game/src/world/town_builder.gd`, `game/src/world/camp_builder.gd`, `game/src/world/main_3d.gd`.

---

## Workstream 3 — Elite Enemy Modifiers & Distinct Boss Encounters

Make combat on Floor 2+ and boss chambers genuinely memorable and tactically varied:

1. **Diablo-Style Elite / Champion Modifiers (Floor 2+)**
   - In `FloorPopulation.populate(...)`, promote 1–2 enemies per floor (from Floor 2+, scaling slightly deeper) into named **Elites** with 1 modifier (2 on Floor 5+):
     - **Frenzied:** `+25% move & attack speed`, crimson-amber rim tint.
     - **Calcified:** `+45% HP`, stagger resistant, pale limestone sheen.
     - **Harmonic-Ward:** periodic crystal shield / high resistance to non-Harmonic strikes until cracked, cyan glow.
     - **Leeching:** heals a small fraction of damage dealt on hit, sickly emerald-violet tint.
     - **Earthshaker:** periodic telegraphed ground shockwave slam, warm amber-gold tint.
   - Give Elites a `1.18x` scale boost, a crisp overhead 3D nameplate (`Label3D` showing `"Frenzied Calcified Husk"` in gold/cyan), `+100% XP`, extra Gold, and a **guaranteed Magic+ (or Rare on Floor 4+) loot drop** on death!
   - Keep `DelveTracker.kind_of(enemy)` working seamlessly so Elite kills still count toward kill quests and Codex bestiary!
2. **Distinct Boss Encounters (`enemy_guardian_3d.gd`)**
   - Differentiate the three major bosses by `ruin_id` & `floor_number` (passing a `boss_variant` or reading `GameState.delve.current_ruin_id` + `floor_number` on spawn):
     - **Collapsed Cistern Warden (Cistern Floor 2):** Faster, smaller (`0.88x`), aqua-verdigris tint, fires sweeping hydro/quartz volleys and summons 2 Stalkers at 50% HP.
     - **Stratum Guardian (Chalk Foundations Floor 4):** The classic heavy chalk-crystal warden with seismic shockwave rings and resonance-vulnerable core phase at 50% HP.
     - **Copper Root Sovereign (Chalk Foundations Floor 8):** Massive (`1.18x`), copper-emerald glow, alternates sweeping copper-lightning cones + radial crystal nova + summons Acolyte/Dredger reinforcement wave at 60% and 30% HP!
   - Update `_hud.show_boss(boss_name, ratio)` to show each boss's true title & subtitle.

**Files to touch:** `game/src/world/floor_population.gd`, `game/src/entities/enemy_*_3d.gd` (or a clean shared helper class `game/src/combat/elite_modifiers.gd`), `game/src/entities/enemy_guardian_3d.gd`, `game/src/world/ground_loot.gd`, `game/src/world/main_3d.gd`.

---

## Workstream 4 — Cursed Chests & Floor Strata Anomalies

1. **Cursed Chests (`treasure_chest_3d.gd`, `stratum_generator.gd`, `main_3d.gd`)**
   - Give ~25% of chests on Floor 2+ a `cursed: bool = true` variant (distinct violet-amber aura & label `"Cursed Reliquary · Ambush"`).
   - Activating a Cursed Chest locks it with a violet pulse, spawns a tight ambush wave of 3–4 floor-appropriate enemies right in the room, and pops a HUD notice (`"Ambush! Defeat the guardians to unseal the Cursed Reliquary!"`).
   - Once all ambush enemies fall, the chest dramatically unseals with a chime and bursts open with **guaranteed Rare+ gear + bonus Strata Shards & Gold**!
2. **Floor Strata Anomalies (Floor 2+)**
   - Seeded deterministically from `(run_seed, ruin_id, floor_number)` so reloads match, ~40% of floors from Floor 2+ roll one atmospheric **Strata Anomaly** announced on arrival and shown subtly in the HUD/toast:
     - **Rich Quartz Veins:** `+50% Gold & Shard drops` on this floor.
     - **Resonant Tremors:** `+20% Skill Damage & +15% Energy Regen` for the player, `+15% enemy speed`.
     - **Dense Calcification:** More breakable crates & extra Elite chance, `+25% XP`.
     - **Thin Strata:** `-15% Skill Energy Costs` on this floor.

---

## Workstream 5 — Expanded Active Skill Roster (9+ New Mechanically Distinct Skills)

Currently `game/data/skills.json` has 19 skills (~6 per class). Expand every class with **3 new, distinct active skills** (9 total, wired into `skills.json`, `player_3d.gd`, `combat_vfx_3d.gd`, and unlockable via floor Skill Tablets / level progression / Camp quests):

- **Delver (3 new skills):**
  1. **`battering_charge`** (*Breach Charge* — Quake/Melee gap-closer): Dash forward along aim direction, slamming through enemies, knocking back & heavy-staggering everything in the path, smashing breakables along the way.
  2. **`shatterbrand`** (*Shatterbrand* — Melee/Quake execution): Heavy overhead strike that deals bonus damage (`+45%`) against staggered or `<50% HP` foes and applies an Armor-Sunder debuff (`+20%` damage taken for 5s).
  3. **`aftershock_totem`** (*Seismic Pillar* — Quake/Zone): Plant a pulsing stone spike at target location that emits 3 rhythmic ground shockwaves over 4.5s, staggering nearby enemies.
- **Resonant (3 new skills):**
  1. **`chain_resonance`** (*Chain Resonance* — Harmonic/Chain): Fires a singing crystal arc that jumps to up to 3 additional nearby enemies (`-15%` damage per bounce), refunding energy per unique target struck.
  2. **`void_cadence`** (*Lithic Pull* — Harmonic/Control): Creates a resonant implosion at aimed location that pulls nearby enemies inward, applies Slow, and detonates after 0.6s.
  3. **`monolith_beacon`** (*Tuning Spire* — Harmonic/Summon): Conjures a glowing harmonic crystal obelisk for 6s that periodically zaps the nearest enemy with quartz bolts and grants `+20%` energy regen while you stand near it.
- **Surveyor (3 new skills):**
  1. **`shale_mine`** (*Shale Charge* — Precision/Trap): Toss an unstable blasting charge onto the floor; arms in 0.4s and explodes in a high-crit shrapnel blast when an enemy steps close (or after 3s).
  2. **`grapple_vault`** (*Hook Vault* — Precision/Mobility): Fire a barbed line toward aim; deals crisp puncture damage and vaults backward (or dashes past if close), leaving enemies briefly slowed.
  3. **`piercing_barrage`** (*Serrated Fan* — Precision/Burst): Fires 5 rapid piercing bolts in a tight cone/burst with elevated crit chance and bleed-like DoT ticks over 3s.

Also ensure:
- Every new skill has crisp `CombatVFX3D` visuals (reusing/composing arcs, bolts, shockwave rings, ground decals, floating crystal spires), proper `class_energy_cost` scaling, damage affinity tags, and unlock paths (drop via Skill Tablets on Floors 1–5 + automatic unlock milestones on level-up so players reliably see them!).
- Update `DataLoader` / `run_logic_tests.gd` validation so all new skills are covered cleanly.

---

## Workstream 6 — Visual Branching Feat Tree, Build-Defining Keystones & Respec

Turn the flat perk list in `game/data/perks.json` + `game/src/ui/character_modal.gd` into a **real, readable branching Feat Tree** tailored to each class!

1. **Structured 3-Branch × 4-Tier Tree per Class (`game/data/perks.json`)**
   - Add explicit tree metadata fields to every perk (keeping 100% backward compatibility with all existing perk IDs & `requires_perks`!):
     - `"branch"`: e.g., for Delver: `"breaker"` (Quake/Offense), `"bulwark"` (Guard/Defense), `"excavator"` (Utility/Stagger); for Resonant: `"cascade"` (Harmonic/AoE), `"conduit"` (Energy/Sustain), `"aegis"` (Ward/Control); for Surveyor: `"marksman"` (Crit/Bolts), `"trapper"` (Snares/Mines), `"strider"` (Mobility/Tonics).
     - `"tier"`: `1` (Root), `2` (Mid-branch, requires Tier 1 parent), `3` (Specialization, requires Tier 2 parent), `4` (Build-Defining **Keystone** Capstone!).
     - `"keystone": true` on Tier 4 capstones, with optional `"exclusive_group"` (or high prerequisite depth so picking a branch feels genuinely strategic!).
   - Expand each class from ~12 perks to **16–18 feats** (including **3 distinct Tier 4 Keystones per class**, e.g.:
     - Delver Keystones: *Tectonic Juggernaut* (Quake hits grant stacking Fortify + huge slam AoE), *Living Bastion* (Guard reflects massive damage + thorns shockwave), *Breaker's Momentum* (kills reset Charge/Slam cooldowns & restore HP/Energy).
     - Resonant Keystones: *Harmonic Singularity* (casting at >75% Energy triggers a free double-pulse nova), *Endless Choir* (crit Harmonic hits chain + refund 35% energy), *Crystalline Sanctuary* (Ward absorbs extra hit & explodes in frost/quartz shards).
     - Surveyor Keystones: *Deadeye Cascade* (crits fire a free follow-up barbed bolt + reduce cooldowns), *Sap-Master* (mines/snares arm instantly, hold +1 charge & shred armor), *Phantom Stride* (dashing grants 100% crit on next shot + brief untargetable window).
   - Wire any new Keystone modifier keys cleanly in `DataLoader` (`VALID_MODIFIERS`), `GameState`, and `Player3D`!
2. **Interactive Visual Feat Tree UI (`game/src/ui/feat_tree_page.gd` + `character_modal.gd`)**
   - Replace the flat perk list with a dedicated **`FEATS`** tab (or visual tree panel inside `CharacterModal`) that draws:
     - **3 named branch columns** with colored branch headers (e.g., *Breaker* · *Bulwark* · *Excavator*),
     - **4 tier rows** (Tier I → Tier II → Tier III → Keystone),
     - **Drawn connector lines** (`_draw()` on a background `Control` linking parent `requires_perks` nodes to child nodes — glowing gold when unlocked, crisp slate when available, dim when locked!),
     - **Touch-friendly feat nodes** showing icon/badge, short name, rank pips (`2/3`), lock/available/maxed border styling, plus a **sticky bottom/side Inspector card** showing the selected feat's full description, prerequisites, current vs. next-rank stats, and a big **`UNLOCK / RANK UP`** button!
3. **Camp Feat Respec**
   - Allow players to **Respec Feats** at Archivist Orin (in Town or Camp) for a modest Gold fee (e.g., `50g + 25g × level`), refunding all spent perk points cleanly so players can freely experiment with branches & keystones!

---

## Strict Invariants & Testing Requirements

1. **Backward-Compatible Saves:** Old saves without `temper_level`, `town_quests`, `camp_blessing`, `pending_survey_chart`, or new perk/skill IDs MUST load cleanly with zero errors.
2. **All Existing Tests Must Stay 100% Green:** Do not break any of the existing `1587` checks in `tools/tests/run_logic_tests.gd` (note: keep all existing perk IDs and existing skill IDs valid!).
3. **Add Comprehensive New Unit Tests:** Extend `tools/tests/run_logic_tests.gd` with dedicated test blocks for:
   - Specialist services (tempering caps/costs/stat scaling, affix reforging validity, Survey Chart consumption, Camp Blessings),
   - Town quests & Act transitions (accept/progress/claim/save round-trip),
   - Elite modifier application & drop guarantees + Boss variant selection,
   - Cursed chest state machine & deterministic Floor Anomaly rolling,
   - All 9 new skills (cooldowns, energy costs, tags, unlockable & castable),
   - Feat Tree integrity (every perk has valid `branch`, `tier`, valid `requires_perks` acyclic graph, Keystone mechanics & Feat Respec gold deduction + full point refund).
4. **Godot `.uid` & Class Cache Hygiene:** Whenever you add a new `.gd` file with `class_name`, run `godot --headless --path game --import` so Godot updates `.godot/global_script_class_cache.cfg` and generates its `.uid` file, and commit the `.uid` file alongside the script.
5. **Never stage `docs/models_raw/` or temporary files.**
6. **Mandatory Final Verification Before Finishing:**
   ```bash
   godot --headless --path game --import
   godot --headless --path game -s ../tools/tests/run_logic_tests.gd -- --require-wiring
   godot --headless --path game -- --smoke-floors
   ```
   Both must exit `0` with `0 failed` and `SMOKE_DONE errors=0`.

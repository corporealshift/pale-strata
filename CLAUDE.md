# CLAUDE.md — Pale Strata Project Guide

Welcome to **Pale Strata**, a personal Android isometric ARPG built with **Godot 4.7 + GDScript**.
Read `DESIGN.md` for full game design pillars and `PLAN.md` for the current milestone status and roadmap.

---

## Core Design Invariants (Do Not Drift)

1. **Gameplay DNA:** *Diablo 2* build craft, open-ish wilderness exploration, and snappy combat feel + *Diablo 1* claustrophobic, multi-layer dungeon tension.
2. **Setting & Tone:** Strange and ancient geological/civilizational **strata**—avoid generic angels-vs-demons dark fantasy clichés.
3. **Mobile-First Landscape Controls:** Two-thumb landscape layout (`1280x720`, `canvas_items` + `expand` stretch). Left thumb = floating virtual joystick; right thumb = primary attack + **4 active skill slots** (tap for smart nearest-target, press-and-drag for aimed skillshots) + refillable Health/Energy flasks + scarce single-use Strata Tonics.
4. **Progression Rules:**
   - **3 v1 Classes:** `Delver` (heavy melee), `Resonant` (acoustic/crystalline caster), `Surveyor` (ranged skirmisher/trapper). (`Ossuary` & `Grafted` are deferred to v2+.)
   - **4 Core Stats:** `Might`, `Dexterity`, `Resonance`, `Grit`.
   - **Use-Based Skill XP:** Individual skills/spells level up through combat use, once per cast that hits at least one enemy (misses give nothing).
   - **Character Level-Up:** Grants manual Stat Points + 1 Class/Level Perk.
   - **Found Tablets + Finite Bar:** Players find ancient tablets to learn new/cross-class skills, constrained by the 4 active skill slots.
   - **Loot & Crafting:** D2 rarity tiers (Normal, Magic, Rare, Unique/Relic) in a clean mobile **slot-bag** (no Tetris grid). **Enchantment-focused** crafting; socketing is rare/limited.
5. **World Structure:** Handcrafted open-ish interconnected surface zones (v1 = Region 1: *The Pale Shelf*) hiding **deep, modular-procedural multi-stratum dungeons** (8–12+ floors) + smaller 2–4 floor side ruins. Hybrid persistence (discovered maps/anchors persist; opt-in farming resets). Clean mobile death penalty (gold/unbanked shard loss, optional Hardcore mode).
6. **Offline-First + Future `rho` Boundary:** Keep all game content, lore, tablets, rumors, items, enchantments, and strata metadata in clean JSON under `game/data/` so Kyle's local LLM (`rho` on `strata`) can plug in later without refactoring gameplay code.

---

## Tech Stack & Host Environment

- **Godot:** `4.7.2.stable` (`/usr/bin/godot`), export templates installed at `~/.local/share/godot/export_templates/4.7.2.stable/`.
- **Android SDK:** `ANDROID_HOME=/home/kyle/Android/Sdk`, OpenJDK 21 at `/usr/lib/jvm/java-21-openjdk`, debug keystore at `~/.local/share/godot/keystores/debug.keystore`.
- **Rendering:** **True real-time 3D isometric** (`Node3D` + low-FOV isometric `Camera3D`, Forward Mobile Vulkan), `import_etc2_astc=true` (required for Android export). Visual target locked in `docs/concept/pale_strata_visual_target.jpg`.
- **Art Pipeline:** All art is agent-generated: AI-generated seamless HD painterly PBR textures + Python normal/roughness map synthesis (`tools/art_gen/`), and headless **Blender 5.3.1** Python scripts (`tools/blender_3d/`) that model, rig, keyframe-animate, and export `.glb` assets straight into `game/assets/models/`.

---

## Godot 4.7 Gotchas Already Encountered

- **`VirtualJoystick` is a native class in Godot 4.7:** Do NOT declare `class_name VirtualJoystick`—our custom touch stick is named `ThumbJoystick` (`game/src/ui/virtual_joystick.gd`).
- **Strict `:=` type inference:** `Control.make_input_local(ev)` returns base `InputEvent`, so `.position` fails `:=` inference. Convert screen touch coordinates explicitly via:
  ```gdscript
  var local_pt: Vector2 = get_global_transform_with_canvas().affine_inverse() * ev.position
  ```
- **Full-rect Controls built in `_ready()`:** use `set_anchors_and_offsets_preset()`. Once the node is in the tree, plain `set_anchors_preset()` keeps its zero size and the UI lands off-screen.
- **Multi-touch buttons:** Godot emulates the mouse for the first finger only, so `Button.pressed` never fires for a second finger while the joystick is held. HUD buttons that must work mid-move read `InputEventScreenTouch` (see `MobileHUD._input`).
- **Pausing with held touches:** paused nodes never see the finger lift. Call `cancel_touch()` on the joystick and skill buttons before pausing.
- **Hitstop** changes `Engine.time_scale`, so time it with `Time.get_ticks_msec()`, not delta.
- **Modifiers (perks, items, affixes):** a new `key` must be added to `DataLoader.MODIFIER_KEYS` and `ItemText` and read somewhere in gameplay code.
- **Skills & feats:** a skill beyond a basic swing has an `effect` block run by `SkillEffects.perform()`. All hits go through `SkillEffects.strike()`, so feats see them. Feats are data: `modifiers` (may name one `skill`), `triggers` and `fusions`; new events or effect types go in `skill_effects.gd`. Feat hits are marked `proc` and must not cause hit or cast triggers.
- **Pale Shelf:** new valleys go in `data/pale_shelf.json`. Never loop over all zones per point; use `OverworldBuilder._near()`. The `overworld` combat test floods the map to prove everything can be reached.
- **Collision layers:** 1 = stone (stops characters and quartz bolts), 2 = player, 4 = enemies, 8 = invisible chasm rails (stop characters only). Characters use `StratumFloor.CHARACTER_MASK`.
- **Enemy movement:** walk along `floor_map.steer_dir()`, never straight at the player, or enemies jam against chasm rails and pillars. New enemies go in `FloorPopulation.spawn_kind()` and need `target_player`, `floor_map`, `hp_mult` and `damage_mult`. Difficulty and drop rates are tuned in `strata.json` → `dungeon`.
- **Mobile light limit:** at most 8 OmniLights affect one mesh, so floors are built from 4.5 m tiles with world-space triplanar UVs.
- **Test drivers run with `godot -s`:** do not name game classes in the driver script; they compile before autoloads exist.
- **Android Texture Compression:** Keep `textures/vram_compression/import_etc2_astc=true` in `game/project.godot` or Android export will refuse to build.

---

## Common Commands

- **Headless import & runtime boot verification (run after GDScript/scene edits):**
  ```bash
  godot --headless --path game --import --quit
  godot --headless --path game --quit-after 10
  ```
- **Tests** (logic, floor smoke test, and real-time fights by group):
  ```bash
  godot --headless --path game -s ../tools/tests/run_logic_tests.gd -- --require-wiring
  godot --headless --path game -- --smoke-floors
  godot --headless --path game --fixed-fps 60 -s ../tools/tests/run_combat_tests.gd -- --only=overworld
  ```
- **Run locally on Linux desktop:**
  ```bash
  godot --path game
  ```
- **Start on a given floor or map:** `godot --path game -- --floor=3 --seed=7`
- **Regenerate M0 starter pixel art + normal maps:**
  ```bash
  python3 tools/art_gen/generate_m0_assets.py
  ```
- **Export APK, install via ADB, and launch on phone:**
  ```bash
  ./scripts/deploy_android.sh
  ```

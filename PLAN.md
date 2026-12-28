# Pale Strata — Engineering & Milestone Plan

> **Status:** M0–M2 Complete; M3 Stratum I Dungeon, Chalkhead Camp, Gear Visuals, Death Stakes & Floor 4 Boss Ending Live on Android
> **Next Up:** M3.5 — Overworld Exploration, Town Hub, Floor 1 Secrets & Dynamic Archivist Delve Crew
> **See also:** `DESIGN.md` for full game design pillars and `CLAUDE.md` for engineering conventions.

---

## 1. Architecture & Technical Stack

- **Engine:** Godot `4.7.2` + GDScript (strictly typed where practical)
- **Target:** Android (`arm64-v8a`, landscape two-thumb touch controls) + Linux desktop dev fallback (`WASD`, `Space`, `1`–`4`, `Q`/`E`, mouse-to-touch emulation)
- **Rendering:** **True real-time 3D isometric** (`Node3D` + low-FOV isometric `Camera3D`, Godot 4 Forward Mobile Vulkan), full PBR materials (AI-generated albedo + synthesized normal/roughness + emission), real-time `OmniLight3D` lantern shadows, chasm fog, ACES Filmic tonemapping, and Glow/Bloom—anchored to `docs/concept/pale_strata_visual_target.jpg`.
- **Offline-First Data Boundary (`game/data/`):** All game content—classes, skills, perks, items, enchantments, tablets, strata definitions, and lore—lives in clean JSON schemas so a future local LLM layer (`rho`, running on `strata`) can plug in via offline generation or optional LAN/API hooks without changing core simulation code.

### Repository Layout
```text
pale-strata/
├── DESIGN.md                       # Living game design doc (gameplay, classes, loot, world)
├── PLAN.md                         # This phased roadmap & milestone tracker
├── CLAUDE.md                       # AI collaborator & engineering conventions guide
├── README.md                       # Quickstart commands
├── scripts/
│   └── deploy_android.sh           # One-command APK export + adb install + launch
├── tools/
│   ├── art_gen/
│   │   └── generate_m0_assets.py   # Zero-dependency procedural pixel-art + normal-map generator
│   └── blender_baker/              # (M1+) Headless Blender 8-dir sprite + normal-map baker
└── game/                           # Godot 4.7 project root (project.godot)
    ├── data/                       # Pure JSON schemas (rho-ready boundary)
    │   ├── classes.json            # Delver, Resonant, Surveyor
    │   ├── skills.json             # Starting skills + XP/aim metadata
    │   └── strata.json             # Region 1 & strata metadata
    ├── src/
    │   ├── core/                   # DataLoader, GameState (stats, flasks, use-based Skill XP)
    │   ├── combat/                 # (M1+) Damage calc, status effects, hitstop, hitboxes
    │   ├── world/                  # Main chamber (M0), surface zones & modular dungeon gen (M3+)
    │   ├── entities/               # PlayerController, TargetMonolith, enemies (M1+)
    │   └── ui/                     # ThumbJoystick, SkillButton (tap + drag-aim), MobileHUD
    └── assets/                     # Generated sprites, normal maps, light falloff, icon
```

---

## 2. Agent-Generated 3D Art Pipeline

All art is generated programmatically / by AI agents using a hybrid 3D workflow:
1. **AI Image Generation + PBR Synthesis (`tools/art_gen/`):** Visual target sheets (`docs/concept/pale_strata_visual_target.jpg`), seamless high-res painterly albedo textures converted into matching Normal + Roughness maps, plus UI/item/skill/tablet icons and portraits.
2. **Headless Blender 5.3+ Asset & Animation Scripts (`tools/blender_3d/`):** Python scripts model, bevel, UV-map, rig, and keyframe-animate 3D characters (`delver.glb`, `calcified_husk.glb`, etc.) and modular Stratum architectural kits (`stratum1_kit.glb`), exporting glTF 2.0 `.glb` files straight into `game/assets/models/`.

---

## 3. Phased Milestones

### M0: Project Scaffold & Android Smoke Test — **DONE**
- [x] Initialize git repo, `DESIGN.md`, `PLAN.md`, `CLAUDE.md`, `README.md`, `.gitignore`
- [x] Zero-dependency starter isometric pixel-art & normal-map generator (`tools/art_gen/generate_m0_assets.py`)
- [x] Godot 4.7 landscape mobile scaffold (`game/project.godot`, `export_presets.cfg`, `import_etc2_astc=true`)
- [x] JSON data schemas (`classes.json`, `skills.json`, `strata.json`) + `DataLoader` / `GameState` autoloads
- [x] Multi-touch `ThumbJoystick` + `SkillButton` (quick tap smart-target + drag-to-aim preview + live Skill XP ring) + `MobileHUD`
- [x] Dynamically lit 12×12 **Chalk Foundations** isometric chamber with `LightOccluder2D` pillar shadows and glowing quartz clusters
- [x] Headless validation + Godot 4.7.2 export templates installed + signed APK exported & deployed to Android phone via ADB

### M1: Vertical Slice — Combat Feel, Enemies & 3D Art Pipeline — **DONE**
- [x] **Combat Foundation (`game/src/combat/`):** Health/damage math, knockback, hitstop, damage numbers, enemy affinities/weaknesses (`damage_affinities.gd`), distinct weapon combat profiles (`weapon_profiles.gd`), and melee/cone/line/harpoon-bolt hit detection.
- [x] **Stratum I Enemies:** `CalcifiedHusk3D` (stiff seizing walk + claw swipe + crystal haze), `ChalkStalker3D` (fast flanker), `QuartzSpitter3D` (ranged crystal bolts), and `StratumGuardian3D` (3-phase Floor 4 end boss).
- [x] **3D `.glb` + PBR Pipeline (`tools/blender_3d/`):** Rigged Hunyuan3D/Blender character & enemy models, 47-prop ruined cliffside castle kit (`stratum1_kit.glb`), 15-piece wearable 3D weapon & armor kit (`equipment_kit.glb`), dedicated `ShootCrossbow` animation, and painted exterior cliffside vistas (`vista_*.jpg`).
- [x] **Real-Time 3D Isometric World (`main_3d.gd`):** Forward Mobile Vulkan, darker Diablo-1 subterranean lighting, warm shadow-casting lantern, leaking waterfalls/cobwebs, dust motes, and multi-touch `MobileHUD`.

### M2: Core RPG Loop — Leveling, Tablets, Loot, Enchanting & Saves — **DONE**
- [x] **Character Level-Ups (`game_state.gd`, `character_modal.gd`):** Stat points, perks with rank pips, 3-column Character Sheet, visual 5-slot Skill Bar + Grimoire.
- [x] **Found Tablets & Loadout Swapping:** Collectible skill tablets unlocking cross-class/strata skills.
- [x] **D2-Inspired Loot Generator (`data/items.json`, `data/affixes.json`, `src/loot/`):** Strong item-level scaling, Normal/Magic/Rare/Relic drops, distinct weapon bag icons, live 3D weapon & armor swapping on the Delver.
- [x] **Camp-Only Enchanting, Strata Tonics & Stash (`enchant_page.gd`, `stash_page.gd`):** Imbuing gear with Strata Shards + Gold, buyable tactical Tonics, 24-slot persistent Camp Stash—strictly restricted to Camp/Town.
- [x] **Start Menu & Multi-Slot Saves (`start_menu.gd`, `save_manager.gd`):** 3 JSON save slots with auto-save.

### M3: Stratum I Deep Dungeon & Extraction Stakes — **DONE (Core)**
- [x] **Chalkhead Camp (`camp_builder.gd`):** Cliffside outpost with Archivist Orin, Sera's Anvil, Camp Stash, Spare Gear Rack, and Fast-Travel Descent Gate.
- [x] **Ruined Cliffside Castle Generator (`stratum_generator.gd`):** 8 varied castle room themes, varied monster room density (`floor_population.gd`), shrines, treasure chests, rare breakable barrels/crates, and cracked secret walls.
- [x] **4-Floor Stratum I Finale & Extraction Death Penalty:** Floor 1–4 progression ending in the Stratum Guardian boss + Golden Ascent victory screen; dying wipes all carried equipment/bag and wakes the player back at Camp (Camp Stash & attuned checkpoints persist).
- [x] **Translucent Fog-of-War Minimap (`minimap.gd`) & Procedural Audio (`audio_manager.gd`).**

### M3.5: Overworld, Frontier Town & Dynamic Archivist Delve Loop — **NEXT**
- [ ] **Frontier Town Hub (Act I — The Dry Aqueducts):** Permanent Town with the **Archivist Guild Hall** (Campaign/Survey Board), **Town Merchant** (buy/sell gear + Town Portal scrolls), **Master Smith**, **Permanent Town Stash**, and the north road out onto the Pale Shelf.
- [ ] **Open-ish Pale Shelf Overworld (`overworld_generator.gd` / handcrafted region):** Explorable wind-scoured limestone plateau with roving surface packs, dry aqueduct landmarks, geological subsidence clues, and discoverable ruin entrances (starting with *Chalk Foundations* + 1–2 side ruins).
- [ ] **Floor 1 Scout Run & Ruin Secrets (`data/secrets.json`):** Entering a newly discovered ruin triggers a solo Floor 1 scout run; uncovering hidden Floor 1 secrets (Resonance Conduit, Alchemical Basin, Structural Ledger, Ossuary Slab) unlocks the Delve Camp and selects which **Archivist Guild Specialists** join the Expedition Lead, Field Smith, and Merchant.
- [ ] **Dynamic Delve Crew, Guild Tasks & Quest Tracker:** Each specialist brings contextual Floors 2–4 tasks, field services, and rewards; completing a delve advances the 3-Act Guild mystery (*Dry Aqueducts → Subsidence → Ancients' Fate*) and opens new overworld leads (`rho`-ready JSON schema!).

### M3.8: Campaign Depth & Elites — **DONE (awaiting on-device playtest)**
- [x] **Camp services:** tempering, affix reforging, survey charts, camp blessings and the field still.
- [x] **Chalkhead story quests** (`town_quests.json`), act briefings and act-aware townsfolk.
- [x] **Named elites & bosses** (`encounters.json`): five modifiers and three distinct Guardian fights.
- [x] **Cursed reliquaries & strata anomalies.**
- [x] **Nine new skills** (three per class), found as tablets or learned at levels 3, 5 and 8.
- [x] **Feat trees** (`perks.json`): five branches and about forty feats per class. Confluence feats join two branches, some feats change one skill, and fusions reward using two skills back to back. Orin resets them for gold.
- [x] **The outer Pale Shelf** (`pale_shelf.json`): sixteen more valleys, landmarks, waystones.
- [ ] Balance pass on a real phone: feat numbers, outer valley difficulty, frame rate on the Pale Shelf.

### M4: Region 1 Full Content, Classes & Stratum II (Copper Root)
- [ ] **All 3 v1 Classes Playable:** Full class selection in Start Menu (`Delver`, `Resonant`, `Surveyor`) with class-specific visual kits and optional **Hardcore** toggle.
- [ ] **Stratum II — Copper Root (Floors 5–8):** Oxidized copper aqueducts, phosphor-green lighting, and rigged 3D models from `docs/concept/monsters/` (`stratum_guardian_ref.jpg`, `verdigris_dredger_ref.jpg`, `ossuary_crawler_ref.jpg`).
- [x] **Elite / Champion Monster Packs & Cursed Events:** Modifier-tagged champion packs (*Quartz-Shelled*, *Frenzied*, *Vampiric*) and ambush vaults.
- [ ] **`rho` Dynamic Narrative Hook:** Optional LAN/API integration generating contextual Guild crew field notes, dynamic rumors, and side bounties from the `game/data/` JSON schemas.

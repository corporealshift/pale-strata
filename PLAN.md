# Pale Strata — Engineering & Milestone Plan

> **Status:** Milestone 0 Complete (deployed & running on Android via wireless ADB)
> **Next Up:** Milestone 1 — Vertical Slice (Combat Feel, First Enemy & Upgraded Art Pipeline)
> **See also:** `DESIGN.md` for full game design pillars and `CLAUDE.md` for engineering conventions.

---

## 1. Architecture & Technical Stack

- **Engine:** Godot `4.7.2` + GDScript (strictly typed where practical)
- **Target:** Android (`arm64-v8a`, landscape two-thumb touch controls) + Linux desktop dev fallback (`WASD`, `Space`, `1`–`4`, `Q`/`E`, mouse-to-touch emulation)
- **Rendering:** Isometric 2:1 pixel art (`64x32` floor diamond grid, nearest-neighbor filtering) with real-time 2D dynamic lighting (`CanvasModulate`, `PointLight2D`, `LightOccluder2D`, and `CanvasTexture` pairing diffuse + tangent-space normal maps).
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

## 2. Agent-Generated Art Pipeline

All art is generated programmatically / by AI agents using a hybrid approach:
1. **Procedural Python & AI Image Generation:** Concept/palette sheets, inventory/item icons, skill & tablet glyphs, strata tonics, UI frames, NPC/boss portraits, and tile textures.
2. **Scripted Headless Blender Baker (`tools/blender_baker/`, M1+):** Python scripts construct/rig/animate 3D models and modular isometric tiles with an orthographic 2:1 dimetric camera (`X=60°`, `Z=45°`) across **8 directions** and animation frames, rendering frame-consistent **Diffuse + Tangent-Space Normal Map + optional Emission Mask** sprite sheets for Godot's `CanvasTexture`.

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

### M1: Vertical Slice — Combat Feel, First Enemy & Art Upgrade — **NEXT**
- [ ] **Combat Foundation (`game/src/combat/`):** Health/damage component, knockback, hitstop frames, damage numbers, death dissolve/corpse state, and melee/cone/line/ground-point hit detection.
- [ ] **First Strata Enemy (e.g., *Chalk Stalker* or *Calcified Husk*):** Idle/patrol, aggro within light/sight range, wind-up telegraph (crucial for D1 tactical feel!), attack hitbox, stagger/hit-flash, and pack spacing/pathfinding (`AStarGrid2D` or steering).
- [ ] **Player Combat Polish:** Take damage, brief invulnerability flash, death/respawn test loop, flask recharge on enemy kills, and real mechanical scaling when **use-based Skill XP** ranks up a skill (damage, radius, or rank-threshold bonus).
- [ ] **Art Pipeline Upgrade:** Generate/bake proper 8-direction walk/idle/attack sprites + normal maps for the **Delver** and first enemy, plus richer Chalk Foundations wall/doorway/rubble variants (via Blender headless script if installed, or upgraded procedural/AI sprite pipeline).
- [ ] **Mobile Feel Pass:** Tune camera zoom, touch hit areas, safe-area padding for notch/rounded corners, and joystick/button spacing based on phone testing.

### M2: Core RPG Loop — Leveling, Tablets, Loot & Enchanting
- [ ] **Character Level-Ups:** Enemy XP drops → character level-up granting manual **Stat Points** (`Might`, `Dexterity`, `Resonance`, `Grit`) + **1 Class/Level Perk** picker (`data/perks.json`).
- [ ] **Found Tablets & Loadout Swapping:** Collectible ancient tablets in the world that unlock new skills (including cross-class/strata skills); loadout UI to swap which 4 active skills sit on the combat bar.
- [ ] **D2-Inspired Loot Generator (`data/items.json`, `data/affixes.json`):** Normal, Magic, Rare, and Unique/Relic drops with crisp ground labels, tap-to-pickup, and clean mobile **slot-bag inventory** with tap-to-compare and quick-equip.
- [ ] **Enchantment System (`data/enchantments.json`):** Salvage/harvest strata essences and imbue/alter gear at camp (limited rare socketing; primary crafting depth in enchantments).
- [ ] **Strata Tonics:** 2–3 scarce single-use tactical elixirs (e.g., Piercing Sight, Stone-Skin, Resonance Surge) slotted on the HUD.

### M3: Open-ish Surface + Deep Procedural Strata Generator
- [ ] **Surface Hub (`Chalkhead Camp`):** Small atmospheric outpost with core NPCs (Quartermaster, Enchanter, Archivist—with JSON rumor hooks ready for `rho`), stash, and flask refill.
- [ ] **Handcrafted Surface Zones (2–3 interconnected zones in Region 1):** Ancient wilderness exploration, landmarks, roving enemies, and discoverable ruin entrances.
- [ ] **Modular Procedural Deep Stratum Generator:** Handcrafted room chunks/set-pieces (corridors, vaults, shrines, collapsed shafts, secret walls) stitched procedurally into multi-floor descents (`Stratum I: Chalk Foundations` → `Stratum II: Copper Root`).
- [ ] **Stratum Anchors, Hybrid Persistence & Death Penalty:** Unlockable waypoints, discovered map persistence + opt-in reset for farming, respawn at camp/anchor losing partial gold/unbanked shards, and first **Stratum Guardian** boss.

### M4: Region 1 Full Content & Polish
- [ ] **All 3 v1 Classes Playable:** Full skill kits, perk pools, and sprites for **Delver**, **Resonant**, and **Surveyor** + character creation screen (with optional **Hardcore** toggle).
- [ ] **Full Region 1:** 4–6 handcrafted surface zones, 1–2 massive 8–12 floor multi-stratum descents + smaller 2–4 floor side ruins, including a deep underground route emerging into a hidden surface pocket.
- [ ] **Audio, Save System & `rho` Schema Hook:** Ambient subterranean soundscape, hit/cast SFX, multi-slot save/load persistence (`user://saves/`), and documented JSON schema export/import contract for future `rho` integration.

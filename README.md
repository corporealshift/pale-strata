# Pale Strata

An isometric 3D Android action-RPG built in **Godot 4.7 (Forward Mobile Vulkan)**, pairing **Diablo II**'s build depth and wilderness discovery with **Diablo I**'s oppressive, multi-layer dungeon tension — set in a semi-arid plateau of ancient buried geological and civilizational **strata**.

- **Dev Log & Screenshots:** https://project.skwa.red/pale-strata/

## Highlights
- **3 Playable Classes:** **Delver**, **Surveyor**, and **Resonant** — each with distinct starter weapons, attack animations, 28 total skills, use-based Skill XP mastery, unlockable **Lithic Skill Runes**, and branching **Feat Trees** with cross-branch Confluences and Keystones.
- **Semi-Arid Overworld & Variable Dungeons:** Explore **Chalkhead Town** and **The Pale Shelf** (9 connected regions, 18+ landmarks) to uncover Act I's 3 multi-tier main delves (10–15 floors) and 3 high-reward side ruins, with gradual ecological monster transitions, boss-only fast-travel Anchors, and permanent delve completion.
- **Sculpted 3D Bestiary & Bosses:** Custom 3D monsters and four bespoke Act I bosses (*Arch-Calcinator*, *Drowned Regulator*, *Choir Sovereign*, *Slag Colossus*) with signature arena mechanics.
- **Delve Camp & Crafting:** Uncover hidden Floor 1 relics to recruit Archivist Guild specialists to your camp for quests, Lithic Enchanting, Strata Tonics, and the **Lithic Crucible** (fuse, ascend, and transmute gear).
- **Carved-Stone & Brass Mobile UI:** Two-thumb landscape HUD with painted hero/NPC portraits, circular brass skill medallions, painted flasks/tonics, and full desktop keyboard/mouse fallback.

## Tech Stack
- **Engine:** Godot `4.7+` (Forward Mobile Vulkan), pure GDScript + JSON data schemas
- **Target:** Android (landscape, two-thumb touch controls) + Linux/desktop dev mode
- **Offline Art & Audio Tooling:** Python, Blender, ComfyUI Hunyuan3D-2.1, procedural audio

## Repo Layout
- `DESIGN.md` — Living game design & architecture specification
- `docs/WRITING_STYLE.md` — NPC dialogue and narrative voice guide
- `game/` — Godot 4 project (`game/project.godot`)
  - `game/data/` — Pure JSON schemas (classes, skills, runes, perks, items, strata, quests, dialogue, codex)
  - `game/src/` — GDScript core, combat, world generation, entities, audio, and touch UI
  - `game/assets/` — 3D `.glb` models, PBR textures, fonts, portraits, icons, shaders, and audio
- `tools/` — Automated logic/combat test suites and asset pipeline scripts
- `scripts/` — Android deploy and dev-log publishing scripts

## Running & Testing Locally
1. **Run on desktop:**
   ```bash
   godot --path game
   ```
   - Move: `WASD` / Arrow keys (or drag the left thumbstick)
   - Attack / Skills: `Space`, `1`–`4`, Flasks `Q` / `E`, Interact `X`, Map `M`, Hero/Skills/Gear `C` / `L` / `I`, Camera `[` / `]`
2. **Run automated logic tests (4,964 checks):**
   ```bash
   godot --headless --path game --script ../tools/tests/run_logic_tests.gd -- --require-wiring
   ```
3. **Run Vulkan floor smoke check:**
   ```bash
   godot --path game -- --smoke-floors
   ```
4. **Build & deploy Android debug APK:**
   ```bash
   ./scripts/deploy_android.sh
   ```

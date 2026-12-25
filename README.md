# Pale Strata

An Android action-RPG pairing **Diablo 2**'s build depth, open-ish wilderness discovery, and snappy combat feel with **Diablo 1**'s oppressive, multi-layer dungeon tension—set in a strange, ancient world of buried geological and civilizational **strata**.

## Tech Stack
- **Engine:** Godot 4 (`4.7+`) + GDScript
- **Target:** Android (landscape, two-thumb touch controls) with desktop dev fallback (`WASD` + mouse/keys)
- **Art:** Isometric 2:1 pixel art with real-time 2D dynamic lighting (`PointLight2D`, `LightOccluder2D`, tangent-space normal maps, emission masks)

## Repo Layout
- `DESIGN.md` — Living game design & architecture specification
- `game/` — Godot 4 project (`game/project.godot`)
  - `game/data/` — Pure JSON schemas (classes, skills, strata, future `rho` narrative/lore boundary)
  - `game/src/` — GDScript core, combat, world, entities, and touch HUD
  - `game/assets/` — Generated isometric pixel sprites, normal maps, tiles, and UI art
- `tools/` — Procedural/automated asset generation & sprite-baking scripts

## Running Locally
1. **Desktop test:**
   ```bash
   godot --path game
   ```
   - Move: `WASD` / Arrow keys (or drag the on-screen left joystick)
   - Primary attack / Skills: Click/drag skill buttons on screen, or press `Space` / `1`–`4`
2. **Regenerate starter pixel art + normal maps:**
   ```bash
   python3 tools/art_gen/generate_m0_assets.py
   ```
3. **Android deploy:** See `scripts/deploy_android.sh` (requires Godot Android export templates + connected `adb` device).

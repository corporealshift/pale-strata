# Pale Strata — Living Game Design Document

> **Genre:** Isometric Action-RPG (Android Phone)
> **Core Inspiration:** *Diablo 2* build craft, combat feel, and wilderness exploration + *Diablo 1* claustrophobic multi-layer dungeon dread
> **Tone & Setting:** Strange, ancient, buried geological and civilizational layers (*strata*)—not standard angels-vs-demons dark fantasy

---

## 1. Core Gameplay Loop & Mobile Controls

- **Orientation & Ergonomics:** Landscape, two-thumb layout:
  - **Left thumb:** Floating/anchored virtual joystick for smooth 360° movement mapped cleanly to isometric space.
  - **Right thumb:** Primary attack button + **4 active skill slots** + quick-access refillable **Health/Energy Flasks** and **Strata Tonic** slots.
- **Targeting & Aiming:**
  - **Tap** a skill or attack for **smart nearest-threat targeting**.
  - **Press & drag** on directional/ground skill buttons to project a live **aim reticle / cone / fissure line** and release to cast.
- **Combat Tempo (Tactical D2):**
  - Snappy skill execution, responsive kiting, hitstop/telegraphs, and satisfying impact.
  - Tighter, deadlier packs than late-game modern ARPGs: corridors, doorways, light radius, and tactical retreats matter (*Diablo 1* tension).
- **Visual Direction:**
  - **True real-time 3D isometric** (`Node3D` + low-FOV isometric `Camera3D` in Godot 4 Forward Mobile Vulkan), matching the dark painterly *Diablo II: Resurrected* × *Hades* aesthetic locked in `docs/concept/pale_strata_visual_target.jpg`.
  - Rich AI-painted PBR textures (albedo + normal + roughness + emission), real-time 3D shadows cast by the Delver's warm amber lantern, glowing phosphor-cyan mineral bloom (`WorldEnvironment`), misty chasms, and smooth 360° skeletal animations.

---

## 2. Classes, Progression & Loot

### Core Attributes (4 Stats)
Character level-ups award manual **Stat Points** + **1 Class/Level Perk**:
- **Might** — Physical damage, stagger/poise break, heavy relic gear requirements.
- **Dexterity** — Precision, crit chance, attack/trap speed, evasion.
- **Resonance** — Harmonic/spell power, energy pool, ancient tablet requirements, enchantment affinity.
- **Grit** — Max health, miasma/status resistance, flask efficiency.

### Use-Based Skill XP & Ancient Tablets
- **Organic Skill Mastery:** Individual skills and spells track their **own XP** and rank up through actual combat use, unlocking scaling power and rank-threshold evolutions.
- **Found Tablets/Tomes:** Exploring ruins and deep strata uncovers ancient tablets teaching new (including cross-class and strata-born) skills.
- **Finite Active Loadout:** Only **4 active skills** (+ primary attack) can be equipped at once, creating meaningful build tension and keeping mobile HUD ergonomics clean.

### Starting Classes (v1 Trio; Expandable to 5)

| Class | Archetype | Combat Identity | Starting Skills | Visual / Lighting Accent |
| --- | --- | --- | --- | --- |
| **Delver** | Heavy Melee / Breach-Breaker | Weighty cleaves, seismic shockwaves, shield-brace poise, crushing chokepoints | *Rending Cleave*, *Seismic Slam*, *Iron Brace* | Layered weathered plate, monolith pick/hammer, **warm amber lantern-core** |
| **Resonant** | Acoustic / Crystalline Channeler | Piercing mineral bolts, delayed ground fissures, harmonic wards, shatter combos | *Quartz Lance*, *Fault Line*, *Harmonic Ward* | Tattered expedition vestments, tuning-fork stave, **pale cyan / phosphor-blue** |
| **Surveyor** | Ranged Skirmisher / Relic-Trapper | Piercing bolts, doorway mines/snares, blinding dust-dashes, tonic mastery | *Barbed Bolt*, *Fissure Snare*, *Chalk-Step* | Hooded cloak, mineral-vial bandolier, harpoon-crossbow, **verdigris / pale ochre** |

*Planned Future Classes (v2+):*
- **Ossuary** — Fossil-binder / summoner animating calcified remains, stone automatons, and ancient memory-shades.
- **Grafted** — Deep-strata shapeshifter/bruiser melding with subterranean flora and mineral growths.

### Loot, Enchanting & Sustain
- **D2 Rarity Tiers:** Normal, Magic, Rare, and build-defining **Uniques / Relics** (high-impact affixes like `+skill ranks`, light radius, leech, resistances, cast/attack speed, and strata procs).
- **Enchantment-First Crafting:** Socketing is intentionally rare/limited; core progression revolves around **Enchanting**—imbuing, inscribing, and altering gear with ancient essences and minerals recovered from deeper strata.
- **Mobile Inventory UX:** Clean slot-based bag with quick tap-to-compare, one-tap equip, and fast salvage/enchant workflows.
- **Hybrid Sustain:**
  - **Refillable Health & Energy Flasks** (recharge at camp/anchors or gradually through kills).
  - **Scarce single-use Strata Tonics / Elixirs** (strange, high-stakes tactical consumables found in the depths).

---

## 3. World & Descending Strata Structure

- **Open-ish Regional Structure (v1 = Region 1):**
  - Interconnected D2-style surface zones: **1 Surface Camp + 4–6 handcrafted wilderness zones + 2–3 deep strata ruins** (architected to add new Regions/Acts cleanly).
- **Handcrafted Surface + Procedural Depths:**
  - **Surface zones** are handcrafted for deliberate landmarks, eerie atmosphere, and hidden entrances.
  - **Deep strata** are assembled from **modular handcrafted room chunks & set-pieces** (chokepoints, vaults, shrines, collapsed shafts, secret walls) stitched procedurally.
- **Deep Multi-Stratum Dungeons:**
  - Each region hides **1–2 massive multi-stratum descents** (8–12+ floors shifting through distinct geological/civilizational strata, with internal Stratum Anchors/Waypoints) alongside **smaller 2–4 floor side ruins**.
  - Selected deep routes can loop back up into **hidden or otherwise unreachable surface areas**.
- **Persistence & Death:**
  - **Hybrid persistence:** Discovered maps, shortcuts, and Stratum Anchors persist; players can opt into zone/stratum resets for farming.
  - **Clean mobile death penalty:** Respawn at Surface Camp or last Stratum Anchor, losing a percentage of carried gold/unbanked strata shards (no tedious naked corpse-run), plus an optional **Hardcore** mode toggle.

---

## 4. Architecture, Art Pipeline & Future `rho` Boundary

### Data-Driven Boundary (Future `rho` Integration)
The game runs **100% offline-first** on Android. All content schemas—classes, skills, perks, items, enchantments, tablets, strata room tags, and NPC rumors—live as clean JSON data under `game/data/`. Later, `rho` (running on `strata`) can plug into these exact schemas either as an offline build-time content generator or an optional LAN/API narrative service without changing core gameplay code.

### Agent-Generated Hybrid 3D Art Pipeline
1. **AI Image Generation + Python PBR Map Synthesis:** Concept/visual target sheets (`docs/concept/`), seamless high-res painterly PBR textures (albedo → synthesized normal/roughness/AO maps), inventory/skill/tablet icons, UI frames, and NPC/boss portraits.
2. **Headless Blender 3D Pipeline (`tools/blender_3d/`):** Scripted Blender (`5.3+`) Python generators construct, UV-map, rig, and keyframe-animate 3D characters (`Delver`, `Resonant`, `Surveyor`, strata monsters) and modular architectural kits (arches, pillars, bridges, chasms, crystal clusters), exporting directly to **glTF 2.0 `.glb`** for Godot 4's real-time 3D PBR renderer.

---

## 5. Phased Milestones

- **M0 — Project Scaffold & Android Smoke Test:** Repo, `DESIGN.md`, starter isometric pixel art + normal maps, Godot 4 landscape touch HUD shell, dynamic 2D lantern lighting chamber, and verified Android APK deploy path.
- **M1 — Vertical Slice (Combat Feel & Lighting):** Blender 8-dir sprite/normal-map proof-of-concept (Delver + 1 enemy + ruin tiles), smart target + drag-to-aim skills, hitstop/telegraphs, and live **use-based Skill XP** leveling in combat.
- **M2 — Core RPG & Loot Loop:** Character level-ups (stat points + perks), found skill tablets + swappable 4-skill bar, D2 item generator, camp **Enchanting**, refillable flasks + 2 strata tonics, and mobile slot-bag UI.
- **M3 — Open Surface + Deep Stratum Generator:** Surface Camp + 2–3 handcrafted wild zones leading into a modular procedural multi-floor dungeon (first 2 strata layers, Stratum Anchor, hybrid persistence, death penalty, Stratum Guardian boss).
- **M4 — Region 1 Content & Polish:** All 3 v1 classes playable, full Region 1 (4–6 wild zones, 1–2 deep descents + side ruins), audio/atmosphere pass, save slots + Hardcore toggle, and `rho` schema hook validation.

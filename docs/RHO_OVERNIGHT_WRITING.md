# Overnight Writing & Narrative Pass — `rho`

You have the keys to the world's writing across `game/data/*.json`. The core systems, 3D world, combat, and carved-stone UI are in place, and every data file below is schema-validated by the test suite. The goal tonight is to elevate **Pale Strata** from functional RPG copy into a grounded, memorable, human-sounding world.

## Voice & Tone
Read `docs/WRITING_STYLE.md` first — it captures Kyle's exact feedback on what feels natural vs. AI-generated:
- **Write how real people talk:** full, connected sentences when townsfolk gossip, complain, or explain things — avoid clipped two-beat punchlines, deadpan riddles, or surreal non-sequiturs.
- **Let characters sound uncertain when they don't actually know:** an NPC sending you into an unmapped ruin should ask you to check if the old charts are right, not state the floor count as guaranteed fact.
- **Give each character their own everyday attitude:** Orin (tired, methodical archivist), Sera (enthusiastic craftsperson who explains stone/resonance clearly), Bram (candid, coin-minded merchant), Mira (practical, caring apothecary), Innkeeper (warm, chatty host), Maren (grounded, protective expedition lead), plus distinct personalities across the 7 recruitable camp specialists.
- **Keep `camp_rumors.json` → `ambient` lines `<= 110` characters** so overhead 3D speech bubbles fit cleanly (enforced by tests).

---

## High-Impact Opportunities

### 1. Untouched Flavor & Worldbuilding Files
- **`game/data/pale_shelf.json`** — Overworld zone intros and all 18+ Pale Shelf landmark lore plaques still have first-draft prose. Make discovering landmarks across the semi-arid highland feel genuinely rewarding and connected to Chalkhead's history.
- **`game/data/perks.json` & `game/data/skill_runes.json`** — The Feat Tree branch subtitles (e.g., *"Guard: stand there and mean it"*), feat descriptions, and rune summaries could read much more clearly and naturally while keeping their mechanical effects intact.
- **`game/data/items.json`, `game/data/tonics.json`, `game/data/enchantments.json`** — Polish Unique item lore blurbs, Armor Set flavor descriptions, rare name pools, and tonic/enchantment descriptions.
- **`game/data/encounters.json` & `game/data/camp_services.json`** — Polish boss subtitles, phase announcements, floor anomaly blurbs, cursed chest notices, and specialist service text.

### 2. Deepening NPC Chatter, Quests & Codex
- **`game/data/camp_rumors.json`** — Expand town and camp ambient lines across Acts I–III (and speaker dialogue for Orin, Sera, Bram, Maren) so Chalkhead and Camp feel alive and reactive without repeating the same 3–4 quotes.
- **`game/data/town_quests.json` & `game/data/delve_crew.json`** —
  - Smooth any remaining stiff or over-certain quest briefs, specialist greetings, `thanks` lines, and act findings.
  - Add grounded new side quests or camp tasks tied to the newer Act I ruins (*The Sluice Vaults*, *The Sunken Spillway*, *The Singing Ossuary*, *The Kiln Shaft*) using the existing objective and reward schemas (see each file's `rho_hook_note`).
- **`game/data/lore_codex.json`** —
  - Add dedicated `"lore"` journal entries unlocked when defeating each of the four sculpted Act I bosses (*Arch-Calcinator*, *Drowned Regulator*, *Choir Sovereign*, *Slag Colossus*), plus any extra field journals that connect the First Builders' story across the six Act I ruins.
  - *(Note: boss journal entries go under `"lore"` rather than `"bestiary"`, since `bestiary` IDs map 1:1 to `DamageAffinities.ENEMY_MULT`.)*

---

## Verification
Run the logic test suite to validate all JSON schemas, quest references, codex unlocks, and bubble length limits:

```bash
godot --headless --path game --script ../tools/tests/run_logic_tests.gd -- --require-wiring
```

Aim for `0 failed` before committing your work on a feature branch (e.g. `feat/rho-overnight-writing`).

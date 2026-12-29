# Pale Strata — Playtest & Balance Audit

Date: 2026-12-29. Method: headless Godot 4.7.2 runs on this machine (no phone, no human playtest).
This is a simulation audit, not a feel audit. Touch ergonomics, frame rate, and fun are unmeasured here.

## 1. Test results (run individually — see harness bug below)

| Suite | Result |
|---|---|
| Logic tests (`--require-wiring`) | **4,964 passed, 0 failed** |
| Floor smoke test | **9 floors + procedural gear OK, 0 errors** |
| Combat: new_skills | 36 passed |
| Combat: feats_delver / resonant / surveyor | 41 / 51 / 52 passed |
| Combat: overworld | 180 passed |
| Combat: every_enemy | **14 passed, 1 failed** — `a acolyte hurts` |
| Combat: elite_modifiers | 29 passed |
| Combat: bosses | **19 passed, 1 failed** — `main._floor.guardian` is Nil on the first spec |
| Combat: cursed_chest | **11 passed, 3 failed** — guards not in the same room (×3) |

Combat total: **432 passed, 5 failed checks across 3 groups.**

### Harness bug (fix first)

`tools/tests/run_combat_tests.gd` with no `--only=` runs **0 checks and exits 0**, because
`name.contains("")` is false for every `_fight_*` method. A "full" run therefore silently passes.
Run each group explicitly (`--only=new_skills`, `--only=feats_delver`, …) or fix the filter
to skip the check when `only` is empty. This is why the boss/enemy/chest failures went unnoticed.

### Failure analysis

1. **Acolyte never damages the player (likely game bug, not test bug).**
   The acolyte keeps its preferred minimum range of 5.4 m (`PREFERRED_MIN_RANGE`) and fires twin
   bolts fanned ±10° (`enemy_acolyte_3d.gd`). At 5.4 m the fan misses a stationary player by
   ~0.95 m laterally, but `QuartzBolt3D.HIT_RADIUS` is 0.72 m — so at its own preferred range,
   both bolts pass wide. The duel test waits 5 s and records no damage. In live play this only
   bites when the player stands still; a moving player may catch one bolt, but the enemy's
   signature attack is designed to miss. Fix: narrow the fan to ±5°, or fire one bolt on-target
   plus one fanned, or raise HIT_RADIUS for the acolyte's bolts.

2. **Boss test crashes on `guardian` (test fragility, reveals a design wrinkle).**
   `_fight_bosses` hard-codes floors 2 / 4 / 8, but boss floors are rolled per run from
   `DelveTracker.get_ruin_layout()` using `GameState.run_seed`, and `_enter()` sets only
   `main._run_seed`, not `GameState.run_seed`. The test therefore loads a non-boss floor and
   dereferences a null guardian. In the real game `_on_new_delve` sets both seeds, so this is
   probably not a live bug — but it means `encounters.json` "floor" fields are nominal; tier
   fallback (`StratumGuardian3D.get_boss`) picks the boss by tier. Fix the test to query
   `DelveTracker.get_boss_floors()` and set `GameState.run_seed` in `_enter()`.

3. **Cursed-chest guards spawn in a different room (likely game bug).**
   `FloorPopulation.spawn_wave()` tries 12 ring positions with `is_clear_for_spawn()`, then falls
   back to `clamp_to_floor()` — which can push a guard across a wall into a neighbouring area.
   The test failed "in the same room" for 3 guards while count, attack, opening, and loot all
   passed. Fix: on fallback, re-pick a spawn spot inside the chest's own area, or retry the ring
   at a smaller radius before clamping.

## 2. Balance numbers (from `game/data` + `combat_math.gd` / `floor_population.gd`)

### Enemy scaling is steep and front-loaded
`get_hp_multiplier` = `2.25 × (1 + 0.27 × (floor−1))`; `get_damage_multiplier` =
`2.75 × (1 + 0.22 × (floor−1))`. A husk (112 HP, 18 damage) becomes:

| Floor | HP | Hit damage |
|---|---|---|
| 1 | 252 | 49.5 |
| 4 | 456 | 82.2 |
| 8 | 728 | 125.7 |
| 15 | 1,205 | 202.0 |

A level-1 Delver has 127 HP (50 + 7×11 grit), so one floor-1 husk hit is **39% of health** —
very punishing for a first room, and flasks (3 charges, 8 kills to recharge one) cannot keep up
in a 5–8 enemy ambush room. Deep floors: a level-16 all-grit build has 443 HP, so one hit is
still ~46%. The existing `_test_balance` only asserts "never one-shot" and "TTK < 40 s"; it does
not test pack lethality, which is the real risk. **Recommend: soften floor-1 damage (hit ≤ ~30%
of a level-1 HP bar) and test packs, not single duels.**

### Energy is the real skill limiter
Primary attacks cost 0 energy. Secondary skills cost 34–58 base; own-class ×0.78 → ~27–45,
cross-class ×1.40 → ~48–81. Passive energy regen was removed in `GameState._process()` (even
though `CombatMath.energy_regen()` / `energy_regen_per_sec` is still computed as a leftover field),
so energy refills only via Energy Flasks (3 charges, 65% max energy × `energy_regen_pct`, 10 kills
per recharge), shrines, rest, and gear/feats. Cooldowns (3–6 s) are rarely the binding constraint —
energy is. This may be intended (discipline), but it means the 4-slot bar can spend long stretches
idle if flask charges dry up. **Playtest needed: does a fight feel like "basic attack, wait, big
skill" or "flow"?**

### Damage growth vs. enemy growth
Skill damage grows from stat points (5.5%/pt above neutral 10), skill rank (+18%/rank,
~9 primary hits or ~4 secondary casts per rank), and item levels. Enemy HP grows ~4.78× from
floor 1 to 15 while the logic-test's tankiest build kills a husk in ~19 s at floor 15 — inside
the 40 s bound, but that build spends no points on damage. A damage-focused build should be
much faster; a tank build may feel like a sponge. The test only checks the tank build, so the
real spread is unmeasured. **Recommend: add a damage-build TTK check per class.**

### Bosses are likely long fights
Guardian base HP 1,320 × floor HP mult × boss `hp_mult`: floor 4 ≈ 5,400 HP, floor 12 ≈
15,100 HP, plus summons at 50–65% HP. At a plausible 100–200 DPS that is 27–150 s per boss.
Floor-4 bosses are probably fine; deep bosses may drag. **Unmeasured — the boss test failure
means no live boss fight was observed. Fix the test, then measure TTK.**

### Loot stops improving at floor 9
Item level = `1 + 2 × (floor−1)`, capped at `MAX_ITEM_LEVEL = 16`, so floors 9–15 drop the
same item level while enemies keep scaling. Deep floors reward only XP and uniques, not gear.
The test even notes this ("Damage must keep climbing even while item levels clamp at 16") but
accepts it. **Recommend: raise the cap to 24–30 or scale uniques' stat ranges with floor.**

### Pacing looks plausible
Character XP needed grows as `100 × 1.35^(level−1)`: ~100 XP to level 2 (≈4 husks), ~6,650
to level 16 (≈100+ kills). A 10–15 floor run has ~300–450 enemies, so level 16 per run is
reachable but not trivial. Skill ranks unlock fast for primaries (9 hits). 3 stat points and
1 perk point per level is generous — builds may converge on all-grit/all-might unless perks
force trade-offs. **Recommend a real progression playtest: can a player reach the milestone
skills (levels 3/5/8) before floor 4?**

### Death penalty is brutal by design
Death wipes all equipped gear and backpack (stash, gold, shards, level, skills survive).
With item level clamping at 16, deep-floor deaths are costly in time, not just gold. This is
the stated design ("clean mobile death penalty"), but combined with 39% first-hit damage it
may be too harsh for a first playthrough. **Recommend a first-death softening or a practice
mode; at minimum, verify the penalty fires correctly on device.**

## 3. Priority list

1. **Fix the combat-test harness** (`contains("")` → full runs silently pass). Then fix the
   boss test (seed + query boss floors) and re-run all groups in CI-like fashion.
2. **Fix acolyte fan miss** and **cursed-chest guard spawn fallback** (both are live bugs, not
   test-only).
3. **Soften floor-1 damage** and add pack-lethality checks (single-duel checks miss the risk).
4. **Raise item-level cap** above 16 so floors 9–15 reward gear.
5. **Measure on a phone**: frame rate on the Pale Shelf, touch ergonomics, boss TTK, and
   energy-feel. Nothing in this audit covers those.

## 4. What was not audited

No human playtest, no Android device run, no frame-rate or touch measurements, no audio feel,
no art-quality judgement, no rho integration (none exists in the game yet). Logic tests
passing does not prove the game is fun — it proves the simulation is self-consistent.

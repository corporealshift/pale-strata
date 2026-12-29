# Pale Strata — NPC Dialogue & Writing Style Guide

Use this guide for all NPC speech bubbles, conversations, quest text, and crew lines (whether written by hand, by coding agents, or eventually by `rho`).

## Core Principle: Write How People Actually Talk

People use connecting words when they talk, complain, or gossip. They do not speak in clipped, deadpan, two-sentence punchlines.

### Do
- **Use natural, connected sentences.** Join thoughts with normal spoken transitions (*"but really"*, *"so"*, *"because"*, *"and I hope"*, *"if you"*).
- **Make plain, literal sense.** Every line should make immediate, ordinary sense on a first read. When a villager gossips about cracked chimneys, they worry about their own house — they don't deliver a riddle.
- **Give characters distinct, grounded attitudes:**
  - **Villagers & Shoppers:** Ordinary worried townsfolk — gossiping about prices, cracked walls, dry wells, neighbors packing up, or rumors from the tavern.
  - **Guards & Miners:** Practical working folk talking about the road, timber shoring, tools, and staying safe.
  - **Innkeeper:** Warm, chatty, welcoming, genuinely looking out for customers.
  - **Quartermaster Bram:** Candid, practical merchant who is honest about caring for his goods and coin (*"I'd say it's for the town, but really it's for the crates."*).
  - **Sera (Smith & Enchanter):** Helpful, knowledgeable craftsperson who explains her work clearly and naturally (*"If you salvage spare gear into Strata Shards I can etch resonance glyphs into your blades - or brew combat tonics to make you stronger."*).
  - **Archivist Orin:** Thoughtful, tired, methodical scholar — speaks clearly and plainly instead of trading in cryptic riddles.
  - **Mira (Apothecary):** Caring, practical healer focused on keeping people healthy.
  - **Maren & Delve Crew:** Capable, stressed field workers trying to do their jobs and bring everyone back alive.
- **Keep helpful gameplay hints conversational.** It's completely fine for Sera, Bram, Mira, or Orin to explain game systems clearly — just phrase it the way a helpful person would explain it out loud.
- **Keep overhead speech bubbles (`camp_rumors.json` → `ambient`) at `<= 110` characters** so they stay readable in 3D space (enforced by `_test_ambient_lines`).

### Don't
- **No staccato micro-sentences or deadpan punchline tags.**
  - Bad: *"I'd say it's for the town. It's for the crates."*
  - Good: *"I'd say it's for the town, but really it's for the crates."*
- **No weird, nonsensical, or try-hard "quirky" twists.**
  - Bad: *"Three chimneys cracked last week. The straight one is the one I don't trust."*
  - Good: *"I can't believe three chimneys cracked last week. I hope my chimney doesn't have problems."*
- **No `"A. B. C."` dramatic triplets or `"Not X. Y."` inversions.**
  - Bad: *"I've packed twice. Unpacked twice. The good plates stay out."*
  - Good: *"I've packed up our things twice this week, and both times I ended up unpacking because I can't bring myself to leave."*
- **No smug rhetorical pauses or cryptic non-answers.**
  - Bad: *"There. Hear that? No? One day."*
  - Good: *"Listen to how clean that rings when I strike it. That's real ore, not the chalky stuff we've been stuck with."*
- **Avoid em-dash punchlines and overly theatrical phrasing** (prefer *"to make you stronger"* over *"for the descent"*).

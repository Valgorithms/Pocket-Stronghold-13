# Porting DF qualities, needs and focus: the roadmap

This is the plan for the next ports from the Dwarf Fortress wiki, in the order
they should be done and why. Each entry says what PS13 has, what the wiki
specifies, what is deliberately left out, and what the work touches. A port is
only started when its plan is checked against the code it edits.

Roadmap order: **PR 1 work orders** (#110) and **PR 2 work details** (#111)
landed as separate pull requests, with their own porting notes
([`df-work-orders.md`](df-work-orders.md), [`df-work-details.md`](df-work-details.md)).
**PR 3 skill rust**, **PR 4 personality**, **PR 8 syndromes** and **PR 9 cave
adaptation** landed together in #124, and **PR 5 needs and focus** (#129),
**PR 6 conversation-driven bonds and grudges** (#130) and **PR 7 interrogation
leads and the full justice tabs** (#131) landed as separate pull requests, each
with its own porting note. Every item has landed and is kept here for the
record.

---

## PR 3 - Skill rust and the two missing quality rules (landed in #124)

Landed in #124; the plan and what it delivered are in
[`df-skill-rust-quality.md`](df-skill-rust-quality.md).

Source: <https://dwarffortresswiki.org/index.php/Skill_rust>,
<https://dwarffortresswiki.org/index.php/Quality>.

**PS13 before.** Skills were data with eleven levels and XP thresholds
(`code/datums/skills/_skill.dm`, `code/__DEFINES/skills.dm`). Nothing decayed. Item
quality is grades 1-6 with DF's symbols and per-part materials
(`dwarfs/code/unsorted/stats.dm`, `apply_grade()`).

**Wiki rules to port.**

- An unused skill goes *rusty*, then *very rusty*, then loses a little XP for
  good. DF hides the level loss in game.
- A masterwork is capped at a **33.3% chance** however high the skill.
- A crafter's **preference** for the item or its material, and its **status
  penalties**, shift the effective skill away from the XP level, so quality is
  not a roll on the level alone.

**Out of scope.** DF's per-skill attribute tables and the soul attributes behind
them; PS13 has no attribute system to hang them on.

**Touches.** A rust pass on `SSfortress`, `adjust_experience`, the grade roll in
`basecrafter.dm`.

**Tests.** Rust advances on a timer and stops at the floor; a rusty dwarf crafts
worse; the masterwork cap holds over a seeded run of rolls.

---

## PR 4 - Personality facets (landed in #124)

Landed in #124; the plan and what it delivered are in
[`df-personality.md`](df-personality.md).

Source: <https://dwarffortresswiki.org/index.php/Personality_trait>,
<https://dwarffortresswiki.org/index.php/Personality_value>.

**PS13 before.** None. Thoughts were plain `mood_event`s with no personality behind
them.

**What landed** (`df-personality.md`). 50 facets and 33 values, species-biased,
generated from the dwarf's key by `/datum/personality_profile/New()` and read
with `get_facet()` / `get_value()`; `has_grudge_mismatch()` compares two
profiles on a facet marked grudge-forming.

**Wiki rules to port.**

- Each facet is 0-100, reported in seven levels, and the 40-60 range is neutral.
- Facets are **species-biased**: dwarves sit slightly above average on greed,
  goblins are capped low on altruism.
- Values (beliefs) are separate from facets and clash with them.

**This is the prerequisite** for PR 5 (needs) and PR 6 (grudges): both read
facets. Do it before either.

**Touches.** A `/datum/personality_facet` set on the species datum, a generator
seeded from the dwarf's ckey so a dwarf keeps the same personality across saves
(PS13 saves dwarves by ckey in `fortress_save.dm`).

**Tests.** Facets stay in 0-100 and their level names match the table; the same
ckey generates the same facets twice.

---

## PR 5 - Needs and focus (landed in #129)

Landed in #129; the plan and what it delivered are in
[`df-needs-focus.md`](df-needs-focus.md).

Source: <https://dwarffortresswiki.org/index.php/Needs>.

**PS13 today.** Stress exists (`dwarfs/code/modules/fortress/stress.dm`) and spoils
work one grade at 60 and breaks down at 80, but it is derived from a mood
component. There are no needs and no focus. Personality facets landed in #124
(`dwarfs/code/modules/fortress/personality.dm`, `get_facet()`), so a need's
weight can be set by a facet as the wiki specifies.

**Wiki rules to port.**

- A need has a **weight of 1, 2, 5 or 10**, set by facets, and refreshes to **400**
  when satisfied.
- **Focus is met over unmet need value**, 100% being neutral, and swings effective
  skill by **up to 50%** either way.
- Needs drive **personal work**: low priority work that a fortress order may
  cancel, and high priority work (praying to a deity) that it may not.
- Focus is **independent of mood**: you can be happy and unfocused.

**Why it fits PS13.** The skill economy already scales work by skill, so focus is
one multiplier on a number the codebase already computes. This is what makes
dwarves feel like individuals instead of mood gauges.

**Touches.** `stress.dm`, the AI's work ladder (needs come before fortress work),
a Needs tab on the dwarf's panel.

**Tests.** Focus maths against the wiki's status table; a satisfied need refreshes
to 400; high priority work survives a fortress order; focus changes craft grade.

---

## PR 6 - Conversation-driven bonds and grudges (landed in #130)

Landed in #130; the plan and what it delivered are in
[`df-bonds-grudges.md`](df-bonds-grudges.md).

Source: <https://dwarffortresswiki.org/index.php/Relationship>,
<https://dwarffortresswiki.org/index.php/Personality_trait>.

**PS13 today.** `dwarfs/code/modules/fortress/relationships.dm` bonds dwarves by
**standing near each other each tick**, from acquaintance up to kindred spirit,
twice as fast in a tavern. Personality profiles landed in #124 and already read a
grudge mismatch between two dwarves (`has_grudge_mismatch()` in
`personality.dm`), so the social conflict rule has facets to stand on.

**Wiki rules to port.**

- Bonds form from **spending time talking**, strongest within a migrant wave.
- Two dwarves form a **grudge** when one is above 60 and the other below 40 on a
  facet marked as grudge-forming. That single rule is DF's whole social conflict.
- Grief on death scales with the closeness of the bond.

**Why it fits PS13.** The bond ladder (acquaintance, friend, close friend,
kindred spirit, spouse; `relationships.dm`), the tavern bonus, migrant waves and
grief on death are already in place; only the input (conversation) and the
conflict rule are missing.

**Touches.** `relationships.dm`, `dwarf_ai_social`, the relationships report.

**Tests.** Talking advances a bond and standing still does not; the >60/<40 rule
makes a grudge and equal facets do not; grief scales by bond level.

---

## PR 7 - Interrogation leads and the full justice tabs (landed in #131)

Landed in #131; the plan and what it delivered are in
[`df-justice-interrogation.md`](df-justice-interrogation.md).

Source: <https://dwarffortresswiki.org/index.php/Justice>,
<https://dwarffortresswiki.org/index.php/Interrogation>,
<https://dwarffortresswiki.org/index.php/Intrigue>.

**PS13 today.** `dwarfs/code/modules/fortress/justice.dm` has open cases with
suspects and witnesses, a sheriff's judgment, chained sentences and cold cases.

**Wiki rules to port.**

- Interrogation yields **evidence and leads**: who to watch and who to question
  next, not a verdict.
- Villains corrupt residents through a **social-skill contest**, use
  **pseudonyms**, so names from an earlier interrogation may not identify them.
- The justice screen's tabs: open, closed, **cold**, **fortress guard**,
  **convicts**, **intelligence**.

**Out of scope.** The hammerer, executions and prison rooms.

**Touches.** `justice.dm`, a `_Justice.tsx` tab set.

**Tests.** An interrogation records a statement and adds a lead; pseudonyms keep
two names that resolve to one creature; a guard tab lists cases per guard.

---

## PR 8 - Syndromes as the one effect layer (landed in #124)

Landed in #124; the plan and what it delivered are in
[`df-syndromes.md`](df-syndromes.md). Inebriation was rebuilt on it as the first
affliction.

Source: <https://dwarffortresswiki.org/index.php/Syndrome>.

**PS13 before.** None. Venom, inebriation, werebeasts and vampires did not exist, and
each would otherwise be its own bespoke system.

**What landed** (`df-syndromes.md`). `/datum/syndrome` with staged effects,
transmission routes (contact, ingested, inhaled, injected), `SYN_IDENTIFIER`
merging on re-exposure, and inebriation rebuilt on the layer.

**Wiki rules to port.**

- A syndrome is a **bundle of timed effects**: short-term symptoms, long-term
  symptoms and chronic symptoms.
- DF builds most of its afflictions from it: venom, alcohol, mummy curses, the
  animated dead.

**Why it went last.** It is the data model that makes every later DF affliction
cheap, so it is worth doing properly, and nothing else on the roadmap depends on it.
It landed with inebriation rebuilt on it as proof.

**Touches.** A `/datum/syndrome` with timed effect stages, application on
injection and ingestion, and a stat panel entry.

**Tests.** Stages apply in order and expire; a chronic stage persists; a cured
syndrome removes every stage.

---

## PR 9 - Cave adaptation (landed in #124)

Landed in #124; the plan and what it delivered are in
[`df-cave-adaptation.md`](df-cave-adaptation.md).

Source: <https://dwarffortresswiki.org/index.php/Cave_adaptation>.

**PS13 before.** None. The underground and the surface had winter and growing
differences (`calendar.dm`, `winter_holds()`) but no effect on the dwarves
themselves.

**What landed** (`df-cave-adaptation.md`). Time underground accumulates a
cave-adaptation timer; sun exposure moves it from *irritated by the sun* to
*nauseated by the sun* and back again.

**Wiki rules to port.** Time underground makes a dwarf *irritated by the sun*, then
*nauseated by the sun*; only enduring the sun cures it; dwarves only.

**Why it is cheap.** `winter_holds()` already answers "is this underground", so the
port is a timer plus two mood events. It gives the underground/surface split teeth.

**Tests.** Time below accumulates; sun exposure on a nauseated dwarf applies the bad
thought and reduces the timer; no effect underground.

---

## Deliberately not ported

Recorded so nobody re-opens them:

- **Magma pistons and minecart physics**. Flowing water and magma, and pumps, were
  ported later: [water, magma and pumps](df-water-magma.md).
- **Legends mode, history, knowledge and art forms**: wants a persistent world
  graph; PS13's in-round chronicle is the deliberate substitute.
- **Adventurer mode**: a second game.
- **Burrows**: their use case is civilians running into sieges; PS13 dwarves are
  mob-driven and revisit this only after PR 2.
- **Aquifer, clothes layering, vermin, beekeeping, fishing**: difficulty knobs or
  flavour on systems already present.

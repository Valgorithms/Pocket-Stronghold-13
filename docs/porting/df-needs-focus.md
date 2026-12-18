# Porting Dwarf Fortress personality needs and focus

Source: <https://dwarffortresswiki.org/index.php/Personality_need> (the Needs page).

## What PS13 had

Stress (`stress.dm`), derived from the mood component's sanity: it raises the
grade penalty and can cause a breakdown. There were no needs and no focus.
Personality facets landed in #124 (`personality.dm`), so a need's weight can be
set by a facet as the wiki specifies.

## What this port takes

### Needs

Each `/datum/personality_need` registered by `personality_needs()` has a weight
of 1, 2, 5 or 10 set by a personality facet (or a fixed weight for praying):

| Need | Facet | Default weight | Priority |
| --- | --- | --- | --- |
| Pray (`NEED_PRAY`) | fixed | 5 | high |
| Social (`NEED_SOCIAL`) | `FACET_GREGARIOUSNESS` | 1 | low |
| Drink (`NEED_DRINK`) | `FACET_IMMODERATION` | 2 | low |
| Craft (`NEED_CRAFT`) | `FACET_ART_INCLINED` | 2 | low |
| Learn (`NEED_LEARN`) | `FACET_CURIOUS` | 1 | low |
| Martial (`NEED_MARTIAL`) | `FACET_VIOLENT` | 2 | low |
| Eat well (`NEED_EAT_WELL`) | `FACET_IMMODERATION` | 2 | low |
| Create (`NEED_CREATE`) | `FACET_ART_INCLINED` | 1 | low |
| Take it easy (`NEED_TAKE_IT_EASY`) | `FACET_ACTIVITY_LEVEL` | 1 | low |

A facet score of 0-39 is weight 1, 40-60 weight 2, 61-90 weight 5 and 91-100
weight 10. A satisfied need sits at `NEED_VALUE_MAX` (400); satisfying one
refreshes it to 400 whatever it was, matching DF. Needs drift down once per
`SSfortress` tick (30 seconds = 0.5 fortress minutes) by
`(400 - NEED_DISTRACTED_THRESHOLD) / (NEED_WEIGHT_1_DRAIN_MINUTES / weight)`, so
a weight-1 need takes two fortress years to fall from satisfied to the floor and
a weight-10 need three months, matching DF's guidance ("fulfil every two years
at level 1, every year at level 2, every six months at level 5, every three
months at level 10"). Sleeping offline dwarves (`FORTRESS_ASLEEP_TRAIT`) and dead
dwarves are skipped.

Need values map to DF's fulfillment descriptors in `need_value_word()` (400-300
Unfettered, 299-200 Level-headed, 199-100 Untroubled, -999 Not distracted,
-9,999 Unfocused, -99,999 Distracted, below that Badly distracted).

Needs are satisfied at the natural points: praying (`pray()`), company in a
furnished tavern, drinking alcohol (`dwarf.dm`), crafting a recipe
(`roll_craft_grade()`), gaining a skill rank (learning, and martial practice for
the melee/ranged skills) and eating a dish with an `ate_meal` mood event.
Satisfying a need that had dropped below half sends a small good thought.

### Focus

`need_focus()` is the ratio of met (non-negative) over unmet (negative) need
value, 100% neutral, clamped 0-140%. With nothing unmet the ratio has no
denominator and the dwarf reads neutral (Untroubled), so a fresh dwarf's
working defaults are unchanged. `focus_words()` follows DF's table: 140%+ Very
focused, 120-139 Quite focused, 101-119 Focused, 100 Untroubled, 81-99
Unfocused, 61-80 Distracted, 60- Badly distracted.

`focus_skill_multiplier()` is `1 + (focus - 100) / 100 * 0.5`, clamped to
0.5-1.5, and is applied in `get_effective_skill_level()` and
`quality_points_for()` (item_quality.dm). So focus swings effective skill by up
to 50% either way and changes the quality of what a dwarf makes, as the wiki
specifies. Focus is independent of mood: it is computed from needs alone.

Deliberate simplifications:

- Needs met by the dwarf's own work (crafting, learning, martial practice, a
  good meal) are recorded when the action happens rather than as separate
  on-map "activity" objects.
- The AI's personal work is two rungs in the dwarf AI ladder: a high-priority
  need (praying) goes ahead of work and is not cancelled for a fortress order,
  while a low-priority one is only tried once there is no work to do. Needs with
  nowhere to be met just drift.

### Where it shows

The Status tab lists the dwarf's focus line and one line per need
(`needs_status_lines()`). Values are kept by fortress key in
`GLOB.fortress.dwarf_needs` and saved in `fortress.json` (`dwarf_needs`).

## Files

| File | Change |
| --- | --- |
| `code/__DEFINES/needs.dm` | New: need ids, weights, value bounds, focus thresholds and drain constants |
| `dwarfs/code/modules/fortress/needs.dm` | New: `/datum/personality_need`, `personality_needs()`, need values, focus maths, status lines, AI personal-work rungs, save hooks |
| `dwarfs/code/modules/fortress/item_quality.dm` | Apply the focus multiplier in `get_effective_skill_level()` and `quality_points_for()`; header comment |
| `dwarfs/code/modules/fortress/fortress_state.dm` | Call `check_needs()` in `SSfortress` |
| `dwarfs/code/modules/fortress/fortress_save.dm` | Save and restore `dwarf_needs` |
| `dwarfs/code/modules/fortress/locations.dm` | Satisfy praying, social and take-it-easy needs |
| `dwarfs/code/unsorted/dwarf.dm` | Satisfy the drink need on alcohol |
| `dwarfs/code/structures/basecrafter.dm` | Satisfy the craft and create needs when crafting |
| `code/game/objects/items/food/_food.dm` | Satisfy the eat-well need on a good meal |
| `code/modules/mob/skills.dm` | Notify needs on a skill rank gain |
| `code/modules/mob/living/carbon/human/human.dm` | Focus and needs on the Status tab for dwarves |
| `dwarfs/code/modules/dwarf_ai/dwarf_ai.dm` | Personal-work rungs in the AI ladder |
| `code/modules/unit_tests/fortress_needs.dm` | New: unit tests for weights, refresh, focus maths, skill swing, status tab and save |
| `code/modules/unit_tests/_unit_tests.dm` | Include `fortress_needs.dm` |
| `tgstation.dme` | Include `code\__DEFINES\needs.dm` and `dwarfs\code\modules\fortress\needs.dm` |

## Verification

- `DreamMaker tgstation.dme` (BYOND 516.1690): 0 errors, 0 warnings.

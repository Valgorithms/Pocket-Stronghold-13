# Porting Dwarf Fortress skill rust and item quality rules

Source: <https://dwarffortresswiki.org/index.php/Skill> (Skill rust and Skill penalties),
<https://dwarffortresswiki.org/index.php/Item_quality>, <https://dwarffortresswiki.org/index.php/Preference>.

## What PS13 had

Skills were experience-only: they never decayed. Craft quality came from the
carpentry and tailoring minigames or from the highest grade of the parts, and
the recipes without a minigame (most tailoring and carpentry recipes) always
came out at grade 1. Stress could knock one or two grades off afterwards, but
skill, preferences and status ailments never entered the grade.

## What this port takes

### Skill rust

Each `/datum/skill` now keeps the four `SKILL_RATE` counters:

- `unused_counter`: +1 per fortress day unused; resets at 8 and increments `rust_counter`.
- `rust_counter`: resets at 16, adds a rust layer (up to 6) and increments `demotion_counter`.
- `demotion_counter`: resets at 16 and lowers the skill by one level for good.

A fortress day is a 336th of a DF year, mapped to `CARAVAN_YEAR_MINUTES`, so the
timings match the wiki's "4.5 months to rust, 2.25 years to max rust, 6 years
before level loss". `SSfortress` runs `check_skill_rust()` every half minute.

Using a skill calls `adjust_experience`, which resets the unused counter,
decrements the rust and demotion counters, and wears rust off: 50% of the
gained experience (rounded down, plus 1) is lost, and 10% of that (rounded
down, plus 1) removes rust layers; if that would remove more layers than the
skill had, there is no experience loss. A demotion leaves the skill one point
below the old level's threshold, as the wiki's XP note describes.

The skill list appends `(rusty)` or `(very rusty)` when the layer count reaches
half or three quarters of the skill level (very rusty only from level 4 up).
Rust state is saved with the dwarf; old numeric skill records still load.
Demotion stops at the lowest level with zero experience. Offline parked dwarves
(`FORTRESS_ASLEEP_TRAIT`) are skipped while their players are away, consistent
with cave adaptation.

### Item quality

`roll_item_quality()` implements the DF points roll for recipes whose result
is not decided by a minigame:

1. effective level = skill level times the status-penalty multiplier;
2. points = `rand(0..10)` + two rolls of `rand(0..(level * 5) / 2)`;
3. status penalties are applied to the points again;
4. `+10` for a liked item type and `+10` for a liked material;
5. grade brackets 0-21 / 22-29 / 30-34 / 35-44 / 45-54 / 55+;
6. at 55+ points, one chance in three is a masterwork (grade 6), otherwise
   exceptional (grade 5).

Status penalties follow the wiki's Skill penalties table with PS13's existing
conditions: starving and dehydrated -50% each, blind -75%, stunned, dizzy and
very drowsy -50% each, stamina loss -25% to -75%. They compound
multiplicatively and apply to both the effective level and the points roll.

Preferences are generated deterministically from the dwarf's fortress key: one
item type, one metal, one stone or wood, and one cloth or leather. They are
shipped on the human datum, shown when examining the dwarf, and matching an
item and a material adds the two +10 bonuses.

Carpentry and tailoring minigames keep their own grade; workbench recipes keep
the highest part grade. Stress keeps its own grade penalty in `stress.dm`.

Out of scope (as in the roadmap):

- per-skill attributes and soul attributes,
- focus/needs (a later roadmap port),
- luck/curses (syndromes are a later roadmap port),
- minigame quality (the minigame already grades the player's execution).

## Bugs fixed along the way

- `set_experience` passed the old *experience* as the old level to
  `adjust_experience`, so level-up/down messages and level loss were wrong.
- `set_level` added the level threshold difference to the current experience
  instead of setting the skill to the requested level's threshold.
- Carpenter and tailor recipes without a minigame had no quality roll at all
  and always produced grade 1; they now use the DF roll.

## Files

| File | Change |
| --- | --- |
| `code/__DEFINES/skills.dm` | Rust caps and quality roll constants |
| `code/datums/skills/_skill.dm` | Rust counters, `rust_label()`, `decay_one_day()`, `demote_one_level()` |
| `code/modules/mob/skills.dm` | Rust on experience gain, `set_experience`/`set_level` fixes, rust label in skill list |
| `dwarfs/code/modules/fortress/skill_rust.dm` | New: daily rust pass, save/load |
| `dwarfs/code/modules/fortress/item_quality.dm` | New: status penalties, preferences, quality roll, masterwork cap |
| `dwarfs/code/modules/fortress/fortress_save.dm` | Save/load rust counters and fortress day |
| `dwarfs/code/modules/fortress/fortress_state.dm` | Run the rust pass from `SSfortress` |
| `dwarfs/code/structures/basecrafter.dm` | Use the quality roll for non-minigame recipes |
| `code/modules/mob/living/carbon/human/examine.dm` | Show a dwarf's preferences |
| `code/modules/unit_tests/fortress_skill_rust.dm` | Tests |

## Verification

- `DreamMaker tgstation.dme` with BYOND 516.1690: 0 errors, 0 warnings.
- `dreamchecker` suite 1.11: 0 diagnostics.
- Integration suite (`-DCIBUILDING`, `_maps/df_small.json`): all 106 unit tests
  pass, including `skill_rust`, `skill_rust_save` and `item_quality`.

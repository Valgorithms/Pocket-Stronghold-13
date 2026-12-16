# Porting Dwarf Fortress work details (labors)

Source: <https://dwarffortresswiki.org/index.php/Labor>, <https://dwarffortresswiki.org/index.php/Hauling>.

## What PS13 has today

A dwarf the AI runs picks its work from a fixed ladder in
`dwarfs/code/modules/dwarf_ai/dwarf_ai.dm` and `dwarf_hauling.dm`:

```
threat -> hospital -> drink -> eat -> squad duty -> social -> work -> social -> wander
work:  workshop orders -> designations (dig/fell) -> farming -> hauling -> tidying
```

Every unplayed dwarf runs that same ladder. A player cannot say "this dwarf only
farms", so a fortress with forty dwarves is forty copies of the same worker.

## What DF adds

DF separates two things PS13 conflates:

- **Skill** is proficiency: how well a dwarf does a job. PS13 has this.
- **Labor** is permission: whether a dwarf may do that kind of job at all.

Dwarves are grouped into **work details**, and each detail is assigned in one of
three ways:

| Mode | Meaning |
| --- | --- |
| Only selected do this | The detail applies to the citizens ticked for it. |
| Everybody does this | Everyone in the fortress may do it. |
| Nobody does this | Everyone is banned from it, including dwarves ticked elsewhere. |

DF is explicit that *Nobody* **overrides** permission given by other details,
and that tick marks belonging to a suspended detail show as paused rather than
being cleared, so restoring the mode restores them.

There is also a **Labor menu** (the work details tab), **standing orders**
fortress-wide switches over hauling, and a **specialization** marker that keeps a
dwarf on its own detail.

## What this port takes

- Seven **labors** in PS13's own idiom: workshop work, dig and fell, farming,
  hauling, tidying, and socialising.
- **Work details** with the three-way mode above, and the override rule.
- **Work orders** on the fortress that stand above the defaults:
  1. a working dwarf may not be given an order (a player's dwarf is theirs),
  2. a named detail beats the default,
  3. per-dwarf overrides beat a named detail,
  4. the default applies to everyone else.
- A **work detail verb** where the leader, the manager, or anyone while there is
  no living leader sets the mode, names a detail and ticks its members.
- A dwarf that may not do a kind of work **skips it and moves on down the
  ladder** rather than standing idle, so a farmer will haul if it may.

Out of scope: DF's per-labour grid of ~40 labors (PS13 has 7 kinds of work, so
the grid would be empty cells), standing-orders kitchen and stone-use tabs
(nothing to toggle yet), and the labor menu's profession columns (PS13 dwarves
have an embark profession, but no profession-to-labor mapping).

## Semantics

```
can_work_labor(H, labor):
  if H.client and not AI-running           -> TRUE   (players do their own work)
  if H.labor_overrides has labor           -> that value
  if a named detail applies to H           -> that detail may do it, minus bans
  if the default detail is assigned        -> the default detail's rule
  -> TRUE                                            (a fresh fortress works as before)
```

The mode rules apply to a single detail:

- `Nobody` refuses, no matter who is ticked.
- `Everybody` allows.
- `Only selected` allows the ticked citizens and nobody else.

A **named detail** applies to a dwarf when the dwarf is ticked into it.

Because the default mode is *Everybody* and a dwarf with no orders works, **a
fortress that never opens the verb behaves exactly as it does today**. That
matters: this is a control, not a change to the AI's balance.

## Files

| File | Change |
| --- | --- |
| `code/__DEFINES/fortress.dm` | Labor names, detail modes |
| `dwarfs/code/modules/fortress/work_details.dm` | New: `/datum/work_detail`, the assignment rules, saving, the verb |
| `dwarfs/code/modules/dwarf_ai/dwarf_ai.dm` | `can_work_labor()`, gate each rung of the ladder |
| `dwarfs/code/modules/dwarf_ai/dwarf_hauling.dm` | Gate workshop, labour, farming, hauling and tidying |
| `dwarfs/code/modules/fortress/fortress_save.dm` | Save and load details and overrides |
| `code/modules/unit_tests/fortress_work_details.dm` | Tests |

## Tests

- a detail in *Nobody* mode refuses everyone, even a ticked dwarf,
- a detail in *Everybody* mode allows everyone,
- *Only selected* allows only the ticked dwarf,
- a per-dwarf override beats a detail,
- a player's dwarf keeps its own work,
- a fortress with no details lets every dwarf do every labor, as today,
- details and overrides survive a save and load.

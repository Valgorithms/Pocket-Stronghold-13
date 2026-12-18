# Porting Dwarf Fortress conversation-driven bonds and grudges

Source: <https://dwarffortresswiki.org/index.php/Relationship>,
<https://dwarffortresswiki.org/index.php/Personality_trait>.

## What PS13 had

`relationships.dm` bonded two dwarves simply by standing near each other each
half minute (within `RELATIONSHIP_RANGE`, on the same storey, awake), twice as
fast in a tavern, from acquaintance up to kindred spirit, with marriage,
friends-near thoughts and grief on death. Personality profiles landed in #124
with `has_grudge_mismatch()` and `get_grudge_facets()` ready, but nothing formed
grudges.

## What this port takes

### Talking grows bonds

Bonds now come from talking, not proximity. `fortress_chat(A, B, max_dist)`
checks that both are living dwarves on the same storey within `CHAT_RANGE` (one
tile) - or `RELATIONSHIP_RANGE` for tavern company - and:

- talks normally: +1 bond;
- doubles for the same migrant wave: a dwarf carries `fortress_wave`
  (`"embark"` for the starting seven, `"wave-<world.time>"` for a migrant
  wave), and two dwarves of one wave get +2, so the strongest bonds form inside
  a wave as in DF;
- doubles again when both are in a furnished tavern: +2 (or +4 with the wave).

A chat sends the `/datum/mood_event/chatted` good thought. Just standing near
someone no longer grows a bond; `check_relationships()` now only gives the
friends-near thought and lets the company in a furnished tavern chat with each
other. The dwarf AI's social rung chats idle dwarves with a neighbour on the
same or an adjacent tile once there is nowhere to go, and the Relationships
verb (IC tab) gains a `Talk to someone` choice for players.

### Grudges

When two dwarves talk who clash on a grudge-forming facet - one above 60 and the
other below 40, via `personality_profile.get_grudge_facets()` - they form a
grudge instead of a bond (`add_grudge()`, saved as `grudges` in `fortress.json`
via `relationships_save_record()`). A grudge comes before any friendship in
`relationship_words()`: talking to a grudge gives a bad thought
(`grudge_talk`), not a bond, and further chat does not repair it. The first
grudge adds `/datum/mood_event/new_grudge` and a chronicle line, and the death
of a grudgee gives the small `/datum/mood_event/grief/grudge` thought. Grudges
show in the Relationships report.

Equal or neutral facets do not form a grudge: the clash rule is DF's >60 vs <40
on the facets marked grudge-forming.

### Kept

- Friends nearby still give a good thought.
- Grief still scales with the bond: spouse (-8, 40 minutes), close friend or
  kindred spirit (-5), friend (-3), pet (-2), grudge (-2); a dwarf with a
  lower connection does not grieve.
- Kindred spirits can still marry; bonds, marriages and now grudges save with
  the fortress.

Out of scope (not required by the roadmap): lovers, romance, children and
family relations, opinion variables (trust/love/hate), and forgetting of
passing acquaintances.

## Files

| File | Change |
| --- | --- |
| `dwarfs/code/modules/fortress/relationships.dm` | Add `fortress_wave`, `grudges`, `has_grudge()`, `add_grudge()`, `fortress_chat()`; `check_relationships()` only cheers friends and chats tavern company; grudge in `relationship_words()`, the report, grief, save/load; `Talk to someone` verb choice; mood events |
| `dwarfs/code/modules/dwarf_ai/dwarf_social.dm` | An idle dwarf with nowhere to go chats with a neighbour |
| `dwarfs/code/modules/lobby/embark_plan.dm` | `embark_make_dwarf()` sets `fortress_wave` from the plan or `"embark"` |
| `dwarfs/code/modules/fortress/home_civ.dm` | `send_migrants()` gives a wave one shared wave id |
| `code/modules/unit_tests/fortress_relationships.dm` | Update: standing still does not bond, talking does, wave and tavern doubles, >60/<40 grudge and equal facets, grief and grudge save |
| `code/modules/unit_tests/fortress_dwarf_social.dm` | Tavern conversation now grows the bond fourfold (same wave, in a tavern) |
| `docs/porting/df-bonds-grudges.md` | New: this note |

## Verification

- `DreamMaker tgstation.dme` (BYOND 516.1690): 0 errors, 0 warnings.
- `DreamMaker` with `-DCIBUILDING` (unit tests compiled): 0 errors, 0 warnings.

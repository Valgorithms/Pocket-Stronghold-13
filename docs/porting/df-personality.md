# Porting Dwarf Fortress personality facets and values

Source: <https://dwarffortresswiki.org/index.php/Personality_trait>,
<https://dwarffortresswiki.org/index.php/Personality_value>.

## What PS13 had

Nothing: thoughts were plain `/datum/mood_event`s with no underlying personality
traits, beliefs, species biases, or facet-value conflicts.

## What this port takes

### Personality facets

All 50 Dwarf Fortress personality facet tokens (`FACET_LOVE_PROPENSITY` through
`FACET_ART_INCLINED` in `code/__DEFINES/personality.dm`) are registered as
`/datum/personality_facet` definitions in `personality_facet_registry()`.

Each facet is an integer in `0-100` mapped to DF's seven-level reporting table:

| Range | Probability | Level |
| --- | --- | --- |
| 91-100 | 0.4% | Highest |
| 76-90 | 2% | Very High |
| 61-75 | 8.5% | High |
| 40-60 | 78% | Neutral (no report) |
| 25-39 | 8.5% | Low |
| 10-24 | 2% | Very Low |
| 0-9 | 0.4% | Lowest |

The 40-60 Neutral band returns `null` from `report()` and `personality_facet_report()`,
matching DF's no-report rule. The 24 grudge-forming facets marked with `†` on the
wiki set `grudge_forming = TRUE`, and `has_grudge_mismatch()` / `get_grudge_facets()`
implement the `>60` vs `<40` comparison ready for PR 6 (bonds and grudges).

### Personality values and conflicts

All 33 Dwarf Fortress value tokens (`VALUE_LAW` through `VALUE_KNOWLEDGE`) are
registered separately as `/datum/personality_value` definitions in
`personality_value_registry()` (keeping `FACET_PERSEVERANCE` and
`VALUE_PERSEVERANCE` distinct).

Each value is an integer in `-50..+50` mapped to DF's seven-level table:

| Range | Probability | Level |
| --- | --- | --- |
| +41 to +50 | 0.4% | Absolutism |
| +26 to +40 | 2% | Very positive |
| +11 to +25 | 8.5% | Positive |
| -10 to +10 | 78% | Neutral (no report) |
| -25 to -11 | 8.5% | Negative |
| -40 to -26 | 2% | Very negative |
| -50 to -41 | 0.4% | Abhorrence |

The 19 wiki-documented facet-value conflict pairs are stored on each facet's
`conflicts` map with explicit polarity (`FACET_CONFLICT_OPPOSITE` such as low
`LOVE_PROPENSITY` vs positive `ROMANCE`, or `FACET_CONFLICT_SAME` such as high
`IMMODERATION` vs positive `SELF_CONTROL` and high `DUTIFULNESS` vs positive
`INDEPENDENCE`). Neutral facets (40-60) and neutral values (-10..+10) never clash.

### Species biases and deterministic seeding

`/datum/species` carries `personality_facet_biases` and `personality_value_biases`,
exposed as species-specialized `/datum/personality_facet` and `/datum/personality_value`
datums via `get_personality_facet()` / `get_personality_value()`:

- `/datum/species` (and `/datum/species/human`): neutral defaults (`0/50/100` for facets,
  `-50/0/+50` for values).
- `/datum/species/dwarf`: `FACET_GREED` biased to `0/55/100` (median 55), and cultural
  `VALUE_CRAFTSMANSHIP` biased to `-50/+30/+50`.
- `/datum/species/goblin`: `FACET_ALTRUISM` biased to `0/25/50` (median 25, capped at 50),
  and cultural `VALUE_FAIRNESS` and `VALUE_SACRIFICE` biased to `-50/-30/+50`.

`generate_personality(key, species_or_type)` hashes `[key]:facet:[token]` and
`[key]:value:[token]` with `md5()` into DF's seven-tier distribution scaled around
the species' `(min, median, max)`. The base 0.4 / 2 / 8.5 / 78.2 / 8.5 / 2 / 0.4%
table applies directly to unbiased traits (`0/50/100` and `-50/0/+50`); when a
species shifts a trait's median or cap (such as dwarf `GREED` at `0/55/100` or
goblin `ALTRUISM` at `0/25/50`), the rolled distribution shifts around that
species median so reported-level frequencies skew accordingly.

`ensure_personality()` (and PR 3's `ensure_dwarf_preferences()`) seed from
`fortress_identity_key(src)`, which locks a stable `fortress_uid` on the dwarf
(initialized from `ckey`/`fortress_owner` if owned at creation, or a generated
id if unclaimed) and persists `"uid"` unconditionally in `fortress_save.dm`. That
keeps both personality and crafting preferences unchanged when an unclaimed dwarf
is later claimed by a player, while leaving `fortress_member_key()` unchanged
for ownership and quotas.

Examining a dwarf lists up to three notable non-neutral overview traits via a
`COMSIG_PARENT_EXAMINE` handler registered on `/datum/species/dwarf`, ranked by
distance from the species' median for each facet.

Out of scope (deferred to later roadmap PRs):

- Needs and focus weights derived from facets/values (PR 5),
- Conversation-driven bonds and grudge formation (PR 6),
- Memory-driven drift of facets and values over time.

## Files

| File | Change |
| --- | --- |
| `code/__DEFINES/personality.dm` | New: 50 facet tokens, 33 value tokens, 7-level tables, conflict/bias defines |
| `dwarfs/code/modules/fortress/personality.dm` | New: `/datum/personality_facet`, `/datum/personality_value`, `/datum/personality_profile`, registries, species helpers, deterministic generator |
| `dwarfs/code/modules/fortress/job_board.dm` | Add `fortress_identity_key()` for stable per-dwarf identity across claiming |
| `dwarfs/code/modules/fortress/item_quality.dm` | Seed `ensure_dwarf_preferences()` from `fortress_identity_key()` |
| `dwarfs/code/modules/fortress/fortress_save.dm` | Persist `uid` unconditionally on saved dwarves |
| `dwarfs/code/unsorted/dwarf.dm` | Dwarf facet/value biases (`GREED` median 55, `CRAFTSMANSHIP`) and examine summary signal |
| `dwarfs/code/unsorted/goblin.dm` | Goblin facet/value biases (`ALTRUISM` median 25 cap 50, `FAIRNESS`, `SACRIFICE`) |
| `code/modules/unit_tests/fortress_personality.dm` | New: unit tests for bounds, 7-level tables, species biases, conflicts, determinism, and save persistence |
| `code/modules/unit_tests/_unit_tests.dm` | Include `fortress_personality.dm` |
| `tgstation.dme` | Include `code\__DEFINES\personality.dm` and `dwarfs\code\modules\fortress\personality.dm` |

## Verification

- `DreamMaker tgstation.dme` (BYOND 516.1690): 0 errors, 0 warnings.
- `DreamMaker -DCIBUILDING tgstation.dme`: 0 errors, 0 warnings.
- `~/dreamchecker`: 0 diagnostics.

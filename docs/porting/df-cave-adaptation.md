# Porting Dwarf Fortress cave adaptation

Source: <https://dwarffortresswiki.org/index.php/Cave_adaptation>.

## What PS13 had

Nothing: `calendar.dm` distinguished surface and underground for winter water
freezing and crop growth (`winter_holds()`), but spending long stretches
underground had no effect on dwarves themselves.

## What this port takes

### Surface and underground helpers

`calendar.dm` now provides `is_on_surface(atom/A)` and `is_underground(atom/A)`,
and `winter_holds(atom/A)` delegates its spatial check to `is_on_surface(A)`:

- On a storey map (`storey_map()`): `T.z == GLOB.surface_z` with
  `!STOREY_IS_ROCK(storey_of(A))` is on the surface; `STOREY_IS_ROCK(storey_of(A))`
  is underground.
- On a z-level map: `T.z >= GLOB.surface_z` is on the surface; `T.z < GLOB.surface_z`
  is underground.

Unlike `winter_holds()`, `is_on_surface()` holds in all four seasons, so sunlight
affects cave-adapted dwarves year-round.

### Accumulation, stages, and sunlight cure

Cave adaptation is gated by `/datum/species/var/cave_adapts` (`TRUE` on
`/datum/species/dwarf`, `FALSE` on humans, goblins, and other species). Each
`/mob/living/carbon/human` tracks `cave_adaptation` in fortress minutes.
`SSfortress` calls `GLOB.fortress.check_cave_adaptation()` every 30 seconds,
which advances dwarves by the elapsed delta of `caravan_minutes` since
`cave_adaptation_minute` (persisted in `fortress.json`, defaulting to
`caravan_minutes` on legacy saves so reloads never double-count). When the
fortress is paused (no one playing and `caravan_minutes` is not advancing),
cave adaptation does not accumulate.

Thresholds scale DF's 1-year / 1.5-year / ~2-year (403,200 / 604,800 / 800,000
DF tick) values to `CARAVAN_YEAR_MINUTES`:

| Accumulated time underground | Stage | Effect on surface sunlight |
| --- | --- | --- |
| `< CARAVAN_YEAR_MINUTES` (< 1 year) | None | None; timer pauses on the surface |
| `>= CARAVAN_YEAR_MINUTES` (1 to < 1.5 years) | Irritated (`CAVE_ADAPTATION_STAGE_IRRITATED`) | Dizziness, minor fatigue, `/datum/mood_event/cave_adaptation_irritated` (-3 mood), timer resets to 0 |
| `>= CARAVAN_YEAR_MINUTES * 1.5` (1.5+ years) | Nauseated (`CAVE_ADAPTATION_STAGE_NAUSEATED`) | Dizziness, fatigue, profuse vomiting (`vomit(stun = TRUE)`), `/datum/mood_event/cave_adaptation_nauseated` (-6 mood), timer resets to 0 |

Accumulation caps at `CAVE_ADAPTATION_MAX_MINUTES` (`CARAVAN_YEAR_MINUTES * 2`).
While underground, cave adaptation causes no negative effects and never decreases;
only enduring sunlight on the surface cures it. Sleeping offline dwarves
(`FORTRESS_ASLEEP_TRAIT`) and dead dwarves are skipped.

Examining an adapted dwarf reports their stage via `/datum/species/dwarf`'s
`COMSIG_PARENT_EXAMINE` handler, and `cave_adaptation` is saved and restored with
the dwarf in `fortress_save.dm`.

Out of scope and deliberate simplifications:

- Deterministic surface trigger: in DF, an adapted dwarf outside has a 1/1000
  chance per tick (averaging ~10 seconds at 100 ticks/sec) of suffering sun
  sickness and being cured. Because `SSfortress` ticks every 30 seconds, PS13
  triggers sun sickness deterministically on the next elapsed surface play tick
  once adapted, keeping behavior predictable for players and unit tests.
- Indoor vs outdoor sunlit tile light-tracking (PS13 has no DF tile `Light`/`Dark`
  roof-removal attribute; surface tiles are sunlit and underground/rock-storey
  tiles are dark),
- Rain/snow suppression of sunlight (PS13's calendar has no rain or snow weather).

## Files

| File | Change |
| --- | --- |
| `code/__DEFINES/cave_adaptation.dm` | New: stage, threshold, mood, and symptom defines |
| `dwarfs/code/modules/fortress/calendar.dm` | Add `is_on_surface()` and `is_underground()`; reuse in `winter_holds()` |
| `dwarfs/code/modules/fortress/cave_adaptation.dm` | New: `cave_adapts`, `cave_adaptation` timer/stage/cure procs, `check_cave_adaptation()`, mood events |
| `dwarfs/code/modules/fortress/fortress_state.dm` | Call `fort.check_cave_adaptation()` in `SSfortress` |
| `dwarfs/code/modules/fortress/fortress_save.dm` | Save and restore `cave_adaptation` on dwarves and `cave_adaptation_minute` on fortress state |
| `dwarfs/code/unsorted/dwarf.dm` | Enable `cave_adapts = TRUE`, reset on species loss, report stage on examine |
| `code/modules/unit_tests/fortress_cave_adaptation.dm` | New: unit tests for accumulation, species gate, underground safety, sun cure, examine, and save persistence |
| `code/modules/unit_tests/_unit_tests.dm` | Include `fortress_cave_adaptation.dm` |
| `tgstation.dme` | Include `code\__DEFINES\cave_adaptation.dm` and `dwarfs\code\modules\fortress\cave_adaptation.dm` |

## Verification

- `DreamMaker tgstation.dme` (BYOND 516.1690): 0 errors, 0 warnings.
- `DreamMaker -DCIBUILDING tgstation.dme`: 0 errors, 0 warnings.
- `~/dreamchecker`: 0 diagnostics.

# Porting Dwarf Fortress syndromes

Source: <https://dwarffortresswiki.org/index.php/Syndrome>.

## What PS13 had

There was no shared affliction layer. Venom, curses and transformations would each
have needed their own timer and mob bookkeeping, and inebriation was a loop in
`/mob/living/carbon/handle_status_effects()` reading the `drunkenness` number
directly.

## What this port takes

### Syndrome data model

A `/datum/syndrome` is a named bundle of timed stages:

- `transmission_routes`: `SYNDROME_ROUTE_CONTACT`, `SYNDROME_ROUTE_INGESTED`,
  `SYNDROME_ROUTE_INHALED` and `SYNDROME_ROUTE_INJECTED` (DF's `SYN_CONTACT`,
  `SYN_INGESTED`, `SYN_INHALED` and `SYN_INJECTED` tokens).
- `stages`: a list of `/datum/syndrome_stage` prototypes. Each stage has an
  `effect_type` (`/datum/syndrome_effect`), a `delay` before it begins and a
  `duration`; `SYNDROME_STAGE_CHRONIC` means it lasts until the syndrome is
  cured. Stages run in delay order.
- `identifier`, `concentration_added` and `max_concentration`: DF's
  `SYN_IDENTIFIER` / `SYN_CONCENTRATION_ADDED`. A second exposure with the same
  identifier merges into the active syndrome instead of creating a second entry.
  It adds concentration capped by the incoming exposure's `max_concentration`
  when set, refreshes running timed stages, restarts expired stages, and leaves
  pending stage delay countdowns untouched. Initial concentration is clamped to
  the syndrome's cap.

Each mob has a lazily created `active_syndromes` list. `/mob/living/proc/apply_syndrome()`
creates an `/datum/active_syndrome`, `/mob/living/proc/process_syndromes()`
ticks each stage's own delay/duration timer from `Life()` with delta time, and
`/mob/living/proc/cure_syndrome()` ends the active syndrome and every running or
pending stage of its effects. Application starts due stages without ticking
their effects; `on_tick` only runs when a positive `delta_time` is passed.
Finishing or curing releases the syndrome's stage records and definition, and
full heal cures active syndromes. A coarse tick gives a stage only the time it was
actually active, capped at its start and expiry, so a short timed stage still
receives an `on_tick` even when it starts and ends within one coarse tick. An
effect's `on_start`, `on_tick` and `on_end` procs are the only hooks an affliction
implements.

Syndromes enter the mob through reagent exposure as well as direct calls.
`/datum/reagent/var/transmitted_syndromes` (lazily created) lists the syndrome
type paths a reagent carries; `/datum/reagent/proc/expose_mob()` maps the
exposure method (`TOUCH`/`PATCH`, `INGEST`, `VAPOR`, `INJECT`) onto the
transmission route flags and applies only those syndromes whose routes match,
skipping zero-volume exposures and rejecting non-matching routes before
instantiating the syndrome.

The status tab shows `Afflictions: ...` while any unfinished syndrome is active.

### Inebriation rebuilt on syndromes

`/datum/syndrome/inebriation` is the proof affliction. All alcoholic
`/datum/reagent/consumable/ethanol` reagents carry it, while non-alcoholic young
alcohol clears the inherited transmission list; its routes are ingestion and
injection. It has three stages, mirroring the old drunkenness thresholds:

- **Euphoria** (delay 0, chronic): decays `drunkenness`, applies the drunk mood
  event, slurring, the drunk alert and sound environment, and ends the syndrome
  when the mob is sober and has no ethanol left.
- **Dizziness and nausea** (10 seconds delay, chronic): confusion, `Dizzy` and
  vomiting at the existing drunkenness thresholds while the syndrome lasts.
- **Blackout and breathing trouble** (20 seconds delay, chronic): blurry vision,
  toxin and brain damage, and the fatal dose at the old thresholds while the
  syndrome lasts.

All three stages are chronic so the symptom stages cannot expire while the mob is
still drunk; the euphoria stage ends the whole syndrome once it has sobered and
no ethanol remains. `drunkenness` remains the public meter, so tackling, examining
and sleeping still work unchanged. A life tick with `drunkenness > 0` set directly
reapplies the syndrome, and curing inebriation or using `fully_heal()` sobers the
mob and clears the syndrome. The old threshold block in
`code/modules/mob/living/carbon/life.dm` is replaced by this syndrome.

Out of scope (as in the roadmap): DF's exact concentration dilution by species
(`SYNDROME_DILUTION_FACTOR`), resistable/tolerance memory, body-part-localised
tissue effects, and the supernatural special effects (vampirism, werebeasts,
necromancy, mummy curses). Those can now be added as syndrome definitions and
new effect subtypes without another timer system.

## Files

| File | Change |
| --- | --- |
| `code/__DEFINES/syndromes.dm` | New: transmission routes, chronic duration, inebriation concentration/timings/thresholds |
| `dwarfs/code/modules/fortress/syndromes.dm` | New: syndrome/stage/effect datums, lazy active syndrome tracking, per-stage timers, application, ticking, merging, curing/cleanup, status text, inebriation syndrome |
| `code/modules/mob/living/living_defines.dm` | Add lazy `active_syndromes` |
| `code/modules/mob/living/life.dm` | Tick syndromes from `Life()` |
| `code/modules/mob/living/living.dm` | Finish active syndromes on mob destroy and cure them in `fully_heal()` |
| `code/modules/mob/living/carbon/life.dm` | Move the drunkenness effects into the inebriation syndrome |
| `code/modules/mob/living/carbon/human/human.dm` | Show active afflictions on the status tab |
| `code/modules/reagents/chemistry/reagents.dm` | Lazy reagent `transmitted_syndromes` and route-mapped exposure |
| `code/modules/reagents/chemistry/reagents/alcohol_reagents.dm` | Alcoholic ethanol carries `/datum/syndrome/inebriation` |
| `dwarfs/code/modules/brewing/reagents/alcohol.dm` | Non-alcoholic young alcohol clears `transmitted_syndromes` |
| `code/modules/unit_tests/fortress_syndromes.dm` | Tests for stage order/expiry, chronic persistence, curing/cleanup, routes, merging/concentration caps, inebriation thresholds, direct drunkenness reapply and full heal |

## Verification

- `DreamMaker tgstation.dme` with BYOND 516.1690: 0 errors, 0 warnings.
- `DreamMaker -DCIBUILDING tgstation.dme`: 0 errors, 0 warnings.
- `dreamchecker`: 0 diagnostics.

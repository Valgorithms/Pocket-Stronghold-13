# Porting Dwarf Fortress interrogation leads and the justice tabs

Source: <https://dwarffortresswiki.org/index.php/Justice>,
<https://dwarffortresswiki.org/index.php/Interrogation>,
<https://dwarffortresswiki.org/index.php/Intrigue>.

## What PS13 had

`dwarfs/code/modules/fortress/justice.dm` had open cases with suspects and
witnesses, a sheriff's judgment, sentences served chained to a restraint, cold
cases after a year of play, and two tabs (open cases, closed cases, convicts,
and a report form). Nothing questioned anyone, there were no villains or plots,
and the justice window had no cold, guard or intelligence tabs.

## What this port takes

### Interrogation

The judge (the sheriff, or the leader when there is none) or an appointed
fortress guard interrogates a dwarf under an open case, or with no case at all
as long as an open case exists. The interview is a **social-skill contest**:
the interviewer's social skill and a roll against the target's. PS13 has no
social skill, so a dwarf's social skill is the mean of its confidence and
gregariousness facets (0-100), rolled with `0-50` either side
(`social_contest()`); an interrogator who cannot outwit the target hears
nothing and records no statement.

A target who talks gives a `/datum/justice_statement`:

- **A member of a villainous plot** tells of the plot, its goal, and the other
  members by the aliases they are known under. This marks the plot known and
  adds leads: `question` each named member, and `watch` the speaker.
- **A suspect in the case** confesses the crime and victim. This adds a `watch`
  lead for the speaker.
- **Anyone else** knows nothing of any crime.

Interrogation is **evidence, never a verdict**: the case stays open, no sentence
is given, and the judge still convicts or dismisses. Statements sit on the case
and in the fortress's intelligence, and leads are `/datum/justice_lead` entries
("watch" or "question") whose name resolves to a creature's key through real
names and aliases alike.

### Villains, plots and pseudonyms

A `/datum/justice_plot` has a name, a goal and members (key to name). Plots are
founded with `found_plot()`, and members join with `plot_add_member()`, which
may register an alias (pseudonym, `add_alias()`). A villain corrupts a resident
through the same social-skill contest: `corrupt_resident()` puts the resident
into the plot on a win, and the resident is not told of anything else.

Pseudonyms resolve to the one creature: `resolve_name_key()` returns the same
member key for a creature's real name and for any of its aliases, and
`plot_member_name()` names a plot member by their first alias when they have
one. Names from an earlier interrogation may therefore point at a creature
under a different name than it goes by now.

### The justice window

`_Justice.tsx` gains the full DF tab set: **open cases** (open, not yet cold),
**closed cases**, **cold cases** (open a year or more), **fortress guard**,
**convicts**, **intelligence** (known plots with their members, leads and
statements), and report a crime. A case shows the statements taken, the guard
holding it, and for the judge or a guard an interrogate line with the dwarf to
question.

### The fortress guard

The judge appoints dwarves to the fortress guard (`set_guard()`), and the
**fortress guard** tab shows each guard with the cases assigned to them, plus
restraints built against the recommended one for every ten living dwarves
(`restraints_wanted()`, `JUSTICE_GUARD_RATIO`). The judge assigns a case to a
guard (`assign_guard()`); a guard who interrogates under a case with no guard
keeps it. Guard status lets a dwarf interrogate.

### Kept

- Reports, the sheriff's judgment, sentences served chained to a restraint,
  murder cases from a dwarf's death, cold cases and the reporting cooldown are
  unchanged.
- Cases, sentences, convict names, guards, aliases, statements, leads and plots
  save with the fortress.

Out of scope (per the roadmap): the hammerer, executions and prison rooms.

## Files

| File | Change |
| --- | --- |
| `dwarfs/code/modules/fortress/justice.dm` | Interrogation (`interrogate()`, social skill and contest), statements, leads, plots, aliases, `resolve_name_key()`, `corrupt_resident()`, `set_guard()`, `assign_guard()`, `guard_cases()`, `restraints_wanted()`, case guard and statements, new saves, window data and acts |
| `tgui/packages/tgui/interfaces/_Justice.tsx` | Tabs for cold cases, fortress guard, intelligence; case statements, guard assignment, interrogation, plots, leads, statements |
| `code/modules/unit_tests/fortress_justice_interrogation.dm` | New: statement and lead from an interrogation, no verdict, pseudonyms resolving to one creature, plot confession, corruption contest, guard tab cases per guard, restraints wanted, save and load |
| `code/modules/unit_tests/_unit_tests.dm` | Includes the new test |
| `docs/porting/df-justice-interrogation.md` | New: this note |

## Verification

- `DreamMaker tgstation.dme` (BYOND 516.1690): 0 errors, 0 warnings.
- `DreamMaker` with `-DCIBUILDING` (unit tests compiled): 0 errors, 0 warnings.

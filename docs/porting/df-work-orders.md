# Porting Dwarf Fortress work orders

Source: <https://dwarffortresswiki.org/index.php/Work_order>, <https://dwarffortresswiki.org/index.php/Manager>,
<https://dwarffortresswiki.org/index.php/Workshop>.

## What PS13 has today

`dwarfs/code/modules/fortress/job_board.dm` is the stand-in for DF's work orders.
A typed order (`JOB_ORDER_KIND_MAKE`) says "make N of this thing". It is done when
N have been made, and then it is gone: the player posts it again by hand.

`dwarfs/code/modules/fortress/stockpiles.dm` has `post_hauling_orders()`, which
posts one haul order per stockpile whose goods lie loose, and `stocks_report()`,
which shows what is in each stockpile.

## What DF adds, and what this port takes

DF work orders are the rules that make a fortress run without the player. Three
of them are in scope for this PR:

1. **Frequency.** An order is one-time, or it restarts when completed, and the
   restart check runs daily, monthly, seasonally or yearly.
2. **Conditions.** An order runs only while every condition holds (logical AND).
   Each condition has an amount, one of DF's equalities, a kind of goods and a
   scope (inside the stockpiles, or loose in the fortress). DF gives each
   condition its own check frequency; this port leaves that out and evaluates
   conditions when the board draws the order and when a dwarf decides whether to
   take it up, which is enough to keep "at least 30 booze" topped up.
3. **Stockpile thresholds.** The common condition type asks how much of a thing
   lies in the stockpiles, not in the whole fortress. This is the same count
   `stocks_report()` already makes, so no new bookkeeping is needed.

Out of scope, and why:

- **Workshop profiles** (which dwarf may use which workshop) belong with the
  labour model, not with orders.
- **Linking a stockpile to a workshop** changes hauling, which is
  `dwarf_hauling.dm`'s business.
- **The manager's office requirement** is a noble rule; PS13's manager is a
  permission flag with no room needs.

## Semantics

### Frequency

| Frequency | Checked |
| --- | --- |
| `one-time` | never restarts |
| `daily` | once a game day |
| `monthly` | once a game month |
| `seasonally` | once a season |
| `yearly` | once a year |

The calendar lives in `dwarfs/code/modules/fortress/calendar.dm`. A period is
identified by `work_period_id(frequency)` in `work_orders.dm`, a string such as
`"27"` for day 27, `"1-3"` for month 3 of year 1, `"1-2"` for season 2 of year 1
or `"1"` for year 1. A period only turns with the unit its frequency counts:
the season for a seasonal order, never the day, so a restart happens at most
once per period no matter how often the order is ticked.

**Restart check:** when an order is completed, it records the current period for
its frequency (`complete_order`). On a later tick, if the period has changed the
order reopens, clears its progress, and parks on a fresh period, so the next
check is a period away. A repeat order finished late therefore waits a full
period from the finish, not from when it was posted. The recorded period is
saved with the order, so a save and load does not restart anything. A full board
(as many open orders as `JOB_BOARD_MAX_OPEN`) holds a repeat order back until a
place frees up.

**Condition check:** conditions are evaluated when the board draws an order and
when a dwarf looks for work to claim (`dwarf_make_order`). An order whose
conditions do not hold is skipped; a dwarf holding one whose conditions stopped
holding has it put back on the board, and looks at the next order.

### Conditions

```dm
/datum/work_condition
	var/check = WORK_CHECK_STOCKPILE   // stockpile | anywhere
	var/kind = "food"                  // a trade_categories() kind
	var/comparison = WORK_COMP_AT_LEAST
	var/amount = 30
```

Equality follows DF: `at least`, `at most`, `greater than`, `less than`,
`exactly`, `not`. Amounts are compared with the same counting rule the stocks
report uses: stacks count by their amount, and items inside crates and bags on a
stockpile tile count too.

`WORK_CHECK_ANYWHERE` counts loose goods outside every stockpile, which is what
`loose_goods()` already returns. There are only these two scopes: a condition
counts the stockpiles or the loose goods, never both together.

### Ownership of edits

Posting and editing are two different permissions. An order is posted by the
leader, the manager, an admin, or anyone while the fortress has no living leader
(`can_post_orders`). It is edited by its poster, the leader, the manager or an
admin (`can_manage_order`), so a dwarf who posted an order while no leader
lived cannot edit someone else's order once a leader does. A restarted order
keeps its poster, so a repeat order does not become the claim of whoever happens
to be leading when it restarts.

### Bounded work

Restarting orders never restarted the old board's cap, so a fortress could not
grow an unbounded list. Here:

- conditions are capped at `WORK_ORDER_MAX_CONDITIONS` per order,
- the number of resting (repeat) orders is capped at `WORK_ORDER_MAX_REPEATING`,
- the standing order list is capped at `JOB_BOARD_MAX_OPEN` as before, counting
  open, claimed and awaiting-check orders.

## Files

| File | Change |
| --- | --- |
| `code/__DEFINES/fortress.dm` | Frequency, condition type, equality and scope defines, and the board cap |
| `dwarfs/code/modules/fortress/work_orders.dm` | New: `/datum/work_condition`, conditions, frequency, `work_period_id()`, `fortress_day()`, restart, UI data |
| `dwarfs/code/modules/fortress/job_board.dm` | Order fields, verbs, UI actions, panel |
| `dwarfs/code/modules/fortress/fortress_save.dm` | Save and load the new order fields |
| `dwarfs/code/modules/dwarf_ai/dwarf_workshops.dm` | Skip orders whose conditions fail |
| `tgui/packages/tgui/interfaces/_JobBoard.tsx` | Show conditions, frequency and the repeat toggle |
| `code/modules/unit_tests/fortress_work_orders.dm` | Tests |

## Tests

`/datum/unit_test/fortress_work_orders`:

- a stockpile condition is false under the amount and true at it,
- `at least` / `at most` / `not` compare the way DF does,
- an all-conditions-must-hold order stops when one fails,
- a daily order reopens one game day later and not before,
- a one-time order never reopens,
- a restarted order keeps its poster and loses its claimant,
- a seasonal period holds from one day to the next and turns with the season, and
  a yearly period holds across seasons and turns with the year,
- an order finished in a later period does not reopen in that same period,
- a finished repeat order still counts against the repeat cap,
- a full board holds a repeat order back until a place frees up.

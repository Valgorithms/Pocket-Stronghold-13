# Porting Dwarf Fortress traps, floodgates and siege engines

Sources, read through the wiki's API: `Trap`, `Siege engine`, `Floodgate` and `Siege`.

## What PS13 had

Levers, pressure plates, doors, drawbridges, cage traps, and a stone-fall trap that only fell when a cord was pulled.

## What this port takes

| Dwarf Fortress | PS13 (`dwarfs/code/modules/mechanisms/`) |
| --- | --- |
| Stone-fall traps go off by themselves | The same; a cord still works them (`mechanisms.dm`) |
| Weapon traps hold up to ten weapons, all strike, and a body may jam them | Up to five, all strike, and a killing blow jams the trap half the time (`weapon_traps.dm`) |
| Traps spare the fortress's dwarves, visitors, merchants and tame animals | The same, through `springs_trap()` and `trap_spares()` |
| Upright spikes move with a lever and hurt friend and foe, and more so whoever falls on them | The same |
| Dwarves clean and reload traps | The same, once no attack is on, as a labor of the work details |
| Vertical bars let sight and shots through | The portcullis, which moves (`heavy_gates.dm`) |
| Floodgates hold back flowing water | The same, for magma too ([water, magma and pumps](df-water-magma.md)) |
| Ballista bolts fly straight through everybody on the line, friend or foe | The same (`siege_engines.dm`) |
| Catapults throw stones over what stands between, inaccurately | The same, with splash; the operator's skill narrows the miss |
| Engines are kept loaded or fire at will | The same orders, for dwarves nobody plays (`dwarf_ai/dwarf_defences.dm`) |

## Sieges that answer the defences

In Dwarf Fortress goblins bring trolls that break doors and buildings, and armies wait outside a fortress that is shut.
PS13's armies also bring the means to open it. The rules are our own.

- `siege_train()` (`fortress/siege_train.dm`) says what comes, by title, season and people: carriers, a battering ram, field
  catapults.
- `siege_find_way()` finds no way: the army looks again with its means (`fortress/siege_breach.dm`). Every step costs what it
  takes to open it, so a gate is taken before a wall and a short way round before either. What lies in that way is
  `obstacles`, in order. The crews see to the first that is still there, and everybody else waits near by.
- A `/datum/siege_crew` works its engine or its loads until an enemy is beside it. Soldiers near by fill its gaps. When
  nothing is in the way it fights like the rest.
- Engines are structures of `mechanisms/field_engines.dm`. They know nothing of the siege, so the fortress uses, burns,
  drags and saves them. After a load they stand without a crew.
- Rams and stones wear walls down: `/turf/closed/wall/var/battered`, `batter()` and `mend()`.
- `mechanisms/plank_bridge.dm`: planks are a floor over water and holes (`storey_floor`) that hangs on its neighbours.
- A stone comes down on the highest storey of its tile, or down a hole (`catapult_stone_lands()`).

## What it leaves out

- Rams below ground, ladders, siege towers and invaders who dig.
- The dead and elves crossing water. Beasts keep to the ways they had.
- Archers who shoot from one storey to another, and stones that break roofs.
- Dwarves nobody plays mending battered walls.
- Mechanisms as items, traps made of artifacts, and spike balls and other trap parts.
- Bolt throwers, and engines wider than a tile.

## Code

- A structure that a cord works sets `works_by_cord` and overrides `cord_pulled(state)`.
- A structure that something sets off by stepping on it calls `watch_for_steps()` and overrides `stepped_on()`.
- `GLOB.fortress_defences` holds the traps and engines that dwarves may have to see to.
- What a trap or engine is loaded with is simply inside it, so saves need nothing more.
- The art is made by `tools/sprites/create_defences.py` from Civ13's.
- `/datum/unit_test/fortress_defences`, `/datum/unit_test/siege_engines` and their children cover all of it.

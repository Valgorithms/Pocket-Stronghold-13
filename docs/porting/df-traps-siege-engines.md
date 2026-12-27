# Porting Dwarf Fortress traps, floodgates and siege engines

Sources, read through the wiki's API: `Trap`, `Siege engine` and `Floodgate`.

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
| Floodgates hold back flowing water | Water stands still here, so the gate fills the ground dug up beside it, tile by tile, and draws the water off when shut |
| Ballista bolts fly straight through everybody on the line, friend or foe | The same (`siege_engines.dm`) |
| Catapults throw stones over what stands between, inaccurately | The same, with splash; the operator's skill narrows the miss |
| Engines are kept loaded or fire at will | The same orders, for dwarves nobody plays (`dwarf_ai/dwarf_defences.dm`) |

## What it leaves out

- Attackers with siege engines of their own.
- Mechanisms as items, traps made of artifacts, and spike balls and other trap parts.
- Bolt throwers, and engines wider than a tile.
- Pressure, depth and flow of water, water under the ground, and drowning in a flooded hall.

## Code

- A structure that a cord works sets `works_by_cord` and overrides `cord_pulled(state)`.
- A structure that something sets off by stepping on it calls `watch_for_steps()` and overrides `stepped_on()`.
- `GLOB.fortress_defences` holds the traps and engines that dwarves may have to see to.
- What a trap or engine is loaded with is simply inside it, so saves need nothing more.
- The art is made by `tools/sprites/create_defences.py` from Civ13's.
- `/datum/unit_test/fortress_defences` and its children cover all of it.

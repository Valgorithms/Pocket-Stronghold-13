# Porting Dwarf Fortress water, magma and pumps

Loose water and magma, channels, floodgates and screw pumps. Sources, read through the wiki's API: `Flow`, `Pressure`,
`Floodgate`, `Screw pump`.

## What PS13 had

Lakes and magma pools as turfs, and as cells of the rock storeys. They stood still. A floodgate painted water into the
ground dug up beside it.

## What this port takes

| Dwarf Fortress | PS13 (`dwarfs/code/modules/liquids/`) |
| --- | --- |
| Each tile holds liquid 0 to 7 deep, which falls and evens out | The same, for what is let loose (`liquid.dm`). Lakes stay turfs that never run dry |
| Water under pressure rises to the level of its source | A lake presses through what is full, never over its own surface (`liquid_push()`) |
| Magma has no pressure unless pumped, and is slow | The same. It moves every fourth turn |
| Channels are dug into the floor and lead liquids | Dug up ground on the surface, and a channel in the caves (`channels.dm`), by hand or marked on the Plan |
| Floodgates and doors hold it back | The same. A raised drawbridge does not |
| Screw pumps draw from behind or below and press what they lift | The same, by hand (`screw_pump.dm`). Dwarves nobody plays keep one going when told to. Wind and water turn it too ([df-power.md](df-power.md)) |
| Water and magma make obsidian | Both are gone and some stone is left |
| Dwarves drown in deep water and burn in magma | The same, after about 12 seconds under water. In a channel their head is over the ground beside it |
| Swimming is a skill | See [sneaking, swimming and quests](df-sneaking-swimming-quests.md) |
| Water on the surface freezes in winter | The same |

## How it works

- `/obj/effect/liquid` is what one tile on one storey holds. `GLOB.loose_liquids` finds it by turf.
- `SSliquids` runs only what is stirred. Whatever changes the ground calls `liquid_ground_changed(T, storey)`: digging, doors,
  gates, walls and a load. What moved nothing in a turn rests.
- The ground of a channel or a hole lies 7 lower than the floor, so filling channels first needs no rule of its own.
- `/datum/liquid_feed` is a channel or stairwell beside a lake. It pours while there is room. A channel that came to rest
  before it was full sets `thirsty`, which wakes the feeds again.
- What holds liquid back overrides `holds_back_liquid()`.
- At most 1,200 tiles are wet at once, and one push looks through 400.
- What a lake feeds doesn't seep away. The rest does on soil, and films dry on stone.

## What it leaves out

- Walls of obsidian cast in place, and pistons made by cave-ins.
- Rivers with a current and an end, aquifers, and wells.

`/datum/unit_test/fortress_liquids` and its children cover it. The art is made by `tools/sprites/create_liquids.py` and
`create_screw_pump.py`.

# Porting Dwarf Fortress evil land

What the evil of the world map does at a fortress and at a place in Adventure Mode. Sources, read through the
wiki's API: `Surroundings`, `Weather`, `Undead`.

## What PS13 had

The world map had an evil number for each tile, from 0 to 100, and a layer that shows it. The site kept it as
`embark_site().evil`. Only the ambushes of the dead on the road in Adventure Mode went by it.

## What this port takes

Land is evil from 66 up (`EVIL_LAND`). How often and how badly follows from the number (`evil_strength()`).

| Dwarf Fortress | PS13 |
| --- | --- |
| Evil regions have their own rain of blood, slime or filth, some of it harmful | One of three rains for each region: blood upsets, slime makes sick, bile raises blisters. All of them soil whoever is out until they wash (`fortress/evil_lands.dm`) |
| Evil regions have their own cloud or fog that creeps over the map | One of three fogs for each region: brown chokes, pale puts to sleep, dark withers. A bank drifts a tile every two seconds and stays out of buildings (`fortress/evil_fog.dm`) |
| A region that raises the dead does so again and again until the body is destroyed | A body under the open sky gets up after 2 to 7 minutes of play, as often as it takes, unless it is buried, burned, butchered or brought under a roof (`fortress/risen_dead.dm`) |
| Husks and thralls: a cloud changes whoever it touches | Whoever dies in the dark fog gets up at once |
| Undead wild animals | Dead goats, chickens and bears among the wild animals |
| Dead trees and odd grass | Withered grass, some bare trees, duller daylight |
| The embark screen says what the surroundings are | The world map says which rain and fog a place has and that bodies get up |

A region is all evil tiles that touch. Its rain and fog come from the seed of the world and the region, so they never
change, and are written into the site when a fortress or place is founded. A site from before that goes by its own
seed.

## What it changes

- In Dwarf Fortress an evil region has rain or a cloud, and about half of them raise the dead. Here each has a rain, a
  fog and the dead.
- Any blow kills the undead. In Dwarf Fortress it takes crushing or cutting them apart.
- Rain and fog stand still while nobody plays.
- Graves dug with a shovel and burning a body are new and work on any land. A grave lays a dwarf to rest as a
  sarcophagus does.
- Dwarves nobody plays go indoors from the rain and out of the way of the fog, wash, and bury the dead
  (`dwarf_ai/dwarf_evil.dm`). On other land they bury dwarves too, after four minutes.
- The site a fortress gets when nobody picks one, and the places **Find a site** lists, are never evil.

## What it leaves out

- Living people turned into thralls, and limbs that get up by themselves.
- Clothes, hats and shields don't keep the rain off.
- Rain leaves animals alone. Fog does not.
- Evil plants and creatures of their own, such as staring eyeballs or harpies.
- Good land, with its own animals and trees.
- A bank of fog is not saved. Another comes soon after a load. Slime sickness and the fog's cough are not saved
  either, as with every syndrome.
- Bodies of beasts and raiders are not saved, as before, so those that walked are gone after a load.
- Dwarves nobody plays bury bodies but don't burn them.
- Peoples settle without regard to evil, so a peaceful town may lie in evil land.

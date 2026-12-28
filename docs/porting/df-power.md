# Porting Dwarf Fortress wind and water power

Windmills, water wheels, axles, gears, millstones and driven pumps. Sources, read through the wiki's API: `Power`, `Windmill`,
`Water wheel`, `Axle`, `Gear assembly`, `Millstone`, `Screw pump`.

## What PS13 had

A quern and a screw pump, both worked by hand.

## What this port takes

| Dwarf Fortress | PS13 (`dwarfs/code/modules/power/`) |
| --- | --- |
| All that is joined shares its power, and all of it stops when it falls short | The same (`gear_train.dm`). Idle machines count too |
| A windmill gives 0, 20 or 40 by its site | The same numbers by the wind, which changes (`wind.dm`): site, weather and height count |
| A windmill needs open sky and room for its sails | Open sky, and no wall, grown tree or windmill on the eight tiles round it. It stands on one tile |
| A water wheel gives 100 and takes 10 in flowing water | It gives 90 in lakes, rivers and cave pools, and in loose water 4 deep or more that is fed or pumped |
| Horizontal and vertical axles take 1 a tile, gears 5 | The same (`axles.dm`). A lying axle can be stepped over, and gears stand in the way |
| Shafts between storeys need a hole in the floor | An upright axle, a windmill and a pump reach through the floor |
| A lever disengages a gear assembly | The same, and by hand |
| A millstone takes 10 and grinds with a miller at it | It takes 10 and grinds by itself while it is fed (`millstone.dm`) |
| A screw pump takes 10 and hands on power | The same (`liquids/screw_pump.dm`) |
| A pump and a wheel can keep each other going | The same. Somebody has to start them |

## How it works

- Anything on `/obj/structure` can be a part: set `carries_power`, call `join_power()` when it is made and `leave_power()` when it goes,
  and override `power_given()`, `power_taken()` and `power_joins(way)`.
- Whatever changes how a part lies calls `power_refit()`. `SSmillworks` then takes apart the trains that this touches and
  finds out once who hangs together. No list of a train is kept anywhere else.
- Two parts join when both have a shaft on that side. Between storeys one of them must have `shaft_through_floor`.
- Wind and water change only what is given (`power_look()`, `SSmillworks.unsure`). `liquid_stir()` tells the wheels that water moved, and
  they look at most every two seconds. Every half minute all of them look again (`check_wind()`).
- A machine does its work in `power_work()`, which says when it wants to be asked again. One that has nothing to do leaves the list
  until `power_wake()`.
- Trains are never saved. Parts are, and join again when they are made.
- `shaft_overlays()` draws the ends of the shafts on whatever they go into.

## What it leaves out

- Windmills of three by three tiles and wheels of three: here they fill one tile, and only their pictures are larger.
- Rivers with a current, so a wheel doesn't mind which way it stands in one.
- Rollers for minecarts, and gears tied to each other to add or take away load.
- Sails that turn faster in a fresh wind.

`/datum/unit_test/fortress_power` and its children cover it. The art is made by `tools/sprites/create_millwork.py`.

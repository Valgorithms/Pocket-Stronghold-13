# Porting Dwarf Fortress hunting

Source, read through the wiki's API: `Ambusher` (`Hunting` leads there).

## What PS13 had

Wild animals that `SSwildlife` puts around players on each storey, and that wander without minding anybody. Players could kill
and butcher them. Dwarves nobody plays never did.

## What this port takes

| Dwarf Fortress | PS13 |
| --- | --- |
| Hunting is a labor. A hunter takes a crossbow, bolts and a quiver, or hunts with a melee weapon | The same labor (`FORTRESS_LABOR_HUNT`). A bow or a crossbow, or else a spear or a blade (`dwarf_ai/dwarf_hunting.dm`) |
| Hunters sneak, and the ambusher skill decides who notices them | They walk instead of running, and the hunting skill halves the distance game notices them from at most (`game_notices_from()`). The rule is the same for players |
| Hunters bring the kill home to be butchered | The body is dragged home to the food stockpile, and somebody with the hunting labor butchers it there |
| Hunters attack dangerous animals too, and often die of it | Bears, giant spiders and cavern crabs are left alone unless the leader picks them |
| Game leaves tracks, which an adventurer reads by skill | Tracks on soft ground, for everybody (`wildlife/animal_tracks.dm`) |
| Animals flee from dwarves | They look up first, then bolt with their herd (`wildlife/prey.dm`) |

## What it changes

- The fortress says when hunters go out. In Dwarf Fortress they always do.
- Hunters stay at home by night and in rain or snow, and take at most seven minutes over a hunt.
- `SSwildlife` counts a hunter who is looking for game as a smaller share of a player, and all hunters together may have only so
  many animals about them. Hunters find game with no player near, and players lose none to them.

## Code

- `/datum/hunting_trip` on the dwarf is one hunt. `dwarf_ai_on_hunt()` picks the next step of it.
- Orders, what the fortress is short of, and what counts as game (`is_game()`) are in `fortress/hunting.dm`. They are saved with
  the fortress. A hunt that is under way is not: after a load the hunter starts from home.
- `/datum/component/wild_sense` is on each animal `SSwildlife` owns, and goes when it is tamed or pastured.
- `dwarf_ai_lug_along()` takes whatever a dwarf pulls up and down ladders with it.
- `/datum/unit_test/hunting` and its children cover it.

## What it leaves out

- Animal populations that can be hunted out. New ones keep coming.
- Hunting dogs, traps and bait.
- Game that is startled by an arrow that misses it.
- Hunting from deep below: a dwarf goes at most two storeys up or down for it, and in the caverns only where the fortress has been.
- Carcasses on the ground in a saved fortress. Bodies of animals are not saved, whoever killed them.
- Trolls as game.

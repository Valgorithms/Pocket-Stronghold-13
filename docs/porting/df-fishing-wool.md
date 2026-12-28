# Porting Dwarf Fortress fishing, sheep and wool

Sources, read through the wiki's API: `Fishing`, `Cave fish`, `Olm`, `Sheep`, `Shearer` and `Wool`.

## What PS13 had

Goats, chickens and cats, cloth from cotton and pig tails only, and water without anything living in it.

## What this port takes

| Dwarf Fortress | PS13 |
| --- | --- |
| Fish by the kind of water, cave fish and olms in the caverns | The same, two groups: surface and cave (`fishing/fish.dm`) |
| Water that is fished out stays empty until the season changes | The same, in stretches of 12 by 12 tiles (`fishing/fishing_spots.dm`) |
| Fishing skill sets the speed | The same for waiting. In the window it gives time to strike and a stronger pull |
| Fish are cleaned before they are cooked | Cleaning with a knife gives fillets. Whole fish can be baked as well |
| Sheep are shorn about once a year, with a shearer's skill | Shorn twice a year of play, with the farming skill, and with shears (`mobs/sheep.dm`) |
| Wool is spun to yarn and woven at the loom | Wool is spun to string in the hand, and the loom takes it (`tailoring/wool.dm`) |

## What it changes

- Fishing is a game of its own for players: the pond from the side, in the manner of the fishing pond of The Legend of Zelda:
  Link's Awakening. It is `tgui/packages/tgui/interfaces/common/fishing/`: `pond.ts` is all that happens in the water and knows
  nothing of the game, `scene.ts` draws it, `Fishing.tsx` is the window.
- A rod is needed. Dwarf Fortress has none.
- Spinning needs no wheel or workshop.

## What it leaves out

- Fish as animals in the water, that can be trapped, tamed or that bite back. Fish exist only where somebody fishes.
- Shells and bones from fish, turtles and mussels, vermin traps and cave lobsters.
- Milking sheep, llamas and alpacas, dyeing wool.

## Code

- `/datum/angling` is one person fishing in one place. The window decides when a fish bites and who wins the fight; the server
  keeps which fish there are, how long the line is out and the shortest time a fight can take, and makes the catch.
- `fishing_spot_at()` makes a spot when somebody first fishes there. Everyone at a spot sees the same fish.
- `wait_for_bite()` is fishing without the window, for "Sit and wait" and for dwarves without a player
  (`dwarf_ai/dwarf_fishing.dm`), so neither can catch what the other could not.
- A recipe that names a kind of item takes its subtypes when no recipe matches exactly (`match_recipe()`), so any fish can be baked.
- `/datum/unit_test/fortress_fishing`, its child, `/datum/unit_test/fortress_wool` and `pond.test.ts` cover it.

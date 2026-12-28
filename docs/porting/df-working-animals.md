# Porting Dwarf Fortress dogs, cattle, pigs and horses

Sources, read through the wiki's API: `Dog`, `Animal trainer`, `Horse`, `Pack animal`, `Mount`, `Pig`, `Cow` and `Grazer`. The
art and the places where a rider sits come from Civ13, our own game.

## What PS13 had

Goats, sheep, chickens and cats, pastures, and any tame animal as a companion that walks up to its owner on the same storey.

## What this port takes

| Dwarf Fortress | PS13 |
| --- | --- |
| Dogs spot thieves and ambushers | They notice them up to nine tiles away, other animals up to five (`fortress/hidden_threats.dm`) |
| Dogs on a restraint guard a place | A dog guards the tile its owner shows it, without a chain (`fortress/husbandry.dm`) |
| War dogs, from an animal trainer | Three lessons from a player, or from a farm hand when somebody asked for it (`mobs/dog.dm`) |
| Cows give milk, meat, fat and hides | The same, and more of each than a goat (`mobs/cattle.dm`) |
| Pigs don't graze | They eat any food from the hand or off the ground, rotten too (`mobs/pig.dm`) |
| Grazers need grass | Cattle and horses eat the grass of their pasture, as goats and sheep do |
| Horses pull wagons and carry goods | Pack bags on a horse that follows its owner. The wagon of a human caravan has two in harness (`motion/rolling_wagon.dm`) |
| Animals at the embark and from caravans | The same (`lobby/embark_plan.dm`, `economy/animal_trade.dm`) |
| Mounts in Adventure Mode, and faster travel | Horses from a town's herder, ridden in a place and on the road (`adventure/adventure_animals.dm`) |

## What it changes

- Dwarves ride. In Dwarf Fortress they can't, but their adventurers can, and here a player steers one in either mode.
- The Riding skill and being thrown are one roll for every jolt: how sure the seat is by level, plus the saddle, less the damage.
- Pigs and dogs breed only when they have eaten, like the others. In Dwarf Fortress they need no food.
- Animals carry their young for 10 to 25 minutes and grow up in 8 to 15, with a year of play in mind.

## What it leaves out

- Fortress dwarves nobody plays don't ride or load horses. In Adventure Mode companions and members nobody plays do ride.
- Hunting dogs, animal trainers as a skill and labour of their own, taming wild horses, and wild herds of any of these.
- Names for animals, and pets that pick an owner by themselves.
- Selling animals to merchants. They bring a few and buy none.
- Milk from sows and mares.
- Mounted raiders and guards, and other mounts than horses.
- Voices of their own: dogs bark and pigs grunt in words, and all of them die with the goat's sound. Nothing in the repository
  has a recording of them with a known origin.
- Horses that bolt when they are hurt.

## Code

- `/datum/livestock` (`mobs/livestock.dm`) describes a kind: coats, names, pictures, how many young, how long. The procs for
  breeding, growing, eating and milking are on `/mob/living/simple_animal`, so that a dog, which is hostile, shares them with
  cattle. A new kind needs a `/datum/livestock`, a type with `livestock` set to it and one for its young.
- They go at two paces: `<state>` and `<state>_run` each have a movement state, and `show_pace()` picks one by the time a step
  takes. `tools/sprites/create_working_animals.py` draws all of it from Civ13's animals: other coats, sizes, saddles, packs and the
  war dog's leather.
- Riding is a `/datum/component/riding/creature/horse` (`modules/riding/riding.dm`). `wait_with()` is how long a step takes, and
  the cooldown between steps is compared with `world.time` by itself, because `COOLDOWN_FINISHED()` is one tick late and the
  glide would stop at every tile. Waits are multiples of `world.tick_lag`.
- `<state>_front` is what of the horse stands before its rider. It lies on `RIDER_FRONT_LAYER`, over the rider, and the horse on
  `RIDDEN_LAYER`, under them. The rider sits on moving limbs: `limb_seat_pose()` of a seat names the pose.
- `carry_to()` is a step for a rider nobody plays, called by the dwarf AI's movement for anybody on a horse.
- `walk_after()` follows over stairs: a walk on the same storey, and a path of single steps to another one.
- `party_animal` marks an animal of an adventure's party. `keep_animal()` leaves it out of the place's save, and
  `save_animals()` puts it in `adventure.json` with everything it carries.
- `/datum/unit_test/working_animals` with its children, and `/datum/unit_test/adventure_animals`, cover it.

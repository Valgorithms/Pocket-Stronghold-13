# Porting Dwarf Fortress elves

Source, read through the wiki's API: `Elf`.

## What PS13 had

Elven civilizations with caravans, tavern guests, armies and towns, but everybody from them had a human's body.
Elven towns had a smith and sold iron.

## What this port takes

| Dwarf Fortress | PS13 (`dwarfs/code/unsorted/elf.dm`, `dwarfs/code/modules/adventure/adventure_town_elves.dm`) |
| --- | --- |
| Thin, much like humans, with pointed ears and little facial hair | A body of their own, a little taller and slimmer than a human's. No beards |
| Weapons and shields of wood | Bows, wooden arrows, spears and shields, carved by a bowyer where others have a smithy |
| They protect the trees, and take no goods made of animals | Their wood gatherer splits fallen branches. Their stalls sell no metal, leather or tallow |
| Clothes of plant cloth | A weaver with a loom in a house, and tunics and cloth on the stalls |
| Archers are the danger in a fight | Guards of an elven town shoot, and take a spear for whoever comes close |
| Druids lead them | The same |
| Playable in adventurer mode | The same, in every world that has elves |

## What it changes

- Elves wear leather boots, and their guards and soldiers other leather too. The game has no other shoes or light armour.
- An elven town saved before this has human residents. They become elves under the names they had
  (`make_elves_of()`). A body that was saved as a human, such as a citizen's, stays human.

## What it leaves out

- Grown wooden armour.
- Glass weapons.
- Elves who come with tame wild animals, for sale or to war.
- A diplomat who asks for a limit on felled trees.
- Elves who never age, and who eat the dead.
- Homes in living trees.

## Code

- `tools/sprites/create_elves.py` cuts every picture of them from the humans': body, wounds, wooden limbs and clothes
  (`<state>_elf`). Run it again after `create_human_clothes.py` or `create_medicine.py`, and then `create_limb_masks.py`.
  `/datum/unit_test/elves` fails for clothes that an elf wears and that have no `_elf` state.
- Hats, hair, belts, backs and held things have no pictures of their own. They are moved up by `offset_features`.
- Offsets of overlays go into `pixel_z`. An overlay with a `pixel_y` is sorted behind the body it lies on.
- An overlay's offset stays upright while the thing it lies on is turned, unless that is drawn as one picture
  (`KEEP_TOGETHER`). Moving limbs are not, so there the transform lifts what a hand holds (`limb_held_lifted()`).
- The ears are part of `HAIR_LAYER` (`handle_hair()`). A hat hides them unless its `covers_ears()` says no.
- `is_elven()` is TRUE in a place of theirs, and `elf_goods()` lists all that is sold there.
- `/datum/unit_test/elves`, `/elves/saved`, `/adventure_town_life/elves` and `/fortress_limbs/elves` cover it.

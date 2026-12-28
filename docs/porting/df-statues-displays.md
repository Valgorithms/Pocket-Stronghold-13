# Porting Dwarf Fortress statues, display furniture and museums

Statues, pedestals, display cases, trophies and museums. Sources, read through the wiki's API: `Statue`, `Display furniture` and
`Museum`.

## What PS13 had

Engravings with subjects from the chronicle (`fortress/engraving.dm`), figurines that show one, memorial slabs, artifacts that
lay about, and room values (`fortress/rooms.dm`, `fortress/locations.dm`).

## What this port takes

| Dwarf Fortress | PS13 |
| --- | --- |
| A statue takes a stone at the stoneworker's, or 3 metal at the forge | 6 stone at the craftsdwarf's table, 3 ingots at the workbench (`crafts/statues.dm`) |
| Statues show people, beasts, events and things of the generated history, and look like them | Founders, the leader, killed beasts, sieges, artifacts, the dead, the gods of the home and the fortress itself, with 17 figures (`fortress/statue_subjects.dm`) |
| The color is that of the material | The same |
| A statue is built from the furniture menu, blocks the way and not the view | A blueprint, or straight out of the hands |
| Pedestals and display cases show things, which haulers bring | The same (`crafts/displays.dm`, `dwarf_ai/dwarf_showpieces.dm`) |
| Whoever passes admires the furniture and the thing on it | The same, once every five minutes (`crafts/showpieces.dm`) |
| Things on show add to the value of the room | Twice their worth, five times for an artifact |
| A meeting area with statues is a statue garden, one with display furniture a museum, and draws visitors | One kind of zone, called by what stands in it (`fortress/museums.dm`) |
| Thieves take what is on show | Kobold thieves do. A case takes a lock, which they have to pick (`fortress/thieves.dm`) |

## What it changes

- A pedestal or case shows one thing. What is brought there follows a wish set on it instead of a list of single things.
- Whoever makes a statue picks what it shows. A dwarf nobody plays takes something that has no statue yet.
- The gods come from the name of the home civilization, always the same four for the same home. World records keep no gods.
- Trophies are cut off megabeasts, forgotten beasts and cave dragons. Dwarf Fortress has totems of skulls instead.
- Sightseers better the relations with their people by two for a visit.

## What it leaves out

- Statues of glass, clay and wood, glazing, and pedestals of metal, wood and glass.
- Beasts and invaders that topple statues, and the curse for doing so in a temple.
- Statues of what the sculptor likes or loathes.
- Museums that belong to one dwarf, a tavern or a temple. Statues and cases count in those rooms all the same.
- Dwarves nobody plays fit no locks, and leave locked cases alone.
- Trophies of lesser beasts, and trophies hung on walls.

## Code

- `/obj/structure/showpiece` is anything that stands to be looked at. `sight_grade()`, `sight()`, `sight_of()`, `beauty_value()`
  and `shown_value()` are what a new kind of it answers. Call `refresh_beauty()` when the answer changes.
- A statue in the arms (`/obj/item/statue`) and one that stands (`/obj/structure/showpiece/statue`) are two things.
  `copy_statue()` passes on what makes it this one, and no wealth is counted a second time.
- `statue_subjects()` returns every subject there is. `notable_kills` is saved for it, since `slain_beasts` knows megabeasts only
  and not of what kind they were.
- What is on show lies in the display's contents, so the world save keeps it. The lock is a component and is kept by
  `world_save_extra()`.
- The art is made by `tools/sprites/create_statues.py` out of the game's own dwarves, clothes and beasts, with some figures drawn there.
- `/datum/unit_test/fortress_statues` and its children cover it.

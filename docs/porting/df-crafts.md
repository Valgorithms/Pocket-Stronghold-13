# Porting Dwarf Fortress crafts

Dyeing, pottery, bone carving, gem setting, beekeeping, bookmaking and the animals of the first wagon. Sources, read through
the wiki's API: `Dye`, `Dyer's shop`, `Clay`, `Kiln`, `Bone carver`, `Gem setter`, `Beekeeping industry`, `Book`, `Quire` and `Embark`.

## What PS13 had

Soap (`fortress/medicine.dm`), a gem cutter that only cut, a stonecutter's table without anything to make at it, and a wagon that
carried goods but no animals.

## What this port takes

| Dwarf Fortress | PS13 |
| --- | --- |
| Dimple cup, hide root, blade weed and sliver barb, milled into blue, red, green and black dye | The same, at the quern (`crafts/dyeing.dm`) |
| Dyed cloth keeps its color in what is sewn of it | The color is part of the material, such as `/datum/material/cloth/wool/red` |
| Clay, kilns, earthenware that leaks until it is glazed with ash | The same (`crafts/pottery.dm`) |
| Bone becomes bolts, figurines, rings, amulets and totems | The same, with stone and wood at the same table (`crafts/carving.dm`) |
| Gems are set in finished goods and add to their worth | One gem to a thing, at the gem cutter (`crafts/gem_setting.dm`) |
| Wild colonies, hives above ground, splitting, honeycomb that costs the colony | The same (`crafts/bees.dm`) |
| Honeycomb is pressed into honey and wax, and honey makes mead | The same, with the press and the demijohn |
| Quires of paper or parchment, written and bound into codices, bookcases, copies | The same (`crafts/books.dm`) |
| Animals are bought with embark points | Seven kinds, beside the wagon and tame (`lobby/embark_plan.dm`) |

## What it changes

- Clay lies near water, and here and there elsewhere, and not in layers of its own.
- A colony takes 10 minutes to split and 20 for its honeycomb, as much shorter than Dwarf Fortress's three and six months as crops are.
- Manuals teach: whoever knows less of the skill than the writer learns from one, once.
- Paper is made out of string at the scribe's desk, without a screw press or a slurry.

## What it leaves out

- Stoneware, porcelain, bricks and glazes other than ash.
- Shell, horn, tooth and ivory. Bone armor.
- Encrusting furniture and weapons, and several gems in one thing.
- Scrolls. Libraries and scholars came later, see [df-guilds-libraries.md](df-guilds-libraries.md).
- Royal jelly.
- Buying dogs and beasts of burden, which the game doesn't have.

## Code

- `/datum/bench_job` is work on things that exist already, so that a workshop order can ask for it. `count_bench_job()` counts it.
- `crafted_out_of(parts, user)` runs on what a workshop makes before the parts are gone: a figurine picks what it shows, and a
  codex takes over the words of its quire.
- `dwarf_ai/dwarf_crafts.dm` has the work of dwarves without a player. `dwarf_ai_make()` makes a missing part itself when a
  kiln or a scribe's desk makes it, and goes on with the part that takes up the only workshop.
- `embark_animals()` is apart from `embark_supplies()`, because caravans and shops sell from the latter.
- The art is made by `tools/sprites/create_craft_things.py`, mostly out of Civ13's.
- `/datum/unit_test/fortress_crafts`, its children and `/datum/unit_test/embark_animals` cover it.

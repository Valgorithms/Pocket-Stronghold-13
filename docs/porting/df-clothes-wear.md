# Porting Dwarf Fortress clothes wear

Clothing that wears out, is mended and is replaced. Source, read through the wiki's API: `Wear`.

## What PS13 had

Tunics, boots and leather clothing that lasted for ever, a tailor's table, and a trade in cloth without anything that used it up.

## What this port takes

| Dwarf Fortress | PS13 |
| --- | --- |
| Clothes of cloth and leather wear while they are worn, in stages marked x, X and XX | Worn, threadbare, tattered and rags, with a mark on the picture (`tailoring/clothes_wear.dm`) |
| Each stage takes a quarter off the value | The same (`fortress_item_value()`), a tenth being left of rags |
| Metal armor and artifacts don't wear | The same |
| Tattered and missing clothes upset dwarves | The same (`fortress/clothes_needs.dm`), and new ones please them |
| Dwarves claim better clothes and drop the old | Dwarves nobody plays do, at threadbare (`dwarf_ai/dwarf_clothes.dm`) |
| Manager's orders with conditions keep up the clothes | One standing order each for tunics and boots, whose amount follows the need |

## What it changes

- A piece lasts four years of play in a quiet life, two in a hard one. A year is two hours of play.
- Rough work, rain, blows, quality and leather change how fast it goes. In Dwarf Fortress only time does, and battle damage.
- Clothes can be mended, a few times. Dwarf Fortress has no mending.
- Rags stay on until something better is found, instead of falling off. They can be torn up for scraps, which make bandages, rags and paper.
- Players' dwarves are never undressed by the AI.
- In Adventure Mode only blows wear clothes.

## What it leaves out

- Clothes that wear while they lie in store.
- Socks, trousers, hoods and layers of clothing.
- Dwarves owning clothes, and keeping several in their rooms.
- Bed sheets, bags and other cloth goods that wear.
- Worn leather armor protects as well as new.
- Warmth is a thought about snow, not a temperature.
- Standing orders for leather gloves, vests and helmets.

## Code

- `/obj/item/clothing/var/wears_as` marks what wears out. Give it to a new cloth or leather garment, with `scraps` for what is left of it.
- `add_wear(amount)` is the only way to wear a piece down. `check_clothes()` calls it for everybody every five minutes of play, through
  `wear_clothes()`, and `wear_clothes_by_blow()` for blows.
- `GLOB.clothes_that_wear` lists every such piece, so nobody looks through the whole world for clothes.
- `/datum/job_order/var/standing` marks the fortress's own orders. Dwarves take them after everybody else's.
- The marks and scraps are drawn by `tools/sprites/create_worn_clothes.py`.
- `/datum/unit_test/fortress_clothes` and `/datum/unit_test/fortress_clothes_work` cover it.

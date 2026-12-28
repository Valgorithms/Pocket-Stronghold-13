# Porting Dwarf Fortress guilds and libraries

Guilds, guildhalls, demonstrations, libraries and scholars. Sources, read through the wiki's API: `Guildhall`, `Guild`,
`Library`, `Scholar`.

## What PS13 had

Taverns and temples as zones (`fortress/locations.dm`), petitions with promises (`fortress/petitions.dm`), and books that
teach a skill (`crafts/books.dm`).

## What this port takes

| Dwarf Fortress | PS13 |
| --- | --- |
| Ten dwarves of one profession form a guild | Three of one craft, in a fortress of eight. There are eight crafts, each of one or more skills (`fortress/guilds.dm`) |
| A guild petitions for a guildhall worth 2,000, and later a grand one worth 10,000 | It asks once, for one worth 400. From 2,500 a hall is a grand one, which teaches more |
| A year to provide it, and unhappy members otherwise | The same, for the members only |
| Demonstrations teach the dwarves in the hall, guild or no guild, children too | The same: **Demonstrate**, or by themselves (`dwarf_ai/dwarf_learning.dm`) |
| Teaching and learning meet needs | Learn, craft and social |
| A library with bookcases, scholars who ponder and discuss topics | The same: a scholar's position and **Ponder** (`fortress/libraries.dm`) |
| Scholars write down what they discover | A treatise, which teaches three times a manual's worth, up to master |
| Visiting scholars, who may ask to stay | The same, once the library has three books |

## What it changes

- Membership isn't kept anywhere. It follows from the skill a dwarf knows best, so it changes with what the dwarf does.
- A hall can be for every craft.
- Twelve topics, and none needs another first. A topic is lore and a treatise. It unlocks nothing.

## How it works

- `guilds` holds craft = name and date. `promises` and `petitions` carry the craft of the guild they belong to, and
  `petition_rests` counts each guild apart.
- A dwarf that enters a hall sets `gathering_until` on it, which draws idle dwarves who could learn or teach there.
  `lesson_until` keeps two from teaching at once.
- `ponder()` is one turn of study at once. Players and the AI come to it through `study_quietly()`, which takes time.
  Visitors have no AI, so `visitor_perform()` calls it directly.
- `unwritten` tells the AI's scholar which answers still need a treatise. A player's scholar can write any of them again.

## What it leaves out

- Scribes as a position. Anybody can copy a book with a blank quire, but the AI doesn't.
- Scrolls, and values and reputations that spread through books.
- Guilds that demand things of the nobles.

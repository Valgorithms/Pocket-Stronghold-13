# Porting Dwarf Fortress missions

Sources, read through the wiki's API: `Mission` and `Tribute`.

## What PS13 had

Squads that fought on the map only, and tribute asked for at the depot, brought by the other side.

## What this port takes

| Dwarf Fortress | PS13 (`dwarfs/code/modules/fortress/missions.dm`) |
| --- | --- |
| Squads leave the map for a site on the world map and are away until they return | The same. They are kept as saved dwarves, and walk back in where they left |
| Raids are done by stealth, and the Ambusher skill helps | The same, with the skill Ambushing. Every further soldier makes it harder |
| A raid that is noticed becomes a fight | The same, against a quarter of the garrison |
| Pillage: attack the site openly | Attack. A beaten garrison sends nobody until it has recovered |
| Rescue prisoners, recover artifacts | The same, for dwarves the snatchers took, what thieves stole, and one treasure for each hostile site |
| Demand one-time or yearly tribute | Goblins give once and keep still for a year. Civilizations use the depot's yearly rule |
| Raiding somebody at peace may start a war | The same; an open attack always does |
| Soldiers die, are captured or come home wounded | The same |
| Mission reports | The last five, in the Squads window |

## What it changes

- A player's dwarf never goes, nor one a player has played. A player would have nothing to do while away.
- Holders of a position stay home, so the fortress keeps its commander.
- The time away is minutes of play, by distance, and not weeks.

## What it leaves out

- Razing and conquering sites, holdings and their administrators.
- Stolen livestock.
- Exploring empty sites, and hunting beasts in their lairs.
- Several squads together on one mission.
- Messengers asking for workers from holdings.
- Players going along.

## Code

- `send_mission()` starts one, `tick_gathering()` brings the squad together, `depart()` takes them off the map,
  `check_missions()` runs every half minute on `caravan_minutes`, `resolve_mission()` does what they came for and
  `mission_returns()` puts them back.
- `mission_fight()` is one rule for both sides. `mission_odds()` is what the window says of it beforehand.
- Count dwarves with `population()`, which includes those away. `GLOB.dwarf_list` holds only those here.
- `mission_marks` keeps what the fortress did to a site. Attackers ask `mission_site_quiet()` before they come.
- `/datum/unit_test/fortress_missions` and its children cover it.

# Porting Dwarf Fortress missions

Sources, read through the wiki's API: `Mission`, `Holding`, `Messenger` and `Tribute`.

## What PS13 had

Squads that fought on the map only, and tribute asked for at the depot, brought by the other side.

## What this port takes

| Dwarf Fortress | PS13 (`missions.dm`, `mission_steps.dm`, `holdings.dm` and `marching.dm` in `dwarfs/code/modules/fortress/`) |
| --- | --- |
| Squads leave the map for a site on the world map and are away until they return | The same. They are kept as saved dwarves, and walk back in where they left |
| Raids are done by stealth, and the Ambusher skill helps | The same, with the skill Ambushing. Every further soldier makes it harder |
| A raid that is noticed becomes a fight | The same, against a quarter of the garrison |
| Pillage: attack the site openly | Attack. A beaten garrison sends nobody until it has recovered |
| Rescue prisoners, recover artifacts | The same, for dwarves the snatchers took, what thieves stole, and one treasure for each hostile site |
| Demand one-time or yearly tribute | Goblins give once and keep still for a year. Civilizations use the depot's yearly rule |
| Raiding somebody at peace may start a war | The same; an open attack always does |
| Raze a site: beat its garrison and leave a ruin | The same. Two fights, with those who come out and with the rest inside |
| Conquer and occupy a site: part of the squad stays and one of them becomes its administrator | The same. The commander says how many stay |
| Holdings pay tribute and send workers when a messenger asks | The commander picks goods, workers or nothing on the Squads page. They come once a year |
| Holdings may rebel, and are lost | A revolt grows likelier with each levy and with a small garrison, and calms without one |
| Other civilizations take sites back | The old owners may march on it. Word comes 25 minutes early |
| Several squads on one mission | The same. They gather, leave and fight as one |
| Soldiers die, are captured or come home wounded | The same |
| Mission reports | The last five, on the Squads page |

## What it changes

- A player's dwarf goes only when the player is there and says yes. The mission then stops at each step that leaves
  them a choice, for 40 seconds at most. A choice changes the chances, and the soldiers nobody plays take the plain way.
- Players never stay as a garrison: they would have nothing to do there.
- A captive player may try to slip away every three minutes, likelier each time, or give the dwarf up.
- Holders of a position stay home, so the fortress keeps its commander.
- The time away is minutes of play, by distance, and not weeks.

## What it leaves out

- Stolen livestock.
- Exploring empty sites, and hunting beasts in their lairs.
- Moving into a conquered site, or playing in one. It is a line on the Squads page and a colour on the map.
- Messengers who travel to a holding: orders to it take effect at once.
- Other civilizations conquering sites from each other after the world is made.
- Taking a site another fortress of the same world holds.

## Code

- `send_mission()` starts one, `tick_gathering()` brings the squad together, `depart()` takes them off the map,
  `check_missions()` runs every half minute on `caravan_minutes`, `resolve_mission()` does what they came for and
  `mission_returns()` puts them back.
- `resolve_mission()` runs `mission_step()` from stage to stage. `mission_ask()` stops it while a player marches along,
  and `mission_answer()` or the clock goes on. The stage is saved; the question is not, so after a load nobody is waited for.
- `mission_exchange()` is one round of a fight, by one rule for both sides, for squads and garrisons alike.
  `mission_strength()` is what the window says of it beforehand.
- A marcher stays the same mob, kept in an `/obj/effect/abstract/march`. `march_body()` finds it by the record of the
  soldier. A save keeps the record only, and `march_waiting()` gives a returning player the dwarf back.
- Opening a window can wait for the client, so `open_window()` does not hold its caller up. `depart()` sets the state
  before it takes anybody off the map.
- `holdings` are the sites the fortress holds, and `check_holdings()` lets their time go by. Ask `site_gone()` before
  anybody comes from a site.
- `sites_record()` tells the lobby through relations.json, and `world/site_changes.dm` puts it on the world map.
  A deleted fortress gives its sites back, a parked one keeps them.
- Count dwarves with `population()`, which includes those away. `GLOB.dwarf_list` holds only those here.
- `mission_marks` keeps what the fortress did to a site. Attackers ask `mission_site_quiet()` before they come.
- `/datum/unit_test/fortress_missions` and its children, and `/datum/unit_test/fortress_world_sites`, cover it.

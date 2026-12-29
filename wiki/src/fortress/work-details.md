# Work Details and the Dwarf AI

What dwarves do when nobody is playing them, and how work details decide which dwarves may do which labors.

## The dwarf AI

Dwarves nobody is playing look after themselves with a scripted AI. In order, a dwarf the AI runs will:

1. run from a hostile creature it can see on its storey (a soldier on orders fights instead);
2. lie in a free hospital bed when badly hurt (broken bones, infections and surgery wait until it has eaten and its squad needs nothing, see [Health and Healing](../dwarf/health.md));
3. drink from flasks, cups, barrels or open water (preferring alcohol), then eat cooked food or edible crops (leaving rotten food alone);
4. put on its squad uniform and go to its station, when its squad has orders;
5. help the hurt, and [bring food and drink](../dwarf/health.md#feeding) to dwarves who are starving or can't get it themselves;
6. load and shoot the [siege engines](../defence/siege-engines.md) that have orders;
7. go to bed when it is tired (see [Sleep and Rooms](../dwarf/sleep-rooms.md));
8. change out of threadbare [clothes](clothes.md), or patch them;
9. work: resetting [traps](mechanisms.md#traps) after an attack, its strange mood, mandates and workshop orders (including workbench, carpenter, stonecutter, tailor, brewery, press, demijohn, quern, stove, oven, loom, tanning rack, smelter, forge, anvil and butchering), mending old clothes, low-reserve brewing and cooking upkeep, [fishing](fishing.md) when food is short, [hunting](hunting.md) when meat or hides are, designated digging and felling, building blueprints (including walls, floors, doors, furniture and workshops), farming (laying muddy underground plots, sowing, weeding, fertilising and harvesting), processing raw materials (splitting logs into planks, chiseling rough stone into bricks, breaking up an emptied embark wagon, smelting ore, and smoothing or engraving halls and rooms), looking after the [animals](animals.md#keeping-them), shearing [sheep](animals.md#wool), turning [screw pumps](water.md#screw-pumps) that are to be kept going and feeding [millstones](power.md#millstones) that are to be kept fed, then hauling orders and tidying goods into stockpiles;
10. otherwise go out: pray in a temple, sit in a tavern, or potter about. A dwarf that has worked too long goes out before working again.

The AI runs unclaimed dwarves (unless the leader turns that off in the fortress's settings) and players' dwarves while their players are away (unless the player set their dwarf to rest). A dwarf the AI may not run sleeps where it stands. When its player comes back, or a new player claims it, the AI steps aside at once.

### Autonomous fortress building and trade priority

From arrival at the wagon, unplayed dwarves prioritise work that matches their embark profession, trained skills and assigned labors before falling back to general hauling and building: miners delve rock, woodcutters fell trees and saw logs into planks, masons and builders chisel rough rock into bricks, raise blueprints and smooth or engrave rooms, farmers gather soil to lay and weed muddy underground farm plots, cooks brew and prepare meals, and blacksmiths smelt ore and keep tools and cookware stocked.

While autonomous fortress planning is on (the default), unplayed dwarves also lay out and expand an underground stronghold in stages from an entrance stairwell near the wagon (adopting an existing nearby staircase if a player already dug one, and steering clear of damp stone and cave-in spans):

1. an airlock doorway, a three-tile-wide main corridor and separate stockpiles for food, drink, stone and wood, and general supplies so the surface wagon crates are unloaded underground;
2. an underground muddy farm chamber and a workshop hall with a job board, carpenter's table, workbench and craftsdwarf's table;
3. private bedrooms scaled to the population, a furnished tavern with tables, chairs and a drink barrel, and a temple;
4. a brewery and kitchen wing (quern, brewery, barrels, stove and oven), a smithy (smelter, forge, anvil and quench barrel), a loom and tailor's table, a hospital bed, tombs for the fallen, and a surface trade depot.

Once the wagon crates are unloaded into stockpiles, woodcutters break up the empty embark wagon for logs. Player designations, blueprints, work orders, work details and burrows always come first, and the leader or manager can pause or resume new autonomous plans with **Toggle Auto-Build** in the **Fortress** tab.

### Cross-storey navigation and burrows

AI dwarves use stairs and ladders to move between rock storeys, the surface and sky storeys when seeking food, drink, hospital beds, bedrooms, tools, squad gear, workshops, designations, hauling stockpiles, fires, patients, squad posts or the tavern, including supplies stored behind unlocked doors, and yield aside on narrow stairs and tunnels so traffic does not jam.

When a fortress-wide **Civilian Alert** is active, non-squad civilian AI dwarves retreat into the alert burrow and restrict their work and wandering inside it until the alert is lifted. Squad soldiers ignore civilian alerts so they stay free to defend the fortress. See [Burrows and Alerts](burrows-alerts.md).

## Work details

[Children](../dwarf/families.md) only carry things, tidy up and pick ripe crops, and are not listed.

A skill is how well a dwarf does a job. A **labor** is whether it may do that kind of job at all. The **Labour** page of the [Fortress window](fortress-window.md) sets labors for the dwarves the AI runs, so a fortress can say "only Urist farms". Its table shows who does what.

A work detail is a group with a name. It lists labors, the dwarves picked for it, and one mode:

- **Everybody does this**: all dwarves may do these labors.
- **Only selected do this**: only the picked dwarves may.
- **Nobody does this**: nobody may, picked or not. A ban wins over every other detail.

A dwarf can also have its own rule: click its square in the table to say always, then never, then back to what the groups say. A fortress nobody has organised works as it always has: with no detail saying otherwise, every dwarf may do everything.

Work details never take work away from a player: the dwarf you are playing may always do its own work.

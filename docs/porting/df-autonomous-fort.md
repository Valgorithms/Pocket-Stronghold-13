# Autonomous fortress building and trade-driven labor

Source references (Dwarf Fortress Wiki MediaWiki API):
- <https://dwarffortresswiki.org/index.php/Quickstart_guide> ("From Caravan to Happy Dwarves": entryway delving, damp-stone flood avoidance, segregated stockpiles keeping stone and wood out of general/food piles, underground plump-helmet farming, core workshops, bedrooms, meeting hall/tavern, brewing/cooking, and trade depot)
- <https://dwarffortresswiki.org/index.php/Labor> (profession/skill specialization alongside "Everybody does this" work details)
- <https://dwarffortresswiki.org/index.php/Stockpile> (specific stockpile precedence over general catch-all stockpiles, and unloading the embark wagon before breaking it down for timber)

## What PS13 ports

1. **Immediate embark activation**: Unclaimed embark dwarves wake under `/datum/ai_controller/dwarf` as soon as the first wagon arrives (when `ai_work` is enabled), while remaining claimable by joining players or observer ghosts.
2. **Trade-specialized labor priority (`dwarf_ai_work_by_trade`)**: Within the labors allowed by `work_details.dm`, AI dwarves prioritize work matching their embark profession and trained skills (`Miner`, `Woodcutter`, `Mason`/`Builder`, `Farmer`, `Cook`, `Blacksmith`) before pitching in on general colony tasks.
3. **Staged underground stronghold architect (`check_fort_plan` in `dwarf_fort_builder.dm`)**:
   - Adopts an existing player-dug entrance staircase `(0 -> -1)` near the wagon, or picks a dry cardinal-landed surface tile to dig stairs down into rock storey `-1`.
   - Checks damp-stone (including diagonal fluid neighbors and surface water/channels overhead) and `CAVE_IN_SPAN` support before marking rock designations.
   - Expands in four stages along a 3-tile-wide underground main corridor:
     - **Stage 1**: 1-tile airlock doorway, job board, and segregated stockpiles (`food`, `drink`, `stone and wood`, `anything`), with specific stockpiles taking precedence over `anything` during hauling and cross-storey wagon crate unloading.
     - **Stage 2**: Underground muddy farm room (gathering surface dirt to spread `/obj/structure/farm_plot/muddy`, then sowing and weeding crops) and core craft workshops (`carpenter's table`, `workbench`, `craftsdwarf's table`).
     - **Stage 3**: Private `2x2` bedrooms scaled to `population()`, a furnished `tavern` (tables, chairs, drink barrel), and a `temple`.
     - **Stage 4-5**: Brewery & kitchen wing (`quern`, `brewery`, barrels, `stove`, `oven`), smithy (`smelter`, `forge`, `anvil`, quench barrel), textiles & hospital (`loom`, `tailor's table`, `hospital_bed`), tombs (`sarcophagus`) when fallen dwarves need burial, and a surface `trade_depot`.
4. **Raw material & maintenance loop**:
   - Woodcutters split large logs, saw logs into planks (keeping a small fuel reserve when coal is absent), fell trees across storeys when timber drops low, and break down the emptied embark wagon into logs.
   - Masons chisel mined rough rocks into stone bricks, supply and build wall/floor and structure blueprints across storeys, and smooth and engrave underground room floors once brick needs are met.
   - Blacksmiths and crafters smelt mined ore and replenish essential colony tools, cookware, grain sacks, and cups.
   - Leaders and managers can pause or resume new autonomous architectural plans via `Toggle Auto-Build` (`auto_fort`, persisted in `fortress_save.dm`).

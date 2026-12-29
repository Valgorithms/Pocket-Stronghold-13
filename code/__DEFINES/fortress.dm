// Fortress titles, after Dwarf Fortress's fortress ranks.
#define CALENDAR_SPRING 1
#define CALENDAR_SUMMER 2
#define CALENDAR_AUTUMN 3
#define CALENDAR_WINTER 4
/// Embark site temperature (0 to 100) from which winter never freezes the surface.
#define CALENDAR_WARM_SITE 65

/// Minutes of play in a day of the fortress (daylight.dm). A season is two days.
#define FORTRESS_DAY 15
/// Minutes into the day at which it is night, until the next day begins.
#define FORTRESS_NIGHTFALL 11

/// What falls from the sky (weather.dm).
#define FALLING_RAIN "rain"
#define FALLING_SNOW "snow"
#define FALLING_FOUL "foul"
/// A site is evil land from this much evil (0 to 100, evil_lands.dm). The map calls it sinister.
#define EVIL_LAND 66

#define FORTRESS_TITLE_OUTPOST 1
#define FORTRESS_TITLE_HAMLET 2
#define FORTRESS_TITLE_VILLAGE 3
#define FORTRESS_TITLE_TOWN 4
#define FORTRESS_TITLE_CITY 5
#define FORTRESS_TITLE_METROPOLIS 6


// Job board order states.
#define JOB_ORDER_OPEN "open"
#define JOB_ORDER_CLAIMED "claimed"
#define JOB_ORDER_CHECK "awaiting check"
#define JOB_ORDER_DONE "done"
/// A typed order: haul goods to a stockpile. The dwarf AI works these; others are free text.
#define JOB_ORDER_KIND_HAUL "haul"
/// A typed order: make an amount of a workshop recipe's result.
#define JOB_ORDER_KIND_MAKE "make"
/// The most of one thing a workshop order can ask for.
#define WORKSHOP_ORDER_MAX_AMOUNT 20
/// Most orders on the board that are not yet done.
#define JOB_BOARD_MAX_OPEN 20

// Work order rules (work_orders.dm), after Dwarf Fortress's work orders.
/// Never restarts.
#define WORK_FREQUENCY_ONE_TIME "one-time"
#define WORK_FREQUENCY_DAILY "daily"
#define WORK_FREQUENCY_MONTHLY "monthly"
#define WORK_FREQUENCY_SEASONALLY "seasonally"
#define WORK_FREQUENCY_YEARLY "yearly"

/// A condition asks how much of a kind of goods the stockpiles hold.
#define WORK_CHECK_STOCKPILE "stockpile"
/// A condition asks how much of a kind of goods lies loose, outside every stockpile.
#define WORK_CHECK_ANYWHERE "anywhere"

#define WORK_COMP_AT_LEAST "at least"
#define WORK_COMP_AT_MOST "at most"
#define WORK_COMP_GREATER "more than"
#define WORK_COMP_LESS "less than"
#define WORK_COMP_EXACTLY "exactly"
#define WORK_COMP_NOT "not exactly"

/// Keys of work_goods_counts(): the kinds in the stockpiles, and the kinds lying loose.
#define WORK_COUNTS_STOCKPILE "stockpile"
#define WORK_COUNTS_LOOSE "loose"

/// The most conditions one order may carry.
#define WORK_ORDER_MAX_CONDITIONS 4
/// The most repeat orders one fortress may keep.
#define WORK_ORDER_MAX_REPEATING 12
/// The largest amount a condition may ask for.
#define WORK_CONDITION_MAX_AMOUNT 999

// Fortress positions.
#define FORTRESS_POSITION_MANAGER "manager"
#define FORTRESS_POSITION_MAYOR "mayor"
#define FORTRESS_POSITION_BROKER "broker"
#define FORTRESS_POSITION_SHERIFF "sheriff"
#define FORTRESS_POSITION_COMMANDER "militia commander"
#define FORTRESS_POSITION_DOCTOR "chief medical dwarf"
#define FORTRESS_POSITION_SCHOLAR "scholar"

/// The stockpile kind of a pasture (husbandry.dm).
#define FORTRESS_PASTURE "pasture"
#define FORTRESS_TAVERN "tavern"
#define FORTRESS_TEMPLE "temple"
// Rooms that belong to a dwarf (rooms.dm).
#define FORTRESS_BEDROOM "bedroom"
#define FORTRESS_OFFICE "office"
#define FORTRESS_TOMB "tomb"
/// The kind of zone squads train in (training.dm).
#define FORTRESS_BARRACKS "barracks"
/// Where dwarves show each other their crafts (guilds.dm), and where they read and study (libraries.dm).
#define FORTRESS_GUILDHALL "guildhall"
#define FORTRESS_LIBRARY "library"
/// Where statues, artifacts and trophies are shown (museums.dm).
#define FORTRESS_MUSEUM "museum"

// Stockpiles and other zones (stockpiles.dm).
/// The kind of a stockpile that takes everything.
#define STOCKPILE_ANYTHING "anything"
/// The most tiles a zone can be from side to side.
#define STOCKPILE_MAX_SIDE 10
/// The most stockpiles and other zones a fortress keeps, its rooms not counted.
#define STOCKPILE_MAX_COUNT 20

// Work marked out on the map (dwarf_labour.dm).
#define DESIGNATE_DIG "dig"
#define DESIGNATE_CHOP "chop"
#define DESIGNATE_CHANNEL "channel"
#define DESIGNATE_STAIRS "stairs"
/// The most tiles marked at once.
#define DESIGNATE_MAX 400
/// The most tiles one box of marks can be from side to side.
#define DESIGNATE_MAX_SIDE 20

// How far along a room of the overseer's is (dwarf_ai/overseer).
#define OVERSEER_DIGGING 1
#define OVERSEER_FURNISHING 2
#define OVERSEER_DONE 3
/// The rooms along the corridors of one level: twelve before the stairs and eight behind them.
#define OVERSEER_SLOTS 20
/// Levels it uses: a dwarf finds its way over no more storeys than these at once.
#define OVERSEER_LEVELS DWARF_AI_MAX_STOREY_DELTA
/// With no more planks than this about, they go into the first workshop before any other room.
#define OVERSEER_WORKSHOP_PLANKS 24
/// How long somebody who spoke to Ada waits for the model before a plain answer comes.
#define ADA_TALK_TIMEOUT (40 SECONDS)

// Fortress Mode: a fortress record's state in the lobby's store (fortress_store.dm)
#define FORTRESS_STATE_QUEUED "queued"
#define FORTRESS_STATE_LOADING "loading"
#define FORTRESS_STATE_RUNNING "running"
#define FORTRESS_STATE_PARKED "parked"

/// How long a fortress slot warns its players before an admin's shut down from the lobby
/// saves and stops it (fortress_admin.dm).
#define FORTRESS_STOP_WARNING (10 SECONDS)

/// What fortress_clean_name() takes, as players read it.
#define FORTRESS_NAME_RULE "A name has 2 to 32 letters, digits, spaces, ' and -."

// Embark preparation (dwarfs/code/modules/lobby/embark_plan.dm).
#define EMBARK_DWARVES 7
/// What a first wagon may cost, unless the world's settings say otherwise.
#define EMBARK_POINTS 1000
#define EMBARK_MAX_SKILL SKILL_LEVEL_PROFICIENT
#define EMBARK_TEMPLATE_LIMIT 10
#define EMBARK_SUPPLY_LIMIT 99
#define EMBARK_TEMPLATE_FOLDER "data/embark_templates/"

// Home civilization (dwarfs/code/modules/fortress/home_civ.dm): fixed migrant waves before wealth counts.
#define HOME_FIXED_WAVES 2

// NPC economy (dwarfs/code/modules/economy/).
/// How much a caravan wagon carries, in trade weight.
#define CARAVAN_CAPACITY 300
/// Minutes of play in a caravan year.
#define CARAVAN_YEAR_MINUTES 120
/// Caravan merchants' mood bounds: at the bottom they leave insulted.
#define CARAVAN_MOOD_MIN -5
#define CARAVAN_MOOD_MAX 10

/// Trait source that keeps an unplayed dwarf asleep until a player takes it.
#define FORTRESS_ASLEEP_TRAIT "fortress_asleep"

// Hidden threats (hidden_threats.dm): /mob/living/var/skulking.
/// Nobody has seen it yet.
#define SKULK_HIDDEN 1
/// It was seen, and runs.
#define SKULK_SEEN 2
/// Over the storeys' own invisibility (STOREY_INVISIBILITY), under what ghosts see.
#define SKULK_INVISIBILITY 45
/// Things kobold thieves have to get away with before kobolds come in bands.
#define THEFTS_FOR_AMBUSH 4
/// What a vampire has, and what somebody in a snatcher's sack has.
#define VAMPIRE_TRAIT "vampire"
#define SNATCHED_TRAIT "snatched"
/// What a child has (children.dm).
#define CHILD_TRAIT "child"
/// What a temple is worth at least; less makes a shrine.
#define TEMPLE_VALUE 500
/// What a place is worth from which it is a guildhall and not a meeting place.
#define GUILDHALL_VALUE 400

// Standing orders of a siege engine (siege_engines.dm).
#define SIEGE_ORDER_IDLE 0
#define SIEGE_ORDER_LOADED 1
#define SIEGE_ORDER_FIRE 2

// What attackers can do about a way that is shut (siege_breach.dm), for siege_find_way().
/// They have a battering ram for walls, gates and raised bridges.
#define SIEGE_MEANS_RAM (1<<0)
/// They have planks for water, channels and holes.
#define SIEGE_MEANS_PLANKS (1<<1)
/// They have earth for channels.
#define SIEGE_MEANS_EARTH (1<<2)
/// The way is for an engine on wheels: open, without a step up or down, and right to the goal.
#define SIEGE_MEANS_WHEELS (1<<3)
// What /datum/fortress_siege/var/obstacles holds of each: where it is, and the tile before it.
#define OBSTACLE_TURF 1
#define OBSTACLE_STOREY 2
#define OBSTACLE_FROM 3
#define OBSTACLE_FROM_STOREY 4

// Work details (work_details.dm), after Dwarf Fortress's labors: who may do what.
// A skill is how well a dwarf does a job; a labor is whether it may do it at all.
#define FORTRESS_LABOR_WORKSHOP "workshop"
#define FORTRESS_LABOR_MINE "mine"
#define FORTRESS_LABOR_FARM "farm"
#define FORTRESS_LABOR_FISH "fish"
#define FORTRESS_LABOR_HUNT "hunt"
#define FORTRESS_LABOR_HAUL "haul"
#define FORTRESS_LABOR_TIDY "tidy"
#define FORTRESS_LABOR_SOCIALISE "socialise"
#define FORTRESS_LABOR_DEFENCE "defence"

// When the fortress's hunters go out (hunting.dm).
#define HUNT_NEVER "never"
#define HUNT_SHORT "short"
#define HUNT_ALWAYS "always"
/// The most hunters a fortress may have out at once.
#define HUNTERS_MOST 6

/// A detail's mode, as DF assigns work details.
#define WORK_DETAIL_ONLY "only"
#define WORK_DETAIL_EVERYONE "everyone"
#define WORK_DETAIL_NOBODY "nobody"

/// The name of the fortress's own default detail.
#define WORK_DETAIL_DEFAULT "Everyone"
/// The most named details one fortress may keep.
#define WORK_DETAIL_MAX 16

// Squad orders (dwarfs/code/modules/fortress/squads.dm), read by the dwarf AI too.
/// The most dwarves in a squad.
#define SQUAD_MAX_MEMBERS 10
#define SQUAD_ORDER_NONE "none"
#define SQUAD_ORDER_STATION "station"
#define SQUAD_ORDER_ARMS "call to arms"
#define SQUAD_ORDER_TRAIN "train"
#define SQUAD_ORDER_PATROL "patrol"
#define SQUAD_ORDER_KILL "kill"
/// An enemy with this much health left is worth the last of a squad: they stay at it down to this share of their own.
#define SQUAD_LAST_BLOWS 500
#define SQUAD_LAST_HEALTH 0.05
#define SQUAD_ORDER_MISSION "mission"

/// Where a mission is (missions.dm, mission_steps.dm, marching.dm).
#define MISSION_GATHERING "gathering"
#define MISSION_OUTBOUND "outbound"
#define MISSION_THERE "there"
#define MISSION_INBOUND "inbound"
/// Minutes a mission takes beside the way.
#define MISSION_STAY 2
/// Wounds at which somebody away from home falls.
#define MISSION_FALLS_AT 85
/// Chance that whoever falls is dead.
#define MISSION_DEATH_CHANCE 35
/// Chance that comrades who flee carry a fallen soldier with them.
#define MISSION_CARRY_CHANCE 40

/// How many "flame1".. states icons/effects/fire.dmi has: the same flame, each at its own pace.
#define FIRE_FLAME_STATES 5

// Burrows & civilian alerts (dwarfs/code/modules/fortress/burrows.dm), after DF's burrows.
#define BURROW_MAX_COUNT 20
#define BURROW_MAX_SIDE 30
#define BURROW_MAX_NAME 32
#define BURROW_MAX_DESC 120

// Stress breakdown states (dwarfs/code/modules/fortress/stress.dm).
#define STRESS_BREAKDOWN_MELANCHOLY "melancholy"
#define STRESS_BREAKDOWN_TANTRUM "tantrum"
#define STRESS_BREAKDOWN_BERSERK "berserk"

// Medicine (medicine.dm)
#define BROKEN_BONE_TRAIT "broken_bone"
/// Seconds an arm or a leg left alone takes to knit.
#define BONE_KNIT_TIME 2400
/// From this much on an infection is cut out on a surgery table.
#define INFECTION_DEEP 20
#define INFECTION_GRAVE 60
#define INFECTION_MAX 100
#define SURGERY_SET "set"
#define SURGERY_CLEAN "clean"
#define SURGERY_FIT "fit"

// Loose water and magma (dwarfs/code/modules/liquids).
#define LIQUID_WATER "water"
#define LIQUID_MAGMA "lava"
/// The most a tile holds, as in Dwarf Fortress.
#define LIQUID_FULL 7
/// From this depth on nobody wades through it for no reason.
#define LIQUID_DEEP 4
/// Over the head of somebody who stands on the floor.
#define LIQUID_OVERHEAD 6
/// Over the head of somebody who lies in it.
#define LIQUID_OVERHEAD_LYING 3

/// Magma moves once in this many turns.
#define LIQUID_MAGMA_PACE 4

// Power from wind and water (dwarfs/code/modules/power), in the measures of Dwarf Fortress.
#define WIND_STILL 0
#define WIND_LIGHT 1
#define WIND_FRESH 2
/// What a windmill gives for each step of the wind.
#define POWER_WINDMILL 20
#define POWER_WATER_WHEEL 90
/// What each of them takes, at work or not.
#define POWER_AXLE 1
#define POWER_GEARS 5
#define POWER_MACHINE 10

// What a screw pump is ordered to do by dwarves nobody plays.
#define PUMP_ORDER_IDLE "idle"
#define PUMP_ORDER_WORK "work"

// Cross-storey dwarf AI pathfinding bounds (dwarf_movement.dm).
#define DWARF_AI_PATH_RANGE 40
/// A pocket of at most this many tiles is one that somebody is shut in.
#define DWARF_POCKET 6
/// The dwarf AI picks no more of a crop while the world has this many of it that aren't rotten.
#define CROP_PLENTY 100
/// A harvest gives no more seeds of a kind while there are this many of them, as in Dwarf Fortress.
#define SEED_LIMIT 200
/// Minutes of play until a rotten crop falls to dust.
#define CROP_CRUMBLES 60
/// A harvest gives nothing more of a crop while the world has this many of it that aren't rotten.
#define CROP_LIMIT 500
/// With this many things in the world the dwarf AI neither makes nor gathers anything new but crops.
#define FORTRESS_ITEM_LIMIT 10000
/// Of one crop or seeds lying on one tile of a saved world no more than this come back, and only CROP_HEAP_FEW
/// once SEED_LIMIT of them are there (world_save.dm).
#define CROP_HEAP 50
#define CROP_HEAP_FEW 10
#define DWARF_AI_MAX_STOREY_DELTA 4

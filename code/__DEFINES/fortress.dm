// Fortress titles, after Dwarf Fortress's fortress ranks.
#define CALENDAR_SPRING 1
#define CALENDAR_SUMMER 2
#define CALENDAR_AUTUMN 3
#define CALENDAR_WINTER 4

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

// Fortress positions.
#define FORTRESS_POSITION_MANAGER "manager"
#define FORTRESS_POSITION_MAYOR "mayor"
#define FORTRESS_POSITION_BROKER "broker"
#define FORTRESS_POSITION_SHERIFF "sheriff"
#define FORTRESS_POSITION_COMMANDER "militia commander"
#define FORTRESS_POSITION_DOCTOR "chief medical dwarf"

/// The stockpile kind of a pasture (husbandry.dm).
#define FORTRESS_PASTURE "pasture"
#define FORTRESS_TAVERN "tavern"
#define FORTRESS_TEMPLE "temple"

// Fortress Mode: a fortress record's state in the lobby's store (fortress_store.dm)
#define FORTRESS_STATE_QUEUED "queued"
#define FORTRESS_STATE_LOADING "loading"
#define FORTRESS_STATE_RUNNING "running"
#define FORTRESS_STATE_PARKED "parked"

/// How long a fortress slot warns its players before an admin's shut down from the lobby
/// saves and stops it (fortress_admin.dm).
#define FORTRESS_STOP_WARNING (10 SECONDS)

// Embark preparation (dwarfs/code/modules/lobby/embark_plan.dm).
#define EMBARK_DWARVES 7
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

// Work details (work_details.dm), after Dwarf Fortress's labors: who may do what.
// A skill is how well a dwarf does a job; a labor is whether it may do it at all.
#define FORTRESS_LABOR_WORKSHOP "workshop"
#define FORTRESS_LABOR_MINE "mine"
#define FORTRESS_LABOR_FARM "farm"
#define FORTRESS_LABOR_HAUL "haul"
#define FORTRESS_LABOR_TIDY "tidy"
#define FORTRESS_LABOR_SOCIALISE "socialise"

/// A detail's mode, as DF assigns work details.
#define WORK_DETAIL_ONLY "only"
#define WORK_DETAIL_EVERYONE "everyone"
#define WORK_DETAIL_NOBODY "nobody"

/// The name of the fortress's own default detail.
#define WORK_DETAIL_DEFAULT "Everyone"
/// The most named details one fortress may keep.
#define WORK_DETAIL_MAX 16

// Squad orders (dwarfs/code/modules/fortress/squads.dm), read by the dwarf AI too.
#define SQUAD_ORDER_NONE "none"
#define SQUAD_ORDER_STATION "station"
#define SQUAD_ORDER_ARMS "call to arms"

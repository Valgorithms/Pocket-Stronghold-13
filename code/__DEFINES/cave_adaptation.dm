// Dwarf Fortress cave adaptation: time underground makes dwarves irritated and
// then nauseated by sunlight; only enduring the sun cures it.
// See docs/porting/df-cave-adaptation.md and dwarfs/code/modules/fortress/cave_adaptation.dm.

#define CAVE_ADAPTATION_STAGE_NONE 0
#define CAVE_ADAPTATION_STAGE_IRRITATED 1
#define CAVE_ADAPTATION_STAGE_NAUSEATED 2

/// Minutes added per SSfortress tick (30 seconds = 0.5 minutes, matching caravan_minutes).
#define CAVE_ADAPTATION_TICK_MINUTES 0.5
/// Underground time before sunlight causes irritation (1 DF year = CARAVAN_YEAR_MINUTES).
#define CAVE_ADAPTATION_IRRITATED_MINUTES CARAVAN_YEAR_MINUTES
/// Underground time before sunlight causes nausea and vomiting (1.5 DF years).
#define CAVE_ADAPTATION_NAUSEATED_MINUTES (CARAVAN_YEAR_MINUTES * 1.5)
/// Maximum accumulated cave adaptation (~2 DF years, matching DF's 800,000-tick cap).
#define CAVE_ADAPTATION_MAX_MINUTES (CARAVAN_YEAR_MINUTES * 2)

/// Mood event category and penalties when a cave-adapted dwarf endures sunlight.
#define CAVE_ADAPTATION_MOOD_CATEGORY "cave_adaptation"
#define CAVE_ADAPTATION_IRRITATED_MOOD -3
#define CAVE_ADAPTATION_NAUSEATED_MOOD -6
#define CAVE_ADAPTATION_MOOD_TIMEOUT (10 MINUTES)

/// Physical symptoms applied when sun sickness hits.
#define CAVE_ADAPTATION_IRRITATED_DIZZINESS 15
#define CAVE_ADAPTATION_IRRITATED_STAMINA 15
#define CAVE_ADAPTATION_NAUSEATED_DIZZINESS 35
#define CAVE_ADAPTATION_NAUSEATED_STAMINA 35

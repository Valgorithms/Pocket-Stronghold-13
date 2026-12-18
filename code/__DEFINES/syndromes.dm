// Syndromes (dwarfs/code/modules/fortress/syndromes.dm), after Dwarf Fortress's
// syndrome tokens (SYN_CONTACT, SYN_INGESTED, SYN_INHALED, SYN_INJECTED).

/// A syndrome is contracted by bodily contact with the substance.
#define SYNDROME_ROUTE_CONTACT (1<<0)
/// A syndrome is contracted by eating or drinking the substance.
#define SYNDROME_ROUTE_INGESTED (1<<1)
/// A syndrome is contracted by inhaling the substance.
#define SYNDROME_ROUTE_INHALED (1<<2)
/// A syndrome is contracted by injecting the substance.
#define SYNDROME_ROUTE_INJECTED (1<<3)
/// Every transmission route, for direct applications that ignore route flags.
#define SYNDROME_ROUTE_ALL (SYNDROME_ROUTE_CONTACT|SYNDROME_ROUTE_INGESTED|SYNDROME_ROUTE_INHALED|SYNDROME_ROUTE_INJECTED)

/// A stage with this duration never expires on its own; only curing ends it.
#define SYNDROME_STAGE_CHRONIC -1

/// Shared identifier of every alcohol's inebriation syndrome (DF's INEBRIATION).
#define SYNDROME_IDENTIFIER_INEBRIATION "INEBRIATION"
/// Concentration added by one alcohol exposure (DF's SYN_CONCENTRATION_ADDED amount).
#define INEBRIATION_CONCENTRATION_ADDED 100
/// Highest concentration inebriation can build to (DF's SYN_CONCENTRATION_ADDED max).
#define INEBRIATION_MAX_CONCENTRATION 1000

// Inebriation stages, after the DF syndrome's symptom timing.
/// Delay before dizziness and nausea can begin.
#define INEBRIATION_DIZZINESS_DELAY (10 SECONDS)
/// Delay before blurry vision, toxin damage and blackout symptoms can begin.
#define INEBRIATION_BLACKOUT_DELAY (20 SECONDS)

// Inebriation thresholds on the existing drunkenness meter.
#define INEBRIATION_DRUNK_THRESHOLD 6
#define INEBRIATION_SLURRING_THRESHOLD 11
#define INEBRIATION_DIZZY_THRESHOLD 41
#define INEBRIATION_VOMIT_THRESHOLD 51
#define INEBRIATION_BLUR_THRESHOLD 61
#define INEBRIATION_BLACKOUT_THRESHOLD 71
#define INEBRIATION_TOX_THRESHOLD 81
#define INEBRIATION_SEVERE_TOX_THRESHOLD 91
#define INEBRIATION_FATAL_THRESHOLD 101

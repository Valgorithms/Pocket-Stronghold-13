/*
fuck jannies
*/

// helpers for modifying jobs, used in various job_changes.dm files

#define MAP_CURRENT_VERSION 1

// traits
// boolean - marks a level as having that property if present
#define ZTRAIT_MARX "Marx"
#define ZTRAIT_FORTRESS "Fortress"
#define ZTRAIT_RESERVED "Transit/Reserved"
#define ZTRAIT_AWAY "Away Mission"
/// Controls whether there's reverb on this zlevel, surface/cave plants behavior etc.
#define ZTRAIT_ABOVE_GROUND "Above Ground"
/// Sets the surface zlevel that is used for spawns etc. (GLOB.surface_z)
#define ZTRAIT_SURFACE "Surface"

// boolean - weather types that occur on the level
#define ZTRAIT_SNOWSTORM "Weather_Snowstorm"
#define ZTRAIT_ASHSTORM "Weather_Ashstorm"
#define ZTRAIT_ACIDRAIN "Weather_Acidrain"

// number - bombcap is multiplied by this before being applied to bombs
#define ZTRAIT_BOMBCAP_MULTIPLIER "Bombcap Multiplier"

// number - default gravity if there's no gravity generators or area overrides present
#define ZTRAIT_GRAVITY "Gravity"

// numeric offsets - e.g. {"Down": -1} means that chasms will fall to z - 1 rather than oblivion
#define ZTRAIT_UP "Up"
#define ZTRAIT_DOWN "Down"

// enum - how space transitions should affect this level
#define ZTRAIT_LINKAGE "Linkage"
	// UNAFFECTED if absent - no space transitions
	#define UNAFFECTED null
	// SELFLOOPING - space transitions always self-loop
	#define SELFLOOPING "Self"
	// CROSSLINKED - mixed in with the cross-linked space pool
	#define CROSSLINKED "Cross"

// string - type path of the z-level's baseturf (defaults to space)
#define ZTRAIT_BASETURF "Baseturf"

/// string - type path for a generator for select z-level
#define ZTRAIT_GENERATOR "Generator"
/// Generators of the rock storeys under a level, storey -1 first (dwarfs/code/modules/storeys/storey_rock.dm).
#define ZTRAIT_ROCK_STOREYS "Rock Storeys"
/// Generators of the storeys over a level, storey 1 first (dwarfs/code/modules/storeys/storey_surface.dm).
#define ZTRAIT_SKY_STOREYS "Sky Storeys"

// default trait definitions, used by SSmapping
#define ZTRAITS_MARX list(ZTRAIT_MARX = TRUE)
#define ZTRAITS_FORTRESS list(ZTRAIT_LINKAGE = CROSSLINKED, ZTRAIT_FORTRESS = TRUE)

#define DL_NAME "name"
#define DL_TRAITS "traits"
#define DECLARE_LEVEL(NAME, TRAITS) list(DL_NAME = NAME, DL_TRAITS = TRAITS)

// must correspond to _basemap.dm for things to work correctly
#define DEFAULT_MAP_TRAITS list(\
	DECLARE_LEVEL("Marx", ZTRAITS_MARX),\
)

//Reserved/Transit turf type
//What the turf is when not being used
#define RESERVED_TURF_TYPE /turf/open

#define BIOME_LOW_HEAT "low_heat"
#define BIOME_LOWMEDIUM_HEAT "lowmedium_heat"
#define BIOME_HIGHMEDIUM_HEAT "highmedium_heat"
#define BIOME_HIGH_HEAT "high_heat"

#define BIOME_LOW_HUMIDITY "low_humidity"
#define BIOME_LOWMEDIUM_HUMIDITY "lowmedium_humidity"
#define BIOME_HIGHMEDIUM_HUMIDITY "highmedium_humidity"
#define BIOME_HIGH_HUMIDITY "high_humidity"

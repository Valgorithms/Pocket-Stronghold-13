// What the shared core (core/, the civ13-core repository) calls things by other names than this game does.

/// Sent when a datum is being deleted.
#define COMSIG_QDELETING COMSIG_PARENT_QDELETING

/// PS13 routes agent_control through /tg/station's /datum/world_topic (1-arg Run with src.addr).
#define CORE_AGENT_API_EXTERNAL_TOPIC 1

/// PS13 routes nomads_lifecycle through /tg/station's /datum/world_topic (1-arg Run with src.addr).
#define CORE_HOST_LIFECYCLE_EXTERNAL_TOPIC 1

/// PS13 registers core discord_watch and discord_play actions on /datum/agent_api.
#define CORE_DISCORD_ACTIVITY_ACTIONS 1

// Included from here and not from tgstation.dme, so that the names in it are known however the includes are sorted.
#include "..\..\core\core\__defines\limbs.dm"
#include "..\..\core\core\__defines\free_view.dm"
#include "..\..\core\core\__defines\fog_view.dm"


/// The subsystem used to tick [/datum/ai_movement] instances. Handling the movement of individual AI instances
PROCESSING_SUBSYSTEM_DEF(ai_movement)
	name = "AI movement"
	flags = SS_KEEP_TIMING|SS_BACKGROUND
	priority = FIRE_PRIORITY_NPC_MOVEMENT
	runlevels = RUNLEVEL_GAME | RUNLEVEL_POSTGAME
	init_order = INIT_ORDER_AI_MOVEMENT
	wait = 1

	///an assoc list of all ai_movement types. Assoc type to instance
	var/list/movement_types

/datum/controller/subsystem/processing/ai_movement/Initialize(timeofday)
	SetupAIMovementInstances()
	return ..()

/// How long it is from one step to the next for somebody who rests delay in between: they are looked at only once every
/// wait, and step the first time that delay has passed. A step glides for as long, or they stand still before the next.
/datum/controller/subsystem/processing/ai_movement/proc/step_time(delay)
	return (round(delay / wait) + 1) * wait

/datum/controller/subsystem/processing/ai_movement/proc/SetupAIMovementInstances()
	movement_types = list()
	for(var/key as anything in subtypesof(/datum/ai_movement))
		var/datum/ai_movement/ai_movement = new key
		movement_types[key] = ai_movement

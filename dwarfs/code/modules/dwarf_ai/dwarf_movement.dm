// How the dwarf AI walks: a storey-aware path search.
//
// The stock JPS pathfinder only knows turf density, so under the surface it walks
// dwarves into undug rock storeys. This one searches the walker's own storey with
// storey_walkable/storey_floor_at (plain turf checks on a map without storeys),
// keeps off tiles with stairs leaving the storey (a step there would change storey),
// and walks through mineral doors, opening them on the way.

/// Longest search, in tiles from the start.
#define DWARF_PATH_RANGE 40
/// Most tiles a search looks at.
#define DWARF_PATH_BUDGET 5000

/// TRUE when mover, on storey, may step from cur onto T.
/proc/dwarf_ai_can_step(atom/movable/mover, turf/cur, turf/T, storey)
	if(!T || !storey_floor_at(T, storey))
		return FALSE
	var/list/doors
	for(var/obj/structure/mineral_door/door in T)
		if(!GLOB.storey_pieces_count || door.storey == storey)
			LAZYADD(doors, door)
	if(T.is_blocked_turf(TRUE, mover, doors, storey = storey))
		return FALSE
	if(GLOB.storey_pieces_count)
		if(storey_piece_at(T, storey, /obj/structure/storey/stairs) || storey_piece_at(cur, storey, /obj/structure/storey/stairs))
			return FALSE
		if(!storey && cur.LinkBlockedWithAccess(T, mover))
			return FALSE
	else if(cur.LinkBlockedWithAccess(T, mover))
		return FALSE
	return TRUE

/// The tiles mover walks to come within min_dist of target on its own storey, or
/// null when it can't. An empty list means it is there already.
/proc/dwarf_ai_path(atom/movable/mover, atom/target, min_dist = 1)
	var/turf/start = get_turf(mover)
	var/turf/goal = get_turf(target)
	if(!start || !goal || start.z != goal.z || !same_storey(mover, target))
		return null
	if(get_dist(start, goal) <= min_dist)
		return list()
	var/storey = storey_of(mover)
	var/list/came_from = list()
	came_from[start] = start
	var/list/queue = list(start)
	var/index = 1
	while(index <= length(queue) && index <= DWARF_PATH_BUDGET)
		var/turf/cur = queue[index++]
		for(var/direction in GLOB.cardinals)
			var/turf/next = get_step(cur, direction)
			if(!next || came_from[next] || get_dist(next, start) > DWARF_PATH_RANGE)
				continue
			came_from[next] = cur
			if(!dwarf_ai_can_step(mover, cur, next, storey))
				continue
			if(get_dist(next, goal) <= min_dist)
				var/list/path = list(next)
				var/turf/step_back = cur
				while(step_back != start)
					path.Insert(1, step_back)
					step_back = came_from[step_back]
				return path
			queue += next
	return null

/datum/ai_movement/dwarf
	max_pathing_attempts = 4

/datum/ai_movement/dwarf/start_moving_towards(datum/ai_controller/controller, atom/current_movement_target)
	controller.movement_path = null
	return ..()

/datum/ai_movement/dwarf/stop_moving_towards(datum/ai_controller/controller)
	controller.movement_path = null
	return ..()

/datum/ai_movement/dwarf/process(delta_time)
	for(var/datum/ai_controller/controller as anything in moving_controllers)
		if(!COOLDOWN_FINISHED(controller, movement_cooldown))
			continue
		COOLDOWN_START(controller, movement_cooldown, controller.movement_delay)

		var/atom/movable/movable_pawn = controller.pawn
		if(!isturf(movable_pawn.loc))
			continue
		var/mob/living/L = movable_pawn
		if(istype(L) && (L.buckled || L.incapacitated(ignore_restraints = TRUE)))
			continue
		if(controller.current_movement_target && !same_storey(movable_pawn, controller.current_movement_target))
			controller.CancelActions()
			continue

		var/minimum_distance = controller.max_target_distance
		for(var/datum/ai_behavior/behavior as anything in controller.current_behaviors)
			minimum_distance = min(minimum_distance, behavior.required_distance)
		if(get_dist(movable_pawn, controller.current_movement_target) <= minimum_distance)
			continue

		if(length(controller.movement_path))
			var/turf/next_step = controller.movement_path[1]
			dwarf_ai_open_doors(movable_pawn, next_step)
			movable_pawn.Move(next_step, get_dir(movable_pawn, next_step), DELAY_TO_GLIDE_SIZE(controller.movement_delay))
			if(get_turf(movable_pawn) == next_step)
				controller.movement_path.Cut(1, 2)
				continue
			var/obj/structure/mineral_door/door = storey_locate(/obj/structure/mineral_door, next_step, movable_pawn)
			if(door?.isSwitchingStates)
				continue // wait for it to open

		// No path yet, or the step failed: search again, a few times at most.
		if(!COOLDOWN_FINISHED(controller, repath_cooldown))
			continue
		controller.pathing_attempts++
		if(controller.pathing_attempts >= max_pathing_attempts)
			controller.CancelActions()
			continue
		COOLDOWN_START(controller, repath_cooldown, 2 SECONDS)
		controller.movement_path = dwarf_ai_path(movable_pawn, controller.current_movement_target, minimum_distance)
		if(isnull(controller.movement_path))
			controller.CancelActions()

/// Opens closed mineral doors on T, on mover's storey, unless they are locked.
/proc/dwarf_ai_open_doors(atom/movable/mover, turf/T)
	for(var/obj/structure/mineral_door/door in T)
		if(door.door_opened || door.isSwitchingStates || !door.anchored)
			continue
		if(GLOB.storey_pieces_count && door.storey != storey_of(mover))
			continue
		if(SEND_SIGNAL(door, COMSIG_TRY_LOCKED_ACTION, mover))
			continue
		INVOKE_ASYNC(door, TYPE_PROC_REF(/obj/structure/mineral_door, SwitchState))

#undef DWARF_PATH_RANGE
#undef DWARF_PATH_BUDGET

// How the dwarf AI walks: a cross-storey path search.
//
// The stock JPS pathfinder only knows turf density, so under the surface it walks
// dwarves into undug rock storeys. This one searches connected storeys with
// storey_walkable/storey_floor_at (plain turf checks on a map without storeys),
// crosses /obj/structure/storey/stairs and /obj/structure/storey/ladder between
// connected storeys, and walks through mineral doors, opening them on the way.

/// Longest horizontal search distance, in tiles from the start.
#define DWARF_PATH_RANGE 40
/// Most (turf, storey) states a search looks at.
#define DWARF_PATH_BUDGET 5000
/// Most storeys a single path search may climb or descend from the start.
#define DWARF_PATH_MAX_STOREY_DELTA 4

/// TRUE when mover, on storey, may step from cur onto T (including via stairs).
/proc/dwarf_ai_can_step(atom/movable/mover, turf/cur, turf/T, storey)
	if(!T)
		return FALSE
	var/dest_storey = GLOB.storey_pieces_count ? storey_step_from(storey, cur, T) : storey
	if(!storey_floor_at(T, dest_storey))
		return FALSE
	var/list/doors
	for(var/obj/structure/mineral_door/door in T)
		if(!GLOB.storey_pieces_count || door.storey == dest_storey)
			LAZYADD(doors, door)
	if(T.is_blocked_turf(TRUE, mover, doors, storey = dest_storey))
		return FALSE
	if(GLOB.storey_pieces_count)
		if(!dest_storey && !storey && cur.LinkBlockedWithAccess(T, mover))
			return FALSE
	else if(cur.LinkBlockedWithAccess(T, mover))
		return FALSE
	return TRUE

/// Target storey for a movement controller's current target.
/proc/dwarf_ai_target_storey(datum/ai_controller/controller, atom/target)
	if(isturf(target) && !isnull(controller?.blackboard["dwarf_target_storey"]))
		return controller.blackboard["dwarf_target_storey"]
	return storey_of(target)

/// Path key for a (turf, storey) state in BFS.
#define DWARF_STATE_KEY(T, S) "[T.x],[T.y],[T.z],[S]"

/// The steps mover takes to come within min_dist of target (on target_storey if given),
/// or null when it can't. Each step is a turf (normal or stairs move) or list(turf, storey)
/// for climbing a ladder. An empty list means it is there already.
/proc/dwarf_ai_path(atom/movable/mover, atom/target, min_dist = 1, target_storey = null)
	var/turf/start = get_turf(mover)
	var/turf/goal = get_turf(target)
	if(!start || !goal || start.z != goal.z)
		return null
	var/start_storey = storey_of(mover)
	var/goal_storey = isnull(target_storey) ? storey_of(target) : target_storey
	if(!GLOB.storey_pieces_count && start_storey != goal_storey)
		return null
	if(start_storey == goal_storey && get_dist(start, goal) <= min_dist)
		return list()
	var/list/came_from = list()
	var/list/step_action = list()
	var/start_key = DWARF_STATE_KEY(start, start_storey)
	came_from[start_key] = start_key
	var/list/queue_turf = list(start)
	var/list/queue_storey = list(start_storey)
	var/index = 1
	while(index <= length(queue_turf) && index <= DWARF_PATH_BUDGET)
		var/turf/cur = queue_turf[index]
		var/cur_storey = queue_storey[index]
		index++
		var/cur_key = DWARF_STATE_KEY(cur, cur_storey)
		for(var/direction in GLOB.cardinals)
			var/turf/next = get_step(cur, direction)
			if(!next || get_dist(next, start) > DWARF_PATH_RANGE)
				continue
			var/next_storey = GLOB.storey_pieces_count ? storey_step_from(cur_storey, cur, next) : cur_storey
			if(abs(next_storey - start_storey) > DWARF_PATH_MAX_STOREY_DELTA)
				continue
			var/next_key = DWARF_STATE_KEY(next, next_storey)
			if(came_from[next_key])
				continue
			came_from[next_key] = cur_key
			if(!dwarf_ai_can_step(mover, cur, next, cur_storey))
				continue
			step_action[next_key] = next
			if(next_storey == goal_storey && get_dist(next, goal) <= min_dist)
				var/list/path = list(next)
				var/back_key = cur_key
				while(back_key != start_key)
					path.Insert(1, step_action[back_key])
					back_key = came_from[back_key]
				return path
			queue_turf += next
			queue_storey += next_storey
		if(GLOB.storey_pieces_count)
			for(var/obj/structure/storey/ladder/L in storey_pieces_on(cur, cur_storey))
				var/other_storey = (L.from_storey == cur_storey) ? L.storey : ((L.storey == cur_storey) ? L.from_storey : null)
				if(isnull(other_storey) || other_storey == cur_storey || abs(other_storey - start_storey) > DWARF_PATH_MAX_STOREY_DELTA)
					continue
				if(storey_wall_at(cur, other_storey))
					continue
				var/other_key = DWARF_STATE_KEY(cur, other_storey)
				if(came_from[other_key])
					continue
				came_from[other_key] = cur_key
				var/list/ladder_step = list(cur, other_storey)
				step_action[other_key] = ladder_step
				if(other_storey == goal_storey && get_dist(cur, goal) <= min_dist)
					var/list/path = list(ladder_step)
					var/back_key = cur_key
					while(back_key != start_key)
						path.Insert(1, step_action[back_key])
						back_key = came_from[back_key]
					return path
				queue_turf += cur
				queue_storey += other_storey
	return null

#undef DWARF_STATE_KEY

/datum/ai_movement/dwarf
	max_pathing_attempts = 4

/datum/ai_movement/dwarf/start_moving_towards(datum/ai_controller/controller, atom/current_movement_target)
	controller.movement_path = null
	return ..()

/datum/ai_movement/dwarf/stop_moving_towards(datum/ai_controller/controller)
	controller.movement_path = null
	controller.blackboard["dwarf_target_storey"] = null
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
		var/atom/target = controller.current_movement_target
		if(!target)
			continue
		var/target_storey = dwarf_ai_target_storey(controller, target)

		var/minimum_distance = controller.max_target_distance
		for(var/datum/ai_behavior/behavior as anything in controller.current_behaviors)
			minimum_distance = min(minimum_distance, behavior.required_distance)
		if(storey_of(movable_pawn) == target_storey && get_dist(movable_pawn, target) <= minimum_distance)
			continue

		if(length(controller.movement_path))
			var/next_entry = controller.movement_path[1]
			if(islist(next_entry))
				var/turf/ladder_turf = next_entry[1]
				var/dest_storey = next_entry[2]
				var/obj/structure/storey/ladder/ladder = storey_piece_at(ladder_turf, storey_of(movable_pawn), /obj/structure/storey/ladder)
				if(get_turf(movable_pawn) == ladder_turf && ladder && (ladder.from_storey == dest_storey || ladder.storey == dest_storey) && !storey_wall_at(ladder_turf, dest_storey))
					if(istype(L))
						L.limb_work_as("climb")
					movable_pawn.set_storey(dest_storey)
					controller.movement_path.Cut(1, 2)
					continue
			else
				var/turf/next_step = next_entry
				var/step_storey = GLOB.storey_pieces_count ? storey_step_target(movable_pawn, get_turf(movable_pawn), next_step) : storey_of(movable_pawn)
				dwarf_ai_open_doors(movable_pawn, next_step, step_storey)
				movable_pawn.Move(next_step, get_dir(movable_pawn, next_step), DELAY_TO_GLIDE_SIZE(controller.movement_delay))
				if(get_turf(movable_pawn) == next_step)
					controller.movement_path.Cut(1, 2)
					continue
				var/obj/structure/mineral_door/door = storey_locate_at(/obj/structure/mineral_door, next_step, step_storey)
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
		controller.movement_path = dwarf_ai_path(movable_pawn, target, minimum_distance, target_storey)
		if(isnull(controller.movement_path))
			controller.CancelActions()

/// Opens closed mineral doors on T, on mover's storey (or dest_storey), unless they are locked.
/proc/dwarf_ai_open_doors(atom/movable/mover, turf/T, dest_storey = null)
	var/check_storey = isnull(dest_storey) ? storey_of(mover) : dest_storey
	for(var/obj/structure/mineral_door/door in T)
		if(door.door_opened || door.isSwitchingStates || !door.anchored)
			continue
		if(GLOB.storey_pieces_count && door.storey != check_storey)
			continue
		if(SEND_SIGNAL(door, COMSIG_TRY_LOCKED_ACTION, mover))
			continue
		INVOKE_ASYNC(door, TYPE_PROC_REF(/obj/structure/mineral_door, SwitchState))

#undef DWARF_PATH_RANGE
#undef DWARF_PATH_BUDGET
#undef DWARF_PATH_MAX_STOREY_DELTA

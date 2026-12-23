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
			var/datum/component/lock/lock = door.GetComponent(/datum/component/lock)
			if(lock?.locked)
				return FALSE
			LAZYADD(doors, door)
	if(T.is_blocked_turf(TRUE, mover, doors, storey = storey))
		return FALSE
	if(GLOB.storey_pieces_count)
		if(storey_piece_at(T, storey, /obj/structure/storey/stairs) || storey_piece_at(cur, storey, /obj/structure/storey/stairs))
			return FALSE
	if(!storey) // off the surface storey_walkable() has seen to it
		var/reverse_dir = get_dir(T, cur)
		for(var/obj/O in T)
			if((O in doors) || (GLOB.storey_pieces_count && !storey_shares(O, storey)))
				continue
			if(!O.CanAStarPass(reverse_dir, mover))
				return FALSE
	// Nobody swaps places with somebody on a chair.
	for(var/mob/living/L in T)
		if(L.buckled && L.density && L != mover && same_storey(L, mover))
			return FALSE
	return !dwarf_ai_fenced(cur, T, storey)

/// TRUE when a fence stands between cur and T, or a gate that can't be walked through that
/// way. A shut gate that opens the way is not one: see dwarf_ai_open_doors().
/proc/dwarf_ai_fenced(turf/cur, turf/T, storey)
	var/direction = get_dir(cur, T)
	for(var/turf/there as anything in list(cur, T))
		var/obj/structure/fence/fence = locate() in there
		if(fence && fence.storey == storey && fence.bars(direction, there == cur))
			return TRUE
		var/obj/structure/gate/gate = locate() in there
		if(gate && gate.storey == storey && (gate.dir & (EAST|WEST)) && (direction & (NORTH|SOUTH)))
			return TRUE
	return FALSE

/// The tiles mover walks to come within min_dist of target on its own storey, or
/// null when it can't. An empty list means it is there already. avoid: tiles to go round.
/proc/dwarf_ai_path(atom/movable/mover, atom/target, min_dist = 1, list/avoid)
	var/turf/start = get_turf(mover)
	var/turf/goal = get_turf(target)
	if(!start || !goal || start.z != goal.z)
		return null
	if(get_dist(start, goal) <= min_dist)
		return list()
	var/storey = storey_of(mover)
	var/list/came_from = list()
	came_from[start] = start
	for(var/turf/T as anything in avoid)
		came_from[T] = T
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

		var/minimum_distance = controller.max_target_distance
		for(var/datum/ai_behavior/behavior as anything in controller.current_behaviors)
			minimum_distance = min(minimum_distance, behavior.required_distance)
		if(get_dist(movable_pawn, controller.current_movement_target) <= minimum_distance)
			continue

		if(length(controller.movement_path))
			var/turf/next_step = controller.movement_path[1]
			if(dwarf_ai_in_the_way(movable_pawn, next_step) && controller.pathing_attempts < max_pathing_attempts - 1)
				controller.pathing_attempts++
				var/list/round = dwarf_ai_path(movable_pawn, controller.current_movement_target, minimum_distance, list(next_step))
				if(length(round))
					controller.movement_path = round
					next_step = round[1]
			dwarf_ai_open_doors(movable_pawn, next_step)
			var/turf/left = movable_pawn.loc
			movable_pawn.Move(next_step, get_dir(movable_pawn, next_step), DELAY_TO_GLIDE_SIZE(controller.movement_delay))
			if(get_turf(movable_pawn) == next_step)
				controller.movement_path.Cut(1, 2)
				dwarf_ai_shut_gate(controller, left)
				if(length(GLOB.memorial_slabs))
					dwarf_ai_pass_memorial(controller) // ghosts.dm
				continue
			var/obj/structure/mineral_door/door = locate() in next_step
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

/// TRUE when somebody stands on T whom mover should walk round: they are at work there, or
/// they won't swap places.
/proc/dwarf_ai_in_the_way(atom/movable/mover, turf/T)
	for(var/mob/living/L in T)
		if(!L.density || !same_storey(L, mover))
			continue
		if(L.buckled || L.a_intent != INTENT_HELP || L.ai_controller?.blackboard["dwarf_busy_until"] > world.time)
			return TRUE
	return FALSE

/// Opens closed doors on T, on mover's storey, unless they are locked, and a fence
/// gate that is shut between mover and T.
/proc/dwarf_ai_open_doors(atom/movable/mover, turf/T)
	var/direction = get_dir(mover, T)
	for(var/turf/there as anything in list(mover.loc, T))
		var/obj/structure/gate/gate = locate() in there
		if(gate && !gate.open && same_storey(gate, mover) && gate.bars(direction, there == mover.loc) && gate.toggle_open())
			var/mob/living/L = mover
			if(istype(L) && L.ai_controller)
				L.ai_controller.blackboard["dwarf_opened_gate"] = WEAKREF(gate)
	for(var/obj/structure/mineral_door/door in T)
		if(door.door_opened || door.isSwitchingStates || !door.anchored)
			continue
		if(GLOB.storey_pieces_count && door.storey != storey_of(mover))
			continue
		if(SEND_SIGNAL(door, COMSIG_TRY_LOCKED_ACTION, mover))
			continue
		INVOKE_ASYNC(door, TYPE_PROC_REF(/obj/structure/mineral_door, SwitchState))

/// Shuts the gate the pawn opened, once it is through and off the tile it left, and the door
/// there if it is one of those who shut doors behind them.
/proc/dwarf_ai_shut_gate(datum/ai_controller/controller, turf/left)
	if(controller.blackboard["dwarf_shuts_doors"])
		var/obj/structure/mineral_door/door = locate() in left
		if(door?.door_opened)
			INVOKE_ASYNC(door, TYPE_PROC_REF(/obj/structure/mineral_door, Close))
	var/datum/weakref/opened = controller.blackboard["dwarf_opened_gate"]
	if(!opened)
		return
	var/obj/structure/gate/gate = opened.resolve()
	if(gate && gate.loc == get_turf(controller.pawn))
		return // still in it
	controller.blackboard -= "dwarf_opened_gate"
	if(gate?.open && gate.loc == left)
		gate.toggle_open()

#undef DWARF_PATH_RANGE
#undef DWARF_PATH_BUDGET

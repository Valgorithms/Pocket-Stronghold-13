// How the dwarf AI walks: a cross-storey path search.
//
// The stock JPS pathfinder only knows turf density, so under the surface it walks
// dwarves into undug rock storeys. This one searches connected storeys with
// storey_walkable/storey_floor_at (plain turf checks on a map without storeys),
// crosses /obj/structure/storey/stairs and /obj/structure/storey/ladder between
// connected storeys, and walks through mineral doors, opening them on the way.

/// Longest horizontal search distance, in tiles from the start.
#define DWARF_PATH_RANGE DWARF_AI_PATH_RANGE
/// Most (turf, storey) states a search looks at.
#define DWARF_PATH_BUDGET 5000
/// Most storeys a single path search may climb or descend from the start.
#define DWARF_PATH_MAX_STOREY_DELTA DWARF_AI_MAX_STOREY_DELTA

/// TRUE when ladder destination on other_storey at T is blocked (surface wall, undug rock, or storey wall).
/proc/dwarf_ai_ladder_blocked(turf/T, other_storey)
	if(!T)
		return TRUE
	if(!other_storey)
		return T.density
	if(STOREY_IS_ROCK(other_storey) && !storey_dug(T, other_storey))
		return TRUE
	return !!storey_wall_at(T, other_storey)

/// TRUE when mover, on storey, may step from cur onto T (including via stairs).
/proc/dwarf_ai_can_step(atom/movable/mover, turf/cur, turf/T, storey, dest_storey = null)
	if(!T)
		return FALSE
	var/has_storeys = GLOB.storey_pieces_count
	if(isnull(dest_storey))
		dest_storey = has_storeys ? storey_step_from(storey, cur, T) : storey
	if(!storey_floor_at(T, dest_storey))
		return FALSE
	// Out of a flood the way leads through it, whatever it is.
	if(liquid_shunned(T, dest_storey) && !liquid_shunned(cur, storey))
		var/mob/living/carbon/human/swimmer = mover
		if(!istype(swimmer) || !swimmer.may_swim || !deep_water(T, dest_storey))
			return FALSE
	if(dwarf_ai_stays_in(mover, cur, storey, T, dest_storey))
		return FALSE
	var/list/doors
	var/reverse_dir = get_dir(T, cur)
	for(var/atom/movable/AM as anything in T) // any storey: checked per-atom below
		if(istype(AM, /obj/structure/mineral_door))
			if(!has_storeys || AM.storey == dest_storey)
				var/datum/component/lock/lock = AM.GetComponent(/datum/component/lock)
				if(lock?.locked)
					return FALSE
				LAZYADD(doors, AM)
			continue
		if(isliving(AM))
			var/mob/living/L = AM
			// Nobody swaps places with somebody on a chair.
			if(L.buckled && L.density && L != mover && (!has_storeys || storey_of(L) == dest_storey))
				return FALSE
			continue
		if(isobj(AM))
			var/obj/O = AM
			if(istype(O, /obj/structure/storey) || istype(O, /obj/structure/gate))
				continue
			if(has_storeys && !storey_shares(O, dest_storey))
				continue
			if(!O.CanAStarPass(reverse_dir, mover))
				return FALSE
	if(T.is_blocked_turf(TRUE, mover, doors, storey = dest_storey))
		return FALSE
	return !dwarf_ai_fenced(cur, T, storey, dest_storey)

/// TRUE when a fence stands between cur, on storey, and T, on dest_storey, or a gate that can't
/// be walked through that way. A shut gate that opens the way is not one: see dwarf_ai_open_doors().
/proc/dwarf_ai_fenced(turf/cur, turf/T, storey, dest_storey = storey)
	var/direction = get_dir(cur, T)
	for(var/turf/there as anything in list(cur, T))
		var/on_storey = there == cur ? storey : dest_storey
		for(var/obj/structure/fence/fence in there) // any storey: checked below
			if(fence.storey == on_storey && fence.bars(direction, there == cur))
				return TRUE
		for(var/obj/structure/gate/gate in there) // any storey: checked below
			if(gate.storey == on_storey && (gate.dir & (EAST|WEST)) && (direction & (NORTH|SOUTH)))
				return TRUE
	return FALSE

/// Target storey for a movement controller's current target.
/proc/dwarf_ai_target_storey(datum/ai_controller/controller, atom/target)
	if(isturf(target) && !isnull(controller?.blackboard["dwarf_target_storey"]))
		return controller.blackboard["dwarf_target_storey"]
	return storey_of(target)

/// TRUE when somebody on cur, on storey, is within min_dist of goal. Next to it means that they can reach it too, not
/// round the corner of two walls or of two crates.
/proc/dwarf_ai_beside(turf/cur, turf/goal, storey, min_dist)
	if(get_dist(cur, goal) > min_dist)
		return FALSE
	if(min_dist != 1 || cur.x == goal.x || cur.y == goal.y)
		return TRUE
	for(var/turf/corner as anything in list(locate(cur.x, goal.y, cur.z), locate(goal.x, cur.y, cur.z)))
		if(corner && (storey ? !storey_wall_at(corner, storey) : !corner.density) && !dwarf_ai_no_reach_over(corner, storey))
			return TRUE
	return FALSE

/// TRUE when something on T, on storey, is too bulky to reach over, as a crate is and a table isn't.
/proc/dwarf_ai_no_reach_over(turf/T, storey)
	for(var/obj/O in T) // any storey: checked below
		if(O.density && !(O.pass_flags_self & LETPASSTHROW) && !(O.flags_1 & ON_BORDER_1) && (!GLOB.storey_pieces_count || storey_shares(O, storey)))
			return TRUE
	return FALSE

/// The tiles mover can walk to from T, on storey, itself included: no more than one over a pocket.
/proc/dwarf_ai_pocket(atom/movable/mover, turf/T, storey)
	. = list(T)
	for(var/i = 1; i <= length(.) && length(.) <= DWARF_POCKET; i++)
		var/turf/cur = .[i]
		for(var/direction in GLOB.cardinals)
			var/turf/next = get_step(cur, direction)
			if(next && !(next in .) && dwarf_ai_can_step(mover, cur, next, storey))
				. += next

/// Whoever is shut in climbs over a crate or the like, as a player does, or goes to another tile of the pocket to try
/// there. TRUE when H does.
/proc/dwarf_ai_climb_out(mob/living/carbon/human/H)
	if(!istype(H) || !isturf(H.loc) || H.buckled || H.ai_controller?.blackboard["dwarf_busy_until"] > world.time || H.incapacitated(ignore_restraints = TRUE))
		return FALSE
	var/turf/here = H.loc
	var/storey = storey_of(H)
	var/list/pocket = dwarf_ai_pocket(H, here, storey)
	if(length(pocket) > DWARF_POCKET)
		return FALSE
	var/obj/hurdle
	var/list/directions = shuffle(GLOB.cardinals)
	for(var/direction in directions)
		var/turf/T = get_step(here, direction)
		if(!T || (T in pocket) || !storey_floor_at(T, storey))
			continue
		for(var/obj/O in T) // any storey: checked below
			if(!O.density || !HAS_TRAIT(O, TRAIT_CLIMBABLE) || (GLOB.storey_pieces_count && !storey_shares(O, storey)))
				continue
			// One with the open beyond it is better than one that leads to the next crate, or that has somebody on it.
			if(!storey_locate_at(/mob/living, T, storey) && length(dwarf_ai_pocket(H, T, storey) - pocket) > DWARF_POCKET / 2)
				hurdle = O
				break
			if(!hurdle || storey_locate_at(/mob/living, get_turf(hurdle), storey))
				hurdle = O
	if(hurdle)
		H.ai_controller?.blackboard["dwarf_busy_until"] = world.time + 7 SECONDS // a crate takes six
		SEND_SIGNAL(hurdle, COMSIG_MOUSEDROPPED_ONTO, H, H)
		return TRUE
	pocket -= here
	for(var/turf/T as anything in shuffle(pocket))
		if(get_dist(here, T) == 1 && (T.x == here.x || T.y == here.y))
			return H.Move(T, get_dir(here, T))
	return FALSE

/// Path key for a (turf, storey) state in A*.
#define DWARF_STATE_KEY(T, S) "[T.x],[T.y],[T.z],[S]"

/// Admissible cross-storey heuristic: each step moves 1 tile cardinally (and optionally 1 storey on stairs) or 1 storey on a ladder.
#define DWARF_PATH_HEURISTIC(T, S, GX, GY, GS, MD) max(max(0, abs(T.x - GX) - MD) + max(0, abs(T.y - GY) - MD), abs(S - GS))

/// The steps mover takes to come within min_dist of target (on target_storey if given),
/// or null when it can't. Each step is a turf (normal or stairs move) or list(turf, storey)
/// for climbing a ladder. An empty list means it is there already. avoid: turfs to go round.
/// Uses an inline binary min-heap A* with O(1) alist() tables and lazy deletion.
/proc/dwarf_ai_path(atom/movable/mover, atom/target, min_dist = 1, target_storey = null, list/avoid)
	var/turf/start = get_turf(mover)
	var/turf/goal = get_turf(target)
	if(!start || !goal || start.z != goal.z)
		return null
	var/start_storey = storey_of(mover)
	var/goal_storey = isnull(target_storey) ? storey_of(target) : target_storey
	if(!GLOB.storey_pieces_count && start_storey != goal_storey)
		return null
	if(start_storey == goal_storey && dwarf_ai_beside(start, goal, start_storey, min_dist))
		return list()
	var/goal_x = goal.x
	var/goal_y = goal.y
	var/list/came_from = alist()
	var/list/step_action = alist()
	var/list/g_score = alist()
	var/start_key = DWARF_STATE_KEY(start, start_storey)
	came_from[start_key] = start_key
	g_score[start_key] = 0
	var/list/heap_f = list(DWARF_PATH_HEURISTIC(start, start_storey, goal_x, goal_y, goal_storey, min_dist))
	var/list/heap_g = list(0)
	var/list/heap_turf = list(start)
	var/list/heap_storey = list(start_storey)
	var/list/heap_key = list(start_key)
	var/heap_len = 1
	var/expanded = 0
	while(heap_len > 0)
		var/cur_g = heap_g[1]
		var/turf/cur = heap_turf[1]
		var/cur_storey = heap_storey[1]
		var/cur_key = heap_key[1]
		var/last_f = heap_f[heap_len]
		var/last_g = heap_g[heap_len]
		var/turf/last_turf = heap_turf[heap_len]
		var/last_storey = heap_storey[heap_len]
		var/last_key = heap_key[heap_len]
		heap_len--
		if(heap_len > 0)
			var/i = 1
			while(TRUE)
				var/left = i * 2
				if(left > heap_len)
					break
				var/right = left + 1
				var/best = left
				var/best_f = heap_f[left]
				var/best_g = heap_g[left]
				if(right <= heap_len)
					var/rf = heap_f[right]
					if(rf < best_f || (rf == best_f && heap_g[right] > best_g))
						best = right
						best_f = rf
						best_g = heap_g[right]
				if(last_f < best_f || (last_f == best_f && last_g >= best_g))
					break
				heap_f[i] = best_f
				heap_g[i] = best_g
				heap_turf[i] = heap_turf[best]
				heap_storey[i] = heap_storey[best]
				heap_key[i] = heap_key[best]
				i = best
			heap_f[i] = last_f
			heap_g[i] = last_g
			heap_turf[i] = last_turf
			heap_storey[i] = last_storey
			heap_key[i] = last_key
		if(cur_g > g_score[cur_key])
			continue
		if(cur_storey == goal_storey && dwarf_ai_beside(cur, goal, cur_storey, min_dist))
			var/list/path = list()
			var/back_key = cur_key
			while(back_key != start_key)
				path += list(step_action[back_key])
				back_key = came_from[back_key]
			var/path_len = length(path)
			for(var/k in 1 to round(path_len / 2))
				path.Swap(k, path_len - k + 1)
			return path
		expanded++
		if(expanded > DWARF_PATH_BUDGET)
			return null
		var/next_g = cur_g + 1
		for(var/direction in GLOB.cardinals)
			var/turf/next = get_step(cur, direction)
			if(!next || get_dist(next, start) > DWARF_PATH_RANGE || (next in avoid))
				continue
			var/next_storey = GLOB.storey_pieces_count ? storey_step_from(cur_storey, cur, next) : cur_storey
			if(abs(next_storey - start_storey) > DWARF_PATH_MAX_STOREY_DELTA)
				continue
			var/next_key = DWARF_STATE_KEY(next, next_storey)
			var/prev_g = g_score[next_key]
			if(!isnull(prev_g) && next_g >= prev_g)
				continue
			if(!dwarf_ai_can_step(mover, cur, next, cur_storey, next_storey))
				continue
			g_score[next_key] = next_g
			came_from[next_key] = cur_key
			step_action[next_key] = next
			var/next_f = next_g + DWARF_PATH_HEURISTIC(next, next_storey, goal_x, goal_y, goal_storey, min_dist)
			heap_len++
			if(heap_len > length(heap_f))
				heap_f += next_f
				heap_g += next_g
				heap_turf += next
				heap_storey += next_storey
				heap_key += next_key
			var/ci = heap_len
			while(ci > 1)
				var/pi = ci >> 1
				var/pf = heap_f[pi]
				if(next_f > pf || (next_f == pf && next_g <= heap_g[pi]))
					break
				heap_f[ci] = pf
				heap_g[ci] = heap_g[pi]
				heap_turf[ci] = heap_turf[pi]
				heap_storey[ci] = heap_storey[pi]
				heap_key[ci] = heap_key[pi]
				ci = pi
			heap_f[ci] = next_f
			heap_g[ci] = next_g
			heap_turf[ci] = next
			heap_storey[ci] = next_storey
			heap_key[ci] = next_key
		if(GLOB.storey_pieces_count)
			for(var/obj/structure/storey/ladder/L in storey_pieces_on(cur, cur_storey))
				var/other_storey = (L.from_storey == cur_storey) ? L.storey : ((L.storey == cur_storey) ? L.from_storey : null)
				if(isnull(other_storey) || other_storey == cur_storey || abs(other_storey - start_storey) > DWARF_PATH_MAX_STOREY_DELTA)
					continue
				if(dwarf_ai_ladder_blocked(cur, other_storey))
					continue
				var/other_key = DWARF_STATE_KEY(cur, other_storey)
				var/prev_lg = g_score[other_key]
				if(!isnull(prev_lg) && next_g >= prev_lg)
					continue
				g_score[other_key] = next_g
				came_from[other_key] = cur_key
				step_action[other_key] = list(cur, other_storey)
				var/other_f = next_g + DWARF_PATH_HEURISTIC(cur, other_storey, goal_x, goal_y, goal_storey, min_dist)
				heap_len++
				if(heap_len > length(heap_f))
					heap_f += other_f
					heap_g += next_g
					heap_turf += cur
					heap_storey += other_storey
					heap_key += other_key
				var/lci = heap_len
				while(lci > 1)
					var/lpi = lci >> 1
					var/lpf = heap_f[lpi]
					if(other_f > lpf || (other_f == lpf && next_g <= heap_g[lpi]))
						break
					heap_f[lci] = lpf
					heap_g[lci] = heap_g[lpi]
					heap_turf[lci] = heap_turf[lpi]
					heap_storey[lci] = heap_storey[lpi]
					heap_key[lci] = heap_key[lpi]
					lci = lpi
				heap_f[lci] = other_f
				heap_g[lci] = next_g
				heap_turf[lci] = cur
				heap_storey[lci] = other_storey
				heap_key[lci] = other_key
	return null

#undef DWARF_PATH_HEURISTIC
#undef DWARF_STATE_KEY

/datum/ai_movement/dwarf
	max_pathing_attempts = 4
	var/list/pending_controllers = list()

/datum/ai_movement/dwarf/start_moving_towards(datum/ai_controller/controller, atom/current_movement_target)
	controller.movement_path = null
	return ..()

/datum/ai_movement/dwarf/stop_moving_towards(datum/ai_controller/controller)
	controller.movement_path = null
	// Whoever has arrived still needs the storey for the work itself: it goes when the behavior is over.
	if(!controller.current_movement_target)
		controller.blackboard["dwarf_target_storey"] = null
	pending_controllers -= controller
	return ..()

/datum/ai_movement/dwarf/process(delta_time)
	if(!length(pending_controllers))
		pending_controllers = moving_controllers.Copy()
	var/list/pending = pending_controllers
	while(length(pending))
		var/datum/ai_controller/controller = pending[length(pending)]
		pending.len--
		if(QDELETED(controller) || !moving_controllers[controller])
			continue
		if(!COOLDOWN_FINISHED(controller, movement_cooldown))
			continue
		COOLDOWN_START(controller, movement_cooldown, controller.movement_delay)

		var/atom/movable/movable_pawn = controller.pawn
		if(!isturf(movable_pawn.loc))
			continue
		var/mob/living/L = movable_pawn
		var/mob/living/simple_animal/livestock/horse/mount = istype(L) ? L.ridden_horse() : null
		// Whoever wants to be somewhere gets up from bed or chair first.
		if(istype(L) && L.stat == CONSCIOUS && (istype(L.buckled, /obj/structure/bed) || istype(L.buckled, /obj/structure/chair)))
			L.buckled.unbuckle_mob(L)
		if(istype(L) && ((L.buckled && !mount) || L.incapacitated(ignore_restraints = TRUE)))
			continue
		var/atom/target = controller.current_movement_target
		if(!target)
			continue
		var/target_storey = dwarf_ai_target_storey(controller, target)

		var/minimum_distance = controller.max_target_distance
		for(var/datum/ai_behavior/behavior as anything in controller.current_behaviors)
			minimum_distance = min(minimum_distance, behavior.required_distance)
		if(storey_of(movable_pawn) == target_storey && dwarf_ai_beside(get_turf(movable_pawn), get_turf(target), target_storey, minimum_distance))
			continue

		dwarf_ai_rejoin_way(controller)
		if(length(controller.movement_path))
			var/next_entry = controller.movement_path[1]
			if(islist(next_entry))
				var/turf/ladder_turf = next_entry[1]
				var/dest_storey = next_entry[2]
				var/obj/structure/storey/ladder/ladder = storey_piece_at(ladder_turf, storey_of(movable_pawn), /obj/structure/storey/ladder)
				if(get_turf(movable_pawn) == ladder_turf && ladder && (ladder.from_storey == dest_storey || ladder.storey == dest_storey) && !dwarf_ai_ladder_blocked(ladder_turf, dest_storey))
					mount?.dismount(L) // no horse climbs a ladder
					if(istype(L))
						L.limb_work_as("climb")
					movable_pawn.set_storey(dest_storey)
					if(istype(L) && L.pulling)
						dwarf_ai_lug_along(L)
					controller.movement_path.Cut(1, 2)
					if(TICK_CHECK)
						return
					continue
			else
				var/turf/next_step = next_entry
				var/step_storey = GLOB.storey_pieces_count ? storey_step_target(movable_pawn, get_turf(movable_pawn), next_step) : storey_of(movable_pawn)
				if(dwarf_ai_in_the_way(movable_pawn, next_step, step_storey) && controller.pathing_attempts < max_pathing_attempts - 1)
					controller.pathing_attempts++
					var/list/round = dwarf_ai_path(movable_pawn, target, minimum_distance, target_storey, list(next_step))
					if(length(round))
						controller.movement_path = round
						if(TICK_CHECK)
							return
						continue // the way round may begin with a ladder
				dwarf_ai_open_doors(movable_pawn, next_step, step_storey)
				var/turf/left = movable_pawn.loc
				if(mount)
					COOLDOWN_START(controller, movement_cooldown, mount.carry_to(next_step, L))
				else
					movable_pawn.Move(next_step, get_dir(movable_pawn, next_step), DELAY_TO_GLIDE_SIZE(SSai_movement.step_time(controller.movement_delay)))
				if(get_turf(movable_pawn) == next_step)
					controller.movement_path.Cut(1, 2)
					dwarf_ai_shut_gate(controller, left)
					if(length(GLOB.memorial_slabs))
						dwarf_ai_pass_memorial(controller) // ghosts.dm
					if(length(GLOB.showpieces))
						dwarf_ai_pass_showpiece(controller) // dwarf_showpieces.dm
					if(TICK_CHECK)
						return
					continue
				var/obj/structure/mineral_door/door = storey_locate_at(/obj/structure/mineral_door, next_step, step_storey)
				if(door?.isSwitchingStates)
					if(TICK_CHECK)
						return
					continue // wait for it to open
				if(dwarf_ai_yield_step(movable_pawn, next_step, step_storey))
					controller.movement_path = null
					if(TICK_CHECK)
						return
					continue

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
			dwarf_ai_climb_out(movable_pawn)
			controller.CancelActions()
		if(TICK_CHECK)
			return

/// Up or down a ladder with whatever L pulls.
/proc/dwarf_ai_lug_along(mob/living/L)
	var/atom/movable/burden = L.pulling
	burden.forceMove(L.loc)
	burden.set_storey(storey_of(L))
	if(L.pulling != burden)
		L.start_pulling(burden, supress_message = TRUE)

/// Whoever was pushed, or swapped places with somebody, goes on from the tile they are on now, or looks for a new way
/// at once when they are no longer beside theirs.
/proc/dwarf_ai_rejoin_way(datum/ai_controller/controller)
	var/list/way = controller.movement_path
	if(!length(way) || islist(way[1]))
		return
	var/turf/here = get_turf(controller.pawn)
	if(way[1] == here)
		way.Cut(1, 2)
	else if(get_dist(here, way[1]) > 1)
		controller.movement_path = null
		controller.pathing_attempts = max(0, controller.pathing_attempts - 1)
		controller.repath_cooldown = 0

/// TRUE when somebody stands on T, on storey, whom mover should walk round: they are at work
/// there, or they won't swap places.
/proc/dwarf_ai_in_the_way(atom/movable/mover, turf/T, storey)
	for(var/mob/living/L in T) // any storey: checked below
		if(!L.density || (GLOB.storey_pieces_count && storey_of(L) != storey))
			continue
		if(L.buckled || L.a_intent != INTENT_HELP || L.ai_controller?.blackboard["dwarf_busy_until"] > world.time)
			return TRUE
	return FALSE

/// Opens closed doors on T, on mover's storey (or dest_storey), unless they are locked, and a
/// fence gate that is shut between mover and T.
/proc/dwarf_ai_open_doors(atom/movable/mover, turf/T, dest_storey = null)
	var/check_storey = isnull(dest_storey) ? storey_of(mover) : dest_storey
	var/direction = get_dir(mover, T)
	for(var/turf/there as anything in list(mover.loc, T))
		var/on_storey = there == T ? check_storey : storey_of(mover)
		for(var/obj/structure/gate/gate in there) // any storey: checked below
			if(gate.open || (GLOB.storey_pieces_count && gate.storey != on_storey) || !gate.bars(direction, there == mover.loc) || !gate.toggle_open())
				continue
			var/mob/living/L = mover
			if(istype(L) && L.ai_controller)
				L.ai_controller.blackboard["dwarf_opened_gate"] = WEAKREF(gate)
	for(var/obj/structure/mineral_door/door in T)
		if(door.door_opened || door.isSwitchingStates || !door.anchored)
			continue
		if(GLOB.storey_pieces_count && door.storey != check_storey)
			continue
		if(SEND_SIGNAL(door, COMSIG_TRY_LOCKED_ACTION, mover))
			continue
		INVOKE_ASYNC(door, TYPE_PROC_REF(/obj/structure/mineral_door, SwitchState))

/// Shuts the gate the pawn opened, once it is through and off the tile it left, and the door
/// there if it is one of those who shut doors behind them.
/proc/dwarf_ai_shut_gate(datum/ai_controller/controller, turf/left)
	if(controller.blackboard["dwarf_shuts_doors"])
		var/obj/structure/mineral_door/door = storey_locate(/obj/structure/mineral_door, left, controller.pawn)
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

/// When a 1-tile stair or corridor step is blocked by another unbuckled AI mob, nudges the
/// idle blocker aside (or steps mover aside) so opposing traffic does not deadlock.
/proc/dwarf_ai_yield_step(atom/movable/mover, turf/blocked, step_storey)
	var/turf/here = get_turf(mover)
	if(!here || !blocked)
		return FALSE
	var/mob/living/blocker
	for(var/mob/living/L in storey_contents_at(blocked, step_storey))
		if(L != mover && L.density && !L.buckled && L.stat == CONSCIOUS && !L.client)
			blocker = L
			break
	if(!blocker)
		return FALSE
	var/blocker_storey = storey_of(blocker)
	for(var/direction in shuffle(GLOB.cardinals))
		var/turf/side = get_step(blocked, direction)
		if(!side || side == here)
			continue
		var/side_storey = GLOB.storey_pieces_count ? storey_step_from(blocker_storey, blocked, side) : blocker_storey
		if(!dwarf_ai_can_step(blocker, blocked, side, blocker_storey, side_storey))
			continue
		if(GLOB.fortress && ishuman(blocker) && !GLOB.fortress.burrow_allows_tile(blocker, side, side_storey))
			continue
		blocker.Move(side, direction)
		if(get_turf(blocker) == side)
			return TRUE
	var/my_storey = storey_of(mover)
	for(var/direction in shuffle(GLOB.cardinals))
		var/turf/side = get_step(here, direction)
		if(!side || side == blocked)
			continue
		var/side_storey = GLOB.storey_pieces_count ? storey_step_from(my_storey, here, side) : my_storey
		if(!dwarf_ai_can_step(mover, here, side, my_storey, side_storey))
			continue
		if(GLOB.fortress && ishuman(mover) && !GLOB.fortress.burrow_allows_tile(mover, side, side_storey))
			continue
		mover.Move(side, direction)
		if(get_turf(mover) == side)
			return TRUE
	return FALSE

#undef DWARF_PATH_RANGE
#undef DWARF_PATH_BUDGET
#undef DWARF_PATH_MAX_STOREY_DELTA

// How attackers find the fortress.
//
// A fortress stands wherever its wagon stopped, so attackers make for the nearest living
// dwarf, not for the middle of the map, and follow it below ground by the same stairs the
// dwarves use. /datum/component/siege_march walks an attacker while it has no prey; its own
// AI fights. Goblins and soldiers take it from their AI (move_to_fortress in
// goblin_behaviors.dm), megabeasts, the undead, siege trolls and forgotten beasts from their
// events, and retreating attackers with the map edge as their goal.
//
// The way is found by siege_find_way(), which knows storeys. It is walked in legs of
// SIEGE_MARCH_LEG tiles so that a path across a whole map is never searched at once. What an army does
// about a way that is shut is in siege_breach.dm.

#define SIEGE_MARCH_LEG 50
/// Tiles looked at for one leg before giving up.
#define SIEGE_MARCH_SEARCH 9000
/// Ways tried in vain before attackers shut in by cliffs or water go around off the map.
#define SIEGE_MARCH_TRIES 4
/// Between two tries that found no way.
#define SIEGE_MARCH_REST (4 SECONDS)
/// What breaking through a thing costs a way, in tiles walked.
#define SIEGE_MARCH_BREAK 12
#define SIEGE_MARCH_DOOR 3
#define SIEGE_MARCH_LOCK 10

/// Who an attack makes for: the nearest living dwarf on attacker's level, the awake first. Null when there is none.
/proc/siege_march_prey(atom/attacker)
	var/turf/here = get_turf(attacker)
	if(!here)
		return null
	var/best = INFINITY
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD || H.z != here.z || H.is_child())
			continue
		var/distance = get_dist(here, H) + (H.stat == CONSCIOUS ? 0 : world.maxx + world.maxy)
		if(distance < best)
			best = distance
			. = H

/// The end of the next leg towards goal: goal itself when it is near, or an open tile on the
/// way. Tries is how many ways have failed so far: each looks farther to the sides.
/proc/siege_march_leg(atom/attacker, turf/goal, tries = 0)
	var/turf/here = get_turf(attacker)
	var/distance = get_dist(here, goal)
	if(distance <= SIEGE_MARCH_LEG)
		return goal
	var/share = SIEGE_MARCH_LEG / distance
	for(var/attempt in 1 + tries * 10 to 20 + tries * 10)
		// Wider each time, to get around lakes and hills.
		var/turf/T = locate(
			clamp(round(here.x + (goal.x - here.x) * share) + rand(-attempt, attempt), 1, world.maxx),
			clamp(round(here.y + (goal.y - here.y) * share) + rand(-attempt, attempt), 1, world.maxy),
			here.z)
		if(siege_step_cost(attacker, T, 0) == 1)
			return T
	return goal

/// TRUE when walker is an armed goblin/war-siege raider able to batter down doors, gates, or fences.
/proc/siege_raider_can_breach(mob/living/walker)
	if(!istype(walker?.ai_controller, /datum/ai_controller/goblin))
		return FALSE
	var/mob/living/carbon/human/H = walker
	if(!istype(H))
		return TRUE
	for(var/obj/item/I in H.held_items + list(H.l_store, H.r_store, H.s_store, H.back))
		if(I && I.force >= 8)
			return TRUE
	return FALSE

/// Batters a blocking door, gate, fence, or structure on T (or between walker and T) with walker's weapon.
/proc/siege_batter_obstacle(mob/living/walker, turf/T, storey = 0)
	if(!istype(walker) || !T || walker.next_move > world.time)
		return FALSE
	var/direction = get_dir(walker, T)
	var/obj/target_obj
	for(var/turf/there as anything in list(get_turf(walker), T))
		if(!there)
			continue
		var/on_storey = there == T ? storey : storey_of(walker)
		for(var/obj/structure/gate/G in there) // any storey: checked below
			if(!G.open && (!GLOB.storey_pieces_count || G.storey == on_storey) && G.bars(direction, there == walker.loc))
				target_obj = G
				break
		if(target_obj)
			break
		for(var/obj/structure/fence/F in there) // any storey: checked below
			if((!GLOB.storey_pieces_count || F.storey == on_storey) && F.bars(direction, there == walker.loc))
				target_obj = F
				break
		if(target_obj)
			break
	if(!target_obj)
		for(var/obj/structure/S as anything in storey_contents_at_or_tile(T, storey))
			if(S.density && !S.CanPass(walker, get_dir(T, walker)))
				target_obj = S
				break
	if(!target_obj)
		return FALSE
	var/mob/living/carbon/human/H = walker
	var/obj/item/W = istype(H) ? H.get_active_held_item() : null
	if(istype(H) && !W)
		for(var/obj/item/I in H.held_items + list(H.l_store, H.r_store, H.s_store, H.back))
			if(I && I.force >= 8)
				H.put_in_active_hand(I)
				W = H.get_active_held_item()
				break
	walker.face_atom(target_obj)
	walker.a_intent = INTENT_HARM
	walker.changeNext_move(W ? W.melee_cd : CLICK_CD_MELEE)
	if(W && istype(H))
		H.limb_use(target_obj, W)
	target_obj.take_damage(W ? max(W.force, 12) : 12, BRUTE, "melee", TRUE)
	walker.visible_message(span_danger("[walker] batters [target_obj][W ? " with [W]" : ""]!"))
	return TRUE

/proc/storey_contents_at_or_tile(turf/T, storey = 0)
	if(!T || !GLOB.storey_pieces_count)
		return T
	. = list()
	STOREY_ENSURE(T, storey)
	for(var/atom/movable/A as anything in T) // any storey: filtered to storey
		if(A.storey == storey)
			. += A

/// What a step onto storey of T costs walker: 1 when it is open, more when something there has
/// to be opened or broken, 0 when there is no way through.
/proc/siege_step_cost(mob/living/walker, turf/T, storey)
	. = 1
	var/mob/living/simple_animal/hostile/beast = walker
	var/smashes = istype(beast) ? beast.environment_smash : 0
	var/raider_breaches = siege_raider_can_breach(walker)
	if(!storey)
		if(islava(T) || ((isopenspace(T) || istype(T, /turf/open/water)) && !siege_footing(T)))
			return 0
		if(T.density)
			if(!iswallturf(T) || !(smashes & (ENVIRONMENT_SMASH_WALLS | ENVIRONMENT_SMASH_RWALLS)))
				return 0
			. = SIEGE_MARCH_BREAK
	else if(!storey_walkable(T, storey))
		return 0
	if(liquid_shunned(T, storey))
		return 0
	for(var/obj/O in T)
		if(GLOB.storey_pieces_count && !storey_shares(O, storey))
			continue
		if(istype(O, /obj/structure/gate))
			var/obj/structure/gate/G = O
			if(!G.open)
				var/datum/component/lock/glock = G.GetComponent(/datum/component/lock)
				if(glock?.locked)
					if(smashes >= ENVIRONMENT_SMASH_STRUCTURES || raider_breaches)
						. = max(., SIEGE_MARCH_BREAK)
					else
						return 0
				else if(iscarbon(walker))
					. = max(., SIEGE_MARCH_DOOR)
				else if(smashes >= ENVIRONMENT_SMASH_STRUCTURES)
					. = max(., SIEGE_MARCH_BREAK)
				else
					return 0
			continue
		if(istype(O, /obj/structure/fence))
			var/obj/structure/fence/F = O
			if(walker && isturf(walker.loc) && get_dist(walker, T) == 1 && F.bars(get_dir(walker, T), FALSE))
				if(smashes >= ENVIRONMENT_SMASH_STRUCTURES || raider_breaches)
					. = max(., SIEGE_MARCH_BREAK)
				else
					return 0
			continue
		if(!O.density || O.CanPass(walker, get_dir(T, walker)))
			continue
		if(istype(O, /obj/structure/mineral_door) && (iscarbon(walker) || walker.picks_locks))
			var/datum/component/lock/lock = O.GetComponent(/datum/component/lock)
			if(lock?.locked)
				if(walker.picks_locks)
					. = max(., SIEGE_MARCH_LOCK)
					. = max(., SIEGE_MARCH_DOOR)
				else if(raider_breaches)
					. = max(., SIEGE_MARCH_BREAK)
				else
					return 0
			else
				. = max(., SIEGE_MARCH_DOOR)
		else if(isstructure(O) && (smashes >= ENVIRONMENT_SMASH_STRUCTURES || raider_breaches))
			. = max(., SIEGE_MARCH_BREAK)
		else
			return 0

/// The way for walker to within one step of storey of goal, as a list of list(turf, storey),
/// or null. Sleeps when the search is long. means: what they can use on the way, SIEGE_MEANS_* (siege_breach.dm).
/proc/siege_find_way(mob/living/walker, turf/goal, goal_storey = 0, means = 0, turf/start)
	start ||= get_turf(walker)
	if(!start || !goal || start.z != goal.z)
		return null
	var/goal_x = goal.x
	var/goal_y = goal.y
	var/has_storeys = GLOB.storey_pieces_count
	// Tiles reached, by number: where, how far, and from which.
	var/list/turfs = list(start)
	var/list/storeys = list(walker.storey)
	var/list/costs = list(0)
	var/list/froms = list(0)
	// Per storey (integer key), turf = the best cost so far (alist for O(1) lookup).
	var/list/best = alist()
	var/list/start_best = alist()
	start_best[start] = 0
	best[walker.storey] = start_best
	// Tiles still to look from, by cost plus distance left. Costs are whole, so no sorting.
	var/first = abs(start.x - goal_x) + abs(start.y - goal_y) + 1
	var/list/open = list()
	open.len = first
	open[first] = list(1)
	var/looked = 0
	var/bucket = first
	while(bucket <= length(open))
		var/list/here = open[bucket]
		if(!length(here))
			bucket++
			continue
		var/n = here[length(here)]
		here.len--
		var/turf/T = turfs[n]
		var/storey = storeys[n]
		var/cost = costs[n]
		var/list/cur_best = best[storey]
		if(cur_best[T] < cost)
			continue
		if(storey == goal_storey && get_dist(T, goal) <= ((means & SIEGE_MEANS_WHEELS) ? 0 : 1))
			var/list/way = list()
			while(froms[n])
				way += list(list(turfs[n], storeys[n]))
				n = froms[n]
			var/way_len = length(way)
			for(var/k in 1 to round(way_len / 2))
				way.Swap(k, way_len - k + 1)
			return way
		if(++looked > SIEGE_MARCH_SEARCH)
			return null
		CHECK_TICK
		if(QDELETED(walker))
			return null
		for(var/dir in GLOB.cardinals)
			var/turf/next = get_step(T, dir)
			if(!next)
				continue
			var/next_storey = has_storeys ? storey_step_from(storey, T, next) : storey
			var/list/known = best[next_storey]
			if(!known)
				known = alist()
				best[next_storey] = known
			var/prev_cost = known[next]
			if(!isnull(prev_cost) && prev_cost <= cost + 1)
				continue
			var/step_cost = siege_step_cost(walker, next, next_storey)
			if(means)
				step_cost = siege_means_cost(walker, next, next_storey, storey, step_cost, means)
			if(!step_cost)
				continue
			var/total = cost + step_cost
			if(!isnull(prev_cost) && prev_cost <= total)
				continue
			known[next] = total
			turfs += next
			storeys += next_storey
			costs += total
			froms += n
			var/place = total + abs(next.x - goal_x) + abs(next.y - goal_y) + 1
			if(place > length(open))
				open.len = place
			var/list/target_bucket = open[place]
			if(!target_bucket)
				target_bucket = list()
				open[place] = target_bucket
			target_bucket += length(turfs)
			if(place < bucket)
				bucket = place
	return null

/// An attacker with no way to the fortress leaves by the map edge and comes in from another
/// side. Returns TRUE if it moved. It never does so in sight of a player.
/proc/siege_go_around(mob/living/attacker)
	if(!length(GLOB.start_landmarks_map_edge) || siege_breaching(attacker))
		return FALSE
	var/turf/arrival = get_turf(pick(GLOB.start_landmarks_map_edge))
	if(!arrival || arrival.z != attacker.z)
		return FALSE
	for(var/mob/M as anything in GLOB.player_list)
		if(M.z == attacker.z && (get_dist(M, attacker) <= 12 || get_dist(M, arrival) <= 12))
			return FALSE
	attacker.forceMove(arrival)
	attacker.set_storey(0)
	return TRUE

/datum/component/siege_march
	/// Where it goes. Null: to the nearest dwarf, asked again on every leg.
	var/turf/fixed_goal
	var/fixed_storey = 0
	var/walking = FALSE
	/// Set when it is sent elsewhere, which ends the leg it is on.
	var/sent_elsewhere = FALSE
	/// Ways looked for in vain since the last one found.
	var/tries = 0
	COOLDOWN_DECLARE(rest)

/datum/component/siege_march/Initialize(turf/goal, goal_storey = 0)
	if(!isliving(parent))
		return COMPONENT_INCOMPATIBLE
	fixed_goal = goal
	fixed_storey = goal_storey
	START_PROCESSING(SSprocessing, src)

/datum/component/siege_march/Destroy(force, silent)
	STOP_PROCESSING(SSprocessing, src)
	fixed_goal = null
	return ..()

/// Sends the walker to storey of goal.
/datum/component/siege_march/proc/send_to(turf/goal, goal_storey = 0)
	if(fixed_goal == goal && fixed_storey == goal_storey)
		return
	fixed_goal = goal
	fixed_storey = goal_storey
	sent_elsewhere = TRUE
	tries = 0
	COOLDOWN_RESET(src, rest)

/datum/component/siege_march/process(delta_time)
	var/mob/living/walker = parent
	if(walker.stat == DEAD)
		qdel(src)
		return
	if(!walking && COOLDOWN_FINISHED(src, rest) && !busy())
		INVOKE_ASYNC(src, PROC_REF(march))

/// TRUE while the walker has something better to do: a player inside, prey, or a fall.
/datum/component/siege_march/proc/busy()
	var/mob/living/walker = parent
	if(QDELETED(src) || QDELETED(walker) || walker.stat || walker.client || !isturf(walker.loc) || walker.buckled)
		return TRUE
	if(isanimal(walker))
		var/mob/living/simple_animal/hostile/beast = walker
		return istype(beast) && beast.target
	var/datum/ai_controller/controller = walker.ai_controller
	if(!controller)
		return FALSE
	if(controller.blackboard[BB_FOLLOW_TARGET])
		return TRUE
	return LAZYLEN(controller.current_behaviors) && (locate(/datum/ai_behavior/goblin_attack_mob) in controller.current_behaviors)

/// Walks one leg.
/datum/component/siege_march/proc/march()
	var/mob/living/walker = parent
	var/turf/goal = fixed_goal
	var/goal_storey = fixed_storey
	if(!goal)
		var/mob/living/prey = siege_march_prey(walker)
		goal = get_turf(prey) || locate(round(world.maxx / 2), round(world.maxy / 2), walker.z)
		goal_storey = prey ? storey_of(prey) : 0
	if(!goal || goal.z != walker.z)
		return
	var/mob/living/simple_animal/hostile/beast = walker
	if(istype(beast))
		beast.stop_automated_movement = TRUE
		// Nobody was near where it arrived, so its AI may have gone to sleep.
		if(beast.AIStatus == AI_IDLE && get_dist(beast, goal) <= beast.vision_range * 2)
			beast.toggle_ai(AI_ON)
	else
		beast = null
	if(walker.storey == goal_storey && get_dist(walker, goal) <= 1)
		return
	walking = TRUE
	sent_elsewhere = FALSE
	var/turf/leg = siege_march_leg(walker, goal, tries)
	var/list/way = siege_find_way(walker, leg, leg == goal ? goal_storey : 0)
	if(length(way))
		tries = 0
		walk_way(way, beast)
	else if(!way)
		tries++
		way = siege_wait_way(walker)
		if(length(way))
			walk_way(way, beast)
		else if(tries >= SIEGE_MARCH_TRIES && !fixed_goal && !QDELETED(walker) && siege_go_around(walker))
			tries = 0
		COOLDOWN_START(src, rest, SIEGE_MARCH_REST)
	walking = FALSE

/datum/component/siege_march/proc/walk_way(list/way, mob/living/simple_animal/hostile/beast)
	var/mob/living/walker = parent
	var/blocked = 0
	while(length(way) && !sent_elsewhere && !busy())
		var/list/next = way[1]
		if(gives_way(next[1]))
			sleep(pace(beast))
			continue
		// Cut a corner on one storey, where nobody is: only straight steps let people change places.
		if(length(way) >= 2)
			var/list/after = way[2]
			if(after[2] == walker.storey && next[2] == walker.storey && get_dist(walker, after[1]) == 1 && ISDIAGONALDIR(get_dir(walker, after[1])) && siege_cuts_corner(walker, after[1]) && !taken(after[1]))
				walker.Move(after[1], get_dir(walker, after[1]), DELAY_TO_GLIDE_SIZE(pace(beast)))
				if(walker.loc == after[1])
					way.Cut(1, 3)
					sleep(pace(beast))
					continue
		if(QDELETED(src) || QDELETED(walker))
			return
		if(walker.loc != next[1])
			if(get_dist(walker, next[1]) > 1 || !siege_cuts_corner(walker, next[1]) || (ISDIAGONALDIR(get_dir(walker, next[1])) && taken(next[1])))
				return // pushed off the way
			var/heading = get_dir(walker, next[1])
			walker.Move(next[1], heading, DELAY_TO_GLIDE_SIZE(pace(beast)))
			if(walker.loc != next[1])
				if(++blocked > 8)
					return
				if(beast?.environment_smash)
					beast.DestroyObjectsInDirection(heading)
				else if(iscarbon(walker) || walker.picks_locks)
					if(walker.picks_locks)
						skulker_pick_lock(walker, next[1], next[2])
						if(QDELETED(src) || QDELETED(walker))
							return
					dwarf_ai_open_doors(walker, next[1], next[2])
					if(iscarbon(walker) && siege_raider_can_breach(walker))
						siege_batter_obstacle(walker, next[1], next[2])
				sleep(1 SECONDS)
				continue
		blocked = 0
		way.Cut(1, 2)
		sleep(pace(beast))

/// TRUE when somebody else stands on T.
/datum/component/siege_march/proc/taken(turf/T)
	for(var/mob/living/other in T) // any storey: checked here
		if(other != parent && other.density && same_storey(other, parent))
			return TRUE
	return FALSE

/// TRUE when the walker lets another one who is walking over T go first. Only now and then: two who always changed
/// places would take each other back for ever, and two who always waited would never get past each other.
/datum/component/siege_march/proc/gives_way(turf/T)
	var/mob/living/walker = parent
	for(var/mob/living/other in T) // any storey: checked here
		if(other == walker || !same_storey(other, walker))
			continue
		var/datum/component/siege_march/march = other.GetComponent(/datum/component/siege_march)
		if(march?.walking)
			return prob(50)
	return FALSE

/// How long the walker takes for a step, and rests before the next.
/datum/component/siege_march/proc/pace(mob/living/simple_animal/hostile/beast)
	if(beast)
		return max(beast.move_to_delay, 1)
	var/mob/living/walker = parent
	return max(walker.cached_multiplicative_slowdown, 2)

#undef SIEGE_MARCH_LEG
#undef SIEGE_MARCH_SEARCH
#undef SIEGE_MARCH_TRIES
#undef SIEGE_MARCH_REST
#undef SIEGE_MARCH_BREAK
#undef SIEGE_MARCH_DOOR
#undef SIEGE_MARCH_LOCK

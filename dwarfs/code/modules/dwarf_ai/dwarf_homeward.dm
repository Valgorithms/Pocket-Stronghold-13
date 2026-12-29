// An unplayed dwarf that is hungry or thirsty with nothing in sight goes home for it.
//
// Hunts, trees and wild plants take dwarves far from the fortress, and they look for food and
// drink only within DWARF_AI_SIGHT. One that finds none walks to the wagon, the depot or a food
// stockpile, further than a single path search reaches, in several legs. When there is nothing
// to drink at home either, it walks to the water nearest to home.

/// This near the home place, everything there is in sight.
#define HOMEWARD_THERE 8
/// How long a dwarf that found nothing at home doesn't go back there to look for the same.
#define HOMEWARD_BARE_TIME (3 MINUTES)
/// The longest walk in one go, and how far a leg of a longer one goes. Both are under DWARF_AI_PATH_RANGE.
#define HOMEWARD_WALK 30
#define HOMEWARD_LEG 24
/// How far from home water is looked for, how many places of it are enough, and how long they are remembered.
#define HOMEWARD_WATER_RANGE 70
#define HOMEWARD_WATER_PLACES 40
#define HOMEWARD_WATER_TIME (10 MINUTES)

/datum/fortress_state
	/// Water to drink from around the home place, nearest first, and where and when it was looked for.
	var/list/home_water
	var/turf/home_water_around
	var/home_water_until = 0

/// Sends H home for need ("food" or "drink"), or to water when home has no drink. TRUE when it went.
/proc/dwarf_ai_go_home_for(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, need)
	if(!(H in GLOB.dwarf_list) || H.adventurer || !isturf(H.loc))
		return FALSE
	var/atom/home = dwarf_ai_home(H)
	if(!home)
		return FALSE
	var/bare = "dwarf_bare_[need]_until"
	if(world.time >= controller.blackboard[bare])
		if(!same_storey(H, home) || get_dist(H, home) > HOMEWARD_THERE)
			if(dwarf_ai_head_for(H, controller, get_turf(home), storey_of(home)))
				return TRUE
		else
			controller.blackboard[bare] = world.time + HOMEWARD_BARE_TIME
	if(need != "drink")
		return FALSE
	for(var/turf/open/water/W as anything in GLOB.fortress?.water_near(get_turf(home)))
		if(!istype(W) || W.frozen || controller.has_failed(W))
			continue
		if(same_storey(H, W) && get_dist(H, W) <= HOMEWARD_THERE) // in the dark it wouldn't see it
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/drink, W)
			return TRUE
		return dwarf_ai_head_for(H, controller, W, 0)
	return FALSE

/// The nearest wagon, depot or food stockpile, on any storey, or null.
/proc/dwarf_ai_home(mob/living/carbon/human/H)
	RETURN_TYPE(/atom)
	var/list/places = GLOB.embark_wagons + GLOB.trade_depots
	for(var/datum/stockpile/S as anything in GLOB.fortress?.stockpiles)
		if(S.kind == "food" && S.z == H.z && S.storey == storey_of(H))
			places += S.turfs()
	var/best = INFINITY
	for(var/atom/place as anything in places)
		if(QDELETED(place) || place.z != H.z || (!isturf(place) && !isturf(place.loc)))
			continue
		var/dist = get_dist(H, place)
		if(dist < best)
			best = dist
			. = place

/// Whoever strayed further from home than one walk, after food or as a newcomer, goes back before looking for work.
/proc/dwarf_ai_come_home(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(H.adventurer || !isturf(H.loc) || !(H in GLOB.dwarf_list) || controller.blackboard["dwarf_wood_trip"] || GLOB.fortress?.active_burrow_for(H))
		return FALSE
	var/atom/home = dwarf_ai_home(H)
	return home && get_dist(H, home) > DWARF_AI_PATH_RANGE + HOMEWARD_THERE && dwarf_ai_head_for(H, controller, get_turf(home), storey_of(home))

/// Work in a room beyond one walk: H goes back to the stairs first, from where every room of the overseer's is within one. TRUE when H is on the way.
/proc/dwarf_ai_by_the_stairs(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/overseer/overseer = GLOB.fortress?.overseer
	var/turf/stairs = overseer?.enabled && !isnull(overseer.x0) && locate(overseer.x0, overseer.y0, overseer.z0)
	if(!stairs || stairs.z != H.z || get_dist(H, stairs) <= 3 || get_dist(H, stairs) > DWARF_AI_PATH_RANGE)
		return FALSE
	return dwarf_ai_head_for(H, controller, stairs, min(storey_of(H), -1))

/// While the overseer's alarm is on, who is outside and doesn't fight goes down the stairs. TRUE when H is on the way.
/proc/dwarf_ai_go_below(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/overseer/overseer = GLOB.fortress?.overseer
	if(!overseer?.alarm || !overseer.enabled || storey_of(H) < 0 || !isturf(H.loc) || H.adventurer || !(H in GLOB.dwarf_list))
		return FALSE
	return dwarf_ai_head_for(H, controller, locate(overseer.x0, overseer.y0, overseer.z0), -1)

/// Up to HOMEWARD_WATER_PLACES tiles of open water around home, nearest first.
/datum/fortress_state/proc/water_near(turf/home)
	if(home == home_water_around && world.time < home_water_until)
		return home_water
	home_water = list()
	home_water_around = home
	home_water_until = world.time + HOMEWARD_WATER_TIME
	for(var/r in 1 to HOMEWARD_WATER_RANGE)
		for(var/i in -r to r)
			for(var/turf/open/water/W in list(locate(home.x + i, home.y + r, home.z), locate(home.x + i, home.y - r, home.z), locate(home.x + r, home.y + i, home.z), locate(home.x - r, home.y + i, home.z)))
				home_water |= W
		if(length(home_water) >= HOMEWARD_WATER_PLACES)
			break
	return home_water

/// Walks H to goal, on goal_storey, or a leg of the way there. FALSE when it found no way lately.
/proc/dwarf_ai_head_for(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/goal, goal_storey)
	var/distance = get_dist(H, goal)
	if(distance <= HOMEWARD_WALK && controller.has_failed(goal))
		return FALSE
	var/turf/spot = goal
	var/storey = goal_storey
	if(distance > HOMEWARD_WALK)
		spot = null
		storey = storey_of(H)
		var/turf/from = get_turf(H)
		for(var/i in 0 to 15)
			// Straight on first, then further and further to the sides.
			var/turf/T = locate(clamp(round(from.x + (goal.x - from.x) * HOMEWARD_LEG / distance, 1) + rand(-i, i), 1, world.maxx), clamp(round(from.y + (goal.y - from.y) * HOMEWARD_LEG / distance, 1) + rand(-i, i), 1, world.maxy), from.z)
			if(!T || controller.has_failed(T) || !storey_walkable(T, storey) || T.is_blocked_turf(TRUE, storey = storey))
				continue
			if(!storey && istype(T, /turf/open/water))
				continue
			spot = T
			break
		if(!spot)
			return FALSE
	controller.blackboard["dwarf_target_storey"] = storey
	controller.queue_behavior(/datum/ai_behavior/dwarf_march/homeward, spot)
	return TRUE

/// Walks to a place, and breaks off when something dangerous is near.
/datum/ai_behavior/dwarf_march/homeward
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM
	required_distance = 2

/datum/ai_behavior/dwarf_march/homeward/perform(delta_time, datum/ai_controller/dwarf/controller, turf/spot)
	controller.behavior_cooldowns[src] = world.time + action_cooldown
	var/mob/living/carbon/human/H = controller.pawn
	if((get_dist(H, spot) <= required_distance && storey_of(H) == dwarf_ai_target_storey(controller, spot)) || dwarf_ai_threat(H))
		finish_action(controller, TRUE)

#undef HOMEWARD_THERE
#undef HOMEWARD_BARE_TIME
#undef HOMEWARD_WALK
#undef HOMEWARD_LEG
#undef HOMEWARD_WATER_RANGE
#undef HOMEWARD_WATER_PLACES
#undef HOMEWARD_WATER_TIME

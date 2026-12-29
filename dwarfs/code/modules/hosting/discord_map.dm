/*
 * The map of the ground a dwarf has seen, for the browser page (page_land(), page_sight() and page_ground() of the core's
 * /datum/discord_activity). The page keeps it on the player's own device; here is only told what the dwarf makes out now.
 */

/// How bright a tile under the ground has to be to be made out from more than two tiles away.
#define MAP_DARK 0.1

/// What tells this land from every other: a fortress keeps its own, an adventure has one for every place, and a round is new each time.
/proc/discord_map_land()
	var/static/round = "[world.realtime]-[rand(1, 999999)]"
	return "[embark_site().fortress_id || round] [GLOB.adventure?.visit]"

/datum/discord_activity/ps13/page_land(datum/discord_watch/W, mob/M)
	var/turf/here = get_turf(M)
	if(!page_frame(W, M) || !here)
		return null
	return list("id" = md5("[discord_map_land()] [here.z]"), "storey" = storey_of(M), "name" = embark_site().fortress_name || "this land", "who" = md5("[fortress_identity_key(M)]"))

/datum/discord_activity/ps13/page_sight(datum/discord_watch/W, mob/M, list/known)
	. = list()
	var/mob/living/carbon/human/H = M
	var/turf/here = get_turf(H)
	if(!here || H.stat != CONSCIOUS || H.is_blind())
		return
	var/storey = storey_of(H)
	var/across = reach_across(W)
	var/list/seen = plan_sight(here, storey, across, view_radius)
	if(is_on_surface(H) || !storey)
		for(var/turf/T as anything in seen)
			. += T
		return
	var/list/lit = storey_lit_turfs(storey_lights_near(here, storey, across), storey)
	for(var/turf/T as anything in seen)
		if(get_dist(here, T) <= 2 || lit[T]?[5] >= MAP_DARK)
			. += T

/datum/discord_activity/ps13/page_ground(datum/discord_watch/W, mob/M, turf/T)
	return plan_tile_walk(plan_tile(T, storey_of(M)))

/datum/discord_activity/ps13/walk_to_ground(datum/discord_watch/W, mob/M, turf/T, storey)
	return walk_to_place(W, M, T, storey)

#undef MAP_DARK

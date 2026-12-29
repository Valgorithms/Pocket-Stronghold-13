/*
 * The place a dwarf is in, in words, for the browser page (page_place() of the core's /datum/discord_activity).
 *
 * Inside a zone it is that zone: a tavern, somebody's bedroom, a stockpile. Outside of them it is the place an adventure
 * has come to, the fortress's land with its hour and weather, or the rock under it.
 *
 * The ways on are the stairs, ladders, doors and gates the page shows, and the zones near by on ground the fortress has seen.
 */

/// How many ways on are named, and how many of them zones at most.
#define PLACE_WAYS 10
#define PLACE_ZONES 4
/// How far off a zone may lie to be named as a way on.
#define PLACE_ZONE_RANGE 20
/// How far the light of a lamp is looked for, and how bright a tile has to be to be more than dark.
#define PLACE_LIGHT_RANGE 9
#define PLACE_DARK 0.1

/// What a zone of kind is, in words.
/proc/discord_place_kind(kind)
	switch(kind)
		if(FORTRESS_PASTURE)
			return "Animals graze here."
		if(FORTRESS_TAVERN)
			return "A tavern, where dwarves drink and tell stories."
		if(FORTRESS_TEMPLE)
			return "A place to pray."
		if(FORTRESS_BEDROOM)
			return "A bedroom."
		if(FORTRESS_OFFICE)
			return "An office."
		if(FORTRESS_TOMB)
			return "A tomb."
		if(FORTRESS_BARRACKS)
			return "Barracks, where the squads train."
		if(FORTRESS_GUILDHALL)
			return "A guildhall, where dwarves learn their craft."
		if(FORTRESS_LIBRARY)
			return "A library, where dwarves read and study."
		if(FORTRESS_MUSEUM)
			return "A museum."
		if(STOCKPILE_ANYTHING)
			return "A stockpile for anything."
	return "A stockpile for [kind]."

/// The tile of the zone S nearest to T.
/proc/discord_place_nearest(datum/stockpile/S, turf/T)
	return locate(clamp(T.x, S.x1, S.x2), clamp(T.y, S.y1, S.y2), S.z)

/// The ways on from where M stands: key -> list(name, turf, storey).
/datum/discord_activity/ps13/proc/place_ways(datum/discord_watch/W, mob/M)
	. = list()
	var/turf/here = get_turf(M)
	var/storey = storey_of(M)
	var/list/found = list() // distance, key, name, turf, storey
	for(var/atom/movable/thing in W.near) // only what the page is shown
		if(QDELETED(thing) || !isturf(thing.loc))
			continue
		var/turf/T = thing.loc
		var/where = T == here ? "" : " to the [dir2text(get_dir(here, T))]"
		var/spot = "[T.x],[T.y],[storey]"
		if(istype(thing, /obj/structure/storey/stairs))
			var/obj/structure/storey/stairs/S = thing
			if(S.from_storey == storey)
				found += list(list(get_dist(here, T), "stairs [spot]", "[S.name] up[where]", get_step(S, S.dir), S.storey))
			else if(S.storey == storey)
				found += list(list(get_dist(here, T), "stairs [spot]", "[S.name] down[where]", T, S.from_storey))
		else if(istype(thing, /obj/structure/storey/ladder))
			var/obj/structure/storey/ladder/L = thing
			if(L.from_storey == storey)
				found += list(list(get_dist(here, T), "ladder up [spot]", "[L.name] up[where]", T, L.storey))
			else if(L.storey == storey)
				found += list(list(get_dist(here, T), "ladder down [spot]", "[L.name] down[where]", T, L.from_storey))
		else if((istype(thing, /obj/structure/mineral_door) || istype(thing, /obj/structure/gate)) && storey_of(thing) == storey)
			found += list(list(get_dist(here, T), "door [spot]", "[thing.name][where]", T, storey))
	var/list/seen = GLOB.fortress.plan_seen["[here.z],[storey]"] // the fortress's map, half a minute old at most
	var/list/sight
	var/list/zones = list()
	for(var/datum/stockpile/S as anything in GLOB.fortress.stockpiles)
		if(S.z != here.z || S.storey != storey || S.contains(here, storey))
			continue
		var/turf/T = discord_place_nearest(S, here)
		var/far = get_dist(here, T)
		if(far > PLACE_ZONE_RANGE)
			continue
		if(!seen?[T])
			sight ||= plan_sight(here, storey, 10, 7)
		if(seen?[T] || sight?[T])
			zones += list(list(far, "zone [S.name]", "[S.name], [far] pace[far == 1 ? "" : "s"] [dir2text(get_dir(here, T))]", T, storey))
	sortTim(found, GLOBAL_PROC_REF(cmp_discord_place_ways))
	sortTim(zones, GLOBAL_PROC_REF(cmp_discord_place_ways))
	if(length(zones) > PLACE_ZONES)
		zones.Cut(PLACE_ZONES + 1)
	if(length(found) > PLACE_WAYS - length(zones))
		found.Cut(PLACE_WAYS - length(zones) + 1)
	for(var/list/way as anything in found + zones)
		if(way[4])
			.[way[2]] = list(way[3], way[4], way[5])

/// The nearest first.
/proc/cmp_discord_place_ways(list/a, list/b)
	return a[1] - b[1]

/datum/discord_activity/ps13/page_place(datum/discord_watch/W, mob/M)
	var/mob/living/carbon/human/H = M
	var/turf/here = get_turf(M)
	if(!page_frame(W, M) || !here)
		return null
	if(H.stat != CONSCIOUS || H.is_blind())
		return list("id" = "blind", "name" = "", "text" = "You can't see where you are.", "unseen" = 1, "ways" = list())
	var/storey = storey_of(H)
	for(var/obj/structure/mineral_door/door in here) // any storey: the storey is checked below
		if(storey_of(door) == storey)
			return FALSE // a doorway is part of neither room beside it
	var/surface = is_on_surface(H)
	var/list/told = list("id" = surface ? "land" : "rock")
	var/list/notes = list()
	var/datum/stockpile/S = GLOB.fortress.stockpile_at(here, storey)
	var/list/visited = GLOB.adventure?.place
	if(S)
		told["id"] = "zone [S.name]"
		told["known"] = 1 // somewhere to come back to by its name
		told["name"] = S.name
		told["text"] = discord_place_kind(S.kind)
		if(stockpile_is_room(S.kind) && S.owner_name)
			told["text"] += S.occupied ? " [S.owner_name] rests here." : " It belongs to [S.owner_name]."
	else if(visited && surface)
		told["name"] = visited["name"]
		told["text"] = "[capitalize(visited["text"])]."
	else if(surface)
		told["name"] = embark_site().fortress_name || "The land above"
		told["text"] = embark_site().fortress_name ? "The land around the fortress." : "Open land under the sky."
	else
		told["name"] = "Under the ground"
		told["text"] = "Rock closes in on every side."
	if(storey)
		notes += "You are [storey_name(storey)]."
	if(surface)
		notes += "[capitalize(GLOB.fortress.outdoors_text())]."
	else if(storey && storey_lit_turfs(storey_lights_near(here, storey, PLACE_LIGHT_RANGE), storey)[here]?[5] < PLACE_DARK)
		notes += "It is dark here."
	if(length(notes))
		told["note"] = jointext(notes, " ")
	var/list/ways = list()
	var/list/found = place_ways(W, H)
	for(var/key in found)
		ways += list(list(key, found[key][1]))
	told["ways"] = ways
	return told

/datum/discord_activity/ps13/page_way(datum/discord_watch/W, mob/M, key)
	if(!page_frame(W, M))
		return FALSE
	var/list/way = place_ways(W, M)[key]
	if(!way)
		to_chat(M, span_warning("That way is not here any more."))
		return FALSE
	return walk_to_place(W, M, way[2], way[3])

#undef PLACE_WAYS
#undef PLACE_ZONES
#undef PLACE_ZONE_RANGE
#undef PLACE_LIGHT_RANGE
#undef PLACE_DARK

// The neighbours act (Fortress Mode). The lobby lists the hostile sites within raid
// range of a fortress on the world map in the slot's cfg/fortress.json:
//
// "neighbours": [{"name": "Gorehold", "type": "dark fortress", "race": "goblin",
//                 "civ": "The Vile Hordes", "distance": 5}, ...]   nearest first
//
// - Goblin raids and sieges come only from a goblin neighbour, and say where from.
//   A neighbour within 4 regions sends two more raiders, within 8 one more. With no
//   goblin neighbour in range, goblins never come.
// - A necromancer tower in range sends sieges of the dead once the fortress is a
//   village, more of them the bigger the fortress, sooner the nearer the tower.
// - Outside Fortress Mode (no neighbours list) raids work as before and no
//   necromancer comes.

/// Checks a "neighbours" list. Returns null, or what is wrong.
/proc/neighbours_check(list/data)
	if(!islist(data))
		return "must be a list"
	if(length(data) > 20)
		return "at most 20 neighbours"
	for(var/list/entry in data)
		if(!islist(entry))
			return "every neighbour must be an object"
		if(!istext(entry["name"]) || length(entry["name"]) > 64)
			return "name must be text"
		if(!istext(entry["race"]) || length(entry["race"]) > 32)
			return "race must be text"
		if(!isnum(entry["distance"]) || entry["distance"] < 0)
			return "distance must be a number"
	return null

/// The site's neighbours, or null outside Fortress Mode.
/proc/fortress_neighbours()
	var/datum/embark_site/site = embark_site()
	return site.from_file ? site.neighbours : null

/// The nearest neighbour of race that is up to an attack, or null (missions.dm keeps some quiet).
/proc/fortress_nearest_neighbour(race)
	for(var/list/entry in fortress_neighbours())
		if(entry["race"] == race && !GLOB.fortress.mission_site_quiet(entry))
			return entry
	return null

/// Extra raiders for a neighbour this close.
/proc/fortress_neighbour_bonus(list/neighbour)
	if(!neighbour)
		return 0
	if(neighbour["distance"] <= 4)
		return 2
	if(neighbour["distance"] <= 8)
		return 1
	return 0

/// "from Gorehold of The Vile Hordes", or "" when unknown.
/proc/fortress_neighbour_from(list/neighbour)
	if(!neighbour)
		return ""
	return " from [neighbour["name"]][neighbour["civ"] ? " of [neighbour["civ"]]" : ""]"

// ---- necromancer sieges ---------------------------------------------------------

/datum/round_event_control/necromancer_siege
	name = "Necromancer Siege"
	typepath = /datum/round_event/necromancer_siege
	weight = 4
	max_occurrences = INFINITY
	earliest_start = 45 MINUTES
	delay = 40 MINUTES
	min_players = 1

/datum/round_event_control/necromancer_siege/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	var/list/tower = fortress_nearest_neighbour("necromancer")
	if(!tower || GLOB.fortress.title < FORTRESS_TITLE_VILLAGE || GLOB.fortress.siege)
		return FALSE
	// A far tower takes longer to strike first and waits longer between sieges.
	if(!occurrences)
		return GLOB.fortress.fortress_age() >= earliest_start + tower["distance"] * 1 MINUTES
	return world.time >= next_occurrence + tower["distance"] * 1 MINUTES

/datum/round_event/necromancer_siege
	announceWhen = 1
	var/list/tower
	var/count = 0

/datum/round_event/necromancer_siege/setup()
	tower = fortress_nearest_neighbour("necromancer")
	count = 3 + GLOB.fortress.title * 2 + fortress_neighbour_bonus(tower)

/datum/round_event/necromancer_siege/announce(fake)
	var/text = "The dead are marching on the fortress[fortress_neighbour_from(tower)]!"
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.client && H.stat != DEAD)
			to_chat(H, span_userdanger(text))

/datum/round_event/necromancer_siege/start()
	var/obj/landmark = length(GLOB.start_landmarks_map_edge) ? pick(GLOB.start_landmarks_map_edge) : null
	var/turf/arrival = get_turf(landmark)
	if(!arrival)
		return
	var/list/spots = list()
	for(var/turf/T in range(5, arrival))
		if(!isclosedturf(T) && !T.is_blocked_turf())
			spots += T
	if(!length(spots))
		spots += arrival
	var/list/undead = list()
	for(var/n in 1 to count)
		var/path = prob(35) ? /mob/living/simple_animal/hostile/undead/zombie : /mob/living/simple_animal/hostile/undead
		var/mob/living/simple_animal/hostile/undead/dead = new path(pick(spots))
		dead.faction |= "necromancer"
		dead.AddComponent(/datum/component/siege_march)
		undead += dead
		if(n == 1)
			announce_to_ghosts(dead)
	if(length(undead))
		GLOB.fortress.start_siege(tower ? tower["name"] : null, "undead", undead, TRUE)
	GLOB.fortress.add_chronicle("A siege of [count] undead came[fortress_neighbour_from(tower)].")
	ps13_notify_fortress_members("siege", "A siege of [count] undead came[fortress_neighbour_from(tower)].")
	log_game("Necromancer siege of [count] undead[fortress_neighbour_from(tower)].")

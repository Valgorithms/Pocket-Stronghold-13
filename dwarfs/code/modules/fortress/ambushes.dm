// Ambushes (Fortress Mode), after Dwarf Fortress's.
//
// A band of goblins creeps up on the nearest dwarf, all of them hidden (hidden_threats.dm).
// When anybody spots one of them the whole band springs up and attacks, as a raid
// (siege.dm): no caravan comes meanwhile, and they retreat once half of them have fallen.
// A band that finds nobody for AMBUSH_PATIENCE goes home. Kobolds that have stolen enough
// come in bands as well.

#define AMBUSH_PATIENCE (12 MINUTES)

/datum/ambush
	var/race
	var/list/source
	var/list/mob/living/members = list()
	var/sprung = FALSE

/// The band jumps up. seer is whoever spotted one of them.
/datum/ambush/proc/spring(mob/living/seer)
	if(sprung)
		return
	sprung = TRUE
	var/list/fighters = list()
	for(var/mob/living/M as anything in members)
		if(QDELETED(M) || M.stat == DEAD)
			continue
		var/datum/component/skulking/hiding = M.GetComponent(/datum/component/skulking)
		if(hiding)
			qdel(hiding)
		fighters += M
		var/mob/living/simple_animal/hostile/retaliate/kobold/thief/K = M
		if(istype(K))
			K.fierce = TRUE
		else
			M.ai_controller = new /datum/ai_controller/goblin(M)
	for(var/mob/living/M as anything in fighters)
		var/datum/ai_controller/goblin/controller = M.ai_controller
		if(!istype(controller))
			continue
		for(var/mob/living/other as anything in fighters - M)
			controller.add_teammate(other)
	members = null
	tell_dwarves(span_userdanger("An ambush! [seer] has run into a band of [race]s!"))
	GLOB.fortress.start_siege(source ? source["civ"] : null, race, fighters)
	GLOB.fortress.add_chronicle("[length(fighters)] [race]s[fortress_neighbour_from(source)] lay in ambush.")

/datum/component/skulking/ambusher
	var/datum/ambush/band

/datum/component/skulking/ambusher/Initialize(turf/came_from, stay, datum/ambush/_band)
	. = ..()
	band = _band

/datum/component/skulking/ambusher/Destroy(force, silent)
	band = null
	return ..()

// It walks to the nearest dwarf, wherever that goes.
/datum/component/skulking/ambusher/act()
	if(!parent.GetComponent(/datum/component/siege_march))
		parent.AddComponent(/datum/component/siege_march)

/datum/component/skulking/ambusher/spotted(mob/living/seer)
	band.spring(seer)

/// Sends a hidden band of race in from arrival. Returns the /datum/ambush.
/proc/send_ambush(race, turf/arrival, count)
	RETURN_TYPE(/datum/ambush)
	var/datum/ambush/band = new
	band.race = race
	band.source = fortress_nearest_neighbour(race)
	count ||= 2 + GLOB.fortress.title + fortress_neighbour_bonus(band.source)
	var/list/spots = fortress_arrival_spots(arrival)
	for(var/n in 1 to count)
		var/mob/living/M
		if(race == "kobold")
			M = new /mob/living/simple_animal/hostile/retaliate/kobold/thief(pick(spots))
			M.name = "kobold"
		else
			var/mob/living/carbon/human/species/goblin/G = new(pick(spots))
			G.equipOutfit(GLOB.fortress.title >= FORTRESS_TITLE_TOWN ? /datum/outfit/goblin_raid_warrior/middle : /datum/outfit/goblin_raid_warrior)
			G.a_intent = INTENT_HARM
			M = G
		band.members += M
		M.AddComponent(/datum/component/skulking/ambusher, arrival, AMBUSH_PATIENCE, band)
	log_game("An ambush of [count] [race]s came.")
	return band

/datum/round_event_control/goblin_ambush
	name = "Goblin Ambush"
	typepath = /datum/round_event/goblin_ambush
	weight = 5
	max_occurrences = INFINITY
	earliest_start = 40 MINUTES
	delay = 30 MINUTES
	min_players = 1
	alert_observers = FALSE

/datum/round_event_control/goblin_ambush/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	if(GLOB.adventure || GLOB.fortress.siege || GLOB.fortress.is_winter() || GLOB.fortress.title < FORTRESS_TITLE_HAMLET)
		return FALSE
	return !fortress_neighbours() || !!fortress_nearest_neighbour("goblin")

/datum/round_event/goblin_ambush
	announceChance = 0

/datum/round_event/goblin_ambush/start()
	var/turf/arrival = hidden_arrival()
	if(!arrival)
		came_to_nothing()
		return
	send_ambush("goblin", arrival)

#undef AMBUSH_PATIENCE

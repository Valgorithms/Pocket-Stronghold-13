/datum/round_event_control/goblin_raid
	name = "Goblin Raid"
	typepath = /datum/round_event/ghost_role/goblin_raid
	weight = 5
	max_occurrences = INFINITY
	earliest_start = 30 MINUTES
	delay = 20 MINUTES
	min_players = 1

/datum/round_event_control/goblin_raid/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	// In Fortress Mode goblins only come from a goblin neighbour in raid range.
	if(fortress_neighbours() && !fortress_nearest_neighbour("goblin"))
		return FALSE
	// Goblins do not set out in winter, or during another active siege.
	if(GLOB.fortress.is_winter() || GLOB.fortress.siege)
		return FALSE
	// Goblins leave outposts alone and start raiding once the fortress is a hamlet.
	return GLOB.fortress.title >= FORTRESS_TITLE_HAMLET

/datum/round_event/ghost_role/goblin_raid
	announceChance = 0
	minimum_required = 1
	role_name = "goblin raider"
	var/spawns = 2
	var/leader_outfit = /datum/outfit/goblin_raid_leader
	var/warrior_outfit = /datum/outfit/goblin_raid_warrior
	var/turf/spawn_turf
	/// The goblin neighbour the raid comes from (Fortress Mode), or null.
	var/list/source

/datum/round_event/ghost_role/goblin_raid/pre_start()
	var/live_dwarves = 0
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(!H)
			continue
		if(H.stat == DEAD || H.is_child())
			continue
		live_dwarves++
	// Bigger fortresses draw bigger raids; from town on they come as sieges.
	var/list/siege_extra = list(0, 0, 1, 4, 6, 8)
	source = fortress_nearest_neighbour("goblin")
	spawns = 2 + round(live_dwarves / 8) + siege_extra[clamp(GLOB.fortress.title, 1, siege_extra.len)] + fortress_neighbour_bonus(source)

	// Gear follows the fortress's title, or the number of raids so far, whichever is higher.
	var/title = GLOB.fortress.title
	var/tier = max(control.occurrences > 4 ? 3 : (control.occurrences > 2 ? 2 : 1), title >= FORTRESS_TITLE_CITY ? 3 : (title >= FORTRESS_TITLE_TOWN ? 2 : 1))
	switch(tier)
		if(1)
			leader_outfit = /datum/outfit/goblin_raid_leader
			warrior_outfit = /datum/outfit/goblin_raid_warrior
		if(2)
			leader_outfit = /datum/outfit/goblin_raid_leader/middle
			warrior_outfit = /datum/outfit/goblin_raid_warrior/middle
		if(3)
			leader_outfit = /datum/outfit/goblin_raid_leader/hard
			warrior_outfit = /datum/outfit/goblin_raid_warrior/hard

	var/obj/landmark = length(GLOB.start_landmarks_map_edge) ? pick(GLOB.start_landmarks_map_edge) : null
	spawn_turf = get_turf(landmark)

/datum/round_event/ghost_role/goblin_raid/proc/select_spawn(x, y)
	if(!spawn_turf)
		return null
	var/turf/T = locate(clamp(spawn_turf.x + x, 1, world.maxx), clamp(spawn_turf.y + y, 1, world.maxy), spawn_turf.z)
	return (T && !isclosedturf(T) && !T.is_blocked_turf()) ? T : spawn_turf

/// One goblin of the raid on T. Unless unplayed is FALSE, one that nobody plays.
/datum/round_event/ghost_role/goblin_raid/proc/make_warrior(turf/T, unplayed = TRUE)
	var/mob/living/carbon/human/species/goblin/warrior = new(T)
	warrior.equipOutfit(warrior_outfit)
	warrior.a_intent = INTENT_HARM
	if(unplayed)
		warrior.ai_controller = new /datum/ai_controller/goblin(warrior)
	return warrior

/datum/round_event/ghost_role/goblin_raid/spawn_role()
	if(!spawn_turf)
		return MAP_ERROR
	var/list/spots = list()
	for(var/turf/T in range(5, spawn_turf))
		if(!isclosedturf(T) && !T.is_blocked_turf())
			spots += T
	if(!length(spots))
		spots += spawn_turf
	var/list/candidates = get_candidates("Goblin", null, FALSE)
	var/list/goblins = list()
	while(spawns > 1)
		var/client/C = pick_n_take(candidates)
		var/mob/living/carbon/human/species/goblin/warrior = make_warrior(pick(spots), !C)
		if(C)
			warrior.key = C.key
			warrior.throw_alert("goblinsense", /atom/movable/screen/alert/migrant/goblin)
		// spawned_mobs += warrior // we want to announce goblin leader only
		goblins += warrior
		to_chat(warrior, span_announce("You are a goblin raider[fortress_neighbour_from(source)]. Your tribe spotted a nearby fortress and sent out your group to deal with it."))
		spawns--
	var/client/C = pick_n_take(candidates)
	var/mob/living/carbon/human/species/goblin/leader = new(pick(spots))
	leader.equipOutfit(leader_outfit)
	if(C)
		leader.key = C.key
		leader.throw_alert("goblinsense", /atom/movable/screen/alert/migrant/goblin)
	else
		leader.ai_controller = new /datum/ai_controller/goblin(leader)
	leader.a_intent = INTENT_HARM
	spawned_mobs += leader
	goblins += leader
	to_chat(leader, span_announce("You and your group were tasked to raid a nearby fortress."))

	// Sieges bring trolls to break down walls, one more for each title past town.
	if(GLOB.fortress.title >= FORTRESS_TITLE_TOWN)
		for(var/n in 1 to 1 + GLOB.fortress.title - FORTRESS_TITLE_TOWN)
			var/mob/living/simple_animal/hostile/troll/siege/troll = new(pick(spots))
			troll.AddComponent(/datum/component/siege_march)
			goblins += troll

	var/is_siege = GLOB.fortress.title >= FORTRESS_TITLE_TOWN
	var/datum/fortress_siege/siege = GLOB.fortress.start_siege(source ? source["civ"] : null, "goblin", goblins, is_siege)
	// A siege also brings what opens a fortress that is shut.
	if(is_siege)
		goblins += siege.bring_train(siege_train(GLOB.fortress.title, GLOB.fortress.calendar_season(), "goblin"), spots, CALLBACK(src, PROC_REF(make_warrior)))

	for(var/mob/living/goblin in goblins)
		for(var/mob/living/other_goblin in goblins-goblin)
			var/datum/ai_controller/goblin/goblin_controller = goblin.ai_controller
			if(goblin_controller)
				goblin_controller.add_teammate(other_goblin)
	GLOB.fortress.add_chronicle(is_siege ? "A goblin siege of [goblins.len] came[fortress_neighbour_from(source)]." : "A goblin raid of [goblins.len] came[fortress_neighbour_from(source)].")
	return SUCCESSFUL_SPAWN


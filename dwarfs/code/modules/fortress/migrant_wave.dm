// Migrant waves. Word of a fortress's wealth spreads, and each time its created
// wealth passes the next mark a group of migrants sets out for it, played by
// ghosts who answer the call. Larger fortunes draw larger groups.

/datum/round_event_control/migrant_wave
	name = "Migrant Wave"
	typepath = /datum/round_event/ghost_role/migrant_wave
	weight = 20
	max_occurrences = INFINITY
	earliest_start = 15 MINUTES
	min_players = 1

/datum/round_event_control/migrant_wave/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	if(fort.home) // Fortress Mode: after the fixed waves, by the wealth the liaison reported
		return fort.fixed_waves >= HOME_FIXED_WAVES && fort.reported_wealth >= fort.next_migrant_wealth && fort.migrant_cap() > 0
	return fort.created_wealth >= fort.next_migrant_wealth

/datum/round_event/ghost_role/migrant_wave
	announceChance = 0
	minimum_required = 1
	role_name = "dwarf migrant"
	var/spawns = 2
	var/turf/spawn_turf

/datum/round_event/ghost_role/migrant_wave/pre_start()
	var/datum/fortress_state/fort = GLOB.fortress
	var/wealth = fort.home ? fort.reported_wealth : fort.created_wealth
	spawns = clamp(2 + round(wealth / 3000), 2, 6)
	var/obj/landmark = length(GLOB.start_landmarks_map_edge) ? pick(GLOB.start_landmarks_map_edge) : null
	spawn_turf = get_turf(landmark)

/datum/round_event/ghost_role/migrant_wave/spawn_role()
	if(!spawn_turf)
		return MAP_ERROR
	var/datum/fortress_state/fort = GLOB.fortress
	var/wealth = fort.home ? fort.reported_wealth : fort.created_wealth
	if(fort.home) // Fortress Mode: migrants from the home civilization arrive asleep
		spawned_mobs = fort.send_migrants(spawns)
		if(!length(spawned_mobs))
			return NOT_ENOUGH_PLAYERS
		// The next wave waits for the fortress to grow by half again, and at least 1000.
		fort.next_migrant_wealth = wealth + max(1000, round(wealth / 2))
		return SUCCESSFUL_SPAWN
	var/list/candidates = get_candidates("Dwarf", null, FALSE)
	var/arrived = 0
	var/ai_arrived = 0
	while(spawns > 0 && candidates.len)
		spawns--
		var/mob/dead/observer/ghost = pick_n_take(candidates)
		if(!istype(ghost) || !ghost.client)
			continue
		var/mob/living/carbon/human/migrant = ghost.create_character(TRUE)
		if(!migrant)
			continue
		migrant.equipOutfit(migrant.client?.prefs?.loadout ? migrant.client.prefs.loadout : /datum/outfit/dwarf/miner)
		migrant.mind.assigned_role = "Dwarf"
		var/turf/T = locate(clamp(spawn_turf.x + rand(-3, 3), 1, world.maxx), clamp(spawn_turf.y + rand(-3, 3), 1, world.maxy), spawn_turf.z)
		migrant.forceMove(T && !T.is_blocked_turf() ? T : spawn_turf)
		migrant.throw_alert("migrantsense", /atom/movable/screen/alert/migrant)
		to_chat(migrant, span_announce("Tales of the fortress's riches reached your home. You have set out with a band of migrants to join it."))
		spawned_mobs += migrant
		arrived++
	if(spawns > 0 && fortress_round_world() && embark_site().ai_work)
		var/living_dwarves = 0
		for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
			if(!QDELETED(H) && H.stat != DEAD)
				living_dwarves++
		var/pop_cap = max(12, CONFIG_GET(number/round_ai_dwarf_target) * 2)
		var/ai_budget = max(0, min(spawns, pop_cap - living_dwarves))
		if(ai_budget > 0)
			var/list/spots = fortress_arrival_spots(spawn_turf)
			var/list/profs = home_migrant_professions()
			var/needs_builder = !(locate(/obj/item/builder_hammer) in GLOB.world_items)
			var/wave_id = "wave-[world.time]"
			for(var/i in 1 to ai_budget)
				var/profession = needs_builder ? "Builder" : pick(profs)
				needs_builder = FALSE
				var/list/skills = list()
				skills[profs[profession]] = SKILL_LEVEL_NOVICE
				var/mob/living/carbon/human/ai_migrant = embark_make_dwarf(list("name" = "", "profession" = profession, "skills" = skills, "wave" = wave_id), fortress_take_spot(spots, spawn_turf))
				if(dwarf_ai_allowed(ai_migrant))
					dwarf_ai_take(ai_migrant)
				spawned_mobs += ai_migrant
				arrived++
				ai_arrived++
	if(!arrived)
		return NOT_ENOUGH_PLAYERS
	fort.next_migrant_wealth = wealth + max(1000, round(wealth / 2))
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && !(H in spawned_mobs))
			to_chat(H, span_notice("A band of [arrived] migrant[arrived == 1 ? "" : "s"] has been seen heading for the fortress."))
	if(ai_arrived)
		for(var/client/C as anything in GLOB.clients)
			if((isobserver(C.mob) || isnewplayer(C.mob)) && fortress_admitted(C.ckey, C))
				to_chat(C, span_boldnotice("[ai_arrived] unclaimed migrant[ai_arrived == 1 ? "" : "s"] reached the fortress. Use Join Unclaimed Dwarf or join from the lobby to play one."))
	fort.add_chronicle("[arrived] migrant[arrived == 1 ? "" : "s"] arrived.")
	return SUCCESSFUL_SPAWN

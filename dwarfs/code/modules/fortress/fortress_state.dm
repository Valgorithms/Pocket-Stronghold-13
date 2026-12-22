// The fortress as a whole: its wealth, its title, its job board and its
// chronicle. Everything a later fortress save needs to store lives in this
// one datum, GLOB.fortress.
//
// The title follows Dwarf Fortress's ladder of fortress ranks (outpost to
// metropolis), scaled for a fortress run by a party of players rather than
// 140 dwarves. A title is earned by population, created wealth and exported
// wealth together, and never drops once earned. Exported wealth only counts
// once the fortress can trade; until then the other two decide.

GLOBAL_DATUM_INIT(fortress, /datum/fortress_state, new)

/datum/fortress_state
	/// Total worth of everything made this round.
	var/created_wealth = 0
	/// Total worth of goods traded away. Stays 0 until trade exists.
	var/exported_wealth = 0
	/// The created wealth at which the next migrant wave is drawn to the fortress.
	var/next_migrant_wealth = 400
	/// TRUE once the fortress can trade, so exported wealth counts toward titles.
	var/trade_enabled = FALSE
	/// Job board orders by id.
	var/list/orders = list()
	/// The id the next order gets.
	var/next_order_id = 1
	/// Most dwarves alive at once.
	var/peak_population = 0
	/// Current title, one of the FORTRESS_TITLE_* defines.
	var/title = FORTRESS_TITLE_OUTPOST
	/// What happened, in order: list(list("time" = text, "text" = text)).
	var/list/chronicle = list()

/// Names of the titles, in ladder order.
/datum/fortress_state/proc/title_names()
	return list("outpost", "hamlet", "village", "town", "city", "metropolis")

/// What each title needs: list(population, created wealth, exported wealth),
/// before the host's scale is applied.
/datum/fortress_state/proc/title_needs()
	return list(
		list(0, 0, 0),
		list(10, 5000, 500),
		list(15, 25000, 2500),
		list(20, 100000, 10000),
		list(25, 200000, 20000),
		list(30, 300000, 30000),
	)

/datum/fortress_state/proc/title_name(rank = title)
	var/list/names = title_names()
	return names[clamp(rank, 1, names.len)]

/// Dwarves alive right now.
/datum/fortress_state/proc/population()
	. = 0
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != DEAD)
			.++

/// The host's scale for every title need, in percent.
/datum/fortress_state/proc/title_scale()
	var/scale = CONFIG_GET(number/fortress_title_scale)
	return isnum(scale) ? max(scale, 1) / 100 : 1

/// The highest title the fortress has earned with these numbers.
/datum/fortress_state/proc/earned_title(pop, created, exported)
	var/list/needs = title_needs()
	var/scale = title_scale()
	. = FORTRESS_TITLE_OUTPOST
	for(var/rank in 2 to needs.len)
		var/list/need = needs[rank]
		if(pop < round(need[1] * scale))
			break
		if(created < round(need[2] * scale))
			break
		if(trade_enabled && exported < round(need[3] * scale))
			break
		. = rank

/// Checks the population and wealth, and raises the title when it is earned.
/datum/fortress_state/proc/update_title()
	peak_population = max(peak_population, population())
	return grant_title(earned_title(peak_population, created_wealth, exported_wealth))

/// Raises the fortress to a title, for example when the home civilization's
/// liaison makes it a barony. Does nothing if the fortress already has it.
/// The reason, if given, is added to the announcement and the chronicle.
/datum/fortress_state/proc/grant_title(rank, reason)
	rank = clamp(rank, FORTRESS_TITLE_OUTPOST, FORTRESS_TITLE_METROPOLIS)
	if(rank <= title)
		return FALSE
	title = rank
	var/text = reason ? "[reason] The fortress is now a [title_name()]." : "The fortress is now a [title_name()]."
	add_chronicle(text)
	for(var/mob/M in GLOB.dwarf_list)
		to_chat(M, span_boldnotice("[text] [title_unlock_text(rank)]"))
	return TRUE

/// What a new title brings, for the announcement.
/datum/fortress_state/proc/title_unlock_text(rank)
	switch(rank)
		if(FORTRESS_TITLE_HAMLET)
			return "Goblins have heard of it and may come raiding."
		if(FORTRESS_TITLE_VILLAGE)
			return "It is big enough to elect a mayor."
		if(FORTRESS_TITLE_TOWN)
			return "Goblins will now come in force, as a siege."
		if(FORTRESS_TITLE_CITY)
			return "Sieges will be bigger still."
		if(FORTRESS_TITLE_METROPOLIS)
			return "It is among the greatest fortresses of the age."
	return ""

/// Adds a line to the fortress's chronicle.
/datum/fortress_state/proc/add_chronicle(text)
	var/date = date_text()
	chronicle += list(list("time" = date, "text" = text))
	// The fortress's story reaches Discord too (webhook.dm). Only the world's own fortress
	// tells it: other fortress states (a reclaim's or a test's) are not this world's.
	if(src == GLOB.fortress)
		var/datum/embark_site/site = embark_site()
		webhook_send_fortress_event("chronicle", site.fortress_name || "The fortress", site.fortress_id, text, date)

/// Adds the worth of a newly made object to created wealth.
/datum/fortress_state/proc/add_created_wealth(amount)
	created_wealth += amount

/// Lines for the round-end report.
/datum/fortress_state/proc/roundend_lines()
	var/list/parts = list()
	parts += "<hr><b><font color=\"#60b6ff\">Fortress</font></b>"
	parts += "[FOURSPACES]├ Title: <b>[capitalize(title_name())]</b>"
	parts += "[FOURSPACES]├ Created wealth: <b>[round(created_wealth)]</b>"
	var/done = 0
	for(var/id in orders)
		var/datum/job_order/order = orders[id]
		if(order.state == JOB_ORDER_DONE)
			done++
	parts += "[FOURSPACES]└ Job board orders finished: <b>[done]</b>"
	if(artifacts.len)
		parts += "<hr><b><font color=\"#60b6ff\">Artifacts</font></b>"
		for(var/i in 1 to artifacts.len)
			parts += "[FOURSPACES][i == artifacts.len ? "└" : "├"] [artifacts[i]]"
	if(chronicle.len)
		parts += "<hr><b><font color=\"#60b6ff\">Chronicle</font></b>"
		for(var/i in 1 to chronicle.len)
			var/list/entry = chronicle[i]
			parts += "[FOURSPACES][i == chronicle.len ? "└" : "├"] [entry["time"]]: [entry["text"]]"
	return parts

/// Every half minute: rechecks the title (population changes on its own),
/// empties the positions of the dead, breaks late mandates, runs elections
/// ends strange moods that ran out of time and breaks down the most stressed.
SUBSYSTEM_DEF(fortress)
	name = "Fortress"
	wait = 30 SECONDS
	flags = SS_NO_INIT | SS_BACKGROUND | SS_KEEP_TIMING
	runlevels = RUNLEVEL_GAME

/datum/controller/subsystem/fortress/fire(resumed)
	if(GLOB.adventure)
		GLOB.adventure.tick()
		return
	var/datum/fortress_state/fort = GLOB.fortress
	fort.update_title()
	fort.check_positions()
	fort.check_mandates()
	fort.check_mood()
	fort.check_stress()
	fort.check_home()
	fort.check_caravan()
	fort.check_skill_rust()
	fort.check_needs()
	fort.check_season()
	fort.check_cave_adaptation()
	fort.check_justice()
	fort.check_squads()
	fort.check_ghosts()
	fort.check_engravings()
	fort.check_food_decay()
	fort.check_animals()
	fort.check_locations()
	fort.check_relationships()
	fort.check_visitors()
	fort.check_designations()
	fort.check_dwarf_ai()
	fort.check_siege()
	fort.check_stockpiles()
	fort.tick_work_orders()
	fort.check_fallen()
	if(fort.election)
		if(world.time >= fort.election.ends_at)
			fort.finish_election()
	else if(fort.needs_election())
		fort.start_election()

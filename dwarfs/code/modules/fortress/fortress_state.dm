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
	. += dwarves_away()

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
	CHECK_TICK
	fort.check_home()
	fort.check_caravan()
	fort.check_skill_rust()
	fort.check_needs()
	fort.check_sleep()
	fort.check_season()
	CHECK_TICK
	fort.check_cave_adaptation()
	fort.check_justice()
	fort.check_squads()
	fort.check_ghosts()
	fort.check_engravings()
	CHECK_TICK
	fort.check_food_decay()
	fort.check_animals()
	fort.check_locations()
	fort.check_rooms()
	fort.check_relationships()
	fort.check_visitors()
	CHECK_TICK
	fort.check_designations()
	fort.check_dwarf_ai()
	fort.check_siege()
	fort.check_captives()
	fort.check_missions()
	fort.check_werebeasts()
	fort.check_stockpiles()
	fort.tick_work_orders()
	fort.check_first_steps()
	fort.check_fallen()
	if(fort.election)
		if(world.time >= fort.election.ends_at)
			fort.finish_election()
	else if(fort.needs_election())
		fort.start_election()

// ---- Fortress Overview TGUI ----------------------------------------------------------

GLOBAL_DATUM_INIT(fortress_overview_panel, /datum/fortress_overview_panel, new)

/datum/fortress_overview_panel

/datum/fortress_overview_panel/ui_state(mob/user)
	return GLOB.conscious_state

/datum/fortress_overview_panel/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_FortressOverview", "Fortress Overview")
		ui.open()
		ui.set_autoupdate(TRUE)

/datum/fortress_overview_panel/ui_data(mob/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/data = list()
	data["can_manage"] = !!fort.can_manage_stockpiles(user)
	data["is_leader"] = !!fort.is_leader(user)
	data["title"] = capitalize(fort.title_name())
	data["title_rank"] = fort.title
	data["population"] = fort.population()
	data["peak_population"] = fort.peak_population
	data["created_wealth"] = round(fort.created_wealth)
	data["exported_wealth"] = round(fort.exported_wealth)
	data["trade_enabled"] = !!fort.trade_enabled
	data["artifacts"] = fort.artifacts.Copy()
	var/list/needs = fort.title_needs()
	var/scale = fort.title_scale()
	if(fort.title < length(needs))
		var/list/next_need = needs[fort.title + 1]
		data["next_title"] = list(
			"name" = capitalize(fort.title_name(fort.title + 1)),
			"population" = round(next_need[1] * scale),
			"created_wealth" = round(next_need[2] * scale),
			"exported_wealth" = round(next_need[3] * scale),
		)
	else
		data["next_title"] = null

	var/list/pos_list = list()
	var/list/pos_titles = fort.position_titles()
	for(var/id in pos_titles)
		var/mob/living/holder = fort.position_holder(id)
		var/needed_rank = pos_titles[id]
		pos_list += list(list(
			"key" = id,
			"id" = capitalize(id),
			"holder" = holder ? holder.real_name : null,
			"holder_is_npc" = holder ? fortress_position_is_npc(holder) : FALSE,
			"title_needed" = capitalize(fort.title_name(needed_rank)),
			"unlocked" = fort.title >= needed_rank,
			"appointable" = (id != FORTRESS_POSITION_MAYOR && fort.title >= needed_rank),
			"can_take_over" = !!fort.can_take_over_position(user, id),
		))
	data["positions"] = pos_list
	data["election_active"] = !!fort.election

	var/list/mandate_list = list()
	for(var/datum/fortress_mandate/mandate as anything in fort.mandates)
		mandate_list += list(list(
			"item_name" = mandate.item_name,
			"made" = mandate.made,
			"needed" = mandate.needed,
			"issuer" = mandate.issuer_name,
			"time_left" = DisplayTimeText(max(mandate.deadline - world.time, 0), 1),
		))
	data["mandates"] = mandate_list

	data["civilian_alert_active"] = !!fort.civilian_alert_active
	data["active_alert_burrow"] = fort.active_alert_burrow
	data["max_burrows"] = BURROW_MAX_COUNT
	data["max_side"] = BURROW_MAX_SIDE
	var/turf/here = get_turf(user)
	data["current_pos"] = list(
		"x" = here ? here.x : 1,
		"y" = here ? here.y : 1,
		"z" = here ? here.z : 1,
		"storey" = storey_of(user),
	)
	var/list/dwarf_list = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD)
			dwarf_list += list(list("key" = fortress_member_key(H), "name" = H.real_name, "squad" = !!fort.squad_of(H), "is_npc" = fortress_position_is_npc(H)))
	data["dwarves"] = dwarf_list
	var/list/burrow_list = list()
	for(var/id in fort.burrows)
		var/datum/burrow/B = fort.burrows[id]
		var/list/member_list = list()
		for(var/key in B.members)
			member_list += list(list("key" = key, "name" = B.members[key]))
		burrow_list += list(list(
			"id" = B.id,
			"name" = B.name,
			"description" = B.description,
			"color" = B.color,
			"x1" = B.x1,
			"y1" = B.y1,
			"x2" = B.x2,
			"y2" = B.y2,
			"z" = B.z,
			"storey" = B.storey,
			"storey_name" = storey_name(B.storey),
			"all_civilians" = !!B.all_civilians,
			"active" = !!B.active,
			"members" = member_list,
		))
	data["burrows"] = burrow_list

	var/list/recent = list()
	var/start_idx = max(1, length(fort.chronicle) - 39)
	for(var/i in start_idx to length(fort.chronicle))
		recent += list(fort.chronicle[i])
	data["chronicle"] = recent
	data["first_steps"] = fort.first_steps_ui_data()
	return data

/datum/fortress_overview_panel/ui_act(action, params)
	. = ..()
	if(.)
		return
	var/mob/living/user = usr
	var/datum/fortress_state/fort = GLOB.fortress
	if(!user)
		return FALSE
	if(action == "open_wiki")
		var/page = istext(params["page"]) ? params["page"] : ""
		var/url = ps13_wiki_url("", page)
		if(user.client && url)
			user.client << link(url)
		else if(url)
			var/datum/discord_watch/browser = ps13_discord_watch_for_mob(user)
			browser?.open_link(url)
		return TRUE
	if(!fort)
		return FALSE
	if(action == "take_over_position")
		var/pos_id = params["position"]
		if(!istext(pos_id))
			return FALSE
		return fort.take_over_position(user, pos_id)
	if(action == "appoint_position")
		var/pos_id = params["position"]
		var/target_key = params["key"]
		if(!istext(pos_id))
			return FALSE
		var/mob/living/target = null
		if(istext(target_key) && length(target_key))
			for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
				if(H.stat != DEAD && fortress_member_key(H) == target_key)
					target = H
					break
			if(!target)
				return FALSE
		return fort.appoint_position(user, pos_id, target)
	if(!fort.can_manage_stockpiles(user))
		return FALSE
	switch(action)
		if("create_burrow")
			var/turf/here = get_turf(user)
			var/x1 = isnum(params["x1"]) ? params["x1"] : (here ? here.x : 1)
			var/y1 = isnum(params["y1"]) ? params["y1"] : (here ? here.y : 1)
			var/x2 = isnum(params["x2"]) ? params["x2"] : (x1 + 4)
			var/y2 = isnum(params["y2"]) ? params["y2"] : (y1 + 4)
			var/z = isnum(params["z"]) ? params["z"] : (here ? here.z : 1)
			var/storey = isnum(params["storey"]) ? params["storey"] : storey_of(user)
			var/raw_name = istext(params["name"]) ? params["name"] : ""
			var/raw_desc = istext(params["description"]) ? params["description"] : ""
			var/raw_color = istext(params["color"]) ? params["color"] : "#5ea3e8"
			var/all_civ = !!params["all_civilians"]
			return !!fort.create_burrow(user, raw_name, x1, y1, x2, y2, z, storey, raw_desc, raw_color, all_civ)
		if("delete_burrow")
			var/id = params["id"]
			if(!istext(id))
				return FALSE
			return fort.delete_burrow(user, id)
		if("toggle_burrow_civilians")
			var/id = params["id"]
			if(!istext(id))
				return FALSE
			return fort.set_burrow_all_civilians(user, id, !!params["enabled"])
		if("assign_burrow")
			var/id = params["id"]
			var/key = params["key"]
			if(!istext(id) || !istext(key))
				return FALSE
			for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
				if(H.stat != DEAD && fortress_member_key(H) == key)
					return fort.assign_burrow(user, id, H, !!params["assigned"])
			return FALSE
		if("set_alert")
			var/active = !!params["active"]
			var/id = istext(params["id"]) ? params["id"] : null
			return fort.set_civilian_alert(user, active, id)
		if("deactivate_alert")
			return fort.set_civilian_alert(user, FALSE, null)
	return FALSE

/mob/living/carbon/human/verb/fortress_overview()
	set name = "Fortress Overview"
	set category = "IC"
	set desc = "View fortress titles, wealth, nobles, mandates, burrows, civilian alerts, and recent chronicle."
	GLOB.fortress_overview_panel.ui_interact(src)

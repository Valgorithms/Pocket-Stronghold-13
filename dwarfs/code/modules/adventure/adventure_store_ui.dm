// The lobby's Adventure Mode menu and windows: the adventurer you play (tgui
// "_AdventurerCreate") and the map an adventure begins and travels on (tgui
// "_AdventureMap").

/mob/dead/new_player/proc/adventure_menu()
	if(!fortress_lobby() || !client)
		return
	var/datum/fortress_store/store = GLOB.fortress_store
	var/datum/fortress_record/record = store.adventure_of(ckey)
	var/list/options = list("Make your adventurer")
	if(record)
		options += record.on_the_road() ? "Pick where the party goes" : "Go to your adventure"
		options += "End the adventure"
	else
		options += "Begin an adventure"
	var/summary = record ? "[record.name]: [record.on_the_road() ? "on the road" : "in [record.adventure["place"]["name"]], [record.state_text()]"]." : "Walk the world as an adventurer, alone or with your party. To join somebody else's adventure, find it on the Fortress board."
	var/choice = tgui_input_list(src, summary, "Adventure Mode", options)
	if(!choice || QDELETED(src) || !client)
		return
	switch(choice)
		if("Make your adventurer")
			var/datum/adventurer_create/create = new(src)
			create.ui_interact(src)
		if("Begin an adventure")
			var/datum/fortress_party/party = fortress_party_of(ckey)
			if(party && party.leader != ckey)
				to_chat(src, span_warning("Only the party leader can begin an adventure."))
				return
			adventure_map()
		if("Pick where the party goes")
			adventure_map(record)
		if("Go to your adventure")
			fortress_join(record)
		if("End the adventure")
			adventure_end(record)

/mob/dead/new_player/proc/adventure_end(datum/fortress_record/record)
	if(tgui_alert(src, "End [record.name]? Its party and everything they carry are gone for good. This can't be undone.", "End the adventure", list("End it", "Cancel")) != "End it")
		return
	if(QDELETED(src) || QDELETED(record) || record.owner != ckey)
		return
	var/error = record.home().delete(record)
	to_chat(src, error ? span_warning(html_encode(error)) : span_notice("[html_encode(record.name)] is over."))

/// Opens the travel map for record, or the one to begin a new adventure on.
/mob/dead/new_player/proc/adventure_map(datum/fortress_record/record)
	var/datum/fortress_world/current = fortress_world()
	if(!current)
		fortress_world_ensure()
		to_chat(src, span_warning("The world is still being made. Try again in a moment."))
		return
	if(record && !current.holds(record))
		to_chat(src, span_warning("The world [html_encode(record.name)] walked is gone. End the adventure from the Adventure Mode menu to begin another."))
		return
	var/datum/adventure_map/map = new(src, current, record)
	map.ui_interact(src)

// ---- the adventurer ------------------------------------------------------------------

/datum/adventurer_create
	var/mob/dead/new_player/viewer
	var/list/sheet
	var/saved = TRUE

/datum/adventurer_create/New(mob/dead/new_player/viewer)
	src.viewer = viewer
	sheet = adventurer_sheet(viewer.ckey)

/datum/adventurer_create/Destroy()
	viewer = null
	return ..()

/datum/adventurer_create/ui_state(mob/user)
	return GLOB.always_state

/datum/adventurer_create/ui_status(mob/user, datum/ui_state/state)
	return user == viewer && isnewplayer(user) ? UI_INTERACTIVE : UI_CLOSE

/datum/adventurer_create/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(user, src, "_AdventurerCreate", "Your adventurer")
		ui.open()

/datum/adventurer_create/ui_close(mob/user)
	qdel(src)

/datum/adventurer_create/ui_static_data(mob/user)
	var/list/skill_data = list()
	var/list/skills = embark_skills()
	for(var/id in skills)
		skill_data += list(list("id" = id, "name" = skills[id][1]))
	var/list/costs = list()
	for(var/level in SKILL_LEVEL_NONE to EMBARK_MAX_SKILL)
		costs += embark_skill_cost(level)
	var/list/background_data = list()
	var/list/backgrounds = adventurer_backgrounds()
	for(var/id in backgrounds)
		background_data += list(list("id" = id, "name" = backgrounds[id][1], "points" = backgrounds[id][2], "about" = backgrounds[id][3]))
	return list(
		"skills" = skill_data,
		"skill_levels" = list("None", "Novice", "Adequate", "Competent", "Proficient"),
		"skill_costs" = costs,
		"races" = adventurer_races(),
		"backgrounds" = background_data)

/datum/adventurer_create/ui_data(mob/user)
	var/list/trades = list()
	for(var/profession in embark_professions())
		trades += list(list("id" = profession, "name" = adventurer_trade_name(profession, sheet["race"])))
	return list(
		"name" = sheet["name"],
		"race" = sheet["race"],
		"gender" = sheet["gender"],
		"background" = sheet["background"],
		"profession" = sheet["profession"],
		"known" = sheet["skills"],
		"trades" = trades,
		"left" = adventurer_points_left(sheet),
		"saved" = saved)

/datum/adventurer_create/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	var/value = params["value"]
	switch(action)
		if("name")
			var/name = fortress_clean_name("[value]")
			if(!name && length(trim("[value]")))
				to_chat(viewer, span_warning("A name has 2 to 32 letters, digits, spaces, ' and -."))
				return FALSE
			sheet["name"] = name || ""
		if("race")
			if(!(value in adventurer_races()))
				return FALSE
			sheet["race"] = value
		if("gender")
			if(!(value in list("male", "female")))
				return FALSE
			sheet["gender"] = value
		if("background")
			if(!(value in adventurer_backgrounds()))
				return FALSE
			sheet["background"] = value
			if(adventurer_points_left(sheet) < 0)
				sheet["skills"] = list()
		if("profession")
			if(!(value in embark_professions()))
				return FALSE
			sheet["profession"] = value
		if("skill")
			var/id = params["skill"]
			var/level = text2num("[value]")
			if(!(id in embark_skills()) || !isnum(level))
				return FALSE
			level = clamp(round(level), SKILL_LEVEL_NONE, EMBARK_MAX_SKILL)
			var/list/skills = sheet["skills"]
			if(adventurer_points_left(sheet) - embark_skill_cost(level) + embark_skill_cost(skills[id] || SKILL_LEVEL_NONE) < 0)
				to_chat(viewer, span_warning("Not enough points."))
				return FALSE
			if(level == SKILL_LEVEL_NONE)
				skills -= id
			else
				skills[id] = level
		if("save")
			var/list/clean = adventurer_check_sheet(sheet)
			if(!islist(clean))
				to_chat(viewer, span_warning("That adventurer can't set out: [clean]."))
				return FALSE
			adventurer_save_sheet(viewer.ckey, clean)
			saved = TRUE
			to_chat(viewer, span_notice("[html_encode(adventurer_sheet_text(clean))], is ready for the road."))
			return TRUE
		else
			return FALSE
	saved = FALSE
	return TRUE

// ---- the map -------------------------------------------------------------------------

/datum/adventure_map
	var/mob/dead/new_player/viewer
	var/datum/fortress_world/world_shown
	/// The travelling adventure, or null when a new one begins here.
	var/datum/fortress_record/record
	var/selected_x
	var/selected_y
	/// Tiles of road from where the party is.
	var/list/distance

/datum/adventure_map/New(mob/dead/new_player/viewer, datum/fortress_world/world_shown, datum/fortress_record/record)
	src.viewer = viewer
	src.world_shown = world_shown
	src.record = record
	if(record)
		distance = world_shown.road_distances(world_shown.tile(record.tile[1], record.tile[2]))

/datum/adventure_map/Destroy()
	viewer = null
	world_shown = null
	record = null
	return ..()

/datum/adventure_map/ui_state(mob/user)
	return GLOB.always_state

/datum/adventure_map/ui_status(mob/user, datum/ui_state/state)
	if(user != viewer || !isnewplayer(user) || world_shown != fortress_world())
		return UI_CLOSE
	if(record && (!record.on_the_road() || !record.adventure_may_lead(user.ckey)))
		return UI_CLOSE
	return UI_INTERACTIVE

/datum/adventure_map/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(user, src, "_AdventureMap", record ? "[record.name]: where to?" : "Begin an adventure")
		ui.open()

/datum/adventure_map/ui_close(mob/user)
	qdel(src)

/datum/adventure_map/ui_static_data(mob/user)
	return world_shown.map_data()

/datum/adventure_map/ui_data(mob/user)
	var/datum/fortress_store/store = GLOB.fortress_store
	var/list/fortresses = list()
	var/list/occupied = store.occupied(world_shown)
	for(var/key in occupied)
		var/datum/fortress_record/fortress = occupied[key]
		fortresses += list(list("x" = fortress.tile[1], "y" = fortress.tile[2], "name" = fortress.name, "owner" = fortress.owner, "state" = fortress.state_text()))
	var/list/quests = list()
	if(record)
		for(var/list/quest in record.adventure["quests"])
			if(quest["state"] == "paid")
				continue
			var/done = quest["state"] == "done"
			quests += list(list("text" = quest["text"], "done" = done, "place" = done ? quest["home"] : quest["place"],
				"x" = done ? quest["home_x"] : quest["x"], "y" = done ? quest["home_y"] : quest["y"]))
	return list(
		"travelling" = record ? TRUE : FALSE,
		"here" = record ? list("x" = record.tile[1], "y" = record.tile[2], "name" = record.adventure["place"]["name"]) : null,
		"coin" = record ? record.adventure["coin"] : 0,
		"fortresses" = fortresses,
		"quests" = quests,
		"selected" = selected_x ? tile_panel(occupied) : null)

/datum/adventure_map/proc/tile_panel(list/occupied)
	var/i = world_shown.tile(selected_x, selected_y)
	var/list/site = world_shown.site_on(i)
	var/datum/fortress_record/fortress = occupied["[i]"]
	var/about
	if(fortress)
		about = "[fortress.name], [fortress.owner]'s fortress. You see it as it last slept, and nothing you do there reaches it."
	else if(site)
		var/list/place = world_shown.adventure_place(selected_x, selected_y)
		about = capitalize(place["text"]) + "."
	var/list/told = list()
	for(var/list/event in world_shown.history_near(i))
		told += "Year [event["year"]]: [event["text"]]"
	return list(
		"x" = selected_x,
		"y" = selected_y,
		"description" = world_shown.describe(selected_x, selected_y),
		"about" = about,
		"days" = record && distance[i] ? adventure_days(distance[i]) : null,
		"refusal" = refusal(i),
		"told" = told)

/datum/adventure_map/proc/refusal(i)
	if(record)
		return GLOB.fortress_store.travel_refusal(record, world_shown, selected_x, selected_y, distance)
	return world_shown.is_peaceful_settlement(world_shown.site_on(i)) ? null : "Adventures begin in a settlement at peace."

/datum/adventure_map/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	switch(action)
		if("select")
			var/x = text2num("[params["x"]]")
			var/y = text2num("[params["y"]]")
			if(!isnum(x) || !isnum(y) || !world_shown.valid(round(x), round(y)))
				return FALSE
			selected_x = round(x)
			selected_y = round(y)
			return TRUE
		if("go")
			if(!selected_x || refusal(world_shown.tile(selected_x, selected_y)))
				return FALSE
			INVOKE_ASYNC(src, record ? PROC_REF(travel) : PROC_REF(begin))
			return TRUE
	return FALSE

/datum/adventure_map/proc/travel()
	var/error = GLOB.fortress_store.adventure_travel(record, selected_x, selected_y)
	if(error)
		to_chat(viewer, span_warning(html_encode(error)))
		return
	for(var/key in record.waiting)
		var/client/C = GLOB.directory[key]
		if(C)
			to_chat(C, span_boldnotice("The party sets out for [html_encode(record.adventure["place"]["name"])]. You'll be sent there when it is ready."), type = MESSAGE_TYPE_STORY)
	SStgui.close_uis(src)

/datum/adventure_map/proc/begin()
	var/x = selected_x
	var/y = selected_y
	var/mob/dead/new_player/player = viewer
	var/datum/fortress_world/current = world_shown
	var/name = fortress_clean_name(tgui_input_text(player, "Name your band (2 to 32 letters, digits, spaces, ' and -).", "Begin an adventure", "[player.ckey]'s band", 32, encode = FALSE))
	if(QDELETED(player) || !player.client)
		return
	if(!name)
		to_chat(player, span_warning("That name can't be used."))
		return
	if(player.adventure_begin(name, current, x, y) && !QDELETED(src))
		SStgui.close_uis(src)

/// Begins an adventure for the party (or a player alone). Returns the record, or null.
/mob/dead/new_player/proc/adventure_begin(name, datum/fortress_world/current, x, y)
	var/datum/fortress_party/party = fortress_party_of(ckey)
	if(party && party.leader != ckey)
		to_chat(src, span_warning("Only the party leader can begin an adventure."))
		return null
	if(current != fortress_world())
		to_chat(src, span_warning("The world changed while you were choosing. Pick a place again."))
		return null
	var/list/members = party ? party.members.Copy() : list(ckey)
	var/datum/fortress_record/record = GLOB.fortress_store.create_adventure(name, ckey, members, current, x, y)
	if(istext(record))
		to_chat(src, span_warning(record))
		return null
	record.waiting |= members
	var/message = "[html_encode(name)] sets out from [html_encode(record.adventure["place"]["name"])]. It is [record.state_text()]; you'll be sent there when it starts."
	if(party)
		party.tell(message)
		qdel(party)
	else
		to_chat(src, span_notice(message))
	return record

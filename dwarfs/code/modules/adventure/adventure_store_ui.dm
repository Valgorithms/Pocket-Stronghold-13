// The Adventure page of the Fortress Menu: the adventurer you play, the adventures you are
// on, and the map an adventure begins and travels on.

/// The adventurer somebody is making.
/datum/adventurer_draft
	var/key
	var/list/sheet
	var/saved = TRUE

/datum/adventurer_draft/New(key)
	src.key = key
	sheet = adventurer_sheet(key)

/datum/adventurer_draft/proc/shown()
	var/list/trades = list()
	for(var/profession in embark_professions())
		trades += list(list("id" = profession, "name" = adventurer_trade_name(profession, sheet["race"])))
	return list(
		"name" = sheet["name"],
		"text" = adventurer_sheet_text(adventurer_sheet(key)),
		"race" = sheet["race"],
		"gender" = sheet["gender"],
		"background" = sheet["background"],
		"profession" = sheet["profession"],
		"known" = sheet["skills"],
		"trades" = trades,
		"left" = adventurer_points_left(sheet),
		"saved" = saved,
	)

/// Changes one part of the adventurer. Returns null, or why not.
/datum/adventurer_draft/proc/change(part, value, skill)
	switch(part)
		if("name")
			var/name = fortress_clean_name("[value]")
			if(!name && length(trim("[value]")))
				return FORTRESS_NAME_RULE
			sheet["name"] = name || ""
		if("race")
			if(!(value in adventurer_races_here()))
				return "Nobody of that people takes the road."
			sheet["race"] = value
		if("gender")
			if(!(value in list("male", "female")))
				return "An adventurer is male or female."
			sheet["gender"] = value
		if("background")
			if(!(value in adventurer_backgrounds()))
				return "There is no such background."
			sheet["background"] = value
			if(adventurer_points_left(sheet) < 0)
				sheet["skills"] = list()
		if("profession")
			if(!(value in embark_professions()))
				return "There is no such trade."
			sheet["profession"] = value
		if("skill")
			var/error = embark_set_skill(sheet["skills"], skill, value, adventurer_points_left(sheet))
			if(error)
				return error
		else
			return "An adventurer has no such thing."
	saved = FALSE
	return null

/// Keeps the adventurer for the next adventure. Returns null, or why not.
/datum/adventurer_draft/proc/keep()
	var/list/clean = adventurer_check_sheet(sheet)
	if(!islist(clean))
		return "That adventurer can't set out: [clean]."
	adventurer_save_sheet(key, clean)
	saved = TRUE
	return null

/// The map of one adventure on the road, or the one a new adventure begins on.
/datum/adventure_map
	parent_type = /datum/world_map_view
	/// The travelling adventure, or null when a new one begins here.
	var/datum/fortress_record/record
	/// Which visit of it this map was made after.
	var/visit
	/// Tiles of road from where the party is.
	var/list/distance

/datum/adventure_map/New(datum/fortress_world/world_shown, datum/fortress_record/record)
	..()
	src.record = record
	if(record)
		visit = record.adventure["visit"]
		distance = world_shown.road_distances(world_shown.tile(record.tile[1], record.tile[2]))

/datum/adventure_map/Destroy()
	record = null
	return ..()

/datum/adventure_map/proc/shown()
	var/list/occupied = GLOB.fortress_store.occupied(world_shown)
	var/list/quests = list()
	for(var/list/quest in record?.adventure["quests"])
		if(quest["state"] == "paid")
			continue
		var/done = quest["state"] == "done" || (quest["kind"] == "rescue" && quest["under_way"])
		quests += list(list("text" = quest["text"], "done" = done, "place" = done ? quest["home"] : quest["place"],
			"x" = done ? quest["home_x"] : quest["x"], "y" = done ? quest["home_y"] : quest["y"]))
	return list(
		"travelling" = record?.name,
		"here" = record ? list("x" = record.tile[1], "y" = record.tile[2], "name" = record.adventure["place"]["name"]) : null,
		"coin" = record ? record.adventure["coin"] : 0,
		"fortresses" = world_map_fortresses(occupied),
		"quests" = quests,
		"selected" = selected_x ? place_panel(occupied) : null,
	)

/// What the panel shows for the picked tile.
/datum/adventure_map/proc/place_panel(list/occupied)
	var/i = world_shown.tile(selected_x, selected_y)
	var/list/site = world_shown.site_on(i)
	var/datum/fortress_record/fortress = occupied["[i]"]
	var/about
	if(fortress)
		about = "[fortress.name], [shown_account(fortress.owner)]'s fortress. You see it as it last slept, and nothing you do there reaches it."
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
		"evil_land" = world_shown.evil_lines(i),
		"days" = record && distance[i] ? adventure_days(distance[i], record.adventure_mounted()) : null,
		"mounted" = record ? !!record.adventure_mounted() : FALSE,
		"refusal" = refusal(),
		"told" = told,
	)

/// Why the party can't go to the picked tile, or null.
/datum/adventure_map/proc/refusal()
	if(record)
		return GLOB.fortress_store.travel_refusal(record, world_shown, selected_x, selected_y, distance)
	return world_shown.is_peaceful_settlement(world_shown.site_on(world_shown.tile(selected_x, selected_y))) ? null : "Adventures begin in a settlement at peace."

/// The adventure on the road that waits for key to pick a place, or null.
/datum/fortress_store/proc/adventure_waiting_on(key)
	RETURN_TYPE(/datum/fortress_record)
	var/datum/fortress_world/current = fortress_world()
	for(var/id in records)
		var/datum/fortress_record/record = records[id]
		if(record.on_the_road() && record.is_member(key) && record.adventure_may_lead(key) && current?.holds(record))
			return record
	return null

/// The map this player picks a place on now. Null while the world is made.
/datum/fortress_menu/proc/adventure_map()
	RETURN_TYPE(/datum/adventure_map)
	var/datum/fortress_world/current = fortress_world()
	if(!current)
		fortress_world_ensure()
		journey = null
		return null
	var/datum/fortress_record/road = GLOB.fortress_store.adventure_waiting_on(me())
	if(journey?.world_shown != current || journey.record != road || journey.visit != road?.adventure["visit"])
		journey = new(current, road)
	return journey

/datum/fortress_menu/proc/adventurer()
	RETURN_TYPE(/datum/adventurer_draft)
	if(!adventurer)
		adventurer = new(me())
	return adventurer

/datum/fortress_menu_page/adventure
	id = "adventure"

/datum/fortress_menu_page/adventure/page_static_data(datum/fortress_menu/window, mob/user)
	var/list/background_data = list()
	var/list/backgrounds = adventurer_backgrounds()
	for(var/id in backgrounds)
		background_data += list(list("id" = id, "name" = backgrounds[id][1], "points" = backgrounds[id][2], "about" = backgrounds[id][3]))
	return embark_skill_data() + list(
		"map" = window.terrain(),
		"races" = adventurer_races_here(),
		"backgrounds" = background_data,
	)

/datum/fortress_menu_page/adventure/page_data(datum/fortress_menu/window, mob/dead/new_player/user)
	window.check_terrain(user)
	var/key = window.me()
	var/datum/fortress_store/store = GLOB.fortress_store
	var/datum/fortress_world/current = fortress_world()
	var/list/mine = list()
	for(var/id in store.records)
		var/datum/fortress_record/record = store.records[id]
		if(!record.adventure || !record.is_member(key))
			continue
		var/list/party = list()
		for(var/member in record.adventure["party"])
			party += shown_account(member)
		mine += list(store.list_row(record, key) + list(
			"party" = party,
			"renown" = record.adventure["renown"],
			"lost_world" = current && !current.holds(record),
		))
	return list(
		"adventurer" = window.adventurer().shown(),
		"adventures" = mine,
		"journey" = window.adventure_map()?.shown(),
		"begin_refusal" = user.adventure_refusal(),
		"suggestion" = "[shown_account(key)]'s band",
	)

/datum/fortress_menu_page/adventure/page_act(datum/fortress_menu/window, mob/dead/new_player/user, action, list/params)
	switch(action)
		if("adventurer")
			return window.report(user, window.adventurer().change(params["part"], params["value"], params["skill"]))
		if("keep_adventurer")
			var/datum/adventurer_draft/draft = window.adventurer()
			return window.report(user, draft.keep(), "[adventurer_sheet_text(draft.sheet)], is ready for the road.")
		if("select")
			return window.adventure_map()?.pick_tile(params)
		if("begin")
			var/datum/adventure_map/map = window.adventure_map()
			if(!map || map.record || !map.selected_x)
				return FALSE
			var/name = fortress_clean_name("[params["name"]]")
			return window.report(user, name ? user.adventure_begin(name, map.world_shown, map.selected_x, map.selected_y) : FORTRESS_NAME_RULE)
		if("travel")
			var/datum/adventure_map/map = window.adventure_map()
			if(!map?.record || !map.selected_x)
				return FALSE
			return window.report(user, GLOB.fortress_store.adventure_travel(map.record, map.selected_x, map.selected_y))
		if("end")
			var/datum/fortress_record/record = GLOB.fortress_store.get(params["id"])
			if(!record?.adventure || record.owner != window.me())
				return FALSE
			return window.report(user, record.home().delete(record), "[record.name] is over.")
	return window.fortress_act(user, action, params)

/// Why this player can't begin an adventure, or null.
/mob/dead/new_player/proc/adventure_refusal()
	. = leader_refusal()
	if(!. && GLOB.fortress_store.adventure_of(account_key()))
		return "You already lead an adventure. End it first."

/// Begins an adventure for the party (or a player alone). Returns null, or why not.
/mob/dead/new_player/proc/adventure_begin(name, datum/fortress_world/current, x, y)
	var/refusal = adventure_refusal()
	if(refusal)
		return refusal
	if(current != fortress_world())
		return "The world changed while you were choosing. Pick a place again."
	var/datum/fortress_record/record = GLOB.fortress_store.create_adventure(name, account_key(), travellers(), current, x, y)
	if(istext(record))
		return record
	set_out_for(record, "[name] sets out from [record.adventure["place"]["name"]]. It is [record.state_text()]. You'll be sent there when it starts.")
	return null

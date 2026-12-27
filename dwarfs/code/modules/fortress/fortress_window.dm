// The Fortress window: everything a dwarf can see and do about the fortress, in one window
// with a menu down its left side (tgui/packages/tgui/interfaces/_Fortress).
//
// Every page is one /datum/fortress_page. It says what the page shows (page_data()) and does
// what is clicked on it (page_act()). The page types sit beside the systems they show:
// stocks in stockpiles.dm, animals in husbandry.dm, people in relationships.dm, and so on.
// The pages that were windows of their own (overview, work details, squads, justice) keep
// their panel datum, and their page hands the data and the clicks on to it.
//
// A window belongs to one dwarf (/mob/living/carbon/human/var/fortress_window) and stays with
// them when it closes, so it opens on the page it showed last. The verbs in the Fortress tab
// open it on their own page.

/mob/living/carbon/human
	/// The Fortress window of whoever plays this dwarf. Made when first opened.
	var/tmp/datum/fortress_window/fortress_window

/// Every page, by id.
/proc/fortress_pages()
	RETURN_TYPE(/list)
	var/static/list/datum/fortress_page/pages
	if(!pages)
		pages = list()
		for(var/path in subtypesof(/datum/fortress_page))
			var/datum/fortress_page/page = new path
			if(page.id)
				pages[page.id] = page
	return pages

/// Opens the Fortress window for user on page_id, or on the page it showed last.
/proc/open_fortress_window(mob/user, page_id)
	var/mob/living/carbon/human/dwarf = user
	if(!istype(dwarf) || !GLOB.fortress)
		return FALSE
	if(!dwarf.fortress_window)
		dwarf.fortress_window = new
	if(page_id)
		dwarf.fortress_window.show_page(dwarf, page_id)
	dwarf.fortress_window.ui_interact(dwarf)
	return TRUE

/datum/fortress_window
	/// The id of the page shown.
	var/page = "overview"
	/// What a page worked out and keeps for a while, as list(data, world.time it was made). Empty on a new page.
	var/list/kept = list()
	/// The last thing the window said, as list("text", "good"), and when it goes away.
	var/list/note
	var/note_until = 0

/datum/fortress_window/Destroy()
	SStgui.close_uis(src)
	return ..()

/// Says at the top of the page what came of what user did. quiet when the chat says it already.
/datum/fortress_window/proc/tell(mob/user, text, good = TRUE, quiet = FALSE)
	note = list("text" = text, "good" = good)
	note_until = world.time + 8 SECONDS
	if(!quiet)
		to_chat(user, good ? span_notice(text) : span_warning(text))

/datum/fortress_window/proc/shown_page()
	RETURN_TYPE(/datum/fortress_page)
	return fortress_pages()[page]

/datum/fortress_window/proc/show_page(mob/user, page_id)
	if(!istext(page_id) || !fortress_pages()[page_id])
		return FALSE
	if(page_id != page)
		page = page_id
		kept = list()
		note = null
		update_static_data(user)
	return TRUE

/// What was kept under key less than for_time ago, or null.
/datum/fortress_window/proc/kept_data(key, for_time)
	var/list/entry = kept[key]
	return entry && world.time < entry[2] + for_time ? entry[1] : null

/datum/fortress_window/proc/keep_data(key, data)
	kept[key] = list(data, world.time)
	return data

/datum/fortress_window/ui_state(mob/user)
	return GLOB.conscious_state

/datum/fortress_window/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_Fortress", "Fortress")
		ui.open()
		ui.set_autoupdate(TRUE)

/datum/fortress_window/ui_static_data(mob/user)
	return shown_page().page_static_data(src, user) || list()

/datum/fortress_window/ui_data(mob/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/data = shown_page().page_data(src, user) || list()
	data["hub"] = list(
		"page" = page,
		"name" = embark_site()?.fortress_name,
		"title" = capitalize(fort.title_name()),
		"population" = fort.population(),
		"date" = fort.date_text(),
		"can_manage" = !!fort.can_manage_stockpiles(user),
		"standing" = fort.standing_words(user),
		"badges" = fort.window_badges(user),
		"note" = note && world.time < note_until ? note : null,
	)
	return data

/datum/fortress_window/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	var/mob/living/carbon/human/user = usr
	if(!istype(user) || !GLOB.fortress)
		return FALSE
	switch(action)
		if("hub_page")
			return show_page(user, params["page"])
		if("open_wiki")
			fortress_open_wiki(user, params["page"])
			return TRUE
	. = shown_page().page_act(src, user, action, params, ui, state)
	if(.)
		kept = list()

/// Opens a page of the player wiki in user's own browser.
/proc/fortress_open_wiki(mob/user, page)
	var/url = ps13_wiki_url("", istext(page) ? page : "")
	if(!url)
		return
	if(user.client)
		user.client << link(url)
		return
	var/datum/discord_watch/browser = ps13_discord_watch_for_mob(user)
	browser?.open_link(url)

/// What user is to the fortress, for the foot of the menu.
/datum/fortress_state/proc/standing_words(mob/user)
	var/list/words = list()
	if(is_leader(user))
		words += "lead the fortress"
	for(var/id in position_titles())
		if(id != FORTRESS_POSITION_MAYOR && holds_position(user, id))
			words += "are its [id]"
	var/datum/squad/squad = squad_of(user)
	if(squad)
		words += "serve in [squad.name]"
	return length(words) ? "You [english_list(words)]." : "You are one of its dwarves."

/// What waits for user on each page: page id = list("count", "urgent").
/datum/fortress_state/proc/window_badges(mob/user)
	. = list()
	var/to_check = 0
	for(var/id in orders)
		var/datum/job_order/order = orders[id]
		if(order.state == JOB_ORDER_CHECK && can_manage_order(user, order))
			to_check++
	if(to_check)
		.["orders"] = list("count" = to_check)
	if(length(mandates))
		.["nobles"] = list("count" = length(mandates))
	if(civilian_alert_active)
		.["burrows"] = list("count" = 1, "urgent" = TRUE)
	var/datum/squad/squad = squad_of(user)
	if(squad && squad.order != SQUAD_ORDER_NONE)
		.["squads"] = list("count" = 1, "urgent" = TRUE)
	if(is_judge(user))
		var/open_cases = 0
		for(var/id in justice_cases)
			var/datum/justice_case/case = justice_cases[id]
			if(!case.closed)
				open_cases++
		if(open_cases)
			.["justice"] = list("count" = open_cases)

// ---- the pages -------------------------------------------------------------------

/datum/fortress_page
	/// Its id in the window's menu (_Fortress/index.tsx). None: a base type.
	var/id

/// What the page shows. It is asked for about once a second while the window is open.
/datum/fortress_page/proc/page_data(datum/fortress_window/window, mob/living/user)
	return list()

/// What the page shows that does not change while it is open, or null.
/datum/fortress_page/proc/page_static_data(datum/fortress_window/window, mob/living/user)
	return null

/// Does what user clicked. Everything in params comes from the client. Returns TRUE when something changed.
/datum/fortress_page/proc/page_act(datum/fortress_window/window, mob/living/carbon/human/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	return FALSE

/// A page that shows a panel datum (fortress_state.dm, work_details.dm, squads.dm, justice.dm).
/datum/fortress_page/panel

/datum/fortress_page/panel/proc/panel()
	RETURN_TYPE(/datum)
	return null

/datum/fortress_page/panel/page_data(datum/fortress_window/window, mob/living/user)
	return panel().ui_data(user)

/datum/fortress_page/panel/page_act(datum/fortress_window/window, mob/living/carbon/human/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	return panel().ui_act(action, params, ui, state)

/datum/fortress_page/panel/overview
	id = "overview"

/datum/fortress_page/panel/overview/panel()
	return GLOB.fortress_overview_panel

/datum/fortress_page/panel/overview/nobles
	id = "nobles"

/datum/fortress_page/panel/overview/burrows
	id = "burrows"

/datum/fortress_page/panel/overview/chronicle
	id = "chronicle"

/datum/fortress_page/panel/labour
	id = "labour"

/datum/fortress_page/panel/labour/panel()
	return GLOB.work_details_panel

/datum/fortress_page/panel/squads
	id = "squads"

/datum/fortress_page/panel/squads/panel()
	return GLOB.squads_panel

/datum/fortress_page/panel/justice
	id = "justice"

/datum/fortress_page/panel/justice/panel()
	return GLOB.justice_panel

// ---- the verb --------------------------------------------------------------------

/mob/living/carbon/human/verb/fortress_window()
	set name = "Fortress"
	set category = "Fortress"
	set desc = "Everything about the fortress in one window: its work, its stocks, its squads and its dwarves."
	open_fortress_window(src)

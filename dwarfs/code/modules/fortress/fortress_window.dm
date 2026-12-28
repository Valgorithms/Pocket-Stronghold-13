// The Fortress window: everything a dwarf can see and do about the fortress, in one window
// with a menu down its left side (tgui/packages/tgui/interfaces/_Fortress).
//
// It is a /datum/hub_window (hub_window.dm). Every page is one /datum/fortress_page: it says
// what the page shows (page_data()) and does what is clicked on it (page_act()). The page types
// sit beside the systems they show: stocks in stockpiles.dm, animals in husbandry.dm, people in
// relationships.dm, and so on. The pages that were windows of their own (overview, work
// details, squads, justice) keep their panel datum, and their page hands the data and the
// clicks on to it.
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
		pages = make_hub_pages(/datum/fortress_page)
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
	parent_type = /datum/hub_window
	page = "overview"

/datum/fortress_window/pages()
	return fortress_pages()

/datum/fortress_window/ui_state(mob/user)
	return GLOB.conscious_state

/datum/fortress_window/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_Fortress", "Fortress")
		ui.open()
		ui.set_autoupdate(TRUE)

/datum/fortress_window/hub_data(mob/user)
	var/datum/fortress_state/fort = GLOB.fortress
	return ..() + list(
		"name" = embark_site()?.fortress_name,
		"title" = capitalize(fort.title_name()),
		"population" = fort.population(),
		"date" = "[fort.date_text()] - [fort.outdoors_text()]",
		"can_manage" = !!fort.can_manage_stockpiles(user),
		"standing" = fort.standing_words(user),
		"badges" = fort.window_badges(user),
	)

/datum/fortress_window/may_act(mob/user)
	return ishuman(user) && GLOB.fortress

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
	if(length(petitions) && can_answer_petitions(user))
		.["petitions"] = list("count" = length(petitions))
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
	parent_type = /datum/hub_page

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

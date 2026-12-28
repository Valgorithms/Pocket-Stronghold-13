// A window with a menu down its left side and one page at a time beside it: the Fortress window
// (fortress_window.dm) and the Fortress Menu in the lobby (lobby/fortress_menu.dm).
//
// The window keeps what belongs to the one who looks at it. A page is one datum for everybody:
// it says what the page shows and does what is clicked on it. The menu itself, with the names
// and icons of the pages, is in tgui (interfaces/_Fortress and interfaces/_FortressMenu).

/datum/hub_window
	/// The id of the page shown.
	var/page
	/// What a page worked out and keeps for a while, as list(data, world.time it was made). Empty on a new page.
	var/list/kept = list()
	/// The last thing the window said, as list("text", "good"), and when it goes away.
	var/list/note
	var/note_until = 0

/datum/hub_window/Destroy()
	SStgui.close_uis(src)
	return ..()

/// Every page of this kind of window, by id.
/datum/hub_window/proc/pages()
	RETURN_TYPE(/list)
	return list()

/// Whether user may see a page at all.
/datum/hub_window/proc/may_see(mob/user, page_id)
	return !!pages()[page_id]

/// Says at the top of the page what came of what user did. quiet when the chat says it already.
/datum/hub_window/proc/tell(mob/user, text, good = TRUE, quiet = FALSE)
	note = list("text" = text, "good" = good)
	note_until = world.time + 8 SECONDS
	if(!quiet)
		to_chat(user, good ? span_notice(html_encode(text)) : span_warning(html_encode(text)))

/datum/hub_window/proc/shown_page()
	RETURN_TYPE(/datum/hub_page)
	return pages()[page]

/datum/hub_window/proc/show_page(mob/user, page_id)
	if(!istext(page_id) || !may_see(user, page_id))
		return FALSE
	if(page_id != page)
		page = page_id
		kept = list()
		update_static_data(user)
	return TRUE

/// What was kept under key less than for_time ago, or null.
/datum/hub_window/proc/kept_data(key, for_time)
	var/list/entry = kept[key]
	return entry && world.time < entry[2] + for_time ? entry[1] : null

/datum/hub_window/proc/keep_data(key, data)
	kept[key] = list(data, world.time)
	return data

/// What the menu beside the page shows.
/datum/hub_window/proc/hub_data(mob/user)
	return list(
		"page" = page,
		"note" = note && world.time < note_until ? note : null,
	)

/datum/hub_window/ui_static_data(mob/user)
	return shown_page().page_static_data(src, user) || list()

/datum/hub_window/ui_data(mob/user)
	var/list/data = shown_page().page_data(src, user) || list()
	data["hub"] = hub_data(user)
	return data

/// Whether user may click anything in this window.
/datum/hub_window/proc/may_act(mob/user)
	return !!user

/datum/hub_window/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	var/mob/user = usr
	if(!may_act(user))
		return FALSE
	switch(action)
		if("hub_page")
			note = null
			return show_page(user, params["page"])
		if("open_wiki")
			fortress_open_wiki(user, params["page"])
			return TRUE
	. = shown_page().page_act(src, user, action, params, ui, state)
	if(.)
		kept = list()

/datum/hub_page
	/// Its id in the window's menu. None: a base type.
	var/id

/// What the page shows. It is asked for about once a second while the window is open.
/datum/hub_page/proc/page_data(datum/hub_window/window, mob/user)
	return list()

/// What the page shows that does not change while it is open, or null.
/datum/hub_page/proc/page_static_data(datum/hub_window/window, mob/user)
	return null

/// Does what user clicked. Everything in params comes from the client. Returns TRUE when something changed.
/datum/hub_page/proc/page_act(datum/hub_window/window, mob/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	return FALSE

/// One of each page under base, by id.
/proc/make_hub_pages(base)
	RETURN_TYPE(/list)
	. = list()
	for(var/path in subtypesof(base))
		var/datum/hub_page/page = new path
		if(page.id)
			.[page.id] = page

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

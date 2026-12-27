// The window with what somebody wrote down, and what they were told to remember. The notes are in
// their mind, one after the other in /datum/mind/var/memory, and go along to a new body.

/datum/mind/var/datum/notes_window/notes_window

/// The notes one by one, as plain text.
/datum/mind/proc/notes()
	RETURN_TYPE(/list)
	. = list()
	for(var/note in splittext("[memory]", "<BR>"))
		note = plain_note(note)
		if(note)
			. += note

/// What somebody is after, one line each.
/datum/mind/proc/note_aims()
	RETURN_TYPE(/list)
	. = list()
	var/list/aims = list()
	for(var/datum/antagonist/role as anything in antag_datums)
		aims |= role.objectives
	for(var/datum/objective/aim as anything in aims)
		. += plain_note(aim.explanation_text)

/// Without tags and codes, as the window shows it.
/proc/plain_note(text)
	var/static/regex/tags = regex(@"<[^>]*>", "g")
	return trim(html_decode(tags.Replace("[text]", "")))

/// Crosses out one note. text is what the window showed there, in case the notes have changed since.
/datum/mind/proc/forget_note(number, text)
	var/list/kept = list()
	var/found = FALSE
	var/i = 0
	for(var/note in splittext("[memory]", "<BR>"))
		var/plain = plain_note(note)
		if(!plain)
			continue
		if(++i == number && plain == text)
			found = TRUE
		else
			kept += "[note]<BR>"
	if(found)
		memory = kept.Join()
	return found

/datum/notes_window
	var/datum/mind/mind

/datum/notes_window/New(datum/mind/mind)
	src.mind = mind

/datum/notes_window/Destroy()
	SStgui.close_uis(src)
	mind = null
	return ..()

/datum/notes_window/ui_state(mob/user)
	return GLOB.always_state

/datum/notes_window/ui_status(mob/user, datum/ui_state/state)
	return user && user.mind == mind ? UI_INTERACTIVE : UI_CLOSE

/datum/notes_window/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_Notes", "Notes")
		ui.open()

/datum/notes_window/ui_data(mob/user)
	return list(
		"notes" = mind.notes(),
		"aims" = mind.note_aims(),
		"most" = MAX_MESSAGE_LEN,
	)

/datum/notes_window/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	switch(action)
		if("add")
			return usr.write_note(params["text"])
		if("forget")
			return isnum(params["number"]) && mind.forget_note(params["number"], params["text"])

/// Adds a note. FALSE when there is nothing to write down, or no time to.
/mob/proc/write_note(text)
	if(!mind || !istext(text) || world.time < memory_throttle_time)
		return FALSE
	text = html_encode(trim(copytext_char(text, 1, MAX_MESSAGE_LEN)))
	if(!text)
		return FALSE
	memory_throttle_time = world.time + 1 SECONDS
	mind.store_memory(text)
	return TRUE

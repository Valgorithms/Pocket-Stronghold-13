// A window that asks for one of a few things, each with a picture or an icon, its name and a line about it.
// It takes the place of tgui_input_list() where players pick something in the world.

/// One answer for pick_one(). answer is what pick_one() returns when somebody picks it, and picture comes from
/// thing_picture(). Without a picture, icon names a Font Awesome icon.
/proc/pick_line(answer, name, text, picture, icon)
	return list("answer" = answer, "name" = "[name]", "text" = text, "picture" = picture, "icon" = icon)

/// Asks user which of the lines (pick_line()) they want, and waits. Returns the picked line's answer, or null.
/// Check again after it whatever may have changed meanwhile.
/proc/pick_one(mob/user, title, question, list/lines)
	if(!istype(user) || !length(lines) || (!user.client && !ps13_discord_watch_for_mob(user)))
		return null
	// One question at a time: a new one closes the one before.
	for(var/datum/tgui/open as anything in user.tgui_open_uis)
		if(istype(open.src_object, /datum/pick_window))
			open.close()
	var/datum/pick_window/window = new(title, question, lines)
	window.ui_interact(user)
	while(!window.done)
		stoplag(1)
	. = window.answer
	qdel(window)

/datum/pick_window
	var/title
	var/question
	/// See pick_line().
	var/list/lines
	/// The answer picked.
	var/answer
	/// TRUE once somebody picked one or closed the window.
	var/done = FALSE

/datum/pick_window/New(title, question, list/lines)
	src.title = title
	src.question = question
	src.lines = lines

/datum/pick_window/Destroy()
	done = TRUE
	SStgui.close_uis(src)
	lines = null
	answer = null
	return ..()

/datum/pick_window/ui_state(mob/user)
	return GLOB.conscious_state

/datum/pick_window/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(ui)
		return
	ui = new(user, src, "_Pick", title)
	if(!ui.open())
		done = TRUE

/datum/pick_window/ui_close(mob/user)
	done = TRUE

/datum/pick_window/ui_static_data(mob/user)
	// What each line stands for stays here. The window only knows its number.
	var/list/shown = list()
	for(var/list/line as anything in lines)
		shown += list(list("name" = line["name"], "text" = line["text"], "picture" = line["picture"], "icon" = line["icon"]))
	return list("question" = question, "lines" = shown)

/datum/pick_window/ui_act(action, list/params)
	. = ..()
	if(. || done || action != "pick")
		return
	var/number = text2num("[params["number"]]")
	if(!isnum(number) || number != round(number) || number < 1 || number > length(lines))
		return FALSE
	answer = lines[number]["answer"]
	done = TRUE
	SStgui.close_uis(src)
	return TRUE

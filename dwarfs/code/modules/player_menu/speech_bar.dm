// The speech bar: a small bar over the game to talk in, in the look of the other windows, instead of
// a box of the player's computer. Its page is tgui/packages/tgui-say, its window "tgui_say" in
// interface/skin.dmf. A key opens it on the player's side, without asking the server
// (speech_command()), and what is written goes through the same verbs as the chat's own line.
//
// Without it (an old client, the setting off, the page not loaded yet) the same keys ask with a plain box.

/// As wide as the page draws it (constants.ts).
#define SPEECH_BAR_WIDTH 440

/client/var/datum/speech_bar/speech_bar

/datum/speech_bar
	var/client/client
	var/datum/tgui_window/window
	/// The player is writing something that people near will hear or see.
	var/speaking = FALSE
	/// Where the game's window was when the bar was last put into place.
	var/placed_for

/datum/speech_bar/New(client/client)
	src.client = client
	window = new(client, "tgui_say")
	window.subscribe(src, PROC_REF(on_message))

/datum/speech_bar/Destroy()
	window.unsubscribe(src)
	window = null
	client = null
	return ..()

/datum/speech_bar/proc/initialize()
	set waitfor = FALSE
	// Its window is made after the client's own.
	sleep(3 SECONDS)
	if(!client || client.byond_version < 516)
		return
	// Loading a page shows its window, so it is out of sight until the page says that it is ready.
	winset(client, "tgui_say", "size=1x1")
	window.initialize(
		strict_mode = TRUE,
		fancy = TRUE,
		inline_js = file("tgui/public/tgui-say.bundle.js"),
		inline_css = file("tgui/public/tgui-say.bundle.css"),
	)

/// Whether keys open it.
/datum/speech_bar/proc/usable()
	return client && window.is_ready() && !(client.prefs?.w_toggles & SCREEN_PLAIN_SPEECH)

/// Opens it from the game's side. FALSE when there is none.
/datum/speech_bar/proc/open(channel)
	if(!usable())
		return FALSE
	window.send_message("open", list("channel" = channel))
	return TRUE

/datum/speech_bar/proc/on_message(type, list/payload)
	switch(type)
		if("ready")
			winset(client, "tgui_say", "is-visible=false")
			window.send_message("props", list("maxLength" = MAX_MESSAGE_LEN))
			place()
			client.update_special_keybinds()
		if("open")
			set_speaking(payload?["channel"] in list("Say", "Whisper", "Me"))
			place()
		if("speaking")
			set_speaking(payload?["visible"] ? TRUE : FALSE)
		if("entry")
			write(payload?["channel"], payload?["entry"])
		if("close")
			set_speaking(FALSE)
			place()
		else
			return FALSE
	return TRUE

/// Shows the people near that somebody is about to say something.
/datum/speech_bar/proc/set_speaking(on)
	speaking = on
	if(on)
		client.mob?.create_typing_indicator()
	else
		client.mob?.remove_typing_indicator()

/datum/speech_bar/proc/write(channel, text)
	var/mob/speaker = client?.mob
	if(!speaker || !istext(text) || !length(text))
		return
	switch(channel)
		if("Say")
			speaker.say_verb(text)
		if("Whisper")
			speaker.whisper_verb(text)
		if("Me")
			speaker.me_verb(text)
		if("OOC")
			client.ooc(text)
		if("Admin")
			client.cmd_admin_say(text)

/// Puts it over the lower part of the game view. It stays where the player drags it to, until the
/// game's own window is moved or gets another size.
/datum/speech_bar/proc/place()
	set waitfor = FALSE
	if(!client || !window.is_ready())
		return
	var/found = winget(client, "mainwindow;split;mapwindow", "pos;size")
	if(!client || found == placed_for)
		return
	var/list/where = params2list(found)
	var/list/corner = splittext("[where["mainwindow.pos"]]", ",")
	var/list/whole = splittext("[where["split.size"]]", "x")
	var/list/view = splittext("[where["mapwindow.size"]]", "x")
	if(length(corner) != 2 || length(whole) != 2 || length(view) != 2)
		return
	placed_for = found
	var/x = text2num(corner[1]) + (text2num(view[1]) - SPEECH_BAR_WIDTH) / 2
	if(client.prefs?.w_toggles & SCREEN_HORIZ_INV)
		x += text2num(whole[1]) - text2num(view[1])
	var/y = text2num(corner[2]) + text2num(view[2]) * 0.75
	winset(client, "tgui_say", "pos=[max(round(x), 0)],[max(round(y), 0)]")

/// What a key runs to let the player write to a channel: the speech bar, or else the verb with that name.
/client/proc/speech_command(channel, plain)
	if(!speech_bar?.usable())
		return plain
	return "\".output tgui_say.browser:update [TGUI_CREATE_MESSAGE("open", list("channel" = channel))]\""

#undef SPEECH_BAR_WIDTH

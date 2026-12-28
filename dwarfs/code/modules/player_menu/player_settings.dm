// The settings of a player, one datum each, shown with a switch, a list, a number or a colour to
// click on (_kind_ below).
//
// A new setting: a subtype with an id and a name, and its id in the table here. Give it a hint when
// the name alone doesn't tell what changes, and apply() when it takes more than the stored value.

/// Page = heading = the settings under it, in the order the window shows them.
/proc/player_settings_table()
	RETURN_TYPE(/list)
	var/static/list/table = list(
		"screen" = list(
			"Game view" = list("pixel_size", "scaling_method", "widescreen", "view_width", "fit_view", "fps", "shadows", "see_work"),
			"Buttons around the view" = list("hud_style", "names", "intents", "action_buttons"),
			"Windows" = list("chat_left", "chat_top", "no_splitters", "fancy_windows", "windows_inside", "flash"),
			"Rounds" = list("leader", "favourite_map"),
		),
		"talk" = list(
			"Over people's heads" = list("words_over_heads", "emotes_over_heads", "words_over_things", "words_length"),
			"When you write" = list("speech_bar", "capital"),
			"In the chat" = list("ooc", "member"),
		),
		"sound" = list(
			"Music" = list("lobby_music", "instruments", "host_music"),
			"The world" = list("surroundings", "hum", "voices", "voices_volume"),
			"News" = list("announcements", "round_end"),
		),
		"ghost" = list(
			"What you hear as a ghost" = list("ghost_speech", "ghost_whispers", "ghost_emotes", "deaths", "arrivals", "comings"),
			"What you see as a ghost" = list("own_ghost", "other_ghosts", "ghost_buttons", "ghost_examines"),
			"For BYOND members" = list("ghost_shape", "ghost_orbit"),
		),
		"admin" = list(
			"Sounds" = list("help_sound", "prayer_sound"),
			"In the chat" = list("dead_chat", "prayers", "radio", "admin_say"),
			"On duty" = list("announce_login", "deadmin", "deadmin_antag"),
		),
	)
	return table

/// Every setting, by id.
/proc/player_settings()
	RETURN_TYPE(/list)
	var/static/list/datum/player_setting/settings
	if(!settings)
		settings = list()
		for(var/path in subtypesof(/datum/player_setting))
			var/datum/player_setting/setting = new path
			if(setting.id)
				settings[setting.id] = setting
	return settings

/datum/player_menu_page/settings/page_data(datum/player_menu/window, mob/user)
	var/datum/preferences/prefs = window.prefs
	var/list/settings = player_settings()
	var/list/group_data = list()
	var/list/groups = player_settings_table()[id]
	for(var/group in groups)
		var/list/setting_data = list()
		for(var/setting_id in groups[group])
			var/datum/player_setting/setting = settings[setting_id]
			if(setting.offered(prefs))
				setting_data += list(setting.describe(prefs))
		if(length(setting_data))
			group_data += list(list("name" = group, "settings" = setting_data))
	return list("groups" = group_data)

/datum/player_menu_page/settings/page_act(datum/player_menu/window, mob/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	if(action != "set")
		return FALSE
	var/list/groups = player_settings_table()[id]
	for(var/group in groups)
		if(params["setting"] in groups[group])
			var/datum/player_setting/setting = player_settings()[params["setting"]]
			return setting.change(window.prefs, params["value"])
	return FALSE

/datum/player_setting
	/// Its id in the window. None: a base type.
	var/id
	var/name
	/// What it does, for a name that doesn't say it all.
	var/hint
	/// "switch", "choice", "number" or "colour".
	var/kind
	/// The var of /datum/preferences that holds it.
	var/field

/// Whether the player has this setting at all.
/datum/player_setting/proc/offered(datum/preferences/prefs)
	return TRUE

/// Why it can't be changed now, or null.
/datum/player_setting/proc/fixed(datum/preferences/prefs)
	return null

/datum/player_setting/proc/value(datum/preferences/prefs)
	return prefs.vars[field]

/datum/player_setting/proc/store(datum/preferences/prefs, new_value)
	prefs.vars[field] = new_value

/// What came from the client as a value this setting can have, or null.
/datum/player_setting/proc/checked(datum/preferences/prefs, new_value)
	return null

/// Makes the stored value count for a player who is in the game now.
/datum/player_setting/proc/apply(client/player)
	return

/datum/player_setting/proc/change(datum/preferences/prefs, new_value)
	if(!offered(prefs) || fixed(prefs))
		return FALSE
	new_value = checked(prefs, new_value)
	if(isnull(new_value) || new_value == value(prefs))
		return FALSE
	store(prefs, new_value)
	if(prefs.parent?.mob)
		apply(prefs.parent)
	prefs.save_soon()
	return TRUE

/datum/player_setting/proc/describe(datum/preferences/prefs)
	return list(
		"id" = id,
		"name" = name,
		"hint" = hint,
		"kind" = kind,
		"value" = value(prefs),
		"fixed" = fixed(prefs),
	)

/// On or off.
/datum/player_setting/toggle
	kind = "switch"

/datum/player_setting/toggle/value(datum/preferences/prefs)
	return ..() ? TRUE : FALSE

/datum/player_setting/toggle/checked(datum/preferences/prefs, new_value)
	return new_value ? TRUE : FALSE

/// One bit of a var that holds many switches.
/datum/player_setting/toggle/bit
	field = "toggles"
	var/bit
	/// The bit stands for "off".
	var/off_bit = FALSE

/datum/player_setting/toggle/bit/value(datum/preferences/prefs)
	return !!(prefs.vars[field] & bit) != off_bit

/datum/player_setting/toggle/bit/store(datum/preferences/prefs, new_value)
	if(new_value != off_bit)
		prefs.vars[field] |= bit
	else
		prefs.vars[field] &= ~bit

/// One of a few.
/datum/player_setting/choice
	kind = "choice"

/// What there is to choose from, as list(value, name) each.
/datum/player_setting/choice/proc/options(datum/preferences/prefs)
	return list()

/datum/player_setting/choice/checked(datum/preferences/prefs, new_value)
	for(var/list/option in options(prefs))
		if("[option[1]]" == "[new_value]")
			return option[1]
	return null

/datum/player_setting/choice/describe(datum/preferences/prefs)
	. = ..()
	var/list/option_data = list()
	for(var/list/option in options(prefs))
		option_data += list(list("value" = "[option[1]]", "name" = option[2]))
	.["options"] = option_data
	.["value"] = "[.["value"]]"

/datum/player_setting/number
	kind = "number"
	var/lowest
	var/highest
	/// What is counted, such as "tiles".
	var/unit

/datum/player_setting/number/checked(datum/preferences/prefs, new_value)
	return isnum(new_value) ? clamp(round(new_value), lowest, highest) : null

/datum/player_setting/number/describe(datum/preferences/prefs)
	return ..() + list("lowest" = lowest, "highest" = highest, "unit" = unit)

/datum/player_setting/choice/pixel_size
	id = "pixel_size"
	name = "Size of the picture"
	hint = "A whole size keeps every pixel sharp."
	field = "pixel_size"

/datum/player_setting/choice/pixel_size/options(datum/preferences/prefs)
	return list(
		list(PIXEL_SCALING_AUTO, "Fill the view"),
		list(PIXEL_SCALING_1X, "1x"),
		list(PIXEL_SCALING_1_2X, "1.5x"),
		list(PIXEL_SCALING_2X, "2x"),
		list(PIXEL_SCALING_3X, "3x"),
	)

/datum/player_setting/choice/pixel_size/apply(client/player)
	player.view_size.apply()

/datum/player_setting/choice/scaling_method
	id = "scaling_method"
	name = "Edges when it fills the view"
	field = "scaling_method"

/datum/player_setting/choice/scaling_method/options(datum/preferences/prefs)
	return list(
		list(SCALING_METHOD_DISTORT, "Hard"),
		list(SCALING_METHOD_NORMAL, "Even"),
		list(SCALING_METHOD_BLUR, "Soft"),
	)

/datum/player_setting/choice/scaling_method/apply(client/player)
	player.view_size.setZoomMode()

/datum/player_setting/toggle/widescreen
	id = "widescreen"
	name = "Wide view"
	field = "widescreenpref"

/datum/player_setting/toggle/widescreen/offered(datum/preferences/prefs)
	return CONFIG_GET(string/default_view) != CONFIG_GET(string/default_view_square)

/datum/player_setting/toggle/widescreen/apply(client/player)
	if(player.prefs.widescreenpref)
		player.view_size.setDefault("[player.prefs.widescreenwidth]x15")
	else
		player.view_size.setDefault(getScreenSize(FALSE))

/datum/player_setting/number/view_width
	id = "view_width"
	name = "Width of the wide view"
	field = "widescreenwidth"
	lowest = 15
	highest = 31
	unit = "tiles"

/datum/player_setting/number/view_width/offered(datum/preferences/prefs)
	return prefs.widescreenpref && CONFIG_GET(string/default_view) != CONFIG_GET(string/default_view_square)

/datum/player_setting/number/view_width/apply(client/player)
	player.view_size.setDefault("[player.prefs.widescreenwidth]x15")

/datum/player_setting/toggle/fit_view
	id = "fit_view"
	name = "Fit the view to the window"
	hint = "Moves the line between the game and the chat, so that no black bars are left."
	field = "auto_fit_viewport"

/datum/player_setting/toggle/fit_view/apply(client/player)
	if(player.prefs.auto_fit_viewport)
		player.fit_viewport()

/datum/player_setting/choice/fps
	id = "fps"
	name = "Pictures a second"
	hint = "More looks smoother and asks more of your computer."
	field = "clientfps"

/datum/player_setting/choice/fps/options(datum/preferences/prefs)
	. = list(
		list(-1, "Recommended ([RECOMMENDED_FPS])"),
		list(0, "As the server ([world.fps])"),
	)
	var/list/rates = list(60, 100, 144)
	if(prefs.clientfps > 0)
		rates |= prefs.clientfps
	for(var/rate in sort_list(rates, GLOBAL_PROC_REF(cmp_numeric_asc)))
		. += list(list(rate, "[rate]"))

/datum/player_setting/choice/fps/apply(client/player)
	player.fps = player.prefs.clientfps < 0 ? RECOMMENDED_FPS : player.prefs.clientfps

/datum/player_setting/toggle/shadows
	id = "shadows"
	name = "Shadows under things"
	field = "ambientocclusion"

/datum/player_setting/toggle/shadows/apply(client/player)
	var/atom/movable/screen/plane_master/game_world/plane_master = locate() in player.screen
	plane_master?.backdrop(player.mob)

/datum/player_setting/toggle/see_work
	id = "see_work"
	name = "Show what others are busy with"
	hint = "A small sign over somebody whose work takes a while."
	field = "see_doafters"

/datum/player_setting/choice/hud_style
	id = "hud_style"
	name = "Look of the buttons"
	field = "UI_style"

/datum/player_setting/choice/hud_style/options(datum/preferences/prefs)
	. = list()
	for(var/style in GLOB.available_ui_styles)
		. += list(list(style, style))

/datum/player_setting/choice/hud_style/apply(client/player)
	player.mob?.hud_used?.update_ui_style(ui_style2icon(player.prefs.UI_style))

/datum/player_setting/toggle/bit/intents
	id = "intents"
	name = "Click the intent you want"
	hint = "When off, a click anywhere on the intents goes on to the next one."
	bit = INTENT_STYLE

/datum/player_setting/toggle/action_buttons
	id = "action_buttons"
	name = "Action buttons stay in place"
	hint = "When off, you can drag them about."
	field = "buttons_locked"

/datum/player_setting/choice/names
	id = "names"
	name = "Name of what you point at"

/datum/player_setting/choice/names/options(datum/preferences/prefs)
	return list(
		list("top", "At the top"),
		list("bottom", "At the bottom"),
		list("line", "In the window's lowest line"),
		list("off", "Not shown"),
	)

/datum/player_setting/choice/names/value(datum/preferences/prefs)
	if(prefs.w_toggles & TOOLTIP_USER_RETRO)
		return "line"
	if(!(prefs.w_toggles & TOOLTIP_USER_UP))
		return "off"
	return prefs.w_toggles & TOOLTIP_USER_POS ? "bottom" : "top"

/datum/player_setting/choice/names/store(datum/preferences/prefs, new_value)
	prefs.w_toggles &= ~(TOOLTIP_USER_UP | TOOLTIP_USER_RETRO | TOOLTIP_USER_POS)
	switch(new_value)
		if("top")
			prefs.w_toggles |= TOOLTIP_USER_UP
		if("bottom")
			prefs.w_toggles |= TOOLTIP_USER_UP | TOOLTIP_USER_POS
		if("line")
			prefs.w_toggles |= TOOLTIP_USER_RETRO

/datum/player_setting/choice/names/apply(client/player)
	winset(player, "mainwindow", "statusbar=[player.prefs.w_toggles & TOOLTIP_USER_RETRO ? "true" : "false"]")

/datum/player_setting/toggle/bit/chat_left
	id = "chat_left"
	name = "Chat on the left of the game"
	field = "w_toggles"
	bit = SCREEN_HORIZ_INV

/datum/player_setting/toggle/bit/chat_left/apply(client/player)
	if(player.prefs.w_toggles & SCREEN_HORIZ_INV)
		winset(player, "split", "left=infowindow;right=mapwindow")
	else
		winset(player, "split", "left=mapwindow;right=infowindow")

/datum/player_setting/toggle/bit/chat_top
	id = "chat_top"
	name = "Chat above the commands"
	field = "w_toggles"
	bit = SCREEN_VERTI_INV

/datum/player_setting/toggle/bit/chat_top/apply(client/player)
	if(player.prefs.w_toggles & SCREEN_VERTI_INV)
		winset(player, "info", "left=outputwindow;right=statwindow")
	else
		winset(player, "info", "left=statwindow;right=outputwindow")

/datum/player_setting/toggle/bit/no_splitters
	id = "no_splitters"
	name = "Hide the lines between the parts of the window"
	hint = "You can't drag them then."
	field = "w_toggles"
	bit = SCREEN_HIDE_SPLIT

/datum/player_setting/toggle/bit/no_splitters/apply(client/player)
	var/shown = player.prefs.w_toggles & SCREEN_HIDE_SPLIT ? "false" : "true"
	winset(player, "info", "show-splitter=[shown]")
	winset(player, "split", "show-splitter=[shown]")

/datum/player_setting/toggle/bit/speech_bar
	id = "speech_bar"
	name = "Write in a small bar over the game"
	hint = "Tab in it changes between saying, whispering, doing and OOC. When off, a box of your computer's asks what to say."
	field = "w_toggles"
	bit = SCREEN_PLAIN_SPEECH
	off_bit = TRUE

/datum/player_setting/toggle/bit/speech_bar/apply(client/player)
	player.update_special_keybinds()

/datum/player_setting/toggle/fancy_windows
	id = "fancy_windows"
	name = "The game's own window frames"
	hint = "When off, windows have your computer's frames. For the next window you open."
	field = "tgui_fancy"

/datum/player_setting/toggle/windows_inside
	id = "windows_inside"
	name = "Keep windows on the screen"
	hint = "They can't be dragged over its edge. For the next window you open."
	field = "tgui_lock"

/datum/player_setting/toggle/flash
	id = "flash"
	name = "Light up in the taskbar"
	hint = "When something waits for you while you are in another program."
	field = "windowflashing"

/datum/player_setting/choice/favourite_map
	id = "favourite_map"
	name = "Map you like best"
	hint = "Counts when the next map is chosen."
	field = "preferred_map"

/datum/player_setting/choice/favourite_map/offered(datum/preferences/prefs)
	return CONFIG_GET(flag/maprotation) && CONFIG_GET(flag/preference_map_voting) && !fortress_role()

/datum/player_setting/choice/favourite_map/options(datum/preferences/prefs)
	. = list(list("", "The usual one"))
	for(var/map_name in config.maplist)
		var/datum/map_config/map = config.maplist[map_name]
		if(map.votable)
			. += list(list(map.map_name, map.map_name))

/datum/player_setting/choice/favourite_map/store(datum/preferences/prefs, new_value)
	prefs.preferred_map = new_value || null

/datum/player_setting/toggle/leader
	id = "leader"
	name = "May lead the expedition"
	hint = "You can be chosen as the expedition's leader when a round starts. After 10 hours of play."

/datum/player_setting/toggle/leader/offered(datum/preferences/prefs)
	return !fortress_role()

/datum/player_setting/toggle/leader/fixed(datum/preferences/prefs)
	if(prefs.parent?.get_exp_living(TRUE) < 10 * 60)
		return "After 10 hours of play"
	if(is_banned_from(prefs.parent?.ckey, ROLE_EXPEDITION_LEADER))
		return "You are banned from this"
	return null

/datum/player_setting/toggle/leader/value(datum/preferences/prefs)
	return (ROLE_EXPEDITION_LEADER in prefs.be_special) ? TRUE : FALSE

/datum/player_setting/toggle/leader/store(datum/preferences/prefs, new_value)
	prefs.be_special -= ROLE_EXPEDITION_LEADER
	if(new_value)
		prefs.be_special += ROLE_EXPEDITION_LEADER

/datum/player_setting/toggle/words_over_heads
	id = "words_over_heads"
	name = "Show what is said over heads"
	field = "chat_on_map"

/datum/player_setting/toggle/words_over_heads/more

/datum/player_setting/toggle/words_over_heads/more/offered(datum/preferences/prefs)
	return prefs.chat_on_map

/datum/player_setting/toggle/words_over_heads/more/emotes
	id = "emotes_over_heads"
	name = "And what people do"
	hint = "Such as a nod or a laugh."
	field = "see_rc_emotes"

/datum/player_setting/toggle/words_over_heads/more/things
	id = "words_over_things"
	name = "And what things say"
	field = "see_chat_non_mob"

/datum/player_setting/number/words_length
	id = "words_length"
	name = "Cut off after"
	field = "max_chat_length"
	lowest = 1
	highest = CHAT_MESSAGE_MAX_LENGTH
	unit = "letters"

/datum/player_setting/number/words_length/offered(datum/preferences/prefs)
	return prefs.chat_on_map

/datum/player_setting/toggle/bit/ooc
	id = "ooc"
	name = "Show the players' own chat (OOC)"
	field = "chat_toggles"
	bit = CHAT_OOC

/datum/player_setting/toggle/capital
	id = "capital"
	name = "Start what you say with a capital letter"
	field = "disabled_autocap"

/datum/player_setting/toggle/capital/value(datum/preferences/prefs)
	return !..()

/datum/player_setting/toggle/capital/store(datum/preferences/prefs, new_value)
	return ..(prefs, !new_value)

/datum/player_setting/toggle/bit/member
	id = "member"
	name = "Show that you are a BYOND member"
	bit = MEMBER_PUBLIC

/datum/player_setting/toggle/bit/member/offered(datum/preferences/prefs)
	return prefs.unlock_content

/datum/player_setting/toggle/bit/lobby_music
	id = "lobby_music"
	name = "Music in the lobby"
	bit = SOUND_LOBBY

/datum/player_setting/toggle/bit/lobby_music/apply(client/player)
	if((player.prefs.toggles & SOUND_LOBBY) && isnewplayer(player.mob))
		player.playtitlemusic()
	else
		player.mob.stop_sound_channel(CHANNEL_LOBBYMUSIC)

/datum/player_setting/toggle/bit/instruments
	id = "instruments"
	name = "Instruments people play"
	bit = SOUND_INSTRUMENTS

/datum/player_setting/toggle/bit/host_music
	id = "host_music"
	name = "Music the admins play"
	bit = SOUND_MIDI

/datum/player_setting/toggle/bit/host_music/apply(client/player)
	if(player.prefs.toggles & SOUND_MIDI)
		return
	player.tgui_panel?.stop_music()
	player.mob.stop_sound_channel(CHANNEL_ADMIN)

/datum/player_setting/toggle/bit/surroundings
	id = "surroundings"
	name = "Sounds of the place you are in"
	bit = SOUND_AMBIENCE

/datum/player_setting/toggle/bit/surroundings/apply(client/player)
	if(!(player.prefs.toggles & SOUND_AMBIENCE))
		player.mob.stop_sound_channel(CHANNEL_AMBIENCE)
	player.update_ambience_pref()

/datum/player_setting/toggle/bit/hum
	id = "hum"
	name = "A quiet hum in the background"
	bit = SOUND_SHIP_AMBIENCE

/datum/player_setting/toggle/bit/hum/apply(client/player)
	if(!(player.prefs.toggles & SOUND_SHIP_AMBIENCE))
		player.mob.stop_sound_channel(CHANNEL_BUZZ)

/datum/player_setting/toggle/voices
	id = "voices"
	name = "Voices when people talk"
	field = "chatter_enabled"

/datum/player_setting/number/voices_volume
	id = "voices_volume"
	name = "How loud the voices are"
	field = "chatter_volume"
	lowest = 1
	highest = 100
	unit = "%"

/datum/player_setting/number/voices_volume/offered(datum/preferences/prefs)
	return prefs.chatter_enabled

/datum/player_setting/toggle/bit/announcements
	id = "announcements"
	name = "A sound with every announcement"
	bit = SOUND_ANNOUNCEMENTS

/datum/player_setting/toggle/bit/round_end
	id = "round_end"
	name = "A sound when a round ends"
	bit = SOUND_ENDOFROUND

/// Ghosts hear everything or only what is near.
/datum/player_setting/choice/ghost_hears
	var/bit

/datum/player_setting/choice/ghost_hears/options(datum/preferences/prefs)
	return list(list("all", "Everywhere"), list("near", "Close by"))

/datum/player_setting/choice/ghost_hears/value(datum/preferences/prefs)
	return prefs.chat_toggles & bit ? "all" : "near"

/datum/player_setting/choice/ghost_hears/store(datum/preferences/prefs, new_value)
	if(new_value == "all")
		prefs.chat_toggles |= bit
	else
		prefs.chat_toggles &= ~bit

/datum/player_setting/choice/ghost_hears/speech
	id = "ghost_speech"
	name = "What people say"
	bit = CHAT_GHOSTEARS

/datum/player_setting/choice/ghost_hears/whispers
	id = "ghost_whispers"
	name = "What people whisper"
	bit = CHAT_GHOSTWHISPER

/datum/player_setting/choice/ghost_hears/emotes
	id = "ghost_emotes"
	name = "What people do"
	bit = CHAT_GHOSTSIGHT

/datum/player_setting/toggle/bit/deaths
	id = "deaths"
	name = "Tell me who dies"
	bit = DISABLE_DEATHRATTLE
	off_bit = TRUE

/datum/player_setting/toggle/bit/arrivals
	id = "arrivals"
	name = "Tell me who arrives"
	bit = DISABLE_ARRIVALRATTLE
	off_bit = TRUE

/datum/player_setting/toggle/bit/comings
	id = "comings"
	name = "Tell me which players come and go"
	field = "chat_toggles"
	bit = CHAT_LOGIN_LOGOUT

/datum/player_setting/toggle/ghost_buttons
	id = "ghost_buttons"
	name = "Buttons for ghosts"
	field = "ghost_hud"

/datum/player_setting/toggle/ghost_buttons/apply(client/player)
	if(isobserver(player.mob))
		player.mob.hud_used?.show_hud()

/datum/player_setting/toggle/ghost_examines
	id = "ghost_examines"
	name = "A click looks at a thing closely"
	field = "inquisitive_ghost"

/datum/player_setting/choice/other_ghosts
	id = "other_ghosts"
	name = "Other ghosts look"
	field = "ghost_others"

/datum/player_setting/choice/other_ghosts/options(datum/preferences/prefs)
	return list(
		list(GHOST_OTHERS_THEIR_SETTING, "As they chose"),
		list(GHOST_OTHERS_DEFAULT_SPRITE, "As themselves, but plain"),
		list(GHOST_OTHERS_SIMPLE, "All white"),
	)

/datum/player_setting/choice/other_ghosts/apply(client/player)
	var/mob/dead/observer/ghost = player.mob
	if(istype(ghost))
		ghost.update_sight()

/datum/player_setting/choice/own_ghost
	id = "own_ghost"
	name = "Your ghost shows"
	field = "ghost_accs"

/datum/player_setting/choice/own_ghost/options(datum/preferences/prefs)
	return list(
		list(GHOST_ACCS_FULL, "Your hair and beard"),
		list(GHOST_ACCS_DIR, "Which way it goes"),
		list(GHOST_ACCS_NONE, "A plain ghost"),
	)

/datum/player_setting/choice/own_ghost/apply(client/player)
	var/mob/dead/observer/ghost = player.mob
	if(istype(ghost))
		ghost.ghost_accs = player.prefs.ghost_accs
		ghost.update_icon()

/// Shapes for BYOND members.
/datum/player_setting/choice/ghost_shape
	id = "ghost_shape"
	name = "Shape of your ghost"
	field = "ghost_form"

/datum/player_setting/choice/ghost_shape/offered(datum/preferences/prefs)
	return prefs.unlock_content

/datum/player_setting/choice/ghost_shape/options(datum/preferences/prefs)
	. = list()
	for(var/form in GLOB.ghost_forms)
		. += list(list(form, replacetext(form, "_", " ")))

/datum/player_setting/choice/ghost_shape/apply(client/player)
	var/mob/dead/observer/ghost = player.mob
	if(istype(ghost))
		ghost.update_icon(player.prefs.ghost_form)

/datum/player_setting/choice/ghost_shape/orbit
	id = "ghost_orbit"
	name = "Way your ghost circles somebody"
	field = "ghost_orbit"

/datum/player_setting/choice/ghost_shape/orbit/options(datum/preferences/prefs)
	. = list()
	for(var/orbit in GLOB.ghost_orbits)
		. += list(list(orbit, orbit))

/datum/player_setting/choice/ghost_shape/orbit/apply(client/player)
	var/mob/dead/observer/ghost = player.mob
	if(istype(ghost))
		ghost.ghost_orbit = player.prefs.ghost_orbit

/datum/player_setting/toggle/bit/admin

/datum/player_setting/toggle/bit/admin/offered(datum/preferences/prefs)
	return !!prefs.parent?.holder

/datum/player_setting/toggle/bit/admin/help_sound
	id = "help_sound"
	name = "When a player asks for help"
	bit = SOUND_ADMINHELP

/datum/player_setting/toggle/bit/admin/prayer_sound
	id = "prayer_sound"
	name = "When somebody prays"
	bit = SOUND_PRAYERS

/datum/player_setting/toggle/bit/admin/chat
	field = "chat_toggles"

/datum/player_setting/toggle/bit/admin/chat/dead
	id = "dead_chat"
	name = "What the dead say"
	bit = CHAT_DEAD

/datum/player_setting/toggle/bit/admin/chat/prayers
	id = "prayers"
	name = "Prayers"
	bit = CHAT_PRAYER

/datum/player_setting/toggle/bit/admin/chat/radio
	id = "radio"
	name = "Radio"
	bit = CHAT_RADIO

/datum/player_setting/colour
	kind = "colour"

/datum/player_setting/colour/checked(datum/preferences/prefs, new_value)
	return sanitize_ooccolor(new_value)

/datum/player_setting/colour/admin_say
	id = "admin_say"
	name = "Colour of what you say to admins"
	field = "asaycolor"

/datum/player_setting/colour/admin_say/offered(datum/preferences/prefs)
	return prefs.parent?.holder && CONFIG_GET(flag/allow_admin_asaycolor)

/datum/player_setting/toggle/bit/admin/duty

/datum/player_setting/toggle/bit/admin/duty/announce
	id = "announce_login"
	name = "Tell other admins when you come in"
	bit = ANNOUNCE_LOGIN

/datum/player_setting/toggle/bit/admin/duty/deadmin
	id = "deadmin"
	name = "Play without admin rights"
	hint = "They are put aside when a round starts for you."
	bit = DEADMIN_ALWAYS

/datum/player_setting/toggle/bit/admin/duty/deadmin/fixed(datum/preferences/prefs)
	return CONFIG_GET(flag/auto_deadmin_players) ? "The server does this for everybody" : null

/datum/player_setting/toggle/bit/admin/duty/deadmin_antag
	id = "deadmin_antag"
	name = "Play special roles without admin rights"
	bit = DEADMIN_ANTAGONIST

/datum/player_setting/toggle/bit/admin/duty/deadmin_antag/fixed(datum/preferences/prefs)
	return CONFIG_GET(flag/auto_deadmin_antagonists) ? "The server does this for everybody" : null

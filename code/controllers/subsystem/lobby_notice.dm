/// Writes the notice board of the lobby screen (code/_onclick/hud/new_player.dm): where the
/// players are, when it starts, who is ready and which trades they come with. In Fortress
/// Mode's lobby it says how many fortresses are open instead.
SUBSYSTEM_DEF(lobby_notice)
	name = "Lobby Notice"
	wait = 2 SECONDS
	flags = SS_BACKGROUND | SS_NO_INIT
	runlevels = RUNLEVEL_LOBBY | RUNLEVEL_SETUP | RUNLEVELS_DEFAULT

	/// What the boards say now.
	var/written = ""
	/// This many lines of trades fit under the rest.
	var/trades_shown = 8

/datum/controller/subsystem/lobby_notice/fire(resumed)
	if(!length(GLOB.new_player_list))
		return
	var/text = compose()
	if(text == written)
		return
	written = text
	for(var/mob/dead/new_player/player as anything in GLOB.new_player_list)
		show_to(player.hud_used)

/// Puts the news on one player's board. A player at the interview has no board.
/datum/controller/subsystem/lobby_notice/proc/show_to(datum/hud/new_player/hud)
	if(!istype(hud) || !hud.notice)
		return
	if(!written)
		written = compose()
	hud.notice.maptext = written

/datum/controller/subsystem/lobby_notice/proc/compose()
	var/list/lines = fortress_lobby() ? lobby_lines() : round_lines()
	// Without the break before the first line the client cuts its top off.
	return "<div valign='top' style='font-family: lilgard; font-size: 12pt; line-height: 2; color: #e2d6c0'><br>[lines.Join("<br>")]</div>"

/datum/controller/subsystem/lobby_notice/proc/heading(text)
	return "<span style='color: #e6bc68'>[html_encode(trim(text))]</span>"

/datum/controller/subsystem/lobby_notice/proc/lobby_lines()
	var/datum/fortress_world/land = fortress_world()
	return list(
		heading(land ? land.name : "The lobby"),
		"Fortresses: [GLOB.fortress_store.running_count()]",
		"Players: [length(lobby_players())]",
	)

/datum/controller/subsystem/lobby_notice/proc/round_lines()
	. = list(heading(embark_site()?.fortress_name || station_name()))
	if(SSticker.current_state >= GAME_STATE_PLAYING)
		. += GLOB.fortress ? GLOB.fortress.date_text() : "Under way"
		. += "Players: [length(GLOB.clients) + ps13_discord_playing_count()]"
		return
	. += starts_in(SSticker.GetTimeLeft())
	var/ready = 0
	var/list/trades = list()
	for(var/mob/dead/new_player/player as anything in GLOB.new_player_list)
		if(player.ready == PLAYER_READY_TO_PLAY)
			ready++
		var/trade = trade_name(player.client?.prefs?.loadout)
		if(trade)
			trades[trade]++
	. += "Ready: [ready] of [length(GLOB.new_player_list)]"
	if(!length(trades))
		return
	. += ""
	sortTim(trades, GLOBAL_PROC_REF(cmp_numeric_dsc), TRUE)
	var/shown = length(trades) > trades_shown ? trades_shown - 1 : trades_shown
	for(var/i in 1 to min(length(trades), shown))
		var/trade = trades[i]
		var/count = trades[trade]
		. += "[count] [count == 1 ? trade : replacetext("[trade]s", "dwarfs", "dwarves")]"
	if(length(trades) > shown)
		. += "and [length(trades) - shown] more"

/// How long until the round starts, in steps, so that the board doesn't change all the time.
/datum/controller/subsystem/lobby_notice/proc/starts_in(time_left)
	if(isnull(time_left))
		return "Starts soon"
	if(time_left < 0)
		return "Start is on hold"
	var/seconds = CEILING(time_left / 10, 5)
	if(seconds > 90)
		return "In [CEILING(seconds / 60, 1)] minutes"
	return seconds ? "In [seconds] seconds" : "Starts now"

/// What players call the trade of an outfit, or null.
/datum/controller/subsystem/lobby_notice/proc/trade_name(outfit)
	if(!outfit)
		return null
	for(var/list/choices in list(GLOB.crafting_loadout_choices, GLOB.combat_loadout_choices))
		for(var/trade in choices)
			if(choices[trade] == outfit)
				return trade
	return null

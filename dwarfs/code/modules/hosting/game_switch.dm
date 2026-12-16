// The game-mode vote (Val, 2026-12-16). On a host that runs one game at a time (civ13.com),
// players in the Fortress Mode lobby vote to switch the server back to the host's other game
// (Civ13's Team Deathmatch), as the TDM Barracks votes to switch to Fortress Mode.
//
// The host service (Civ13's scripts/shard-group, group setting switch_to) keeps
// data/host_status.json current; its "game_switch" entry names the other game, and whether a
// switch is planned or under way. A passed vote writes data/host_request.json
// {"id", "action": "switch-game", "by"}; the host answers in data/host_reply.json. The host
// switches once nobody is playing in a fortress, or at the deadline it was set up with:
// every running fortress saves as it stops.

#define GAME_SWITCH_STATUS "data/host_status.json"
#define GAME_SWITCH_REQUEST "data/host_request.json"
#define GAME_SWITCH_REPLY "data/host_reply.json"
#define GAME_SWITCH_STALE_MINUTES 5
#define GAME_SWITCH_KEEP "Keep Fortress Mode"

GLOBAL_VAR(game_switch_seen)

/// Reads a JSON file into a list, or null when it is missing or not an object.
/proc/game_switch_read(path)
	if(!fexists(path))
		return null
	var/list/value
	try
		value = json_decode(file2text(path))
	catch
		return null
	return islist(value) ? value : null

/// The host's game switch entry when it is fresh, or null when this host has no other game.
/proc/game_switch_entry()
	if(!fortress_lobby())
		return null
	var/list/host = game_switch_read(GAME_SWITCH_STATUS)
	if(!host || !isnum(host["at_minute"]))
		return null
	if(round(world.realtime / 600) - host["at_minute"] > GAME_SWITCH_STALE_MINUTES)
		return null
	var/list/entry = host["game_switch"]
	return islist(entry) ? entry : null

/// The name players know a hosted game by.
/proc/game_switch_title(game)
	switch(game)
		if("civ13")
			return "Team Deathmatch"
		if("ps13")
			return "Fortress Mode"
	return istext(game) ? game : "the other game"

/// The vote's choices: the other game first, then staying; null when no vote can run.
/proc/game_switch_choices()
	var/list/entry = game_switch_entry()
	if(!entry || entry["planned"])
		return null
	return list(game_switch_title(entry["to_game"]), GAME_SWITCH_KEEP)

/// Why a game-mode vote cannot start now, or null when one can.
/proc/game_switch_block()
	if(!fortress_lobby())
		return "Only the Fortress lobby can switch the server's game."
	var/list/entry = game_switch_entry()
	if(!entry)
		return "This server has no other game to switch to."
	if(entry["planned"])
		return "The server is already switching to [game_switch_title(entry["to_game"])]."
	if(SSvote.mode)
		return "Another vote is running. Wait for it to end."
	return null

/// Writes a request for the host; returns its id, or null when the file could not be written.
/proc/game_switch_send(action, by)
	var/id = copytext(md5("[world.realtime]-[world.time]-[rand(1, 1000000)]-[action]"), 1, 17)
	// text2file appends, so a request that cannot be removed would be corrupted.
	if(fexists(GAME_SWITCH_REQUEST) && (!fdel(GAME_SWITCH_REQUEST) || fexists(GAME_SWITCH_REQUEST)))
		return null
	if(!text2file(json_encode(list("id" = id, "action" = action, "by" = "[by]")), GAME_SWITCH_REQUEST) || !fexists(GAME_SWITCH_REQUEST))
		return null
	return id

/// The vote's result: asks the host to switch when the other game won.
/proc/game_switch_vote_won(winner)
	if(!istext(winner) || winner == GAME_SWITCH_KEEP || !fortress_lobby())
		return
	var/id = game_switch_send("switch-game", "game mode vote")
	if(!id)
		to_chat(world, span_boldwarning("The server could not pass the vote to its host. Try the vote again shortly."))
		return
	log_game("Fortress lobby: the game mode vote chose [winner].")
	to_chat(world, span_boldnotice("The vote chose [winner]. The server switches once nobody is playing in a fortress; running fortresses are saved first."))
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(game_switch_await), id)

/// Waits for the host's answer and says so when it refused.
/proc/game_switch_await(id)
	var/deadline = world.time + 3 MINUTES
	while(world.time < deadline)
		sleep(5 SECONDS)
		var/list/reply = game_switch_read(GAME_SWITCH_REPLY)
		if(!reply || reply["id"] != id)
			continue
		if(!reply["ok"])
			to_chat(world, span_warning("The host did not switch games: [html_encode(copytext("[reply["result"]]", 1, 201))]"))
		return
	// Never run late, but leave a newer request (another vote's) alone.
	var/list/pending = game_switch_read(GAME_SWITCH_REQUEST)
	if(pending && pending["id"] == id)
		fdel(GAME_SWITCH_REQUEST)
	to_chat(world, span_warning("The host did not answer the game mode vote, so the server keeps Fortress Mode."))

/// Announces a planned or starting switch once each (SSgame_switch).
/proc/game_switch_check()
	var/list/entry = game_switch_entry()
	var/state = !entry ? null : (entry["started"] ? "started" : (entry["planned"] ? "planned" : null))
	if(state == GLOB.game_switch_seen)
		return
	GLOB.game_switch_seen = state
	var/title = entry ? game_switch_title(entry["to_game"]) : null
	if(state == "planned")
		var/minutes = isnum(entry["seconds_left"]) ? round((entry["seconds_left"] + 59) / 60) : null
		to_chat(world, span_boldnotice("This server is switching to [title] once nobody is playing in a fortress[minutes ? ", at most [minutes] minute\s from now" : ""]. Running fortresses are saved first."))
	else if(state == "started")
		var/address = istext(entry["address"]) ? entry["address"] : null
		to_chat(world, span_boldnotice("The server is switching to [title] now. This lobby closes shortly[address ? "; reconnect at <a href='[address]'>[html_encode(address)]</a>" : ""]."))

SUBSYSTEM_DEF(game_switch)
	name = "Game Switch"
	wait = 10 SECONDS
	flags = SS_NO_INIT | SS_BACKGROUND
	runlevels = RUNLEVEL_LOBBY | RUNLEVELS_DEFAULT

/datum/controller/subsystem/game_switch/fire(resumed)
	if(!fortress_lobby())
		can_fire = FALSE
		return
	game_switch_check()

/// Lobby verb: starts the vote to switch the server to its other game.
/mob/dead/new_player/verb/vote_game_mode()
	set name = "Vote Game Mode"
	set category = "Fortress"
	if(SSvote.mode == "game mode")
		SSvote.ui_interact(src)
		return
	var/reason = game_switch_block()
	if(reason)
		to_chat(src, span_warning(reason))
		return
	if(SSvote.initiate_vote("game mode", key))
		log_game("Fortress lobby: [ckey] started a game mode vote.")
		SSvote.ui_interact(src)

#undef GAME_SWITCH_STATUS
#undef GAME_SWITCH_REQUEST
#undef GAME_SWITCH_REPLY
#undef GAME_SWITCH_STALE_MINUTES
#undef GAME_SWITCH_KEEP

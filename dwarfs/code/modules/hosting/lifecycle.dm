// The host service's lifecycle interface (Civ13's scripts/gaia-host speaks it to every
// world it runs, Pocket Stronghold included).
//
// Backed by core/core/modules/host/host_lifecycle.dm (/datum/host_lifecycle) and
// core/core/modules/host/host_countdown.dm (/datum/host_countdown).
//
// PS13 sets default_keyword = "nomads_lifecycle", adds structured /datum/host_action
// subtypes for fortresses and fortress_slot (Fortress Mode lobby), and keeps the
// lobby-triggered slot stop/update flows (lobby_stop, lobby_update).

#define LIFECYCLE_STOP_MARKER "data/stopped_in_game.json"
#define LIFECYCLE_HOST_STATUS "data/host_status.json"
#define LIFECYCLE_HOST_REQUEST "data/host_request.json"
#define LIFECYCLE_HOST_REPLY "data/host_reply.json"
/// The host action that saves, updates and restarts this world.
#define LIFECYCLE_UPDATE_ACTION "update-handover"
/// A host status older than this many minutes is a host that is not serving this world.
#define LIFECYCLE_HOST_STALE_MINUTES 5
/// How long the host gets to answer an update request (it looks about every 30 seconds).
#define LIFECYCLE_UPDATE_ANSWER_WAIT (3 MINUTES)
/// How long lobby_stop waits for a save already under way before it saves again.
#define LIFECYCLE_SAVE_WAIT (2 MINUTES)

GLOBAL_DATUM_INIT(host_lifecycle, /datum/host_lifecycle/ps13, host_lifecycle())

/datum/host_countdown/ps13/say(kind, seconds, first = FALSE)
	if(first)
		to_chat(world, span_boldannounce("Attention - [headline(kind)] in [time_text(seconds)]. [detail(kind)]"))
		ps13_notify_fortress_members("restart", "[headline(kind)] in [time_text(seconds)].")
	else
		to_chat(world, span_boldannounce("Attention - Server [noun(kind)] in [time_text(seconds)]."))

/datum/host_countdown/ps13/say_cancelled(kind)
	to_chat(world, span_boldannounce("The planned server [noun(kind)] was called off. Play on."))

/// TRUE when value is size lowercase hex characters.
/proc/lifecycle_hex(value, size)
	return host_lifecycle_hex(value, size)

/datum/host_lifecycle/ps13
	default_keyword = "nomads_lifecycle"
	/// world.time the lobby-triggered stop happens at, or null.
	var/shutdown_at
	/// The lobby's last stop request: null, "stopping" while it is under way, or
	/// "called_off" when this world keeps running after all.
	var/stop_state
	/// Why that stop was called off, in words for the lobby's admins.
	var/stop_result
	/// The lobby's update request to the host: null, "pending" until the host answers,
	/// "accepted" while the host works on it, "refused" or "failed".
	var/update_state
	/// The host's answer to it, or why it failed.
	var/update_result
	/// When the host answered (its clock, unix seconds).
	var/update_answered

/datum/host_lifecycle/ps13/status_extra(list/state)
	state["game"] = "ps13"
	state["map"] = SSmapping.config?.map_name
	state["gamestate"] = SSticker.current_state // the host updates a round server between two rounds
	state["maxx"] = world.maxx
	state["maxy"] = world.maxy
	state["maxz"] = world.maxz
	state["generation"] = save_generation()
	state["persistent"] = CONFIG_GET(flag/persistent_world) ? TRUE : FALSE
	// Civ13's host reads persistence_mode 0 as a world with nothing to save: stopping
	// it ends it, while a saving world (1) is asked to save_shutdown.
	state["persistence_mode"] = CONFIG_GET(flag/persistent_world) ? 1 : 0
	state["shutdown_warning"] = TRUE
	state["assets"] = ps13_asset_telemetry()
	var/browser_players = ps13_discord_playing_count()
	// Never count with for(var/client/C) here: the host's own request is a client while it is
	// answered, so an empty world would never read as empty and the host would never pause it.
	state["clients"] = length(GLOB.clients) + browser_players
	state["browser_clients"] = browser_players
	if(isnull(state["shutdown_in"]) && shutdown_at)
		state["shutdown_in"] = max(round((shutdown_at - world.time) / 10), 0)

/datum/host_lifecycle/ps13/world_ready()
	if(last_error)
		return FALSE
	// A Fortress Mode lobby stays in the pregame lobby for good.
	if(fortress_lobby())
		return SSticker.current_state == GAME_STATE_PREGAME
	// A finished round can still be saved and stopped. The world stands still once its last
	// player leaves, so a round that ended then never restarts, and the host must be able to close it.
	return SSticker.current_state >= GAME_STATE_PLAYING

/datum/host_lifecycle/ps13/held_elsewhere()
	return SSworld_save.saving ? TRUE : FALSE

/datum/host_lifecycle/ps13/save_generation()
	var/marker = "data/world_save/current/complete.txt"
	return fexists(marker) ? trim(file2text(marker)) : null

/datum/host_lifecycle/ps13/save_for_stop(op)
	to_chat(world, span_boldannounce("Saving the fortress and shutting down..."))
	if(CONFIG_GET(flag/persistent_world))
		var/written = SSworld_save.save_world("host shutdown")
		if(written < 0 && !SSworld_save.wiped)
			to_chat(world, span_warning("The save failed, so the server keeps running."))
			return FALSE
	return TRUE

/datum/host_lifecycle/ps13/stop_world(op)
	log_world("Host lifecycle: saved and shutting down (operation [op]).")
	shutdown()

/datum/host_lifecycle/ps13/players_info(list/state)
	var/list/players = list()
	for(var/client/C as anything in GLOB.clients)
		players += list(list("ckey" = C.ckey, "name" = C.mob?.real_name))
	ps13_discord_players_info(players)
	state["players"] = players

/datum/host_lifecycle/ps13/handle(list/input, addr, keyword = null)
	var/raw = ..()
	var/list/decoded = null
	try
		decoded = json_decode(raw)
	catch
		decoded = null
	// The host's regular requests keep the bot's status record moving while an empty
	// world sleeps (serverdata.dm).
	if(!islist(decoded) || decoded["error"] != "unauthorized_or_disabled")
		write_serverdata()
	return raw

/datum/host_action/fortresses
	name = "fortresses"
	operation = HOST_OP_NONE
	optional = list("recommended")

/datum/host_action/fortresses/perform(datum/host_lifecycle/L, list/input, list/state)
	if(!fortress_lobby())
		return "not_a_lobby"
	var/datum/fortress_store/store = GLOB.fortress_store
	if("recommended" in input)
		var/recommended = istext(input["recommended"]) && length(input["recommended"]) <= 2 ? text2num(input["recommended"]) : null
		if(!isnum(recommended) || recommended != round(recommended) || recommended < 0)
			return "malformed_request"
		store.recommended = recommended
	var/list/fortresses = store.host_snapshot()
	for(var/key in fortresses)
		state[key] = fortresses[key]

/datum/host_action/fortress_slot
	name = "fortress_slot"
	operation = HOST_OP_NONE
	params = list("id", "state")
	optional = list("port")

/datum/host_action/fortress_slot/perform(datum/host_lifecycle/L, list/input, list/state)
	if(!fortress_lobby())
		return "not_a_lobby"
	var/datum/fortress_store/store = GLOB.fortress_store
	var/port = null
	if("port" in input)
		port = istext(input["port"]) && length(input["port"]) <= 5 ? text2num(input["port"]) : null
		if(!isnum(port) || port != round(port))
			return "malformed_request"
	var/error = store.slot_report(input["id"], input["state"], port)
	if(error)
		return error
	var/list/fortresses = store.host_snapshot()
	for(var/key in fortresses)
		state[key] = fortresses[key]

/// The lobby's admin shut down of this fortress slot: warn the players, save, send
/// them back to the lobby and stop. Returns "ok", "busy" while a save or another
/// stop is under way, or "occupied" when only_empty is set and somebody is here.
/// An adventure's party setting out stops its world the same way, with its own notice
/// and warning time (adventure_state.dm).
/datum/host_lifecycle/ps13/proc/lobby_stop(only_empty = FALSE, notice, warning = FORTRESS_STOP_WARNING, by = "lobby admin")
	if(busy || SSworld_save.saving)
		return "busy"
	if(only_empty && (length(GLOB.clients) + ps13_discord_playing_count()))
		return "occupied"
	busy = TRUE // Reserved before the warning can yield.
	stop_state = "stopping"
	stop_result = null
	run_lobby_stop(only_empty, notice || "An admin is shutting this fortress down in [DisplayTimeText(warning)]. Your dwarf and the fortress are saved first, then you are sent back to the lobby.", warning, by)
	return "ok"

/// TRUE when a stop asked for only while nobody is here has somebody here now.
/datum/host_lifecycle/ps13/proc/lobby_stop_occupied(only_empty)
	return only_empty && (length(GLOB.clients) + ps13_discord_playing_count()) ? TRUE : FALSE

/// Calls the lobby's stop off: the world keeps running, and the lobby reads why (in
/// words for its admins) from update_report. tell is said to the players here.
/datum/host_lifecycle/ps13/proc/lobby_stop_off(why, tell)
	busy = FALSE
	shutdown_at = null
	host_countdown().clear()
	stop_state = "called_off"
	stop_result = why
	GLOB.adventure?.stay()
	log_world("Host lifecycle: the lobby's shut down is off ([why]); the world keeps running.")
	if(tell)
		to_chat(world, span_warning(tell))

/datum/host_lifecycle/ps13/proc/run_lobby_stop(only_empty, notice, warning, by)
	set waitfor = FALSE
	shutdown_at = world.time + warning
	to_chat(world, span_boldannounce(notice))
	sleep(warning)
	// An autosave that began during the warning finishes first.
	var/waited = 0
	while(SSworld_save.saving && waited < LIFECYCLE_SAVE_WAIT)
		sleep(1 SECONDS)
		waited += 1 SECONDS
	// Somebody may have walked in during the warning.
	if(lobby_stop_occupied(only_empty))
		lobby_stop_off("somebody joined it first")
		return
	to_chat(world, span_boldannounce("Saving the world and shutting down..."))
	if(CONFIG_GET(flag/persistent_world))
		var/written = SSworld_save.save_world("[by] shutdown")
		if(written < 0 && !SSworld_save.wiped)
			lobby_stop_off("its save failed", "The save failed, so the fortress keeps running.")
			return
	// Or during the save, which is kept either way.
	if(lobby_stop_occupied(only_empty))
		lobby_stop_off("somebody joined it first", "The fortress was saved and stays awake.")
		return
	// Without the marker the host would read the exit as a crash and start the world
	// again, so the world is not stopped without it.
	if(!write_stop_marker(by))
		lobby_stop_off("it could not leave the host its stop marker ([LIFECYCLE_STOP_MARKER])", "The fortress was saved, but could not be shut down. It keeps running.")
		return
	log_world("Host lifecycle: saved and shutting down for the lobby.")
	var/port = embark_site().lobby_port
	if(port)
		for(var/client/C as anything in GLOB.clients)
			fortress_send_player_async(C, port)
		ps13_discord_transfer_all("[port]", "This fortress is shutting down; returning you to the lobby.")
		sleep(2 SECONDS)
	shutdown()

/// Tells Civ13's host that the exit that follows is a stop, not a crash. Returns
/// whether the marker is there.
/datum/host_lifecycle/ps13/proc/write_stop_marker(stopped_by)
	// text2file appends, so refuse to write if an old marker could not be removed.
	if(fexists(LIFECYCLE_STOP_MARKER) && (!fdel(LIFECYCLE_STOP_MARKER) || fexists(LIFECYCLE_STOP_MARKER)))
		return FALSE
	return !!text2file(json_encode(list("generation" = save_generation(), "by" = "[stopped_by]", "realtime" = world.realtime)), LIFECYCLE_STOP_MARKER) && fexists(LIFECYCLE_STOP_MARKER)

/// The host's status file for this world when it is fresh, or null: no host service
/// is looking after this world right now.
/datum/host_lifecycle/ps13/proc/host_status()
	var/list/host = game_switch_read(LIFECYCLE_HOST_STATUS)
	if(!host || !isnum(host["at_minute"]) || round(world.realtime / 600) - host["at_minute"] > LIFECYCLE_HOST_STALE_MINUTES)
		return null
	return host

/// Brings update_state up to date: an accepted update whose host action has ended
/// while this world still runs did not happen (its build failed, or the world could
/// not save), so it reads as failed with the host's reason.
/datum/host_lifecycle/ps13/proc/update_progress()
	if(update_state != "accepted")
		return update_state
	var/list/host = host_status()
	// Only a status written after the host's answer tells how the action is going.
	if(!host || !isnum(host["at"]) || !isnum(update_answered) || host["at"] < update_answered || host["busy"])
		return update_state
	var/list/last = host["operation"]
	update_state = "failed"
	update_result = islist(last) && last["error"] ? copytext("[last["error"]]", 1, 201) : "the host ended the update without restarting the world"
	log_world("Host lifecycle: the update the lobby asked for failed ([update_result]).")
	to_chat(world, span_warning("The update did not go through, so the fortress keeps running as it is."))
	return update_state

/// The lobby's admin update of this fortress slot: asks the host service to save the
/// world, update it to the latest build and start it again. Returns "ok", "busy"
/// while this world is saving, stopping or already updating, "no_host" when no host
/// service takes that request here, "host_busy" while the host runs another action on
/// this world, or "write_failed".
/datum/host_lifecycle/ps13/proc/lobby_update(by)
	if(busy || SSworld_save.saving || update_state == "pending" || update_progress() == "accepted")
		return "busy"
	var/list/host = host_status()
	if(!host || !islist(host["actions"]) || !(LIFECYCLE_UPDATE_ACTION in host["actions"]))
		return "no_host"
	if(host["busy"])
		return "host_busy"
	var/id = game_switch_send(LIFECYCLE_UPDATE_ACTION, "lobby:[ckey(by)]")
	if(!id)
		return "write_failed"
	update_state = "pending"
	update_result = null
	update_answered = null
	log_world("Host lifecycle: asked the host to save, update and restart for the lobby ([ckey(by) || "unknown"]).")
	await_update(id)
	return "ok"

/// Waits for the host's answer to the update request and tells the players.
/datum/host_lifecycle/ps13/proc/await_update(id)
	set waitfor = FALSE
	var/deadline = world.time + LIFECYCLE_UPDATE_ANSWER_WAIT
	while(world.time < deadline)
		sleep(5 SECONDS)
		var/list/reply = game_switch_read(LIFECYCLE_HOST_REPLY)
		if(!reply || reply["id"] != id)
			continue
		update_result = copytext("[reply["result"]]", 1, 201)
		update_answered = reply["answered"]
		if(reply["ok"])
			update_state = "accepted"
			to_chat(world, span_boldannounce("An admin is updating this fortress. The server builds the update first; then you get a countdown, the fortress is saved and it starts again on the new build."))
		else
			update_state = "refused"
			log_world("Host lifecycle: the host refused the lobby's update ([update_result]).")
		return
	// Never run late, but leave a newer request alone.
	var/list/pending = game_switch_read(LIFECYCLE_HOST_REQUEST)
	if(pending && pending["id"] == id)
		fdel(LIFECYCLE_HOST_REQUEST)
	update_state = "refused"
	update_result = "the host did not answer"
	log_world("Host lifecycle: the host did not answer the lobby's update.")

/// How the lobby's update is going, for the lobby: this boot of the world (a new one
/// means it restarted), the request's state and the host's words about it. "stop" and
/// "stop_result" say the same of the lobby's last stop request (stop_state above).
/datum/host_lifecycle/ps13/proc/update_report()
	return list("boot" = md5("update-[boot_session()]"), "state" = update_progress(), "result" = update_result, "stop" = stop_state, "stop_result" = stop_result)

/datum/world_topic/nomads_lifecycle
	keyword = "nomads_lifecycle"
	log = FALSE

/datum/world_topic/nomads_lifecycle/Run(list/input)
	return host_lifecycle().handle(input, addr)

#undef LIFECYCLE_STOP_MARKER
#undef LIFECYCLE_HOST_STATUS
#undef LIFECYCLE_HOST_REQUEST
#undef LIFECYCLE_HOST_REPLY
#undef LIFECYCLE_UPDATE_ACTION
#undef LIFECYCLE_HOST_STALE_MINUTES
#undef LIFECYCLE_UPDATE_ANSWER_WAIT
#undef LIFECYCLE_SAVE_WAIT

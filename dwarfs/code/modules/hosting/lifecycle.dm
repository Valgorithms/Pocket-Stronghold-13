// The host service's lifecycle interface (Civ13's scripts/gaia-host speaks it to every
// world it runs, Pocket Stronghold included).
//
// A Topic call with nomads_lifecycle=1, the token from config/lifecycle-token.txt and an
// action, from 127.0.0.1 only. Disabled while the token (32 hex characters) or
// config/lifecycle-revision.txt (40 hex characters, written by the host at start) is
// missing. Every reply is one JSON object; "ok" says whether the request was taken and
// "error" why not.
//
// Actions:
//   status          this world's state: revision, session, ready, busy, clients, the
//                   world save's generation (its complete.txt), persistence_mode (1 when
//                   it saves) and any error.
//   players         status plus "players": the ckeys and character names online.
//   planned_notice  seconds=N: tell the players the server restarts in N seconds.
//   save_shutdown   session + operation (32 hex, never reused), optional warn=N seconds:
//                   warn the players, save the world (dwarves and fortress included)
//                   and shut down. "operation" in status names the request in progress.
//   fortresses      a Fortress Mode lobby only (FORTRESS_ROLE lobby), optional
//                   recommended=N: status plus the lobby's fortress store: every fortress
//                   (id, name, owner, state, slot, queue_number, waiting players), the queue
//                   of ids first come first served, max_running, running, allow_private.
//                   recommended is the host's limit from free memory, shown to admins.
//   fortress_slot   lobby only, id + state (queued, loading, running, parked), port while
//                   loading or running: what the host did with a fortress. Running sends
//                   the players waiting for it there.
//
// It is a fixed interface for the host on the same machine, not remote admin: it runs
// no commands and takes no paths.
//
// A fortress slot also stops for its lobby when an admin shuts the fortress down from
// the Fortress Roster (lobby_stop below, asked for over the fortress link in
// fortress_admin.dm). That exit leaves data/stopped_in_game.json, the marker Civ13's
// host reads as a stop and not a crash, so its watchdog leaves the world down and the
// host parks the fortress from the save. A stop is called off, and the world keeps
// running, when its save fails, when that marker can't be written, or when it was
// asked for only while nobody is here and somebody has walked in since. The lobby
// reads that from the slot's report (update_report below).
//
// An admin's update from the roster (lobby_update below) goes the other way: the slot
// asks its own host, through data/host_request.json as the game-mode vote does, for
// the host's "update-handover" action. For a Pocket Stronghold world that is: build
// the latest revision beside the running world, warn the players, save and stop,
// install the build and start again from the save. The world only passes the request
// on; the host decides, and answers in data/host_reply.json.

#define LIFECYCLE_TOKEN_FILE "config/lifecycle-token.txt"
#define LIFECYCLE_REVISION_FILE "config/lifecycle-revision.txt"
#define LIFECYCLE_MAX_OPERATIONS 64
#define LIFECYCLE_MAX_WARNING 3600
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

GLOBAL_DATUM_INIT(host_lifecycle, /datum/host_lifecycle, new)

/datum/host_countdown/ps13/say(kind, seconds, first = FALSE)
	if(first)
		to_chat(world, span_boldannounce("Attention - [headline(kind)] in [time_text(seconds)]. [detail(kind)]"))
		ps13_notify_fortress_members("restart", "[headline(kind)] in [time_text(seconds)].")
	else
		to_chat(world, span_boldannounce("Attention - Server [noun(kind)] in [time_text(seconds)]."))

/datum/host_countdown/ps13/say_cancelled(kind)
	to_chat(world, span_boldannounce("The planned server [noun(kind)] was called off. Play on."))

/datum/host_lifecycle
	/// Names this boot of the world, so a request meant for an earlier boot is refused.
	var/session
	/// The save_shutdown request in progress.
	var/operation
	var/list/used_operations = list()
	var/busy = FALSE
	var/last_error
	/// world.time the announced restart happens at, or null.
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

/// TRUE when value is size lowercase hex characters.
/proc/lifecycle_hex(value, size)
	if(!istext(value) || length(value) != size)
		return FALSE
	for(var/i in 1 to size)
		if(!findtext("0123456789abcdef", copytext(value, i, i + 1)))
			return FALSE
	return TRUE

/datum/host_lifecycle/proc/read_token()
	return fexists(LIFECYCLE_TOKEN_FILE) ? trim(file2text(LIFECYCLE_TOKEN_FILE)) : null

/datum/host_lifecycle/proc/read_revision()
	return fexists(LIFECYCLE_REVISION_FILE) ? trim(file2text(LIFECYCLE_REVISION_FILE)) : null

/datum/host_lifecycle/proc/boot_session()
	if(!session)
		session = md5("[world.realtime]-[world.time]-[rand(1, 1000000000)]-[REF(src)]")
	return session

/// The world save's generation: the time its last complete save finished, or null.
/datum/host_lifecycle/proc/generation()
	var/marker = "data/world_save/current/complete.txt"
	return fexists(marker) ? trim(file2text(marker)) : null

/datum/host_lifecycle/proc/snapshot(ok = TRUE, error)
	var/saving = SSworld_save.saving
	// A Fortress Mode lobby stays in the pregame lobby for good.
	var/ready = SSticker.current_state == (fortress_lobby() ? GAME_STATE_PREGAME : GAME_STATE_PLAYING) && !busy && !saving && !last_error
	var/countdown_left = host_countdown().remaining()
	var/shutdown_in = !isnull(countdown_left) ? countdown_left : (shutdown_at ? max(round((shutdown_at - world.time) / 10), 0) : null)
	return list(
		"ok" = ok,
		"game" = "ps13",
		"revision" = read_revision(),
		"session" = boot_session(),
		"map" = SSmapping.config?.map_name,
		"maxx" = world.maxx,
		"maxy" = world.maxy,
		"maxz" = world.maxz,
		"ready" = ready,
		"busy" = (busy || saving) ? TRUE : FALSE,
		"operation" = operation,
		"error" = error || last_error,
		"generation" = generation(),
		"persistent" = CONFIG_GET(flag/persistent_world) ? TRUE : FALSE,
		// Civ13's host reads persistence_mode 0 as a world with nothing to save: stopping
		// it ends it, while a saving world (1) is asked to save_shutdown.
		"persistence_mode" = CONFIG_GET(flag/persistent_world) ? 1 : 0,
		"clients" = length(GLOB.clients),
		"port" = world.port,
		"shutdown_warning" = TRUE,
		"shutdown_in" = shutdown_in)

/// Answers one lifecycle request. addr is the caller's address as BYOND gives it.
/datum/host_lifecycle/proc/handle(list/input, addr)
	var/list/peer = istext(addr) ? splittext(addr, ":") : list("")
	var/token = read_token()
	if(peer[1] != "127.0.0.1" || !lifecycle_hex(token, 32) || input["token"] != token || !lifecycle_hex(read_revision(), 40))
		return json_encode(list("ok" = FALSE, "error" = "unauthorized_or_disabled"))
	// The host's regular requests keep the bot's status record moving while an empty
	// world sleeps (serverdata.dm).
	write_serverdata()
	var/action = input["action"]
	var/list/allowed
	switch(action)
		if("status", "players", "cancel_notice")
			allowed = list("nomads_lifecycle", "token", "action")
		if("planned_notice")
			allowed = list("nomads_lifecycle", "token", "action", "seconds")
		if("save_shutdown")
			allowed = list("nomads_lifecycle", "token", "action", "session", "operation")
			if("warn" in input)
				allowed += "warn"
		if("fortresses")
			allowed = list("nomads_lifecycle", "token", "action")
			if("recommended" in input)
				allowed += "recommended"
		if("fortress_slot")
			allowed = list("nomads_lifecycle", "token", "action", "id", "state")
			if("port" in input)
				allowed += "port"
		else
			return json_encode(snapshot(FALSE, "malformed_request"))
	if(input["nomads_lifecycle"] != "1" || length(input) != length(allowed))
		return json_encode(snapshot(FALSE, "malformed_request"))
	for(var/key in input)
		if(!(key in allowed))
			return json_encode(snapshot(FALSE, "malformed_request"))
	switch(action)
		if("status")
			return json_encode(snapshot())
		if("players")
			var/list/state = snapshot()
			var/list/players = list()
			for(var/client/C as anything in GLOB.clients)
				players += list(list("ckey" = C.ckey, "name" = C.mob?.real_name))
			state["players"] = players
			return json_encode(state)
		if("planned_notice")
			return json_encode(planned_notice(input["seconds"]))
		if("cancel_notice")
			return json_encode(cancel_notice())
		if("fortresses", "fortress_slot")
			return json_encode(fortress_action(input))
	return json_encode(save_shutdown(input))

/// The lobby's fortress store actions.
/datum/host_lifecycle/proc/fortress_action(list/input)
	if(!fortress_lobby())
		return snapshot(FALSE, "not_a_lobby")
	var/datum/fortress_store/store = GLOB.fortress_store
	if(input["action"] == "fortresses")
		if("recommended" in input)
			var/recommended = istext(input["recommended"]) && length(input["recommended"]) <= 2 ? text2num(input["recommended"]) : null
			if(!isnum(recommended) || recommended != round(recommended) || recommended < 0)
				return snapshot(FALSE, "malformed_request")
			store.recommended = recommended
		return snapshot_with_fortresses()
	var/port = null
	if("port" in input)
		port = istext(input["port"]) && length(input["port"]) <= 5 ? text2num(input["port"]) : null
		if(!isnum(port) || port != round(port))
			return snapshot(FALSE, "malformed_request")
	var/error = store.slot_report(input["id"], input["state"], port)
	if(error)
		return snapshot(FALSE, error)
	return snapshot_with_fortresses()

/datum/host_lifecycle/proc/snapshot_with_fortresses()
	var/list/state = snapshot()
	var/list/fortresses = GLOB.fortress_store.host_snapshot()
	for(var/key in fortresses)
		state[key] = fortresses[key]
	return state

/datum/host_lifecycle/proc/whole_seconds(value)
	var/seconds = istext(value) && length(value) <= 4 ? text2num(value) : null
	if(!isnum(seconds) || seconds != round(seconds) || seconds < 0 || seconds > LIFECYCLE_MAX_WARNING)
		return null
	return seconds

/datum/host_lifecycle/proc/planned_notice(value)
	var/seconds = whole_seconds(value)
	var/list/state = snapshot()
	if(!seconds)
		state["notice"] = "refused:seconds"
	else if(busy)
		state["notice"] = "refused:busy"
	else
		shutdown_at = world.time + seconds * 10
		run_planned_notice(seconds)
		state["notice"] = "started"
		state["shutdown_in"] = seconds
	return state

/datum/host_lifecycle/proc/run_planned_notice(seconds)
	set waitfor = FALSE
	host_countdown().countdown("maintenance", seconds, "scheduled by host", warn_players = TRUE, cancellable = TRUE)

/datum/host_lifecycle/proc/cancel_notice(by = null)
	if(!host_countdown().cancel(by))
		return snapshot(FALSE, "refused:nothing_to_cancel")
	shutdown_at = null
	return snapshot()

/datum/host_lifecycle/proc/save_shutdown(list/input)
	if(input["session"] != boot_session() || !lifecycle_hex(input["operation"], 32))
		return snapshot(FALSE, "invalid_session_or_operation")
	if(input["operation"] in used_operations)
		return snapshot(FALSE, "operation_replayed")
	if(length(used_operations) >= LIFECYCLE_MAX_OPERATIONS)
		return snapshot(FALSE, "operation_limit_restart_required")
	var/warn = 0
	if("warn" in input)
		warn = whole_seconds(input["warn"])
		if(isnull(warn))
			return snapshot(FALSE, "malformed_request")
	if(busy || SSworld_save.saving)
		return snapshot(FALSE, "save_or_recovery_unavailable")
	operation = input["operation"]
	used_operations += operation
	busy = TRUE // Reserved before the save can yield.
	last_error = null
	host_countdown().clear()
	run_shutdown(warn)
	return snapshot()

/// Warns, saves and shuts down. Returns at once to the Topic reply.
/datum/host_lifecycle/proc/run_shutdown(warn)
	set waitfor = FALSE
	if(warn)
		shutdown_at = world.time + warn * 10
		to_chat(world, span_boldannounce("The server saves and shuts down in [DisplayTimeText(warn * 10)]. Your dwarf and the fortress are kept."))
		sleep(warn * 10)
	to_chat(world, span_boldannounce("Saving the fortress and shutting down..."))
	if(CONFIG_GET(flag/persistent_world))
		var/written = SSworld_save.save_world("host shutdown")
		if(written < 0 && !SSworld_save.wiped)
			last_error = "save_failed"
			busy = FALSE
			operation = null
			shutdown_at = null
			to_chat(world, span_warning("The save failed, so the server keeps running."))
			return
	log_world("Host lifecycle: saved and shutting down (operation [operation]).")
	shutdown()

/// The lobby's admin shut down of this fortress slot: warn the players, save, send
/// them back to the lobby and stop. Returns "ok", "busy" while a save or another
/// stop is under way, or "occupied" when only_empty is set and somebody is here.
/// An adventure's party setting out stops its world the same way, with its own notice
/// and warning time (adventure_state.dm).
/datum/host_lifecycle/proc/lobby_stop(only_empty = FALSE, notice, warning = FORTRESS_STOP_WARNING, by = "lobby admin")
	if(busy || SSworld_save.saving)
		return "busy"
	if(only_empty && length(GLOB.clients))
		return "occupied"
	busy = TRUE // Reserved before the warning can yield.
	stop_state = "stopping"
	stop_result = null
	run_lobby_stop(only_empty, notice || "An admin is shutting this fortress down in [DisplayTimeText(warning)]. Your dwarf and the fortress are saved first, then you are sent back to the lobby.", warning, by)
	return "ok"

/// TRUE when a stop asked for only while nobody is here has somebody here now.
/datum/host_lifecycle/proc/lobby_stop_occupied(only_empty)
	return only_empty && length(GLOB.clients) ? TRUE : FALSE

/// Calls the lobby's stop off: the world keeps running, and the lobby reads why (in
/// words for its admins) from update_report. tell is said to the players here.
/datum/host_lifecycle/proc/lobby_stop_off(why, tell)
	busy = FALSE
	shutdown_at = null
	host_countdown().clear()
	stop_state = "called_off"
	stop_result = why
	GLOB.adventure?.stay()
	log_world("Host lifecycle: the lobby's shut down is off ([why]); the world keeps running.")
	if(tell)
		to_chat(world, span_warning(tell))

/datum/host_lifecycle/proc/run_lobby_stop(only_empty, notice, warning, by)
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
		var/lobby = fortress_server_link(port)
		for(var/client/C as anything in GLOB.clients)
			C << link(lobby)
		sleep(2 SECONDS)
	shutdown()

/// Tells Civ13's host that the exit that follows is a stop, not a crash. Returns
/// whether the marker is there.
/datum/host_lifecycle/proc/write_stop_marker(stopped_by)
	// text2file appends, so refuse to write if an old marker could not be removed.
	if(fexists(LIFECYCLE_STOP_MARKER) && (!fdel(LIFECYCLE_STOP_MARKER) || fexists(LIFECYCLE_STOP_MARKER)))
		return FALSE
	return !!text2file(json_encode(list("generation" = generation(), "by" = "[stopped_by]", "realtime" = world.realtime)), LIFECYCLE_STOP_MARKER) && fexists(LIFECYCLE_STOP_MARKER)

/// The host's status file for this world when it is fresh, or null: no host service
/// is looking after this world right now.
/datum/host_lifecycle/proc/host_status()
	var/list/host = game_switch_read(LIFECYCLE_HOST_STATUS)
	if(!host || !isnum(host["at_minute"]) || round(world.realtime / 600) - host["at_minute"] > LIFECYCLE_HOST_STALE_MINUTES)
		return null
	return host

/// Brings update_state up to date: an accepted update whose host action has ended
/// while this world still runs did not happen (its build failed, or the world could
/// not save), so it reads as failed with the host's reason.
/datum/host_lifecycle/proc/update_progress()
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
/datum/host_lifecycle/proc/lobby_update(by)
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
/datum/host_lifecycle/proc/await_update(id)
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
/datum/host_lifecycle/proc/update_report()
	return list("boot" = md5("update-[boot_session()]"), "state" = update_progress(), "result" = update_result, "stop" = stop_state, "stop_result" = stop_result)

/datum/world_topic/nomads_lifecycle
	keyword = "nomads_lifecycle"
	log = FALSE

/datum/world_topic/nomads_lifecycle/Run(list/input)
	return GLOB.host_lifecycle.handle(input, addr)

#undef LIFECYCLE_TOKEN_FILE
#undef LIFECYCLE_REVISION_FILE
#undef LIFECYCLE_MAX_OPERATIONS
#undef LIFECYCLE_MAX_WARNING
#undef LIFECYCLE_STOP_MARKER
#undef LIFECYCLE_HOST_STATUS
#undef LIFECYCLE_HOST_REQUEST
#undef LIFECYCLE_HOST_REPLY
#undef LIFECYCLE_UPDATE_ACTION
#undef LIFECYCLE_HOST_STALE_MINUTES
#undef LIFECYCLE_UPDATE_ANSWER_WAIT
#undef LIFECYCLE_SAVE_WAIT

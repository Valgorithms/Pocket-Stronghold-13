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

#define LIFECYCLE_TOKEN_FILE "config/lifecycle-token.txt"
#define LIFECYCLE_REVISION_FILE "config/lifecycle-revision.txt"
#define LIFECYCLE_MAX_OPERATIONS 64
#define LIFECYCLE_MAX_WARNING 3600

GLOBAL_DATUM_INIT(host_lifecycle, /datum/host_lifecycle, new)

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
		"shutdown_in" = shutdown_at ? max(round((shutdown_at - world.time) / 10), 0) : null)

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
		if("status", "players")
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
		to_chat(world, span_boldannounce("The server restarts in [DisplayTimeText(seconds * 10)] for maintenance. Your dwarf and the fortress are saved first."))
		state["notice"] = "started"
		state["shutdown_in"] = seconds
	return state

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

/datum/world_topic/nomads_lifecycle
	keyword = "nomads_lifecycle"
	log = FALSE

/datum/world_topic/nomads_lifecycle/Run(list/input)
	return GLOB.host_lifecycle.handle(input, addr)

#undef LIFECYCLE_TOKEN_FILE
#undef LIFECYCLE_REVISION_FILE
#undef LIFECYCLE_MAX_OPERATIONS
#undef LIFECYCLE_MAX_WARNING

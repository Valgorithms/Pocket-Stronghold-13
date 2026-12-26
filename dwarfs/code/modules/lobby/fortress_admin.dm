// Admin controls on the Fortress Roster in the lobby: shut a fortress down, update
// it, and delete it. All three are for admins (R_ADMIN) only; a leader who is not an
// admin has none of them.
//
// Shut down:
// - A running fortress: the lobby asks its slot, over the fortress link, to save and
//   stop (the fortress_stop topic below). The slot warns its players, saves the world,
//   sends them back to the lobby and shuts down. The host service then parks it like
//   any slot that stopped: the world save is copied beside the record and the lobby
//   hears "parked". Until then the lobby shows it as "shutting down" and lets nobody
//   join. A slot can call its stop off (its save failed, it could not leave the
//   host its stop marker, or somebody walked into a fortress that was to stop only
//   while empty): the lobby keeps asking the slot, and then the fortress just runs
//   again and admins are told why.
// - A fortress waiting for a slot leaves the line and sleeps.
// - One that is still starting up can't take the request yet; one asleep needs none.
// A shut down fortress is asleep, not closed: a member can wake it again.
//
// Update:
// - A running fortress: the lobby asks its slot (the fortress_update topic below) to
//   have the host service save it, update it and start it again. The host builds the
//   latest revision beside the running world, gives the players its countdown, saves
//   and stops the world, installs the build and starts it from the save. The lobby
//   keeps asking the slot how it goes: the roster reads "running, update on the way",
//   then "restarting for an update" while the slot is down (nobody is sent to a world
//   that is not there), and admins are told when it is back or why the host did not
//   do it. A host that takes no such request from the world is said so at once.
// - A sleeping fortress: it takes its turn for a slot like any woken fortress, which
//   the host starts on the latest build, and once it runs the lobby asks it to save
//   and stop again, so it sleeps with a save made by that build. A member who asks to
//   join meanwhile keeps it awake instead. (A slot always starts on the latest build,
//   so a sleeping fortress is never woken on an old one either way.)
// - One starting up or waiting for a slot is about to start on the latest build.
//
// Delete: only a fortress that is asleep or waiting for a slot; a running one is
// shut down first. Its folder under data/fortresses/ is removed for good, the world
// save and chronicle with it, and its tile on the world is free again.

/// How long a running fortress counts as shutting down after its slot took the request.
#define FORTRESS_STOP_TIMEOUT (5 MINUTES)
/// How often the lobby asks a slot how its update is going.
#define FORTRESS_UPDATE_POLL (15 SECONDS)
/// How often the lobby asks a slot that took a stop whether it called it off.
#define FORTRESS_STOP_POLL (15 SECONDS)
/// How long the lobby follows an update: the host may spend a long time building it.
#define FORTRESS_UPDATE_TIMEOUT (3 HOURS)
/// How often a slot that is busy saving is asked again to stop after its update run.
#define FORTRESS_UPDATE_STOP_TRIES 8

/datum/fortress_record
	/// world.time until which a running fortress counts as shutting down (not saved).
	var/stopping_until = 0
	/// Deleted from the store. It is never saved again (not saved).
	var/deleted = FALSE
	/// The boot of its slot's world an admin's update was asked of, while the host has
	/// not restarted it yet (not saved).
	var/update_boot
	/// Its slot does not answer during that update: it is restarting (not saved).
	var/update_down = FALSE
	/// A sleeping fortress woken only to update: it saves and sleeps again once it
	/// runs, unless somebody asked to join it meanwhile (not saved).
	var/update_run = FALSE

/// TRUE while an admin's shut down is under way and the host has not parked it yet.
/datum/fortress_record/proc/stopping()
	return state == FORTRESS_STATE_RUNNING && stopping_until > world.time

/// TRUE while an admin's update of this fortress is under way.
/datum/fortress_record/proc/updating()
	return (state == FORTRESS_STATE_RUNNING && update_boot) || (update_run && state != FORTRESS_STATE_PARKED)

/datum/fortress_store
	/// ids deleted since the lobby started, for a slot report that crosses a delete.
	var/list/deleted = list()

/// Asks the slot on port, which runs fortress id, to save and stop; with only_empty,
/// only while nobody is in it. Returns the slot's answer: "ok" when it starts, or why
/// not.
/datum/fortress_store/proc/send_stop(id, port, only_empty = FALSE)
	var/token = fortress_link_token()
	if(!token)
		return "no_token"
	var/list/query = list("fortress_stop" = "1", "token" = token, "id" = id)
	if(only_empty)
		query["empty"] = "1"
	return world.Export("byond://127.0.0.1:[port]?[list2params(query)]")

/// Asks the slot on port, which runs fortress id, to have its host save, update and
/// restart it (ask "start", by the admin's ckey) or how that is going (ask "status").
/// Returns the slot's answer as a list ("answer" for a start; "boot", "state" and
/// "result"; "stop" and "stop_result" for its last stop), or null when it did not
/// answer.
/datum/fortress_store/proc/slot_update(id, port, ask, by)
	var/token = fortress_link_token()
	if(!token)
		return list("answer" = "no_token")
	var/list/query = list("fortress_update" = ask, "token" = token, "id" = id)
	if(by)
		query["by"] = by
	var/reply = world.Export("byond://127.0.0.1:[port]?[list2params(query)]")
	if(!istext(reply))
		return null
	var/list/answer
	try
		answer = json_decode(reply)
	catch
		return null
	return islist(answer) ? answer : null

/// Tells the players waiting in the lobby for a fortress, and stops them waiting.
/datum/fortress_store/proc/tell_waiting(datum/fortress_record/record, message)
	for(var/key in record.waiting)
		var/client/C = GLOB.directory[key]
		if(C)
			to_chat(C, span_warning(message))
	record.waiting.Cut()

/// Shuts a fortress down for an admin. Returns null, or why not.
/datum/fortress_store/proc/shut_down(datum/fortress_record/record)
	if(record.deleted || records[record.id] != record)
		return "[record.name] no longer exists."
	switch(record.state)
		if(FORTRESS_STATE_PARKED)
			return "[record.name] is already asleep."
		if(FORTRESS_STATE_LOADING)
			return "[record.name] is still starting up. Shut it down once it is running."
		if(FORTRESS_STATE_QUEUED)
			record.state = FORTRESS_STATE_PARKED
			record.slot = 0
			record.update_run = FALSE
			save(record)
			tell_waiting(record, "An admin took [html_encode(record.name)] out of the line for a slot. It is asleep; wake it from the Fortress roster.")
			return null
	if(record.stopping())
		return "[record.name] is already shutting down."
	var/answer = send_stop(record.id, record.slot)
	// The call waited for the slot's answer; the fortress may have moved on meanwhile.
	switch(answer)
		if("ok")
			if(record.state == FORTRESS_STATE_RUNNING)
				record.stopping_until = world.time + FORTRESS_STOP_TIMEOUT
				watch_stop(record)
			tell_waiting(record, "An admin is shutting [html_encode(record.name)] down. Wake it from the Fortress roster once it is asleep.")
			return null
		if("busy")
			return "[record.name] is already saving or shutting down."
		if("no_token")
			return "The lobby has no link to its fortress slots (config/fortress-link-token.txt), so [record.name] can't be shut down from here."
	return answer ? "[record.name]'s slot refused the request ([answer])." : "[record.name]'s slot did not answer."

/// Follows a fortress whose slot took a stop until the host has parked it, the slot
/// calls the stop off, or the wait for it runs out.
/datum/fortress_store/proc/watch_stop(datum/fortress_record/record)
	set waitfor = FALSE
	var/port = record.slot
	var/until = record.stopping_until
	while(TRUE)
		sleep(FORTRESS_STOP_POLL)
		if(record.deleted || record.slot != port || record.stopping_until != until || !record.stopping())
			return
		var/list/answer = slot_update(record.id, port, "status")
		// The call waited for the slot's answer; the fortress may have moved on meanwhile.
		if(record.deleted || record.slot != port || record.stopping_until != until || !record.stopping())
			return
		if(stop_answered(record, answer))
			return

/// Reads a slot's report while its fortress is shutting down. A slot that called the
/// stop off keeps running: the fortress is no longer shutting down and admins are told
/// why. Returns TRUE then.
/datum/fortress_store/proc/stop_answered(datum/fortress_record/record, list/answer)
	if(!islist(answer) || answer["stop"] != "called_off")
		return FALSE // still saving, or already down: the host parks it next
	var/why = istext(answer["stop_result"]) ? answer["stop_result"] : "its slot gave no reason"
	record.stopping_until = 0
	log_world("Fortress store: fortress [record.id] ([record.name]) did not shut down: [why].")
	message_admins("The fortress [html_encode(record.name)] did not shut down: [html_encode(why)]. It keeps running.")
	return TRUE

/// Updates a fortress for an admin (by: their ckey): a running one is saved, updated
/// and restarted by the host, a sleeping one is woken on the latest build to save and
/// sleep again. Returns null once that is under way, or why not.
/datum/fortress_store/proc/update(datum/fortress_record/record, by)
	if(record.deleted || records[record.id] != record)
		return "[record.name] no longer exists."
	if(record.updating())
		return "[record.name] is already updating."
	switch(record.state)
		if(FORTRESS_STATE_PARKED)
			record.update_run = TRUE
			wake(record)
			return null
		if(FORTRESS_STATE_QUEUED)
			return "[record.name] is waiting for a slot, and starts on the latest build when it gets one."
		if(FORTRESS_STATE_LOADING)
			return "[record.name] is starting up, on the latest build already."
	if(record.stopping())
		return "[record.name] is shutting down. It starts on the latest build the next time it is woken."
	var/list/answer = slot_update(record.id, record.slot, "start", by)
	// The call waited for the slot's answer; the fortress may have moved on meanwhile.
	if(record.deleted || record.state != FORTRESS_STATE_RUNNING)
		return "[record.name] stopped running meanwhile."
	if(!answer)
		return "[record.name]'s slot did not answer."
	switch(answer["answer"])
		if("ok")
			if(!istext(answer["boot"]))
				return "[record.name]'s slot gave no usable answer."
			record.update_boot = answer["boot"]
			record.update_down = FALSE
			watch_update(record)
			return null
		if("busy")
			return "[record.name] is already saving, shutting down or updating."
		if("no_host")
			return "No host service takes update requests from [record.name]'s slot, so it can't be updated from here. Update it from the host's launcher instead."
		if("host_busy")
			return "The host is busy with another action on [record.name]'s slot. Try again shortly."
		if("write_failed")
			return "[record.name]'s slot could not write its request to the host."
		if("no_token")
			return "The lobby has no link to its fortress slots (config/fortress-link-token.txt), so [record.name] can't be updated from here."
	return "[record.name]'s slot refused the request ([answer["answer"]])."

/// Follows a running fortress's update until its slot's world is back as a new boot,
/// the host refuses or fails it, or the fortress leaves the slot.
/datum/fortress_store/proc/watch_update(datum/fortress_record/record)
	set waitfor = FALSE
	var/boot = record.update_boot
	var/port = record.slot
	var/deadline = world.time + FORTRESS_UPDATE_TIMEOUT
	while(world.time < deadline)
		sleep(FORTRESS_UPDATE_POLL)
		if(record.deleted || record.update_boot != boot || record.state != FORTRESS_STATE_RUNNING || record.slot != port)
			return
		var/list/answer = slot_update(record.id, port, "status")
		if(record.deleted || record.update_boot != boot || record.state != FORTRESS_STATE_RUNNING || record.slot != port)
			return
		if(!answer || !istext(answer["boot"]))
			record.update_down = TRUE // saved and stopped; the host is installing the build
			continue
		record.update_down = FALSE
		if(answer["boot"] != boot)
			update_ended(record)
			return
		if(answer["state"] == "refused" || answer["state"] == "failed")
			update_ended(record, istext(answer["result"]) ? answer["result"] : "no reason given")
			return
	update_ended(record, "it was not done within [DisplayTimeText(FORTRESS_UPDATE_TIMEOUT)]")

/// A running fortress's update is over: it restarted, or error says why it did not.
/datum/fortress_store/proc/update_ended(datum/fortress_record/record, error)
	record.update_boot = null
	record.update_down = FALSE
	if(error)
		log_world("Fortress store: the host did not update fortress [record.id] ([record.name]): [error].")
		message_admins("The host did not update the fortress [html_encode(record.name)]: [html_encode(error)]. It keeps running as it was.")
	else
		log_world("Fortress store: fortress [record.id] ([record.name]) restarted after its update.")
		message_admins("The fortress [html_encode(record.name)] was saved and updated, and is running again.")

/// A sleeping fortress woken to update now runs on the latest build: ask it to save
/// and stop, so it sleeps again. One that somebody walked into stays awake.
/datum/fortress_store/proc/stop_after_update(datum/fortress_record/record)
	set waitfor = FALSE
	var/port = record.slot
	for(var/attempt in 1 to FORTRESS_UPDATE_STOP_TRIES)
		if(record.deleted || record.state != FORTRESS_STATE_RUNNING || record.slot != port || record.stopping())
			return
		var/answer = send_stop(record.id, port, TRUE)
		if(answer == "ok")
			if(record.state == FORTRESS_STATE_RUNNING && record.slot == port)
				record.stopping_until = world.time + FORTRESS_STOP_TIMEOUT
				watch_stop(record)
			log_world("Fortress store: fortress [record.id] ([record.name]) started on the latest build; it saves and sleeps again.")
			message_admins("The fortress [html_encode(record.name)] started on the latest build and is saving. It sleeps again once the host has put it away.")
			return
		if(answer != "busy")
			log_world("Fortress store: fortress [record.id] ([record.name]) started on the latest build and stays awake ([answer || "no answer"]).")
			message_admins("The fortress [html_encode(record.name)] started on the latest build and stays awake[answer == "occupied" ? ", as somebody is in it" : " (its slot answered [html_encode("[answer || "nothing"]")])"].")
			return
		sleep(FORTRESS_UPDATE_POLL)
	log_world("Fortress store: fortress [record.id] ([record.name]) started on the latest build and stays awake (its slot stayed busy).")

/// Deletes a fortress for good: its record, its folder and the world save in it.
/// Returns null, or why not.
/datum/fortress_store/proc/delete(datum/fortress_record/record)
	if(record.deleted || records[record.id] != record)
		return "[record.name] no longer exists."
	if(record.state == FORTRESS_STATE_LOADING || record.state == FORTRESS_STATE_RUNNING)
		return "[record.name] is [record.state_text()]. Shut it down first; it can be deleted once it is asleep."
	if(!fortress_id_valid(record.id))
		return "[record.name] has no folder of its own."
	var/folder = "[root][record.id]/"
	fdel(folder)
	if(fexists("[folder]fortress.json"))
		return "[record.name]'s files could not be removed."
	record.deleted = TRUE
	records -= record.id
	deleted |= record.id
	record.requests = list()
	tell_waiting(record, "An admin deleted [html_encode(record.name)].")
	return null

/// The host reported a running slot for a fortress deleted a moment ago (the start
/// crossed the delete): stop that slot. Its save has nowhere to go and is dropped.
/datum/fortress_store/proc/stop_deleted(id, port)
	set waitfor = FALSE
	var/answer = send_stop(id, port)
	log_world("Fortress store: a slot on port [port] runs deleted fortress [id]; asked it to stop ([answer || "no answer"]).")

// ---- the roster window ----------------------------------------------------------

/// The roster's admin-only actions. FALSE for anyone who is not an admin.
/datum/fortress_roster_view/proc/admin_act(action, datum/fortress_record/record)
	if(!is_admin())
		return FALSE
	switch(action)
		if("shut_down")
			INVOKE_ASYNC(src, PROC_REF(shut_down_prompt), record)
			return TRUE
		if("update")
			INVOKE_ASYNC(src, PROC_REF(update_prompt), record)
			return TRUE
		if("delete")
			INVOKE_ASYNC(src, PROC_REF(delete_prompt), record)
			return TRUE
	return FALSE

/datum/fortress_roster_view/proc/shut_down_prompt(datum/fortress_record/record)
	var/mob/dead/new_player/admin = viewer
	var/question = "Shut down [record.name]? Its players get a [DisplayTimeText(FORTRESS_STOP_WARNING)] warning, the fortress is saved and they are sent back to the lobby. A member can wake it again."
	if(record.state == FORTRESS_STATE_QUEUED)
		question = "Take [record.name] out of the line for a slot? It sleeps until a member wakes it."
	if(tgui_alert(admin, question, "Shut down a fortress", list("Shut down", "Cancel")) != "Shut down")
		return
	if(QDELETED(src) || QDELETED(admin) || !is_admin())
		return
	var/was = record.state_text()
	var/error = record.home().shut_down(record)
	if(error)
		to_chat(admin, span_warning(html_encode(error)))
	else
		to_chat(admin, span_notice("[html_encode(record.name)] is [record.stopping() ? "saving and shutting down. It sleeps once the host has put it away" : "asleep"]."))
		log_admin("[key_name(admin)] shut down fortress [record.id] ([record.name]), which was [was].")
		message_admins("[key_name_admin(admin)] shut down the fortress [html_encode(record.name)], which was [was].")
	if(!QDELETED(src))
		SStgui.update_uis(src)

/datum/fortress_roster_view/proc/update_prompt(datum/fortress_record/record)
	var/mob/dead/new_player/admin = viewer
	var/question = "Save, update and restart [record.name]? The host builds the latest version first, then its players get the host's countdown, the fortress is saved and it starts again on the new build. They rejoin from the lobby."
	if(record.state == FORTRESS_STATE_PARKED)
		question = "Update [record.name] while it sleeps? It takes its turn for a free slot, starts on the latest build, saves and goes back to sleep. (A sleeping fortress also starts on the latest build whenever it is woken.)"
	if(tgui_alert(admin, question, "Update a fortress", list("Update", "Cancel")) != "Update")
		return
	if(QDELETED(src) || QDELETED(admin) || !is_admin())
		return
	var/was = record.state_text()
	var/error = record.home().update(record, admin.ckey)
	if(error)
		to_chat(admin, span_warning(html_encode(error)))
	else
		to_chat(admin, span_notice("[html_encode(record.name)] is [record.update_run ? "in line for a slot, to start on the latest build, save and sleep again" : "being updated: the host answers within a minute, and admins are told when it is back or why not"]."))
		log_admin("[key_name(admin)] updated fortress [record.id] ([record.name]), which was [was].")
		message_admins("[key_name_admin(admin)] updated the fortress [html_encode(record.name)], which was [was].")
	if(!QDELETED(src))
		SStgui.update_uis(src)

/datum/fortress_roster_view/proc/delete_prompt(datum/fortress_record/record)
	var/mob/dead/new_player/admin = viewer
	var/list/members = uniqueList(list(record.owner) + record.members)
	var/question = "Delete [record.name], led by [record.owner], with [length(members)] member\s? Its world save, chronicle and roster are erased for good. This can't be undone."
	if(tgui_alert(admin, question, "Delete a fortress", list("Delete for good", "Cancel")) != "Delete for good")
		return
	if(QDELETED(src) || QDELETED(admin) || !is_admin())
		return
	var/error = record.home().delete(record)
	if(error)
		to_chat(admin, span_warning(html_encode(error)))
	else
		to_chat(admin, span_notice("Deleted [html_encode(record.name)]."))
		log_admin("[key_name(admin)] deleted fortress [record.id] ([record.name]), led by [record.owner], with [length(members)] member\s.")
		message_admins("[key_name_admin(admin)] deleted the fortress [html_encode(record.name)], led by [record.owner].")
		for(var/key in members)
			var/client/C = GLOB.directory[key]
			if(C && C != admin.client)
				to_chat(C, span_boldwarning("An admin deleted [html_encode(record.name)], a fortress you belonged to."))
		if(selected == record.id)
			selected = null
	if(!QDELETED(src))
		SStgui.update_uis(src)

// ---- the fortress slot ----------------------------------------------------------

/// Takes the lobby's request to save and stop this slot (with empty=1, only while
/// nobody is in it). Returns "ok" or why not.
/proc/fortress_apply_stop(list/input, addr)
	var/list/peer = istext(addr) ? splittext(addr, ":") : list("")
	var/token = fortress_link_token()
	if(peer[1] != "127.0.0.1" || !token || input["token"] != token || !fortress_slot_world())
		return "unauthorized_or_disabled"
	var/datum/embark_site/site = embark_site()
	if(!site.fortress_id || input["id"] != site.fortress_id)
		return "wrong_fortress"
	return GLOB.host_lifecycle.lobby_stop(input["empty"] == "1")

/datum/world_topic/fortress_stop
	keyword = "fortress_stop"
	log = FALSE

/datum/world_topic/fortress_stop/Run(list/input)
	return fortress_apply_stop(input, addr)

/// Takes the lobby's request to have the host save, update and restart this slot
/// (fortress_update=start) or to say how that is going (fortress_update=status).
/// Returns a JSON object: "answer" ("ok" or why not) for a start, and this boot of
/// the world with the request's state.
/proc/fortress_apply_update(list/input, addr)
	var/list/peer = istext(addr) ? splittext(addr, ":") : list("")
	var/token = fortress_link_token()
	if(peer[1] != "127.0.0.1" || !token || input["token"] != token || !fortress_slot_world())
		return json_encode(list("answer" = "unauthorized_or_disabled"))
	var/datum/embark_site/site = embark_site()
	if(!site.fortress_id || input["id"] != site.fortress_id)
		return json_encode(list("answer" = "wrong_fortress"))
	var/datum/host_lifecycle/ps13/lifecycle = GLOB.host_lifecycle
	var/list/report
	switch(input["fortress_update"])
		if("start")
			var/answer = lifecycle.lobby_update(input["by"])
			report = lifecycle.update_report()
			report["answer"] = answer
		if("status")
			report = lifecycle.update_report()
		else
			report = list("answer" = "malformed_request")
	return json_encode(report)

/datum/world_topic/fortress_update
	keyword = "fortress_update"
	log = FALSE

/datum/world_topic/fortress_update/Run(list/input)
	return fortress_apply_update(input, addr)

#undef FORTRESS_STOP_TIMEOUT
#undef FORTRESS_UPDATE_POLL
#undef FORTRESS_STOP_POLL
#undef FORTRESS_UPDATE_TIMEOUT
#undef FORTRESS_UPDATE_STOP_TRIES

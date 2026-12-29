/// Admins shut fortresses down, update them and delete them from the lobby's roster:
/// a waiting fortress leaves the line, a running one is asked to save and stop and
/// reads as shutting down until the host parks it; a running one's update is passed
/// to its slot's host and followed, a sleeping one is woken to save on the latest
/// build and sleep again; a deleted one is gone from the store and the disk for good;
/// a slot that calls its stop off leaves its fortress running and joinable; and nobody
/// but an admin gets any of it.
/datum/unit_test/fortress_admin
	var/root = "data/test_fortress_admin/"

/// A store whose slots answer the stop and update requests with whatever the test sets.
/datum/fortress_store/test_admin
	var/answer = "ok"
	var/list/asked = list()
	var/list/update_answer
	var/list/update_asked = list()

/datum/fortress_store/test_admin/send_stop(id, port, only_empty = FALSE)
	asked += "[id]:[port][only_empty ? ":empty" : ""]"
	return answer

/datum/fortress_store/test_admin/slot_update(id, port, ask, by)
	update_asked += "[id]:[port]:[ask]:[by]"
	return update_answer?.Copy()

/datum/unit_test/fortress_admin/Run()
	fdel(root)
	var/datum/fortress_store/test_admin/store = new
	store.root = root
	store.load()
	var/datum/fortress_record/record = store.create("Stophold", "ownerkey", list("friendkey"), list("seed" = 5150), TRUE)
	var/datum/fortress_record/other = store.create("Keephold", "otherkey", list(), list("seed" = 5151), TRUE)
	TEST_ASSERT(istype(record) && istype(other), "two fortresses are founded")

	// Waiting for a slot: it leaves the line and sleeps.
	record.waiting |= "friendkey"
	TEST_ASSERT(isnull(store.shut_down(record)), "a waiting fortress is shut down")
	TEST_ASSERT_EQUAL(record.state, FORTRESS_STATE_PARKED, "it is asleep")
	TEST_ASSERT(!store.queue_place(record), "it left the line")
	TEST_ASSERT(!length(record.waiting), "nobody waits for it any more")
	TEST_ASSERT(!length(store.asked), "no slot is asked about a fortress that never ran")
	TEST_ASSERT(store.shut_down(record), "shutting down a sleeping fortress is refused")
	TEST_ASSERT(store.wake(record), "a member can wake it again")

	// Starting up: not yet.
	TEST_ASSERT(isnull(store.slot_report(record.id, FORTRESS_STATE_LOADING, 4100)), "the host starts its slot")
	TEST_ASSERT(store.shut_down(record), "a fortress that is starting up can't be shut down yet")
	TEST_ASSERT(store.delete(record), "nor deleted")

	// Running: the slot is asked, and the fortress reads as shutting down until parked.
	TEST_ASSERT(isnull(store.slot_report(record.id, FORTRESS_STATE_RUNNING, 4100)), "the slot runs")
	store.answer = "busy"
	TEST_ASSERT(store.shut_down(record), "a slot that is busy saving refuses")
	TEST_ASSERT(!record.stopping(), "a refused shut down changes nothing")
	store.answer = null
	TEST_ASSERT(store.shut_down(record), "a slot that does not answer is reported")
	store.answer = "ok"
	TEST_ASSERT(isnull(store.shut_down(record)), "a running fortress is shut down")
	TEST_ASSERT_EQUAL(store.asked[length(store.asked)], "[record.id]:4100", "its own slot was asked")
	TEST_ASSERT(record.stopping(), "it is shutting down")
	TEST_ASSERT_EQUAL(record.state_text(), "shutting down", "and says so")

	// The slot may call the stop off; the fortress then just runs again.
	TEST_ASSERT(!store.stop_answered(record, null), "a slot that does not answer is still shutting down")
	TEST_ASSERT(!store.stop_answered(record, list("boot" = "b1", "state" = "idle")), "so is a slot on a build that says nothing of its stop")
	TEST_ASSERT(!store.stop_answered(record, list("boot" = "b1", "state" = "idle", "stop" = "stopping")), "and one that is saving")
	TEST_ASSERT(record.stopping(), "it is still shutting down")
	TEST_ASSERT(store.stop_answered(record, list("boot" = "b1", "state" = "idle", "stop" = "called_off", "stop_result" = "its save failed")), "a slot that called the stop off is heard")
	TEST_ASSERT(!record.stopping(), "the fortress is no longer shutting down")
	TEST_ASSERT_EQUAL(record.state_text(), "running", "it runs, and can be joined again")
	TEST_ASSERT(isnull(store.shut_down(record)), "and can be shut down again")
	TEST_ASSERT(record.stopping(), "it is shutting down once more")
	TEST_ASSERT(store.shut_down(record), "it can't be shut down twice")
	TEST_ASSERT(store.delete(record), "a fortress that still runs can't be deleted")
	TEST_ASSERT(fexists("[root][record.id]/fortress.json"), "and its record stays on disk")
	TEST_ASSERT(isnull(store.slot_report(record.id, FORTRESS_STATE_PARKED, null)), "the host parks it")
	TEST_ASSERT(!record.stopping() && record.state == FORTRESS_STATE_PARKED, "then it is asleep")

	// Update a sleeping fortress: it takes a slot, saves on the latest build and sleeps again.
	TEST_ASSERT(isnull(store.update(record, "adminkey")), "a sleeping fortress is updated")
	TEST_ASSERT(record.updating() && record.state == FORTRESS_STATE_QUEUED, "it waits for a slot")
	TEST_ASSERT(findtext(record.state_text(), "to update"), "and says what for")
	TEST_ASSERT(store.update(record, "adminkey"), "it can't be updated twice")
	TEST_ASSERT(!length(store.update_asked), "no slot is asked about a fortress that is not running")
	TEST_ASSERT(isnull(store.slot_report(record.id, FORTRESS_STATE_LOADING, 4102)), "the host starts its slot")
	TEST_ASSERT_EQUAL(record.state_text(), "starting up to update", "it starts up to update")
	TEST_ASSERT(isnull(store.slot_report(record.id, FORTRESS_STATE_RUNNING, 4102)), "the slot runs")
	TEST_ASSERT_EQUAL(store.asked[length(store.asked)], "[record.id]:4102:empty", "then it is asked to save and stop, only while empty")
	TEST_ASSERT(record.stopping() && !record.update_run, "and is on its way back to sleep")
	TEST_ASSERT(isnull(store.slot_report(record.id, FORTRESS_STATE_PARKED, null)), "the host parks it")
	TEST_ASSERT(!record.updating() && record.state == FORTRESS_STATE_PARKED, "the update is over")

	// Somebody asks to join during that update: it stays awake for them.
	var/stops = length(store.asked)
	TEST_ASSERT(isnull(store.update(record, "adminkey")), "it is updated once more")
	record.waiting |= "friendkey"
	TEST_ASSERT(isnull(store.slot_report(record.id, FORTRESS_STATE_LOADING, 4102)), "the host starts its slot")
	TEST_ASSERT(isnull(store.slot_report(record.id, FORTRESS_STATE_RUNNING, 4102)), "the slot runs")
	TEST_ASSERT_EQUAL(length(store.asked), stops, "a fortress somebody waits for is not put back to sleep")
	TEST_ASSERT(!record.updating() && !record.stopping(), "it just runs")

	// Update a running fortress: its slot passes the request to the host.
	store.update_answer = null
	TEST_ASSERT(store.update(record, "adminkey"), "a slot that does not answer is reported")
	TEST_ASSERT_EQUAL(store.update_asked[length(store.update_asked)], "[record.id]:4102:start:adminkey", "its own slot was asked, with the admin's name")
	store.update_answer = list("answer" = "no_host", "boot" = "boot1")
	TEST_ASSERT(findtext(store.update(record, "adminkey"), "launcher"), "a slot whose host takes no such request says so")
	store.update_answer = list("answer" = "busy", "boot" = "boot1")
	TEST_ASSERT(store.update(record, "adminkey"), "a slot that is busy saving refuses")
	TEST_ASSERT(!record.updating(), "a refused update changes nothing")
	store.update_answer = list("answer" = "ok", "boot" = "boot1", "state" = "pending")
	TEST_ASSERT(isnull(store.update(record, "adminkey")), "a running fortress is updated")
	TEST_ASSERT(record.updating(), "it is updating")
	TEST_ASSERT_EQUAL(record.state_text(), "running, update on the way", "and says so while the host builds")
	TEST_ASSERT(store.update(record, "adminkey"), "it can't be updated twice")
	record.update_down = TRUE
	TEST_ASSERT_EQUAL(record.state_text(), "restarting for an update", "it says so while its slot is down")
	store.update_ended(record, "the update did not build")
	TEST_ASSERT(!record.updating() && !record.update_down, "an update the host gave up on is over")
	TEST_ASSERT_EQUAL(record.state_text(), "running", "and the fortress runs as before")
	TEST_ASSERT(isnull(store.update(record, "adminkey")), "it can be asked again")
	TEST_ASSERT(isnull(store.slot_report(record.id, FORTRESS_STATE_PARKED, null)), "the host parks it")
	TEST_ASSERT(!record.updating(), "a fortress that left its slot is not updating")

	// A fortress waiting for a slot to update can be taken out of the line.
	TEST_ASSERT(isnull(store.update(record, "adminkey")), "it waits for a slot to update")
	TEST_ASSERT(isnull(store.shut_down(record)), "and is shut down instead")
	TEST_ASSERT(!record.updating() && record.state == FORTRESS_STATE_PARKED, "which calls the update off")

	// Only admins: a Fortress Menu with no admin behind it does nothing.
	var/datum/fortress_menu/view = new(null)
	TEST_ASSERT(!view.admin_act("shut_down", record), "shut down is refused to a non-admin")
	TEST_ASSERT(!view.admin_act("update", record), "update is refused to a non-admin")
	TEST_ASSERT(!view.admin_act("delete", record), "delete is refused to a non-admin")
	TEST_ASSERT_EQUAL(store.get(record.id), record, "and the fortress is still there")
	qdel(view)

	// Delete: the record, its folder and the world save in it.
	rustg_file_write("2026-12-17 10:00:00", "[root][record.id]/save/complete.txt")
	TEST_ASSERT(fexists("[root][record.id]/save/complete.txt"), "the fortress has a world save")
	record.requests["askingkey"] = fortress_now()
	TEST_ASSERT(isnull(store.delete(record)), "a sleeping fortress is deleted")
	TEST_ASSERT(isnull(store.get(record.id)), "it is gone from the store")
	TEST_ASSERT(!fexists("[root][record.id]/fortress.json"), "its record is gone from disk")
	TEST_ASSERT(!fexists("[root][record.id]/save/complete.txt"), "and so is its world save")
	TEST_ASSERT(!length(record.requests), "nobody is left asking to join it")
	TEST_ASSERT(store.delete(record), "it can't be deleted twice")
	TEST_ASSERT(store.shut_down(record), "nor shut down")
	TEST_ASSERT(!store.save(record), "a deleted fortress is never saved again")
	store.invite(record, "latekey", "ownerkey")
	TEST_ASSERT(!fexists("[root][record.id]/fortress.json"), "a late change does not bring its folder back")
	TEST_ASSERT_EQUAL(store.slot_report(record.id, FORTRESS_STATE_RUNNING, 4101), "unknown_fortress", "the host's report for it is refused")
	TEST_ASSERT_EQUAL(store.asked[length(store.asked)], "[record.id]:4101", "and a slot that started it anyway is told to stop")

	// A waiting fortress can be deleted without shutting it down first.
	TEST_ASSERT(isnull(store.delete(other)), "a waiting fortress is deleted")
	var/datum/fortress_store/reloaded = new
	reloaded.root = root
	reloaded.load()
	TEST_ASSERT_EQUAL(length(reloaded.records), 0, "neither comes back after a restart")

	TEST_ASSERT_EQUAL(fortress_apply_stop(list("fortress_stop" = "1", "token" = "x", "id" = record.id), "203.0.113.5:1"), "unauthorized_or_disabled", "a stop request from elsewhere is refused")
	TEST_ASSERT_EQUAL(fortress_apply_stop(list("fortress_stop" = "1", "token" = "x", "id" = record.id), "127.0.0.1:1"), "unauthorized_or_disabled", "and so is one outside a fortress slot or without the token")
	var/list/refused = json_decode(fortress_apply_update(list("fortress_update" = "start", "token" = "x", "id" = record.id, "by" = "adminkey"), "203.0.113.5:1"))
	TEST_ASSERT_EQUAL(refused["answer"], "unauthorized_or_disabled", "an update request from elsewhere is refused")
	slot_asks_host()

/// The fortress slot's side of an update: it asks its host service to save, update
/// and restart it, only while a host is looking after it, and follows the answer.
/datum/unit_test/fortress_admin/proc/slot_asks_host()
	var/status = "data/host_status.json"
	var/request = "data/host_request.json"
	var/old_status = fexists(status) ? file2text(status) : null
	var/now = round(world.realtime / 600)
	var/datum/host_lifecycle/ps13/slot = new
	fdel(status)
	fdel(request)
	TEST_ASSERT_EQUAL(slot.lobby_update("AdminKey"), "no_host", "a world no host looks after can't be updated")
	text2file(json_encode(list("at_minute" = now - 30, "at" = 100, "busy" = FALSE, "actions" = list("status", "update-handover"))), status)
	TEST_ASSERT_EQUAL(slot.lobby_update("AdminKey"), "no_host", "an old host status is not trusted")
	fdel(status)
	text2file(json_encode(list("at_minute" = now, "at" = 100, "busy" = FALSE, "actions" = list("status"))), status)
	TEST_ASSERT_EQUAL(slot.lobby_update("AdminKey"), "no_host", "nor a host that does not take the update from a world")
	fdel(status)
	text2file(json_encode(list("at_minute" = now, "at" = 100, "busy" = TRUE, "actions" = list("status", "update-handover"))), status)
	TEST_ASSERT_EQUAL(slot.lobby_update("AdminKey"), "host_busy", "a host in the middle of another action is left alone")
	TEST_ASSERT(!fexists(request), "none of those asks the host anything")
	fdel(status)
	text2file(json_encode(list("at_minute" = now, "at" = 100, "busy" = FALSE, "actions" = list("status", "update-handover"))), status)
	TEST_ASSERT_EQUAL(slot.lobby_update("AdminKey"), "ok", "a slot with a host passes the update on")
	var/list/asked = json_decode(file2text(request))
	TEST_ASSERT_EQUAL(asked["action"], "update-handover", "it asks the host to save, update and restart")
	TEST_ASSERT_EQUAL(asked["by"], "lobby:adminkey", "in the admin's name")
	var/list/report = slot.update_report()
	TEST_ASSERT_EQUAL(report["state"], "pending", "the lobby hears that the host has not answered yet")
	TEST_ASSERT(istext(report["boot"]) && report["boot"] != slot.boot_session(), "and which boot of the world this is, without its session")
	TEST_ASSERT_EQUAL(slot.lobby_update("AdminKey"), "busy", "one update at a time")

	// The host took it and is at work: nothing changes until its action ends.
	slot.update_state = "accepted"
	slot.update_answered = 200
	TEST_ASSERT_EQUAL(slot.update_progress(), "accepted", "a status from before the host's answer says nothing yet")
	fdel(status)
	text2file(json_encode(list("at_minute" = now, "at" = 230, "busy" = TRUE, "actions" = list("status", "update-handover"))), status)
	TEST_ASSERT_EQUAL(slot.update_progress(), "accepted", "the host is building the update")
	// Its action ended and this world still runs: the update did not happen.
	fdel(status)
	text2file(json_encode(list("at_minute" = now, "at" = 260, "busy" = FALSE, "actions" = list("status", "update-handover"), "operation" = list("action" = "update-handover", "phase" = "failed", "error" = "the update did not build"))), status)
	TEST_ASSERT_EQUAL(slot.update_progress(), "failed", "an update the host gave up on has failed")
	report = slot.update_report()
	TEST_ASSERT_EQUAL(report["result"], "the update did not build", "with the host's reason")
	fdel(request)
	TEST_ASSERT_EQUAL(slot.lobby_update("AdminKey"), "ok", "and can be asked for again")

	fdel(request)
	fdel(status)
	if(old_status)
		text2file(old_status, status)
	slot_calls_stop_off()

/// The fortress slot's side of a stop it does not go through with: it keeps running,
/// is free for the next request and tells the lobby why.
/datum/unit_test/fortress_admin/proc/slot_calls_stop_off()
	var/datum/host_lifecycle/ps13/slot = new
	var/list/report = slot.update_report()
	TEST_ASSERT(isnull(report["stop"]), "a slot nobody asked to stop reports no stop")

	// A stop asked for only while nobody is here is checked again after the warning.
	TEST_ASSERT(!slot.lobby_stop_occupied(FALSE), "an admin's shut down does not mind who is here")
	var/before = length(GLOB.clients)
	var/datum/visitor = new
	GLOB.clients += visitor
	var/unasked = slot.lobby_stop_occupied(FALSE)
	var/occupied = slot.lobby_stop_occupied(TRUE)
	var/answer = slot.lobby_stop(TRUE)
	GLOB.clients -= visitor
	qdel(visitor)
	TEST_ASSERT_EQUAL(length(GLOB.clients), before, "the stand-in visitor is gone again")
	TEST_ASSERT(!unasked, "nor does it with somebody here")
	TEST_ASSERT(occupied, "a stop for an empty fortress sees who walked in")
	TEST_ASSERT_EQUAL(answer, "occupied", "and is refused outright while somebody is here")
	TEST_ASSERT(!slot.busy && isnull(slot.stop_state), "a refused stop changes nothing")
	if(!before)
		TEST_ASSERT(!slot.lobby_stop_occupied(TRUE), "an empty fortress is not occupied")
	// The core counts the host's own request as a client. The host pauses a fortress only once it reads 0.
	var/list/state = list("clients" = before + 1)
	slot.status_extra(state)
	TEST_ASSERT_EQUAL(state["clients"], before + ps13_discord_playing_count(), "the host's own request is not counted as somebody here")

	// Called off: the world is free again and the lobby hears why.
	slot.busy = TRUE
	slot.stop_state = "stopping"
	slot.shutdown_at = world.time + 10 SECONDS
	report = slot.update_report()
	TEST_ASSERT_EQUAL(report["stop"], "stopping", "a stop under way is reported")
	slot.lobby_stop_off("somebody joined it first")
	TEST_ASSERT(!slot.busy, "a stop that is called off frees the world for the next request")
	TEST_ASSERT(isnull(slot.shutdown_at), "no shut down is announced any more")
	report = slot.update_report()
	TEST_ASSERT_EQUAL(report["stop"], "called_off", "the lobby hears that the stop is off")
	TEST_ASSERT_EQUAL(report["stop_result"], "somebody joined it first", "and why")

	// The marker that tells the host the exit is a stop: its writer says whether it is there.
	var/marker = "data/stopped_in_game.json"
	var/old_marker = fexists(marker) ? file2text(marker) : null
	TEST_ASSERT(slot.write_stop_marker("unit test"), "the stop marker is written")
	var/list/written = json_decode(file2text(marker))
	TEST_ASSERT_EQUAL(written["by"], "unit test", "with who stopped the world")
	fdel(marker)
	if(old_marker)
		text2file(old_marker, marker)

/datum/unit_test/fortress_admin/Destroy()
	fdel(root)
	return ..()

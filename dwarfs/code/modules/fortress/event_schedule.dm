// How long each random event still has to wait, kept with the fortress.
//
// Events unlock by the fortress's age (fortress_age(), calendar.dm), so an old fortress
// has all of them unlocked the moment it wakes from its save. Without this file every
// pause between two raids or sieges would start from nothing again at each wake, and
// they would all come within minutes of the first player joining.
//
// The pause starts counting when play starts, so time in the lobby doesn't use it up.
//
// The pause left is saved, and so is how often an event came, which sets a goblin
// raid's gear. An event with a limit (max_occurrences) is limited per run of the
// server, so its count starts again.

/datum/round_event_control
	/// The pause left from the save, until play starts.
	var/saved_wait = 0

/// Play starts: the saved pauses start to count.
/proc/events_start_waits()
	for(var/datum/round_event_control/event as anything in SSevents.control)
		if(event.saved_wait)
			event.next_occurrence = world.time + event.saved_wait
			event.saved_wait = 0

/// An event that found nowhere to begin: it didn't happen, and may be tried again soon.
/datum/round_event/proc/came_to_nothing()
	if(!control)
		return
	control.occurrences = max(control.occurrences - 1, 0)
	control.next_occurrence = world.time + 1 MINUTES

/datum/fortress_state/proc/events_save_record(list/record)
	if(src != GLOB.fortress)
		return
	var/list/saved = list()
	for(var/datum/round_event_control/event as anything in SSevents.control)
		var/wait = max(event.next_occurrence - world.time, event.saved_wait, 0)
		if(event.occurrences || wait)
			saved["[event.type]"] = list("times" = event.occurrences, "wait" = wait)
	record["events"] = saved

/datum/fortress_state/proc/events_load_record(list/record)
	if(src != GLOB.fortress || !islist(record["events"]))
		return
	for(var/datum/round_event_control/event as anything in SSevents.control)
		var/list/entry = record["events"]["[event.type]"]
		if(!islist(entry))
			continue
		if(isnum(entry["wait"]) && entry["wait"] > 0)
			event.saved_wait = entry["wait"]
		if(isnum(entry["times"]) && event.max_occurrences == INFINITY)
			event.occurrences = max(entry["times"], 0)

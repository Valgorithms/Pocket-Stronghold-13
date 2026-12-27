// How long each random event still has to wait, kept with the fortress.
//
// Events unlock by the fortress's age (fortress_age(), calendar.dm), so an old fortress
// has all of them unlocked the moment it wakes from its save. Without this file every
// pause between two raids or sieges would start from nothing again at each wake, and
// they would all come within minutes of the first player joining.
//
// The pause left is saved, and so is how often an event came, which sets a goblin
// raid's gear. An event with a limit (max_occurrences) is limited per run of the
// server, so its count starts again.

/datum/fortress_state/proc/events_save_record(list/record)
	if(src != GLOB.fortress)
		return
	var/list/saved = list()
	for(var/datum/round_event_control/event as anything in SSevents.control)
		var/wait = max(event.next_occurrence - world.time, 0)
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
			event.next_occurrence = world.time + entry["wait"]
		if(isnum(entry["times"]) && event.max_occurrences == INFINITY)
			event.occurrences = max(entry["times"], 0)

// Who belongs to a fortress after embark (Fortress Mode, lobby side).
//
// The owner (leader), an admin or the host can:
// - invite a player by ckey to a running, parked or queued fortress. The player goes
//   on the whitelist and, if they are in the lobby, gets a prompt to join now;
// - answer join requests, remove players and ban them. A banned player can't join or
//   ask to join, even a public fortress, and is sent back to the lobby from a
//   running one. Banning the owner is refused; hand over the lead first;
// - hand the lead to another member.
// Admins alone can shut a fortress down, update it and delete it (fortress_admin.dm).
//
// Leader away: by default any member can wake a parked fortress. The leader can turn
// on "only while I am online"; then other members can wake it only while the leader
// is in the lobby. If the leader has not been seen for FORTRESS_LEADER_AWAY_DAYS days,
// the lead passes to the member seen most often in that time. A member is seen when
// they reach the lobby or go to the fortress from it.
//
// Every change is saved to fortress.json and pushed to a running slot at once.

#define FORTRESS_LEADER_AWAY_DAYS 14
#define FORTRESS_BAN_LIMIT 100

/// Whole days since 2000, for "last seen".
/proc/fortress_today()
	return round(world.realtime / (24 HOURS))

/datum/fortress_record
	/// ckey = date banned
	var/list/banned = list()
	/// Only the leader's presence lets other members wake a parked fortress.
	var/leader_only = FALSE
	/// ckey = list("last" = day seen, "visits" = times seen)
	var/list/activity = list()
	/// Unclaimed dwarves work under the dwarf AI (dwarf_ai.dm).
	var/ai_work = TRUE
	/// Members whose dwarves sleep, instead of working, while they are away.
	var/list/ai_rest = list()

/datum/fortress_record/proc/is_banned(key)
	return !!banned[key]

/// Notes that key was seen, and counts a visit when visit is set.
/datum/fortress_record/proc/note_seen(key, visit = FALSE)
	var/list/entry = activity[key]
	if(!islist(entry))
		entry = list("last" = 0, "visits" = 0)
		activity[key] = entry
	entry["last"] = fortress_today()
	if(visit)
		entry["visits"]++

/datum/fortress_record/proc/last_seen(key)
	var/list/entry = activity[key]
	return islist(entry) ? entry["last"] : 0

/datum/fortress_record/proc/visits(key)
	var/list/entry = activity[key]
	return islist(entry) ? entry["visits"] : 0

/// Why key can't wake this parked fortress, or null.
/datum/fortress_record/proc/wake_refusal(key)
	if(!leader_only || key == owner)
		return null
	if(GLOB.directory[owner])
		return null
	return "[name] only wakes while its leader, [owner], is online."

/// Reads the roster fields of a fortress.json. Returns null, or what is wrong.
/datum/fortress_record/proc/roster_from_list(list/data)
	banned = list()
	activity = list()
	if(!isnull(data["banned"]))
		if(!islist(data["banned"]))
			return "banned must be an object"
		for(var/key in data["banned"])
			if(!is_valid_fortress_account_key(key))
				return "banned entries must be ckeys"
			banned[key] = istext(data["banned"][key]) ? data["banned"][key] : ""
	leader_only = data["leader_only"] ? TRUE : FALSE
	ai_work = isnull(data["ai_work"]) ? TRUE : (data["ai_work"] ? TRUE : FALSE)
	ai_rest = list()
	if(islist(data["ai_rest"]))
		for(var/key in data["ai_rest"])
			if(is_valid_fortress_account_key(key))
				ai_rest |= key
	if(islist(data["activity"]))
		for(var/key in data["activity"])
			var/list/entry = data["activity"][key]
			if(is_valid_fortress_account_key(key) && islist(entry) && isnum(entry["last"]) && isnum(entry["visits"]))
				activity[key] = list("last" = entry["last"], "visits" = entry["visits"])
	return null

/datum/fortress_record/proc/roster_to_list(list/data)
	data["banned"] = banned.Copy()
	data["leader_only"] = leader_only ? TRUE : FALSE
	data["ai_work"] = ai_work ? TRUE : FALSE
	data["ai_rest"] = ai_rest.Copy()
	var/list/activity_data = list()
	for(var/key in activity)
		var/list/entry = activity[key]
		activity_data[key] = entry.Copy()
	data["activity"] = activity_data
	return data

// ---- store actions ------------------------------------------------------------

/// Puts key on a fortress's list and tells them if they are in the lobby.
/// Returns null, or why not.
/datum/fortress_store/proc/invite(datum/fortress_record/record, key, by)
	key = normalize_fortress_account_key(key)
	if(!key)
		return "That is not a ckey."
	if(record.is_banned(key))
		return "[key] is banned from [record.name]. Lift the ban first."
	if(record.is_member(key) || (key in record.whitelist))
		return "[key] is already on [record.name]'s list."
	record.whitelist |= key
	record.requests -= key
	save(record)
	push_roster(record)
	var/client/C = GLOB.directory[key]
	if(C && isnewplayer(C.mob))
		var/mob/dead/new_player/player = C.mob
		player.fortress_invite_to_record(record, by)
	return null

/// Bans key from a fortress. Returns null, or why not.
/datum/fortress_store/proc/ban(datum/fortress_record/record, key)
	key = normalize_fortress_account_key(key)
	if(!key)
		return "That is not a ckey."
	if(key == record.owner)
		return "The leader can't be banned. Hand over the lead first."
	if(record.is_banned(key))
		return "[key] is already banned."
	if(length(record.banned) >= FORTRESS_BAN_LIMIT)
		return "[record.name] already has [FORTRESS_BAN_LIMIT] bans."
	record.members -= key
	record.whitelist -= key
	record.requests -= key
	record.waiting -= key
	record.ai_rest -= key
	record.banned[key] = fortress_now()
	save(record)
	push_roster(record)
	return null

/datum/fortress_store/proc/unban(datum/fortress_record/record, key)
	if(!record.is_banned(key))
		return FALSE
	record.banned -= key
	save(record)
	push_roster(record)
	return TRUE

/// Makes member key the leader; the old leader stays a member. Refused when key
/// already leads as many fortresses as one player may.
/datum/fortress_store/proc/hand_over(datum/fortress_record/record, key)
	if(key == record.owner || !(key in record.members) || !may_take_lead(record, key))
		return FALSE
	var/old = record.owner
	record.owner = key
	record.members |= old
	save(record)
	push_roster(record)
	return TRUE

/datum/fortress_store/proc/set_leader_only(datum/fortress_record/record, value)
	record.leader_only = value ? TRUE : FALSE
	save(record)

/// Whether unclaimed dwarves work under the AI or sleep until claimed.
/datum/fortress_store/proc/set_ai_work(datum/fortress_record/record, value)
	record.ai_work = value ? TRUE : FALSE
	save(record)
	push_roster(record)

/// Whether member key's dwarf works under the AI while they are away (the default)
/// or sleeps.
/datum/fortress_store/proc/set_dwarf_works(datum/fortress_record/record, key, value)
	if(!record.is_member(key))
		return FALSE
	if(value)
		record.ai_rest -= key
	else
		record.ai_rest |= key
	save(record)
	push_roster(record)
	return TRUE

/// Notes that key was seen for every fortress they belong to.
/datum/fortress_store/proc/note_seen_everywhere(key)
	load()
	for(var/id in records)
		var/datum/fortress_record/record = records[id]
		if(record.is_member(key))
			record.note_seen(key)
			save(record)

/// Passes the lead of fortresses whose leader has been away too long. Returns
/// how many changed hands.
/datum/fortress_store/proc/check_leaders()
	. = 0
	var/today = fortress_today()
	for(var/id in records)
		var/datum/fortress_record/record = records[id]
		var/owner_seen = record.last_seen(record.owner)
		if(!owner_seen)
			// Never seen (an older record): start counting from today.
			record.note_seen(record.owner)
			save(record)
			continue
		if(today - owner_seen < FORTRESS_LEADER_AWAY_DAYS)
			continue
		var/best
		for(var/key in record.members)
			if(key == record.owner || today - record.last_seen(key) >= FORTRESS_LEADER_AWAY_DAYS || !may_take_lead(record, key))
				continue
			if(!best || record.visits(key) > record.visits(best))
				best = key
		if(!best)
			continue
		var/old = record.owner
		hand_over(record, best)
		log_game("Fortress [record.id] ([record.name]): [old] was away [today - owner_seen] days; [best] now leads it.")
		var/client/C = GLOB.directory[best]
		if(C)
			to_chat(C, span_boldnotice("[old] has been away for [FORTRESS_LEADER_AWAY_DAYS] days, so you now lead [html_encode(record.name)]."))
		.++

// ---- lobby player side --------------------------------------------------------

/// Asks a player in the lobby, without holding up the caller, to join a fortress
/// they were invited to.
/mob/dead/new_player/proc/fortress_invite_to_record(datum/fortress_record/record, by)
	set waitfor = FALSE
	var/answer = tgui_alert(src, "[by || record.owner] invites you to [record.name], which is [record.state_text()].", "Fortress invite", list("Join now", "Later"), 5 MINUTES)
	if(answer != "Join now" || QDELETED(src) || !client)
		return
	if(record.store?.records[record.id] != record || !record.admits(ckey))
		to_chat(src, span_warning("That invite is no longer open."))
		return
	fortress_join(record)

#undef FORTRESS_BAN_LIMIT

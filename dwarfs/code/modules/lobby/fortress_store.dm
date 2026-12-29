// The lobby's fortress store: one folder per fortress under data/fortresses/, each
// with fortress.json. The host service reads the same files to start, park and
// resume fortress slots, and copies the slot's world save beside them.
//
// fortress.json:
// {
//   "id": "a1b2c3d4",            8 lowercase hex, the folder name
//   "name": "Boatmurdered",
//   "owner": "somekey",
//   "members": ["somekey", ...], everyone who embarked with the owner or joined later
//   "whitelist": ["friendkey"],  may join a private fortress (approved requests too)
//   "requests": {"key": "2026-12-16 02:10"}, asked to join, waiting on the owner
//   "public": true,              anyone may join; private needs the host's allow-private
//   "site": {...},               the embark site, as cfg/fortress.json takes it
//   "embark": {...},             the first wagon's dwarves and supplies (embark_plan.dm)
//   "tile": [x, y], "world": 1234, "world_stamp": "a1b2c3d4", where it stands on the lobby's world (world_gen.dm) and that world's seed and stamp
//   "state": "queued",           queued, loading, running or parked
//   "slot": 0,                   the slot's port while loading or running
//   "queue_number": 12,          rises each time a fortress asks for a slot: lowest
//                                goes first (first come first served)
//   "created": "2026-12-16 02:10",
//   "adventure": {...},         only for an adventure's party (adventure_store.dm)
//   "banned": {"key": "2026-12-16 02:10"}, may not join or ask to join (fortress_roster.dm)
//   "leader_only": false,        only the leader's presence lets members wake it
//   "activity": {"key": {"last": 9480, "visits": 3}}, day last seen and times seen
// }
//
// slot.json beside it is the slot's whole cfg/fortress.json (slot_config()), written each
// time the fortress queues for a slot.
//
// An admin can shut a fortress down, update it or delete its folder from the Fortress
// Roster (fortress_admin.dm).
//
// hosting.json beside the fortress folders keeps the host's in-game choices:
// {"max_running": 1, "allow_private": false}.

#define FORTRESS_REQUEST_LIMIT 20

GLOBAL_DATUM_INIT(fortress_store, /datum/fortress_store, new)

/// TRUE when id is 8 lowercase hex characters.
/proc/fortress_id_valid(id)
	return lifecycle_hex(id, 8)

/datum/fortress_record
	var/id
	var/name
	var/owner
	var/list/members = list()
	var/list/whitelist = list()
	var/list/requests = list()
	var/open_to_all = TRUE
	var/list/site = list()
	/// list(x, y) on the world it was founded in, or null.
	var/list/tile
	/// The seed of that world, and its stamp (world_gen.dm).
	var/world_seed
	var/world_stamp
	var/state = FORTRESS_STATE_QUEUED
	var/slot = 0
	var/queue_number = 0
	var/created
	/// The embark plan for the first wagon (embark_plan.dm), or null.
	var/list/embark
	/// Online players waiting for this fortress to start (not saved).
	var/list/waiting = list()
	/// The store it belongs to (not saved).
	var/datum/fortress_store/store

/datum/fortress_record/proc/to_list()
	return roster_to_list(list(
		"id" = id,
		"name" = name,
		"owner" = owner,
		"members" = members.Copy(),
		"whitelist" = whitelist.Copy(),
		"requests" = requests.Copy(),
		"public" = open_to_all ? TRUE : FALSE,
		"site" = site.Copy(),
		"tile" = tile ? tile.Copy() : null,
		"world" = world_seed,
		"world_stamp" = world_stamp,
		"state" = state,
		"slot" = slot,
		"queue_number" = queue_number,
		"created" = created,
		"embark" = embark,
		"adventure" = adventure))

/// Fills the record from decoded JSON. Returns null, or what is wrong.
/datum/fortress_record/proc/from_list(list/data)
	if(!islist(data))
		return "not a JSON object"
	if(!fortress_id_valid(data["id"]))
		return "bad id"
	if(!istext(data["name"]) || !length(data["name"]))
		return "bad name"
	if(!is_valid_fortress_account_key(data["owner"]))
		return "bad owner"
	if(!(data["state"] in list(FORTRESS_STATE_QUEUED, FORTRESS_STATE_LOADING, FORTRESS_STATE_RUNNING, FORTRESS_STATE_PARKED)))
		return "bad state"
	for(var/key in list("members", "whitelist"))
		if(!islist(data[key]))
			return "[key] must be a list"
		for(var/entry in data[key])
			if(!is_valid_fortress_account_key(entry))
				return "[key] entries must be ckeys"
	if(!islist(data["requests"]) || !islist(data["site"]))
		return "requests and site must be objects"
	var/datum/embark_site/check = new
	var/site_error = check.load(data["site"])
	if(site_error)
		return "site: [site_error]"
	id = data["id"]
	name = data["name"]
	owner = data["owner"]
	members = uniqueList(data["members"])
	whitelist = uniqueList(data["whitelist"])
	requests = list()
	for(var/key in data["requests"])
		if(is_valid_fortress_account_key(key))
			requests[key] = istext(data["requests"][key]) ? data["requests"][key] : ""
	open_to_all = data["public"] ? TRUE : FALSE
	site = data["site"]
	if(islist(data["tile"]) && length(data["tile"]) == 2 && isnum(data["tile"][1]) && isnum(data["tile"][2]))
		tile = data["tile"]
	world_seed = isnum(data["world"]) ? data["world"] : null
	world_stamp = istext(data["world_stamp"]) ? data["world_stamp"] : null
	state = data["state"]
	slot = isnum(data["slot"]) ? data["slot"] : 0
	queue_number = isnum(data["queue_number"]) ? data["queue_number"] : 0
	created = istext(data["created"]) ? data["created"] : null
	var/roster_error = roster_from_list(data)
	if(roster_error)
		return roster_error
	var/adventure_error = adventure_from_list(data)
	if(adventure_error)
		return adventure_error
	embark = null
	if(islist(data["embark"]))
		var/datum/embark_plan/plan = new
		if(!plan.from_list(data["embark"]))
			embark = plan.to_list()
	return null

/datum/fortress_record/proc/home()
	RETURN_TYPE(/datum/fortress_store)
	return store || GLOB.fortress_store

/// Public unless the owner made it private and the host allows private fortresses.
/// An adventure's party always asks its leader.
/datum/fortress_record/proc/is_public()
	if(adventure)
		return FALSE
	return open_to_all || !home().allow_private

/datum/fortress_record/proc/is_member(key)
	return key == owner || (key in members)

/// May this player go in without asking?
/datum/fortress_record/proc/admits(key)
	if(is_banned(key))
		return FALSE
	return is_member(key) || is_public() || (key in whitelist)

/// The players a private slot lets in.
/datum/fortress_record/proc/roster()
	return uniqueList(list(owner) + members + whitelist)

/// The slot's cfg/fortress.json: the site plus who may enter.
/datum/fortress_record/proc/slot_config()
	var/list/config = site.Copy()
	config["fortress_id"] = id
	config["fortress_name"] = name
	config["owner"] = owner
	config["roster"] = roster()
	config["public"] = is_public() ? TRUE : FALSE
	config["lobby_port"] = world.port
	if(embark)
		config["embark"] = embark.Copy()
	config["banned"] = assoc_to_keys(banned)
	config["ai_work"] = ai_work ? TRUE : FALSE
	config["ai_rest"] = ai_rest.Copy()
	if(adventure)
		config["adventure"] = adventure_config()
		return config
	var/datum/fortress_world/current = fortress_world()
	if(current?.holds(src))
		var/list/names = list()
		var/list/home = site["home"]
		if(islist(home))
			names += home["name"]
		var/list/traders = site["traders"]
		if(islist(traders))
			for(var/list/entry in traders)
				names += entry["civ"]
		config["prices"] = current.prices_for(names)
		// Fresh neighbours, so a lair slain or a site taken from another fortress stays quiet.
		if(islist(tile) && length(tile) >= 2)
			config["neighbours"] = current.hostile_neighbours(tile[1], tile[2])
			if(islist(traders))
				config["traders"] = current.traders_left(tile[1], tile[2], traders)
	return config

/datum/fortress_record/proc/state_text()
	switch(state)
		if(FORTRESS_STATE_QUEUED)
			var/datum/fortress_store/line = home()
			var/place = line.queue_place(src)
			// The host looks at the line about twice a minute, also when there is room.
			if(place && line.running_count() + place <= line.max_running)
				return update_run ? "about to start, to update" : "about to start"
			var/waits = update_run ? "waiting for room on the server to update" : "waiting for room on the server"
			return place ? "[waits] ([place] in line)" : waits
		if(FORTRESS_STATE_LOADING)
			return update_run ? "starting up to update" : "starting up"
		if(FORTRESS_STATE_RUNNING)
			if(stopping())
				return "shutting down"
			if(update_boot)
				return update_down ? "restarting for an update" : "running, update on the way"
			return "running"
	return "asleep"

/datum/fortress_store
	var/root = "data/fortresses/"
	var/loaded = FALSE
	/// id = /datum/fortress_record
	var/list/records = list()
	var/max_running = 1
	var/allow_private = FALSE
	/// The host's recommended limit from free memory, or null before it reports one.
	var/recommended

/datum/fortress_store/proc/load()
	if(loaded)
		return
	loaded = TRUE
	max_running = CONFIG_GET(number/max_running_fortresses)
	allow_private = CONFIG_GET(flag/allow_private_fortresses) ? TRUE : FALSE
	var/list/hosting = read_json("[root]hosting.json")
	if(islist(hosting))
		if(isnum(hosting["max_running"]) && hosting["max_running"] >= 0)
			max_running = round(hosting["max_running"])
		if(!isnull(hosting["allow_private"]))
			allow_private = hosting["allow_private"] ? TRUE : FALSE
	for(var/entry in flist(root))
		if(copytext(entry, -1) != "/")
			continue
		var/id = copytext(entry, 1, -1)
		if(!fortress_id_valid(id))
			continue
		var/datum/fortress_record/record = new
		record.store = src
		var/error = record.from_list(read_json("[root][id]/fortress.json"))
		if(error || record.id != id)
			log_world("ERROR: fortress store: [root][id]/fortress.json: [error || "id does not match its folder"]; skipped.")
			continue
		records[id] = record
	check_leaders()

/datum/fortress_store/proc/read_json(path)
	if(!fexists(path))
		return null
	var/text = file2text(path)
	if(!length(text))
		return null
	try
		return json_decode(text)
	catch
		return null

/// Writes text to path whole: a temporary copy first, read back, then the real file.
/datum/fortress_store/proc/write_json(path, list/data)
	var/text = json_encode(data)
	var/temp = "[path].tmp"
	rustg_file_write(text, temp)
	if(file2text(temp) != text)
		log_world("ERROR: fortress store: could not write [temp].")
		return FALSE
	rustg_file_write(text, path)
	fdel(temp)
	return file2text(path) == text

/datum/fortress_store/proc/save(datum/fortress_record/record)
	if(record.deleted)
		return FALSE // an admin deleted it (fortress_admin.dm): its folder must not come back
	. = write_json("[root][record.id]/fortress.json", record.to_list())
	// What its slot reads as cfg/fortress.json; the host copies it when it starts one.
	if(. && record.state == FORTRESS_STATE_QUEUED)
		write_json("[root][record.id]/slot.json", record.slot_config())

/datum/fortress_store/proc/save_hosting()
	return write_json("[root]hosting.json", list("max_running" = max_running, "allow_private" = allow_private))

/datum/fortress_store/proc/get(id)
	RETURN_TYPE(/datum/fortress_record)
	load()
	return istext(id) ? records[id] : null

/datum/fortress_store/proc/new_id()
	for(var/i in 1 to 100)
		var/id = copytext(md5("[world.realtime]-[world.time]-[rand(1, 1000000000)]-[i]"), 1, 9)
		if(!records[id] && !fexists("[root][id]/"))
			return id
	return null

/datum/fortress_store/proc/owned_by(key)
	load()
	var/list/owned = list()
	for(var/id in records)
		var/datum/fortress_record/record = records[id]
		if(record.owner == key)
			owned += record
	return owned

/// TRUE when key leads as many fortresses as one player may (fortresses_per_owner).
/// A fallen fortress nobody has reclaimed doesn't count.
/datum/fortress_store/proc/at_lead_limit(key)
	var/count = 0
	for(var/datum/fortress_record/record as anything in owned_by(key))
		if(!record.adventure && !is_fallen(record))
			count++
	return count >= CONFIG_GET(number/fortresses_per_owner)

/// Why key can't found or take over one more fortress, or null.
/datum/fortress_store/proc/lead_refusal(key)
	if(!at_lead_limit(key))
		return null
	var/limit = CONFIG_GET(number/fortresses_per_owner)
	return "You already lead [limit == 1 ? "a fortress" : "[limit] fortresses"], the most one player may lead. Hand over the lead of one on its page in the Fortress Menu first."

/// Makes, saves and queues a fortress. Returns the record, or text saying why not.
/datum/fortress_store/proc/create(name, owner, list/members, list/site, public, list/tile, world_seed, list/embark, world_stamp)
	load()
	var/refusal = lead_refusal(owner)
	if(refusal)
		return refusal
	var/datum/fortress_record/record = new_record(name, owner, members)
	if(istext(record))
		return record
	record.site = site.Copy()
	record.tile = tile ? tile.Copy() : null
	record.world_seed = world_seed
	record.world_stamp = world_stamp
	record.embark = embark ? embark.Copy() : null
	record.open_to_all = (public || !allow_private) ? TRUE : FALSE
	return add_record(record, "[record.owner] founded [record.name][record.is_public() ? "" : " (private)"].")

/// A blank record with an id of its own, or text saying why there is none.
/datum/fortress_store/proc/new_record(name, owner, list/members)
	var/id = new_id()
	if(!id)
		return "No free fortress name was found. Try again."
	var/datum/fortress_record/record = new
	record.store = src
	record.id = id
	record.name = name
	record.owner = owner
	record.members = uniqueList(list(owner) + members)
	return record

/// Saves a new record, queues it and tells Discord. Returns it, or why it failed.
/datum/fortress_store/proc/add_record(datum/fortress_record/record, announcement)
	record.created = fortress_now()
	record.queue_number = next_queue_number()
	record.state = FORTRESS_STATE_QUEUED
	record.note_seen(record.owner)
	if(!save(record))
		return "The fortress could not be saved."
	records[record.id] = record
	webhook_send_fortress_event("founded", record.name, record.id, announcement)
	return record

/// Tiles of the world that hold a fortress founded in it: tile index = record.
/datum/fortress_store/proc/occupied(datum/fortress_world/fortress_world)
	load()
	var/list/taken = list()
	if(!fortress_world)
		return taken
	for(var/id in records)
		var/datum/fortress_record/record = records[id]
		if(record.tile && !record.adventure && fortress_world.holds(record))
			taken["[fortress_world.tile(record.tile[1], record.tile[2])]"] = record
	return taken

/// Puts a parked fortress back in the queue. TRUE when it was parked.
/datum/fortress_store/proc/wake(datum/fortress_record/record)
	if(record.state != FORTRESS_STATE_PARKED)
		return FALSE
	record.state = FORTRESS_STATE_QUEUED
	record.queue_number = next_queue_number()
	record.slot = 0
	save(record)
	return TRUE

/// One more than any fortress's queue number, so a newcomer is never ahead of one
/// already waiting. (A count, not the clock: world.realtime is too big for BYOND's
/// numbers to tell one decisecond from the next.)
/datum/fortress_store/proc/next_queue_number()
	var/latest = 1
	for(var/id in records)
		var/datum/fortress_record/record = records[id]
		latest = max(latest, record.queue_number + 1)
	return latest

/// Queued fortresses, longest waiting first.
/datum/fortress_store/proc/queue()
	RETURN_TYPE(/list)
	load()
	var/list/queued = list()
	for(var/id in records)
		var/datum/fortress_record/record = records[id]
		if(record.state != FORTRESS_STATE_QUEUED)
			continue
		var/at = 1
		for(var/datum/fortress_record/other as anything in queued)
			if(other.queue_number > record.queue_number || (other.queue_number == record.queue_number && other.id > record.id))
				break
			at++
		queued.Insert(at, record)
	return queued

/datum/fortress_store/proc/queue_place(datum/fortress_record/record)
	var/list/queued = queue()
	return queued.Find(record)

/datum/fortress_store/proc/running_count()
	load()
	var/count = 0
	for(var/id in records)
		var/datum/fortress_record/record = records[id]
		if(record.state == FORTRESS_STATE_LOADING || record.state == FORTRESS_STATE_RUNNING)
			count++
	return count

/// Adds a join request. Returns null, or why not.
/datum/fortress_store/proc/request_access(datum/fortress_record/record, key)
	if(record.is_banned(key))
		return "You can't join [record.name]."
	if(record.admits(key))
		return "You may already join [record.name]."
	if(key in record.requests)
		return "You already asked to join [record.name]."
	if(length(record.requests) >= FORTRESS_REQUEST_LIMIT)
		return "[record.name] has too many requests waiting. Try again later."
	record.requests[key] = fortress_now()
	save(record)
	return null

/datum/fortress_store/proc/answer_request(datum/fortress_record/record, key, approve)
	if(!(key in record.requests))
		return FALSE
	record.requests -= key
	if(approve)
		record.whitelist |= key
	save(record)
	push_roster(record)
	return TRUE

/// Takes a player off a fortress. The owner can't be removed.
/datum/fortress_store/proc/remove_player(datum/fortress_record/record, key)
	if(key == record.owner)
		return FALSE
	if(!(key in record.members) && !(key in record.whitelist) && !(key in record.requests))
		return FALSE
	record.members -= key
	record.whitelist -= key
	record.requests -= key
	save(record)
	push_roster(record)
	return TRUE

/datum/fortress_store/proc/set_public(datum/fortress_record/record, value)
	record.open_to_all = (value || !allow_private) ? TRUE : FALSE
	save(record)
	push_roster(record)

/datum/fortress_store/proc/set_allow_private(value)
	allow_private = value ? TRUE : FALSE
	save_hosting()
	// Every private fortress turns public or back; the whitelists stay on disk.
	for(var/id in records)
		var/datum/fortress_record/record = records[id]
		if(!record.open_to_all)
			push_roster(record)

/datum/fortress_store/proc/set_max_running(value)
	max_running = clamp(round(value), 0, 64)
	save_hosting()

/// Sends a running slot its new roster at once, so a removed player is let go
/// and a newly approved one gets in without a restart.
/datum/fortress_store/proc/push_roster(datum/fortress_record/record)
	set waitfor = FALSE
	if(record.state != FORTRESS_STATE_RUNNING || !record.slot)
		return
	var/token = fortress_link_token()
	if(!token)
		return
	var/query = list2params(list(
		"fortress_link" = "1",
		"token" = token,
		"id" = record.id,
		"owner" = record.owner,
		"roster" = json_encode(record.roster()),
		"banned" = json_encode(assoc_to_keys(record.banned)),
		"public" = record.is_public() ? "1" : "0",
		"ai_work" = record.ai_work ? "1" : "0",
		"ai_rest" = json_encode(record.ai_rest),
		"party" = record.adventure ? json_encode(record.adventure_newcomers()) : ""))
	world.Export("byond://127.0.0.1:[record.slot]?[query]")

/// The host's state report for a fortress slot. Returns null, or what is wrong.
/datum/fortress_store/proc/slot_report(id, state, port)
	var/datum/fortress_record/record = fortress_id_valid(id) ? get(id) : null
	if(!record)
		if((id in deleted) && state == FORTRESS_STATE_RUNNING && isnum(port) && port >= 1 && port <= 65535)
			stop_deleted(id, port)
		return "unknown_fortress"
	if(!(state in list(FORTRESS_STATE_LOADING, FORTRESS_STATE_RUNNING, FORTRESS_STATE_PARKED, FORTRESS_STATE_QUEUED)))
		return "bad_state"
	if((state == FORTRESS_STATE_LOADING || state == FORTRESS_STATE_RUNNING) && (!isnum(port) || port < 1 || port > 65535))
		return "bad_port"
	var/was = record.state
	record.state = state
	record.stopping_until = 0
	if(state != FORTRESS_STATE_RUNNING)
		// It left its slot, so an admin's update of the running world is over.
		record.update_boot = null
		record.update_down = FALSE
	if(state == FORTRESS_STATE_PARKED)
		record.update_run = FALSE
	record.slot = (state == FORTRESS_STATE_LOADING || state == FORTRESS_STATE_RUNNING) ? port : 0
	if(state == FORTRESS_STATE_QUEUED && was != FORTRESS_STATE_QUEUED)
		record.queue_number = next_queue_number()
	save(record)
	// Discord hears when a fortress wakes and when it goes back to sleep (webhook.dm).
	if(state != was && (state == FORTRESS_STATE_RUNNING || state == FORTRESS_STATE_PARKED))
		webhook_send_fortress_event(state == FORTRESS_STATE_RUNNING ? "woke" : "slept", record.name, record.id)
	if(state == FORTRESS_STATE_RUNNING && was != FORTRESS_STATE_RUNNING)
		// Woken only to update (fortress_admin.dm): it sleeps again unless somebody wants in.
		var/sleep_again = record.update_run && !length(record.waiting)
		record.update_run = FALSE
		if(record.adventure)
			push_roster(record) // whoever joined the party while the slot started
		fortress_started(record)
		if(sleep_again)
			stop_after_update(record)
	if(state == FORTRESS_STATE_PARKED)
		if(record.adventure)
			adventure_parked(record)
		else
			take_in_deeds(record)
	return null

/datum/fortress_store/proc/host_snapshot()
	load()
	var/list/entries = list()
	for(var/id in records)
		var/datum/fortress_record/record = records[id]
		var/list/entry = list(
			"id" = record.id,
			"name" = record.name,
			"owner" = record.owner,
			"state" = record.state,
			"slot" = record.slot,
			"queue_number" = record.queue_number,
			"waiting" = length(record.waiting))
		entries += list(entry)
	var/list/order = list()
	for(var/datum/fortress_record/record as anything in queue())
		order += record.id
	return list(
		"fortresses" = entries,
		"queue" = order,
		"max_running" = max_running,
		"running" = running_count(),
		"allow_private" = allow_private)

/proc/fortress_now()
	return time2text(world.realtime, "YYYY-MM-DD hh:mm")

/// Token shared by the lobby and its fortress slots, written by the host.
/proc/fortress_link_token()
	var/path = "config/fortress-link-token.txt"
	var/token = fexists(path) ? trim(file2text(path)) : null
	return lifecycle_hex(token, 32) ? token : null

#undef FORTRESS_REQUEST_LIMIT

// The lobby side of Adventure Mode. An adventure is a fortress record (fortress_store.dm)
// with an "adventure" block: it queues for a slot, runs, parks and is joined like a
// fortress, but its party travels. Each visit runs the world of one tile.
//
// Block: {"visit", "place", "party", "companions", "animals", "quests", "offers", "rumours",
//  "coin", "renown", "minutes", "leaving", "places", "stamp", "lost_seen", "deeds_seen"}
// The first eleven go to the slot (adventure_state.dm), which writes them back in
// save/adventure.json. When the slot parks, the lobby takes that in once per save
// ("stamp"): who died or settled down, what was slain and cleared, and whether the
// party set out ("leaving"). Then the leader picks the next place on the world map.
//
// The save of a place the party left is kept in places/<x>-<y>/, the latest
// ADVENTURE_PLACES_KEPT of them, so a cleared cave stays cleared and a chest stays
// empty. A visited player fortress is a copy of its last save: nothing done there
// reaches the fortress itself.
//
// A player leads at most one adventure, on top of their fortresses. Players ask its
// leader to join. New members bring the adventurer they made in the lobby
// (adventurer.dm), and so does a member whose adventurer died or settled down.

#define ADVENTURE_PLACES_KEPT 12
#define ADVENTURE_PARTY_LIMIT 7
/// Damage healed for each day on the road.
#define ADVENTURE_HEAL_A_DAY 15
/// The hunger a journey leaves at worst: hungry, never starving.
#define ADVENTURE_HUNGER_FLOOR 150
#define ADVENTURE_HUNGER_A_DAY 25
#define ADVENTURE_DAYS_A_YEAR 336

/datum/fortress_record
	/// The adventure block, or null for a fortress.
	var/list/adventure

/// Reads the block of a fortress.json. Returns null, or what is wrong.
/datum/fortress_record/proc/adventure_from_list(list/data)
	adventure = null
	if(isnull(data["adventure"]))
		return null
	var/error = adventure_check(data["adventure"])
	if(error)
		return "adventure [error]"
	adventure = data["adventure"]
	if(!islist(adventure["places"]))
		adventure["places"] = list()
	return null

/// What the slot reads as its site's "adventure".
/datum/fortress_record/proc/adventure_config()
	. = list()
	for(var/key in list("visit", "place", "party", "companions", "animals", "quests", "offers", "rumours", "coin", "renown", "minutes"))
		.[key] = adventure[key]

/// The one who picks where to go: the leader, or anyone in the party while the
/// leader has no adventurer in it.
/datum/fortress_record/proc/adventure_may_lead(key)
	var/list/party = adventure["party"]
	return key == owner || (party[key] && !party[owner])

/// TRUE while the party stands on the road, waiting for its leader to pick a place.
/datum/fortress_record/proc/on_the_road()
	return adventure && state == FORTRESS_STATE_PARKED && adventure["leaving"]

/// Gives every member without an adventurer in the party the one they made.
/datum/fortress_record/proc/adventure_fill_party()
	var/list/party = adventure["party"]
	for(var/key in members)
		if(party[key] || is_banned(key) || length(party) >= ADVENTURE_PARTY_LIMIT)
			continue
		var/list/sheet = adventurer_sheet(key)
		if(sheet["name"] && (sheet["name"] in adventure["dead_names"]))
			sheet["name"] = "" // the dead don't come back; somebody new takes the road
		party[key] = list("sheet" = sheet)

/// The adventure key leads, or null.
/datum/fortress_store/proc/adventure_of(key)
	RETURN_TYPE(/datum/fortress_record)
	for(var/datum/fortress_record/record as anything in owned_by(key))
		if(record.adventure)
			return record
	return null

/// May key take over the lead of record?
/datum/fortress_store/proc/may_take_lead(datum/fortress_record/record, key)
	return record.adventure ? !adventure_of(key) : !at_lead_limit(key)

/// Starts an adventure in a settlement of the world. Returns the record, or why not.
/datum/fortress_store/proc/create_adventure(name, owner, list/members, datum/fortress_world/current, x, y)
	load()
	if(adventure_of(owner))
		return "You already lead an adventure. End it first."
	if(!current.valid(x, y) || !current.is_peaceful_settlement(current.site_on(current.tile(x, y))))
		return "Adventures begin in a settlement at peace."
	var/datum/fortress_record/record = new_record(name, owner, members)
	if(istext(record))
		return record
	record.open_to_all = FALSE
	record.world_seed = current.seed
	record.world_stamp = current.stamp
	record.adventure = list("visit" = 0, "party" = list(), "companions" = list(), "animals" = list(), "quests" = list(), "offers" = list(), "rumours" = list(),
		"coin" = 40, "renown" = 0, "minutes" = 0, "leaving" = FALSE, "places" = list(), "dead_names" = list())
	record.adventure_fill_party()
	adventure_set_place(record, current, x, y)
	return add_record(record, "[owner] set out on an adventure: [name].")

/// Puts the party on tile (x, y): the next visit's site, people and rumours.
/// held_up: where they were going when robbers stopped them here, or null.
/datum/fortress_store/proc/adventure_set_place(datum/fortress_record/record, datum/fortress_world/current, x, y, held_up)
	var/list/adventure = record.adventure
	var/i = current.tile(x, y)
	var/datum/fortress_record/fortress = occupied(current)["[i]"]
	var/list/distance = current.road_distances(i)
	record.site = fortress ? fortress.site.Copy() : current.tile_site(x, y)
	record.tile = list(x, y)
	adventure["visit"]++
	adventure["place"] = current.adventure_place(x, y, fortress)
	if(held_up)
		adventure["place"]["ambush"] = current.evil[i] >= 50 ? "undead" : "goblin"
		adventure["place"]["name"] = "the road to [held_up]"
		adventure["place"]["text"] = "a wooded stretch of the road to [held_up]"
	adventure["offers"] = current.quest_offers(i, distance, adventure["quests"])
	adventure["rumours"] = current.rumours_at(i, distance)
	adventure["leaving"] = FALSE
	adventure["lost_seen"] = 0
	adventure["deeds_seen"] = 0
	adventure["stamp"] = null

/// Takes in what the slot last saved about the party. TRUE when there was news.
/datum/fortress_store/proc/adventure_absorb(datum/fortress_record/record)
	var/list/adventure = record.adventure
	var/folder = "[root][record.id]/save/"
	var/list/saved = read_json("[folder]adventure.json")
	if(!islist(saved) || saved["visit"] != adventure["visit"] || saved["stamp"] == adventure["stamp"])
		return FALSE
	adventure["stamp"] = saved["stamp"]
	for(var/key in list("party", "companions", "animals", "quests"))
		if(islist(saved[key]))
			adventure[key] = saved[key]
	for(var/key in list("coin", "renown", "minutes"))
		if(isnum(saved[key]))
			adventure[key] = saved[key]
	adventure["leaving"] = saved["leaving"] ? TRUE : FALSE
	var/datum/fortress_world/current = fortress_world()
	var/in_world = current?.holds(record)
	var/i = in_world ? current.tile(record.tile[1], record.tile[2]) : 0
	var/list/lost = saved["lost"]
	for(var/n in (adventure["lost_seen"] || 0) + 1 to length(lost))
		var/list/person = lost[n]
		if(!islist(adventure["dead_names"]))
			adventure["dead_names"] = list()
		adventure["dead_names"] |= person["name"]
		if(in_world && person["how"] == "retired")
			current.settle_down(person, i)
	adventure["lost_seen"] = length(lost)
	var/list/deeds = saved["deeds"]
	if(in_world)
		for(var/n in (adventure["deeds_seen"] || 0) + 1 to length(deeds))
			current.add_deed(deeds[n], i)
		current.absorb_fortress_slain(read_json("[folder]relations.json"), record.name)
		if(saved["cleared"])
			current.site_cleared(i, record.name)
		current.save()
	adventure["deeds_seen"] = length(deeds)
	if(saved["over"])
		adventure["over"] = TRUE
	return TRUE

/// The slot of an adventure went down: take in its save, then ask the leader where to
/// go next, or close an adventure nobody is left in.
/datum/fortress_store/proc/adventure_parked(datum/fortress_record/record)
	adventure_absorb(record)
	if(record.adventure["over"])
		tell_waiting(record, "[html_encode(record.name)] is over.")
		record.waiting.Cut()
		var/list/members = record.members.Copy()
		var/error = delete(record)
		if(error)
			log_world("ERROR: fortress store: ended adventure [record.id]: [error]")
		for(var/key in members)
			tell_account(key, span_boldnotice("[html_encode(record.name)] is over. The world remembers it, and the World page of the Fortress Menu tells its deeds."), MESSAGE_TYPE_STORY)
		return
	save(record)
	if(record.on_the_road())
		adventure_ask_leader(record)

/// Asks whoever leads for the next place, if they are in the lobby.
/datum/fortress_store/proc/adventure_ask_leader(datum/fortress_record/record)
	var/list/players = lobby_players()
	for(var/key in list(record.owner) + record.members)
		var/mob/dead/new_player/player = players[key]
		if(player && record.adventure_may_lead(key))
			player.fortress_menu_notice("adventure", "[record.name] is on the road. Pick where the party goes next.")
			return

/// Why the party can't go to (x, y), or null. distance is road_distances() from where it is.
/datum/fortress_store/proc/travel_refusal(datum/fortress_record/record, datum/fortress_world/current, x, y, list/distance)
	if(!current?.holds(record))
		return "The world this adventure walked is gone."
	if(!current.valid(x, y))
		return "That place is off the map."
	var/i = current.tile(x, y)
	if(i == current.tile(record.tile[1], record.tile[2]))
		return "The party just left there."
	if(isnull(distance[i]))
		return "No road leads there."
	var/list/site = current.site_on(i)
	var/list/civ = site?["civ"] ? current.civ_by_id(site["civ"]) : null
	if(civ && civ["at_war"] && (civ["race"] in list("dwarf", "human", "elf")))
		return "[civ["name"]] is at war and lets no strangers in."
	var/datum/fortress_record/fortress = occupied(current)["[i]"]
	if(fortress)
		if(!fortress.admits(record.owner))
			return "[fortress.name] is private."
		if(!fexists("[root][fortress.id]/save/complete.txt"))
			return "[fortress.name] is not ready for visitors yet."
	return null

/// The quest to see somebody to (x, y) who is with the party and has not been ambushed enough, or null.
/datum/fortress_record/proc/adventure_escort_to(x, y)
	RETURN_TYPE(/list)
	for(var/list/quest in adventure["quests"])
		if(quest["kind"] == "escort" && quest["state"] == "open" && quest["under_way"] && quest["stops"] > 0 && quest["x"] == x && quest["y"] == y)
			return quest
	return null

/// Takes the party to (x, y) and queues that place for a slot. Returns null, or why not.
/datum/fortress_store/proc/adventure_travel(datum/fortress_record/record, x, y)
	if(!record.on_the_road())
		return "The party is not on the road."
	var/datum/fortress_world/current = fortress_world()
	if(!current?.holds(record))
		return "The world this adventure walked is gone."
	var/list/distance = current.road_distances(current.tile(record.tile[1], record.tile[2]))
	var/refusal = travel_refusal(record, current, x, y, distance)
	if(refusal)
		return refusal
	// Somebody waits for the traveller the party sees there.
	var/held_up
	var/list/escort = record.adventure_escort_to(x, y)
	if(escort)
		var/stop = current.road_stop(distance, current.tile(x, y), occupied(current))
		if(stop)
			escort["stops"]--
			held_up = escort["home"]
			x = current.tile_x(stop)
			y = current.tile_y(stop)
			record.adventure["places"] -= "[x]-[y]" // not the camp it may have been before
	var/days = adventure_days(distance[current.tile(x, y)], record.adventure_mounted())
	record.adventure["minutes"] += days * CARAVAN_YEAR_MINUTES / ADVENTURE_DAYS_A_YEAR
	for(var/key in record.adventure["party"])
		adventure_road(record.adventure["party"][key], days)
	for(var/list/companion in record.adventure["companions"])
		adventure_road(companion, days)
	for(var/list/animal in record.adventure["animals"])
		adventure_animal_road(animal, days)
	adventure_move_saves(record, x, y, occupied(current)["[current.tile(x, y)]"])
	record.adventure_fill_party()
	adventure_set_place(record, current, x, y, held_up)
	var/list/players = lobby_players()
	for(var/key in record.members)
		if(GLOB.directory[key] || players[key])
			record.wait_for(key)
			tell_account(key, span_boldnotice("The party sets out for [html_encode(record.adventure["place"]["name"])]. You'll be sent there when it is ready."), MESSAGE_TYPE_STORY)
	wake(record)
	return null

/// What days on the road do to a saved body: wounds close and the pack gets lighter.
/proc/adventure_road(list/body, days)
	for(var/kind in list("brute", "burn"))
		if(isnum(body[kind]))
			body[kind] = max(body[kind] - days * ADVENTURE_HEAL_A_DAY, 0)
	for(var/need in list("nutrition", "hydration"))
		if(isnum(body[need]))
			body[need] = max(body[need] - days * ADVENTURE_HUNGER_A_DAY, min(body[need], ADVENTURE_HUNGER_FLOOR))

/// Puts the save of the place the party leaves away and brings out the one it goes to.
/datum/fortress_store/proc/adventure_move_saves(datum/fortress_record/record, x, y, datum/fortress_record/fortress)
	var/base = "[root][record.id]/"
	var/list/places = record.adventure["places"]
	var/left = "[record.tile[1]]-[record.tile[2]]"
	var/next = "[x]-[y]"
	if(record.adventure["place"]["kind"] != "fortress" && fexists("[base]save/complete.txt"))
		fdel("[base]places/[left]/")
		fcopy("[base]save/", "[base]places/[left]/")
		places -= left
		places += left
	fdel("[base]save/")
	if(fortress)
		fcopy("[root][fortress.id]/save/", "[base]save/")
		fdel("[base]save/adventure.json")
	else if(next in places)
		fcopy("[base]places/[next]/", "[base]save/")
	while(length(places) > ADVENTURE_PLACES_KEPT)
		fdel("[base]places/[places[1]]/")
		places.Cut(1, 2)

/// A player goes in, or joins the party. Returns null, or why they can't.
/datum/fortress_store/proc/adventure_join(datum/fortress_record/record, key)
	record.members |= key
	var/list/party = record.adventure["party"]
	if(!party[key] && length(party) >= ADVENTURE_PARTY_LIMIT)
		record.members -= key
		return "[record.name] has a full party."
	if(!record.on_the_road())
		// Somebody who died or settled down here waits for the next place.
		if(party[key] || !record.adventure_lost(key))
			record.adventure_fill_party()
			return null
		return "Your adventurer's story ended at [record.adventure["place"]["name"]]. The one you made since joins when the party sets out."
	record.adventure_fill_party()
	save(record)
	return "The party is on the road. You'll be sent along when [shown_account(record.owner)] picks the next place."

/// TRUE when key's adventurer died or settled down in the place the party is in.
/datum/fortress_record/proc/adventure_lost(key)
	var/list/saved = home().read_json("[home().root][id]/save/adventure.json")
	if(!islist(saved) || saved["visit"] != adventure["visit"])
		return FALSE
	for(var/list/person in saved["lost"])
		if(person["key"] == key)
			return TRUE
	return FALSE

/// The sheets of party members a running slot may not have met yet.
/datum/fortress_record/proc/adventure_newcomers()
	. = list()
	var/list/party = adventure["party"]
	for(var/key in party)
		var/list/entry = party[key]
		if(islist(entry["sheet"]))
			.[key] = entry

#undef ADVENTURE_PLACES_KEPT
#undef ADVENTURE_PARTY_LIMIT
#undef ADVENTURE_HEAL_A_DAY
#undef ADVENTURE_HUNGER_FLOOR
#undef ADVENTURE_HUNGER_A_DAY
#undef ADVENTURE_DAYS_A_YEAR

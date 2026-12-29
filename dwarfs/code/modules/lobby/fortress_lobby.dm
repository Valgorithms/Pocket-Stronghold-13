// The Fortress Mode lobby (FORTRESS_ROLE lobby): players stay on the lobby screen,
// form parties (lobby_party.dm), look at the fortresses and embark. Embarking makes a
// fortress record and queues it; the host starts a slot for it when one is free and tells
// the lobby (the fortresses and fortress_slot lifecycle actions), and the lobby
// sends the waiting players there.
//
// Everything is done from the Fortress Menu (fortress_menu.dm), which opens when a player
// arrives, with the Play board and with the Fortress Menu verb. Embark sites come from the
// lobby's generated world (dwarfs/code/modules/world/world_gen.dm).

/// Says something about what the player did: in their Fortress Menu, and in the chat.
/mob/dead/new_player/proc/lobby_tell(text, good = TRUE)
	if(fortress_menu)
		fortress_menu.tell(src, text, good)
		return
	to_chat(src, good ? span_notice(html_encode(text)) : span_warning(html_encode(text)))

/// A slot came up: send the players waiting for it, and tell the online members.
/proc/fortress_started(datum/fortress_record/record)
	var/link = fortress_server_link(record.slot)
	var/use_relay = fortress_relay_on()
	var/list/waiting = record.waiting.Copy()
	record.waiting.Cut()
	for(var/key in waiting)
		var/client/C = GLOB.directory[key]
		if(!C || !isnewplayer(C.mob))
			continue
		to_chat(C, span_boldnotice("[html_encode(record.name)] is ready. Sending you there now."))
		fortress_send_player_async(C, record.slot)
	for(var/key in record.members)
		if(key in waiting)
			continue
		var/client/C = GLOB.directory[key]
		if(C && isnewplayer(C.mob))
			var/go_href = use_relay ? "byond://?src=[REF(C.mob)];fortress_go=[url_encode(record.id)]" : link
			to_chat(C, span_notice("[html_encode(record.name)] is running. <a href='[go_href]'>Go there</a>"))
		else if(!C)
			tell_account(key, span_notice("[html_encode(record.name)] is running. Go there from the Fortress Menu."))

/// A player reached the lobby: their menu opens, on their party's map when it waits on the road.
/mob/dead/new_player/proc/fortress_lobby_login()
	var/key = account_key()
	if(!fortress_lobby() || !key)
		return
	fortress_world_ensure()
	var/datum/fortress_store/store = GLOB.fortress_store
	store.note_seen_everywhere(key)
	store.check_leaders()
	var/datum/fortress_record/road = store.adventure_waiting_on(key)
	to_chat(src, span_boldnotice("This is the fortress lobby. Everything is in the Fortress Menu. The Play board opens it again."))
	open_fortress_menu(src, road ? "adventure" : "start")

/mob/dead/new_player/verb/fortress_menu_verb()
	set name = "Fortress Menu"
	set category = "Fortress"
	open_fortress_menu(src)

/// A fortress name: 2 to 32 letters, digits, spaces, ' and -.
/proc/fortress_clean_name(text)
	text = trim(text)
	if(!findtext(text, regex(@"^[A-Za-z0-9 '\-]{2,32}$")))
		return null
	return text

/// Why this player can't set out for their party, or null.
/mob/dead/new_player/proc/leader_refusal()
	var/datum/fortress_party/party = fortress_party_of(account_key())
	if(party && party.leader != account_key())
		return "Only the party's leader can do that."
	return null

/// Why this player can't found or reclaim a fortress, or null.
/mob/dead/new_player/proc/embark_refusal()
	return leader_refusal() || GLOB.fortress_store.lead_refusal(account_key())

/// The ones who set out with this player: their party, or they alone.
/mob/dead/new_player/proc/travellers()
	RETURN_TYPE(/list)
	var/datum/fortress_party/party = fortress_party_of(account_key())
	return party ? party.members.Copy() : list(account_key())

/// The party set out for record: everybody waits for its slot, and the party has done its work.
/mob/dead/new_player/proc/set_out_for(datum/fortress_record/record, message)
	for(var/key in travellers())
		record.wait_for(key)
		if(key != account_key())
			tell_account(key, span_notice(html_encode(message)))
	qdel(fortress_party_of(account_key()))
	fortress_menu?.note = null // what went wrong before is over
	to_chat(src, span_notice(html_encode(message))) // their menu shows what they wait for as long as they do

/// key is sent to this fortress when it starts.
/datum/fortress_record/proc/wait_for(key)
	waiting |= key
	ps13_discord_mark_waiting(key, id)

/// Founds the party's fortress on a tile with an embark plan. Returns null, or why not.
/mob/dead/new_player/proc/fortress_found(datum/fortress_world/fortress_world, tile_x, tile_y, name, public, datum/embark_plan/plan)
	var/refusal = embark_refusal()
	if(refusal)
		return refusal
	if(fortress_world != fortress_world())
		return "The world changed while you were choosing. Pick your site again."
	refusal = fortress_world.embark_refusal(tile_x, tile_y, GLOB.fortress_store.occupied(fortress_world))
	if(refusal)
		return refusal
	var/plan_error = plan.from_list(plan.to_list(), fortress_world.embark_points())
	if(plan_error)
		return "The wagon can't leave: [plan_error]."
	var/list/site = fortress_world.tile_site(tile_x, tile_y)
	var/list/home = fortress_world.home_for(tile_x, tile_y)
	if(home)
		site["home"] = home
	site["neighbours"] = fortress_world.hostile_neighbours(tile_x, tile_y)
	site["traders"] = fortress_world.trade_partners(tile_x, tile_y, home ? home["name"] : null)
	var/datum/fortress_record/record = GLOB.fortress_store.create(name, account_key(), travellers(), site, public, list(tile_x, tile_y), fortress_world.seed, plan.to_list(), fortress_world.stamp)
	if(istext(record))
		return record
	set_out_for(record, "[shown_account(account_key())] embarked for [name]. It is [record.state_text()]. You'll be sent there when it starts.")
	return null

/// Sends this player to a running fortress's slot.
/mob/dead/new_player/proc/fortress_travel(datum/fortress_record/record)
	if(client)
		fortress_send_player_async(client, record.slot)

/// Why key can't go to a fortress now, or null. A sleeping one wakes when they go.
/datum/fortress_store/proc/join_refusal(datum/fortress_record/record, key)
	if(!record || record.deleted)
		return "That fortress no longer exists."
	if(!record.admits(key))
		return "You can't join [record.name]."
	if(record.stopping())
		return "[record.name] is shutting down. Try again once it is asleep."
	if(record.state == FORTRESS_STATE_RUNNING && record.update_down)
		return "[record.name] is restarting for an update. Try again in a minute or two."
	return record.state == FORTRESS_STATE_PARKED ? record.wake_refusal(key) : null

/// Goes to a fortress, or waits for it to start.
/mob/dead/new_player/proc/fortress_join(datum/fortress_record/record)
	var/key = account_key()
	if(QDELETED(src) || !key)
		return
	var/datum/fortress_store/store = GLOB.fortress_store
	var/refusal = store.join_refusal(record, key)
	if(!refusal && store.is_fallen(record))
		refusal = "[record.name] has fallen. Set out to reclaim it instead."
	if(!refusal && record.adventure)
		refusal = store.adventure_join(record, key)
	if(refusal)
		lobby_tell(refusal, FALSE)
		return
	record.members |= key
	record.note_seen(key, TRUE)
	store.save(record)
	store.push_roster(record)
	if(record.state == FORTRESS_STATE_RUNNING)
		lobby_tell("Sending you to [record.name].")
		fortress_travel(record)
		return
	if(record.state == FORTRESS_STATE_PARKED)
		store.wake(record)
	record.wait_for(key)
	lobby_tell("[record.name] is [record.state_text()]. You'll be sent there when it starts.")

/// Asks the leader of a private fortress to be let in. Returns null, or why not.
/mob/dead/new_player/proc/fortress_ask(datum/fortress_record/record)
	var/key = account_key()
	var/error = GLOB.fortress_store.request_access(record, key)
	if(error)
		return error
	var/text = "[shown_account(key)] asks to join [record.name]."
	var/mob/dead/new_player/owner = lobby_players()[record.owner]
	if(owner)
		owner.fortress_menu_notice("start", text)
	else
		tell_account(record.owner, span_notice("[html_encode(text)] Answer from the Fortress Menu in the lobby."))
	return null

/// The leader lets key in, or not. Returns FALSE when nobody asked.
/datum/fortress_store/proc/answer_and_tell(datum/fortress_record/record, key, approve, by)
	if(!answer_request(record, key, approve))
		return FALSE
	tell_account(key, span_notice("[shown_account(by)] [approve ? "approved" : "rejected"] your request to join [html_encode(record.name)]."))
	return TRUE

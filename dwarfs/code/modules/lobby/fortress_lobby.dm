// The Fortress Mode lobby (FORTRESS_ROLE lobby): players stay on the lobby screen,
// form parties, look at the fortress board and embark. Embarking makes a fortress
// record and queues it; the host starts a slot for it when one is free and tells
// the lobby (the fortresses and fortress_slot lifecycle actions), and the lobby
// sends the waiting players there.
//
// The Ready button opens the Fortress menu here. Embark sites come from the lobby's
// generated world (dwarfs/code/modules/world/world_gen.dm).

#define FORTRESS_INVITE_TIMEOUT (10 MINUTES)
#define FORTRESS_PARTY_LIMIT 7

GLOBAL_LIST_EMPTY(fortress_parties)

/datum/fortress_party
	var/leader
	var/list/members = list()
	/// ckey = world.time the invite runs out
	var/list/invites = list()

/datum/fortress_party/New(leader_key)
	leader = leader_key
	members = list(leader_key)
	GLOB.fortress_parties += src

/datum/fortress_party/Destroy()
	GLOB.fortress_parties -= src
	return ..()

/datum/fortress_party/proc/tell(message)
	for(var/key in members)
		var/client/C = GLOB.directory[key]
		if(C)
			to_chat(C, span_notice(message))

/datum/fortress_party/proc/remove(key)
	members -= key
	if(!length(members))
		qdel(src)
		return
	if(leader == key)
		leader = members[1]
		tell("[leader] now leads the party.")

/datum/fortress_party/proc/invite_open(key)
	return invites[key] && invites[key] > world.time

/// The party key is in, or null.
/proc/fortress_party_of(key)
	RETURN_TYPE(/datum/fortress_party)
	for(var/datum/fortress_party/party as anything in GLOB.fortress_parties)
		if(key in party.members)
			return party
	return null

/// A slot came up: send the players waiting for it, and tell the online members.
/proc/fortress_started(datum/fortress_record/record)
	var/link = fortress_server_link(record.slot)
	var/list/waiting = record.waiting.Copy()
	record.waiting.Cut()
	for(var/key in waiting)
		var/client/C = GLOB.directory[key]
		if(!C || !isnewplayer(C.mob))
			continue
		to_chat(C, span_boldnotice("[html_encode(record.name)] is ready. Sending you there now."))
		C << link(link)
	for(var/key in record.members)
		if(key in waiting)
			continue
		var/client/C = GLOB.directory[key]
		if(C && isnewplayer(C.mob))
			to_chat(C, span_notice("[html_encode(record.name)] is running. <a href='[link]'>Go there</a>"))

/// Owners hear about join requests waiting for them when they reach the lobby.
/mob/dead/new_player/proc/fortress_lobby_login()
	if(!fortress_lobby() || !client)
		return
	to_chat(src, span_boldnotice("This is the fortress lobby. Press Ready, or use Fortress Menu, to form a party, embark or join a fortress."))
	fortress_world_ensure()
	for(var/datum/fortress_record/record as anything in GLOB.fortress_store.owned_by(ckey))
		for(var/key in record.requests)
			fortress_request_notice(record, key)

/// Asks the owner, without holding up the caller, to approve or reject a request.
/mob/dead/new_player/proc/fortress_request_notice(datum/fortress_record/record, key)
	set waitfor = FALSE
	var/answer = tgui_alert(src, "[key] asks to join [record.name].", "Join request", list("Approve", "Reject", "Later"), 5 MINUTES)
	if(!(key in record.requests))
		return
	if(answer == "Approve" || answer == "Reject")
		var/approve = answer == "Approve"
		GLOB.fortress_store.answer_request(record, key, approve)
		to_chat(src, span_notice("[approve ? "Approved" : "Rejected"] [key] for [html_encode(record.name)]."))
		var/client/C = GLOB.directory[key]
		if(C)
			to_chat(C, span_notice("[ckey] [approve ? "approved" : "rejected"] your request to join [html_encode(record.name)]."))

/mob/dead/new_player/verb/fortress_menu_verb()
	set name = "Fortress Menu"
	set category = "Fortress"
	fortress_menu()

/mob/dead/new_player/proc/fortress_menu()
	if(!fortress_lobby() || !client)
		return
	var/datum/fortress_party/party = fortress_party_of(ckey)
	var/list/options = list("World map", "Fortress board")
	if(!party)
		options += "Create a party"
		options += "Embark alone"
	else
		if(party.leader == ckey)
			options += "Embark with the party"
			options += "Invite a player"
			if(length(party.members) > 1)
				options += "Remove a player from the party"
				options += "Hand over the lead"
		options += "Leave the party"
	if(length(GLOB.fortress_store.owned_by(ckey)) || check_rights_for(client, R_ADMIN))
		options += "Manage a fortress"
	if(check_rights_for(client, R_SERVER))
		options += "Fortress hosting"
	var/title = party ? "Fortress - party of [length(party.members)], led by [party.leader]" : "Fortress"
	var/choice = tgui_input_list(src, "What would you like to do?", title, options)
	if(!choice || QDELETED(src) || !client)
		return
	switch(choice)
		if("World map")
			fortress_world_map()
		if("Fortress board")
			fortress_board()
		if("Create a party")
			if(!fortress_party_of(ckey))
				new /datum/fortress_party(ckey)
				to_chat(src, span_notice("You lead a new party. Invite players from the Fortress menu."))
		if("Embark alone", "Embark with the party")
			fortress_embark()
		if("Invite a player")
			fortress_invite()
		if("Remove a player from the party")
			fortress_party_kick()
		if("Hand over the lead")
			fortress_party_lead()
		if("Leave the party")
			party = fortress_party_of(ckey)
			if(party)
				party.remove(ckey)
				party.tell("[ckey] left the party.")
				to_chat(src, span_notice("You left the party."))
		if("Manage a fortress")
			fortress_manage()
		if("Fortress hosting")
			fortress_hosting()

/mob/dead/new_player/proc/fortress_invite()
	var/datum/fortress_party/party = fortress_party_of(ckey)
	if(!party || party.leader != ckey)
		return
	if(length(party.members) >= FORTRESS_PARTY_LIMIT)
		to_chat(src, span_warning("A party has at most [FORTRESS_PARTY_LIMIT] players, one for each dwarf of the first wagon."))
		return
	var/list/candidates = list()
	for(var/mob/dead/new_player/player as anything in GLOB.new_player_list)
		if(player.client && player != src && !fortress_party_of(player.ckey))
			candidates += player.ckey
	if(!length(candidates))
		to_chat(src, span_notice("Everyone in the lobby is already in a party."))
		return
	var/key = tgui_input_list(src, "Invite whom?", "Invite a player", sort_list(candidates))
	if(!key || party.leader != ckey || fortress_party_of(key))
		return
	party.invites[key] = world.time + FORTRESS_INVITE_TIMEOUT
	to_chat(src, span_notice("You invited [key]."))
	var/client/C = GLOB.directory[key]
	if(C && isnewplayer(C.mob))
		var/mob/dead/new_player/invitee = C.mob
		invitee.fortress_invite_notice(party)

/mob/dead/new_player/proc/fortress_invite_notice(datum/fortress_party/party)
	set waitfor = FALSE
	var/answer = tgui_alert(src, "[party.leader] invites you to their party.", "Party invite", list("Accept", "Decline"), FORTRESS_INVITE_TIMEOUT)
	if(QDELETED(party) || !party.invite_open(ckey))
		return
	party.invites -= ckey
	if(answer != "Accept")
		party.tell("[ckey] declined the invite.")
		return
	if(fortress_party_of(ckey))
		to_chat(src, span_warning("You are already in a party."))
		return
	if(length(party.members) >= FORTRESS_PARTY_LIMIT)
		to_chat(src, span_warning("That party is full."))
		return
	party.members += ckey
	party.tell("[ckey] joined the party.")

/mob/dead/new_player/proc/fortress_party_kick()
	var/datum/fortress_party/party = fortress_party_of(ckey)
	if(!party || party.leader != ckey)
		return
	var/key = tgui_input_list(src, "Remove whom from the party?", "Party", party.members - ckey)
	if(!key || party.leader != ckey || !(key in party.members))
		return
	party.remove(key)
	party.tell("[key] was removed from the party.")
	var/client/C = GLOB.directory[key]
	if(C)
		to_chat(C, span_notice("[ckey] removed you from the party."))

/mob/dead/new_player/proc/fortress_party_lead()
	var/datum/fortress_party/party = fortress_party_of(ckey)
	if(!party || party.leader != ckey)
		return
	var/key = tgui_input_list(src, "Who should lead?", "Party", party.members - ckey)
	if(!key || party.leader != ckey || !(key in party.members))
		return
	party.leader = key
	party.tell("[key] now leads the party.")

/// A fortress name: 2 to 32 letters, digits, spaces, ' and -.
/proc/fortress_clean_name(text)
	text = trim(text)
	if(!findtext(text, regex(@"^[A-Za-z0-9 '\-]{2,32}$")))
		return null
	return text

/mob/dead/new_player/proc/fortress_embark()
	var/datum/fortress_party/party = fortress_party_of(ckey)
	if(party && party.leader != ckey)
		to_chat(src, span_warning("Only the party leader can embark."))
		return
	var/datum/fortress_world/fortress_world = fortress_world()
	if(!fortress_world)
		fortress_world_ensure()
		to_chat(src, span_warning("The world is still being made. Try again in a moment."))
		return
	var/list/wants_labels = list("A river" = "river", "Woods" = "wooded", "Mountains to dig into" = "mountain",
		"Calm and benign" = "calm", "Warm" = "warm", "Far from goblins and towers" = "far_from_enemies")
	var/list/wants = list()
	while(length(wants) < length(wants_labels))
		var/list/left = list("Show me sites")
		for(var/label in wants_labels)
			if(!(wants_labels[label] in wants))
				left += label
		var/want = tgui_input_list(src, length(wants) ? "Looking for: [jointext(wants, ", ")]. Anything else?" : "What should the site have?", "Find a site in [fortress_world.name]", left)
		if(!want || QDELETED(src))
			return
		if(want == "Show me sites")
			break
		wants += wants_labels[want]
	var/list/occupied = GLOB.fortress_store.occupied(fortress_world)
	var/list/found = fortress_world.find_sites(wants, occupied)
	if(!length(found))
		to_chat(src, span_warning("No free site in [fortress_world.name] has all of that. Ask for less."))
		return
	var/list/labels = list()
	for(var/i in found)
		var/x = (i - 1) % fortress_world.width + 1
		var/y = round((i - 1) / fortress_world.width) + 1
		labels["([x], [y]) [fortress_world.describe(x, y)]"] = i
	var/label = tgui_input_list(src, "Where will you strike the earth?", "Embark", labels)
	if(!label || QDELETED(src))
		return
	var/picked = labels[label]
	fortress_embark_at((picked - 1) % fortress_world.width + 1, round((picked - 1) / fortress_world.width) + 1)

/// Names the fortress and founds it on a tile of the world (from Find Site or the World Map).
/mob/dead/new_player/proc/fortress_embark_at(tile_x, tile_y)
	var/datum/fortress_party/party = fortress_party_of(ckey)
	if(party && party.leader != ckey)
		to_chat(src, span_warning("Only the party leader can embark."))
		return
	var/datum/fortress_world/fortress_world = fortress_world()
	if(!fortress_world)
		return
	var/first_refusal = fortress_world.embark_refusal(tile_x, tile_y, GLOB.fortress_store.occupied(fortress_world))
	if(first_refusal)
		to_chat(src, span_warning(first_refusal))
		return
	var/name = fortress_clean_name(tgui_input_text(src, "Name the fortress (2 to 32 letters, digits, spaces, ' and -).", "Embark", fortress_world.site_name(), 32, encode = FALSE))
	if(!name || QDELETED(src))
		to_chat(src, span_warning("That name can't be used."))
		return
	var/public = TRUE
	if(GLOB.fortress_store.allow_private)
		public = tgui_alert(src, "Who may join [name]?", "Embark", list("Anyone", "Only players I approve")) != "Only players I approve"
	if(QDELETED(src))
		return
	var/datum/embark_prep_view/prep = new(src, fortress_world, tile_x, tile_y, name, public)
	prep.ui_interact(src)

/// Founds the party's fortress on a tile with an embark plan. Returns TRUE
/// when it was founded.
/mob/dead/new_player/proc/fortress_found(datum/fortress_world/fortress_world, tile_x, tile_y, name, public, datum/embark_plan/plan)
	var/datum/fortress_party/party = fortress_party_of(ckey)
	if(party && party.leader != ckey)
		to_chat(src, span_warning("Only the party leader can embark."))
		return FALSE
	var/list/members = party ? party.members.Copy() : list(ckey)
	if(fortress_world != fortress_world())
		to_chat(src, span_warning("The world changed while you were choosing. Pick your site again."))
		return FALSE
	var/refusal = fortress_world.embark_refusal(tile_x, tile_y, GLOB.fortress_store.occupied(fortress_world))
	if(refusal)
		to_chat(src, span_warning(refusal))
		return FALSE
	var/plan_error = plan.from_list(plan.to_list())
	if(plan_error)
		to_chat(src, span_warning("The wagon can't leave: [plan_error]."))
		return FALSE
	var/result = GLOB.fortress_store.create(name, ckey, members, fortress_world.tile_site(tile_x, tile_y), public, list(tile_x, tile_y), fortress_world.seed, plan.to_list())
	if(istext(result))
		to_chat(src, span_warning(result))
		return FALSE
	var/datum/fortress_record/record = result
	record.waiting |= members
	var/message = "[ckey] embarked for [html_encode(name)]. It is [record.state_text()]; you'll be sent there when it starts."
	if(party)
		party.tell(message)
		qdel(party)
	else
		to_chat(src, span_notice(message))
	return TRUE

/mob/dead/new_player/proc/fortress_board()
	var/datum/fortress_store/store = GLOB.fortress_store
	store.load()
	var/list/labels = list()
	for(var/id in store.records)
		var/datum/fortress_record/record = store.records[id]
		var/access = record.is_member(ckey) ? "yours" : (record.admits(ckey) ? "open" : "private")
		labels["[record.name] - [record.owner], [length(record.members)] dwarves, [access], [record.state_text()]"] = id
	if(!length(labels))
		to_chat(src, span_notice("No fortress has been founded yet. Embark to found the first."))
		return
	var/label = tgui_input_list(src, "Running: [store.running_count()] of [store.max_running].", "Fortress board", sort_list(labels))
	if(!label || QDELETED(src))
		return
	var/datum/fortress_record/record = store.get(labels[label])
	if(!record)
		return
	if(!record.admits(ckey))
		if(tgui_alert(src, "[record.name] is private. Ask [record.owner] to let you in?", "Request access", list("Ask", "Cancel")) != "Ask")
			return
		var/error = store.request_access(record, ckey)
		if(error)
			to_chat(src, span_warning(error))
			return
		to_chat(src, span_notice("You asked to join [html_encode(record.name)]. You'll hear back when [record.owner] answers."))
		var/client/owner = GLOB.directory[record.owner]
		if(owner && isnewplayer(owner.mob))
			var/mob/dead/new_player/owner_mob = owner.mob
			owner_mob.fortress_request_notice(record, ckey)
		else if(owner)
			to_chat(owner, span_notice("[ckey] asks to join [html_encode(record.name)]. Answer from the Fortress menu in the lobby."))
		return
	fortress_join(record)

/mob/dead/new_player/proc/fortress_join(datum/fortress_record/record)
	var/datum/fortress_store/store = GLOB.fortress_store
	if(!record.is_member(ckey))
		record.members |= ckey
		store.save(record)
		store.push_roster(record)
	switch(record.state)
		if(FORTRESS_STATE_RUNNING)
			to_chat(src, span_boldnotice("Sending you to [html_encode(record.name)]."))
			client << link(fortress_server_link(record.slot))
			return
		if(FORTRESS_STATE_PARKED)
			store.wake(record)
	record.waiting |= ckey
	to_chat(src, span_notice("[html_encode(record.name)] is [record.state_text()]. You'll be sent there when it starts."))

/mob/dead/new_player/proc/fortress_manage()
	var/datum/fortress_store/store = GLOB.fortress_store
	var/admin = check_rights_for(client, R_ADMIN)
	var/list/labels = list()
	for(var/id in store.records)
		var/datum/fortress_record/record = store.records[id]
		if(record.owner == ckey || admin)
			labels["[record.name] ([record.owner][length(record.requests) ? ", [length(record.requests)] asking to join" : ""])"] = id
	var/label = tgui_input_list(src, "Which fortress?", "Manage a fortress", sort_list(labels))
	if(!label)
		return
	var/datum/fortress_record/record = store.get(labels[label])
	if(!record || !(record.owner == ckey || check_rights_for(client, R_ADMIN)))
		return
	var/list/options = list()
	if(length(record.requests))
		options += "Answer join requests"
	if(store.allow_private)
		options += record.open_to_all ? "Make it private" : "Make it public"
	options += "Remove a player"
	var/choice = tgui_input_list(src, "[record.name]: [record.is_public() ? "anyone may join" : "only approved players may join"]. [length(record.members)] members.", "Manage a fortress", options)
	if(!choice || !(record.owner == ckey || check_rights_for(client, R_ADMIN)))
		return
	switch(choice)
		if("Answer join requests")
			for(var/key in record.requests.Copy())
				fortress_request_notice(record, key)
		if("Make it private", "Make it public")
			store.set_public(record, choice == "Make it public")
			to_chat(src, span_notice("[html_encode(record.name)] is now [record.is_public() ? "public" : "private"]."))
		if("Remove a player")
			var/list/keys = uniqueList(record.members + record.whitelist + record.requests) - record.owner
			var/key = tgui_input_list(src, "Remove whom from [record.name]? They lose their place on its list.", "Remove a player", sort_list(keys))
			if(key && store.remove_player(record, key))
				to_chat(src, span_notice("Removed [key] from [html_encode(record.name)]."))
				log_admin("[key_name(src)] removed [key] from fortress [record.id] ([record.name]).")

/// The host's controls: how many fortresses may run at once and whether private
/// fortresses are allowed. Saved in the store's hosting.json; the host service reads
/// the limit from the fortresses lifecycle action.
/mob/dead/new_player/proc/fortress_hosting()
	if(!check_rights_for(client, R_SERVER))
		return
	var/datum/fortress_store/store = GLOB.fortress_store
	var/list/queue = store.queue()
	var/summary = "Running [store.running_count()] of [store.max_running]. [length(queue)] waiting. Recommended limit: [isnull(store.recommended) ? "not reported yet" : store.recommended]. Private fortresses: [store.allow_private ? "allowed" : "not allowed"]."
	var/datum/fortress_world/current = fortress_world()
	summary += current ? " World: [current.name] ([current.width]x[current.height], seed [current.seed])." : " The world is being made."
	var/choice = tgui_input_list(src, summary, "Fortress hosting", list("Change the running limit", store.allow_private ? "Stop allowing private fortresses" : "Allow private fortresses", "Make a new world"))
	if(!choice || !check_rights_for(client, R_SERVER))
		return
	if(choice == "Make a new world")
		fortress_new_world_prompt()
		return
	if(choice == "Change the running limit")
		var/value = tgui_input_number(src, "How many fortresses may run at once? Lowering it never stops a running fortress; new starts wait.", "Fortress hosting", store.max_running, 64, 0)
		if(isnull(value) || !check_rights_for(client, R_SERVER))
			return
		store.set_max_running(value)
		log_admin("[key_name(src)] set the running fortress limit to [store.max_running].")
		message_admins("[key_name_admin(src)] set the running fortress limit to [store.max_running].")
		return
	store.set_allow_private(!store.allow_private)
	log_admin("[key_name(src)] [store.allow_private ? "allowed" : "stopped allowing"] private fortresses.")
	message_admins("[key_name_admin(src)] [store.allow_private ? "allowed" : "stopped allowing"] private fortresses.")

/// The host makes the next world. Fortresses already founded keep their own site; the
/// old world is archived and new embarks use the new one.
/mob/dead/new_player/proc/fortress_new_world_prompt()
	if(GLOB.fortress_world_generating)
		to_chat(src, span_warning("A world is being made already."))
		return
	var/list/sizes = list("Pocket (17x17)" = 17, "Smaller (33x33)" = 33, "Small (65x65)" = 65, "Medium (129x129)" = 129, "Large (257x257)" = 257)
	var/size_label = tgui_input_list(src, "How big? Bigger worlds take longer to make, not more memory to run.", "New world", sizes, "Medium (129x129)")
	if(!size_label)
		return
	var/list/levels = list("Very low" = 1, "Low" = 2, "Medium" = 3, "High" = 4, "Very high" = 5)
	var/civ_label = tgui_input_list(src, "How many civilizations?", "New world", levels, "Medium")
	if(!civ_label)
		return
	var/savage_label = tgui_input_list(src, "How savage is the wild?", "New world", levels, "Medium")
	if(!savage_label)
		return
	var/seed = tgui_input_number(src, "World seed (0 picks one at random).", "New world", 0, 999999, 0)
	if(isnull(seed) || !check_rights_for(client, R_SERVER))
		return
	if(tgui_alert(src, "Make a new [size_label] world? New embarks go there; fortresses already founded keep their sites.", "New world", list("Make it", "Cancel")) != "Make it")
		return
	var/datum/world_params/params = new
	params.size = sizes[size_label]
	params.civilizations = levels[civ_label]
	params.savagery = levels[savage_label]
	params.seed = seed
	log_admin("[key_name(src)] started a new world ([params.size]x[params.size], seed [seed || "random"]).")
	message_admins("[key_name_admin(src)] started a new world ([params.size]x[params.size]).")
	fortress_world_archive()
	to_chat(world, span_boldnotice("A new world is being made. Embarking waits until it is ready."))
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(fortress_world_generate_now), params)

#undef FORTRESS_INVITE_TIMEOUT
#undef FORTRESS_PARTY_LIMIT

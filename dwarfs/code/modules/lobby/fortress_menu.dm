// The Fortress Menu: everything a player does in the Fortress Mode lobby, in one window with a
// menu down its left side (tgui/packages/tgui/interfaces/_FortressMenu).
//
// It is a /datum/hub_window (dwarfs/code/modules/fortress/hub_window.dm), like the Fortress
// window in a fortress. Start and Hosting are here; Fortresses is in fortress_roster_ui.dm,
// Embark in embark_prep_ui.dm, World in world/world_map_ui.dm and Adventure in
// adventure/adventure_store_ui.dm. Players in the browser have the same menu: ask for the
// account of who looks at it (account_key()), never for a client's ckey.

/// How long the list of fortresses is kept before it is made again.
#define FORTRESS_LIST_KEPT (2 SECONDS)

/mob/dead/new_player
	/// This player's Fortress Menu. Made when first opened.
	var/tmp/datum/fortress_menu/fortress_menu

/// Every page, by id.
/proc/fortress_menu_pages()
	RETURN_TYPE(/list)
	var/static/list/datum/fortress_menu_page/pages
	if(!pages)
		pages = make_hub_pages(/datum/fortress_menu_page)
	return pages

/// Opens player's Fortress Menu on page_id, or on the page it showed last.
/proc/open_fortress_menu(mob/dead/new_player/player, page_id)
	if(!istype(player) || !fortress_lobby() || !player.account_key())
		return FALSE
	if(!player.fortress_menu)
		player.fortress_menu = new(player)
	if(page_id)
		player.fortress_menu.show_page(player, page_id)
	player.fortress_menu.ui_interact(player)
	return TRUE

/// Something on page_id waits for this player. Their menu opens there, unless they are busy in it.
/mob/dead/new_player/proc/fortress_menu_notice(page_id, text)
	if(fortress_menu && SStgui.get_open_ui(src, fortress_menu))
		fortress_menu.tell(src, text)
		return
	to_chat(src, span_boldnotice(html_encode(text)))
	open_fortress_menu(src, page_id)

/datum/fortress_menu
	parent_type = /datum/hub_window
	page = "start"
	var/mob/dead/new_player/viewer
	/// The id of the fortress whose own page is open.
	var/selected
	/// The World page's picked tile and found sites.
	var/datum/world_map_view/map
	/// The wagon being packed, once a site is chosen.
	var/datum/embark_prep/prep
	/// A site is being looked for (quick_start()).
	var/starting = FALSE
	/// The Adventure page's adventurer and map.
	var/datum/adventurer_draft/adventurer
	var/datum/adventure_map/journey

/datum/fortress_menu/New(mob/dead/new_player/viewer)
	src.viewer = viewer

/datum/fortress_menu/Destroy()
	. = ..()
	viewer = null
	map = null
	prep = null
	adventurer = null
	journey = null
	terrain_sent = null

/datum/fortress_menu/pages()
	return fortress_menu_pages()

/datum/fortress_menu/may_see(mob/user, page_id)
	switch(page_id)
		if("embark")
			return !!prep
		if("hosting")
			return is_host()
	return ..()

/// The account of who looks at the menu.
/datum/fortress_menu/proc/me()
	return viewer?.account_key()

/datum/fortress_menu/proc/is_host()
	return viewer?.client && check_rights_for(viewer.client, R_SERVER) ? TRUE : FALSE

/datum/fortress_menu/ui_state(mob/user)
	return GLOB.always_state

/datum/fortress_menu/ui_status(mob/user, datum/ui_state/state)
	return user == viewer && isnewplayer(user) ? UI_INTERACTIVE : UI_CLOSE

/datum/fortress_menu/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_FortressMenu", "Fortress Menu")
		ui.open()
		ui.set_autoupdate(TRUE)

/datum/fortress_menu/may_act(mob/user)
	return user && user == viewer && fortress_lobby()

/datum/fortress_menu/ui_data(mob/user)
	if(!may_see(user, page)) // the wagon left, or the host's rights did
		show_page(user, "start")
	return ..()

/datum/fortress_menu/hub_data(mob/user)
	var/datum/fortress_store/store = GLOB.fortress_store
	var/key = me()
	var/list/waiting = list()
	for(var/id in store.records)
		var/datum/fortress_record/record = store.records[id]
		if(key in record.waiting)
			waiting += list(list("id" = id, "name" = record.name, "state" = record.state_text()))
	var/list/badges = list()
	var/calls = length(party_invites()) + length(join_requests())
	if(calls)
		badges["start"] = list("count" = calls, "urgent" = TRUE)
	if(store.adventure_waiting_on(key))
		badges["adventure"] = list("count" = 1, "urgent" = TRUE)
	return ..() + list(
		"world" = fortress_world()?.name,
		"running" = store.running_count(),
		"most" = store.max_running,
		"packing" = prep?.fortress_name,
		"host" = is_host(),
		"waiting" = waiting,
		"badges" = badges,
	)

/// The invites to a party this player hasn't answered, as list("key", "name") of who leads it.
/datum/fortress_menu/proc/party_invites()
	. = list()
	var/key = me()
	for(var/datum/fortress_party/party as anything in GLOB.fortress_parties)
		if(party.invite_open(key))
			. += list(list("key" = party.leader, "name" = shown_account(party.leader)))

/// Who asks to join a fortress this player leads.
/datum/fortress_menu/proc/join_requests()
	. = list()
	for(var/datum/fortress_record/record as anything in GLOB.fortress_store.owned_by(me()))
		for(var/key in record.requests)
			. += list(list("id" = record.id, "fortress" = record.name, "key" = key, "name" = shown_account(key)))

/// Every fortress and adventure, the player's own first, then the running ones.
/datum/fortress_menu/proc/fortress_list()
	. = kept_data("fortresses", FORTRESS_LIST_KEPT)
	if(.)
		return
	var/datum/fortress_store/store = GLOB.fortress_store
	store.load()
	var/key = me()
	var/list/rows = list()
	for(var/id in store.records)
		rows += list(store.list_row(store.records[id], key))
	return keep_data("fortresses", sortTim(rows, GLOBAL_PROC_REF(cmp_fortress_rows)))

/proc/cmp_fortress_rows(list/a, list/b)
	if(a["member"] != b["member"])
		return b["member"] - a["member"]
	if(a["running"] != b["running"])
		return b["running"] - a["running"]
	return sorttext(b["name"], a["name"])

/// One fortress in the list, as key sees it.
/datum/fortress_store/proc/list_row(datum/fortress_record/record, key)
	var/action = "ask"
	var/refusal
	if(seems_fallen(record))
		action = "reclaim"
	else if(record.on_the_road() && record.is_member(key))
		action = record.adventure_may_lead(key) ? "travel" : "road"
	else if(key in record.waiting)
		action = "waiting"
	else if(record.is_banned(key))
		action = "none"
	else if(record.admits(key))
		action = "go"
		refusal = join_refusal(record, key)
	else if(key in record.requests)
		action = "asked"
	var/list/adventure = record.adventure
	return list(
		"id" = record.id,
		"name" = record.name,
		"owner" = shown_account(record.owner),
		"mine" = record.owner == key ? TRUE : FALSE,
		"member" = record.is_member(key) || (key in record.whitelist) ? TRUE : FALSE,
		"players" = length(adventure ? adventure["party"] : record.members),
		"state" = record.state_text(),
		"running" = record.state == FORTRESS_STATE_RUNNING ? TRUE : FALSE,
		"private" = !record.is_public(),
		"fallen" = action == "reclaim",
		"place" = adventure ? (record.on_the_road() ? "on the road" : adventure["place"]["name"]) : null,
		"action" = action,
		"refusal" = refusal,
	)

/datum/fortress_record
	/// Whether it had fallen when its save was last looked at, and until when that is taken for true.
	var/tmp/fallen_seen = FALSE
	var/tmp/fallen_until = 0

/// is_fallen() for lists: it reads the save at most every ten seconds.
/datum/fortress_store/proc/seems_fallen(datum/fortress_record/record)
	if(world.time >= record.fallen_until)
		record.fallen_seen = is_fallen(record)
		record.fallen_until = world.time + 10 SECONDS
	return record.fallen_seen

/datum/fortress_menu_page
	parent_type = /datum/hub_page

// ---- Start -----------------------------------------------------------------------

/datum/fortress_menu_page/start
	id = "start"

/datum/fortress_menu_page/start/page_data(datum/fortress_menu/window, mob/dead/new_player/user)
	var/key = window.me()
	var/list/lobby = list()
	var/list/players = lobby_players()
	var/datum/fortress_party/party = fortress_party_of(key)
	for(var/other in sort_list(assoc_to_keys(players)))
		if(other != key && !(other in party?.members) && !party?.invite_open(other))
			lobby += list(list("key" = other, "name" = shown_account(other), "taken" = fortress_in_company(other)))
	var/list/own = list()
	for(var/list/row in window.fortress_list())
		if(row["member"])
			own += list(row)
	return list(
		"party" = fortress_party_data(key),
		"invites" = window.party_invites(),
		"requests" = window.join_requests(),
		"lobby" = lobby,
		"fortresses" = own,
		"found_refusal" = user.embark_refusal(),
	)

/// Founds a fortress on a good site with the balanced wagon, for whoever wants to play at once.
/// Returns null, or why not.
/datum/fortress_menu/proc/quick_start(mob/dead/new_player/user)
	var/refusal = user.embark_refusal()
	if(refusal)
		return refusal
	var/datum/fortress_world/world_now = fortress_world()
	if(!world_now)
		fortress_world_ensure()
		return "The world is still being made. Try again in a moment."
	if(starting)
		return "Your fortress is on its way."
	starting = TRUE
	var/site = world_now.easy_site(GLOB.fortress_store.occupied(world_now))
	starting = FALSE
	if(QDELETED(src) || QDELETED(user))
		return null
	if(!site)
		return "No good free site is left in [world_now.name]. Join a fortress, or choose a place yourself."
	var/datum/embark_plan/plan = new
	plan.budget = world_now.embark_points()
	plan.play_now()
	. = user.fortress_found(world_now, (site - 1) % world_now.width + 1, round((site - 1) / world_now.width) + 1, world_now.site_name(), TRUE, plan)
	if(!.)
		prep = null

/datum/fortress_menu_page/start/page_act(datum/fortress_menu/window, mob/dead/new_player/user, action, list/params)
	var/key = "[params["key"]]"
	var/error
	window.note = null // it may be the invite or the wish to join that is answered now
	switch(action)
		if("quick_start")
			error = window.quick_start(user)
		if("party_invite")
			error = user.party_invite(key)
			if(!error)
				window.tell(user, "You invited [shown_account(key)].")
		if("party_uninvite")
			error = user.party_uninvite(key)
		if("party_answer")
			error = user.party_answer(key, params["accept"] ? TRUE : FALSE)
		if("party_remove")
			error = user.party_remove(key)
		if("party_lead")
			error = user.party_hand_over(key)
		if("party_leave")
			error = user.party_leave()
		if("request_answer")
			var/datum/fortress_record/record = GLOB.fortress_store.get(params["id"])
			if(!record || record.owner != window.me())
				return FALSE
			return GLOB.fortress_store.answer_and_tell(record, key, params["accept"] ? TRUE : FALSE, window.me())
		else
			return window.fortress_act(user, action, params)
	if(error)
		window.tell(user, error, FALSE)
	return TRUE

// ---- Hosting ---------------------------------------------------------------------

/// The host's controls: how many fortresses may run at once, whether private fortresses are
/// allowed, and the next world (World Designer). Saved in the store's hosting.json; the host
/// service reads the limit from the fortresses lifecycle action.
/datum/fortress_menu_page/hosting
	id = "hosting"

/datum/fortress_menu_page/hosting/page_data(datum/fortress_menu/window, mob/dead/new_player/user)
	var/datum/fortress_store/store = GLOB.fortress_store
	var/datum/fortress_world/current = fortress_world()
	var/list/line = list()
	for(var/datum/fortress_record/record as anything in store.queue())
		line += list(list("id" = record.id, "name" = record.name, "players" = length(record.waiting)))
	return list(
		"recommended" = store.recommended,
		"line" = line,
		"allow_private" = store.allow_private,
		"world_now" = current ? list("name" = current.name, "width" = current.width, "height" = current.height, "seed" = current.seed) : null,
	)

/datum/fortress_menu_page/hosting/page_act(datum/fortress_menu/window, mob/dead/new_player/user, action, list/params)
	if(!window.is_host())
		return FALSE
	var/datum/fortress_store/store = GLOB.fortress_store
	switch(action)
		if("limit")
			var/value = params["value"]
			if(!isnum(value) || round(value) == store.max_running)
				return FALSE
			store.set_max_running(value)
			log_admin("[key_name(user)] set the running fortress limit to [store.max_running].")
			message_admins("[key_name_admin(user)] set the running fortress limit to [store.max_running].")
			return TRUE
		if("private")
			store.set_allow_private(params["value"] ? TRUE : FALSE)
			log_admin("[key_name(user)] [store.allow_private ? "allowed" : "stopped allowing"] private fortresses.")
			message_admins("[key_name_admin(user)] [store.allow_private ? "allowed" : "stopped allowing"] private fortresses.")
			return TRUE
		if("designer")
			user.world_designer()
			return TRUE
	return window.fortress_act(user, action, params)

#undef FORTRESS_LIST_KEPT

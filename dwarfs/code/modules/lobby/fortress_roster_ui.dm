// The Fortresses page of the Fortress Menu: every fortress and adventure of this lobby, and
// a page of its own for the picked one.
//
// Anybody may go to a public fortress, ask to join a private one, set out to reclaim a fallen
// one and read any chronicle. Whoever belongs to a fortress or is invited to it also sees who
// lives there and when they were last seen. The leader and admins manage it from here; a member
// can leave, and choose whether their dwarf works under the dwarf AI while they are away.
// Admins can also shut a fortress down, update it and delete it (fortress_admin.dm).

/// How long a picked fortress's chronicle is kept before its save is read again.
#define CHRONICLE_KEPT (20 SECONDS)

/datum/fortress_menu/proc/is_admin()
	if(viewer?.client)
		return check_rights_for(viewer.client, R_ADMIN) ? TRUE : FALSE
	var/key = me()
	return key && ps13_agent_is_admin(key) ? TRUE : FALSE

/// May the viewer see who belongs to this fortress?
/datum/fortress_menu/proc/can_see(datum/fortress_record/record)
	var/key = me()
	return record.is_member(key) || (key in record.whitelist) || is_admin()

/// May the viewer change who belongs to this fortress?
/datum/fortress_menu/proc/can_manage(datum/fortress_record/record)
	return record.owner == me() || is_admin()

/datum/fortress_menu_page/fortresses
	id = "fortresses"

/datum/fortress_menu_page/fortresses/page_data(datum/fortress_menu/window, mob/dead/new_player/user)
	var/datum/fortress_record/record = GLOB.fortress_store.get(window.selected)
	if(!record)
		return list("fortresses" = window.fortress_list(), "fortress" = null)
	return list("fortress" = window.fortress_data(record))

/datum/fortress_menu_page/fortresses/page_act(datum/fortress_menu/window, mob/dead/new_player/user, action, list/params)
	if(action == "select")
		window.selected = istext(params["id"]) ? params["id"] : null
		return TRUE
	return window.fortress_act(user, action, params)

/// Everything the page of one fortress shows.
/datum/fortress_menu/proc/fortress_data(datum/fortress_record/record)
	var/datum/fortress_store/store = GLOB.fortress_store
	var/list/saved = kept_data("saved [record.id]", CHRONICLE_KEPT) || keep_data("saved [record.id]", store.saved_state(record))
	. = store.list_row(record, me())
	.["chronicle"] = saved["chronicle"]
	if(!can_see(record))
		return
	var/today = fortress_today()
	var/list/here = lobby_players()
	var/list/members = list()
	for(var/key in uniqueList(list(record.owner) + record.members))
		var/seen = record.last_seen(key)
		members += list(list("key" = key, "name" = shown_account(key), "you" = key == me(), "leader" = key == record.owner,
			"online" = GLOB.directory[key] || here[key] ? TRUE : FALSE,
			"days" = seen ? today - seen : null, "visits" = record.visits(key), "works" = !(key in record.ai_rest)))
	.["roster"] = list(
		"manage" = can_manage(record) ? TRUE : FALSE,
		"admin" = is_admin() && viewer.client ? TRUE : FALSE,
		"allow_private" = store.allow_private && !record.adventure,
		"away_days" = FORTRESS_LEADER_AWAY_DAYS,
		"status" = record.state,
		"stopping" = record.stopping(),
		"updating" = record.updating(),
		"open_to_all" = record.open_to_all,
		"leader_only" = record.leader_only,
		"ai_work" = record.ai_work,
		"members" = members,
		"invited" = named_accounts(record.whitelist - record.members - record.owner),
		"requests" = named_accounts(record.requests),
		"banned" = named_accounts(record.banned),
	)

/// Account keys as list("key", "name", "when") for the menu. keys may map each to when it was put there.
/proc/named_accounts(list/keys)
	. = list()
	for(var/key in keys)
		. += list(list("key" = key, "name" = shown_account(key), "when" = keys[key]))

/// What can be done with a fortress, from the Start page and from its own page.
/datum/fortress_menu/proc/fortress_act(mob/dead/new_player/user, action, list/params)
	var/datum/fortress_store/store = GLOB.fortress_store
	var/datum/fortress_record/record = store.get(params["id"])
	if(!record || record.deleted)
		return FALSE
	var/me = me()
	var/key = normalize_fortress_account_key("[params["key"]]")
	switch(action)
		if("open")
			selected = record.id
			return show_page(user, "fortresses")
		if("go")
			user.fortress_join(record)
			return TRUE
		if("stop_waiting")
			record.waiting -= me
			ps13_discord_mark_waiting(me, null)
			return TRUE
		if("ask")
			return report(user, user.fortress_ask(record), "You asked to join [record.name]. You'll hear back when [shown_account(record.owner)] answers.")
		if("reclaim")
			return report(user, user.fortress_reclaim(record))
		if("leave")
			if(me == record.owner)
				return report(user, "Hand over the lead before you leave [record.name].")
			if(!store.remove_player(record, me))
				return FALSE
			return report(user, null, "You left [record.name].")
		if("dwarf_works")
			// Members choose for their own dwarf; the leader and admins for anyone's.
			if(key != me && !can_manage(record))
				return FALSE
			return store.set_dwarf_works(record, key, params["value"] ? TRUE : FALSE)
		if("shut_down", "update", "delete")
			return admin_act(action, record)
	if(!can_manage(record))
		return FALSE
	. = manage_act(user, action, params["value"] ? TRUE : FALSE, record, key)
	if(. && me != record.owner && action != "invite")
		log_admin("[key_name(user)] used the leader's controls of fortress [record.id] ([record.name]) as an admin: [action] [key].")

/// What only the leader and admins do.
/datum/fortress_menu/proc/manage_act(mob/dead/new_player/user, action, value, datum/fortress_record/record, key)
	var/datum/fortress_store/store = GLOB.fortress_store
	switch(action)
		if("invite")
			return report(user, store.invite(record, key, me()), "You invited [shown_account(key)] to [record.name].")
		if("approve", "reject")
			return store.answer_and_tell(record, key, action == "approve", me())
		if("remove")
			return store.remove_player(record, key)
		if("ban")
			return report(user, store.ban(record, key))
		if("unban")
			return store.unban(record, key)
		if("lead")
			if(!store.may_take_lead(record, key))
				return report(user, "[shown_account(key)] already leads as many as one player may.")
			if(!store.hand_over(record, key))
				return FALSE
			tell_account(key, span_boldnotice("You now lead [html_encode(record.name)]."))
		if("public")
			store.set_public(record, value)
		if("leader_only")
			store.set_leader_only(record, value)
		if("ai_work")
			store.set_ai_work(record, value)
		else
			return FALSE
	return TRUE

/// Says what is wrong, or that it went well. Always TRUE, so that the page is drawn again.
/datum/fortress_menu/proc/report(mob/user, error, done)
	if(error)
		tell(user, error, FALSE)
	else if(done)
		tell(user, done)
	return TRUE

#undef CHRONICLE_KEPT

// The Fortress Roster window (tgui "_FortressRoster") in the Fortress Mode lobby.
// Lists the fortresses a player belongs to or may join by invite (every fortress for
// admins), and for the picked one shows its members with when they were last seen,
// the whitelist, join requests and bans. The leader and admins manage it from here;
// a member can leave or go to it, and choose whether their dwarf works under the
// dwarf AI while they are away. Admins can also shut a fortress down, update it and
// delete it (fortress_admin.dm).

/mob/dead/new_player/proc/fortress_roster(id)
	var/datum/fortress_roster_view/view = new(src)
	view.selected = id
	view.ui_interact(src)

/datum/fortress_roster_view
	var/mob/dead/new_player/viewer
	var/selected

/datum/fortress_roster_view/New(mob/dead/new_player/viewer)
	src.viewer = viewer

/datum/fortress_roster_view/ui_state(mob/user)
	return GLOB.always_state

/datum/fortress_roster_view/ui_status(mob/user, datum/ui_state/state)
	return user == viewer && isnewplayer(user) ? UI_INTERACTIVE : UI_CLOSE

/datum/fortress_roster_view/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(user, src, "_FortressRoster", "Fortress Roster")
		ui.open()

/datum/fortress_roster_view/ui_close(mob/user)
	qdel(src)

/datum/fortress_roster_view/Destroy()
	viewer = null
	return ..()

/datum/fortress_roster_view/proc/is_admin()
	return viewer?.client && check_rights_for(viewer.client, R_ADMIN)

/// May the viewer see this fortress's roster?
/datum/fortress_roster_view/proc/can_see(datum/fortress_record/record)
	var/key = viewer?.ckey
	return is_admin() || record.is_member(key) || (key in record.whitelist)

/// May the viewer change this fortress's roster?
/datum/fortress_roster_view/proc/can_manage(datum/fortress_record/record)
	return is_admin() || record.owner == viewer?.ckey

/datum/fortress_roster_view/proc/selected_record()
	RETURN_TYPE(/datum/fortress_record)
	var/datum/fortress_record/record = GLOB.fortress_store.get(selected)
	return record && can_see(record) ? record : null

/datum/fortress_roster_view/ui_data(mob/user)
	var/datum/fortress_store/store = GLOB.fortress_store
	store.load()
	var/list/fortresses = list()
	for(var/id in store.records)
		var/datum/fortress_record/record = store.records[id]
		if(!can_see(record))
			continue
		fortresses += list(list("id" = id, "name" = record.name, "owner" = record.owner, "state" = record.state_text(),
			"requests" = length(record.requests), "yours" = record.owner == viewer.ckey))
	var/list/data = list(
		"fortresses" = fortresses,
		"admin" = is_admin(),
		"allow_private" = store.allow_private,
		"away_days" = FORTRESS_LEADER_AWAY_DAYS,
		"me" = viewer.ckey)
	var/datum/fortress_record/record = selected_record()
	if(!record)
		return data
	var/today = fortress_today()
	var/list/members = list()
	for(var/key in uniqueList(list(record.owner) + record.members))
		var/seen = record.last_seen(key)
		members += list(list("key" = key, "leader" = key == record.owner, "online" = !!GLOB.directory[key],
			"days" = seen ? today - seen : null, "visits" = record.visits(key), "works" = !(key in record.ai_rest)))
	var/list/requests = list()
	for(var/key in record.requests)
		requests += list(list("key" = key, "when" = record.requests[key]))
	var/list/bans = list()
	for(var/key in record.banned)
		bans += list(list("key" = key, "when" = record.banned[key]))
	data["fortress"] = list(
		"id" = record.id,
		"name" = record.name,
		"owner" = record.owner,
		"state" = record.state_text(),
		"status" = record.state,
		"stopping" = record.stopping(),
		"updating" = record.updating(),
		"public" = record.is_public(),
		"open_to_all" = record.open_to_all,
		"leader_only" = record.leader_only,
		"ai_work" = record.ai_work,
		"members" = members,
		"whitelist" = record.whitelist - record.members - record.owner,
		"requests" = requests,
		"banned" = bans,
		"can_manage" = can_manage(record),
		"can_join" = record.admits(viewer.ckey),
		"wake_refusal" = record.state == FORTRESS_STATE_PARKED ? record.wake_refusal(viewer.ckey) : null)
	return data

/datum/fortress_roster_view/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	var/datum/fortress_store/store = GLOB.fortress_store
	if(action == "select")
		selected = params["id"]
		return TRUE
	var/datum/fortress_record/record = selected_record()
	if(!record)
		return FALSE
	if(action == "shut_down" || action == "update" || action == "delete")
		return admin_act(action, record)
	var/key = normalize_fortress_account_key("[params["key"]]")
	switch(action)
		if("join")
			INVOKE_ASYNC(viewer, TYPE_PROC_REF(/mob/dead/new_player, fortress_join), record)
			return TRUE
		if("leave")
			if(viewer.ckey == record.owner)
				to_chat(viewer, span_warning("Hand over the lead before you leave [html_encode(record.name)]."))
				return FALSE
			if(store.remove_player(record, viewer.ckey))
				to_chat(viewer, span_notice("You left [html_encode(record.name)]."))
			return TRUE
		if("dwarf_works")
			// Members choose for their own dwarf; the leader and admins for anyone's.
			if(key != viewer.ckey && !can_manage(record))
				return FALSE
			return store.set_dwarf_works(record, key, params["value"] ? TRUE : FALSE)
	if(!can_manage(record))
		return FALSE
	var/admin_note = viewer.ckey == record.owner ? "" : " (admin)"
	switch(action)
		if("invite")
			INVOKE_ASYNC(src, PROC_REF(invite_prompt), record)
			return TRUE
		if("approve", "reject")
			if(!store.answer_request(record, key, action == "approve"))
				return FALSE
			var/client/C = GLOB.directory[key]
			if(C)
				to_chat(C, span_notice("[viewer.ckey] [action == "approve" ? "approved" : "rejected"] your request to join [html_encode(record.name)]."))
			return TRUE
		if("remove")
			if(store.remove_player(record, key))
				log_admin("[key_name(viewer)] removed [key] from fortress [record.id] ([record.name])[admin_note].")
			return TRUE
		if("ban")
			var/error = store.ban(record, key)
			if(error)
				to_chat(viewer, span_warning(html_encode(error)))
				return FALSE
			log_admin("[key_name(viewer)] banned [key] from fortress [record.id] ([record.name])[admin_note].")
			return TRUE
		if("unban")
			if(store.unban(record, key))
				log_admin("[key_name(viewer)] lifted [key]'s ban from fortress [record.id] ([record.name])[admin_note].")
			return TRUE
		if("lead")
			if(store.at_lead_limit(key))
				to_chat(viewer, span_warning("[key] already leads as many fortresses as one player may."))
				return FALSE
			if(!store.hand_over(record, key))
				return FALSE
			log_admin("[key_name(viewer)] made [key] the leader of fortress [record.id] ([record.name])[admin_note].")
			var/client/C = GLOB.directory[key]
			if(C)
				to_chat(C, span_boldnotice("You now lead [html_encode(record.name)]."))
			return TRUE
		if("public")
			store.set_public(record, params["value"] ? TRUE : FALSE)
			return TRUE
		if("leader_only")
			store.set_leader_only(record, params["value"] ? TRUE : FALSE)
			return TRUE
		if("ai_work")
			store.set_ai_work(record, params["value"] ? TRUE : FALSE)
			return TRUE
	return FALSE

/datum/fortress_roster_view/proc/invite_prompt(datum/fortress_record/record)
	var/key = tgui_input_text(viewer, "Invite whom to [record.name]? Type their ckey.", "Invite a player", "", 32, encode = FALSE)
	if(!key || QDELETED(src) || QDELETED(viewer) || !can_manage(record))
		return
	var/error = GLOB.fortress_store.invite(record, key, viewer.ckey)
	if(error)
		to_chat(viewer, span_warning(html_encode(error)))
	else
		to_chat(viewer, span_notice("Invited [html_encode(normalize_fortress_account_key(key))] to [html_encode(record.name)]."))
	SStgui.update_uis(src)

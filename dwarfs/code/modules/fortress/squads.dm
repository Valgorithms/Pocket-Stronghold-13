// Squads (audit row "Squads and military"), after Dwarf Fortress's military screen.
//
// The militia commander (a position from the start, appointed by the leader; the
// leader commands while nobody holds it) raises squads: one per title rank, up to
// SQUAD_MAX_MEMBERS dwarves each. The commander names a squad, picks its members and
// its captain, and sets its uniform from what the commander is wearing.
//
// The commander or a squad's captain gives the squad orders:
// - Station: hold the spot where the one giving the order stands.
// - Call to arms: every member drops what they are doing and comes to that spot.
// Members get an arrow on their screen pointing at the spot until the order is
// cleared, and the Squads window (IC tab) shows how far it is.
//
// A member wearing every piece of the squad's uniform with a weapon in hand counts
// double toward the fortress's strength when a civilization weighs a tribute demand.
// Squads, members, uniforms and orders are saved with the fortress.

#define SQUAD_MAX_MEMBERS 10
#define SQUAD_MAX_NAME 32

/datum/squad
	var/id
	var/name
	var/captain_key
	/// Member key to name.
	var/list/members = list()
	/// Uniform item paths, in the order they were set.
	var/list/uniform = list()
	var/order = SQUAD_ORDER_NONE
	/// list(x, y, z) of the order's spot.
	var/list/order_spot
	/// The storey of the order's spot.
	var/order_storey = 0

/datum/squad/proc/order_turf()
	return length(order_spot) == 3 ? locate(order_spot[1], order_spot[2], order_spot[3]) : null

/datum/fortress_state
	/// Squad id to /datum/squad.
	var/list/squads = list()
	var/next_squad_id = 1

/datum/fortress_state/proc/is_commander(mob/M)
	if(!M)
		return FALSE
	var/mob/living/commander = position_holder(FORTRESS_POSITION_COMMANDER)
	if(commander)
		if(holds_position(M, FORTRESS_POSITION_COMMANDER))
			return TRUE
		return fortress_position_is_npc(commander) && is_leader(M)
	return is_leader(M)

/datum/fortress_state/proc/max_squads()
	return title

/// The squad a dwarf belongs to, or null.
/datum/fortress_state/proc/squad_of(mob/M)
	var/key = fortress_member_key(M)
	for(var/id in squads)
		var/datum/squad/S = squads[id]
		if(key in S.members)
			return S
	return null

/// TRUE when M may order squad S: the commander, or S's captain.
/datum/fortress_state/proc/can_order_squad(mob/M, datum/squad/S)
	return S && (is_commander(M) || (S.captain_key && S.captain_key == fortress_member_key(M)))

/datum/fortress_state/proc/create_squad(mob/user, name)
	if(!is_commander(user))
		return null
	if(length(squads) >= max_squads())
		to_chat(user, span_warning("The fortress can only keep [max_squads()] squads at its title."))
		return null
	var/datum/squad/S = new
	S.id = "[next_squad_id++]"
	name = copytext(trim(strip_html_simple("[name]", SQUAD_MAX_NAME)), 1, SQUAD_MAX_NAME)
	S.name = length(name) ? name : "Squad [S.id]"
	squads[S.id] = S
	add_chronicle("[user.real_name] raised the squad [S.name].")
	return S

/datum/fortress_state/proc/disband_squad(mob/user, datum/squad/S)
	if(!S || !is_commander(user))
		return FALSE
	for(var/key in S.members.Copy())
		remove_squad_member(S, key, TRUE)
	squads -= S.id
	add_chronicle("The squad [S.name] was disbanded.")
	qdel(S)
	return TRUE

/datum/fortress_state/proc/add_squad_member(mob/user, datum/squad/S, mob/living/M)
	if(!S || !M || M.stat == DEAD || !is_commander(user))
		return FALSE
	if(squad_of(M))
		to_chat(user, span_warning("[M.real_name] is already in a squad."))
		return FALSE
	if(length(S.members) >= SQUAD_MAX_MEMBERS)
		to_chat(user, span_warning("[S.name] is full."))
		return FALSE
	S.members[fortress_member_key(M)] = M.real_name
	to_chat(M, span_boldnotice("You have joined the squad [S.name]. Open Squads (IC tab) for its orders and uniform."))
	update_order_alert(M, S)
	return TRUE

/// Takes a member out of a squad. quiet skips the message.
/datum/fortress_state/proc/remove_squad_member(datum/squad/S, key, quiet = FALSE)
	if(!S || !(key in S.members))
		return FALSE
	S.members -= key
	if(S.captain_key == key)
		S.captain_key = null
	var/mob/living/M = dwarf_by_key(key)
	if(M)
		M.clear_alert("squad_order")
		if(!quiet)
			to_chat(M, span_notice("You are no longer in the squad [S.name]."))
	return TRUE

/datum/fortress_state/proc/set_squad_captain(mob/user, datum/squad/S, key)
	if(!S || !is_commander(user) || (key && !(key in S.members)))
		return FALSE
	S.captain_key = key
	var/mob/living/M = key ? dwarf_by_key(key) : null
	if(M)
		to_chat(M, span_boldnotice("You are now the captain of [S.name]. You can give it orders from Squads."))
	return TRUE

/// A dwarf's fortress key changed (a player claimed an unclaimed dwarf): its squad
/// place follows it.
/datum/fortress_state/proc/rekey_squad_member(old_key, new_key)
	if(!old_key || !new_key || old_key == new_key)
		return
	for(var/id in squads)
		var/datum/squad/S = squads[id]
		if(!(old_key in S.members))
			continue
		var/name = S.members[old_key]
		S.members -= old_key
		S.members[new_key] = name
		if(S.captain_key == old_key)
			S.captain_key = new_key

/// The commander sets a squad's uniform from what they are wearing.
/datum/fortress_state/proc/set_squad_uniform(mob/living/carbon/human/user, datum/squad/S)
	if(!S || !is_commander(user))
		return FALSE
	S.uniform = list()
	for(var/obj/item/I in user.get_equipped_items(FALSE))
		S.uniform += I.type
	to_chat(user, span_notice("[S.name]'s uniform is now what you are wearing ([length(S.uniform)] pieces)."))
	return TRUE

/// Uniform pieces a dwarf is missing.
/datum/fortress_state/proc/missing_uniform(mob/living/carbon/human/H, datum/squad/S)
	. = list()
	var/list/worn = H.get_equipped_items(FALSE)
	for(var/path in S.uniform)
		var/found = FALSE
		for(var/obj/item/I in worn)
			if(istype(I, path))
				found = TRUE
				break
		if(!found)
			. += path

/// A member in full uniform with a weapon.
/datum/fortress_state/proc/is_ready_soldier(mob/living/carbon/human/H)
	var/datum/squad/S = squad_of(H)
	return S && H.stat != DEAD && dwarf_is_armed(H) && !length(missing_uniform(H, S))

/datum/fortress_state/proc/order_squad(mob/user, datum/squad/S, order)
	if(!can_order_squad(user, S) || !(order in list(SQUAD_ORDER_NONE, SQUAD_ORDER_STATION, SQUAD_ORDER_ARMS)))
		return FALSE
	var/turf/T = get_turf(user)
	if(order != SQUAD_ORDER_NONE && !T)
		return FALSE
	S.order = order
	S.order_spot = order == SQUAD_ORDER_NONE ? null : list(T.x, T.y, T.z)
	S.order_storey = order == SQUAD_ORDER_NONE ? 0 : storey_of(user)
	for(var/key in S.members)
		var/mob/living/M = dwarf_by_key(key)
		if(!M)
			continue
		update_order_alert(M, S)
		switch(order)
			if(SQUAD_ORDER_NONE)
				to_chat(M, span_notice("[user.real_name] has stood [S.name] down."))
			if(SQUAD_ORDER_STATION)
				to_chat(M, span_boldnotice("[user.real_name] orders [S.name] to hold a station. Follow the arrow."))
			if(SQUAD_ORDER_ARMS)
				to_chat(M, span_userdanger("[user.real_name] calls [S.name] to arms! Follow the arrow."))
				M.playsound_local(get_turf(M), 'sound/misc/notice1.ogg', 50, FALSE)
	if(order == SQUAD_ORDER_ARMS)
		add_chronicle("[user.real_name] called [S.name] to arms.")
	return TRUE

/// Shows or clears a member's arrow to the squad's order.
/datum/fortress_state/proc/update_order_alert(mob/living/M, datum/squad/S)
	var/turf/T = S.order_turf()
	if(!T || S.order == SQUAD_ORDER_NONE)
		M.clear_alert("squad_order")
		return
	var/atom/movable/screen/alert/kingsense/squad/A = M.throw_alert("squad_order", /atom/movable/screen/alert/kingsense/squad)
	A?.king = T

/// Every half minute: drops members who died or left the fortress for good.
/datum/fortress_state/proc/check_squads()
	for(var/id in squads)
		var/datum/squad/S = squads[id]
		for(var/key in S.members.Copy())
			var/mob/living/M = dwarf_by_key(key)
			if(!M && !is_fortress_member_key(key))
				remove_squad_member(S, key, TRUE)

/// TRUE while a key may still come back to a dwarf (asleep, or between rounds).
/datum/fortress_state/proc/is_fortress_member_key(key)
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(fortress_member_key(H) == key)
			return H.stat != DEAD
	return TRUE

/// "12 tiles north-east", "2 storeys down", or "2 levels down" from M to T.
/proc/squad_direction_text(mob/M, turf/T, target_storey = 0)
	var/turf/here = get_turf(M)
	if(!here || !T)
		return "unknown"
	if(here.z != T.z)
		var/levels = abs(here.z - T.z)
		return "[levels] level[levels == 1 ? "" : "s"] [T.z > here.z ? "up" : "down"]"
	var/my_storey = storey_of(M)
	var/distance = get_dist(here, T)
	if(my_storey != target_storey)
		var/diff = abs(target_storey - my_storey)
		var/vertical = "[diff] storey[diff == 1 ? "" : "s"] [target_storey > my_storey ? "up" : "down"]"
		return distance ? "[distance] tiles [dir2text(get_dir(here, T))], [vertical]" : vertical
	if(!distance)
		return "here"
	return "[distance] tiles [dir2text(get_dir(here, T))]"

/atom/movable/screen/alert/kingsense/squad
	name = "Squad orders"
	desc = "Where your squad is ordered to go."

// ---- saving ------------------------------------------------------------------

/datum/fortress_state/proc/squads_save_record(list/record)
	var/list/squad_records = list()
	for(var/id in squads)
		var/datum/squad/S = squads[id]
		var/list/uniform = list()
		for(var/path in S.uniform)
			uniform += "[path]"
		squad_records += list(list("id" = S.id, "name" = S.name, "captain_key" = S.captain_key, "members" = S.members.Copy(), "uniform" = uniform, "order" = S.order, "order_spot" = S.order_spot ? S.order_spot.Copy() : null, "order_storey" = S.order_storey))
	record["squads"] = squad_records
	record["next_squad_id"] = next_squad_id
	return record

/datum/fortress_state/proc/squads_load_record(list/record)
	squads = list()
	for(var/list/entry in record["squads"])
		var/datum/squad/S = new
		S.id = "[entry["id"]]"
		S.name = istext(entry["name"]) ? copytext(entry["name"], 1, SQUAD_MAX_NAME) : "Squad [S.id]"
		S.captain_key = istext(entry["captain_key"]) ? entry["captain_key"] : null
		var/list/members = entry["members"]
		if(islist(members))
			for(var/key in members)
				if(istext(key) && istext(members[key]) && length(S.members) < SQUAD_MAX_MEMBERS)
					S.members[key] = members[key]
		for(var/text in entry["uniform"])
			var/path = text2path("[text]")
			if(ispath(path, /obj/item))
				S.uniform += path
		S.order = (entry["order"] in list(SQUAD_ORDER_STATION, SQUAD_ORDER_ARMS)) ? entry["order"] : SQUAD_ORDER_NONE
		var/list/spot = entry["order_spot"]
		if(islist(spot) && length(spot) == 3 && isnum(spot[1]) && isnum(spot[2]) && isnum(spot[3]))
			S.order_spot = spot.Copy()
			S.order_storey = isnum(entry["order_storey"]) ? entry["order_storey"] : 0
		else
			S.order = SQUAD_ORDER_NONE
		squads[S.id] = S
	if(isnum(record["next_squad_id"]))
		next_squad_id = max(record["next_squad_id"], 1)

/// After a load: members already in the world get their order arrows back.
/datum/fortress_state/proc/restore_squad_alerts()
	for(var/id in squads)
		var/datum/squad/S = squads[id]
		for(var/key in S.members)
			var/mob/living/M = dwarf_by_key(key)
			if(M)
				update_order_alert(M, S)

// ---- the window --------------------------------------------------------------

/mob/living/carbon/human/verb/fortress_squads()
	set name = "Squads"
	set category = "IC"
	set desc = "See the fortress's squads and your orders."
	GLOB.squads_panel.ui_interact(src)

GLOBAL_DATUM_INIT(squads_panel, /datum/squads_panel, new)

/datum/squads_panel

/datum/squads_panel/ui_state(mob/user)
	return GLOB.conscious_state

/datum/squads_panel/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_Squads", "Squads")
		ui.open()
		ui.set_autoupdate(TRUE)

/datum/squads_panel/ui_data(mob/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/commander = fort.is_commander(user)
	var/datum/squad/mine = fort.squad_of(user)
	var/list/data = list()
	var/list/squad_data = list()
	for(var/id in fort.squads)
		var/datum/squad/S = fort.squads[id]
		var/list/members = list()
		for(var/key in S.members)
			var/mob/living/carbon/human/H = fort.dwarf_by_key(key)
			members += list(list("key" = key, "name" = S.members[key], "captain" = key == S.captain_key, "here" = !!H, "ready" = !!(H && fort.is_ready_soldier(H))))
		var/list/uniform = list()
		for(var/path in S.uniform)
			var/obj/item/I = path
			uniform += initial(I.name)
		squad_data += list(list(
			"id" = S.id,
			"name" = S.name,
			"members" = members,
			"uniform" = uniform,
			"order" = S.order,
			"where" = S.order == SQUAD_ORDER_NONE ? null : squad_direction_text(user, S.order_turf(), S.order_storey),
			"mine" = S == mine,
			"can_order" = fort.can_order_squad(user, S)))
	data["squads"] = squad_data
	data["commander"] = commander
	var/mob/holder = fort.position_holder(FORTRESS_POSITION_COMMANDER)
	data["commander_name"] = holder ? holder.real_name : null
	data["max_squads"] = fort.max_squads()
	data["max_members"] = SQUAD_MAX_MEMBERS
	if(mine && ishuman(user))
		var/list/missing = list()
		for(var/path in fort.missing_uniform(user, mine))
			var/obj/item/I = path
			missing += initial(I.name)
		data["missing"] = missing
	var/list/free = list()
	if(commander)
		for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
			if(H.stat != DEAD && !fort.squad_of(H))
				free += list(list("name" = H.real_name, "ref" = REF(H)))
	data["free"] = free
	return data

/datum/squads_panel/ui_act(action, params)
	. = ..()
	if(.)
		return
	var/mob/living/carbon/human/user = usr
	var/datum/fortress_state/fort = GLOB.fortress
	if(action == "create")
		return !!fort.create_squad(user, params["name"])
	var/datum/squad/S = fort.squads["[params["id"]]"]
	if(!S)
		return FALSE
	switch(action)
		if("disband")
			return fort.disband_squad(user, S)
		if("add")
			var/mob/living/M = locate(params["ref"]) in GLOB.dwarf_list
			return fort.add_squad_member(user, S, M)
		if("remove")
			if(!fort.is_commander(user))
				return FALSE
			return fort.remove_squad_member(S, "[params["key"]]")
		if("leave")
			return fort.remove_squad_member(S, fortress_member_key(user))
		if("captain")
			return fort.set_squad_captain(user, S, params["key"] ? "[params["key"]]" : null)
		if("uniform")
			return fort.set_squad_uniform(user, S)
		if("order")
			return fort.order_squad(user, S, "[params["order"]]")

#undef SQUAD_MAX_MEMBERS
#undef SQUAD_MAX_NAME

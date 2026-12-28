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
// - Train: go to the nearest barracks and practise there (training.dm), until stood down.
// - Patrol: walk the squad's route, up to SQUAD_MAX_PATROL spots marked out by standing on
//   them, round and round. The squad moves on once its members have gathered at a spot.
// - Kill: hunt down one enemy the one giving the order can see. The order ends with it.
// The commander can also send a squad to a site on the world map (missions.dm).
// Members get an arrow on their screen pointing at the spot until the order is
// cleared, and the Squads page (Fortress tab) shows how far it is.
//
// A member wearing every piece of the squad's uniform with a weapon in hand counts
// double toward the fortress's strength when a civilization weighs a tribute demand.
// Squads, members, uniforms, routes and orders are saved with the fortress, except an order to
// kill, whose target is not.

#define SQUAD_MAX_MEMBERS 10
#define SQUAD_MAX_NAME 32
#define SQUAD_MAX_PATROL 8
/// How often a squad's order is looked at.
#define SQUAD_ORDER_TICK (3 SECONDS)
/// How near a spot of the route counts as there.
#define SQUAD_PATROL_REACH 2
/// How long the first to arrive wait for the others, and how long a spot nobody reaches is tried.
#define SQUAD_PATROL_WAIT (15 SECONDS)
#define SQUAD_PATROL_GIVE_UP (90 SECONDS)
/// How far the one ordering a kill can pick a target.
#define SQUAD_KILL_SIGHT 14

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
	/// The route: list(x, y, z, storey) each.
	var/list/patrol = list()
	/// Which spot of the route the squad is heading for.
	var/patrol_at = 1
	/// world.time the squad set out for it, and the first member got there (0: nobody yet).
	var/patrol_since = 0
	var/patrol_reached = 0
	/// Weakref of who an order to kill is about.
	var/datum/weakref/kill_target
	/// TRUE while a timer looks after the order.
	var/ticking = FALSE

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
	if(!S || !M || M.stat == DEAD || spared_as_child(M) || !is_commander(user))
		return FALSE
	if(squad_of(M))
		to_chat(user, span_warning("[M.real_name] is already in a squad."))
		return FALSE
	if(length(S.members) >= SQUAD_MAX_MEMBERS)
		to_chat(user, span_warning("[S.name] is full."))
		return FALSE
	S.members[fortress_member_key(M)] = M.real_name
	to_chat(M, span_boldnotice("You have joined the squad [S.name]. Open Squads (Fortress tab) for its orders and uniform."))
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

/// Gives squad S an order. target is who an order to kill is about.
/datum/fortress_state/proc/order_squad(mob/user, datum/squad/S, order, mob/living/target)
	if(!can_order_squad(user, S) || !(order in list(SQUAD_ORDER_NONE, SQUAD_ORDER_STATION, SQUAD_ORDER_ARMS, SQUAD_ORDER_TRAIN, SQUAD_ORDER_PATROL, SQUAD_ORDER_KILL)))
		return FALSE
	var/turf/T = get_turf(user)
	var/storey = storey_of(user)
	switch(order)
		if(SQUAD_ORDER_TRAIN)
			var/datum/stockpile/barracks = nearest_barracks(user)
			if(!barracks)
				to_chat(user, span_warning("The fortress has no barracks. The leader or the manager marks one out in Stockpiles."))
				return FALSE
			T = barracks.open_spot()
			storey = barracks.storey
		if(SQUAD_ORDER_PATROL)
			if(length(S.patrol) < 2)
				to_chat(user, span_warning("[S.name] needs a route of at least two spots. Stand on each and add it."))
				return FALSE
			var/list/first = S.patrol[1]
			T = locate(first[1], first[2], first[3])
			storey = first[4]
		if(SQUAD_ORDER_KILL)
			if(!(target in squad_targets(user)))
				to_chat(user, span_warning("You can't see that enemy any more."))
				return FALSE
			T = get_turf(target)
			storey = storey_of(target)
	if(order != SQUAD_ORDER_NONE && !T)
		return FALSE
	S.order = order
	S.order_spot = order == SQUAD_ORDER_NONE ? null : list(T.x, T.y, T.z)
	S.order_storey = order == SQUAD_ORDER_NONE ? 0 : storey
	S.kill_target = order == SQUAD_ORDER_KILL ? WEAKREF(target) : null
	S.patrol_at = 1
	S.patrol_since = world.time
	S.patrol_reached = 0
	watch_order(S)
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
			if(SQUAD_ORDER_TRAIN)
				to_chat(M, span_boldnotice("[user.real_name] orders [S.name] to train. Follow the arrow to the barracks, then use Spar (Character tab), a training dummy or an archery target."))
			if(SQUAD_ORDER_PATROL)
				to_chat(M, span_boldnotice("[user.real_name] sends [S.name] on patrol. Follow the arrow from spot to spot."))
			if(SQUAD_ORDER_KILL)
				to_chat(M, span_userdanger("[user.real_name] orders [S.name] to kill [target]! Follow the arrow."))
				M.playsound_local(get_turf(M), 'sound/misc/notice1.ogg', 50, FALSE)
	if(order == SQUAD_ORDER_ARMS)
		add_chronicle("[user.real_name] called [S.name] to arms.")
	return TRUE

/// Shows or clears a member's arrow to the squad's order.
/datum/fortress_state/proc/update_order_alert(mob/living/M, datum/squad/S)
	var/turf/T = S.order_turf()
	if(!T || S.order == SQUAD_ORDER_NONE || (S.order == SQUAD_ORDER_MISSION && mission_stays_home(M) && !march_is_coming(M)))
		M.clear_alert("squad_order")
		return
	var/atom/movable/screen/alert/kingsense/squad/A = M.throw_alert("squad_order", /atom/movable/screen/alert/kingsense/squad)
	A?.king = S.order == SQUAD_ORDER_KILL ? (S.kill_target?.resolve() || T) : T

/// The enemies user can see and order killed.
/datum/fortress_state/proc/squad_targets(mob/living/carbon/human/user)
	if(!ishuman(user) || user.stat != CONSCIOUS)
		return list()
	return dwarf_ai_threats(user, SQUAD_KILL_SIGHT)

/// Adds the spot where user stands to the squad's route.
/datum/fortress_state/proc/add_patrol_spot(mob/user, datum/squad/S)
	var/turf/T = get_turf(user)
	if(!T || !can_order_squad(user, S))
		return FALSE
	if(length(S.patrol) >= SQUAD_MAX_PATROL)
		to_chat(user, span_warning("A route has at most [SQUAD_MAX_PATROL] spots."))
		return FALSE
	S.patrol += list(list(T.x, T.y, T.z, storey_of(user)))
	to_chat(user, span_notice("This is spot [length(S.patrol)] of [S.name]'s route."))
	return TRUE

/// Forgets the squad's route, and stands it down if it was walking it.
/datum/fortress_state/proc/clear_patrol(mob/user, datum/squad/S)
	if(!can_order_squad(user, S) || !length(S.patrol))
		return FALSE
	S.patrol = list()
	if(S.order == SQUAD_ORDER_PATROL)
		order_squad(user, S, SQUAD_ORDER_NONE)
	return TRUE

/// Looks after an order that changes by itself, until the squad has another.
/datum/fortress_state/proc/watch_order(datum/squad/S)
	if(S.ticking || !(S.order in list(SQUAD_ORDER_TRAIN, SQUAD_ORDER_PATROL, SQUAD_ORDER_KILL, SQUAD_ORDER_MISSION)))
		return
	S.ticking = TRUE
	addtimer(CALLBACK(src, PROC_REF(tick_order), S), SQUAD_ORDER_TICK)

/datum/fortress_state/proc/tick_order(datum/squad/S)
	if(QDELETED(S))
		return
	S.ticking = FALSE
	if(squads[S.id] != S)
		return
	switch(S.order)
		if(SQUAD_ORDER_TRAIN)
			if(!S.barracks())
				end_squad_order(S, "Their barracks is gone, so [S.name] stops training.")
		if(SQUAD_ORDER_PATROL)
			tick_patrol(S)
		if(SQUAD_ORDER_KILL)
			tick_kill(S)
		if(SQUAD_ORDER_MISSION)
			tick_gathering(S)
	watch_order(S)

/// The barracks an order to train is about, or null.
/datum/squad/proc/barracks()
	RETURN_TYPE(/datum/stockpile)
	return order == SQUAD_ORDER_TRAIN ? GLOB.fortress.location_at(order_turf(), order_storey, FORTRESS_BARRACKS) : null

/// Sends the squad on to the next spot once it has gathered, or nobody could get there.
/datum/fortress_state/proc/tick_patrol(datum/squad/S)
	if(!length(S.patrol))
		end_squad_order(S, "[S.name] has no route left to walk.")
		return
	var/turf/spot = S.order_turf()
	var/walking = 0
	var/arrived = 0
	for(var/key in S.members)
		var/mob/living/M = dwarf_by_key(key)
		if(!M || M.stat != CONSCIOUS)
			continue
		walking++
		if(spot && M.z == spot.z && storey_of(M) == S.order_storey && get_dist(M, spot) <= SQUAD_PATROL_REACH)
			arrived++
	if(arrived && !S.patrol_reached)
		S.patrol_reached = world.time
	if(S.patrol_reached)
		if(arrived < walking && world.time < S.patrol_reached + SQUAD_PATROL_WAIT)
			return
	else if(world.time < S.patrol_since + SQUAD_PATROL_GIVE_UP)
		return
	S.patrol_at = S.patrol_at % length(S.patrol) + 1
	var/list/next = S.patrol[S.patrol_at]
	S.order_spot = next.Copy(1, 4)
	S.order_storey = next[4]
	S.patrol_since = world.time
	S.patrol_reached = 0
	refresh_order_alerts(S)

/// Keeps the order pointing at the enemy, and ends it once the enemy is down or gone.
/datum/fortress_state/proc/tick_kill(datum/squad/S)
	var/mob/living/target = S.kill_target?.resolve()
	var/turf/T = get_turf(target)
	if(!T || target.stat != CONSCIOUS)
		end_squad_order(S, target ? "[target] is down. [S.name] has done its duty." : "[S.name]'s target is gone.")
		return
	S.order_spot = list(T.x, T.y, T.z)
	S.order_storey = storey_of(target)

/// Ends an order that is done, and tells the members why.
/datum/fortress_state/proc/end_squad_order(datum/squad/S, text)
	S.order = SQUAD_ORDER_NONE
	S.order_spot = null
	S.order_storey = 0
	S.kill_target = null
	refresh_order_alerts(S)
	for(var/key in S.members)
		var/mob/living/M = dwarf_by_key(key)
		if(M)
			to_chat(M, span_boldnotice(text))

/datum/fortress_state/proc/refresh_order_alerts(datum/squad/S)
	for(var/key in S.members)
		var/mob/living/M = dwarf_by_key(key)
		if(M)
			update_order_alert(M, S)

/// Every half minute: drops members who died or left the fortress for good.
/datum/fortress_state/proc/check_squads()
	for(var/id in squads)
		var/datum/squad/S = squads[id]
		for(var/key in S.members.Copy())
			var/mob/living/M = dwarf_by_key(key)
			if(!M && !is_fortress_member_key(key))
				remove_squad_member(S, key, TRUE)
		watch_order(S)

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
		return distance ? "[distance] tile[distance == 1 ? "" : "s"] [dir2text(get_dir(here, T))], [vertical]" : vertical
	if(!distance)
		return "here"
	return "[distance] tile[distance == 1 ? "" : "s"] [dir2text(get_dir(here, T))]"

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
		var/list/patrol = list()
		for(var/list/spot in S.patrol)
			patrol += list(spot.Copy())
		squad_records += list(list("id" = S.id, "name" = S.name, "captain_key" = S.captain_key, "members" = S.members.Copy(), "uniform" = uniform, "order" = (S.order in list(SQUAD_ORDER_KILL, SQUAD_ORDER_MISSION)) ? SQUAD_ORDER_NONE : S.order, "order_spot" = S.order_spot ? S.order_spot.Copy() : null, "order_storey" = S.order_storey, "patrol" = patrol, "patrol_at" = S.patrol_at))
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
		for(var/list/spot in entry["patrol"])
			if(length(spot) == 4 && isnum(spot[1]) && isnum(spot[2]) && isnum(spot[3]) && STOREY_VALID(spot[4]) && length(S.patrol) < SQUAD_MAX_PATROL)
				S.patrol += list(spot.Copy())
		S.patrol_at = isnum(entry["patrol_at"]) ? clamp(round(entry["patrol_at"]), 1, max(length(S.patrol), 1)) : 1
		S.patrol_since = world.time
		S.order = (entry["order"] in list(SQUAD_ORDER_STATION, SQUAD_ORDER_ARMS, SQUAD_ORDER_TRAIN, SQUAD_ORDER_PATROL)) ? entry["order"] : SQUAD_ORDER_NONE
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
		refresh_order_alerts(squads[id])

// ---- the window --------------------------------------------------------------

/mob/living/carbon/human/verb/fortress_squads()
	set name = "Squads"
	set category = "Fortress"
	set desc = "See the fortress's squads and your orders."
	open_fortress_window(src, "squads")

GLOBAL_DATUM_INIT(squads_panel, /datum/squads_panel, new)

/datum/squads_panel

/datum/squads_panel/ui_state(mob/user)
	return GLOB.conscious_state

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
			"patrol" = length(S.patrol),
			"target" = S.order == SQUAD_ORDER_KILL ? "[S.kill_target?.resolve()]" : null,
			"mine" = S == mine,
			"mission" = commander ? fort.squad_mission_data(S) : null,
			"can_order" = fort.can_order_squad(user, S)))
	data["squads"] = squad_data
	data += fort.missions_data(user)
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
			if(H.stat != DEAD && !H.is_child() && !fort.squad_of(H))
				free += list(list("name" = H.real_name, "ref" = REF(H)))
	data["free"] = free
	var/list/targets = list()
	if(commander || (mine && fort.can_order_squad(user, mine)))
		for(var/mob/living/M as anything in fort.squad_targets(user))
			targets += list(list("name" = "[M.name], [squad_direction_text(user, get_turf(M), storey_of(M))]", "ref" = REF(M)))
	data["targets"] = targets
	return data

/datum/squads_panel/ui_act(action, params)
	. = ..()
	if(.)
		return
	var/mob/living/carbon/human/user = usr
	var/datum/fortress_state/fort = GLOB.fortress
	if(action == "create")
		return !!fort.create_squad(user, params["name"])
	if(action == "march")
		return fort.march_decide(fort.missions["[params["mission"]]"], user, !!params["going"])
	if(action == "march_window" && user.marching)
		GLOB.march_panel.ui_interact(user)
		return TRUE
	var/place = "[params["site"]]"
	switch(action)
		if("call_home")
			return fort.call_home(user, place, "[params["key"]]")
		if("give_up")
			return fort.give_up_holding(user, place)
		if("levy")
			return fort.set_levy(user, place, "[params["what"]]")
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
			var/mob/living/target = params["target"] ? locate(params["target"]) in fort.squad_targets(user) : null
			return fort.order_squad(user, S, "[params["order"]]", target)
		if("patrol_add")
			return fort.add_patrol_spot(user, S)
		if("patrol_clear")
			return fort.clear_patrol(user, S)
		if("mission")
			var/list/others = list()
			for(var/id in params["others"])
				var/datum/squad/other = fort.squads["[id]"]
				if(other)
					others |= other
			return !!fort.send_mission(user, S, place, "[params["kind"]]", others, params["stay"])

#undef SQUAD_MAX_MEMBERS
#undef SQUAD_MAX_NAME
#undef SQUAD_MAX_PATROL
#undef SQUAD_ORDER_TICK
#undef SQUAD_PATROL_REACH
#undef SQUAD_PATROL_WAIT
#undef SQUAD_PATROL_GIVE_UP
#undef SQUAD_KILL_SIGHT

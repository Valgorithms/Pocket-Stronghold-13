// Burrows and civilian alerts, after Dwarf Fortress's burrows.
//
// A burrow is a named rectangle on one z-level and storey (x1, y1, x2, y2, z, storey)
// with an optional description, color, member list and "all civilians" toggle.
// When the fortress-wide Civilian Alert is active on a burrow, non-squad civilian AI
// dwarves retreat into that burrow and restrict their work and wandering inside it,
// while squad soldiers remain free to fight and carry out military orders.
//
// Burrows and alert state are saved with the fortress.

#define BURROW_DEFAULT_COLOR "#5ea3e8"

/datum/burrow
	var/id
	var/name = "Burrow"
	var/description = ""
	var/color = BURROW_DEFAULT_COLOR
	var/x1 = 1
	var/y1 = 1
	var/x2 = 1
	var/y2 = 1
	var/z = 1
	var/storey = 0
	var/all_civilians = FALSE
	var/active = TRUE
	/// Member key to display name.
	var/list/members = list()

/datum/burrow/proc/turfs()
	var/turf/low = locate(x1, y1, z)
	var/turf/high = locate(x2, y2, z)
	if(!low || !high)
		return list()
	return block(low, high)

/datum/burrow/proc/contains(turf/T, on_storey = 0)
	return T && T.z == z && on_storey == storey && T.x >= x1 && T.x <= x2 && T.y >= y1 && T.y <= y2

/datum/burrow/proc/allows_mob(mob/living/carbon/human/H)
	if(!active || !H)
		return FALSE
	if(all_civilians && !GLOB.fortress?.squad_of(H))
		return TRUE
	return !!(fortress_member_key(H) in members)

/datum/burrow/proc/to_list()
	return list(
		"id" = id,
		"name" = name,
		"description" = description,
		"color" = color,
		"x1" = x1,
		"y1" = y1,
		"x2" = x2,
		"y2" = y2,
		"z" = z,
		"storey" = storey,
		"all_civilians" = all_civilians,
		"active" = active,
		"members" = members.Copy(),
	)

/datum/burrow/proc/from_list(list/data)
	if(!islist(data) || !istext(data["id"]) || !istext(data["name"]))
		return FALSE
	for(var/coord in list("x1", "y1", "x2", "y2", "z"))
		if(!isnum(data[coord]))
			return FALSE
	id = copytext(trim(strip_html_simple("[data["id"]]", 16)), 1, 17)
	name = trim(strip_html_simple("[data["name"]]", BURROW_MAX_NAME))
	if(!length(id) || !length(name))
		return FALSE
	description = istext(data["description"]) ? trim(strip_html_simple("[data["description"]]", BURROW_MAX_DESC)) : ""
	color = burrow_valid_color(data["color"])
	var/nx1 = clamp(round(data["x1"]), 1, world.maxx)
	var/ny1 = clamp(round(data["y1"]), 1, world.maxy)
	var/nx2 = clamp(round(data["x2"]), 1, world.maxx)
	var/ny2 = clamp(round(data["y2"]), 1, world.maxy)
	x1 = min(nx1, nx2)
	y1 = min(ny1, ny2)
	x2 = min(max(nx1, nx2), x1 + BURROW_MAX_SIDE - 1, world.maxx)
	y2 = min(max(ny1, ny2), y1 + BURROW_MAX_SIDE - 1, world.maxy)
	z = clamp(round(data["z"]), 1, world.maxz)
	storey = STOREY_VALID(data["storey"]) ? data["storey"] : 0
	all_civilians = !!data["all_civilians"]
	active = isnull(data["active"]) ? TRUE : !!data["active"]
	members = list()
	var/list/saved_members = data["members"]
	if(islist(saved_members))
		for(var/key in saved_members)
			if(istext(key) && istext(saved_members[key]))
				members[key] = copytext(trim(strip_html_simple("[saved_members[key]]", 64)), 1, 65)
	return TRUE

/// Returns color if it is a strict #RRGGBB hex string, else BURROW_DEFAULT_COLOR.
/proc/burrow_valid_color(raw)
	if(!istext(raw))
		return BURROW_DEFAULT_COLOR
	var/static/regex/hex_color = regex("^#\[0-9a-fA-F\]{6}$")
	return hex_color.Find(raw) ? raw : BURROW_DEFAULT_COLOR

/datum/fortress_state
	/// Burrow id to /datum/burrow.
	var/list/datum/burrow/burrows = list()
	var/next_burrow_id = 1
	/// Id of the burrow used by the active civilian alert, or null.
	var/active_alert_burrow
	/// TRUE while the fortress-wide civilian alert is active.
	var/civilian_alert_active = FALSE

/// Creates a burrow rectangle with authorization and bounds checks. Returns it or null.
/datum/fortress_state/proc/create_burrow(mob/user, name, x1, y1, x2, y2, z, storey = 0, description = "", color = BURROW_DEFAULT_COLOR, all_civilians = FALSE)
	if(!user || !can_manage_stockpiles(user))
		return null
	if(length(burrows) >= BURROW_MAX_COUNT)
		to_chat(user, span_warning("The fortress can keep at most [BURROW_MAX_COUNT] burrows."))
		return null
	if(!isnum(x1) || !isnum(y1) || !isnum(x2) || !isnum(y2) || !isnum(z))
		return null
	var/clean_name = trim(strip_html_simple("[name]", BURROW_MAX_NAME))
	if(!length(clean_name))
		return null
	var/clean_desc = istext(description) ? trim(strip_html_simple("[description]", BURROW_MAX_DESC)) : ""
	var/datum/burrow/B = new
	B.id = "[next_burrow_id++]"
	B.name = clean_name
	B.description = clean_desc
	B.color = burrow_valid_color(color)
	var/nx1 = clamp(round(x1), 1, world.maxx)
	var/ny1 = clamp(round(y1), 1, world.maxy)
	var/nx2 = clamp(round(x2), 1, world.maxx)
	var/ny2 = clamp(round(y2), 1, world.maxy)
	B.x1 = min(nx1, nx2)
	B.y1 = min(ny1, ny2)
	B.x2 = min(max(nx1, nx2), B.x1 + BURROW_MAX_SIDE - 1, world.maxx)
	B.y2 = min(max(ny1, ny2), B.y1 + BURROW_MAX_SIDE - 1, world.maxy)
	B.z = clamp(round(z), 1, world.maxz)
	B.storey = STOREY_VALID(storey) ? storey : 0
	B.all_civilians = !!all_civilians
	B.active = TRUE
	burrows[B.id] = B
	add_chronicle("[user.real_name] designated the [B.name] burrow.")
	return B

/// Deletes a burrow by id. Clears the civilian alert if it pointed to this burrow.
/datum/fortress_state/proc/delete_burrow(mob/user, burrow_id)
	if(!user || !can_manage_stockpiles(user))
		return FALSE
	var/id = "[burrow_id]"
	var/datum/burrow/B = burrows[id]
	if(!B)
		return FALSE
	var/removed_name = B.name
	if(active_alert_burrow == id)
		active_alert_burrow = null
		civilian_alert_active = FALSE
	burrows -= id
	qdel(B)
	add_chronicle("[user.real_name] removed the [removed_name] burrow.")
	return TRUE

/// Assigns or removes a dwarf from a burrow.
/datum/fortress_state/proc/assign_burrow(mob/user, burrow_id, mob/living/carbon/human/H, assigned = TRUE)
	if(!user || !can_manage_stockpiles(user) || !istype(H))
		return FALSE
	var/datum/burrow/B = burrows["[burrow_id]"]
	if(!B)
		return FALSE
	var/key = fortress_member_key(H)
	if(assigned)
		B.members[key] = H.real_name
	else
		B.members -= key
	return TRUE

/// Sets whether a burrow applies to all civilians.
/datum/fortress_state/proc/set_burrow_all_civilians(mob/user, burrow_id, enabled)
	if(!user || !can_manage_stockpiles(user))
		return FALSE
	var/datum/burrow/B = burrows["[burrow_id]"]
	if(!B)
		return FALSE
	B.all_civilians = !!enabled
	return TRUE

/// Activates or deactivates the fortress-wide civilian alert.
/datum/fortress_state/proc/set_civilian_alert(mob/user, active, burrow_id = null)
	if(!user || !can_manage_stockpiles(user))
		return FALSE
	if(!active)
		if(!civilian_alert_active && !active_alert_burrow)
			return TRUE
		civilian_alert_active = FALSE
		active_alert_burrow = null
		add_chronicle("[user.real_name] lifted the civilian alert.")
		tell_dwarves(span_notice("The civilian alert has been lifted."))
		return TRUE
	var/id = burrow_id ? "[burrow_id]" : null
	var/datum/burrow/B = id ? burrows[id] : null
	if(!B)
		return FALSE
	civilian_alert_active = TRUE
	active_alert_burrow = B.id
	B.active = TRUE
	add_chronicle("[user.real_name] sounded the civilian alert for [B.name].")
	tell_dwarves(span_userdanger("Civilian alert! All civilians retreat to [B.name]."))
	return TRUE

/// The burrow currently restricting AI dwarf H, or null.
/// Squad soldiers are exempt from the civilian alert and exempt while on military duty.
/datum/fortress_state/proc/active_burrow_for(mob/living/carbon/human/H)
	if(!istype(H) || H.client || ps13_discord_mob_played(H))
		return null
	var/in_squad = !!squad_of(H)
	if(civilian_alert_active && active_alert_burrow && !in_squad)
		var/datum/burrow/alert_burrow = burrows[active_alert_burrow]
		if(alert_burrow)
			return alert_burrow
	if(in_squad && dwarf_ai_on_duty(H))
		return null
	for(var/id in burrows)
		var/datum/burrow/B = burrows[id]
		if(B.allows_mob(H))
			return B
	return null

/// TRUE when AI dwarf H may work, haul or wander on (T, storey).
/datum/fortress_state/proc/burrow_allows_tile(mob/living/carbon/human/H, turf/T, storey = 0)
	var/datum/burrow/B = active_burrow_for(H)
	if(!B)
		return TRUE
	return B.contains(T, storey)

/// Finds a walkable tile inside burrow B for H, or null.
/proc/dwarf_ai_burrow_spot(mob/living/carbon/human/H, datum/burrow/B)
	if(!H || !B || B.z != H.z)
		return null
	var/best_dist = INFINITY
	for(var/turf/T as anything in B.turfs())
		if(!storey_walkable(T, B.storey) || T.is_blocked_turf(TRUE, H, storey = B.storey))
			continue
		var/dist = get_dist(H, T)
		if(dist < best_dist)
			best_dist = dist
			. = T

// ---- saving ------------------------------------------------------------------

/datum/fortress_state/proc/burrows_save_record(list/record)
	var/list/saved = list()
	for(var/id in burrows)
		var/datum/burrow/B = burrows[id]
		saved += list(B.to_list())
	record["burrows"] = saved
	record["next_burrow_id"] = next_burrow_id
	record["civilian_alert_active"] = civilian_alert_active
	record["active_alert_burrow"] = active_alert_burrow

/datum/fortress_state/proc/burrows_load_record(list/record)
	QDEL_LIST_ASSOC_VAL(burrows)
	burrows = list()
	active_alert_burrow = null
	civilian_alert_active = FALSE
	if(isnum(record["next_burrow_id"]))
		next_burrow_id = max(round(record["next_burrow_id"]), 1)
	var/list/saved = record["burrows"]
	if(islist(saved))
		for(var/list/entry in saved)
			if(length(burrows) >= BURROW_MAX_COUNT)
				break
			var/datum/burrow/B = new
			if(B.from_list(entry) && !burrows[B.id])
				burrows[B.id] = B
			else
				qdel(B)
	var/saved_alert = istext(record["active_alert_burrow"]) ? record["active_alert_burrow"] : null
	if(record["civilian_alert_active"] && saved_alert && burrows[saved_alert])
		civilian_alert_active = TRUE
		active_alert_burrow = saved_alert

// ---- AI retreat behavior -----------------------------------------------------

/datum/ai_behavior/dwarf_need/retreat_burrow
	required_distance = 0

/datum/ai_behavior/dwarf_need/retreat_burrow/setup(datum/ai_controller/controller, turf/T)
	. = ..()
	if(!T)
		return FALSE
	var/datum/burrow/B = GLOB.fortress?.active_burrow_for(controller.pawn)
	if(B)
		controller.blackboard["dwarf_target_storey"] = B.storey

/datum/ai_behavior/dwarf_need/retreat_burrow/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/target)
	return !!target && !!GLOB.fortress?.active_burrow_for(H)

/datum/ai_behavior/dwarf_need/retreat_burrow/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/datum/burrow/B = GLOB.fortress?.active_burrow_for(H)
	return B && B.contains(get_turf(H), storey_of(H))

#undef BURROW_DEFAULT_COLOR

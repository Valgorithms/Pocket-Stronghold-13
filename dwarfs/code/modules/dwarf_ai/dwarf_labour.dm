// Dwarf AI phase 3: designations, digging and felling.
//
// After Dwarf Fortress's designations: the leader or the manager (anyone while the
// fortress has no living leader) marks rock to dig out and trees to fell with the
// Designate verb. Marked tiles show a tint with a pickaxe or an axe on it. A dwarf the AI runs works the nearest
// designation on its own storey, before hauling: it takes a pick (or an axe) it
// carries, or fetches one lying in sight, walks next to the work and does it the way
// a player would, until the rock is dug or the tree is down. Players can dig or fell
// marked tiles themselves; a designation clears once its work is done.
//
// Designations are saved with the fortress.

#define DESIGNATE_DIG "dig"
#define DESIGNATE_CHOP "chop"
#define DESIGNATE_MAX 400
#define DESIGNATE_MAX_SIDE 20

#define BB_DWARF_WORK_STOREY "dwarf_work_storey"
#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define DWARF_TOOL_SIGHT 18
#define DWARF_AUTO_WOOD_SIGHT 14
#define DWARF_AUTO_WOOD_CAP 8

/obj/effect/designation
	name = "designation"
	icon = 'dwarfs/icons/effects/fortress.dmi'
	icon_state = "mark_dig"
	layer = ABOVE_NORMAL_TURF_LAYER // over undug rock, under what stands on the tile
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	anchored = TRUE

/datum/fortress_state
	/// "x,y,z,storey" = DESIGNATE_DIG or DESIGNATE_CHOP.
	var/list/designations = list()
	/// "x,y,z,storey" = its marker.
	var/list/designation_marks = list()
	/// Cached parsed list(turf, storey) per designation key.
	var/tmp/list/designation_spots = alist()
	var/designations_drawn = FALSE

/datum/fortress_state/proc/designation_spot_cached(key)
	var/list/spot = designation_spots[key]
	if(spot)
		return spot
	spot = designation_spot(key)
	if(spot)
		designation_spots[key] = spot
	return spot

/proc/designation_key(turf/T, storey)
	return "[T.x],[T.y],[T.z],[storey]"

/// The turf and storey of a designation key, as list(turf, storey), or null.
/proc/designation_spot(key)
	var/list/parts = splittext(key, ",")
	if(length(parts) != 4)
		return null
	var/turf/T = locate(text2num(parts[1]), text2num(parts[2]), text2num(parts[3]))
	var/storey = text2num(parts[4])
	if(!T || !STOREY_VALID(storey))
		return null
	return list(T, storey)

/// TRUE while T on storey still holds rock to dig out.
/proc/designation_rock_at(turf/T, storey)
	if(!storey)
		return istype(T, /turf/closed/mineral) || istype(T, /turf/closed/rock_dormant)
	return STOREY_IS_ROCK(storey) && !storey_dug(T, storey)

/// The tree standing on T on storey, or null.
/proc/designation_tree_at(turf/T, storey)
	return storey_locate_at(/obj/structure/plant/tree, T, storey)

/// TRUE while the designation still has work to do.
/proc/designation_open(kind, turf/T, storey)
	if(kind == DESIGNATE_DIG)
		return designation_rock_at(T, storey)
	if(kind == DESIGNATE_CHOP)
		return !!designation_tree_at(T, storey)
	return FALSE

/datum/fortress_state/proc/can_designate(mob/user)
	return can_manage_stockpiles(user)

/// Marks T on storey for kind. Returns TRUE when it was marked.
/datum/fortress_state/proc/designate(turf/T, storey, kind)
	if(!T || length(designations) >= DESIGNATE_MAX || !designation_open(kind, T, storey))
		return FALSE
	var/key = designation_key(T, storey)
	if(designations[key] == kind)
		return FALSE
	designations[key] = kind
	designation_spots[key] = list(T, storey)
	draw_designation(key)
	return TRUE

/datum/fortress_state/proc/undesignate(key)
	designations -= key
	designation_spots -= key
	var/obj/effect/designation/mark = designation_marks[key]
	designation_marks -= key
	if(mark)
		qdel(mark)

/datum/fortress_state/proc/draw_designation(key)
	var/list/spot = designation_spot_cached(key)
	if(!spot)
		return
	var/obj/effect/designation/old = designation_marks[key]
	if(old)
		qdel(old)
	var/obj/effect/designation/mark = storey_new(/obj/effect/designation, spot[1], spot[2])
	mark.icon_state = designations[key] == DESIGNATE_DIG ? "mark_dig" : "mark_chop"
	mark.color = designations[key] == DESIGNATE_DIG ? "#e0c040" : "#60c040"
	mark.name = designations[key] == DESIGNATE_DIG ? "marked for digging" : "marked for felling"
	designation_marks[key] = mark

/// Every half minute: draws saved designations once, and drops finished ones.
/datum/fortress_state/proc/check_designations()
	for(var/key in designations.Copy())
		var/list/spot = designation_spot_cached(key)
		if(!spot || !designation_open(designations[key], spot[1], spot[2]))
			undesignate(key)
		else if(!designations_drawn)
			draw_designation(key)
	designations_drawn = TRUE

/datum/fortress_state/proc/designations_save_record(list/record)
	record["designations"] = designations.Copy()

/datum/fortress_state/proc/designations_load_record(list/record)
	designations = list()
	designation_spots = alist()
	var/list/saved = record["designations"]
	if(!islist(saved))
		return
	for(var/key in saved)
		if(length(designations) >= DESIGNATE_MAX)
			break
		var/list/spot = istext(key) && (saved[key] in list(DESIGNATE_DIG, DESIGNATE_CHOP)) ? designation_spot(key) : null
		if(spot)
			designations[key] = saved[key]
			designation_spots[key] = spot

/mob/living/carbon/human/verb/fortress_designate()
	set name = "Designate"
	set category = "IC"
	set desc = "Mark rock to dig out and trees to fell. Dwarves nobody is playing do the work."
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort.can_designate(src))
		to_chat(src, span_warning("Only the fortress's leader or manager marks out work."))
		return
	var/choice = tgui_input_list(src, "Designate", "Designate", list("Dig out rock ahead", "Fell trees around me", "Clear marks around me"))
	if(!choice || !fort.can_designate(src))
		return
	var/storey = storey_of(src)
	var/turf/here = get_turf(src)
	switch(choice)
		if("Dig out rock ahead")
			var/length = tgui_input_number(src, "How far ahead, from the tile in front of you?", "Dig out rock", 5, DESIGNATE_MAX_SIDE, 1)
			var/width = tgui_input_number(src, "How wide, from that tile to your right?", "Dig out rock", 1, DESIGNATE_MAX_SIDE, 1)
			if(!length || !width || !fort.can_designate(src))
				return
			var/ahead = (dir in GLOB.cardinals) ? dir : NORTH
			var/right = turn(ahead, -90)
			var/marked = 0
			for(var/i in 1 to length)
				for(var/j in 0 to width - 1)
					var/turf/T = locate(here.x + dx_of(ahead) * i + dx_of(right) * j, here.y + dy_of(ahead) * i + dy_of(right) * j, here.z)
					if(T && fort.designate(T, storey, DESIGNATE_DIG))
						marked++
			to_chat(src, marked ? span_notice("You mark [marked] tile\s of rock for digging.") : span_warning("There is no rock there to mark."))
		if("Fell trees around me")
			var/radius = tgui_input_number(src, "Fell the trees within how many tiles?", "Fell trees", 5, 10, 1)
			if(!radius || !fort.can_designate(src))
				return
			var/marked = 0
			for(var/obj/structure/plant/tree/tree in range(radius, here))
				if(storey_of(tree) == storey && fort.designate(get_turf(tree), storey, DESIGNATE_CHOP))
					marked++
			to_chat(src, marked ? span_notice("You mark [marked] tree\s for felling.") : span_warning("There are no trees there to mark."))
		if("Clear marks around me")
			var/radius = tgui_input_number(src, "Clear the marks within how many tiles?", "Clear marks", 5, 20, 0)
			if(isnull(radius) || !fort.can_designate(src))
				return
			var/cleared = 0
			for(var/key in fort.designations.Copy())
				var/list/spot = designation_spot(key)
				if(spot && spot[2] == storey && get_dist(spot[1], here) <= radius)
					fort.undesignate(key)
					cleared++
			to_chat(src, span_notice("You clear [cleared] mark\s."))

/proc/dx_of(direction)
	return (direction & EAST) ? 1 : ((direction & WEST) ? -1 : 0)

/proc/dy_of(direction)
	return (direction & NORTH) ? 1 : ((direction & SOUTH) ? -1 : 0)

// ---- the AI side ------------------------------------------------------------------------

/// The tool H carries (held, worn or packed) for behaviour, or null.
/proc/dwarf_ai_tool(mob/living/carbon/human/H, behaviour)
	for(var/obj/item/I in H.held_items)
		if(I.tool_behaviour == behaviour)
			return I
	for(var/obj/item/I in H.GetAllContents())
		if(I.tool_behaviour == behaviour)
			return I
	return null

/// A loose or crated tool for behaviour lying in sight on H's storey, or in a connected-storey supply area, or null.
/proc/dwarf_ai_loose_tool(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, behaviour)
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_TOOL_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(I.tool_behaviour != behaviour || I.anchored || !isturf(I.loc) || controller.has_failed(I))
				continue
			var/dist = get_dist(H, I)
			if(dist < best_dist)
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			var/dist = get_dist(H, AM)
			if(dist >= best_dist)
				continue
			for(var/obj/item/inner in AM.contents)
				if(inner.tool_behaviour == behaviour && !inner.anchored && !controller.has_failed(inner))
					best_dist = dist
					. = inner
					break
	if(.)
		return
	best_dist = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, DWARF_TOOL_SIGHT))
		var/dist = dwarf_ai_storey_dist(H, AM)
		if(dist >= best_dist)
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(I.tool_behaviour == behaviour && !I.anchored && isturf(I.loc) && !controller.has_failed(I))
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
			for(var/obj/item/inner in AM.contents)
				if(inner.tool_behaviour == behaviour && !inner.anchored && !controller.has_failed(inner))
					best_dist = dist
					. = inner
					break

/// The nearest open designation on H's level (same storey preferred, connected storeys fallback), as list(key, turf, storey, kind), or null.
/proc/dwarf_ai_designation(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	var/storey = storey_of(H)
	var/best_same
	var/best_same_dist = INFINITY
	var/best_conn
	var/best_conn_score = INFINITY
	for(var/key in fort.designations)
		var/list/spot = fort.designation_spot_cached(key)
		if(!spot)
			continue
		var/spot_storey = spot[2]
		var/delta = abs(spot_storey - storey)
		if(delta > DWARF_AI_MAX_STOREY_DELTA)
			continue
		var/turf/T = spot[1]
		if(T.z != H.z || controller.has_failed(T))
			continue
		if(!fort.burrow_allows_tile(H, T, spot_storey))
			continue
		var/dist = get_dist(H, T)
		if(dist > DWARF_AI_PATH_RANGE)
			continue
		if(delta == 0 && dist >= best_same_dist)
			continue
		var/conn_score = dist + delta * 8
		if(delta > 0 && (best_same || conn_score >= best_conn_score))
			continue
		var/kind = fort.designations[key]
		if(!designation_open(kind, T, spot_storey))
			continue
		// Digging needs a dug or open neighbour to stand on.
		if(kind == DESIGNATE_DIG && !dwarf_ai_stand_beside(H, T, spot_storey))
			continue
		if(delta == 0)
			best_same_dist = dist
			best_same = list(key, T, spot_storey, kind)
		else
			best_conn_score = conn_score
			best_conn = list(key, T, spot_storey, kind)
	return best_same || best_conn

/// TRUE when some side of T on storey can be stood on.
/proc/dwarf_ai_stand_beside(mob/living/carbon/human/H, turf/T, storey)
	for(var/direction in GLOB.cardinals)
		var/turf/side = get_step(T, direction)
		if(side && storey_floor_at(side, storey) && !side.is_blocked_turf(TRUE, H, storey = storey))
			return TRUE
	return FALSE

/// Chooses designated work for H. Returns TRUE when it queued something.
/proc/dwarf_ai_labour(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/list/job = dwarf_ai_designation(H, controller)
	if(!job)
		return FALSE
	var/behaviour = job[4] == DESIGNATE_DIG ? TOOL_PICKAXE : TOOL_AXE
	if(!dwarf_ai_tool(H, behaviour))
		var/obj/item/tool = dwarf_ai_loose_tool(H, controller, behaviour)
		if(!tool)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, tool)
		return TRUE
	controller.blackboard[BB_DWARF_WORK_STOREY] = job[3]
	if(job[4] == DESIGNATE_DIG)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/dig, job[2])
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/chop, designation_tree_at(job[2], job[3]))
	return TRUE

/// Autonomous woodcutting when no designations/orders exist and local timber is low.
/proc/dwarf_ai_auto_chop(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!H || storey_of(H) != 0)
		return FALSE
	var/wood_count = 0
	var/obj/structure/plant/tree/best_tree
	var/best_dist = INFINITY
	for(var/atom/movable/AM in range(DWARF_AUTO_WOOD_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(istype(AM, /obj/item/log))
			wood_count++
			continue
		if(istype(AM, /obj/item/stack/sheet/planks))
			var/obj/item/stack/sheet/planks/P = AM
			wood_count += P.amount
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			for(var/obj/item/inner in AM.contents)
				if(istype(inner, /obj/item/log))
					wood_count++
				else if(istype(inner, /obj/item/stack/sheet/planks))
					var/obj/item/stack/sheet/planks/P = inner
					wood_count += P.amount
			continue
		if(istype(AM, /obj/structure/plant/tree))
			var/obj/structure/plant/tree/tree = AM
			if(controller.has_failed(tree))
				continue
			if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, get_turf(tree), 0))
				continue
			var/dist = get_dist(H, tree)
			if(dist < best_dist)
				best_dist = dist
				best_tree = tree
	if(wood_count >= DWARF_AUTO_WOOD_CAP || !best_tree)
		return FALSE
	if(!dwarf_ai_tool(H, TOOL_AXE))
		var/obj/item/axe = dwarf_ai_loose_tool(H, controller, TOOL_AXE)
		if(!axe)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, axe)
		return TRUE
	controller.blackboard[BB_DWARF_WORK_STOREY] = 0
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/chop, best_tree)
	return TRUE

/datum/ai_behavior/dwarf_need/fetch_tool/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/tool)
	return dwarf_ai_item_accessible(H, controller, tool, TRUE)

/datum/ai_behavior/dwarf_need/fetch_tool/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/tool)
	return dwarf_ai_take_item(H, tool, controller)

/datum/ai_behavior/dwarf_need/dig/setup(datum/ai_controller/controller, turf/T)
	. = ..()
	if(!.)
		return FALSE
	controller.blackboard["dwarf_target_storey"] = controller.blackboard[BB_DWARF_WORK_STOREY]

/datum/ai_behavior/dwarf_need/dig/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	return designation_rock_at(T, controller.blackboard[BB_DWARF_WORK_STOREY])

/datum/ai_behavior/dwarf_need/dig/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	if(storey_of(H) != controller.blackboard[BB_DWARF_WORK_STOREY])
		return FALSE
	var/obj/item/pick = dwarf_ai_tool(H, TOOL_PICKAXE)
	if(!pick || !dwarf_ai_wield(H, pick))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_dig), H, controller, T, controller.blackboard[BB_DWARF_WORK_STOREY], pick)
	return TRUE

/datum/ai_behavior/dwarf_need/chop/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/plant/tree/tree)
	return !QDELETED(tree) && dwarf_ai_storey_near(H, tree)

/datum/ai_behavior/dwarf_need/chop/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/plant/tree/tree)
	if(!same_storey(H, tree))
		return FALSE
	var/obj/item/axe = dwarf_ai_tool(H, TOOL_AXE)
	if(!axe || !dwarf_ai_wield(H, axe))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_chop), H, controller, tree, axe)
	return TRUE

/// Puts tool in H's active hand, stowing an unneeded item first when both hands are full. Returns TRUE when it is there.
/proc/dwarf_ai_wield(mob/living/carbon/human/H, obj/item/tool)
	if(tool in H.held_items)
		if(H.get_active_held_item() != tool)
			H.swap_hand()
		return H.get_active_held_item() == tool
	if(H.get_active_held_item() && !H.get_inactive_held_item())
		H.swap_hand()
	if(H.get_active_held_item() && !dwarf_ai_free_hand(H, tool, H.ai_controller))
		return FALSE
	if(H.get_active_held_item() && !H.get_inactive_held_item())
		H.swap_hand()
	// Off the belt or the back first, or it would be in both places.
	if(tool.loc == H && !H.temporarilyRemoveItemFromInventory(tool, TRUE))
		return FALSE
	return H.put_in_active_hand(tool)

/// Digs T on storey with pick, the way a player's click would. Lets the planner go on after.
/proc/dwarf_ai_dig(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T, storey, obj/item/pick)
	H.face_atom(T)
	if(storey)
		storey_cell_attackby(T, storey, pick, H, FALSE)
	else
		var/turf/rock = wake_if_dormant(T)
		rock?.attackby(pick, H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/// One round of chopping at tree with axe.
/proc/dwarf_ai_chop(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/plant/tree/tree, obj/item/axe)
	H.face_atom(tree)
	tree.try_chop(axe, H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

#undef DESIGNATE_DIG
#undef DESIGNATE_CHOP
#undef DESIGNATE_MAX
#undef DESIGNATE_MAX_SIDE
#undef BB_DWARF_WORK_STOREY
#undef BB_DWARF_BUSY_UNTIL
#undef DWARF_TOOL_SIGHT
#undef DWARF_AUTO_WOOD_SIGHT
#undef DWARF_AUTO_WOOD_CAP

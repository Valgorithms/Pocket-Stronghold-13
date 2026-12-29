// What the dwarves the AI runs do for the overseer besides digging and building:
// - make what a blueprint lacks: planks out of logs, bricks out of rocks, bars out of ore, and
//   whatever a workshop makes;
// - lay farm plots, for dirt they dig up outside;
// - smooth the floors of finished rooms and engrave them.

/// Tiles to smooth or engrave that the overseer keeps ready at once.
#define OVERSEER_CHORES 8
/// How far from the stairs dirt is dug.
#define OVERSEER_DIRT_RANGE 16

/datum/overseer
	/// Floors to work on, as list(turf, storey).
	var/tmp/list/floors = list()

/// Makes a list of floors of finished rooms that are still rough, or plain.
/datum/overseer/proc/improve()
	floors = list()
	var/list/engravings = GLOB.fortress.engravings
	for(var/pass in list("smooth", "engrave"))
		for(var/datum/overseer_room/room as anything in rooms)
			if(room.stage != OVERSEER_DONE || room.plan == "farm")
				continue
			for(var/turf/T as anything in room_turfs(room))
				if(pass == "smooth" ? !floor_is_rough(T, room.storey) : (engravings[engraving_key(T, room.storey)] || !storey_engravable(T, room.storey)))
					continue
				floors += list(list(T, room.storey))
				if(length(floors) >= OVERSEER_CHORES)
					return
		CHECK_TICK

/// TRUE while the floor of T on storey is bare rock that a chisel makes smooth.
/proc/floor_is_rough(turf/T, storey)
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	var/turf/open/floor/rock/rough = /turf/open/floor/rock
	return D && !D.open && !D.fluid && D.icon_state == initial(rough.icon_state)

/// Chooses a chore of the overseer's for H. Returns TRUE when it queued something.
/proc/dwarf_ai_chores(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/overseer/overseer = GLOB.fortress?.overseer
	if(!overseer?.enabled || isnull(overseer.x0))
		return FALSE
	if(can_work_labor(H, FORTRESS_LABOR_FARM) && dwarf_ai_lay_plots(H, controller, overseer))
		return TRUE
	return can_work_labor(H, FORTRESS_LABOR_WORKSHOP) && dwarf_ai_finish_floors(H, controller, overseer)

// ---- farm plots ----------------------------------------------------------------------------

/proc/dwarf_ai_lay_plots(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/overseer/overseer)
	var/turf/where
	var/storey
	for(var/datum/overseer_room/room as anything in overseer.rooms)
		if(room.stage != OVERSEER_FURNISHING || room.plan != "farm" || abs(room.storey - storey_of(H)) > DWARF_AI_MAX_STOREY_DELTA)
			continue
		for(var/turf/T as anything in overseer.plot_spots(room))
			if(!controller.has_failed(T) && !GLOB.fortress.work_claimed(H, designation_key(T, room.storey)))
				where = T
				storey = room.storey
				break
		if(where)
			break
	if(!where)
		return FALSE
	for(var/obj/item/stack/dirt/held in H.held_items)
		if(held.get_amount() >= 5)
			GLOB.fortress.claim_work(H, designation_key(where, storey))
			controller.blackboard["dwarf_work_storey"] = storey
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/lay_plot, where)
			return TRUE
	var/obj/item/stack/dirt/loose
	var/best = INFINITY
	for(var/obj/item/stack/dirt/pile in GLOB.world_items)
		if(!isturf(pile.loc) || pile.z != H.z || controller.has_failed(pile) || !dwarf_ai_storey_near(H, pile) || GLOB.fortress.work_claimed(H, pile))
			continue
		var/dist = dwarf_ai_storey_dist(H, pile)
		if(dist < best && dist <= DWARF_AI_PATH_RANGE)
			best = dist
			loose = pile
	if(loose)
		GLOB.fortress.claim_work(H, loose)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, loose)
		return TRUE
	// None about: dig some up outside.
	if(!dwarf_ai_tool(H, TOOL_SHOVEL) && !dwarf_ai_tool(H, TOOL_PICKAXE))
		var/obj/item/tool = dwarf_ai_loose_tool(H, controller, TOOL_SHOVEL) || dwarf_ai_spare_shovel(H)
		if(!tool)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, tool)
		return TRUE
	var/turf/centre = locate(overseer.x0, overseer.y0, overseer.z0)
	var/turf/ground
	best = INFINITY
	for(var/turf/open/floor/dirt/T in RANGE_TURFS(OVERSEER_DIRT_RANGE, centre))
		if(T.digged_up || T.is_blocked_turf(TRUE, storey = 0) || controller.has_failed(T) || get_dist(T, centre) < 3)
			continue
		var/dist = get_dist(H, T)
		if(dist >= best || !GLOB.fortress.may_plan_at(T, 0) || GLOB.fortress.work_claimed(H, designation_key(T, 0)) || !GLOB.fortress.burrow_allows_tile(H, T, 0))
			continue
		best = dist
		ground = T
	if(!ground)
		return FALSE
	GLOB.fortress.claim_work(H, designation_key(ground, 0))
	controller.blackboard["dwarf_work_storey"] = 0
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/dig_clay/dirt, ground)
	return TRUE

/// A miner who has a pickaxe puts the shovel down for H. Returns it, or null.
/proc/dwarf_ai_spare_shovel(mob/living/carbon/human/H)
	RETURN_TYPE(/obj/item)
	for(var/mob/living/carbon/human/other as anything in GLOB.dwarf_list)
		if(other == H || other.stat != CONSCIOUS || other.z != H.z || !dwarf_ai_running(other) || !dwarf_ai_storey_near(H, other) || length(other.do_afters))
			continue
		if(!dwarf_ai_tool(other, TOOL_PICKAXE) || !isturf(other.loc))
			continue
		var/obj/item/shovel = dwarf_ai_tool(other, TOOL_SHOVEL)
		if(shovel && other.dropItemToGround(shovel))
			return shovel

/// The same digging as for clay, wherever the dwarf comes from.
/datum/ai_behavior/dwarf_need/dig_clay/dirt/setup(datum/ai_controller/controller, turf/T)
	. = ..()
	if(!.)
		return FALSE
	controller.blackboard["dwarf_target_storey"] = 0

/datum/ai_behavior/dwarf_need/lay_plot/setup(datum/ai_controller/controller, turf/T)
	. = ..()
	if(!.)
		return FALSE
	controller.blackboard["dwarf_target_storey"] = controller.blackboard["dwarf_work_storey"]

/datum/ai_behavior/dwarf_need/lay_plot/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/obj/item/stack/dirt/dirt = locate() in H.held_items
	if(!dirt || !dwarf_ai_wield(H, dirt))
		return FALSE
	controller.blackboard["dwarf_busy_until"] = world.time + 20 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_plot), H, controller, T, storey_of(H), dirt)
	return TRUE

/proc/dwarf_ai_run_plot(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T, storey, obj/item/stack/dirt/dirt)
	H.face_atom(T)
	var/laid = storey_lay_plot(T, storey, dirt, H)
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0
		if(!laid)
			controller.note_failed(T)

// ---- floors --------------------------------------------------------------------------------

/proc/dwarf_ai_finish_floors(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/overseer/overseer)
	if(!length(overseer.floors))
		return FALSE
	if(!dwarf_ai_tool(H, TOOL_CHISEL))
		var/obj/item/chisel = dwarf_ai_loose_tool(H, controller, TOOL_CHISEL)
		if(!chisel)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, chisel)
		return TRUE
	var/list/best
	var/best_dist = INFINITY
	for(var/list/place in overseer.floors)
		var/turf/T = place[1]
		if(controller.has_failed(T) || abs(place[2] - storey_of(H)) > DWARF_AI_MAX_STOREY_DELTA || GLOB.fortress.work_claimed(H, designation_key(T, place[2])))
			continue
		if(!GLOB.fortress.burrow_allows_tile(H, T, place[2]) || (!floor_is_rough(T, place[2]) && (GLOB.fortress.engravings[engraving_key(T, place[2])] || !storey_engravable(T, place[2]))))
			continue
		var/dist = get_dist(H, T) + abs(place[2] - storey_of(H)) * 8
		if(dist < best_dist)
			best_dist = dist
			best = place
	if(!best)
		return FALSE
	GLOB.fortress.claim_work(H, designation_key(best[1], best[2]))
	controller.blackboard["dwarf_work_storey"] = best[2]
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/lay_plot/floor, best[1])
	return TRUE

/datum/ai_behavior/dwarf_need/lay_plot/floor/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/obj/item/chisel = dwarf_ai_tool(H, TOOL_CHISEL)
	if(!chisel || !dwarf_ai_wield(H, chisel))
		return FALSE
	controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_chisel), H, controller, T, storey_of(H), chisel)
	return TRUE

/proc/dwarf_ai_run_chisel(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T, storey, obj/item/chisel)
	H.face_atom(T)
	storey_chisel(T, storey, chisel, H)
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

// ---- materials -----------------------------------------------------------------------------

/// One step towards getting req, which blueprint bp lacks and nobody has. Returns TRUE when it queued something.
/proc/dwarf_ai_make_material(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/blueprint/bp, req)
	if(req == PART_PLANKS || ispath(req, /obj/item/stack/sheet/planks))
		return dwarf_ai_work_up(H, controller, /obj/item/log, TOOL_AXE)
	if(req == PART_STONE || ispath(req, /obj/item/stack/sheet/stone))
		return dwarf_ai_work_up(H, controller, /obj/item/stack/ore/stone, TOOL_CHISEL)
	if(req == PART_INGOT || ispath(req, /obj/item/ingot))
		return dwarf_ai_smelt(H, controller)
	if(ispath(req, /obj/item))
		return dwarf_ai_make(H, controller, req, bp)
	return FALSE

/// Goes to work with a tool on something of type that lies about: an axe on a log, a chisel on a rock.
/proc/dwarf_ai_work_up(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, type, behaviour)
	if(!dwarf_ai_tool(H, behaviour))
		var/obj/item/tool = dwarf_ai_loose_tool(H, controller, behaviour)
		if(!tool)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, tool)
		return TRUE
	var/obj/item/best
	var/best_dist = INFINITY
	for(var/obj/item/I as anything in GLOB.world_items)
		if(!istype(I, type) || QDELETED(I) || (isturf(I.loc) && I.z != H.z))
			continue
		var/dist = dwarf_ai_storey_dist(H, get_turf(I) == I.loc ? I : I.loc)
		if(dist >= best_dist || dist > DWARF_AI_PATH_RANGE || !dwarf_ai_item_accessible(H, controller, I, TRUE) || GLOB.fortress.work_claimed(H, I))
			continue
		best_dist = dist
		best = I
	if(!best)
		return FALSE
	GLOB.fortress.claim_work(H, best)
	controller.blackboard["dwarf_work_tool"] = behaviour
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/work_up, best)
	return TRUE

/datum/ai_behavior/dwarf_need/work_up/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I)
	return dwarf_ai_item_accessible(H, controller, I, TRUE)

/datum/ai_behavior/dwarf_need/work_up/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I)
	if(!isturf(I.loc)) // out of its crate first
		if(!dwarf_ai_take_item(H, I, controller) || !H.dropItemToGround(I))
			return FALSE
		I.set_storey(storey_of(H))
	var/obj/item/tool = dwarf_ai_tool(H, controller.blackboard["dwarf_work_tool"])
	if(!tool || !dwarf_ai_wield(H, tool))
		return FALSE
	controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_work_up), H, controller, I, tool)
	return TRUE

/proc/dwarf_ai_run_work_up(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I, obj/item/tool)
	H.face_atom(I)
	// It takes the next one beside it too.
	for(var/i in 1 to 10)
		var/type = I.type
		if(!QDELETED(controller))
			controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES
		I.attackby(tool, H)
		if(QDELETED(H) || QDELETED(tool) || !H.is_holding(tool) || H.incapacitated())
			break
		var/obj/item/next
		if(!QDELETED(I))
			next = I
		else
			for(var/obj/item/other in range(1, H)) // any storey: checked below
				if(other.type == type && isturf(other.loc) && same_storey(H, other) && H.Adjacent(other))
					next = other
					break
		if(!next)
			break
		I = next
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

#undef OVERSEER_CHORES
#undef OVERSEER_DIRT_RANGE

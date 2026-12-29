// Dwarf AI phase 2: work orders and hauling.
//
// Once its needs are met, a dwarf the AI runs looks for work:
// 1. finish carrying what it holds to a stockpile;
// 1b. its strange mood, mandates and workshop orders (dwarf_workshops.dm), then
//     designated digging and felling (dwarf_labour.dm), then farming (dwarf_farming.dm);
// 2. work a hauling order from the job board (its own claimed one first, else it
//    claims an open one): it carries goods of the order's kind lying outside every
//    stockpile to that stockpile, one at a time, until it sees none left, then the
//    order is done (the chronicle notes it, no check needed);
// 3. with no order, it tidies like any labourer: goods lying in sight that some
//    stockpile takes go to the nearest such stockpile.
// Goods on or beside the trade depot, on tables, anchored, or in a stockpile already
// stay where they are. Free-text orders are for players; the AI leaves them alone.

#define BB_DWARF_HAUL_ITEM "dwarf_haul_item"
#define BB_DWARF_HAUL_PILE "dwarf_haul_pile"
#define BB_DWARF_HAUL_ORDER "dwarf_haul_order"

/// How far a hauler looks for goods.
#define DWARF_HAUL_SIGHT 16
/// A stockpile tile takes no more loose things than this.
#define DWARF_HAUL_TILE_MAX 10
/// Loose goods further than this from the embark wagon are gathered closer when no stockpile exists.
#define DWARF_CAMP_GATHER_MIN 3

/// Chooses work for H. Returns TRUE when it queued something.
/proc/dwarf_ai_work(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	var/obj/item/carried = controller.blackboard[BB_DWARF_HAUL_ITEM]
	var/datum/stockpile/pile = controller.blackboard[BB_DWARF_HAUL_PILE]
	if(carried)
		if(QDELETED(carried) || !(carried in H.held_items) || QDELETED(pile) || !(pile in fort.stockpiles))
			dwarf_haul_drop_where_standing(H, controller)
		else
			var/turf/spot = dwarf_haul_spot(H, pile)
			if(spot && !controller.has_failed(spot))
				controller.blackboard["dwarf_target_storey"] = pile.storey
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/haul_drop, spot)
				return TRUE
			if(spot)
				// Water or woods lie in the way: go round them in several walks.
				if(dwarf_ai_head_for(H, controller, spot, pile.storey))
					return TRUE
				controller.note_failed(carried)
			// The stockpile is full or out of reach: put it down here and stop.
			dwarf_haul_drop_where_standing(H, controller)
			return FALSE

	var/child = H.is_child()
	if(!child && (dwarf_ai_traps(H, controller) || dwarf_ai_arm_traps(H, controller)))
		return TRUE
	if(!child && can_work_labor(H, FORTRESS_LABOR_HAUL) && (dwarf_ai_pump(H, controller) || dwarf_ai_feed_millstone(H, controller)))
		return TRUE
	// With things without number about, all there is to do is to grow food, which has a limit of its own, and to clear up.
	if(length(GLOB.world_items) >= FORTRESS_ITEM_LIMIT)
		return (can_work_labor(H, FORTRESS_LABOR_FARM) && dwarf_ai_farm(H, controller, harvest_only = child)) || dwarf_ai_haul_goods(H, controller)
	// Hunting comes first for a dwarf who was made a hunter, and after food nearer by for all others.
	var/hunter = labor_given_by_name(H, FORTRESS_LABOR_HUNT)
	if(hunter && (dwarf_ai_dress_game(H, controller) || dwarf_ai_go_hunting(H, controller)))
		return TRUE
	if(!child && can_work_labor(H, FORTRESS_LABOR_MINE) && dwarf_ai_wood_trip(H, controller))
		return TRUE
	if(dwarf_ai_come_home(H, controller))
		return TRUE
	if(!child && dwarf_ai_sell(H, controller))
		return TRUE
	if(!child && can_work_labor(H, FORTRESS_LABOR_HAUL) && dwarf_ai_lay_in_water(H, controller))
		return TRUE
	// Whoever was given one kind of work does that before the workshops, unless a mood has them.
	var/first = controller.blackboard["dwarf_first_work"]
	var/in_mood = fort.mood && fort.mood.dwarf?.resolve() == H
	if(!child && first && first != "make" && !in_mood && dwarf_ai_first_work(H, controller))
		return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_WORKSHOP) && dwarf_ai_craft(H, controller))
		return TRUE
	if(!child && first == "make" && dwarf_ai_first_work(H, controller))
		return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_MINE) && dwarf_ai_labour(H, controller))
		return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_WORKSHOP) && dwarf_ai_build_blueprint(H, controller))
		return TRUE
	if(!child && dwarf_ai_chores(H, controller))
		return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_FARM) && (dwarf_ai_farm(H, controller, harvest_only = child) || (!child && (dwarf_ai_compost(H, controller) || dwarf_ai_shear(H, controller) || dwarf_ai_husbandry(H, controller) || dwarf_ai_keep_bees(H, controller)))))
		return TRUE
	if(dwarf_ai_fish(H, controller))
		return TRUE
	if(!hunter && (dwarf_ai_dress_game(H, controller) || dwarf_ai_go_hunting(H, controller)))
		return TRUE

	if(length(fort.stockpiles) && dwarf_ai_haul_goods(H, controller))
		return TRUE
	if(!child && can_work_labor(H, FORTRESS_LABOR_WORKSHOP) && dwarf_ai_stock_up(H, controller, times = 3))
		return TRUE
	if(dwarf_ai_embark_upkeep(H, controller))
		return TRUE
	// Whoever ended up far out finds no work from there, since nobody looks further than one walk.
	var/datum/overseer/overseer = fort.overseer
	var/turf/stairs = overseer?.enabled && !isnull(overseer.x0) && locate(overseer.x0, overseer.y0, overseer.z0)
	return stairs && stairs.z == H.z && get_dist(H, stairs) > DWARF_AI_PATH_RANGE / 2 && dwarf_ai_head_for(H, controller, stairs, 0)

/// Carries goods to the stockpiles, for an order of the job board or to tidy up. Returns TRUE when it queued something.
/proc/dwarf_ai_haul_goods(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/stockpile/pile
	if(!length(fort.stockpiles))
		return FALSE

	// Hauling a board order and tidying loose goods are two labors, so a fortress
	// can keep a dwarf on orders without also setting it to sweep the halls.
	if(can_work_labor(H, FORTRESS_LABOR_HAUL))
		var/datum/job_order/order = dwarf_haul_order(H, controller)
		if(order)
			pile = fort.stockpile_named(order.stockpile_name)
			var/pile_near = pile && (!GLOB.storey_pieces_count || abs(pile.storey - storey_of(H)) <= DWARF_AI_MAX_STOREY_DELTA)
			var/obj/item/goods = pile_near ? dwarf_haul_find(H, controller, pile) : null
			if(goods)
				controller.blackboard[BB_DWARF_HAUL_PILE] = pile
				GLOB.fortress.claim_work(H, goods, 20 SECONDS)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/haul_pick, goods)
				return TRUE
			// Nothing of its kind left in reach: done if on the stockpile's storey, else unclaim.
			controller.blackboard[BB_DWARF_HAUL_ORDER] = null
			if(order.claimant_key == fortress_member_key(H))
				if(pile && (!GLOB.storey_pieces_count || pile.storey == storey_of(H)))
					fort.complete_order(order)
				else
					fort.unclaim_order(H, order)

	if(can_work_labor(H, FORTRESS_LABOR_TIDY))
		var/list/spot_cache = list()
		for(var/atom/movable/AM in oview(DWARF_HAUL_SIGHT, H))
			if(!same_storey(H, AM))
				continue
			if(isitem(AM))
				var/obj/item/goods = AM
				if(!dwarf_haul_goods(H, controller, goods))
					continue
				pile = dwarf_haul_pile_for(H, goods, spot_cache)
				if(pile)
					controller.blackboard[BB_DWARF_HAUL_PILE] = pile
					GLOB.fortress.claim_work(H, goods, 20 SECONDS)
					controller.queue_behavior(/datum/ai_behavior/dwarf_need/haul_pick, goods)
					return TRUE
				continue
			// Unload unlocked wagon crates outside stockpiles into matching stockpiles.
			if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM) && !fort.stockpile_at(AM.loc, storey_of(AM)))
				for(var/obj/item/goods in AM.contents)
					if(!dwarf_haul_goods(H, controller, goods))
						continue
					pile = dwarf_haul_pile_for(H, goods, spot_cache)
					if(pile)
						controller.blackboard[BB_DWARF_HAUL_PILE] = pile
						GLOB.fortress.claim_work(H, goods, 20 SECONDS)
						controller.queue_behavior(/datum/ai_behavior/dwarf_need/haul_pick, goods)
						return TRUE
	return FALSE

/// Autonomous colony upkeep when no explicit designations, orders, or hauling jobs are active.
/proc/dwarf_ai_embark_upkeep(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(can_work_labor(H, FORTRESS_LABOR_FARM) && dwarf_ai_forage(H, controller))
		return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_TIDY) && dwarf_ai_gather_near_hub(H, controller))
		return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_MINE) && dwarf_ai_auto_chop(H, controller))
		return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_WORKSHOP) && dwarf_ai_survival_craft(H, controller))
		return TRUE
	return FALSE

/// Gathers loose supplies left far from the embark wagon / depot back beside it when no stockpile exists yet.
/proc/dwarf_ai_gather_near_hub(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(length(GLOB.fortress?.stockpiles))
		return FALSE
	var/atom/hub = dwarf_ai_hub(H)
	if(!hub)
		return FALSE
	var/turf/hub_turf = get_turf(hub)
	if(!hub_turf || !same_storey(H, hub))
		return FALSE
	var/turf/drop_spot
	for(var/turf/T in orange(2, hub_turf))
		if(!storey_walkable(T, storey_of(H)) || T.is_blocked_turf(TRUE, storey = storey_of(H)))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, T, storey_of(H)))
			continue
		drop_spot = T
		break
	if(!drop_spot)
		return FALSE
	var/obj/item/carrying = controller.blackboard["dwarf_hub_item"]
	if(carrying)
		if(QDELETED(carrying) || !(carrying in H.held_items))
			controller.blackboard["dwarf_hub_item"] = null
		else
			controller.blackboard["dwarf_target_storey"] = storey_of(hub)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/hub_drop, drop_spot)
			return TRUE
	var/obj/item/best
	var/best_dist = INFINITY
	for(var/obj/item/goods in range(DWARF_HAUL_SIGHT, H))
		if(!isturf(goods.loc) || !dwarf_haul_goods(H, controller, goods))
			continue
		if(get_dist(goods, hub_turf) <= DWARF_CAMP_GATHER_MIN)
			continue
		var/dist = get_dist(H, goods)
		if(dist < best_dist)
			best_dist = dist
			best = goods
	if(!best)
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/hub_pick, best)
	return TRUE

/datum/ai_behavior/dwarf_need/hub_pick/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/goods)
	return isturf(goods.loc) && dwarf_haul_goods(H, controller, goods)

/datum/ai_behavior/dwarf_need/hub_pick/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/goods)
	if(!dwarf_ai_take_item(H, goods, controller))
		return FALSE
	controller.blackboard["dwarf_hub_item"] = goods
	return TRUE

/datum/ai_behavior/dwarf_need/hub_drop/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/spot)
	var/obj/item/carrying = controller.blackboard["dwarf_hub_item"]
	controller.blackboard["dwarf_hub_item"] = null
	if(QDELETED(carrying) || !(carrying in H.held_items))
		return FALSE
	if(!H.transferItemToLoc(carrying, spot))
		return FALSE
	carrying.set_storey(storey_of(H))
	return TRUE

/// Supplies a blueprint near H, on its storey or a connected one, with something it lacks, or hammers it built.
/proc/dwarf_ai_build_blueprint(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/list/near = list()
	for(var/obj/structure/blueprint/bp as anything in GLOB.fortress_blueprints)
		if(QDELETED(bp) || !isturf(bp.loc) || bp.z != H.z || !dwarf_ai_storey_near(H, bp) || controller.has_failed(bp) || GLOB.fortress.work_claimed(H, bp))
			continue
		var/dist = dwarf_ai_storey_dist(H, bp)
		if((dist > DWARF_AI_PATH_RANGE && !GLOB.fortress.overseer?.room_at(bp)) || !GLOB.fortress.burrow_allows_tile(H, bp.loc, storey_of(bp)))
			continue
		// Beds eat planks: what makes things comes first, and the overseer's rooms one after another.
		near[bp] = dist + (istype(bp, /obj/structure/blueprint/bed) ? DWARF_AI_PATH_RANGE : 0) + 8 * GLOB.fortress.overseer?.rooms_before(bp)
	sortTim(near, GLOBAL_PROC_REF(cmp_numeric_asc), TRUE)
	// What only wants carrying or hammering comes before anything whose material is still to be made.
	for(var/making in list(FALSE, TRUE))
		for(var/obj/structure/blueprint/bp as anything in near)
			if(dwarf_ai_work_on_blueprint(H, controller, bp, making))
				GLOB.fortress.claim_work(H, bp)
				return TRUE
			if(making)
				controller.note_failed(bp)
	return FALSE

/// One step towards building bp; making says whether H may make what it lacks. Returns TRUE when it queued something.
/proc/dwarf_ai_work_on_blueprint(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/blueprint/bp, making = TRUE)
	var/list/lacking = list()
	var/far = get_dist(H, bp) > DWARF_AI_PATH_RANGE
	for(var/req in bp.reqs)
		if(bp.get_req_amount(req) - bp.get_amount(req) <= 0)
			continue
		var/obj/item/mat = dwarf_ai_find_blueprint_mat(H, controller, bp, req)
		if(!mat)
			lacking += list(req)
			continue
		if((mat in H.held_items) || dwarf_ai_is_stowed(H, mat))
			if(far)
				return dwarf_ai_by_the_stairs(H, controller)
			controller.blackboard["dwarf_blueprint_item"] = WEAKREF(mat)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/blueprint_add, bp)
		else if(get_dist(H, mat) <= DWARF_AI_PATH_RANGE * 0.75 || !dwarf_ai_head_for(H, controller, get_turf(mat), storey_of(mat)))
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, mat)
		return TRUE
	if(length(lacking))
		if(!making)
			return FALSE
		for(var/req in lacking)
			if(dwarf_ai_make_material(H, controller, bp, req))
				return TRUE
		return FALSE
	var/atom/obstacle = bp.in_the_way()
	if(obstacle && obstacle != H) // It steps off the place itself, and comes back later for anything else.
		return FALSE
	if(!dwarf_ai_tool(H, TOOL_BUILDER_HAMMER))
		// Who has it builds, and a farmer has other work.
		if(controller.blackboard["dwarf_first_work"] == "farm")
			return FALSE
		var/obj/item/hammer = dwarf_ai_loose_tool(H, controller, TOOL_BUILDER_HAMMER)
		if(!hammer)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, hammer)
		return TRUE
	if(far)
		return dwarf_ai_by_the_stairs(H, controller)
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/blueprint_build, bp)
	return TRUE

/// Finds a material held by H, stowed in belt/back storage, loose on turf, or inside an accessible crate that satisfies bp's req.
/proc/dwarf_ai_find_blueprint_mat(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/blueprint/bp, req)
	for(var/obj/item/I in H.held_items)
		if(!controller.has_failed(I) && dwarf_ai_matches_blueprint_req(I, bp, req))
			return I
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		if(!controller.has_failed(I) && dwarf_ai_matches_blueprint_req(I, bp, req))
			return I
	var/best_dist = INFINITY
	for(var/atom/movable/AM in range(DWARF_HAUL_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(I.anchored || !isturf(I.loc) || controller.has_failed(I) || !dwarf_ai_matches_blueprint_req(I, bp, req))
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
				if(!inner.anchored && !controller.has_failed(inner) && dwarf_ai_matches_blueprint_req(inner, bp, req))
					best_dist = dist
					. = inner
					break
	if(.)
		return
	best_dist = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, DWARF_HAUL_SIGHT))
		var/dist = dwarf_ai_storey_dist(H, AM)
		if(dist >= best_dist)
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(!I.anchored && isturf(I.loc) && !controller.has_failed(I) && dwarf_ai_matches_blueprint_req(I, bp, req))
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
			for(var/obj/item/inner in AM.contents)
				if(!inner.anchored && !controller.has_failed(inner) && dwarf_ai_matches_blueprint_req(inner, bp, req))
					best_dist = dist
					. = inner
					break

/proc/dwarf_ai_matches_blueprint_req(obj/item/I, obj/structure/blueprint/bp, req)
	if(QDELETED(I) || !istype(I) || GLOB.fortress?.overseer?.keeps_ingot(I, bp) || GLOB.fortress?.overseer?.keeps_planks(I, bp))
		return FALSE
	var/matched = bp.get_req(I)
	if(isnull(matched) || matched != req)
		return FALSE
	if(GLOB.fortress?.overseer && !GLOB.fortress.overseer.kind_suffices(I, bp, req))
		return FALSE
	if((req in bp.req_materials) && I.materials != bp.req_materials[req])
		return FALSE
	return TRUE

/datum/ai_behavior/dwarf_need/blueprint_add/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/blueprint/bp)
	return !QDELETED(bp) && dwarf_ai_storey_near(H, bp)

/datum/ai_behavior/dwarf_need/blueprint_add/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/blueprint/bp)
	var/datum/weakref/mat_ref = controller.blackboard["dwarf_blueprint_item"]
	controller.blackboard["dwarf_blueprint_item"] = null
	var/obj/item/I = mat_ref?.resolve()
	if(QDELETED(I) || (I.loc != H && !(I in H.held_items)))
		for(var/obj/item/held in H.held_items)
			if(bp.get_req(held) && (bp.get_req_amount(held) - bp.get_amount(held) > 0))
				I = held
				break
	if(QDELETED(I) || GLOB.fortress?.overseer?.keeps_ingot(I, bp))
		return FALSE
	if(dwarf_ai_is_stowed(H, I))
		if(!dwarf_ai_withdraw_stowed(H, I, controller))
			return FALSE
	else if(!dwarf_ai_wield(H, I))
		return FALSE
	H.limb_use(bp, I)
	var/before = bp.get_amount(I)
	bp.add_material(H, I)
	return bp.get_amount(I) > before || QDELETED(I)

/datum/ai_behavior/dwarf_need/blueprint_build/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/blueprint/bp)
	return !QDELETED(bp) && dwarf_ai_storey_near(H, bp)

/datum/ai_behavior/dwarf_need/blueprint_build/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/blueprint/bp)
	var/obj/item/hammer = dwarf_ai_tool(H, TOOL_BUILDER_HAMMER)
	if(!hammer || !dwarf_ai_wield(H, hammer))
		return FALSE
	controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_build_bp_async), H, controller, bp, hammer)
	return TRUE

/proc/dwarf_ai_build_bp_async(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/blueprint/bp, obj/item/hammer)
	if(bp.in_the_way() != H || dwarf_ai_step_off(H, bp))
		H.face_atom(bp)
		bp.attackby(hammer, H)
	else if(!QDELETED(controller))
		controller.note_failed(bp)
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

/// Moves H off the place where bp is to be built, to a free tile beside it. FALSE when there is none.
/proc/dwarf_ai_step_off(mob/living/carbon/human/H, obj/structure/blueprint/bp)
	if(H.buckled || !isturf(H.loc))
		return FALSE
	var/on_storey = storey_of(H)
	var/list/covered = bp.covered_turfs()
	for(var/direction in GLOB.cardinals)
		var/turf/T = get_step(H, direction)
		if(!T || (T in covered) || get_dist(T, bp) > 1)
			continue
		if(!dwarf_ai_can_step(H, H.loc, T, on_storey, on_storey) || T.is_blocked_turf(storey = on_storey))
			continue
		if(!on_storey && (istype(T, /turf/open/water) || istype(T, /turf/open/lava)))
			continue
		var/obj/structure/storey/dug/D = on_storey < 0 ? storey_piece_at(T, on_storey, /obj/structure/storey/dug) : null
		if(D?.fluid || liquid_covers(T, on_storey, 1))
			continue
		if(H.Move(T, direction, DELAY_TO_GLIDE_SIZE(0.5 SECONDS)) && same_storey(H, bp))
			return TRUE
	return FALSE

/// H's hauling order: the one it holds, else an open one it now claims.
/proc/dwarf_haul_order(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	var/key = fortress_member_key(H)
	var/datum/job_order/held = controller.blackboard[BB_DWARF_HAUL_ORDER]
	if(held && fort.orders[held.id] == held && held.state == JOB_ORDER_CLAIMED && held.claimant_key == key)
		return held
	controller.blackboard[BB_DWARF_HAUL_ORDER] = null
	for(var/id in fort.orders)
		var/datum/job_order/order = fort.orders[id]
		if(order.kind != JOB_ORDER_KIND_HAUL)
			continue
		if(order.state == JOB_ORDER_CLAIMED && order.claimant_key == key)
			controller.blackboard[BB_DWARF_HAUL_ORDER] = order
			return order
	for(var/id in fort.orders)
		var/datum/job_order/order = fort.orders[id]
		if(order.kind != JOB_ORDER_KIND_HAUL || order.state != JOB_ORDER_OPEN)
			continue
		var/datum/stockpile/pile = fort.stockpile_named(order.stockpile_name)
		if(GLOB.storey_pieces_count && pile && abs(pile.storey - storey_of(H)) > DWARF_AI_MAX_STOREY_DELTA)
			continue
		if(fort.claim_order(H, order))
			controller.blackboard[BB_DWARF_HAUL_ORDER] = order
			for(var/obj/structure/job_board/board in GLOB.job_boards)
				board.update_appearance()
			return order
	return null

/// TRUE when goods are loose or crated things a hauler should carry to a stockpile.
/proc/dwarf_haul_goods(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/goods)
	if(QDELETED(goods) || goods.anchored || goods.for_merchants || goods.w_class > WEIGHT_CLASS_BULKY || !trade_category(goods) || GLOB.fortress?.work_claimed(H, goods))
		return FALSE
	var/turf/T
	if(isturf(goods.loc))
		if(!same_storey(H, goods) || controller.has_failed(goods))
			return FALSE
		T = goods.loc
	else if(istype(goods.loc, /obj/structure/closet/crate))
		var/obj/structure/closet/crate/C = goods.loc
		if(!dwarf_ai_crate_usable(H, controller, C) || controller.has_failed(goods))
			return FALSE
		T = C.loc
	else
		return FALSE
	if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, T, storey_of(goods)))
		return FALSE
	if(GLOB.fortress.stockpile_at(T, storey_of(goods)))
		return FALSE
	if(storey_locate(/obj/structure/table, T, goods))
		return FALSE
	for(var/obj/structure/trade_depot/depot as anything in GLOB.trade_depots)
		if(depot.z == T.z && same_storey(depot, goods) && get_dist(depot, T) <= 1)
			return FALSE
	return TRUE

/// The closest loose or crated goods in sight that pile takes, or null.
/proc/dwarf_haul_find(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/stockpile/pile)
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_HAUL_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(isitem(AM))
			var/obj/item/goods = AM
			if(!pile.takes(goods) || !dwarf_haul_goods(H, controller, goods))
				continue
			var/dist = get_dist(H, goods)
			if(dist < best_dist)
				best_dist = dist
				. = goods
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			var/dist = get_dist(H, AM)
			if(dist >= best_dist)
				continue
			for(var/obj/item/goods in AM.contents)
				if(pile.takes(goods) && dwarf_haul_goods(H, controller, goods))
					best_dist = dist
					. = goods
					break

/// The nearest stockpile (same storey preferred, connected storeys within DWARF_AI_MAX_STOREY_DELTA) that takes goods and has room, or null.
/proc/dwarf_haul_pile_for(mob/living/carbon/human/H, obj/item/goods, list/spot_cache)
	var/best_score = INFINITY
	for(var/datum/stockpile/S as anything in GLOB.fortress.stockpiles)
		if(stockpile_is_zone(S.kind) || S.z != H.z || !S.takes(goods))
			continue
		var/delta = GLOB.storey_pieces_count ? abs(S.storey - storey_of(H)) : 0
		if(delta > DWARF_AI_MAX_STOREY_DELTA)
			continue
		var/turf/spot = dwarf_haul_spot(H, S, spot_cache)
		if(!spot || get_dist(H, spot) > DWARF_AI_PATH_RANGE)
			continue
		var/score = get_dist(H, spot) + delta * 8
		if(score < best_score)
			best_score = score
			. = S

/// The stockpile tile nearest H with room for another thing, or null.
/proc/dwarf_haul_spot(mob/living/carbon/human/H, datum/stockpile/pile, list/spot_cache)
	if(spot_cache && (pile in spot_cache))
		return spot_cache[pile]
	var/best_dist = INFINITY
	for(var/turf/T as anything in pile.turfs())
		if(!isopenturf(T) || T.is_blocked_turf(TRUE, storey = pile.storey))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, T, pile.storey))
			continue
		var/things = 0
		for(var/obj/item/I in T)
			if(storey_of(I) == pile.storey)
				things++
		if(things >= DWARF_HAUL_TILE_MAX)
			continue
		var/dist = get_dist(H, T)
		if(dist < best_dist)
			best_dist = dist
			. = T
	if(spot_cache)
		spot_cache[pile] = .

/// Puts down whatever H was hauling where it stands and forgets the haul.
/proc/dwarf_haul_drop_where_standing(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/item/carried = controller.blackboard[BB_DWARF_HAUL_ITEM]
	if(!QDELETED(carried) && (carried in H.held_items))
		H.dropItemToGround(carried)
	controller.blackboard[BB_DWARF_HAUL_ITEM] = null
	controller.blackboard[BB_DWARF_HAUL_PILE] = null

/datum/ai_behavior/dwarf_need/haul_pick/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/goods)
	return dwarf_haul_goods(H, controller, goods) && (can_work_labor(H, FORTRESS_LABOR_HAUL) || can_work_labor(H, FORTRESS_LABOR_TIDY))

/datum/ai_behavior/dwarf_need/haul_pick/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/goods)
	if(!dwarf_haul_goods(H, controller, goods) || !dwarf_ai_take_item(H, goods, controller))
		return FALSE
	controller.blackboard[BB_DWARF_HAUL_ITEM] = goods
	return TRUE

/datum/ai_behavior/dwarf_need/haul_drop/setup(datum/ai_controller/controller, turf/spot)
	. = ..()
	if(!.)
		return FALSE
	var/datum/stockpile/pile = controller.blackboard[BB_DWARF_HAUL_PILE]
	if(pile)
		controller.blackboard["dwarf_target_storey"] = pile.storey

/datum/ai_behavior/dwarf_need/haul_drop/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/spot)
	var/obj/item/carried = controller.blackboard[BB_DWARF_HAUL_ITEM]
	var/datum/stockpile/pile = controller.blackboard[BB_DWARF_HAUL_PILE]
	if(QDELETED(carried) || !(carried in H.held_items) || QDELETED(pile) || (GLOB.storey_pieces_count && storey_of(H) != pile.storey))
		dwarf_haul_drop_where_standing(H, controller)
		return FALSE
	if(!H.transferItemToLoc(carried, spot))
		return FALSE
	carried.set_storey(pile.storey)
	controller.blackboard[BB_DWARF_HAUL_ITEM] = null
	controller.blackboard[BB_DWARF_HAUL_PILE] = null
	return TRUE

/// The AI stops running H (a player took it, or the AI let go): what it carried
/// stays in its hands, and a hauling order it held goes back on the board.
/proc/dwarf_haul_release(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	controller.blackboard[BB_DWARF_HAUL_ITEM] = null
	controller.blackboard[BB_DWARF_HAUL_PILE] = null
	controller.blackboard["dwarf_hub_item"] = null
	controller.blackboard["dwarf_blueprint_item"] = null
	controller.blackboard["dwarf_craft_item"] = null
	H?.hunting_trip?.finish(H)
	var/datum/job_order/order = controller.blackboard[BB_DWARF_HAUL_ORDER]
	controller.blackboard[BB_DWARF_HAUL_ORDER] = null
	controller.release_make_order()
	if(order && order.state == JOB_ORDER_CLAIMED && order.claimant_ref?.resolve() == H)
		order.state = JOB_ORDER_OPEN
		order.claimant_key = null
		order.claimant_name = null
		order.claimant_ref = null

#undef BB_DWARF_HAUL_ITEM
#undef BB_DWARF_HAUL_PILE
#undef BB_DWARF_HAUL_ORDER
#undef DWARF_HAUL_SIGHT
#undef DWARF_HAUL_TILE_MAX
#undef DWARF_CAMP_GATHER_MIN

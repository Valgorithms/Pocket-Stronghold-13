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
#define DWARF_HAUL_SIGHT 12
/// A stockpile tile takes no more loose things than this.
#define DWARF_HAUL_TILE_MAX 10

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
			if(spot)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/haul_drop, spot)
				return TRUE
			// The stockpile is full: put it down here and stop.
			dwarf_haul_drop_where_standing(H, controller)
			return FALSE

	if(can_work_labor(H, FORTRESS_LABOR_WORKSHOP) && dwarf_ai_craft(H, controller))
		return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_MINE) && dwarf_ai_labour(H, controller))
		return TRUE
	if(can_work_labor(H, FORTRESS_LABOR_FARM) && dwarf_ai_farm(H, controller))
		return TRUE

	if(!length(fort.stockpiles))
		return FALSE

	// Hauling a board order and tidying loose goods are two labors, so a fortress
	// can keep a dwarf on orders without also setting it to sweep the halls.
	if(can_work_labor(H, FORTRESS_LABOR_HAUL))
		var/datum/job_order/order = dwarf_haul_order(H, controller)
		if(order)
			pile = fort.stockpile_named(order.stockpile_name)
			var/same_pile_storey = pile && (!GLOB.storey_pieces_count || pile.storey == storey_of(H))
			var/obj/item/goods = same_pile_storey ? dwarf_haul_find(H, controller, pile) : null
			if(goods)
				controller.blackboard[BB_DWARF_HAUL_PILE] = pile
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/haul_pick, goods)
				return TRUE
			// Nothing of its kind left in sight: done. If the stockpile is gone or on another storey, let go of the order.
			controller.blackboard[BB_DWARF_HAUL_ORDER] = null
			if(order.claimant_key == fortress_member_key(H))
				if(same_pile_storey)
					fort.complete_order(order)
				else
					fort.unclaim_order(H, order)

	if(!can_work_labor(H, FORTRESS_LABOR_TIDY))
		return FALSE

	var/list/spot_cache = list()
	for(var/obj/item/goods in oview(DWARF_HAUL_SIGHT, H))
		if(!dwarf_haul_goods(H, controller, goods))
			continue
		pile = dwarf_haul_pile_for(H, goods, spot_cache)
		if(pile)
			controller.blackboard[BB_DWARF_HAUL_PILE] = pile
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/haul_pick, goods)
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
		if(GLOB.storey_pieces_count && pile && pile.storey != storey_of(H))
			continue
		if(fort.claim_order(H, order))
			controller.blackboard[BB_DWARF_HAUL_ORDER] = order
			for(var/obj/structure/job_board/board in GLOB.job_boards)
				board.update_appearance()
			return order
	return null

/// TRUE when goods are loose things a hauler should carry to a stockpile.
/proc/dwarf_haul_goods(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/goods)
	if(QDELETED(goods) || goods.anchored || !isturf(goods.loc) || goods.w_class > WEIGHT_CLASS_BULKY || !trade_category(goods))
		return FALSE
	if(!same_storey(H, goods) || controller.has_failed(goods))
		return FALSE
	var/turf/T = goods.loc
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

/// The closest loose goods in sight that pile takes, or null.
/proc/dwarf_haul_find(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/stockpile/pile)
	var/best_dist = INFINITY
	for(var/obj/item/goods in oview(DWARF_HAUL_SIGHT, H))
		if(!pile.takes(goods) || !dwarf_haul_goods(H, controller, goods))
			continue
		var/dist = get_dist(H, goods)
		if(dist < best_dist)
			best_dist = dist
			. = goods

/// The nearest stockpile (on the same level) that takes goods and has room, or null.
/proc/dwarf_haul_pile_for(mob/living/carbon/human/H, obj/item/goods, list/spot_cache)
	var/best_dist = INFINITY
	for(var/datum/stockpile/S as anything in GLOB.fortress.stockpiles)
		if(stockpile_is_zone(S.kind) || S.z != H.z || !S.takes(goods))
			continue
		if(GLOB.storey_pieces_count && S.storey != storey_of(H))
			continue
		var/dist = get_dist(H, locate(S.x1, S.y1, S.z))
		if(dist < best_dist && dwarf_haul_spot(H, S, spot_cache))
			best_dist = dist
			. = S

/// The stockpile tile nearest H with room for another thing, or null.
/proc/dwarf_haul_spot(mob/living/carbon/human/H, datum/stockpile/pile, list/spot_cache)
	if(spot_cache && (pile in spot_cache))
		return spot_cache[pile]
	var/best_dist = INFINITY
	for(var/turf/T as anything in pile.turfs())
		if(!isopenturf(T) || T.is_blocked_turf(TRUE, storey = pile.storey))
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
	if(!dwarf_haul_goods(H, controller, goods) || !H.put_in_hands(goods))
		return FALSE
	controller.blackboard[BB_DWARF_HAUL_ITEM] = goods
	return TRUE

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

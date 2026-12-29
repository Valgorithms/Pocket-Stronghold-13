// What the workshops make while nobody orders anything (Fortress Mode): tools the fortress is short of,
// statues for the merchants, bars out of ore, arms for the squads. The overseer posts these on the job
// board like anybody's work orders, and any dwarf who may work there takes them up. It keeps no more than
// a few there at once, and leaves the orders of players alone.

/// How many statues the overseer has made for the merchants before it waits for a caravan.
#define OVERSEER_WARES 14
/// How many of a thing one order asks for at most.
#define OVERSEER_BATCH 3
/// Its own orders on the board at once.
#define OVERSEER_ORDERS 5
/// Planks and bricks it likes to have ready.
#define OVERSEER_PLANKS 24
#define OVERSEER_BRICKS 24
/// From this near its bench a crafter sees all it needs.
#define OVERSEER_BENCH_NEAR 8

/obj/item
	/// TRUE for goods the fortress made to be sold: dwarves carry them to the trade depot.
	var/for_merchants = FALSE

/datum/overseer
	/// Item path = id of its order on the job board.
	var/list/own_orders = list()
	/// Weak references to the goods made for the merchants.
	var/tmp/list/wares = list()

/// How many of each kind of thing the fortress owns, wherever it is: path = count.
/datum/overseer/proc/count_things(list/paths)
	. = list()
	var/checked = 0
	for(var/obj/item/I as anything in GLOB.world_items)
		if(!(++checked % 500))
			CHECK_TICK
		if(QDELETED(I))
			continue
		var/turf/T = get_turf(I)
		if(T?.z != z0)
			continue
		for(var/path in paths)
			if(istype(I, path))
				.[path]++
				break

/// TRUE when there is less of what ("planks" or "bricks") than the overseer likes to have ready, times as often, and something to make it of.
/datum/overseer/proc/short_of(what, times = 1)
	if(what == "planks")
		return stocks["planks"] < OVERSEER_PLANKS * times && stocks["logs"] > 0
	return stocks["bricks"] < OVERSEER_BRICKS * times && stocks["rocks"] >= 3

/// The tools a fortress of so many hands wants: path = list(name, how many, its id among the caravans' goods).
/datum/overseer/proc/tools_wanted()
	var/hands = max(GLOB.fortress.population(), 1)
	return list(
		/obj/item/pickaxe = list("pickaxe", 2 + round(hands / 5), "pickaxe"),
		/obj/item/axe = list("axe", 1 + round(hands / 8), "axe"),
		/obj/item/builder_hammer = list("builder's hammer", 1 + round(hands / 5), "builder_hammer"),
		/obj/item/shovel = list("shovel", 1 + round(hands / 8), "shovel"),
		/obj/item/chisel = list("chisel", 1 + round(hands / 8), "chisel"),
		/obj/item/hoe = list("hoe", 1 + round(hands / 10), "hoe"),
		/obj/item/smithing_hammer = list("smithing hammer", 1, "smithing_hammer"),
		/obj/item/tongs = list("pair of tongs", 1, "tongs"))

/// Path = list(name, how many more are needed), the most pressing first.
/datum/overseer/proc/things_wanted()
	. = list()
	var/list/tools = tools_wanted()
	var/list/arms = arms_wanted()
	var/list/have = count_things(tools + arms + list(/obj/item/statue))
	// The smelter comes first in a smithy: its bars go into the rest of it.
	if(stocks["ore"] >= 1 && smelter_stands())
		.[/obj/item/ingot] = list("metal ingot", OVERSEER_BATCH)
	if(count_done("smithy") && count_done("workshop"))
		if(stocks["bars"] >= 1 || forging)
			// The harder pick comes before everything else: it opens the next level.
			if(kept_ingot || better_pick_begun || (hard_bar && hard_picks < hard_picks_wanted()))
				.[/obj/item/pickaxe] = list("pickaxe", 1)
			for(var/path in tools)
				if(have[path] < tools[path][2] && !.[path])
					.[path] = list(tools[path][1], tools[path][2] - have[path])
			for(var/path in arms)
				if(have[path] < arms[path][2])
					.[path] = list(arms[path][1], arms[path][2] - have[path])
	if(crafts_table() && have[/obj/item/statue] < OVERSEER_WARES && (stocks["bricks"] >= 6 || stocks["rocks"] >= 6))
		.[/obj/item/statue/stone] = list("stone statue", OVERSEER_WARES - have[/obj/item/statue])

/// The first of its craft workshops with a craftsdwarf's table, whether the rest of it stands or not, or null.
/datum/overseer/proc/crafts_table()
	RETURN_TYPE(/datum/overseer_room)
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.plan == "crafts" && (room.stage == OVERSEER_DONE || (1 in room.built)))
			return room
	return null

/// The first of its smithies with a smelter, whether the rest of it stands or not, or null.
/datum/overseer/proc/smelter_stands()
	RETURN_TYPE(/datum/overseer_room)
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.plan == "smithy" && (room.stage == OVERSEER_DONE || (1 in room.built)))
			return room
	return null

/// Puts what is wanted on the job board, and takes down what no longer is.
/datum/overseer/proc/keep_orders()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/wanted = things_wanted()
	for(var/path in own_orders.Copy())
		var/datum/job_order/order = fort.orders[own_orders[path]]
		if(!order || order.state == JOB_ORDER_DONE || !wanted[path])
			own_orders -= path
			if(order)
				fort.orders -= order.id
	for(var/path in wanted)
		if(own_orders[path])
			continue
		if(length(own_orders) >= OVERSEER_ORDERS || fort.open_order_count() >= JOB_BOARD_MAX_OPEN)
			break
		var/list/want = wanted[path]
		var/datum/job_order/order = new
		order.id = "[fort.next_order_id++]"
		order.poster_name = "the fortress"
		order.last_period = work_period_id(order.frequency)
		order.kind = JOB_ORDER_KIND_MAKE
		order.make_path = path
		order.amount = min(want[2], OVERSEER_BATCH)
		order.text = "Make [order.amount] [order.amount == 1 ? want[1] : many_of(want[1])]."
		fort.orders[order.id] = order
		own_orders[path] = order.id

/// "axe" becomes "axes", and "pair of boots" "pairs of boots".
/datum/overseer/proc/many_of(name)
	return findtext(name, "pair of ") == 1 ? "pairs of [copytext(name, 9)]" : "[name]s"

/datum/overseer/proc/orders_to_list()
	. = list()
	for(var/path in own_orders)
		.["[path]"] = own_orders[path]

/datum/overseer/proc/orders_from_list(list/saved)
	own_orders = list()
	for(var/text in saved)
		var/path = text2path(text)
		if(ispath(path, /obj/item) && istext(saved[text]))
			own_orders[path] = saved[text]

/// Called for everything the fortress makes: the statues it ordered for the merchants go to the depot.
/datum/overseer/proc/note_made(obj/item/O)
	if(!istype(O, /obj/item/statue/stone) || !own_orders[/obj/item/statue/stone])
		return
	O.for_merchants = TRUE
	wares += WEAKREF(O)

/// Goes to the bench of an order of the overseer's when it is too far off to be seen. TRUE when H is on its way.
/proc/dwarf_ai_go_to_workshop(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/overseer/overseer = GLOB.fortress.overseer
	var/list/wanted = length(overseer?.own_orders) ? overseer.busy_rooms(H) : null
	for(var/id in wanted)
		for(var/datum/overseer_room/room as anything in overseer.rooms)
			if(room.plan != id || (room.stage != OVERSEER_DONE && room != overseer.crafts_table() && room != overseer.smelter_stands()))
				continue
			var/turf/T = overseer.room_spot(room, 2, 2)
			if(controller.has_failed(T) || (storey_of(H) == room.storey && get_dist(H, T) <= OVERSEER_BENCH_NEAR))
				continue
			if(get_dist(H, T) > DWARF_AI_PATH_RANGE)
				if(dwarf_ai_by_the_stairs(H, controller))
					return TRUE
				continue
			controller.blackboard["dwarf_target_storey"] = room.storey
			controller.queue_behavior(/datum/ai_behavior/dwarf_march, T)
			return TRUE
	return FALSE

/// The rooms of the overseer's orders that H could work on.
/datum/overseer/proc/busy_rooms(mob/living/carbon/human/H)
	. = list()
	for(var/path in own_orders)
		var/datum/job_order/order = GLOB.fortress.orders[own_orders[path]]
		if(order?.state == JOB_ORDER_OPEN || (order?.state == JOB_ORDER_CLAIMED && order.claimant_key == fortress_member_key(H)))
			. |= ispath(path, /obj/item/statue) ? "crafts" : "smithy"

/// Makes planks or bricks before somebody waits for them, whichever H has the tool for. Idle hands lay in more: times as much.
/proc/dwarf_ai_stock_up(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, times = 1)
	var/datum/overseer/overseer = GLOB.fortress?.overseer
	if(!overseer?.enabled)
		return FALSE
	var/planks = overseer.short_of("planks", times)
	var/bricks = overseer.short_of("bricks", times)
	if(planks && bricks && !dwarf_ai_tool(H, TOOL_AXE) && dwarf_ai_tool(H, TOOL_CHISEL))
		return dwarf_ai_work_up(H, controller, /obj/item/stack/ore/stone, TOOL_CHISEL)
	return (planks && dwarf_ai_work_up(H, controller, /obj/item/log, TOOL_AXE)) || (bricks && dwarf_ai_work_up(H, controller, /obj/item/stack/ore/stone, TOOL_CHISEL))

#undef OVERSEER_WARES
#undef OVERSEER_BATCH
#undef OVERSEER_ORDERS
#undef OVERSEER_PLANKS
#undef OVERSEER_BRICKS
#undef OVERSEER_BENCH_NEAR

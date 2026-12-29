// Trade and the fortress's dealings with others, while no player leads it (Fortress Mode).
//
// Dwarves carry what was made for the merchants to the trade depot. When a caravan is there the broker,
// or anybody while there is none, walks over and buys what the fortress is short of. The leader meets the
// liaison, sends for caravans, answers petitions and fills the offices. A fortress led by a player is
// left to them, and nobody sells anything but the wares made for it.

/// How often the broker tries the merchants again.
#define OVERSEER_DEAL_WAIT (90 SECONDS)
/// The merchants never refuse this much more than what they give.
#define OVERSEER_FAIR_PRICE 1.5
/// What they buy has to be worth this share of what they give, while there is time to wait for a better deal.
#define OVERSEER_WORTH_IT 0.4
/// Wares at the depot that make it worth sending for a caravan.
#define OVERSEER_LOAD 3
/// So long before a caravan leaves, wares it had nothing for become a gift.
#define OVERSEER_GIFT_TIME (4 MINUTES)
/// With fewer seeds of plump helmets than this about, they buy some.
#define OVERSEER_SEEDS_FEW 8
/// How long petitions wait for a player's answer.
#define OVERSEER_PETITION_WAIT 3

/datum/overseer
	/// When somebody may try the next deal.
	var/tmp/next_deal = 0
	/// Weak reference to the unplayed dwarf who speaks for the fortress while nobody leads it.
	var/tmp/datum/weakref/acting_leader

// ---- the leader ----------------------------------------------------------------------------

/// The unplayed dwarf who leads the fortress, or null when a player does or nobody can.
/datum/overseer/proc/leader()
	RETURN_TYPE(/mob/living/carbon/human)
	var/datum/fortress_state/fort = GLOB.fortress
	if(fort.played_leader())
		return null
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == CONSCIOUS && dwarf_ai_running(H) && fort.is_leader(H))
			return H
	if(fort.leader_alive())
		return null
	// Nobody leads: the dwarf who knows most about trade speaks for them all.
	acting_leader = null
	var/mob/living/carbon/human/best = best_for_office(/datum/skill/appraisal)
	if(best)
		acting_leader = WEAKREF(best)
	return best

/// What each office asks of who holds it.
/proc/overseer_offices()
	var/static/list/offices = list(
		FORTRESS_POSITION_BROKER = /datum/skill/appraisal,
		FORTRESS_POSITION_COMMANDER = /datum/skill/melee,
		FORTRESS_POSITION_DOCTOR = /datum/skill/medicine,
		FORTRESS_POSITION_MANAGER = /datum/skill/construction,
		FORTRESS_POSITION_SCHOLAR = /datum/skill/writing,
		FORTRESS_POSITION_SHERIFF = /datum/skill/melee)
	return offices

/// Every round: fills the offices and answers petitions.
/datum/overseer/proc/do_business()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/leader = leader()
	if(!leader)
		return
	var/list/offices = overseer_offices()
	for(var/id in fort.appointable_positions())
		if(!offices[id] || fort.position_holder(id))
			continue
		var/mob/living/carbon/human/best = best_for_office(offices[id], leader)
		if(best)
			fort.appoint_position(leader, id, best)
	for(var/list/petition as anything in fort.petitions.Copy())
		if(fort.caravan_minutes < petition["asked"] + OVERSEER_PETITION_WAIT)
			continue
		// A promise is given only when it can be kept: the room is asked for at once.
		switch(petition["kind"])
			if("tavern")
				if(!count_rooms("hall"))
					ask_for("hall")
			if("temple")
				if(!count_rooms("temple"))
					ask_for("temple")
			if("guildhall")
				fort.answer_petition(petition["id"], FALSE, leader.real_name)
				continue
		fort.answer_petition(petition["id"], TRUE, leader.real_name)

/// Has this room begun next, wanted or not, unless something was asked for already.
/datum/overseer/proc/ask_for(id)
	if(asked_for)
		return FALSE
	asked_for = id
	asked_firmly = TRUE
	return TRUE

/// The unplayed dwarf best at skill who holds no office yet, or null. The leader comes last.
/datum/overseer/proc/best_for_office(skill, mob/living/carbon/human/leader)
	RETURN_TYPE(/mob/living/carbon/human)
	var/datum/fortress_state/fort = GLOB.fortress
	var/best_level = -INFINITY
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD || H.is_child() || !dwarf_ai_running(H))
			continue
		var/level = H.get_skill_level(skill) * 10
		if(H == leader)
			level -= 5
		for(var/id in fort.positions)
			if(fort.holds_position(H, id))
				level -= 100
		if(level > best_level && level > -50)
			best_level = level
			. = H

/// What the leader has to do at the depot now: "agree" with the liaison, "send" a messenger, or null.
/datum/overseer/proc/leaders_errand()
	var/datum/fortress_state/fort = GLOB.fortress
	if(fort.caravan)
		return (fort.caravan.liaison && !fort.caravan.signed) ? "agree" : null
	return (length(wares_at_depot()) >= OVERSEER_LOAD && civ_to_call()) ? "send" : null

/// The nearest civilization a messenger can go to now, or null.
/datum/overseer/proc/civ_to_call()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/list/trader in fortress_traders())
		var/civ = trader["civ"]
		if((civ in fort.civ_tribute) || (civ in fort.called_caravans) || fort.foreign_refusal(trader, TRUE))
			continue
		if(isnum(fort.messengers[civ]) && fort.caravan_minutes < fort.messengers[civ] + CARAVAN_YEAR_MINUTES)
			continue
		return civ
	return null

/// The leader does what brought them to the depot. TRUE when something came of it.
/datum/overseer/proc/run_errand(mob/living/carbon/human/leader)
	var/datum/fortress_state/fort = GLOB.fortress
	switch(leaders_errand())
		if("agree")
			for(var/id in fort.caravan.draft.Copy())
				fort.set_draft_request(leader, id, 0)
			fort.set_draft_request(leader, "iron", 3)
			fort.set_draft_request(leader, "copper", 3)
			fort.set_draft_request(leader, "pickaxe", 1)
			if(stocks["food"] < fort.population() * 6)
				fort.set_draft_request(leader, "plump_helmet", 3)
			return fort.sign_agreement(leader)
		if("send")
			return fort.send_messenger(leader, civ_to_call())
	return FALSE

/// A player asks for trade through Ada. Returns what Ada says.
/datum/overseer/proc/call_traders(mob/living/carbon/human/speaker)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fortress_trade_depot())
		return "We have no trade depot yet, so nobody would stop here."
	if(fort.caravan)
		return length(wares_at_depot()) ? "The merchants are here. We take our wares to them." : "The merchants are here, but we have nothing at the depot to sell."
	var/civ = civ_to_call()
	if(!civ)
		return "Nobody would come if we asked now. We must be worth the trip first."
	var/mob/living/carbon/human/sender = fort.is_leader(speaker) ? speaker : leader()
	if(!sender || !fort.send_messenger(sender, civ))
		return "Only the leader can send a messenger."
	return "A messenger goes to [civ] to ask for a caravan."

// ---- buying ----------------------------------------------------------------------------------

/// The wares lying at the depot that the caravan there would take.
/datum/overseer/proc/wares_at_depot()
	. = list()
	var/datum/caravan/caravan = GLOB.fortress.caravan
	for(var/obj/item/I as anything in GLOB.fortress.depot_goods())
		if(I.for_merchants && !I.foreign_goods && !(caravan && race_refuses(caravan.race, I)))
			. += I

/// What the fortress would buy, most pressing first: id of a caravan's good = how many.
/datum/overseer/proc/shopping_list()
	. = list()
	var/pop = max(GLOB.fortress.population(), 1)
	var/list/tools = tools_wanted()
	var/list/have = count_things(tools)
	// A tool nobody has, iron for a pick that goes deeper, then bars when they run out, then more tools.
	for(var/path in tools)
		if(!have[path])
			.[tools[path][3]] = 1
	if(wants_iron())
		.["iron"] = 4
	var/list/awaited = metals_awaited()
	if(awaited[/datum/material/iron])
		.["iron"] += awaited[/datum/material/iron]
	if(awaited[/datum/material/copper])
		.["copper"] = awaited[/datum/material/copper]
	// An anvil takes five of one metal.
	if(!count_done("smithy") && bars_of[smithy_metal()] < 6)
		.["copper"] = 6
	if(stocks["bars"] < 6)
		.["copper"] = 6
		.["iron"] = 6
	for(var/path in tools)
		if(have[path] < tools[path][2])
			.[tools[path][3]] = tools[path][2] - have[path]
	// Without seeds of what can be eaten raw there is nothing to sow against hunger.
	if(GLOB.growables_kept[/obj/item/growable/seeds/plump_helmet] < OVERSEER_SEEDS_FEW)
		.["seeds_plump_helmet"] = OVERSEER_SEEDS_FEW
	var/hungry = pop * 6 - stocks["food"]
	if(hungry > 0)
		for(var/id in list("plump_helmet", "potato", "turnip", "carrot", "sausage"))
			.[id] = CEILING(hungry / 3, 1)
	.["iron"] = 12
	.["copper"] = 12
	if(stocks["planks"] < 30)
		.["planks"] = 3
	if(stocks["cloth"] < 10)
		.["wool"] = 3
	.["bandages"] = 2
	.["beer"] = pop
	.["flux"] = 2
	.["bricks"] = 4

/// TRUE while no pick goes into the deepest rock and there is no bar to make one of.
/datum/overseer/proc/wants_iron()
	return !kept_ingot?.resolve() && !dwarf_ai_pick_bites(pick_hardness, -OVERSEER_LEVELS)

/// Buys what is on the shopping list for the wares at the depot, as user. TRUE when the merchants agreed.
/datum/overseer/proc/deal(mob/living/carbon/human/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/caravan/caravan = fort.caravan
	next_deal = world.time + OVERSEER_DEAL_WAIT
	// Somebody is putting a deal together.
	if(!caravan || !fort.may_trade(user) || length(caravan.offered) || length(caravan.wanted))
		return FALSE
	var/list/goods = list()
	var/worth = 0
	var/weight = 0
	for(var/obj/item/I as anything in wares_at_depot())
		if(fort.deal_overweight(weight + trade_weight(I), 0))
			break
		goods[I] = fort.trade_value_of(I)
		worth += goods[I]
		weight += trade_weight(I)
	if(!length(goods))
		return FALSE
	var/spent = 0
	var/list/buying = list()
	var/list/wanted = shopping_list()
	for(var/id in wanted)
		var/price = fort.caravan_price(id)
		if(price <= 0 || !caravan.stock[id])
			continue
		var/count = min(wanted[id], caravan.stock[id], round((worth / OVERSEER_FAIR_PRICE - spent) / price))
		if(count > 0)
			buying[id] = count
			spent += price * count
	. = FALSE
	var/list/giving = list()
	var/given = 0
	sortTim(goods, GLOBAL_PROC_REF(cmp_numeric_asc), TRUE)
	for(var/obj/item/I as anything in goods)
		if(given >= spent * OVERSEER_FAIR_PRICE)
			break
		giving += I
		given += goods[I]
	// A statue for a flask of beer is no bargain: it waits for other merchants, unless these are about to go.
	if(length(buying) && spent < given * OVERSEER_WORTH_IT && caravan.leaves_at - world.time >= OVERSEER_GIFT_TIME)
		return FALSE
	if(length(buying))
		for(var/obj/item/I as anything in giving)
			caravan.offered[REF(I)] = WEAKREF(I)
		for(var/id in buying)
			caravan.wanted[id] = buying[id]
		. = fort.make_trade(user)
	else if(caravan.leaves_at - world.time < OVERSEER_GIFT_TIME)
		for(var/obj/item/I as anything in goods)
			caravan.offered[REF(I)] = WEAKREF(I)
		. = fort.give_gift(user)
	if(!.)
		caravan.offered.Cut()
		caravan.wanted.Cut()
		caravan.counter.Cut()

// ---- what dwarves do about it ----------------------------------------------------------------

/// Carries wares to the depot, trades, or runs the leader's errand there. TRUE when H is busy with it.
/proc/dwarf_ai_sell(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/overseer/overseer = fort?.overseer
	var/obj/structure/trade_depot/D = fortress_trade_depot()
	if(!overseer?.enabled || !D || D.z != H.z || controller.has_failed(D))
		return FALSE
	var/near = get_dist(H, D) <= DWARF_AI_PATH_RANGE && dwarf_ai_storey_near(H, D)
	// Something it is carrying there already.
	var/datum/weakref/ref = controller.blackboard["dwarf_ware"]
	var/obj/item/ware = ref?.resolve()
	if(ware && (ware in H.held_items) && near)
		var/turf/spot = dwarf_ai_depot_spot(H, controller, D)
		if(spot)
			controller.blackboard["dwarf_target_storey"] = storey_of(D)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/ware_drop, spot)
			return TRUE
		H.dropItemToGround(ware)
	controller.blackboard["dwarf_ware"] = null
	if(!near || !fort.burrow_allows_tile(H, get_turf(D), storey_of(D)))
		return FALSE
	if(fort.is_leader(H) && overseer.leader() == H && overseer.leaders_errand())
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/depot_errand, D)
		return TRUE
	if(fort.caravan && world.time >= overseer.next_deal && fort.may_trade(H) && !fort.work_claimed(H, "trade"))
		var/mob/living/broker = fort.position_holder(FORTRESS_POSITION_BROKER)
		// The broker's work, unless they are asleep or hurt.
		if((!broker || broker == H || broker.stat != CONSCIOUS) && length(overseer.wares_at_depot()))
			fort.claim_work(H, "trade")
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/depot_deal, D)
			return TRUE
	if(!can_work_labor(H, FORTRESS_LABOR_HAUL) && !can_work_labor(H, FORTRESS_LABOR_TIDY))
		return FALSE
	var/best_dist = INFINITY
	ware = null
	for(var/datum/weakref/other as anything in overseer.wares)
		var/obj/item/I = other.resolve()
		if(!I || I.anchored || !isturf(I.loc) || I.z != H.z || controller.has_failed(I) || fort.work_claimed(H, I) || !dwarf_ai_storey_near(H, I))
			continue
		if(same_storey(I, D) && get_dist(I, D) <= 1)
			continue
		var/dist = dwarf_ai_storey_dist(H, I)
		if(dist < best_dist && get_dist(H, I) <= DWARF_AI_PATH_RANGE)
			best_dist = dist
			ware = I
	if(!ware)
		return FALSE
	fort.claim_work(H, ware)
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/ware_pick, ware)
	return TRUE

/// The tile at depot D with the fewest things on it, or null.
/proc/dwarf_ai_depot_spot(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/trade_depot/D)
	RETURN_TYPE(/turf)
	var/storey = storey_of(D)
	var/fewest = INFINITY
	for(var/turf/T as anything in RANGE_TURFS(1, D))
		if(controller.has_failed(T) || T.is_blocked_turf(TRUE, storey = storey))
			continue
		var/things = 0
		for(var/obj/item/I in storey_contents_at(T, storey))
			things++
		if(things < fewest)
			fewest = things
			. = T

/datum/ai_behavior/dwarf_need/ware_pick/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I)
	return !QDELETED(I) && isturf(I.loc) && !I.anchored && !GLOB.fortress.work_claimed(H, I)

/datum/ai_behavior/dwarf_need/ware_pick/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I)
	if(!dwarf_ai_take_item(H, I, controller))
		return FALSE
	controller.blackboard["dwarf_ware"] = WEAKREF(I)
	controller.blackboard["dwarf_next_think"] = 0
	return TRUE

/datum/ai_behavior/dwarf_need/ware_drop/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/spot)
	var/datum/weakref/ref = controller.blackboard["dwarf_ware"]
	var/obj/item/ware = ref?.resolve()
	controller.blackboard["dwarf_ware"] = null
	if(!ware || !(ware in H.held_items) || !H.transferItemToLoc(ware, spot))
		return FALSE
	ware.set_storey(storey_of(H))
	return TRUE

/datum/ai_behavior/dwarf_need/depot_deal/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/trade_depot/D)
	return !QDELETED(D) && GLOB.fortress.caravan && GLOB.fortress.may_trade(H)

/datum/ai_behavior/dwarf_need/depot_deal/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/trade_depot/D)
	GLOB.fortress.overseer.deal(H)
	return TRUE

/datum/ai_behavior/dwarf_need/depot_errand/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/trade_depot/D)
	return !QDELETED(D) && GLOB.fortress.overseer.leaders_errand()

/datum/ai_behavior/dwarf_need/depot_errand/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/trade_depot/D)
	return GLOB.fortress.overseer.run_errand(H)

#undef OVERSEER_DEAL_WAIT
#undef OVERSEER_FAIR_PRICE
#undef OVERSEER_WORTH_IT
#undef OVERSEER_LOAD
#undef OVERSEER_GIFT_TIME
#undef OVERSEER_SEEDS_FEW
#undef OVERSEER_PETITION_WAIT

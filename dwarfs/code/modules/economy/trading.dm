// Trading with a caravan at the depot (NPC economy steps E1 and E2), after Dwarf
// Fortress's trade screen.
//
// - Offer a trade: the merchants take it when their profit clears a margin. The
//   margin starts at TRADE_BASE_MARGIN and falls with the trader's appraisal and the
//   merchants' mood; a deal giving them TRADE_ALWAYS_MARGIN or more is always taken.
// - Refused: the merchants may counter by asking for more of the goods at the depot.
//   The trader accepts or rejects the counteroffer, or changes the deal. Making the
//   same refused offer again straight away annoys them; at the bottom of their mood
//   they leave insulted and relations fall.
// - Gift: goods the fortress made (not goods bought from a caravan) given for nothing.
//   Gifts cheer the merchants, raise relations, count as exported wealth and make next
//   year's caravan bring more.
// - Seize: takes the goods asked for and the merchants leave at once. Relations fall,
//   the goods are marked stolen and count as the civilization's loss
//   (foreign_trade.dm). The home civilization's caravan cannot be robbed.
// - Goods a caravan's race refuses (foreign_trade.dm) stop the deal.
// - Weight: the wagon carries CARAVAN_CAPACITY. What it has, less what it sells, plus
//   what it buys must fit.

/// Profit the merchants want, as a share of what they hand over, before skill and mood.
#define TRADE_BASE_MARGIN 0.25
/// A deal with this much profit is always taken.
#define TRADE_ALWAYS_MARGIN 0.5
/// How soon after a refusal the same offer annoys the merchants.
#define TRADE_REPEAT_TIME (60 SECONDS)

/obj/item
	/// The civilization a caravan bought this from, so it cannot be gifted back.
	var/foreign_goods
	/// TRUE when seized from a caravan.
	var/stolen_goods = FALSE

/// How heavy an item is to carry off in a wagon.
/proc/trade_weight(obj/item/I)
	var/weight = max(I.w_class, 1)
	if(isstack(I))
		var/obj/item/stack/S = I
		weight = max(round(S.amount * weight / 10, 1), 1)
	return weight

/// Weight of one unit of a caravan good.
/proc/caravan_good_weight(id)
	var/static/list/weights = list()
	if(isnull(weights[id]))
		var/obj/item/I = embark_make_supply(id, null)
		weights[id] = I ? trade_weight(I) : 0 // animals walk
		qdel(I)
	return weights[id]

/// What the wagon carries now.
/datum/caravan/proc/load()
	. = 0
	for(var/id in stock)
		. += caravan_good_weight(id) * stock[id]

/// TRUE when user may trade: the broker, anyone when there is no broker, or any player
/// dwarf when the broker is an unplayed AI dwarf.
/datum/fortress_state/proc/may_trade(mob/user)
	if(!isliving(user) || user.stat != CONSCIOUS)
		return FALSE
	var/mob/living/broker = position_holder(FORTRESS_POSITION_BROKER)
	if(broker)
		if(holds_position(user, FORTRESS_POSITION_BROKER))
			return TRUE
		return fortress_position_is_npc(broker)
	return TRUE

/// Effective appraisal skill level for a trade: uses the living AI broker's appraisal if higher.
/datum/fortress_state/proc/effective_appraisal_level(mob/user)
	var/level = user ? user.get_skill_level(/datum/skill/appraisal) : SKILL_LEVEL_NONE
	var/mob/living/broker = position_holder(FORTRESS_POSITION_BROKER)
	if(broker && fortress_position_is_npc(broker))
		level = max(level, broker.get_skill_level(/datum/skill/appraisal))
	return level

/// Fortress goods the merchants could take: items on the depot's tiles and in
/// crates there. Items holding other items must be emptied first.
/datum/fortress_state/proc/depot_goods()
	. = list()
	var/obj/structure/trade_depot/D = caravan?.depot_obj() || fortress_trade_depot()
	if(!D)
		return
	for(var/turf/T in range(1, D))
		for(var/atom/movable/A as anything in T)
			if(!same_storey(A, D))
				continue
			if(isitem(A))
				var/obj/item/I = A
				if(!I.anchored && !(locate(/obj/item) in I))
					. += I
			else if(istype(A, /obj/structure/closet))
				for(var/obj/item/I in A)
					if(!(locate(/obj/item) in I))
						. += I

/// The offered goods still at the depot.
/datum/fortress_state/proc/offered_goods()
	. = list()
	if(!caravan)
		return
	var/list/goods = depot_goods()
	for(var/ref in caravan.offered)
		var/datum/weakref/W = caravan.offered[ref]
		var/obj/item/I = W?.resolve()
		if(I && (I in goods))
			. += I

/// True value and weight of the deal: list(given, taken, given weight, taken weight).
/datum/fortress_state/proc/deal_values(list/extra)
	var/given = 0
	var/taken = 0
	var/given_weight = 0
	var/taken_weight = 0
	if(!caravan)
		return list(0, 0, 0, 0)
	var/list/giving = offered_goods()
	if(extra)
		giving |= extra
	for(var/obj/item/I as anything in giving)
		given += trade_value_of(I)
		given_weight += trade_weight(I)
	for(var/id in caravan.wanted)
		taken += caravan_price(id) * caravan.wanted[id]
		taken_weight += caravan_good_weight(id) * caravan.wanted[id]
	return list(given, taken, given_weight, taken_weight)

/// The profit the merchants want from user's deal, as a share of what they hand over.
/datum/fortress_state/proc/trade_margin(mob/user)
	var/level = effective_appraisal_level(user)
	var/mood = caravan ? caravan.mood : 0
	return clamp(TRADE_BASE_MARGIN - 0.02 * (level - 1) - 0.02 * mood, 0, TRADE_ALWAYS_MARGIN)

/// TRUE when the merchants accept giving taken for given.
/datum/fortress_state/proc/deal_acceptable(given, taken, mob/user)
	if(taken <= 0)
		return given > 0
	var/profit = (given - taken) / taken
	return profit >= TRADE_ALWAYS_MARGIN || profit >= trade_margin(user)

/// Weight over what the wagon can carry after the deal; 0 when it fits.
/datum/fortress_state/proc/deal_overweight(given_weight, taken_weight)
	if(!caravan)
		return 0
	return max(caravan.load() - taken_weight + given_weight - caravan.capacity, 0)

/// The deal as text, to spot the same offer made twice.
/datum/fortress_state/proc/deal_signature()
	var/list/parts = list()
	for(var/obj/item/I as anything in offered_goods())
		parts += REF(I)
	for(var/id in caravan.wanted)
		parts += "[id]=[caravan.wanted[id]]"
	sortTim(parts, GLOBAL_PROC_REF(cmp_text_asc))
	return parts.Join(";")

/// Changes the merchants' mood. At the bottom they leave insulted.
/datum/fortress_state/proc/change_caravan_mood(amount)
	if(!caravan)
		return
	caravan.mood = clamp(caravan.mood + amount, CARAVAN_MOOD_MIN, CARAVAN_MOOD_MAX)
	if(caravan.mood <= CARAVAN_MOOD_MIN)
		caravan_relations_change(-5)
		caravan_leave("The merchants from [caravan.civ_name] have had enough haggling and leave insulted.")

/// Makes the deal. Returns TRUE if the merchants agree. A refusal may leave a
/// counteroffer in caravan.counter.
/datum/fortress_state/proc/make_trade(mob/user)
	if(!caravan || !may_trade(user))
		return FALSE
	caravan.counter.Cut()
	var/list/giving = offered_goods()
	caravan.offered.Cut()
	for(var/obj/item/I as anything in giving)
		caravan.offered[REF(I)] = WEAKREF(I)
	for(var/id in caravan.wanted.Copy())
		var/have = caravan.stock[id] || 0
		if(have <= 0 || !isnum(caravan.wanted[id]) || caravan.wanted[id] <= 0)
			caravan.wanted -= id
		else if(caravan.wanted[id] > have)
			caravan.wanted[id] = have
	if(!caravan.wanted.len)
		if(giving.len)
			to_chat(user, span_warning("You ask for nothing in return. To give the goods away, offer them as a gift."))
		return FALSE
	if(check_refused_goods(user, giving))
		return FALSE
	var/list/values = deal_values()
	var/given = values[1]
	var/taken = values[2]
	var/over = deal_overweight(values[3], values[4])
	if(over)
		to_chat(user, span_warning("The wagon cannot carry that much: it is [over] over what it can take."))
		return FALSE
	if(!deal_acceptable(given, taken, user))
		refuse_trade(user, giving)
		return FALSE
	var/obj/structure/trade_depot/D = caravan.depot_obj()
	var/turf/drop = get_turf(D)
	if(!D || !drop)
		to_chat(user, span_warning("There is no trade depot."))
		return FALSE
	var/drop_storey = storey_of(D)
	record_deal(giving, caravan.wanted)
	hand_over(user, D, giving)
	for(var/obj/item/I as anything in giving)
		qdel(I)
	var/list/received = list()
	for(var/id in caravan.wanted)
		var/count = min(caravan.wanted[id], caravan.stock[id] || 0)
		for(var/n in 1 to count)
			if(caravan_lead_animal(id, D))
				continue
			var/obj/item/bought = embark_make_supply(id, drop)
			if(bought)
				if(drop_storey)
					bought.set_storey(drop_storey)
				bought.foreign_goods = caravan.civ_name
				received += bought
		caravan.stock[id] -= count
		if(caravan.stock[id] <= 0)
			caravan.stock -= id
	unload(D, received)
	caravan.offered.Cut()
	caravan.wanted.Cut()
	caravan.last_refused = null
	exported_wealth += given
	merchant_profit += given - taken
	caravan.profit += given - taken
	if(taken <= 0 || (given - taken) / taken >= TRADE_BASE_MARGIN)
		change_caravan_mood(1)
		caravan_relations_change(1)
	if(!caravan.traded)
		caravan.traded = TRUE
		caravans_traded++
	if(!trade_enabled)
		trade_enabled = TRUE
		add_chronicle("The fortress traded with a caravan for the first time.")
	train_appraisal(user, given + taken)
	to_chat(user, span_notice("The merchants agree. They load the fortress's goods and leave theirs at the depot."))
	log_game("Caravan trade by [key_name(user)]: gave [given], took [taken].")
	return TRUE

/// A refused deal: the merchants grow annoyed at a repeat, then try a counteroffer.
/datum/fortress_state/proc/refuse_trade(mob/user, list/giving)
	var/signature = deal_signature()
	if(signature == caravan.last_refused && world.time < caravan.last_refused_at + TRADE_REPEAT_TIME)
		to_chat(user, span_warning("The merchants are annoyed that you offer the same deal again."))
		change_caravan_mood(-1)
		if(!caravan)
			return
	caravan.last_refused = signature
	caravan.last_refused_at = world.time
	var/list/extra = counteroffer(user, giving)
	if(!length(extra))
		to_chat(user, span_warning("The merchants refuse, and there is nothing else at the depot they want for it."))
		return
	for(var/obj/item/I as anything in extra)
		caravan.counter[REF(I)] = WEAKREF(I)
	var/list/names = list()
	for(var/obj/item/I as anything in extra)
		names += "\a [I]"
	to_chat(user, span_notice("The merchants refuse, but would take it if you added [english_list(names)]."))

/// Fortress goods at the depot the merchants would add to make the deal: the
/// cheapest single item that is enough, or else the most valuable goods until it
/// is, within the wagon's weight. Empty if nothing at the depot is enough.
/datum/fortress_state/proc/counteroffer(mob/user, list/giving)
	var/list/spare = depot_goods() - giving
	if(!spare.len)
		return list()
	var/list/by_value = list()
	for(var/obj/item/I as anything in spare)
		if(caravan && ((I.stolen_goods && I.foreign_goods == caravan.civ_name) || race_refuses(caravan.race, I)))
			continue
		by_value[I] = trade_value_of(I)
	if(!by_value.len)
		return list()
	sortTim(by_value, GLOBAL_PROC_REF(cmp_numeric_asc), TRUE)
	for(var/obj/item/I as anything in by_value)
		var/list/values = deal_values(list(I))
		if(!deal_overweight(values[3], values[4]) && deal_acceptable(values[1], values[2], user))
			return list(I)
	var/list/extra = list()
	for(var/i in by_value.len to 1 step -1)
		var/obj/item/I = by_value[i]
		extra += I
		var/list/values = deal_values(extra)
		if(deal_overweight(values[3], values[4]))
			extra -= I
			continue
		if(deal_acceptable(values[1], values[2], user))
			return extra
	return list()

/// Accepts the merchants' counteroffer: its goods join the deal and the trade is made.
/datum/fortress_state/proc/accept_counteroffer(mob/user)
	if(!caravan || !caravan.counter.len || !may_trade(user))
		return FALSE
	var/list/goods = depot_goods()
	for(var/ref in caravan.counter)
		var/datum/weakref/W = caravan.counter[ref]
		var/obj/item/I = W?.resolve()
		if(!I || !(I in goods))
			caravan.counter.Cut()
			to_chat(user, span_warning("Some of those goods are no longer at the depot."))
			return FALSE
		caravan.offered[ref] = W
	caravan.counter.Cut()
	return make_trade(user)

/// Gives the offered goods away. Goods bought from a caravan cannot be gifted.
/datum/fortress_state/proc/give_gift(mob/user)
	if(!caravan || !may_trade(user))
		return FALSE
	caravan.counter.Cut()
	var/list/giving = offered_goods()
	if(!giving.len)
		return FALSE
	for(var/obj/item/I as anything in giving)
		if(I.foreign_goods)
			to_chat(user, span_warning("[I] came from a caravan. Only the fortress's own goods can be given as gifts."))
			return FALSE
	if(check_refused_goods(user, giving))
		return FALSE
	var/value = 0
	var/weight = 0
	for(var/obj/item/I as anything in giving)
		value += trade_value_of(I)
		weight += trade_weight(I)
	var/over = deal_overweight(weight, 0)
	if(over)
		to_chat(user, span_warning("The wagon cannot carry that much: it is [over] over what it can take."))
		return FALSE
	record_deal(giving, list())
	hand_over(user, caravan.depot_obj(), giving)
	for(var/obj/item/I as anything in giving)
		qdel(I)
	caravan.offered.Cut()
	exported_wealth += value
	if(caravan.home)
		gift_credit += value
	caravan_relations_change(clamp(round(value / 100), 1, 10))
	change_caravan_mood(clamp(round(value / 50), 1, 5))
	add_chronicle("The fortress gave the caravan from [caravan.civ_name] gifts worth [round(value)].")
	train_appraisal(user, value)
	to_chat(user, span_notice("The merchants gladly accept the gift."))
	log_game("Caravan gift by [key_name(user)]: [value].")
	return TRUE

/// Most goods that are seen on their way at once.
#define GOODS_SEEN 10

/// Shows user passing goods to the merchants, who stow them in their wagon.
/datum/fortress_state/proc/hand_over(mob/user, obj/structure/trade_depot/D, list/goods)
	if(!D)
		return
	if(user?.Adjacent(D))
		user.limb_greet(D, "give")
	var/obj/structure/caravan_wagon/W = caravan?.wagon?.resolve()
	for(var/n in 1 to min(length(goods), GOODS_SEEN))
		var/obj/item/I = goods[n]
		I.go_to(W || D, 6, n * 1.5)

/// Shows goods coming off the merchants' wagon onto the depot, once what they took is stowed.
/datum/fortress_state/proc/unload(obj/structure/trade_depot/D, list/goods)
	var/obj/structure/caravan_wagon/W = caravan?.wagon?.resolve()
	if(!D || !W || W.z != D.z)
		return
	var/dx = clamp(W.x - D.x, -3, 3) * world.icon_size
	var/dy = clamp(W.y - D.y, -3, 3) * world.icon_size
	for(var/n in 1 to min(length(goods), GOODS_SEEN))
		var/obj/item/I = goods[n]
		I.come_from(dx, dy + 8, 6, 10, 8 + n * 1.5, GOODS_CARRIED_SIZE)

#undef GOODS_SEEN

/// Takes the goods asked for by force. The merchants leave at once.
/datum/fortress_state/proc/seize_goods(mob/user)
	if(!caravan || !may_trade(user) || !caravan.wanted.len)
		return FALSE
	if(caravan.home)
		to_chat(user, span_warning("These are merchants of your own civilization. You cannot rob them."))
		return FALSE
	var/obj/structure/trade_depot/D = caravan.depot_obj()
	var/turf/drop = get_turf(D)
	if(!D || !drop)
		return FALSE
	var/drop_storey = storey_of(D)
	var/taken = 0
	var/seized_any = FALSE
	for(var/id in caravan.wanted)
		var/count = min(caravan.wanted[id], caravan.stock[id] || 0)
		if(count <= 0)
			continue
		seized_any = TRUE
		for(var/n in 1 to count)
			if(caravan_lead_animal(id, D))
				continue
			var/obj/item/seized = embark_make_supply(id, drop)
			if(seized)
				if(drop_storey)
					seized.set_storey(drop_storey)
				seized.foreign_goods = caravan.civ_name
				seized.stolen_goods = TRUE
		taken += caravan_good_value(id) * count
	if(!seized_any)
		return FALSE
	var/civ = caravan.civ_name
	add_chronicle("The fortress seized goods worth [round(taken)] from the caravan of [civ].")
	log_game("Caravan goods seized by [key_name(user)]: [taken].")
	record_caravan_loss(civ, taken)
	if(!caravan)
		return TRUE
	caravan_leave("The merchants of [caravan.civ_name] flee the depot, robbed.")
	return TRUE

/// Each deal trains the trader's appraisal.
/datum/fortress_state/proc/train_appraisal(mob/user, value)
	if(isliving(user))
		var/mob/living/L = user
		L.adjust_experience(/datum/skill/appraisal, max(round(value / 10), 5))

#undef TRADE_BASE_MARGIN
#undef TRADE_ALWAYS_MARGIN
#undef TRADE_REPEAT_TIME

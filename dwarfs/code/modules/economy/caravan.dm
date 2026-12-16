// The home caravan, after Dwarf Fortress's dwarven caravan (NPC economy step E1).
//
// Once a year of play (CARAVAN_YEAR_MINUTES, counted only while someone plays a
// living dwarf) a caravan sets out from the home civilization, the first one
// after CARAVAN_FIRST_MINUTES. It goes to the fortress's trade depot, parks its
// wagon beside it and stays CARAVAN_STAY, then leaves. With no depot built it
// turns back, and the fortress misses that year's trade.
//
// The caravan's goods are only a list of names and counts until they are bought:
// nothing is made until a trade hands it over, and the wagon is the only object
// the visit creates. When the caravan leaves, the wagon goes and its goods with it.
//
// The broker trades at the depot (trade_depot.dm). A trade goes through when the
// goods the fortress gives are worth at least what it takes, at their true values;
// the broker only sees them as well as their appraisal allows. Goods given leave
// with the caravan and count as exported wealth; the first trade opens the fortress
// to trade, so exported wealth counts toward its title from then on.
//
// Everything here is saved with the fortress (fortress_save.dm), including a
// caravan that is still at the depot.

#define CARAVAN_FIRST_MINUTES 40
#define CARAVAN_YEAR_MINUTES 120
#define CARAVAN_STAY (15 MINUTES)
#define CARAVAN_WARNING (3 MINUTES)
/// Kinds of goods a caravan carries.
#define CARAVAN_KINDS 10

/datum/caravan
	/// The civilization it comes from.
	var/civ_name
	/// Supply id (embark_supplies()) to how many it still has.
	var/list/stock = list()
	/// world.time at which it leaves.
	var/leaves_at = 0
	var/warned = FALSE
	/// TRUE once the fortress has traded with it.
	var/traded = FALSE
	var/datum/weakref/wagon
	var/datum/weakref/depot
	/// The deal being put together: fortress goods (REF to weakref) and caravan goods (id to count).
	var/list/offered = list()
	var/list/wanted = list()

/datum/caravan/Destroy()
	var/obj/structure/caravan_wagon/W = wagon?.resolve()
	if(W)
		qdel(W)
	return ..()

/datum/caravan/proc/depot_obj()
	var/obj/structure/trade_depot/D = depot?.resolve()
	return QDELETED(D) ? null : D

/datum/fortress_state
	/// The caravan at the depot right now, or null.
	var/datum/caravan/caravan
	/// Minutes played, for the caravan's yearly visits.
	var/caravan_minutes = 0
	/// caravan_minutes at which the next caravan sets out.
	var/next_caravan = CARAVAN_FIRST_MINUTES
	/// Caravans that have come and traded.
	var/caravans_traded = 0
	/// What merchants have made from the fortress over all trades, at true values.
	var/merchant_profit = 0

/// Worth of one unit of a caravan good, at its true value.
/proc/caravan_good_value(id)
	var/static/list/values = list()
	if(isnull(values[id]))
		var/obj/item/I = embark_make_supply(id, null)
		values[id] = I ? fortress_item_value(I) : 0
		qdel(I)
	return values[id]

/// The civilization a caravan comes from.
/datum/fortress_state/proc/caravan_civ_name()
	return home ? home["name"] : "the mountainhome"

/// Every half minute (SSfortress): counts play time, sends the yearly caravan and
/// sends it home when its time is up.
/datum/fortress_state/proc/check_caravan()
	if(caravan)
		if(!caravan.depot_obj())
			caravan_leave("The trade depot is gone, so the caravan from [caravan.civ_name] packs up and leaves.")
			return
		var/left = caravan.leaves_at - world.time
		if(left <= 0)
			caravan_leave("The caravan from [caravan.civ_name] has packed up and left.")
		else if(left <= CARAVAN_WARNING && !caravan.warned)
			caravan.warned = TRUE
			tell_dwarves(span_notice("The merchants from [caravan.civ_name] will leave in [DisplayTimeText(left)]."))
		return
	if(!anyone_playing())
		return
	caravan_minutes += 0.5
	if(caravan_minutes >= next_caravan)
		next_caravan = caravan_minutes + CARAVAN_YEAR_MINUTES
		caravan_arrive()

/proc/tell_dwarves(text)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.client && H.stat != DEAD)
			to_chat(H, text)

/// The fortress's trade depot, or null.
/proc/fortress_trade_depot()
	for(var/obj/structure/trade_depot/D as anything in GLOB.trade_depots)
		if(!QDELETED(D) && D.z)
			return D
	return null

/// A caravan reaches the depot. Returns the caravan, or null if it turned back.
/// Quiet skips the chronicle and messages, for a caravan brought back by the save.
/datum/fortress_state/proc/caravan_arrive(list/stock, stay = CARAVAN_STAY, quiet = FALSE)
	var/civ = caravan_civ_name()
	var/obj/structure/trade_depot/D = fortress_trade_depot()
	if(!D)
		if(quiet)
			return null
		var/text = "A caravan from [civ] came, found no trade depot and turned back."
		add_chronicle(text)
		tell_dwarves(span_warning("[text] Build one before next year's caravan."))
		return null
	caravan = new
	caravan.civ_name = civ
	caravan.stock = islist(stock) ? stock : caravan_stock()
	caravan.leaves_at = world.time + stay
	caravan.depot = WEAKREF(D)
	park_wagon()
	if(quiet)
		return caravan
	var/text = "A caravan from [civ] has arrived at the trade depot."
	add_chronicle(text)
	tell_dwarves(span_boldnotice("[text] It will trade for [DisplayTimeText(stay)]."))
	return caravan

/// What a new caravan carries: some kinds of goods, more of each from a bigger civilization.
/datum/fortress_state/proc/caravan_stock()
	. = list()
	var/list/ids = shuffle(embark_supplies())
	var/most = 3
	if(home)
		most = clamp(round(home["population"] / 60), 2, 8)
	for(var/i in 1 to min(CARAVAN_KINDS, ids.len))
		.[ids[i]] = rand(1, most)

/// Puts the caravan's wagon on a free tile next to the depot.
/datum/fortress_state/proc/park_wagon()
	var/obj/structure/trade_depot/D = caravan?.depot_obj()
	if(!D)
		return
	var/turf/spot
	for(var/dir in GLOB.alldirs)
		var/turf/T = get_step(D, dir)
		if(T && !isclosedturf(T) && !T.is_blocked_turf())
			spot = T
			break
	var/obj/structure/caravan_wagon/W = new(spot || get_turf(D))
	W.name = "caravan wagon of [caravan.civ_name]"
	caravan.wagon = WEAKREF(W)

/datum/fortress_state/proc/caravan_leave(text)
	if(!caravan)
		return
	add_chronicle(text)
	tell_dwarves(span_notice(text))
	QDEL_NULL(caravan)
	SStgui.update_uis(fortress_trade_depot())

// ---- trading ----------------------------------------------------------------

/// TRUE when user may trade: the broker, or anyone while the fortress has no broker.
/datum/fortress_state/proc/may_trade(mob/user)
	if(!isliving(user) || user.stat != CONSCIOUS)
		return FALSE
	if(position_holder(FORTRESS_POSITION_BROKER))
		return holds_position(user, FORTRESS_POSITION_BROKER)
	return TRUE

/// Fortress goods the merchants could take: items on the depot's tiles and in
/// crates there. Items holding other items must be emptied first.
/datum/fortress_state/proc/depot_goods()
	. = list()
	var/obj/structure/trade_depot/D = caravan?.depot_obj() || fortress_trade_depot()
	if(!D)
		return
	for(var/turf/T in range(1, D))
		for(var/atom/movable/A as anything in T)
			if(isitem(A))
				var/obj/item/I = A
				if(!I.anchored && !(locate(/obj/item) in I))
					. += I
			else if(istype(A, /obj/structure/closet))
				for(var/obj/item/I in A)
					if(!(locate(/obj/item) in I))
						. += I

/// True value of what the deal gives and takes: list(given, taken).
/datum/fortress_state/proc/deal_values()
	var/given = 0
	var/taken = 0
	if(!caravan)
		return list(0, 0)
	var/list/goods = depot_goods()
	for(var/ref in caravan.offered)
		var/datum/weakref/W = caravan.offered[ref]
		var/obj/item/I = W?.resolve()
		if(I && (I in goods))
			given += fortress_item_value(I)
	for(var/id in caravan.wanted)
		taken += caravan_good_value(id) * caravan.wanted[id]
	return list(given, taken)

/// Makes the deal. Returns TRUE if the merchants agree.
/datum/fortress_state/proc/make_trade(mob/user)
	if(!caravan || !may_trade(user))
		return FALSE
	var/list/goods = depot_goods()
	var/list/giving = list()
	for(var/ref in caravan.offered)
		var/datum/weakref/W = caravan.offered[ref]
		var/obj/item/I = W?.resolve()
		if(I && (I in goods))
			giving += I
	caravan.offered.Cut()
	for(var/obj/item/I as anything in giving)
		caravan.offered[REF(I)] = WEAKREF(I)
	var/list/values = deal_values()
	var/given = values[1]
	var/taken = values[2]
	if(!giving.len && !caravan.wanted.len)
		return FALSE
	if(given < taken)
		to_chat(user, span_warning("The merchants shake their heads: that is not a fair trade."))
		return FALSE
	var/obj/structure/trade_depot/D = caravan.depot_obj()
	var/turf/drop = get_turf(D)
	for(var/obj/item/I as anything in giving)
		qdel(I)
	for(var/id in caravan.wanted)
		var/count = min(caravan.wanted[id], caravan.stock[id] || 0)
		for(var/n in 1 to count)
			embark_make_supply(id, drop)
		caravan.stock[id] -= count
		if(caravan.stock[id] <= 0)
			caravan.stock -= id
	caravan.offered.Cut()
	caravan.wanted.Cut()
	exported_wealth += given
	merchant_profit += given - taken
	if(!caravan.traded)
		caravan.traded = TRUE
		caravans_traded++
	if(!trade_enabled)
		trade_enabled = TRUE
		add_chronicle("The fortress traded with a caravan for the first time.")
	if(isliving(user))
		var/mob/living/L = user
		L.adjust_experience(/datum/skill/appraisal, max(round((given + taken) / 10), 5))
	to_chat(user, span_notice("The merchants agree. They load the fortress's goods and leave theirs at the depot."))
	log_game("Caravan trade by [key_name(user)]: gave [given], took [taken].")
	return TRUE

// ---- saving -----------------------------------------------------------------

/datum/fortress_state/proc/caravan_save_record(list/record)
	record["caravan_minutes"] = caravan_minutes
	record["next_caravan"] = next_caravan
	record["caravans_traded"] = caravans_traded
	record["merchant_profit"] = merchant_profit
	if(caravan)
		record["caravan"] = list("civ" = caravan.civ_name, "stock" = caravan.stock.Copy(), "traded" = caravan.traded, "left" = max(caravan.leaves_at - world.time, 0))
	return record

/datum/fortress_state/proc/caravan_load_record(list/record)
	for(var/name in list("caravan_minutes", "next_caravan", "caravans_traded", "merchant_profit"))
		if(isnum(record[name]))
			vars[name] = record[name]
	var/list/saved = record["caravan"]
	if(!islist(saved) || !isnum(saved["left"]) || saved["left"] <= 0)
		return
	var/list/stock = list()
	var/list/known = embark_supplies()
	var/list/saved_stock = saved["stock"]
	if(islist(saved_stock))
		for(var/id in saved_stock)
			if(known[id] && isnum(saved_stock[id]) && saved_stock[id] > 0)
				stock[id] = round(saved_stock[id])
	if(!caravan_arrive(stock, saved["left"], TRUE))
		return
	caravan.traded = !!saved["traded"]
	if(istext(saved["civ"]))
		caravan.civ_name = saved["civ"]
		var/obj/structure/caravan_wagon/W = caravan.wagon?.resolve()
		W?.name = "caravan wagon of [caravan.civ_name]"

// ---- the wagon ---------------------------------------------------------------

/obj/structure/caravan_wagon
	name = "caravan wagon"
	desc = "A merchant wagon parked beside the trade depot. Trade with its merchants at the depot."
	icon = 'dwarfs/icons/structures/crate.dmi'
	icon_state = "wooden"
	anchored = TRUE
	density = TRUE
	resistance_flags = INDESTRUCTIBLE
	materials = /datum/material/wood/pine/treated

/obj/structure/caravan_wagon/attack_hand(mob/user)
	. = ..()
	if(.)
		return
	var/obj/structure/trade_depot/D = GLOB.fortress.caravan?.depot_obj()
	D?.ui_interact(user)

/datum/fortress_state/proc/caravan_words()
	if(caravan)
		return "A caravan from [caravan.civ_name] is at the trade depot for another [DisplayTimeText(max(caravan.leaves_at - world.time, 0))]."
	return "The next caravan from [caravan_civ_name()] sets out in about [max(round(next_caravan - caravan_minutes), 0)] minutes of play."

#undef CARAVAN_FIRST_MINUTES
#undef CARAVAN_YEAR_MINUTES
#undef CARAVAN_STAY
#undef CARAVAN_WARNING
#undef CARAVAN_KINDS

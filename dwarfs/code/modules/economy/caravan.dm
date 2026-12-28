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
#define CARAVAN_STAY (15 MINUTES)
#define CARAVAN_WARNING (3 MINUTES)
/// Kinds of goods a caravan carries.
#define CARAVAN_KINDS 10

/datum/caravan
	/// The civilization it comes from.
	var/civ_name
	/// Supply or animal id (embark_catalogue()) to how many it still has.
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
	/// TRUE for the home civilization's caravan, which cannot be robbed.
	var/home = TRUE
	/// The merchants' race, for taboos.
	var/race = "dwarf"
	/// How the merchants feel: gifts raise it, haggling with the same refused offer lowers it.
	var/mood = 0
	/// The merchants' counteroffer: extra fortress goods (REF to weakref) they want added.
	var/list/counter = list()
	/// The last refused offer, and when, so repeating it straight away annoys them.
	var/last_refused
	var/last_refused_at = 0
	/// How much the wagon can carry, in trade weight.
	var/capacity = CARAVAN_CAPACITY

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
	/// Relations with the home civilization, 0 to 100. Gifts raise them; trades the
	/// merchants enjoy raise them a little.
	var/home_relations = 50
	/// Worth of gifts given to this year's caravan; next year's brings more goods for it.
	var/gift_credit = 0

/// Worth of one unit of a caravan good, at its true value.
/proc/caravan_good_value(id)
	var/static/list/values = list()
	if(isnull(values[id]))
		var/obj/item/I = embark_make_supply(id, null)
		values[id] = I ? fortress_item_value(I) : caravan_animal_value(id)
		qdel(I)
	return values[id]

/// The civilization a caravan comes from.
/datum/fortress_state/proc/caravan_civ_name()
	return home ? home["name"] : "the mountainhome"

/// Every half minute (SSfortress): counts play time, sends the yearly caravan and
/// sends it home when its time is up.
/datum/fortress_state/proc/check_caravan()
	var/playing = anyone_playing()
	// Play time is the fortress's calendar too (calendar.dm), so it runs during visits.
	if(playing)
		caravan_minutes += 0.5
	if(caravan)
		if(!caravan.depot_obj())
			caravan_leave("The trade depot is gone, so the caravan from [caravan.civ_name] packs up and leaves.")
			return
		var/left = caravan.leaves_at - world.time
		if(left <= 0)
			caravan_leave("The caravan from [caravan.civ_name] has packed up and left.")
		else if(left <= CARAVAN_WARNING && !caravan.warned)
			caravan.warned = TRUE
			tell_dwarves(span_notice("The merchants from [caravan.civ_name] will leave in [DisplayTimeText(left, 1)]."))
		else if(prob(35))
			caravan_merchant_call()
		return
	// No caravan comes through an attack; it arrives once the attack is over.
	if(!playing || siege)
		return
	if(caravan_minutes >= next_caravan)
		next_caravan = caravan_minutes + CARAVAN_YEAR_MINUTES
		caravan_arrive()
		return
	check_foreign_caravans()

/proc/tell_dwarves(text)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.client && H.stat != DEAD)
			to_chat(H, text, type = MESSAGE_TYPE_STORY)

/// The fortress's trade depot, or null.
/proc/fortress_trade_depot()
	for(var/obj/structure/trade_depot/D as anything in GLOB.trade_depots)
		if(!QDELETED(D) && D.z)
			return D
	return null

/// A caravan reaches the depot. Returns the caravan, or null if it turned back.
/// From is a trade partner (foreign_trade.dm) for another civilization's caravan;
/// null for the home civilization's. Quiet skips the chronicle and messages, for a
/// caravan brought back by the save.
/datum/fortress_state/proc/caravan_arrive(list/stock, stay = CARAVAN_STAY, quiet = FALSE, list/from)
	var/civ = from ? from["civ"] : caravan_civ_name()
	var/obj/structure/trade_depot/D = fortress_trade_depot()
	if(!D)
		if(quiet)
			return null
		var/text = "A caravan from [civ] came, found no trade depot and turned back."
		add_chronicle(text)
		tell_dwarves(span_warning("[text] Build one before next year's caravan."))
		if(!from)
			liaison_arrives()
		return null
	if(caravan)
		QDEL_NULL(caravan)
	caravan = new
	caravan.civ_name = civ
	if(from)
		caravan.home = FALSE
		caravan.race = from["race"]
	else
		caravan.requests = requests.Copy()
	caravan.stock = islist(stock) ? stock : (from ? foreign_stock(from) : caravan_stock()) + caravan_animals(caravan.race)
	caravan.leaves_at = world.time + stay
	caravan.depot = WEAKREF(D)
	park_wagon(quiet)
	if(quiet)
		return caravan
	var/text = "A caravan from [civ] has arrived at the trade depot."
	add_chronicle(text)
	ps13_notify_fortress_members("caravan", text)
	tell_dwarves(span_boldnotice("[text] It will trade for [DisplayTimeText(stay)]."))
	if(!from)
		liaison_arrives()
	return caravan

/// What a new caravan carries: what the agreement asked for, what the fortress has
/// run short of, and some other kinds of goods. A bigger civilization, gifts and
/// last year's profit bring more; a loss brings less.
/datum/fortress_state/proc/caravan_stock()
	. = list()
	var/most = 3
	if(home)
		most = clamp(round(home["population"] / 60), 2, 8)
	most += min(round(gift_credit / 100), 4)
	most = max(most + clamp(round(last_caravan_profit / 300), -1, 3), 1)
	gift_credit = 0
	var/kinds = clamp(CARAVAN_KINDS + round(last_caravan_profit / 200), CARAVAN_KINDS - 4, CARAVAN_KINDS + 5)
	for(var/id in requests)
		.[id] = rand(1, most) + requests[id] * 2
	var/list/short = short_supplies()
	for(var/id in short)
		.[id] = max(.[id] || 0, short[id])
	var/list/ids = shuffle(embark_supplies())
	for(var/id in ids)
		if(length(.) >= kinds)
			break
		if(!.[id])
			.[id] = rand(1, most)

/// Puts the caravan's wagon on a free tile by the depot: three tiles to its side when
/// there is room for the goats between them, or two, since both pictures are two tiles
/// wide, or else right next to it. It rolls up to it, or stands there at once when quiet.
/datum/fortress_state/proc/park_wagon(quiet = FALSE)
	var/obj/structure/trade_depot/D = caravan?.depot_obj()
	if(!D)
		return
	var/depot_storey = storey_of(D)
	var/turf/spot
	var/room = 1
	for(var/dir in list(EAST, WEST))
		var/turf/T = get_turf(D)
		for(var/n in 1 to 3)
			T = get_step(T, dir)
			if(!T || !storey_walkable(T, depot_storey) || T.is_blocked_turf(storey = depot_storey))
				break
			if(n > room)
				room = n
				spot = T
		if(room == 3)
			break
	for(var/dir in GLOB.alldirs)
		if(spot)
			break
		var/turf/T = get_step(D, dir)
		if(T && storey_walkable(T, depot_storey) && !T.is_blocked_turf(storey = depot_storey))
			spot = T
			break
	var/obj/structure/caravan_wagon/W = new(spot || get_turf(D))
	if(depot_storey)
		W.set_storey(depot_storey)
	W.name = "caravan wagon of [caravan.civ_name]"
	W.drawn_by_horses = caravan.race == "human"
	caravan.wagon = WEAKREF(W)
	var/facing = W.x < D.x ? EAST : WEST
	if(quiet)
		W.harness(facing)
	else
		INVOKE_ASYNC(W, TYPE_PROC_REF(/obj/structure/caravan_wagon, arrive), facing)

/datum/fortress_state/proc/caravan_leave(text)
	if(!caravan)
		return
	liaison_leaves()
	add_chronicle(text)
	tell_dwarves(span_notice(text))
	var/obj/structure/caravan_wagon/W = caravan.wagon?.resolve()
	if(W)
		caravan.wagon = null
		INVOKE_ASYNC(W, TYPE_PROC_REF(/obj/structure/caravan_wagon, leave))
	QDEL_NULL(caravan)
	SStgui.update_uis(fortress_trade_depot())

// ---- saving -----------------------------------------------------------------

/datum/fortress_state/proc/caravan_save_record(list/record)
	record["caravan_minutes"] = caravan_minutes
	record["next_caravan"] = next_caravan
	record["caravans_traded"] = caravans_traded
	record["merchant_profit"] = merchant_profit
	record["home_relations"] = home_relations
	record["gift_credit"] = gift_credit
	liaison_save_record(record)
	foreign_save_record(record)
	if(caravan)
		record["caravan"] = list("civ" = caravan.civ_name, "stock" = caravan.stock.Copy(), "traded" = caravan.traded, "mood" = caravan.mood, "left" = max(caravan.leaves_at - world.time, 0),
			"liaison" = caravan.liaison, "signed" = caravan.signed, "wants" = caravan.wants.Copy(), "requests" = caravan.requests.Copy(), "draft" = caravan.draft.Copy(), "profit" = caravan.profit, "home" = caravan.home, "race" = caravan.race)
	return record

/datum/fortress_state/proc/caravan_load_record(list/record)
	for(var/name in list("caravan_minutes", "next_caravan", "caravans_traded", "merchant_profit", "home_relations", "gift_credit"))
		if(isnum(record[name]))
			vars[name] = record[name]
	liaison_load_record(record)
	foreign_load_record(record)
	var/list/saved = record["caravan"]
	if(!islist(saved) || !isnum(saved["left"]) || saved["left"] <= 0)
		return
	var/list/stock = list()
	var/list/known = embark_catalogue()
	var/list/saved_stock = saved["stock"]
	if(islist(saved_stock))
		for(var/id in saved_stock)
			if(known[id] && isnum(saved_stock[id]) && saved_stock[id] > 0)
				stock[id] = round(saved_stock[id])
	var/list/from
	if(!isnull(saved["home"]) && !saved["home"] && istext(saved["civ"]) && istext(saved["race"]))
		from = list("civ" = saved["civ"], "race" = saved["race"])
	if(!caravan_arrive(stock, saved["left"], TRUE, from))
		return
	caravan.traded = !!saved["traded"]
	if(isnum(saved["mood"]))
		caravan.mood = clamp(saved["mood"], CARAVAN_MOOD_MIN, CARAVAN_MOOD_MAX)
	caravan.liaison = !!saved["liaison"]
	caravan.signed = !!saved["signed"]
	if(isnum(saved["profit"]))
		caravan.profit = saved["profit"]
	var/list/categories = trade_categories()
	var/list/saved_wants = saved["wants"]
	caravan.wants = list()
	if(islist(saved_wants))
		for(var/name in saved_wants)
			if(categories[name])
				caravan.wants += name
	caravan.requests = clean_requests(saved["requests"])
	caravan.draft = clean_requests(saved["draft"])
	if(istext(saved["civ"]))
		caravan.civ_name = saved["civ"]
		var/obj/structure/caravan_wagon/W = caravan.wagon?.resolve()
		W?.name = "caravan wagon of [caravan.civ_name]"

// ---- the wagon ---------------------------------------------------------------

/obj/structure/caravan_wagon
	name = "caravan wagon"
	desc = "A merchant wagon parked beside the trade depot. Trade with its merchants at the depot."
	icon = 'dwarfs/icons/structures/trade.dmi'
	icon_state = "wagon"
	pixel_x = -16
	base_pixel_x = -16
	anchored = TRUE
	density = TRUE
	world_save_tracked = FALSE
	resistance_flags = INDESTRUCTIBLE
	materials = /datum/material/wood/pine/treated

/obj/structure/caravan_wagon/attack_hand(mob/user)
	. = ..()
	if(.)
		return
	var/obj/structure/trade_depot/D = GLOB.fortress.caravan?.depot_obj()
	D?.ui_interact(user)

/datum/fortress_state/proc/caravan_merchant_call()
	if(!caravan)
		return FALSE
	var/obj/structure/caravan_wagon/W = caravan.wagon?.resolve()
	var/obj/structure/trade_depot/D = caravan.depot_obj()
	var/atom/anchor = W || D
	if(!anchor || !isturf(anchor.loc))
		return FALSE
	var/listener_near = FALSE
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == CONSCIOUS && H.z == anchor.z && same_storey(H, anchor) && get_dist(H, anchor) <= 7)
			listener_near = TRUE
			break
	if(!listener_near)
		return FALSE
	if(caravan.mood <= -2)
		anchor.visible_message(span_warning("A merchant by [anchor] mutters about thin margins and hard bargains."))
		return TRUE
	if(caravan.liaison && !caravan.signed)
		anchor.visible_message(span_notice("An envoy by [anchor] waits to sign next year's supply agreement with the fortress leader."))
		return TRUE
	if(length(caravan.wants))
		anchor.visible_message(span_notice("A merchant by [anchor] calls out that [caravan.civ_name] pays well for [english_list(caravan.wants)] this season."))
		return TRUE
	anchor.visible_message(span_notice("Merchants tend the pack animals beside [anchor], ready to trade at the depot."))
	return TRUE

/datum/fortress_state/proc/caravan_words()
	if(caravan)
		return "A caravan from [caravan.civ_name] is at the trade depot for another [DisplayTimeText(max(caravan.leaves_at - world.time, 0), 1)]."
	return "The next caravan from [caravan_civ_name()] sets out in about [max(round(next_caravan - caravan_minutes), 0)] minutes of play."

#undef CARAVAN_FIRST_MINUTES
#undef CARAVAN_STAY
#undef CARAVAN_WARNING
#undef CARAVAN_KINDS

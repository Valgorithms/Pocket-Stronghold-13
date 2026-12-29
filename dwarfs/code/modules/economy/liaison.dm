// The liaison and trade agreements (NPC economy step E3), after Dwarf Fortress's
// outpost liaison.
//
// The home civilization's liaison travels with its yearly caravan (caravan.dm):
// - Even when the caravan finds no depot, the liaison reports the fortress's wealth
//   home and brings any noble rank it has earned (home_civ.dm liaison_visit()).
// - The liaison names LIAISON_WANTS kinds of goods the civilization wants this year.
//   The merchants value fortress goods of those kinds at LIAISON_WANT_BONUS.
// - The liaison meets the fortress leader at the trade depot. The leader marks how
//   much the fortress wants each of the civilization's goods (none to lots) and signs.
//   Next year's caravan carries what was asked for, but asks LIAISON_REQUEST_PRICE more
//   for each level. A caravan that leaves with nothing signed leaves no agreement.
// - With no living leader when the caravan arrives, the liaison goes home unhappy:
//   no agreement that year and relations fall.
//
// Next year's caravan also grows with the merchants' profit this year and shrinks
// with a loss, and brings food, picks, metal bars and seed the fortress has run short of.

#define LIAISON_WANTS 3
#define LIAISON_WANT_BONUS 1.5
#define LIAISON_REQUEST_PRICE 0.1
#define LIAISON_REQUEST_MAX 3

/datum/caravan
	/// TRUE while the home civilization's liaison is here to meet the leader.
	var/liaison = FALSE
	/// TRUE once the leader has signed this year's agreement.
	var/signed = FALSE
	/// Kinds of goods (trade_categories()) the civilization wants this year.
	var/list/wants = list()
	/// The agreement this caravan was filled by: supply id to request level.
	var/list/requests = list()
	/// The leader's draft agreement for next year: supply id to request level.
	var/list/draft = list()
	/// What the merchants made from this visit, at true values.
	var/profit = 0

/datum/fortress_state
	/// The agreement in force for next year's caravan: supply id to request level.
	var/list/requests = list()
	/// What the merchants made from the last caravan to leave.
	var/last_caravan_profit = 0

/// Kinds of goods for the liaison's wants: name to item paths.
/// More specific subtypes are listed before broader sheet/ore fallbacks.
/proc/trade_categories()
	var/static/list/categories = list(
		"metal bars" = list(/obj/item/ingot),
		"weapons" = list(/obj/item/sword, /obj/item/dagger, /obj/item/spear, /obj/item/warhammer, /obj/item/battleaxe, /obj/item/halberd, /obj/item/flail, /obj/item/club, /obj/item/zwei),
		"ranged weapons and ammo" = list(/obj/item/gun/bow, /obj/item/gun/crossbow, /obj/item/ammo_casing, /obj/item/storage/quiver),
		"shields" = list(/obj/item/shield),
		"clothing and armour" = list(/obj/item/clothing),
		"medical" = list(/obj/item/stack/bandage, /obj/item/stack/splint, /obj/item/crutch, /obj/item/wooden_limb, /obj/item/soap),
		"dyes" = list(/obj/item/growable/dimple_cup, /obj/item/growable/hide_root, /obj/item/growable/blade_weed, /obj/item/growable/sliver_barb),
		"pottery" = list(/obj/item/unglazed, /obj/item/reagent_containers/glass/jug, /obj/item/reagent_containers/glass/cup/clay, /obj/item/reagent_containers/glass/plate/bowl/clay, /obj/item/stack/sheet/clay),
		"trinkets" = list(/obj/item/trinket, /obj/item/stack/sheet/bone),
		"books" = list(/obj/item/writing),
		"statues and trophies" = list(/obj/item/statue, /obj/item/trophy),
		"food" = list(/obj/item/food, /obj/item/growable, /obj/item/cheese),
		"drink" = list(/obj/item/reagent_containers),
		"tools" = list(/obj/item/pickaxe, /obj/item/axe, /obj/item/shovel, /obj/item/chisel, /obj/item/hoe, /obj/item/smithing_hammer, /obj/item/builder_hammer, /obj/item/tongs, /obj/item/trowel),
		"gems" = list(/obj/item/stack/ore/gem, /obj/item/stack/sheet/mineral/gem),
		"cloth and leather" = list(/obj/item/stack/sheet/cloth, /obj/item/stack/sheet/string, /obj/item/stack/sheet/wool, /obj/item/stack/sheet/leather, /obj/item/stack/sheet/dryhide, /obj/item/stack/sheet/wethide, /obj/item/stack/sheet/scraps),
		"stone and wood" = list(/obj/item/stack/sheet, /obj/item/stack/ore, /obj/item/log))
	return categories

/// The kinds of goods as a plain list, for a window: a keyed list would reach it as an object.
/proc/trade_category_names()
	. = list()
	for(var/name in trade_categories())
		. += name

/// The kind of goods I is, or null. Cached per item type in O(1) alist.
/proc/trade_category(obj/item/I)
	if(!I)
		return null
	var/static/list/type_cache = alist()
	var/cached = type_cache[I.type]
	if(!isnull(cached))
		return cached || null
	var/list/categories = trade_categories()
	for(var/name in categories)
		for(var/path in categories[name])
			if(istype(I, path))
				type_cache[I.type] = name
				return name
	type_cache[I.type] = FALSE
	return null

/// What the merchants count fortress goods I as worth: its value at their
/// civilization's price for its kind, more if the civilization wants it this year.
/datum/fortress_state/proc/trade_value_of(obj/item/I)
	var/value = fortress_item_value(I)
	var/kind = trade_category(I)
	if(caravan)
		value *= civ_price(caravan.civ_name, kind)
	if(caravan && length(caravan.wants) && (kind in caravan.wants))
		value *= LIAISON_WANT_BONUS
	return value

/// What the merchants ask for one unit of good id: at their civilization's price
/// for its kind, with the agreement's mark-up.
/datum/fortress_state/proc/caravan_price(id)
	var/level = caravan ? (caravan.requests[id] || 0) : 0
	var/price = caravan ? civ_price(caravan.civ_name, supply_trade_category(id)) : 1
	return caravan_good_value(id) * price * (1 + LIAISON_REQUEST_PRICE * level)

/proc/request_level_name(level)
	var/static/list/names = list("none", "some", "many", "lots")
	return names[clamp(level, 0, LIAISON_REQUEST_MAX) + 1]

/// The liaison comes with a home caravan: reports home, names the civilization's
/// wants and waits for the leader. With no living leader they go home unhappy.
/datum/fortress_state/proc/liaison_arrives()
	if(!home)
		return
	liaison_visit()
	if(!caravan)
		return
	caravan.wants = pick_n(trade_categories(), LIAISON_WANTS)
	if(!leader_alive() && !(overseer?.enabled && overseer.leader()))
		home_relations = clamp(home_relations - 2, 0, 100)
		var/text = "The liaison of [home["name"]] found nobody leading the fortress and went home unhappy. There will be no trade agreement this year."
		add_chronicle(text)
		tell_dwarves(span_warning(text))
		return
	caravan.liaison = TRUE
	caravan.draft = requests.Copy()
	tell_dwarves(span_notice("The liaison says [home["name"]] wants [english_list(caravan.wants)] this year, and the merchants will pay well for them. The fortress's leader may meet the liaison at the trade depot to agree what next year's caravan brings."))

/// Picks n different keys from a list.
/proc/pick_n(list/from, n)
	. = list()
	var/list/keys = shuffle(from.Copy())
	for(var/i in 1 to min(n, keys.len))
		. += keys[i]

/// TRUE when user may make this year's agreement.
/datum/fortress_state/proc/may_agree(mob/user)
	return caravan?.liaison && !caravan.signed && user && is_leader(user)

/datum/fortress_state/proc/set_draft_request(mob/user, id, level)
	if(!may_agree(user) || !embark_supplies()[id] || !isnum(level))
		return FALSE
	level = clamp(round(level), 0, LIAISON_REQUEST_MAX)
	if(level)
		caravan.draft[id] = level
	else
		caravan.draft -= id
	return TRUE

/// Signs the draft agreement: next year's caravan brings what it asks for.
/datum/fortress_state/proc/sign_agreement(mob/user)
	if(!may_agree(user))
		return FALSE
	requests = caravan.draft.Copy()
	caravan.signed = TRUE
	var/list/names = list()
	var/list/supplies = embark_supplies()
	for(var/id in requests)
		names += "[request_level_name(requests[id])] [lowertext(supplies[id][1])]"
	var/text = length(names) ? "[user.real_name] signed a trade agreement with [home["name"]]: next year's caravan brings [english_list(names)]." : "[user.real_name] signed a trade agreement with [home["name"]], asking for nothing in particular."
	add_chronicle(text)
	tell_dwarves(span_notice(text))
	return TRUE

/// When the caravan leaves: keep its result, and drop an agreement nobody signed.
/datum/fortress_state/proc/liaison_leaves()
	if(!caravan)
		return
	last_caravan_profit = caravan.profit
	if(caravan.liaison && !caravan.signed)
		requests = list()
		add_chronicle("The liaison left with no trade agreement signed.")

/// What the liaison tells of the world.
/datum/fortress_state/proc/liaison_news()
	. = list()
	if(!home)
		return
	. += "[home["name"]] has [home["population"]] people in [home["settlements"] || "a few"] settlements."
	if(home["at_war"])
		. += "The civilization is at war, so fewer migrants set out."
	var/list/neighbours = fortress_neighbours()
	if(length(neighbours))
		var/list/near = neighbours[1]
		if(near["race"] == "megabeast")
			. += "The nearest danger is [near["beast"]] the [near["kind"]], whose lair, [near["name"]], is [near["distance"]] regions away."
		else
			. += "The nearest danger is [near["name"]], [near["type"] || "a hostile site"] of the [race_plural(near["race"])], [near["distance"]] regions away."
	if(noble_rank)
		. += "The fortress is a [noble_rank_name()] of the civilization."
	var/list/prices = fortress_prices()[home["name"]]
	if(islist(prices))
		var/list/dear = list()
		var/list/cheap = list()
		for(var/kind in prices)
			if(prices[kind] >= 1.5)
				dear += kind
			else if(prices[kind] <= 0.7)
				cheap += kind
		if(length(dear))
			. += "[capitalize(english_list(dear))] [length(dear) == 1 ? "is" : "are"] scarce at home and fetch[length(dear) == 1 ? "es" : ""] a high price."
		if(length(cheap))
			. += "[capitalize(english_list(cheap))] [length(cheap) == 1 ? "is" : "are"] plentiful at home and sell[length(cheap) == 1 ? "s" : ""] cheaply."
	if(last_caravan_profit > 0)
		. += "The merchants did well here last year and will bring more."
	else if(last_caravan_profit < 0)
		. += "The merchants lost out here last year and will bring less."

/// Goods the fortress has run short of, for the next caravan to top up: id to count.
/datum/fortress_state/proc/short_supplies()
	. = list()
	var/food = 0
	var/picks = 0
	var/seeds = 0
	var/bars = 0
	var/list/bars_of = list()
	var/hardest = 0
	for(var/obj/item/I as anything in GLOB.world_items)
		if(QDELETED(I) || !(I.z || (istype(I, /obj/item/pickaxe) && (get_atom_on_turf(I) in GLOB.dwarf_list)))) // picks are in the miners' hands
			continue
		if(istype(I, /obj/item/growable/seeds))
			if(istype(I, /obj/item/growable/seeds/plump_helmet))
				seeds++ // the only ones that grow below ground into what can be eaten raw
		else if(istype(I, /obj/item/food) || istype(I, /obj/item/growable))
			food++
		else if(istype(I, /obj/item/pickaxe))
			picks++
			hardest = max(hardest, I.hardness)
		else if(istype(I, /obj/item/ingot))
			bars++
			bars_of[I.materials]++
			hardest = max(hardest, dwarf_ai_bar_hardness(I))
		CHECK_TICK
	var/pop = max(population(), 1)
	if(food < pop * 3)
		.["plump_helmet"] = pop * 2
		.["sausage"] = pop
	// What is built of several bars takes them of one metal, an anvil five.
	var/most = 0
	for(var/metal in bars_of)
		most = max(most, bars_of[metal])
	if(most < 6)
		.["copper"] = 6
	// Copper picks go no deeper than the first level.
	if(bars < 6 || !dwarf_ai_pick_bites(hardest, -DWARF_AI_MAX_STOREY_DELTA))
		.["iron"] = 2
	var/iron_awaited = overseer.metals_awaited()[/datum/material/iron]
	if(iron_awaited)
		.["iron"] = max(.["iron"], iron_awaited + 1)
	if(!picks)
		.["pickaxe"] = 2
	if(!seeds)
		.["seeds_plump_helmet"] = 10

/datum/fortress_state/proc/liaison_save_record(list/record)
	record["requests"] = requests.Copy()
	record["last_caravan_profit"] = last_caravan_profit
	return record

/// A saved request list with unknown goods and bad levels dropped.
/proc/clean_requests(list/saved)
	. = list()
	var/list/known = embark_supplies()
	if(!islist(saved))
		return
	for(var/id in saved)
		if(known[id] && isnum(saved[id]))
			var/level = clamp(round(saved[id]), 0, LIAISON_REQUEST_MAX)
			if(level)
				.[id] = level

/datum/fortress_state/proc/liaison_load_record(list/record)
	requests = clean_requests(record["requests"])
	if(isnum(record["last_caravan_profit"]))
		last_caravan_profit = record["last_caravan_profit"]

#undef LIAISON_WANTS
#undef LIAISON_WANT_BONUS
#undef LIAISON_REQUEST_PRICE
#undef LIAISON_REQUEST_MAX

// The fortress's side of the world economy (world_economy.dm, NPC economy step E4):
// caravans trade at their civilization's prices from the lobby, and what the fortress
// sells to and buys from each civilization is written to relations.json in the world
// save for the lobby to take in.
//
// relations.json:
// {"trade": {"The Bronze Halls": {"metal bars": [sold value, bought value], ...}, ...}}
// The totals only grow; the lobby takes in the difference since it last looked.

/// Checks a "prices" block. Returns null, or what is wrong.
/proc/prices_check(list/data)
	if(!islist(data))
		return "must be an object"
	for(var/civ in data)
		var/list/kinds = data[civ]
		if(!istext(civ) || !islist(kinds))
			return "each civilization must have an object of prices"
		for(var/kind in kinds)
			if(!isnum(kinds[kind]) || kinds[kind] < 0.1 || kinds[kind] > 10)
				return "prices must be numbers from 0.1 to 10"
	return null

/// The site's prices, by civilization name, or an empty list.
/proc/fortress_prices()
	var/datum/embark_site/site = embark_site()
	return (site.from_file && islist(site.prices)) ? site.prices : list()

/datum/fortress_state
	/// Civilization name to prices, used in place of the site's (tests, admins).
	var/list/price_override
	/// Civilization name to kind of goods to list(sold value, bought value).
	var/list/civ_trade = list()

/// A civilization's price for a kind of goods; 1 when the world gives none.
/datum/fortress_state/proc/civ_price(civ, kind)
	if(!kind)
		return 1
	var/list/all = price_override || fortress_prices()
	var/list/prices = all[civ]
	if(!islist(prices) || !isnum(prices[kind]))
		return 1
	return prices[kind]

/// The kind of goods a caravan good is.
/proc/supply_trade_category(id)
	var/static/list/kinds = list()
	if(isnull(kinds[id]))
		var/obj/item/I = embark_make_supply(id, null)
		kinds[id] = (I && trade_category(I)) || ""
		qdel(I)
	return kinds[id] || null

/// Records goods sold to (or bought from) a civilization, for the lobby.
/datum/fortress_state/proc/record_civ_trade(civ, kind, sold, bought)
	if(!civ || !kind)
		return
	if(!islist(civ_trade[civ]))
		civ_trade[civ] = list()
	var/list/kinds = civ_trade[civ]
	var/list/totals = islist(kinds[kind]) ? kinds[kind] : list(0, 0)
	kinds[kind] = list(totals[1] + sold, totals[2] + bought)

/// Records a deal with the caravan at the depot: goods given and goods taken.
/datum/fortress_state/proc/record_deal(list/giving, list/taking)
	if(!caravan)
		return
	for(var/obj/item/I as anything in giving)
		record_civ_trade(caravan.civ_name, trade_category(I), trade_value_of(I), 0)
	for(var/id in taking)
		record_civ_trade(caravan.civ_name, supply_trade_category(id), 0, caravan_price(id) * taking[id])

/datum/fortress_state/proc/relations_record()
	return list("trade" = civ_trade, "slain" = assoc_to_keys(slain_beasts), "sites" = sites_record())

/datum/fortress_state/proc/load_relations_record(list/record)
	civ_trade = list()
	var/list/trade = islist(record) ? record["trade"] : null
	if(!islist(trade))
		return
	for(var/civ in trade)
		var/list/kinds = trade[civ]
		if(!istext(civ) || !islist(kinds))
			continue
		for(var/kind in kinds)
			var/list/totals = kinds[kind]
			if(istext(kind) && islist(totals) && length(totals) >= 2 && isnum(totals[1]) && isnum(totals[2]))
				record_civ_trade(civ, kind, totals[1], totals[2])

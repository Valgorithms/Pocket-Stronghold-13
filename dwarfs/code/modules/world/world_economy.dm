// The world economy behind the caravans (NPC economy step E4, second part), after the
// plan's "world economy" section. It runs in the Fortress Mode lobby on world data
// alone (no mobs, no map), so it is cheap, and it is saved with the world.
//
// Every season (WORLD_SEASON_MINUTES of lobby uptime, a quarter of a caravan year):
// - Every site makes goods of each kind (trade_categories()) by its race and land.
// - Every civilization uses goods by its population; war doubles its use of weapons
//   and shields. Stocks never go below nothing and are capped at WORLD_STOCK_CAP
//   seasons of use.
// - Civilizations at peace whose capitals lie within WORLD_TRADE_RANGE regions trade:
//   one with more than two seasons' use of a kind sends some to one short of it.
// - Prices follow supply and demand: a year's use over the stock, from 0.5 to 2.
//
// Fortresses take part. Each fortress slot writes what it traded with each
// civilization into relations.json in its world save, which the host copies to
// data/fortresses/<id>/save/. Each season the lobby takes in what is new: goods the
// fortress sold go into the buying civilization's stock (lowering their price there),
// goods it bought come out of it. A slot gets the prices of its home civilization and
// trade partners in cfg/fortress.json as "prices" when it starts, and its caravans
// trade at them (economy/liaison.dm trade_value_of() and caravan_price()).

#define WORLD_SEASON_MINUTES 30
#define WORLD_STOCK_CAP 8
#define WORLD_TRADE_RANGE 32
/// Value of trade goods that makes one unit of world stock.
#define WORLD_VALUE_PER_UNIT 10

/datum/fortress_world
	/// Seasons the economy has run.
	var/economy_season = 0
	/// Lobby minutes since the last season.
	var/economy_minutes = 0
	/// Civilization id (as text) to kind of goods to stock.
	var/list/civ_stock = list()
	/// Fortress id to what the lobby already took in from its relations.json:
	/// civilization name to kind to list(sold value, bought value).
	var/list/absorbed = list()

/// Goods one site of race makes in a season, by kind, on its land.
/proc/world_site_output(race, biome)
	var/list/output
	switch(race)
		if("dwarf")
			output = list("metal bars" = 6, "weapons" = 3, "shields" = 2, "tools" = 3, "stone and wood" = 6, "drink" = 4, "food" = 3, "clothing and armour" = 2)
		if("human")
			output = list("metal bars" = 2, "weapons" = 2, "shields" = 1, "tools" = 3, "stone and wood" = 4, "drink" = 3, "food" = 6, "clothing and armour" = 4)
		if("elf")
			output = list("drink" = 2, "food" = 5, "clothing and armour" = 3, "stone and wood" = 1)
		else
			output = list("weapons" = 3, "metal bars" = 1, "food" = 1)
	output = output.Copy()
	switch(biome)
		if("mountain")
			if(output["metal bars"])
				output["metal bars"] = round(output["metal bars"] * 1.5)
		if("forest")
			output["stone and wood"] = (output["stone and wood"] || 0) + 2
			output["food"] = (output["food"] || 0) + 1
		if("grassland")
			output["food"] = (output["food"] || 0) + 2
		if("desert", "glacier", "tundra")
			if(output["food"])
				output["food"] = max(output["food"] - 2, 0)
	return output

/// Goods a civilization uses in a season, by kind.
/proc/world_civ_use(list/civ)
	var/people = max(round(civ["population"] / 20), 1)
	var/war = civ["at_war"] ? 2 : 1
	return list(
		"food" = people * 4,
		"drink" = people * 3,
		"clothing and armour" = people,
		"tools" = max(round(people / 2), 1),
		"weapons" = max(round(people / 2), 1) * war,
		"shields" = max(round(people / 3), 1) * war,
		"metal bars" = people,
		"stone and wood" = people)

/datum/fortress_world/proc/stock_of(list/civ)
	var/key = "[civ["id"]]"
	if(!islist(civ_stock[key]))
		var/list/fresh = list()
		var/list/use = world_civ_use(civ)
		for(var/kind in trade_categories())
			fresh[kind] = (use[kind] || 1) * 2
		civ_stock[key] = fresh
	return civ_stock[key]

/datum/fortress_world/proc/civ_by_name(name)
	for(var/list/civ in civs)
		if(civ["name"] == name)
			return civ
	return null

/// Prices of each kind of goods for a civilization: a year's use over its stock,
/// 0.5 to 2, to the nearest 0.05.
/datum/fortress_world/proc/civ_prices(list/civ)
	. = list()
	var/list/stock = stock_of(civ)
	var/list/use = world_civ_use(civ)
	for(var/kind in trade_categories())
		var/demand = (use[kind] || 1) * 4
		.[kind] = round(clamp(demand / max(stock[kind] || 0, 1), 0.5, 2), 0.05)

/// Prices for the civilizations a fortress trades with, by name: what a slot gets.
/datum/fortress_world/proc/prices_for(list/names)
	. = list()
	for(var/name in names)
		var/list/civ = civ_by_name(name)
		if(civ)
			.[name] = civ_prices(civ)

/// One season of the world economy: make, use and trade goods.
/datum/fortress_world/proc/run_season()
	economy_season++
	for(var/list/site in sites)
		var/list/civ = site["civ"] ? civ_by_id(site["civ"]) : null
		if(!civ)
			continue
		var/list/stock = stock_of(civ)
		var/list/output = world_site_output(civ["race"], biome[site["tile"]])
		for(var/kind in output)
			stock[kind] = (stock[kind] || 0) + output[kind]
	for(var/list/civ in civs)
		var/list/stock = stock_of(civ)
		var/list/use = world_civ_use(civ)
		for(var/kind in trade_categories())
			stock[kind] = clamp((stock[kind] || 0) - (use[kind] || 0), 0, (use[kind] || 1) * WORLD_STOCK_CAP)
	for(var/list/seller in civs)
		if(seller["at_war"])
			continue
		for(var/list/buyer in civs)
			if(buyer == seller || buyer["at_war"] || capital_distance(seller, buyer) > WORLD_TRADE_RANGE)
				continue
			var/list/seller_stock = stock_of(seller)
			var/list/buyer_stock = stock_of(buyer)
			var/list/seller_use = world_civ_use(seller)
			var/list/buyer_use = world_civ_use(buyer)
			for(var/kind in trade_categories())
				var/surplus = (seller_stock[kind] || 0) - (seller_use[kind] || 1) * 2
				var/shortfall = (buyer_use[kind] || 1) - (buyer_stock[kind] || 0)
				if(surplus <= 0 || shortfall <= 0)
					continue
				var/amount = max(round(min(surplus / 4, shortfall)), 1)
				seller_stock[kind] -= amount
				buyer_stock[kind] = (buyer_stock[kind] || 0) + amount
	return economy_season

/datum/fortress_world/proc/capital_distance(list/a, list/b)
	var/i = a["capital"]
	var/j = b["capital"]
	if(!isnum(i) || !isnum(j))
		return INFINITY
	return max(abs((i - 1) % width - (j - 1) % width), abs(round((i - 1) / width) - round((j - 1) / width)))

/// Takes in what a fortress traded since last time, from its relations.json data:
/// list("trade" = list(civ name = list(kind = list(sold value, bought value)))).
/// Returns how many units moved.
/datum/fortress_world/proc/absorb_fortress_trade(fortress_id, list/relations)
	. = 0
	var/list/trade = islist(relations) ? relations["trade"] : null
	if(!islist(trade))
		return
	if(!islist(absorbed[fortress_id]))
		absorbed[fortress_id] = list()
	var/list/seen = absorbed[fortress_id]
	for(var/name in trade)
		var/list/civ = civ_by_name(name)
		var/list/kinds = trade[name]
		if(!civ || !islist(kinds))
			continue
		var/list/stock = stock_of(civ)
		if(!islist(seen[name]))
			seen[name] = list()
		var/list/seen_kinds = seen[name]
		for(var/kind in kinds)
			var/list/totals = kinds[kind]
			if(!(kind in trade_categories()) || !islist(totals) || length(totals) < 2 || !isnum(totals[1]) || !isnum(totals[2]))
				continue
			var/list/before = islist(seen_kinds[kind]) ? seen_kinds[kind] : list(0, 0)
			var/sold = max(totals[1] - before[1], 0)
			var/bought = max(totals[2] - before[2], 0)
			var/units = round((sold - bought) / WORLD_VALUE_PER_UNIT)
			stock[kind] = max((stock[kind] || 0) + units, 0)
			seen_kinds[kind] = list(totals[1], totals[2])
			. += abs(units)

/// The economy's part of the world file.
/datum/fortress_world/proc/economy_to_list()
	return list("season" = economy_season, "minutes" = economy_minutes, "stock" = civ_stock, "absorbed" = absorbed)

/datum/fortress_world/proc/economy_from_list(list/data)
	if(!islist(data))
		return
	if(isnum(data["season"]))
		economy_season = data["season"]
	if(isnum(data["minutes"]))
		economy_minutes = data["minutes"]
	if(islist(data["stock"]))
		civ_stock = data["stock"]
	if(islist(data["absorbed"]))
		absorbed = data["absorbed"]

/// Each minute in the lobby: runs a season when one is due, taking in what the
/// fortresses traded first, and saves the world.
SUBSYSTEM_DEF(world_economy)
	name = "World Economy"
	wait = 1 MINUTES
	flags = SS_NO_INIT | SS_BACKGROUND | SS_KEEP_TIMING
	runlevels = RUNLEVEL_LOBBY | RUNLEVEL_SETUP | RUNLEVEL_GAME | RUNLEVEL_POSTGAME

/datum/controller/subsystem/world_economy/fire(resumed)
	if(!fortress_lobby() || GLOB.fortress_world_generating)
		return
	var/datum/fortress_world/current = fortress_world()
	if(!current)
		return
	current.economy_minutes++
	if(current.economy_minutes < WORLD_SEASON_MINUTES)
		return
	current.economy_minutes = 0
	GLOB.fortress_store.load()
	for(var/id in GLOB.fortress_store.records)
		var/datum/fortress_record/record = GLOB.fortress_store.records[id]
		if(record.adventure || !current.holds(record))
			continue // adventures are taken in on park; skip fortresses from older worlds
		var/path = "[GLOB.fortress_store.root][id]/save/relations.json"
		if(!fexists(path))
			continue
		var/raw = file2text(path)
		if(!length(raw))
			continue
		var/list/relations
		try
			relations = json_decode(raw)
		catch
			log_world("ERROR: world economy: could not decode [path]; skipped.")
			continue
		if(!islist(relations))
			continue
		current.absorb_fortress_trade(id, relations)
		current.absorb_fortress_slain(relations, record.name)
		current.absorb_fortress_sites(id, relations, record.name)
	current.run_season()
	current.save()

#undef WORLD_SEASON_MINUTES
#undef WORLD_STOCK_CAP
#undef WORLD_TRADE_RANGE
#undef WORLD_VALUE_PER_UNIT

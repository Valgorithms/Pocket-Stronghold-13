// The site a fortress is generated for. A fortress slot reads it from
// fortress.json in the config folder (cfg/ on a normal server): the seed, how
// the land looks, where the fortress is saved and who is on its roster.
// Without the file every setting is left to chance and today's round mode
// runs unchanged.
//
// {
//   "seed": 123456,           1-999999, the same seed and settings give the same map
//   "relief": 70,             0 flat to 100 mountainous
//   "trees": 30,              0 bare to 100 thick forest
//   "river": "major",         "none", "brook", "river" or "major"
//   "lakes": false,           lakes in hollows
//   "temperature": 40,        0 freezing to 100 scorching (recorded for later systems)
//   "rainfall": 50,           0 desert to 100 wet: how often it rains
//   "evil": 10,               0 to 100: from 66 up the land is evil (evil_lands.dm)
//   "evil_rain": "slime", "evil_fog": "numbing",   what falls and drifts over evil land
//   "savagery": 80,           0 to 100: how many wild animals roam the map
//   "cavern_layers": 2,       0 to 2 great caverns (these seven come from the lobby's
//   "cavern_open": 40,        world settings, world_params.dm); 0-100, open share of a cavern
//   "cavern_passage": 50,     0-100, how wide its winding passages are
//   "cavern_water": 30,       0-100, how much of it lies under water
//   "magma": true,            a magma sea on the deepest level
//   "minerals": 100,          DF's mineral scarcity: 100 everywhere to 100000 almost none
//   "volcano": false,         a volcano's magma pool on the surface
//   "save_root": "fortresses/hill-12",
//   "roster": ["somekey", "otherkey"],
//   "banned": ["badkey"],     never let in, even when public
//   "public": false,          false: only the roster (and admins) may join
//   "ai_work": true,          unclaimed dwarves work under the dwarf AI (dwarf_ai.dm)
//   "ai_rest": ["somekey"],   players whose dwarves sleep instead while they are away
//   "fortress_id": "a1b2c3d4", "fortress_name": "...", "owner": "somekey",
//   "lobby_port": 4000,        set by the Fortress Mode lobby for its slots
//   "embark": {...},           the first wagon's dwarves and supplies (embark_plan.dm)
//   "home": {...},             the home civilization (home_civ.dm)
//   "neighbours": [...],       hostile sites in raid range (neighbours.dm)
//   "traders": [...],          peaceful civilizations that may trade (foreign_trade.dm)
//   "prices": {...}            civilization name to kind of goods to price (world_economy.dm)
// }

#define EMBARK_SITE_FILE "fortress.json"

GLOBAL_DATUM(embark_site, /datum/embark_site)

/// This round's embark site, read on first use.
/proc/embark_site()
	RETURN_TYPE(/datum/embark_site)
	if(!GLOB.embark_site)
		var/datum/embark_site/site = new
		var/path = "[global.config?.directory || "cfg"]/[EMBARK_SITE_FILE]"
		if(fexists(path))
			var/list/decoded
			try
				decoded = json_decode(file2text(path))
			catch
				decoded = null
			var/error = site.load(decoded)
			if(error)
				log_world("ERROR: [path]: [error]. Generating as if it were absent.")
				site = new
			else
				site.from_file = TRUE
		GLOB.embark_site = site
	return GLOB.embark_site

/datum/embark_site
	/// Read from fortress.json; FALSE in round mode.
	var/from_file = FALSE
	/// Every setting below is null when left to chance.
	var/seed
	var/relief
	var/trees
	var/river
	var/lakes
	var/temperature
	/// 0 desert to 100 wet; null for a site from before it was sent. How often it rains (weather.dm).
	var/rainfall
	var/evil
	var/savagery
	/// From the world's settings; null in older worlds and in round mode.
	var/cavern_layers
	var/cavern_open
	var/cavern_passage
	var/cavern_water
	var/magma
	var/minerals
	var/volcano
	var/save_root
	var/list/roster = list()
	/// Players banned from this fortress, even when it is public.
	var/list/banned = list()
	/// Anyone may join. A slot made by the lobby says; otherwise open as before.
	var/open_to_all = TRUE
	var/fortress_id
	var/fortress_name
	var/owner
	/// The lobby's port, so players turned away or leaving can be sent back.
	var/lobby_port
	/// Unclaimed dwarves work under the dwarf AI. Off: they sleep until claimed.
	var/ai_work = TRUE
	/// Players whose dwarves sleep, instead of working under the AI, while they are away.
	var/list/ai_rest = list()
	/// The embark plan (see embark_plan.dm) the first wagon brings, or null.
	var/list/embark
	/// The home civilization (see home_civ.dm), or null.
	var/list/home
	/// Hostile sites in raid range (see neighbours.dm); null outside Fortress Mode.
	var/list/neighbours
	/// Peaceful civilizations that may send caravans (see foreign_trade.dm).
	var/list/traders
	/// Civilization name to kind of goods to price, from the lobby's world economy.
	var/list/prices

/// Fills the site from decoded JSON. Returns null, or what is wrong.
/datum/embark_site/proc/load(list/data)
	if(!islist(data))
		return "the file must hold one JSON object"
	if(!isnull(data["seed"]))
		if(!isnum(data["seed"]) || data["seed"] != round(data["seed"]) || data["seed"] < 1 || data["seed"] > 999999)
			return "seed must be a whole number from 1 to 999999"
		seed = data["seed"]
	for(var/key in list("relief", "trees", "temperature", "rainfall", "evil", "savagery", "cavern_open", "cavern_passage", "cavern_water"))
		var/value = data[key]
		if(isnull(value))
			continue
		if(!isnum(value) || value < 0 || value > 100)
			return "[key] must be a number from 0 to 100"
		vars[key] = value
	if(!isnull(data["river"]))
		if(!(data["river"] in list("none", "brook", "river", "major")))
			return "river must be none, brook, river or major"
		river = data["river"]
	if(!isnull(data["lakes"]))
		if(data["lakes"] != TRUE && data["lakes"] != FALSE)
			return "lakes must be true or false"
		lakes = data["lakes"]
	for(var/key in list("magma", "volcano"))
		if(isnull(data[key]))
			continue
		if(data[key] != TRUE && data[key] != FALSE)
			return "[key] must be true or false"
		vars[key] = data[key]
	if(!isnull(data["cavern_layers"]))
		if(!(data["cavern_layers"] in list(0, 1, 2)))
			return "cavern_layers must be 0, 1 or 2"
		cavern_layers = data["cavern_layers"]
	if(!isnull(data["minerals"]))
		if(!isnum(data["minerals"]) || data["minerals"] < 100 || data["minerals"] > 100000)
			return "minerals must be a number from 100 to 100000"
		minerals = data["minerals"]
	if(!isnull(data["save_root"]))
		if(!istext(data["save_root"]) || !findtext(data["save_root"], regex(@"^[A-Za-z0-9_\-/]{1,120}$")) || findtext(data["save_root"], ".."))
			return "save_root must be a relative folder of letters, digits, -, _ and /"
		save_root = data["save_root"]
	if(!isnull(data["roster"]))
		if(!islist(data["roster"]))
			return "roster must be a list of ckeys"
		for(var/key in data["roster"])
			if(!is_valid_fortress_account_key(key))
				return "roster entries must be ckeys"
			roster |= key
	if(!isnull(data["banned"]))
		if(!islist(data["banned"]))
			return "banned must be a list of ckeys"
		for(var/key in data["banned"])
			if(!is_valid_fortress_account_key(key))
				return "banned entries must be ckeys"
			banned |= key
	if(!isnull(data["public"]))
		if(data["public"] != TRUE && data["public"] != FALSE)
			return "public must be true or false"
		open_to_all = data["public"]
	if(!isnull(data["adventure"]))
		var/adventure_error = adventure_check(data["adventure"])
		if(adventure_error)
			return "adventure [adventure_error]"
		adventure = data["adventure"]
	var/evil_error = load_evil(data)
	if(evil_error)
		return evil_error
	var/ai_error = load_ai(data)
	if(ai_error)
		return ai_error
	if(!isnull(data["fortress_id"]))
		if(!lifecycle_hex(data["fortress_id"], 8))
			return "fortress_id must be 8 lowercase hex characters"
		fortress_id = data["fortress_id"]
	if(!isnull(data["fortress_name"]))
		if(!istext(data["fortress_name"]) || length(data["fortress_name"]) > 64)
			return "fortress_name must be text"
		fortress_name = data["fortress_name"]
	if(!isnull(data["owner"]))
		if(!is_valid_fortress_account_key(data["owner"]))
			return "owner must be a ckey"
		owner = data["owner"]
		roster |= owner
	if(!isnull(data["lobby_port"]))
		if(!isnum(data["lobby_port"]) || data["lobby_port"] != round(data["lobby_port"]) || data["lobby_port"] < 1 || data["lobby_port"] > 65535)
			return "lobby_port must be a port number"
		lobby_port = data["lobby_port"]
	if(!isnull(data["home"]))
		var/home_error = home_civ_check(data["home"])
		if(home_error)
			return "home: [home_error]"
		home = data["home"]
	if(!isnull(data["neighbours"]))
		var/neighbour_error = neighbours_check(data["neighbours"])
		if(neighbour_error)
			return "neighbours: [neighbour_error]"
		neighbours = data["neighbours"]
	if(!isnull(data["traders"]))
		var/traders_error = traders_check(data["traders"])
		if(traders_error)
			return "traders: [traders_error]"
		traders = data["traders"]
	if(!isnull(data["prices"]))
		var/prices_error = prices_check(data["prices"])
		if(prices_error)
			return "prices: [prices_error]"
		prices = data["prices"]
	if(isnum(data["reclaim"]))
		reclaim = max(round(data["reclaim"]), 0)
	if(!isnull(data["embark"]))
		var/datum/embark_plan/plan = new
		var/plan_error = plan.from_list(data["embark"])
		if(plan_error)
			return "embark: [plan_error]"
		embark = plan.to_list()
	return null

/// A short text of everything that shapes the map, so a world save is only
/// laid over the site it was made for.
/// Reads ai_work and ai_rest. Returns null, or what is wrong.
/datum/embark_site/proc/load_ai(list/data)
	if(!isnull(data["ai_work"]))
		if(data["ai_work"] != TRUE && data["ai_work"] != FALSE)
			return "ai_work must be true or false"
		ai_work = data["ai_work"]
	if(!isnull(data["ai_rest"]))
		if(!islist(data["ai_rest"]))
			return "ai_rest must be a list of ckeys"
		var/list/rest = list()
		for(var/key in data["ai_rest"])
			if(!is_valid_fortress_account_key(key))
				return "ai_rest entries must be ckeys"
			rest |= key
		ai_rest = rest
	return null

/datum/embark_site/proc/signature()
	. = "[relief];[trees];[river];[lakes]"
	// Only when a world sets them, so older saves still fit their site.
	if(!isnull(cavern_layers) || !isnull(minerals) || !isnull(volcano))
		. += ";[cavern_layers];[cavern_open];[cavern_passage];[cavern_water];[magma];[minerals];[volcano]"

/// Ore veins for each patch of rock: 2 where ore is everywhere, down to a few in a hundred.
/datum/embark_site/proc/veins_per_patch()
	if(isnull(minerals) || minerals <= 100)
		return 2
	// Each tenfold rise in scarcity halves the ore.
	return 2 * 0.5 ** log(10, minerals / 100)

/// Mountain bias for the relief: -0.3 flat to +0.3 mountainous.
/datum/embark_site/proc/mountain_bias()
	return isnull(relief) ? rand(-30, 30) / 100 : (relief - 50) * 0.006

/// Added to the forest field: -0.6 bare to +0.3 thick forest.
/datum/embark_site/proc/woodland()
	if(isnull(trees))
		return rand(-15, 15) / 100
	return trees >= 50 ? (trees - 50) * 0.006 : (trees - 50) * 0.012

/// Multiplier on the flow a channel needs before it shows as a river.
/// INFINITY means no rivers.
/datum/embark_site/proc/river_scale()
	switch(river)
		if("none")
			return INFINITY
		if("brook")
			return 2.2
		if("river")
			return 1
		if("major")
			return 0.45
	return rand(60, 160) / 100

/datum/embark_site/proc/has_lakes()
	return isnull(lakes) ? TRUE : lakes

/// Most wild animals at once: 150 by default, 75 to 225 with savagery.
/datum/embark_site/proc/wildlife_cap(base = 150)
	return isnull(savagery) ? base : round(base * (0.5 + savagery / 100))

#undef EMBARK_SITE_FILE

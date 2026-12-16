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
//   "evil": 10,               0 to 100 (recorded for later systems)
//   "savagery": 80,           0 to 100: how many wild animals roam the map
//   "save_root": "fortresses/hill-12",
//   "roster": ["somekey", "otherkey"]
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
			var/error = site.load(json_decode(file2text(path)))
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
	var/evil
	var/savagery
	var/save_root
	var/list/roster = list()

/// Fills the site from decoded JSON. Returns null, or what is wrong.
/datum/embark_site/proc/load(list/data)
	if(!islist(data))
		return "the file must hold one JSON object"
	if(!isnull(data["seed"]))
		if(!isnum(data["seed"]) || data["seed"] != round(data["seed"]) || data["seed"] < 1 || data["seed"] > 999999)
			return "seed must be a whole number from 1 to 999999"
		seed = data["seed"]
	for(var/key in list("relief", "trees", "temperature", "evil", "savagery"))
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
	if(!isnull(data["save_root"]))
		if(!istext(data["save_root"]) || !findtext(data["save_root"], regex(@"^[A-Za-z0-9_\-/]{1,120}$")) || findtext(data["save_root"], ".."))
			return "save_root must be a relative folder of letters, digits, -, _ and /"
		save_root = data["save_root"]
	if(!isnull(data["roster"]))
		if(!islist(data["roster"]))
			return "roster must be a list of ckeys"
		for(var/key in data["roster"])
			if(!istext(key) || ckey(key) != key)
				return "roster entries must be ckeys"
			roster |= key
	return null

/// A short text of everything that shapes the map, so a world save is only
/// laid over the site it was made for.
/datum/embark_site/proc/signature()
	return "[relief];[trees];[river];[lakes]"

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

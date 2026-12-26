// The years before play. Once the land and its peoples are placed, the generator runs
// through the settings' years of history: settlements are founded one after another,
// goblins raze some of them, megabeasts raid others and sometimes meet a hero, and
// necromancers raise their towers. What is left stands on the world map (razed places
// as ruins, beasts already dead as slain lairs), and the telling is kept with the world
// for its Legends page and for the quests people give adventurers.

/// Most events kept with a world.
#define WORLD_HISTORY_LIMIT 160
/// At most this share of settlements ends up in ruins.
#define WORLD_RUIN_SHARE 0.15

/datum/fortress_world
	/// Years of history before play.
	var/history_years = 0
	/// Each: list("year", "text", "tile" = where, or null), oldest first.
	var/list/history = list()

/datum/fortress_world/proc/add_history(year, text, tile)
	history += list(list("year" = year, "text" = text, "tile" = tile))

/// Puts an event in the telling under its year, to be sorted at the end.
/datum/fortress_world/proc/tell_history(list/told, year, text, tile)
	LAZYINITLIST(told["[year]"])
	told["[year]"] += list(list(text, tile))

/// A person's name out of history.
/datum/fortress_world/proc/hero_name(race)
	switch(race)
		if("elf")
			return "[syllables(list("ela", "ri", "thi", "lo", "fae", "mi", "sil"), 2)] [roll_pick(list("Dewleaf", "Starbough", "Mosswalker", "Dawnsong"))]"
		if("human")
			return "[syllables(list("al", "ber", "ro", "wen", "gar", "is", "ed", "mar"), 2)] [roll_pick(list("Marsh", "Holt", "Fairweather", "Stone", "Reeve", "Barrow"))]"
		if("goblin", "kobold")
			return "[syllables(list("sna", "gub", "ok", "zol", "nus", "ra", "kez"), 2)]"
	return "[syllables(list("ur", "ist", "dod", "ok", "zas", "ber", "kog", "mer", "rith"), 2)] [roll_pick(list("Hammerfall", "Ironvein", "Deepdelver", "Goldbeard", "Stonehand", "Coalbrow"))]"

/// Runs the years. Placed settlements get the year they were founded.
/datum/fortress_world/proc/run_history(years)
	stage = "Telling the years"
	history_years = years
	history = list()
	var/list/told = list() // year as text = list of events, so the telling comes out in order
	var/list/towns = list()
	var/list/lairs = list()
	for(var/n in 1 to length(sites))
		var/list/site = sites[n]
		var/list/civ = site["civ"] ? civ_by_id(site["civ"]) : null
		if(civ)
			var/capital = civ["capital"] == site["tile"]
			site["founded"] = capital ? 1 : roll_number(2, max(round(years * 0.7), 2))
			if(capital)
				tell_history(told, 1, "[civ["name"]] raised [site["name"]], their first [site["type"]].", site["tile"])
			else
				towns += n
		else if(site["type"] == "tower")
			var/year = roll_number(2, max(years - 1, 2))
			site["founded"] = year
			var/race = roll_pick(list("human", "dwarf"))
			var/necromancer = hero_name(race)
			site["lord"] = necromancer
			site["lord_race"] = race
			tell_history(told, year, "[necromancer] learned the secrets of life and death and raised the tower of [site["name"]].", site["tile"])
		else if(site["type"] == "lair")
			lairs += n
	// Goblins and beasts have a chance at something every few years.
	var/most_ruins = round(length(towns) * WORLD_RUIN_SHARE)
	var/ruins = 0
	var/rounds = min(round(years / 4), 120)
	for(var/turn in 1 to rounds)
		var/year = clamp(round(turn * years / rounds), 2, years)
		if(roll_chance(45) && ruins < most_ruins && raze_a_town(year, towns, told))
			ruins++
		if(length(lairs) && roll_chance(30))
			beast_year(year, lairs, towns, told)
		if(turn % 16 == 0)
			CHECK_TICK
	for(var/year in 1 to years)
		for(var/list/event in told["[year]"])
			if(length(history) < WORLD_HISTORY_LIMIT)
				add_history(year, event[1], event[2])

/// Goblins raze a settlement near one of theirs. TRUE when one fell.
/datum/fortress_world/proc/raze_a_town(year, list/towns, list/told)
	var/list/hordes = list()
	for(var/list/civ in civs)
		if(civ["race"] == "goblin")
			hordes += list(civ)
	var/list/horde = roll_pick(hordes)
	if(!horde)
		return FALSE
	var/victim = 0
	var/closest = INFINITY
	for(var/attempt in 1 to 12)
		var/n = roll_pick(towns)
		if(!n)
			return FALSE
		var/list/site = sites[n]
		if(site["civ"] == horde["id"] || site["founded"] >= year)
			continue
		var/list/owner = civ_by_id(site["civ"])
		if(owner["race"] == "goblin")
			continue
		var/distance = tile_distance(site["tile"], horde["capital"])
		if(distance < closest)
			closest = distance
			victim = n
	if(!victim || closest > max(width / 3, 6))
		return FALSE
	var/list/fallen = sites[victim]
	var/list/owner = civ_by_id(fallen["civ"])
	tell_history(told, year, "[horde["name"]] sacked [fallen["name"]], [site_type_text(fallen["type"])] of [owner["name"]]. Nobody went back.", fallen["tile"])
	fallen["former"] = "[site_type_text(fallen["type"])] of [owner["name"]]"
	fallen["razed"] = year
	fallen["razed_by"] = horde["name"]
	fallen["type"] = "ruin"
	fallen["civ"] = null
	owner["population"] = max(round(owner["population"] * 0.94), 20)
	towns -= victim
	return TRUE

/// A megabeast raids the nearest settlement, or a hero ends it.
/datum/fortress_world/proc/beast_year(year, list/lairs, list/towns, list/told)
	var/n = roll_pick(lairs)
	var/list/lair = sites[n]
	var/nearest
	var/closest = INFINITY
	for(var/t in towns)
		var/list/site = sites[t]
		if(site["founded"] > year)
			continue
		var/distance = tile_distance(site["tile"], lair["tile"])
		if(distance < closest)
			closest = distance
			nearest = t
	if(!nearest)
		return
	var/list/town = sites[nearest]
	var/list/civ = civ_by_id(town["civ"])
	// Half the beasts at most die before play, so there is something left to hunt.
	var/alive = 0
	var/total = 0
	for(var/list/site in sites)
		if(site["type"] == "lair")
			total++
			if(!site["slain"])
				alive++
	if(lair["raids"] && alive * 2 > total + 1 && roll_chance(25))
		var/hero = hero_name(civ["race"])
		lair["slain"] = TRUE
		lair["slain_by"] = hero
		lair["slain_year"] = year
		lairs -= n
		tell_history(told, year, "[hero] of [town["name"]] slew [lair_beast_text(lair)] in [lair["name"]].", lair["tile"])
		return
	lair["raids"] = (lair["raids"] || 0) + 1
	lair["last_raid"] = town["name"]
	civ["population"] = max(round(civ["population"] * 0.98), 20)
	tell_history(told, year, "[capitalize(lair_beast_text(lair))] came down on [town["name"]].", town["tile"])

/// What happened on or near a tile, latest first: list(year, text) each.
/datum/fortress_world/proc/history_near(tile, range = 0, limit = 5)
	RETURN_TYPE(/list)
	. = list()
	for(var/n in length(history) to 1 step -1)
		var/list/event = history[n]
		if(event["tile"] && tile_distance(event["tile"], tile) <= range)
			. += list(event)
			if(length(.) >= limit)
				return

#undef WORLD_HISTORY_LIMIT
#undef WORLD_RUIN_SHARE

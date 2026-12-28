// What the lobby's world has to say to adventurers (Adventure Mode): the place on a
// tile, the way there, the quests people around a settlement would give, what they
// tell, and the adventurers who settled down. Read by adventure_store.dm.

/// Tiles a party covers in a day on the road.
#define ADVENTURE_TILES_A_DAY 2
/// How far people send adventurers, in tiles of road.
#define ADVENTURE_QUEST_RANGE 40
/// How far a traveller goes at least who asks for company, and from where on they are ambushed twice.
#define ADVENTURE_ESCORT_LEAST 4
#define ADVENTURE_ESCORT_FAR 14
/// Most adventurers' deeds added to a world's history.
#define ADVENTURE_HISTORY_LIMIT 400
#define ADVENTURE_RETIRED_LIMIT 100
/// Chance of company at a camp, on calm and on savage ground.
#define ADVENTURE_AMBUSH_CALM 10
#define ADVENTURE_AMBUSH_SAVAGE 55

/datum/fortress_world
	/// Adventurers who settled down: list("tile", "name", "race", "gender").
	var/list/retired = list()

/// The site on tile i, or null.
/datum/fortress_world/proc/site_on(i)
	RETURN_TYPE(/list)
	var/n = site_at["[i]"]
	return n ? sites[n] : null

/datum/fortress_world/proc/tile_x(i)
	return (i - 1) % width + 1

/datum/fortress_world/proc/tile_y(i)
	return round((i - 1) / width) + 1

/// Settlements of the peaceful peoples, where strangers are welcome.
/datum/fortress_world/proc/is_peaceful_settlement(list/site)
	if(site?["held_by"])
		return TRUE // dwarves of a fortress hold it (site_changes.dm)
	var/list/civ = site?["civ"] ? civ_by_id(site["civ"]) : null
	return civ && !civ["at_war"] && (civ["race"] in list("dwarf", "human", "elf"))

/// Tiles of road from tile start to every tile, going round seas and lakes; null where no
/// road leads.
/datum/fortress_world/proc/road_distances(start)
	RETURN_TYPE(/list)
	var/list/distance = new /list(width * height)
	distance[start] = 0
	var/list/frontier = list(start)
	var/step = 0
	while(length(frontier))
		step++
		var/list/next = list()
		for(var/i in frontier)
			var/x = tile_x(i)
			var/y = tile_y(i)
			for(var/dy in -1 to 1)
				for(var/dx in -1 to 1)
					if(!valid(x + dx, y + dy))
						continue
					var/n = tile(x + dx, y + dy)
					if(!isnull(distance[n]) || biome[n] == "ocean" || lake[n])
						continue
					distance[n] = step
					next += n
		frontier = next
	return distance

/// Days on the road for a distance in tiles, on foot or when everybody rides.
/proc/adventure_days(distance, mounted = FALSE)
	return max(CEILING(distance / (ADVENTURE_TILES_A_DAY * (mounted ? 2 : 1)), 1), 1)

/// "north-east", from one tile to another.
/datum/fortress_world/proc/heading(start, goal)
	var/dx = tile_x(goal) - tile_x(start)
	var/dy = tile_y(goal) - tile_y(start)
	var/list/parts = list()
	if(abs(dy) * 2 >= abs(dx) && dy)
		parts += dy > 0 ? "north" : "south"
	if(abs(dx) * 2 >= abs(dy) && dx)
		parts += dx > 0 ? "east" : "west"
	return jointext(parts, "-")

/// The nearest site to tile i, itself included.
/datum/fortress_world/proc/nearest_site(i)
	RETURN_TYPE(/list)
	var/closest = INFINITY
	for(var/list/site in sites)
		var/d = tile_distance(site["tile"], i)
		if(d < closest)
			closest = d
			. = site

/// What a party finds on tile (x, y): the "place" block of an adventure's site
/// (adventure_state.dm). fortress is the player fortress standing there, if any.
/datum/fortress_world/proc/adventure_place(x, y, datum/fortress_record/fortress)
	RETURN_TYPE(/list)
	var/i = tile(x, y)
	var/list/here = list("x" = x, "y" = y, "kind" = "wilds", "race" = null, "civ" = null, "peaceful" = FALSE)
	if(fortress)
		here["kind"] = "fortress"
		here["name"] = fortress.name
		here["text"] = "[fortress.name], a fortress led by [fortress.owner]"
		return here
	var/list/site = site_on(i)
	if(!site || site["type"] == "camp")
		var/list/near = nearest_site(i)
		here["name"] = near ? "the [biome[i]] near [near["name"]]" : "the [biome[i]]"
		here["text"] = here["name"]
		if(prob(ADVENTURE_AMBUSH_CALM + (ADVENTURE_AMBUSH_SAVAGE - ADVENTURE_AMBUSH_CALM) * savagery[i] / 100))
			here["ambush"] = evil[i] >= 50 ? "undead" : "goblin"
		return here
	var/list/civ = site["civ"] ? civ_by_id(site["civ"]) : null
	here["name"] = site["name"]
	here["race"] = civ?["race"]
	here["civ"] = civ?["name"]
	here["text"] = "[site["name"]], [site_type_text(site["type"])][civ ? " of [civ["name"]]" : ""]"
	if(site["held_by"])
		here["kind"] = "settlement"
		here["race"] = "dwarf"
		here["peaceful"] = TRUE
		here["text"] = "[site["name"]], held by the dwarves of [site["holder"]]"
	else switch(site["type"])
		if("tower")
			here["kind"] = "tower"
			here["race"] = "necromancer"
			here["lord"] = site["lord"]
			here["lord_race"] = site["lord_race"]
		if("lair")
			here["kind"] = "lair"
			here["beast"] = site["beast"]
			here["beast_kind"] = site["kind"]
			here["slain"] = site["slain"] ? TRUE : FALSE
			here["text"] = site["slain"] ? "[site["name"]], where [lair_beast_text(site)] once laired" : "[site["name"]], the lair of [lair_beast_text(site)]"
		if("ruin")
			// A cave or a tower a party emptied keeps its shape.
			here["emptied"] = site["cleared"] ? TRUE : FALSE
			here["kind"] = !site["cleared"] ? "ruin" : (site["former"] == site_type_text("tower") ? "tower" : "cave")
			here["race"] = findtext(site["former"], "mountain hall") || findtext(site["former"], "hillocks") ? "dwarf" : "human"
			here["text"] = site["cleared"] ? "[site["name"]], [site["former"]] that stands empty" : "the ruins of [site["name"]]"
		if("dark fortress", "cave")
			here["kind"] = site["type"]
		else
			here["kind"] = "settlement"
			here["large"] = civ && civ["capital"] == site["tile"]
			here["peaceful"] = is_peaceful_settlement(site) ? TRUE : FALSE
	if(here["kind"] == "settlement")
		var/list/settled = list()
		for(var/list/person in retired)
			if(person["tile"] == i)
				settled += list(list("name" = person["name"], "race" = person["race"], "gender" = person["gender"], "role" = "retired adventurer"))
		here["residents"] = settled
	return here

/// The sites a filter wants within the quest range of road, nearest first.
/datum/fortress_world/proc/sites_by_road(list/distance)
	RETURN_TYPE(/list)
	. = list()
	for(var/list/site in sites)
		var/d = distance[site["tile"]]
		if(!d || d > ADVENTURE_QUEST_RANGE)
			continue
		. += list(list("site" = site, "distance" = d))
	sortTim(., GLOBAL_PROC_REF(cmp_world_map_distance))

/// The quests the people on tile i have, one of each kind, the nearest the party
/// has not had yet.
/datum/fortress_world/proc/quest_offers(i, list/distance, list/had)
	RETURN_TYPE(/list)
	. = list()
	var/list/home = site_on(i)
	if(!is_peaceful_settlement(home))
		return
	var/list/known = list()
	for(var/list/quest in had)
		known["[quest["id"]]"] = TRUE
	var/list/given = list()
	for(var/list/entry in sites_by_road(distance))
		var/list/site = entry["site"]
		var/d = entry["distance"]
		var/way = "[adventure_days(d)] day\s to the [heading(i, site["tile"])]"
		for(var/kind in quests_about(site, d))
			var/id = "[kind]-[site["tile"]]-[i]"
			if(given[kind] || known[id])
				continue
			given[kind] = TRUE
			var/list/quest = list("id" = id, "kind" = kind, "target" = null,
				"x" = tile_x(site["tile"]), "y" = tile_y(site["tile"]), "place" = site["name"],
				"home_x" = tile_x(i), "home_y" = tile_y(i), "home" = home["name"])
			describe_quest(quest, site, home, d, way)
			. += list(quest)

/// The kinds of quests there may be about a site d tiles of road away.
/datum/fortress_world/proc/quests_about(list/site, d)
	RETURN_TYPE(/list)
	switch(site["held_by"] ? "held" : site["type"])
		if("lair")
			return site["slain"] ? list() : list("slay")
		if("dark fortress")
			return site["cleared"] ? list() : list("clear", "steal", "rescue")
		if("tower", "cave")
			return site["cleared"] ? list() : list("clear", "steal")
		if("ruin")
			// Nobody lost a circlet in a cave or a tower the party emptied.
			return site["cleared"] ? list() : list("recover")
	if(!is_peaceful_settlement(site))
		return list()
	return d >= ADVENTURE_ESCORT_LEAST ? list("letter", "escort") : list("letter")

/// Fills in what a quest says, wants and pays.
/datum/fortress_world/proc/describe_quest(list/quest, list/site, list/home, d, way)
	var/list/dwellers = list("dark fortress" = "goblins", "tower" = "undead", "cave" = "kobolds")
	var/cave = site["type"] == "cave"
	switch(quest["kind"])
		if("slay")
			quest["target"] = site["beast"]
			quest["text"] = "Slay [lair_beast_text(site)] in [site["name"]], [way]."
			quest["coin"] = 220 + d * 3
			quest["renown"] = 8
		if("clear")
			quest["text"] = "Clear the [dwellers[site["type"]]] out of [site["name"]], [way]."
			quest["coin"] = (cave ? 70 : 150) + d * 2
			quest["renown"] = cave ? 2 : 5
		if("recover")
			quest["target"] = "[pick("silver circlet", "old coronet", "wedding circlet", "bronze circlet")] of the [pick("Marsh", "Holt", "Ironvein", "Goldbeard", "Reeve", "Barrow")] family"
			quest["text"] = "Bring back the [quest["target"]], last seen in the ruins of [site["name"]], [way]."
			quest["coin"] = 60 + d * 2
			quest["renown"] = 2
		if("letter")
			quest["text"] = "Carry a letter to the leader of [site["name"]], [way]."
			quest["coin"] = 10 + d * 2
			quest["renown"] = 1
		if("steal")
			quest["target"] = "[pick("silver", "bronze", "gold")] [pick("ring", "amulet", "figurine")] of the [pick("Ashford", "Copperhand", "Vale", "Stonebrow", "Miller", "Thorne")] family"
			quest["text"] = "Steal the [quest["target"]] back from the [dwellers[site["type"]]] of [site["name"]], [way]."
			quest["coin"] = (cave ? 60 : 110) + d * 2
			quest["renown"] = cave ? 2 : 4
		if("rescue")
			quest["person"] = quest_person(home)
			quest["target"] = quest["person"]["name"]
			quest["text"] = "Free [quest["target"]] from the goblins of [site["name"]], [way], and bring them home alive."
			quest["coin"] = 130 + d * 2
			quest["renown"] = 6
		if("escort")
			quest["person"] = quest_person(site)
			quest["target"] = quest["person"]["name"]
			quest["text"] = "See [quest["target"]] safely to [site["name"]], [way]. Robbers wait along that road."
			quest["coin"] = 50 + d * 4
			quest["renown"] = 3
			quest["stops"] = d >= ADVENTURE_ESCORT_FAR ? 2 : 1
			// Their own people pay for them.
			quest["home_x"] = quest["x"]
			quest["home_y"] = quest["y"]
			quest["home"] = quest["place"]

/// Somebody who belongs in a settlement: list("name", "race", "gender").
/datum/fortress_world/proc/quest_person(list/site)
	RETURN_TYPE(/list)
	var/race = site["held_by"] ? "dwarf" : civ_by_id(site["civ"])["race"]
	var/gender = pick(MALE, FEMALE)
	return list("name" = adventure_name_for(race, gender), "race" = race, "gender" = gender)

/// A tile about halfway along the road the party takes to goal, with nothing on it, or 0. distance is
/// road_distances() from where it is, and taken lists tiles with fortresses.
/datum/fortress_world/proc/road_stop(list/distance, goal, list/taken)
	var/here = goal
	var/halfway = round(distance[goal] / 2)
	while(distance[here] > 1)
		var/x = tile_x(here)
		var/y = tile_y(here)
		var/next = 0
		for(var/dy in -1 to 1)
			for(var/dx in -1 to 1)
				if(!valid(x + dx, y + dy))
					continue
				var/n = tile(x + dx, y + dy)
				if(!isnull(distance[n]) && distance[n] == distance[here] - 1 && (!next || site_on(next) || taken["[next]"]))
					next = n
		if(!next)
			return 0
		here = next
		if(distance[here] <= halfway && !site_on(here) && !taken["[here]"])
			return here
	return 0

/// What people on tile i tell of the lands around.
/datum/fortress_world/proc/rumours_at(i, list/distance)
	RETURN_TYPE(/list)
	. = list()
	if(!is_peaceful_settlement(site_on(i)))
		return
	var/list/told = list()
	for(var/list/entry in sites_by_road(distance))
		var/list/site = entry["site"]
		var/way = "[adventure_days(entry["distance"])] day\s to the [heading(i, site["tile"])]"
		var/type = site["held_by"] ? "held" : site["type"]
		if(told[type])
			continue
		switch(type)
			if("lair")
				if(site["slain"])
					continue
				. += "[lair_beast_text(site)] sleeps in [site["name"]], [way].[site["last_raid"] ? " It came down on [site["last_raid"]] once." : ""]"
			if("tower")
				. += "The dead walk at [site["name"]], [way].[site["lord"] ? " [site["lord"]] raised that tower." : ""]"
			if("dark fortress")
				. += "Goblins hold [site["name"]], [way]."
			if("held")
				. += "The dwarves of [site["holder"]] took [site["name"]], [way]."
			if("ruin")
				. += "[site["name"]] has [site["cleared"] ? "stood empty" : "lain in ruins"] since [site["razed_by"]] came, [way]."
			else
				continue
		told[type] = TRUE
	for(var/list/event in history_near(i, 8, 3))
		. += "In the year [event["year"]]: [event["text"]]"

// ---- what adventurers leave behind ---------------------------------------------------

/// Adds an adventurer's deed to the world's history.
/datum/fortress_world/proc/add_deed(text, i)
	if(length(history) < ADVENTURE_HISTORY_LIMIT)
		add_history(history_years, text, i)

/datum/fortress_world/proc/settle_down(list/person, i)
	retired += list(list("tile" = i, "name" = person["name"], "race" = person["race"], "gender" = person["gender"]))
	if(length(retired) > ADVENTURE_RETIRED_LIMIT)
		retired.Cut(1, 2)

/// The foes of the site on tile i are dead. A cave or a tower stands empty for good;
/// a civilization's fortress fills up again, but nobody pays for it twice.
/datum/fortress_world/proc/site_cleared(i, party_name)
	var/list/site = site_on(i)
	if(!site || site["held_by"] || !(site["type"] in list("dark fortress", "tower", "cave")))
		return FALSE
	site["cleared"] = TRUE
	if(site["type"] != "dark fortress")
		site["former"] = site_type_text(site["type"])
		site["razed"] = history_years
		site["razed_by"] = party_name
		site["type"] = "ruin"
		site["civ"] = null
	enemy_distance = null
	return TRUE

#undef ADVENTURE_TILES_A_DAY
#undef ADVENTURE_QUEST_RANGE
#undef ADVENTURE_ESCORT_LEAST
#undef ADVENTURE_ESCORT_FAR
#undef ADVENTURE_HISTORY_LIMIT
#undef ADVENTURE_RETIRED_LIMIT
#undef ADVENTURE_AMBUSH_CALM
#undef ADVENTURE_AMBUSH_SAVAGE

// Sites a fortress burned down or conquered (fortress/missions.dm), on the map of the world.
//
// A fortress slot writes what it did into relations.json: "sites" = {"Gorehold": "held",
// "Dimhole": "razed"}. The lobby takes it in with the trade, each season and whenever a fortress
// goes to sleep. It may read the same file many times, so it sets the map to what the file says
// and counts nothing.
//
// A burned site is a ruin like those of the world's history. A conquered one keeps its type, has
// no civilization, and carries who holds it: "held_by" (fortress id), "holder" (its name) and
// "held_from" (the id of the civilization that had it). It is nobody's enemy and nobody's
// partner, and adventurers find dwarves in it. A site the file no longer names as held goes back
// to its old owners. The first fortress to take a site has it on the map.

/// Takes in what a fortress did to sites, from its relations.json data. Returns how many changed.
/datum/fortress_world/proc/absorb_fortress_sites(fortress_id, list/relations, fortress_name)
	. = 0
	var/list/changes = islist(relations) && islist(relations["sites"]) ? relations["sites"] : list()
	for(var/list/site in sites)
		var/what = changes[site["name"]]
		if(site["held_by"] == fortress_id)
			if(what == "held")
				site["holder"] = fortress_name
				continue
			site_given_back(site)
			.++
		if(!what || site["held_by"] || site["type"] == "ruin" || site["type"] == "lair")
			continue
		if(what == "razed")
			site_burned(site, fortress_name)
			.++
		else if(what == "held")
			site_conquered(site, fortress_id, fortress_name)
			.++
	if(.)
		enemy_distance = null

/// "dark fortress of The Vile Hordes", whoever holds it now.
/datum/fortress_world/proc/site_was(list/site)
	var/list/civ = civ_by_id(site["held_from"] || site["civ"])
	return "[site_type_text(site["type"])][civ ? " of [civ["name"]]" : ""]"

/datum/fortress_world/proc/site_burned(list/site, fortress_name)
	var/list/civ = site["civ"] ? civ_by_id(site["civ"]) : null
	add_deed("[fortress_name] burned down [site["name"]], [site_was(site)].", site["tile"])
	site["former"] = site_was(site)
	site["razed"] = history_years
	site["razed_by"] = fortress_name
	site["type"] = "ruin"
	site["civ"] = null
	if(civ)
		civ["population"] = round(civ["population"] * 0.94)

/datum/fortress_world/proc/site_conquered(list/site, fortress_id, fortress_name)
	add_deed("[fortress_name] conquered [site["name"]], [site_was(site)].", site["tile"])
	site["held_by"] = fortress_id
	site["holder"] = fortress_name
	site["held_from"] = site["civ"]
	site["civ"] = null

/datum/fortress_world/proc/site_given_back(list/site)
	add_deed("[site["holder"]] lost [site["name"]].", site["tile"])
	site["civ"] = site["held_from"]
	site -= list("held_by", "holder", "held_from")

/// The traders a fortress at (x, y) was founded with, each with the nearest town it still has.
/// A civilization without any town left is dropped.
/datum/fortress_world/proc/traders_left(x, y, list/traders)
	RETURN_TYPE(/list)
	. = list()
	for(var/list/trader in traders)
		var/list/civ = civ_by_name(trader["civ"])
		if(!civ)
			. += list(trader)
			continue
		var/list/nearest
		var/closest = INFINITY
		for(var/list/site in sites)
			if(site["civ"] != civ["id"])
				continue
			var/distance = tile_distance(site["tile"], tile(x, y))
			if(site["name"] == trader["nearest"])
				distance = 0 // the town it always came from
			if(distance < closest)
				closest = distance
				nearest = site
		if(!nearest)
			continue
		if(nearest["name"] != trader["nearest"])
			trader = trader.Copy()
			trader["nearest"] = nearest["name"]
			trader["distance"] = closest
		. += list(trader)

/// A fortress went to sleep: takes in what it did to the world's sites and beasts at once.
/datum/fortress_store/proc/take_in_deeds(datum/fortress_record/record)
	var/datum/fortress_world/current = fortress_world()
	if(!current?.holds(record))
		return
	var/list/relations = read_json("[root][record.id]/save/relations.json")
	if(!islist(relations))
		return
	if(current.absorb_fortress_sites(record.id, relations, record.name) + current.absorb_fortress_slain(relations, record.name))
		current.save()

/// A fortress is gone for good, and what it held with it.
/datum/fortress_store/proc/release_sites(datum/fortress_record/record)
	var/datum/fortress_world/current = fortress_world()
	if(current?.holds(record) && !record.adventure && current.absorb_fortress_sites(record.id, null, record.name))
		current.save()

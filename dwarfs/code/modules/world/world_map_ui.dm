// The World page of the Fortress Menu: the world drawn tile by tile with layers for biome,
// elevation, rainfall, temperature, savagery, evil and civilizations, markers for sites and
// fortresses, a panel for the picked tile and Find Site. The party leader (or a player alone)
// names a fortress there and packs the wagon for the picked tile (embark_prep_ui.dm).
//
// The terrain goes to the window once (page_static_data) as one character per tile and
// layer; the panel for the picked tile is sent with each update.

/// Characters for 0..100 in 36 steps.
#define WORLD_MAP_DIGITS "0123456789abcdefghijklmnopqrstuvwxyz"
#define WORLD_MAP_RAID_RANGE 12

/// What one player picked on the map of the world.
/datum/world_map_view
	var/datum/fortress_world/world_shown
	var/selected_x
	var/selected_y
	/// Tile indexes Find Site last returned.
	var/list/found = list()
	var/list/wants = list()
	/// Whether a good place was looked for, so that the page never opens on nothing.
	var/offered = FALSE
	/// The name offered for a fortress here.
	var/suggestion

/datum/world_map_view/New(datum/fortress_world/world_shown)
	src.world_shown = world_shown
	suggestion = world_shown.site_name()

/datum/world_map_view/Destroy()
	world_shown = null
	return ..()

/datum/fortress_menu
	/// The world whose terrain the window has. Terrain is sent once, as static data.
	var/datum/fortress_world/terrain_sent

/// The World page's view of the world as it is now. A new world starts a new one. Null while it is made.
/datum/fortress_menu/proc/world_map()
	RETURN_TYPE(/datum/world_map_view)
	var/datum/fortress_world/current = fortress_world()
	if(!current)
		fortress_world_ensure()
		map = null
	else if(map?.world_shown != current)
		map = new(current)
	return map

/// The terrain of the world, for a page's static data.
/datum/fortress_menu/proc/terrain()
	terrain_sent = fortress_world()
	return terrain_sent?.map_data()

/// Sends the terrain again when the world is not the one the window has.
/datum/fortress_menu/proc/check_terrain(mob/user)
	if(terrain_sent != fortress_world())
		addtimer(CALLBACK(src, TYPE_PROC_REF(/datum, update_static_data), user), 0, TIMER_UNIQUE)

/// One character per tile for a 0..100 field.
/proc/world_map_encode(list/values)
	var/list/chars = new /list(length(values))
	for(var/i in 1 to length(values))
		var/n = clamp(round(values[i] * 35 / 100), 0, 35) + 1
		chars[i] = copytext(WORLD_MAP_DIGITS, n, n + 1)
	return jointext(chars, "")

/// Everything a window needs to draw this world, once.
/datum/fortress_world/proc/map_data()
	var/datum/fortress_world/w = src
	var/count = w.width * w.height
	var/list/biome_letters = list("ocean" = "o", "mountain" = "m", "glacier" = "g", "tundra" = "t", "desert" = "d",
		"marsh" = "w", "forest" = "f", "grassland" = "p", "hills" = "h")
	var/list/biomes = new /list(count)
	var/list/water = new /list(count)
	for(var/i in 1 to count)
		biomes[i] = biome_letters[w.biome[i]] || "p"
		water[i] = w.lake[i] ? "L" : "[w.river[i]]"
	var/list/civ_data = list()
	for(var/list/civ in w.civs)
		civ_data += list(list("id" = civ["id"], "name" = civ["name"], "race" = civ["race"], "at_war" = civ["at_war"] ? TRUE : FALSE))
	var/list/site_data = list()
	for(var/list/site in w.sites)
		var/i = site["tile"]
		site_data += list(list("x" = (i - 1) % w.width + 1, "y" = round((i - 1) / w.width) + 1,
			"type" = site["type"], "name" = site["name"], "civ" = site["civ"], "slain" = site["slain"] ? TRUE : FALSE, "held" = site["held_by"] ? TRUE : FALSE))
	var/list/volcano_data = list()
	for(var/i in w.volcanoes)
		volcano_data += list(list("x" = (i - 1) % w.width + 1, "y" = round((i - 1) / w.width) + 1))
	var/list/history_data = list()
	for(var/list/event in w.history)
		var/i = event["tile"]
		history_data += list(list("year" = event["year"], "text" = event["text"],
			"x" = i ? (i - 1) % w.width + 1 : null, "y" = i ? round((i - 1) / w.width) + 1 : null))
	return list(
		"name" = w.name,
		"width" = w.width,
		"height" = w.height,
		"biome" = jointext(biomes, ""),
		"water" = jointext(water, ""),
		"elevation" = world_map_encode(w.elevation),
		"rainfall" = world_map_encode(w.rainfall),
		"temperature" = world_map_encode(w.temperature),
		"savagery" = world_map_encode(w.savagery),
		"evil" = world_map_encode(w.evil),
		"civs" = civ_data,
		"sites" = site_data,
		"volcanoes" = volcano_data,
		"years" = w.history_years,
		"history" = history_data)

/// The fortresses on this world's map. occupied: the store's occupied() for it.
/proc/world_map_fortresses(list/occupied)
	. = list()
	for(var/key in occupied)
		var/datum/fortress_record/record = occupied[key]
		. += list(list("x" = record.tile[1], "y" = record.tile[2], "name" = record.name, "owner" = shown_account(record.owner), "state" = record.state_text()))

/datum/fortress_menu_page/world
	id = "world"

/datum/fortress_menu_page/world/page_static_data(datum/fortress_menu/window, mob/user)
	return list("map" = window.terrain())

/// Picks a good place to begin with, once. Looking through a large world takes a moment, so
/// whoever picks a place of their own meanwhile keeps it.
/datum/world_map_view/proc/offer_site()
	set waitfor = FALSE
	if(offered)
		return
	offered = TRUE
	var/i = world_shown.easy_site(GLOB.fortress_store.occupied(world_shown))
	if(!i || selected_x || QDELETED(src))
		return
	pick_index(i)

/// Picks the tile with this index.
/datum/world_map_view/proc/pick_index(i)
	selected_x = (i - 1) % world_shown.width + 1
	selected_y = round((i - 1) / world_shown.width) + 1

/datum/fortress_menu_page/world/page_data(datum/fortress_menu/window, mob/dead/new_player/user)
	window.check_terrain(user)
	var/datum/world_map_view/map = window.world_map()
	if(!map)
		return list("making" = TRUE)
	if(!map.selected_x)
		map.offer_site()
	var/datum/fortress_world/w = map.world_shown
	var/list/occupied = GLOB.fortress_store.occupied(w)
	var/list/found = list()
	for(var/i in map.found)
		var/x = (i - 1) % w.width + 1
		var/y = round((i - 1) / w.width) + 1
		found += list(list("x" = x, "y" = y, "text" = w.describe(x, y)))
	return list(
		"making" = FALSE,
		"fortresses" = world_map_fortresses(occupied),
		"found" = found,
		"wants" = map.wants,
		"suggestion" = map.suggestion,
		"refusal" = user.embark_refusal(),
		"allow_private" = GLOB.fortress_store.allow_private,
		"selected" = map.selected_x ? map.tile_panel(map.selected_x, map.selected_y, occupied) : null,
	)

/// Picks the tile params names. Returns FALSE when it is off the map.
/datum/world_map_view/proc/pick_tile(list/params)
	var/x = text2num("[params["x"]]")
	var/y = text2num("[params["y"]]")
	if(!isnum(x) || !isnum(y) || !world_shown.valid(round(x), round(y)))
		return FALSE
	selected_x = round(x)
	selected_y = round(y)
	return TRUE

/datum/fortress_menu_page/world/page_act(datum/fortress_menu/window, mob/dead/new_player/user, action, list/params)
	var/datum/world_map_view/map = window.world_map()
	if(!map)
		return window.fortress_act(user, action, params)
	var/datum/fortress_world/w = map.world_shown
	switch(action)
		if("select")
			return map.pick_tile(params)
		if("find")
			var/list/asked = params["wants"]
			map.wants = list()
			if(islist(asked))
				for(var/want in asked)
					if(want in list("river", "wooded", "mountain", "calm", "warm", "far_from_enemies"))
						map.wants |= want
			map.found = w.find_sites(map.wants, GLOB.fortress_store.occupied(w))
			if(!length(map.found))
				window.tell(user, "No free site in [w.name] has all of that. Ask for less.", FALSE)
				return TRUE
			map.pick_index(map.found[1])
			return TRUE
		if("pack")
			if(!map.selected_x)
				return FALSE
			var/refusal = user.embark_refusal() || w.embark_refusal(map.selected_x, map.selected_y, GLOB.fortress_store.occupied(w))
			if(refusal)
				return window.report(user, refusal)
			var/name = fortress_clean_name("[params["name"]]")
			if(!name)
				return window.report(user, FORTRESS_NAME_RULE)
			var/public = params["public"] || !GLOB.fortress_store.allow_private ? TRUE : FALSE
			window.prep = new(w, map.selected_x, map.selected_y, name, public)
			return window.show_page(user, "embark")
	return window.fortress_act(user, action, params)

/// What the site panel shows for one tile.
/datum/world_map_view/proc/tile_panel(x, y, list/occupied)
	var/datum/fortress_world/w = world_shown
	var/i = w.tile(x, y)
	var/list/panel = list(
		"x" = x, "y" = y,
		"biome" = w.biome[i],
		"description" = w.describe(x, y),
		"elevation" = w.elevation[i], "rainfall" = w.rainfall[i], "temperature" = w.temperature[i],
		"drainage" = w.drainage[i], "trees" = w.trees[i], "savagery" = w.savagery[i], "evil" = w.evil[i],
		"river" = list("none", "brook", "river", "major river")[w.river[i] + 1],
		"refusal" = w.embark_refusal(x, y, occupied))
	if(w.site_at["[i]"])
		var/list/site = w.sites[w.site_at["[i]"]]
		var/list/civ = site["civ"] ? w.civ_by_id(site["civ"]) : null
		if(site["type"] == "lair")
			panel["site"] = "[site["name"]], lair of [lair_beast_text(site)][site["slain"] ? " (slain[site["slain_by"] ? " by [site["slain_by"]]" : ""])" : ""]"
		else if(site["held_by"])
			panel["site"] = "[site["name"]], once [w.site_was(site)], held by [site["holder"]]"
		else if(site["type"] == "ruin")
			panel["site"] = "[site["name"]], once [site["former"]], [site["cleared"] ? "emptied" : "razed"] by [site["razed_by"]] in year [site["razed"]]"
		else
			panel["site"] = "[site["name"]], [site["type"]][civ ? " of [civ["name"]]" : ""]"
	panel["evil_land"] = w.evil_lines(i)
	var/list/told = list()
	for(var/list/event in w.history_near(i))
		told += "Year [event["year"]]: [event["text"]]"
	panel["told"] = told
	var/datum/fortress_record/record = occupied["[i]"]
	if(record)
		panel["fortress"] = "[record.name] ([shown_account(record.owner)], [record.state_text()])"
	// Neighbours within raid range, nearest first.
	var/list/near = list()
	for(var/list/site in w.sites)
		var/s = site["tile"]
		var/d = max(abs((s - 1) % w.width + 1 - x), abs(round((s - 1) / w.width) + 1 - y))
		if(s == i || d > WORLD_MAP_RAID_RANGE)
			continue
		var/list/civ = site["civ"] ? w.civ_by_id(site["civ"]) : null
		near += list(list("name" = site["name"], "type" = site["type"] == "lair" ? "lair of [lair_beast_text(site)]" : site["type"], "distance" = d,
			"civ" = civ ? civ["name"] : site["holder"], "hostile" = w.is_enemy_site(site) ? TRUE : FALSE))
	sortTim(near, GLOBAL_PROC_REF(cmp_world_map_distance))
	panel["enemy"] = null
	for(var/list/neighbour in near) // before the list is cut short
		if(neighbour["hostile"])
			panel["enemy"] = neighbour
			break
	if(length(near) > 8)
		near.Cut(9)
	panel["neighbours"] = near
	var/list/home = w.home_for(x, y)
	panel["home"] = home ? home["name"] : null
	return panel

/proc/cmp_world_map_distance(list/a, list/b)
	return a["distance"] - b["distance"]

#undef WORLD_MAP_DIGITS
#undef WORLD_MAP_RAID_RANGE

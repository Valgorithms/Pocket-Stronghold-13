// The World Map window (tgui "_WorldMap") in the Fortress Mode lobby: the world drawn
// tile by tile with layers for biome, elevation, rainfall, temperature, savagery, evil
// and civilizations, markers for sites and fortresses, a site panel for the picked tile
// and Find Site. The party leader (or a player alone) can embark on the picked tile.
//
// The terrain goes to the window once (ui_static_data) as one character per tile and
// layer; the panel for the picked tile is sent with each update.

/// Characters for 0..100 in 36 steps.
#define WORLD_MAP_DIGITS "0123456789abcdefghijklmnopqrstuvwxyz"
#define WORLD_MAP_RAID_RANGE 12

/mob/dead/new_player/proc/fortress_world_map()
	var/datum/fortress_world/fortress_world = fortress_world()
	if(!fortress_world)
		fortress_world_ensure()
		to_chat(src, span_warning("The world is still being made. Try again in a moment."))
		return
	var/datum/world_map_view/view = new(src, fortress_world)
	view.ui_interact(src)

/datum/world_map_view
	var/mob/dead/new_player/viewer
	var/datum/fortress_world/world_shown
	var/selected_x
	var/selected_y
	/// Tile indexes Find Site last returned.
	var/list/found = list()
	var/list/wants = list()

/datum/world_map_view/New(mob/dead/new_player/viewer, datum/fortress_world/world_shown)
	src.viewer = viewer
	src.world_shown = world_shown

/datum/world_map_view/ui_state(mob/user)
	return GLOB.always_state

/datum/world_map_view/ui_status(mob/user, datum/ui_state/state)
	return user == viewer && isnewplayer(user) ? UI_INTERACTIVE : UI_CLOSE

/datum/world_map_view/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(user, src, "_WorldMap", "World of [world_shown.name]")
		ui.open()

/datum/world_map_view/ui_close(mob/user)
	qdel(src)

/datum/world_map_view/Destroy()
	viewer = null
	world_shown = null
	return ..()

/// One character per tile for a 0..100 field.
/proc/world_map_encode(list/values)
	var/list/chars = new /list(length(values))
	for(var/i in 1 to length(values))
		var/n = clamp(round(values[i] * 35 / 100), 0, 35) + 1
		chars[i] = copytext(WORLD_MAP_DIGITS, n, n + 1)
	return jointext(chars, "")

/datum/world_map_view/ui_static_data(mob/user)
	return world_shown.map_data()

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
			"type" = site["type"], "name" = site["name"], "civ" = site["civ"], "slain" = site["slain"] ? TRUE : FALSE))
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

/datum/world_map_view/ui_data(mob/user)
	var/datum/fortress_world/w = world_shown
	var/list/data = list()
	var/list/fortresses = list()
	var/list/occupied = GLOB.fortress_store.occupied(w)
	for(var/key in occupied)
		var/datum/fortress_record/record = occupied[key]
		fortresses += list(list("x" = record.tile[1], "y" = record.tile[2], "name" = record.name, "owner" = record.owner, "state" = record.state_text()))
	data["fortresses"] = fortresses
	var/list/found_data = list()
	for(var/i in found)
		found_data += list(list("x" = (i - 1) % w.width + 1, "y" = round((i - 1) / w.width) + 1))
	data["found"] = found_data
	data["wants"] = wants
	var/datum/fortress_party/party = fortress_party_of(user.ckey)
	data["can_embark"] = !party || party.leader == user.ckey
	data["stale"] = w != fortress_world()
	data["selected"] = selected_x ? tile_panel(selected_x, selected_y, occupied) : null
	return data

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
		else if(site["type"] == "ruin")
			panel["site"] = "[site["name"]], once [site["former"]], [site["cleared"] ? "emptied" : "razed"] by [site["razed_by"]] in year [site["razed"]]"
		else
			panel["site"] = "[site["name"]], [site["type"]][civ ? " of [civ["name"]]" : ""]"
	var/list/told = list()
	for(var/list/event in w.history_near(i))
		told += "Year [event["year"]]: [event["text"]]"
	panel["told"] = told
	var/datum/fortress_record/record = occupied["[i]"]
	if(record)
		panel["fortress"] = "[record.name] ([record.owner], [record.state_text()])"
	// Neighbours within raid range, nearest first.
	var/list/near = list()
	for(var/list/site in w.sites)
		var/s = site["tile"]
		var/d = max(abs((s - 1) % w.width + 1 - x), abs(round((s - 1) / w.width) + 1 - y))
		if(s == i || d > WORLD_MAP_RAID_RANGE)
			continue
		var/list/civ = site["civ"] ? w.civ_by_id(site["civ"]) : null
		near += list(list("name" = site["name"], "type" = site["type"] == "lair" ? "lair of [lair_beast_text(site)]" : site["type"], "distance" = d,
			"civ" = civ ? civ["name"] : null, "hostile" = w.is_enemy_site(site) ? TRUE : FALSE))
	sortTim(near, GLOBAL_PROC_REF(cmp_world_map_distance))
	if(length(near) > 8)
		near.Cut(9)
	panel["neighbours"] = near
	var/list/home = w.civ_of_race("dwarf")
	panel["home"] = home ? home["name"] : null
	return panel

/proc/cmp_world_map_distance(list/a, list/b)
	return a["distance"] - b["distance"]

/datum/world_map_view/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	var/datum/fortress_world/w = world_shown
	switch(action)
		if("select")
			var/x = text2num("[params["x"]]")
			var/y = text2num("[params["y"]]")
			if(!isnum(x) || !isnum(y) || !w.valid(round(x), round(y)))
				return FALSE
			selected_x = round(x)
			selected_y = round(y)
			return TRUE
		if("find")
			var/list/asked = params["wants"]
			wants = list()
			if(islist(asked))
				for(var/want in asked)
					if(want in list("river", "wooded", "mountain", "calm", "warm", "far_from_enemies"))
						wants |= want
			found = w.find_sites(wants, GLOB.fortress_store.occupied(w))
			if(length(found))
				var/first = found[1]
				selected_x = (first - 1) % w.width + 1
				selected_y = round((first - 1) / w.width) + 1
			return TRUE
		if("embark")
			if(!selected_x || w != fortress_world())
				return FALSE
			INVOKE_ASYNC(viewer, TYPE_PROC_REF(/mob/dead/new_player, fortress_embark_at), selected_x, selected_y)
			return TRUE
	return FALSE

#undef WORLD_MAP_DIGITS
#undef WORLD_MAP_RAID_RANGE

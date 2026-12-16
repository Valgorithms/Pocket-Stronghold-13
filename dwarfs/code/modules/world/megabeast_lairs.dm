// Megabeast lairs on the world map (Fortress Mode). World generation gives a few
// named megabeasts a lair each, in the wildest places: dragons and bronze colossi in
// the mountains, hydras in marshes, rocs on open high ground. A lair is a hostile
// site, so fortresses in range get it in their "neighbours" list with the beast's
// name and kind (megabeasts.dm sends the attack). A slot that kills the beast says
// so in relations.json ("slain"), and the lobby marks the lair slain for everyone.

/// The kinds of megabeast a lair can hold.
/proc/megabeast_kinds()
	return list("dragon", "hydra", "roc", "bronze colossus")

/datum/fortress_world/proc/place_megabeasts()
	var/wanted = max(2, round(width / 20))
	var/placed = 0
	for(var/n in 1 to wanted)
		var/best = 0
		for(var/try_n in 1 to 60)
			var/i = rand(1, width * height)
			if(biome[i] == "ocean" || lake[i] || site_at["[i]"] || nearest_site_distance(i) < 3)
				continue
			if(!best || savagery[i] > savagery[best])
				best = i
		if(!best)
			continue
		var/kind = lair_kind(best)
		add_site(best, "lair", null)
		var/list/site = sites[length(sites)]
		site["name"] = lair_name(kind)
		site["beast"] = beast_name()
		site["kind"] = kind
		site["slain"] = FALSE
		placed++
	return placed

/// What lives in a lair on this tile.
/datum/fortress_world/proc/lair_kind(i)
	switch(biome[i])
		if("mountain")
			return prob(70) ? "dragon" : "bronze colossus"
		if("marsh", "forest")
			return "hydra"
		if("hills", "tundra", "glacier", "desert")
			return "roc"
	return pick(megabeast_kinds())

/datum/fortress_world/proc/lair_name(kind)
	var/list/places = list("dragon" = "Cave", "hydra" = "Mire", "roc" = "Eyrie", "bronze colossus" = "Ruin")
	var/list/words = list("Ash", "Bone", "Ember", "Silent", "Broken", "Red", "Hollow", "Sorrow", "Iron", "Black")
	return "The [pick(words)] [places[kind] || "Lair"]"

/datum/fortress_world/proc/beast_name()
	return capitalize(syllables(list("ur", "thog", "mal", "khor", "zin", "ash", "dral", "ves", "gor", "nul", "ak", "oth", "esh", "orm", "ith", "ax"), 2 + prob(40)))

/// The lair of a beast, by the beast's name, or null.
/datum/fortress_world/proc/lair_of(beast)
	for(var/list/site in sites)
		if(site["type"] == "lair" && site["beast"] == beast)
			return site
	return null

/// Marks the lairs of beasts a fortress killed, from its relations.json data.
/// Returns how many lairs fell quiet.
/datum/fortress_world/proc/absorb_fortress_slain(list/relations, fortress_name)
	. = 0
	var/list/slain = islist(relations) ? relations["slain"] : null
	if(!islist(slain))
		return
	for(var/beast in slain)
		var/list/site = istext(beast) ? lair_of(beast) : null
		if(!site || site["slain"])
			continue
		site["slain"] = TRUE
		site["slain_by"] = fortress_name
		.++

/// "Urthog the dragon", for a lair site.
/proc/lair_beast_text(list/site)
	return "[site["beast"]] the [site["kind"]]"

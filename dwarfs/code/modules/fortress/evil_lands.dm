// Evil land, after Dwarf Fortress.
//
// The world map says how evil each tile is (world_terrain.dm), and the site a fortress or a place in
// Adventure Mode stands on has that number as embark_site().evil. From EVIL_LAND up the land is evil:
// - its own foul rain falls there, whatever the season (this file and weather.dm);
// - banks of its own fog drift over the surface (evil_fog.dm);
// - bodies left lying in the open get up again (risen_dead.dm), and dead beasts roam;
// - the grass is grey, some trees are bare and the light is dull (calendar.dm, tree.dm, daylight.dm).
// How often and how badly follows from the number: evil_strength().
//
// Every region of evil land has one kind of rain and one of fog, for good. The world tells a site which
// (tile_site()). A site from before it did goes by its seed.
//
// What the dwarf AI does about all of it is in dwarf_ai/dwarf_evil.dm.

/// How strong evil land is at the least, of 1.
#define EVIL_LEAST 0.35
/// How likely foul rain comes after a dry spell in the mildest evil land, in percent, and what the worst adds.
#define FOUL_CHANCE 30
#define FOUL_CHANCE_MORE 35
/// How long the dirt of foul rain stays on somebody who doesn't wash.
#define FILTH_TIME (12 MINUTES)
/// What a round of it takes from the flames on somebody who burns.
#define FOUL_DOUSE 4
/// The most a stinging rain burns the skin of somebody.
#define BLISTERS_MOST 35

/datum/embark_site
	/// The kinds of rain and fog of evil land: the id of a /datum/foul_rain and of a /datum/evil_fog.
	var/evil_rain
	var/evil_fog

/// How evil the land is, from 0 where it is not to 1.
/datum/embark_site/proc/evil_strength()
	return evil_land_strength(evil)

/proc/evil_land_strength(evil)
	if(!isnum(evil) || evil < EVIL_LAND)
		return 0
	return EVIL_LEAST + (1 - EVIL_LEAST) * (min(evil, 100) - EVIL_LAND) / (100 - EVIL_LAND)

/// The rain of the land here, or null where it is not evil.
/datum/embark_site/proc/foul_rain()
	RETURN_TYPE(/datum/foul_rain)
	if(!evil_strength())
		return null
	var/list/kinds = foul_rains()
	return kinds[evil_rain] || kinds[kinds[(seed || 1) % length(kinds) + 1]]

/// The fog of the land here, or null where it is not evil.
/datum/embark_site/proc/fog_kind()
	RETURN_TYPE(/datum/evil_fog)
	if(!evil_strength())
		return null
	var/list/kinds = evil_fogs()
	return kinds[evil_fog] || kinds[kinds[round((seed || 1) / 7) % length(kinds) + 1]]

/// Reads evil_rain and evil_fog. Returns null, or what is wrong.
/datum/embark_site/proc/load_evil(list/data)
	if(!isnull(data["evil_rain"]))
		if(!istext(data["evil_rain"]) || !foul_rains()[data["evil_rain"]])
			return "evil_rain must be a kind of foul rain"
		evil_rain = data["evil_rain"]
	if(!isnull(data["evil_fog"]))
		if(!istext(data["evil_fog"]) || !evil_fogs()[data["evil_fog"]])
			return "evil_fog must be a kind of fog"
		evil_fog = data["evil_fog"]
	return null

// ---- what the world map knows -------------------------------------------------------------------

/datum/fortress_world
	/// Tile number to the lowest tile number of the evil region it is in. Filled on first use, not saved.
	var/tmp/list/evil_regions

/// The number of the evil region tile i is in, or 0. Evil tiles that touch are one region.
/datum/fortress_world/proc/evil_region(i)
	if(evil[i] < EVIL_LAND)
		return 0
	if(!evil_regions)
		evil_regions = list()
	if(evil_regions["[i]"])
		return evil_regions["[i]"]
	var/list/tiles = list(i)
	var/list/seen = list("[i]" = TRUE)
	var/lowest = i
	for(var/n = 1, n <= length(tiles), n++)
		var/here = tiles[n]
		lowest = min(lowest, here)
		var/x = (here - 1) % width + 1
		var/y = round((here - 1) / width) + 1
		for(var/dy in -1 to 1)
			for(var/dx in -1 to 1)
				if(!valid(x + dx, y + dy))
					continue
				var/next = tile(x + dx, y + dy)
				if(seen["[next]"] || evil[next] < EVIL_LAND)
					continue
				seen["[next]"] = TRUE
				tiles += next
	for(var/key in seen)
		evil_regions[key] = lowest
	return lowest

/// The rain and the fog of tile i, as fortress.json has them. An empty list where the land is not evil.
/datum/fortress_world/proc/evil_site(i)
	var/region = evil_region(i)
	if(!region)
		return list()
	var/roll = text2num(copytext(md5("[seed]-evil-[region]"), 1, 5), 16)
	var/list/rains = foul_rains()
	var/list/fogs = evil_fogs()
	return list("evil_rain" = rains[roll % length(rains) + 1], "evil_fog" = fogs[round(roll / 16) % length(fogs) + 1])

/// What tile i is like where the land is evil: lines for the map, or an empty list.
/datum/fortress_world/proc/evil_lines(i)
	. = list()
	var/list/site = evil_site(i)
	if(!length(site))
		return
	var/datum/foul_rain/rain = foul_rains()[site["evil_rain"]]
	var/datum/evil_fog/fog = evil_fogs()[site["evil_fog"]]
	. += rain.on_the_map
	. += fog.on_the_map
	. += "Bodies left lying outside get up again and attack the living. Dead beasts roam."

// ---- the rain -------------------------------------------------------------------------------------

/// Every kind of foul rain: id -> /datum/foul_rain.
/proc/foul_rains()
	var/static/list/kinds
	if(!kinds)
		kinds = list()
		for(var/path in subtypesof(/datum/foul_rain))
			var/datum/foul_rain/kind = new path
			kinds[kind.id] = kind
	return kinds

/datum/foul_rain
	var/id
	/// What it is called: "It starts to rain [name]."
	var/name
	/// The colour of the drops.
	var/colour
	/// What it leaves on people, and its colour there.
	var/filth
	var/filth_colour
	/// What the world map says of it.
	var/on_the_map
	/// What somebody out in it thinks, and how much that weighs.
	var/thought
	var/thought_weight = -3

/// One round of it on somebody out in it. strength: how evil the land is, from 0 to 1.
/datum/foul_rain/proc/falls_upon(mob/living/carbon/human/H, strength)
	H.AddComponent(/datum/component/filth, id)
	SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "weather", /datum/mood_event/foul_rain, null, null, id)

/datum/foul_rain/blood
	id = "blood"
	name = "blood"
	colour = "#b0605c"
	filth = "blood"
	filth_colour = "#6e2a2a"
	on_the_map = "It rains blood, which clings to whoever is out in it and upsets them."
	thought = "It rained blood on me."
	thought_weight = -5

/datum/foul_rain/slime
	id = "slime"
	name = "slime"
	colour = "#9fb374"
	filth = "slime"
	filth_colour = "#5f7340"
	on_the_map = "It rains slime, which makes whoever is out in it sick."
	thought = "It rained slime on me."

/datum/foul_rain/slime/falls_upon(mob/living/carbon/human/H, strength)
	..()
	if(prob(10 + 20 * strength) && !H.has_syndrome(/datum/syndrome/slime_sickness))
		H.apply_syndrome(/datum/syndrome/slime_sickness, SYNDROME_ROUTE_CONTACT)

/datum/foul_rain/stinging
	id = "stinging"
	name = "bile"
	colour = "#c9bd7c"
	filth = "bile"
	filth_colour = "#847634"
	on_the_map = "It rains bile, which raises blisters on whoever is out in it."
	thought = "It rained bile on me. My skin burns."

/datum/foul_rain/stinging/falls_upon(mob/living/carbon/human/H, strength)
	..()
	var/room = BLISTERS_MOST - H.getFireLoss()
	if(room <= 0)
		return
	if(!H.getFireLoss())
		to_chat(H, span_warning("Your skin stings and blisters where the bile falls on it."))
	H.take_overall_damage(0, min(1 + 2 * strength, room))

/datum/mood_event/foul_rain
	mood_change = -3
	timeout = 5 MINUTES

/datum/mood_event/foul_rain/add_effects(id)
	var/datum/foul_rain/rain = foul_rains()[id]
	if(!rain)
		return
	description = span_warning("[rain.thought]\n")
	mood_change = rain.thought_weight

/// How likely foul rain comes after a dry spell here, in percent.
/datum/fortress_state/proc/foul_chance()
	var/strength = embark_site().evil_strength()
	return strength ? FOUL_CHANCE + FOUL_CHANCE_MORE * strength : 0

/// One round of foul rain on whoever is out in it. It puts out fires too, but waters and washes nothing.
/datum/fortress_state/proc/foul_rain_down()
	var/datum/embark_site/site = embark_site()
	var/datum/foul_rain/rain = site.foul_rain()
	if(!rain)
		return
	var/strength = site.evil_strength()
	for(var/mob/living/carbon/human/H in GLOB.alive_mob_list)
		if(QDELETED(H) || !isturf(H.loc) || evil_weather_spares(H) || !falls_on(H))
			continue
		if(H.on_fire)
			H.adjust_fire_stacks(-FOUL_DOUSE)
		rain.falls_upon(H, strength)
		CHECK_TICK

/// TRUE for whom the weather of evil land lets alone: the dead, and a dwarf that sleeps until its player is back.
/proc/evil_weather_spares(mob/living/L)
	return L.stat == DEAD || ("undead" in L.faction) || (L.status_flags & GODMODE) || HAS_TRAIT_FROM(L, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)

/// TRUE when this tree has no leaves because the land is evil: more of them the worse it is, and always the same ones.
/proc/blighted_tree(obj/structure/plant/tree/tree)
	var/strength = embark_site().evil_strength()
	return strength && (tree.x * 37 + tree.y * 59 + tree.x * tree.y * 7) % 100 < strength * 60

// ---- the sickness slime brings ------------------------------------------------------------------

/datum/syndrome/slime_sickness
	name = "Slime sickness"
	identifier = "SLIME"
	transmission_routes = SYNDROME_ROUTE_CONTACT
	stages = list(/datum/syndrome_stage/slime_sickness)

/datum/syndrome_stage/slime_sickness
	effect_type = /datum/syndrome_effect/slime_sickness
	delay = 20 SECONDS
	duration = 3 MINUTES

/datum/syndrome_effect/slime_sickness/on_start(mob/living/target, datum/active_syndrome/active)
	to_chat(target, span_warning("The slime makes your stomach turn."))
	SEND_SIGNAL(target, COMSIG_ADD_MOOD_EVENT, "slime_sickness", /datum/mood_event/slime_sickness)

/datum/syndrome_effect/slime_sickness/on_tick(mob/living/target, datum/active_syndrome/active, delta_time)
	target.adjustStaminaLoss(2 * delta_time)
	var/mob/living/carbon/C = target
	if(istype(C) && C.stat == CONSCIOUS && DT_PROB(1.5, delta_time))
		C.vomit(10, FALSE, FALSE)

/datum/syndrome_effect/slime_sickness/on_end(mob/living/target, datum/active_syndrome/active)
	to_chat(target, span_notice("Your stomach settles."))
	SEND_SIGNAL(target, COMSIG_CLEAR_MOOD_EVENT, "slime_sickness")

/datum/mood_event/slime_sickness
	description = span_warning("The slime made me sick.\n")
	mood_change = -3

// ---- the dirt it leaves on people ----------------------------------------------------------------

/// What foul rain leaves on somebody: it shows, it bothers them, and it goes with washing or clean rain, or
/// wears off in FILTH_TIME.
/datum/component/filth
	dupe_mode = COMPONENT_DUPE_UNIQUE_PASSARGS
	var/id
	var/gone_at = 0
	var/mutable_appearance/stains

/datum/component/filth/Initialize(new_id)
	if(!ishuman(parent) || !foul_rains()[new_id])
		return COMPONENT_INCOMPATIBLE
	id = new_id
	soil()
	START_PROCESSING(SSprocessing, src)

/datum/component/filth/InheritComponent(datum/component/C, i_am_original, new_id)
	if(new_id != id && foul_rains()[new_id])
		id = new_id
		clear_stains()
	soil()

/datum/component/filth/proc/soil()
	var/mob/living/carbon/human/H = parent
	var/datum/foul_rain/rain = foul_rains()[id]
	gone_at = world.time + FILTH_TIME
	SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "filth", /datum/mood_event/filth, null, null, id)
	if(stains)
		return
	stains = mutable_appearance('dwarfs/icons/effects/evil.dmi', "stains", -FILTH_LAYER)
	stains.color = rain.filth_colour
	H.overlays_standing[FILTH_LAYER] = stains
	H.apply_overlay(FILTH_LAYER)

/datum/component/filth/proc/clear_stains()
	var/mob/living/carbon/human/H = parent
	stains = null
	H.remove_overlay(FILTH_LAYER)

/datum/component/filth/RegisterWithParent()
	RegisterSignal(parent, COMSIG_COMPONENT_CLEAN_ACT, PROC_REF(on_clean))
	RegisterSignal(parent, COMSIG_PARENT_EXAMINE, PROC_REF(on_examine))

/datum/component/filth/UnregisterFromParent()
	UnregisterSignal(parent, list(COMSIG_COMPONENT_CLEAN_ACT, COMSIG_PARENT_EXAMINE))

/datum/component/filth/Destroy(force, silent)
	STOP_PROCESSING(SSprocessing, src)
	if(parent)
		SEND_SIGNAL(parent, COMSIG_CLEAR_MOOD_EVENT, "filth")
		if(!QDELETED(parent))
			clear_stains()
	return ..()

/datum/component/filth/process(delta_time)
	if(world.time >= gone_at)
		qdel(src)

/datum/component/filth/proc/on_clean(datum/source, clean_types)
	SIGNAL_HANDLER
	if(!(clean_types & CLEAN_TYPE_BLOOD))
		return
	var/datum/foul_rain/rain = foul_rains()[id]
	to_chat(parent, span_notice("The [rain.filth] washes off you."))
	qdel(src)
	return COMPONENT_CLEANED

/datum/component/filth/proc/on_examine(mob/living/carbon/human/source, mob/user, list/examine_list)
	SIGNAL_HANDLER
	var/datum/foul_rain/rain = foul_rains()[id]
	examine_list += span_warning("[source.p_they(TRUE)] [source.p_are()] covered in [rain.filth]. Water would wash it off.")

/datum/mood_event/filth
	mood_change = -2

/datum/mood_event/filth/add_effects(id)
	var/datum/foul_rain/rain = foul_rains()[id]
	description = span_warning("I am covered in [rain?.filth || "filth"].\n")

/// Washes off what foul rain left. Water does it, thrown, poured or walked into (/datum/reagent/water/expose_mob()).
/mob/living/proc/wash_off_filth()
	if(GetComponent(/datum/component/filth))
		wash(CLEAN_TYPE_BLOOD)

#undef EVIL_LEAST
#undef FOUL_CHANCE
#undef FOUL_CHANCE_MORE
#undef FILTH_TIME
#undef FOUL_DOUSE
#undef BLISTERS_MOST

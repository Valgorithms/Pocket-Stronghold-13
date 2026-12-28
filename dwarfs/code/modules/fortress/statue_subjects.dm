// What statues show (crafts/statues.dm), after Dwarf Fortress: the people, beasts, battles,
// artifacts and dead of the fortress itself, and the gods of its home.
//
// A subject is a list: "kind", "title" (it names the statue), "text" (what a look at the statue
// tells), "figure" (its picture in statues.dmi) and "who", the dwarf shown, where there is one.
// A sculptor somebody plays picks it. One the AI runs takes something that has no statue yet.

/// The latest battles and artifacts there is a statue of.
#define STATUE_BATTLES 6
#define STATUE_ARTIFACTS 6
/// The gods the home civilization prays to.
#define HOME_GODS 4

/datum/fortress_state
	/// Forgotten beasts and megabeasts killed here: name = list("kind", "by").
	var/list/notable_kills = list()

/// Keeps who killed a beast that is worth a statue.
/datum/fortress_state/proc/note_kill(beast, kind, killer)
	if(!istext(beast) || notable_kills[beast])
		return FALSE
	notable_kills[beast] = list("kind" = kind, "by" = killer || "the fortress")
	return TRUE

/// The gods of the home civilization as list("name", "of", "figure"). The same home always has the same ones.
/datum/fortress_state/proc/home_gods()
	var/static/list/first = list("Ar", "Bel", "Dum", "Eshk", "Gor", "Ist", "Kad", "Lem", "Mor", "Nil", "Osk", "Rith", "Sib", "Tol", "Uzh")
	var/static/list/second = list("ath", "omil", "ukar", "en", "arim", "oth", "ela", "undin")
	var/static/list/realms = list("stone and deep places", "metal", "rivers and rain", "beer and feasts", "war and courage", "births and families", "the dead", "trade", "the harvest", "oaths")
	var/hash = md5("gods of [home?["name"] || caravan_civ_name()]")
	var/names = hex2num(copytext(hash, 1, 5))
	var/ends = hex2num(copytext(hash, 5, 9))
	var/fields = hex2num(copytext(hash, 9, 13))
	. = list()
	for(var/n in 0 to HOME_GODS - 1)
		var/realm = realms[(fields + n * 3) % length(realms) + 1]
		var/title = ((names + n) % 2) ? "god" : "goddess"
		. += list(list(
			"name" = "[first[(names + n * 4) % length(first) + 1]][second[(ends + n * 3) % length(second) + 1]]",
			"of" = "[title] of [realm]",
			"figure" = (realm in list("metal", "war and courage", "stone and deep places")) ? "god_2" : "god_1",
		))

/// The picture of a beast of kind, or null for one that no sculptor can make sense of.
/proc/statue_beast_figure(kind)
	var/static/list/figures = list(
		"dragon" = "beast_dragon",
		"hydra" = "beast_hydra",
		"roc" = "beast_roc",
		"bronze colossus" = "beast_colossus",
		"titan" = "beast_titan",
		"spider" = "beast_spider",
		"brute" = "beast_brute",
	)
	return figures[kind]

/// The picture of dwarf H as a founder of the fortress.
/proc/statue_founder_figure(mob/living/carbon/human/H)
	if(H.gender == FEMALE)
		return "founder_3"
	return "founder_[hex2num(copytext(md5(H.real_name), 1, 3)) % 2 + 1]"

/// Everything a statue can show now.
/datum/fortress_state/proc/statue_subjects()
	. = list()
	var/place = embark_site()?.fortress_name || "the fortress"
	. += list(list("kind" = "place", "title" = place, "text" = "the gate and towers of [place]", "figure" = "fortress"))
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD)
			continue
		if(is_leader(H))
			. += list(list("kind" = "leader", "title" = H.real_name, "text" = "[H.real_name], who leads [place]", "figure" = "ruler", "who" = H.real_name))
		else if(H.fortress_wave == "embark")
			. += list(list("kind" = "founder", "title" = H.real_name, "text" = "[H.real_name], one of the first dwarves of [place]", "figure" = statue_founder_figure(H), "who" = H.real_name))
	for(var/list/god as anything in home_gods())
		. += list(list("kind" = "god", "title" = god["name"], "text" = "[god["name"]], [god["of"]]", "figure" = god["figure"]))
	. += statue_beasts()
	. += statue_battles()
	for(var/i in length(artifacts) to max(length(artifacts) - STATUE_ARTIFACTS + 1, 1) step -1)
		var/told = artifacts[i]
		. += list(list("kind" = "artifact", "title" = copytext(told, 1, findtext(told, ",")), "text" = "a dwarf holding up [told]", "figure" = "treasure"))
	var/list/dead = memorials.Copy()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD)
			dead |= H.real_name
	for(var/name in dead)
		. += list(list("kind" = "dead", "title" = name, "text" = "a warrior resting on a sword, in memory of [name]", "figure" = "fallen", "who" = name))

/// The beasts killed here, as subjects.
/datum/fortress_state/proc/statue_beasts()
	. = list()
	var/list/kinds = list()
	for(var/list/entry in fortress_neighbours())
		if(istext(entry["beast"]))
			kinds[entry["beast"]] = entry["kind"]
	for(var/beast in slain_beasts | notable_kills)
		var/list/kill = notable_kills[beast]
		var/kind = kill?["kind"] || kinds[beast]
		var/killer = kill?["by"] || slain_beasts[beast]
		var/figure = statue_beast_figure(kind)
		if(figure)
			. += list(list("kind" = "beast", "title" = beast, "text" = "[beast], killed by [killer]", "figure" = figure))
		else
			. += list(list("kind" = "beast", "title" = "the death of [beast]", "text" = "a warrior with an axe, for the death of [beast], killed by [killer]", "figure" = "warrior"))

/// The sieges and raids beaten off, the latest first.
/datum/fortress_state/proc/statue_battles()
	. = list()
	for(var/i in length(chronicle) to 1 step -1)
		var/list/entry = chronicle[i]
		var/told = "[entry["text"]]"
		for(var/how in list(" was broken.", " was driven off."))
			var/at = findtext(told, how)
			if(!at || !(findtext(told, " siege was") || findtext(told, " raid was")))
				continue
			var/battle = "the [copytext(told, 5, at)]" // "The goblin siege was broken."
			. += list(list("kind" = "battle", "title" = battle, "text" = "a dwarf standing over a beaten enemy, for [battle] that[copytext(how, 1, -1)] in [entry["time"]]", "figure" = "battle"))
		if(length(.) >= STATUE_BATTLES)
			return

/// A subject for a sculptor nobody asks: something that has no statue yet, sooner a deed than a god.
/datum/fortress_state/proc/any_statue_subject()
	RETURN_TYPE(/list)
	var/static/list/weights = list("beast" = 4, "battle" = 3, "artifact" = 3, "god" = 3, "founder" = 3, "dead" = 2, "leader" = 1, "place" = 1)
	var/list/shown = list()
	for(var/obj/structure/showpiece/statue/S in GLOB.showpieces)
		shown[S.subject_title] = TRUE
	var/list/by_kind = list()
	var/list/chances = list()
	var/list/all = statue_subjects()
	for(var/list/subject as anything in all)
		if(shown[subject["title"]])
			continue
		LAZYADDASSOCLIST(by_kind, subject["kind"], subject)
		chances[subject["kind"]] = weights[subject["kind"]]
	if(!length(chances))
		return pick(all)
	return pick(by_kind[pickweight(chances)])

/datum/fortress_state/proc/statues_save_record(list/record)
	record["notable_kills"] = notable_kills.Copy()

/datum/fortress_state/proc/statues_load_record(list/record)
	notable_kills = list()
	var/list/saved = record["notable_kills"]
	if(!islist(saved))
		return
	for(var/beast in saved)
		var/list/kill = saved[beast]
		if(istext(beast) && islist(kill))
			note_kill(beast, istext(kill["kind"]) ? kill["kind"] : null, istext(kill["by"]) ? kill["by"] : null)

#undef STATUE_BATTLES
#undef STATUE_ARTIFACTS
#undef HOME_GODS

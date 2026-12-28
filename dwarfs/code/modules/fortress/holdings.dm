// Sites the fortress conquered (missions.dm), after Dwarf Fortress's holdings.
//
// The soldiers who stayed behind are the garrison. One of them is the administrator. They have
// left their squad, are no longer counted among the fortress's dwarves, and are kept as records
// like soldiers on a mission, until somebody calls them home.
//
// - Once a year a holding sends goods to the trade depot, or workers who settle in the fortress.
//   The commander says which, or asks for nothing.
// - The people there grow restless under a levy and a small garrison, and calm down without a
//   levy or under a bigger one. Restless people may rise, once a season at most.
// - Those who lost the site may march to take it back. Word of it comes early enough to send a
//   squad to join the garrison.
// - Both are fought by the rule of missions. A garrison that is beaten loses the site: whoever
//   can gets home.
// - The commander can call each of them home. With the last of them, or when the fortress gives it
//   up, the site goes back to its old owners.
//
// The world map knows who holds a site and what was burned down (world/site_changes.dm). The
// fortress tells it in relations.json, and its own page and later attacks go by site_gone().

#define HOLDING_SEASON 30
/// The people of a site just taken.
#define HOLDING_UNREST_FIRST 35
/// What a season of each levy does to them.
#define HOLDING_UNREST_GOODS 8
#define HOLDING_UNREST_WORKERS 12
#define HOLDING_UNREST_NOTHING -12
/// What each soldier missing does, and each one more than needed.
#define HOLDING_UNREST_SHORT 7
#define HOLDING_UNREST_SPARE -3
/// Below this nobody rises, and above it the chance in percent is half of what is over.
#define HOLDING_UNREST_RISES 40
/// Chance each season that the old owners come, and the minutes between the word and the fight.
#define HOLDING_THREAT_CHANCE 7
#define HOLDING_THREAT_MINUTES 25
/// Wounds of the garrison that heal in a season.
#define HOLDING_HEALS 40

/datum/fortress_state
	/// Site name to what the fortress holds there: list("site" = as in mission_sites(), "since",
	/// "garrison" = soldiers, the administrator first, "sends" = "goods", "workers" or "nothing",
	/// "unrest" = 0 to 100, "next_season" and "next_levy" = caravan_minutes, and "threat" =
	/// list("due", "count") while somebody marches on it).
	var/list/holdings = list()

/// TRUE for a site that is no longer anybody's but the fortress's, or that is burned down.
/datum/fortress_state/proc/site_gone(name)
	return !!(holdings[name] || mission_marks[name]?["razed"])

/// The fortress takes site, and soldiers hold it.
/datum/fortress_state/proc/found_holding(list/site, list/soldiers)
	RETURN_TYPE(/list)
	var/list/kept = site.Copy()
	kept["was_hostile"] = site["hostile"]
	kept["hostile"] = FALSE
	var/list/holding = list("site" = kept, "since" = caravan_minutes, "garrison" = soldiers, "sends" = "goods", "unrest" = HOLDING_UNREST_FIRST, "next_season" = caravan_minutes + HOLDING_SEASON, "next_levy" = caravan_minutes + CARAVAN_YEAR_MINUTES)
	holdings[site["name"]] = holding
	return holding

/// Soldiers it takes to keep the people there quiet.
/datum/fortress_state/proc/holding_need(list/holding)
	return clamp(round(mission_garrison(holding["site"]) / 5), 1, 6)

/// What a holding can be asked for. Kobolds and the dead are no use as workers.
/proc/holding_levies(list/holding)
	RETURN_TYPE(/list)
	var/list/site = holding["site"]
	if(site["race"] in list("kobold", "necromancer"))
		return list("goods", "nothing")
	return list("goods", "workers", "nothing")

/// TRUE while somebody of the garrison somewhere is called name.
/datum/fortress_state/proc/is_in_garrison(name)
	for(var/place in holdings)
		for(var/list/soldier as anything in holdings[place]["garrison"])
			if(soldier["name"] == name)
				return TRUE
	return FALSE

// ---- time goes by --------------------------------------------------------------------------

/// Every half minute (check_missions()).
/datum/fortress_state/proc/check_holdings()
	for(var/name in holdings.Copy())
		var/list/holding = holdings[name]
		var/list/threat = holding["threat"]
		if(threat && caravan_minutes >= threat["due"])
			holding -= "threat"
			holding_attacked(name, threat["count"])
		if(holdings[name] && caravan_minutes >= holding["next_levy"])
			holding["next_levy"] = caravan_minutes + CARAVAN_YEAR_MINUTES
			holding_sends(name)
		if(holdings[name] && caravan_minutes >= holding["next_season"])
			holding["next_season"] = caravan_minutes + HOLDING_SEASON
			holding_season(name)

/// What a season does to how restless the people of holding are.
/datum/fortress_state/proc/holding_unrest_change(list/holding)
	switch(holding["sends"])
		if("goods")
			. = HOLDING_UNREST_GOODS
		if("workers")
			. = HOLDING_UNREST_WORKERS
		else
			. = HOLDING_UNREST_NOTHING
	var/spare = length(mission_able(holding["garrison"])) - holding_need(holding)
	. += spare < 0 ? -spare * HOLDING_UNREST_SHORT : min(spare, 5) * HOLDING_UNREST_SPARE

/datum/fortress_state/proc/holding_season(name)
	var/list/holding = holdings[name]
	holding["unrest"] = clamp(holding["unrest"] + holding_unrest_change(holding), 0, 100)
	for(var/list/soldier as anything in holding["garrison"])
		soldier["hurt"] = max(soldier["hurt"] - HOLDING_HEALS, 0)
	if(prob((holding["unrest"] - HOLDING_UNREST_RISES) / 2))
		holding_revolt(name)
		return
	var/list/site = holding["site"]
	if(!holding["threat"] && site["civ"] && prob(HOLDING_THREAT_CHANCE))
		holding_threatened(name, CEILING(mission_garrison(site) * rand(30, 60) / 100, 1))

/// The people of name rise against the garrison.
/datum/fortress_state/proc/holding_revolt(name)
	var/list/holding = holdings[name]
	var/list/site = holding["site"]
	var/count = max(round(mission_garrison(site) * holding["unrest"] / 160), 2)
	var/list/fight = holding_fight(holding, count)
	if(fight["won"])
		holding["unrest"] = max(holding["unrest"] - 40, 0)
		holding_news("The people of [name] rose, and the garrison beat them.[fight["text"]]")
		return TRUE
	holding_lost(name, "The people of [name] rose and drove the garrison out.[fight["text"]]")
	return FALSE

/// Word comes that count of those who lost name are marching to take it back.
/datum/fortress_state/proc/holding_threatened(name, count)
	var/list/holding = holdings[name]
	holding["threat"] = list("due" = caravan_minutes + HOLDING_THREAT_MINUTES, "count" = count)
	holding_news("Word comes from [name]: about [count] of [holding["site"]["civ"]] are marching to take it back. They will be there in about [HOLDING_THREAT_MINUTES] minutes.", TRUE)

/datum/fortress_state/proc/holding_attacked(name, count)
	var/list/holding = holdings[name]
	var/civ = holding["site"]["civ"]
	var/list/fight = holding_fight(holding, count)
	if(fight["won"])
		holding_news("[civ] marched on [name], and the garrison beat them off.[fight["text"]]")
		return TRUE
	holding_lost(name, "[civ] marched on [name] and took it back.[fight["text"]]")
	return FALSE

/// The garrison of holding fights count enemies. Returns list("won", "text" = who was lost).
/datum/fortress_state/proc/holding_fight(list/holding, count)
	RETURN_TYPE(/list)
	var/list/site = holding["site"]
	var/list/garrison = holding["garrison"]
	var/won = mission_fight(garrison, mission_foes(site["race"], count))
	var/list/dead = list()
	var/list/taken = list()
	for(var/list/soldier as anything in garrison.Copy())
		if(soldier["blows"])
			mission_learn_one(soldier, soldier["skill"], 8 * soldier["blows"])
			soldier["blows"] = 0
		if(!soldier["fallen"])
			continue
		soldier -= "fallen"
		var/lost = !won && !prob(MISSION_CARRY_CHANCE)
		if(prob(MISSION_DEATH_CHANCE) || (lost && (site["race"] in list("kobold", "necromancer"))))
			dead += soldier["name"]
		else if(lost)
			taken += soldier["name"]
			take_soldier_captive(soldier, site)
		else
			continue
		garrison -= list(soldier)
	for(var/name in dead)
		grieve_for(name)
	var/text = ""
	if(length(dead))
		text += " [english_list(dead)] died."
	if(length(taken))
		text += " [english_list(taken)] [length(taken) > 1 ? "were" : "was"] taken captive."
	return list("won" = won && length(garrison), "text" = text)

/datum/fortress_state/proc/holding_news(text, urgent = FALSE)
	add_chronicle(text)
	tell_dwarves(urgent ? span_userdanger(text) : span_boldnotice(text))
	log_game("Holding: [text]")

// ---- the levy ------------------------------------------------------------------------------

/// The yearly levy of name comes in. Returns how many things or people.
/datum/fortress_state/proc/holding_sends(name)
	var/list/holding = holdings[name]
	switch(holding["sends"])
		if("goods")
			return holding_sends_goods(name)
		if("workers")
			return holding_sends_workers(name)
	return 0

/datum/fortress_state/proc/holding_goods_count(list/holding)
	return clamp(round(mission_garrison(holding["site"]) / 2), 4, 16)

/datum/fortress_state/proc/holding_sends_goods(name)
	. = 0
	var/obj/structure/trade_depot/D = fortress_trade_depot()
	var/turf/drop = get_turf(D) || hidden_arrival()
	if(!drop)
		return
	var/storey = D ? storey_of(D) : 0
	var/list/spots = D ? list(drop) : fortress_arrival_spots(drop)
	var/list/can_send = mission_goods_of(holdings[name]["site"]["race"])
	for(var/n in 1 to holding_goods_count(holdings[name]))
		var/obj/item/good = embark_make_supply(pick(can_send), length(spots) ? pick(spots) : drop)
		if(!good)
			continue
		if(storey)
			good.set_storey(storey)
		.++
	holding_news("[name] sent [.] goods. They lie at [D ? "the trade depot" : "the map edge"].")

/// Workers of the site's own people come to live here: dwarves, or others as citizens. Goblins
/// let dwarves go whom they kept.
/datum/fortress_state/proc/holding_sends_workers(name)
	. = 0
	var/turf/arrival = hidden_arrival()
	if(!arrival)
		return
	var/list/holding = holdings[name]
	var/race = holding["site"]["race"]
	var/list/spots = fortress_arrival_spots(arrival)
	var/list/names = list()
	for(var/n in 1 to (holding["unrest"] < HOLDING_UNREST_RISES ? 2 : 1))
		var/mob/living/carbon/human/H
		var/profession = pick(home_migrant_professions())
		var/skill = home_migrant_professions()[profession]
		var/list/skills = list()
		skills[skill] = SKILL_LEVEL_NOVICE
		if(race in list("human", "elf"))
			H = adventure_make_person(fortress_take_spot(spots, arrival), race, pick(MALE, FEMALE), null, /datum/outfit/dwarf, skills, TRUE)
			H.fortress_profession = profession
			H.fortress_wave = "holding"
			H.fortress_citizen = TRUE
			GLOB.dwarf_list |= H
		else
			H = embark_make_dwarf(list("name" = "", "profession" = profession, "skills" = skills, "wave" = "holding"), fortress_take_spot(spots, arrival))
		names += H.real_name
		.++
		if(dwarf_ai_allowed(H))
			dwarf_ai_take(H)
	holding_news("[name] sent [. == 1 ? "a worker" : "[.] workers"]: [english_list(names)][race == "goblin" ? ", whom the goblins had held" : ""].")

// ---- leaving -------------------------------------------------------------------------------

/// Those of the garrison in soldiers walk home. Returns their mission, or null.
/datum/fortress_state/proc/garrison_goes_home(list/site, list/soldiers, line)
	RETURN_TYPE(/datum/fortress_mission)
	var/turf/arrival = hidden_arrival()
	if(!length(soldiers) || !arrival)
		return null
	var/datum/fortress_mission/M = new
	M.id = "[next_mission_id++]"
	M.squad_name = "the garrison"
	M.kind = "recall"
	M.site = site
	M.edge = list(arrival.x, arrival.y, arrival.z)
	M.state = MISSION_INBOUND
	M.due = caravan_minutes + mission_minutes(site)
	M.party = soldiers
	M.report = list(line)
	missions[M.id] = M
	return M

/// The commander calls the soldier with key home. With the last one the site is given up.
/datum/fortress_state/proc/call_home(mob/user, name, key)
	var/list/holding = holdings[name]
	if(!holding || !is_commander(user))
		return FALSE
	var/list/garrison = holding["garrison"]
	for(var/list/soldier as anything in garrison)
		if(soldier["key"] != key)
			continue
		if(length(garrison) == 1)
			return give_up_holding(user, name)
		if(soldier == garrison[1])
			holding["unrest"] = min(holding["unrest"] + 10, 100) // They have to get used to another administrator.
		garrison -= list(soldier)
		garrison_goes_home(holding["site"], list(soldier), "[soldier["name"]] was called home.")
		holding_news("[user.real_name] calls [soldier["name"]] home from [name].")
		return TRUE
	return FALSE

/// The commander gives name up: everybody there comes home.
/datum/fortress_state/proc/give_up_holding(mob/user, name)
	if(!holdings[name] || !is_commander(user))
		return FALSE
	holding_lost(name, "[user.real_name] gave [name] up.", "The fortress gave [name] up.")
	return TRUE

/// The commander says what name is to send every year.
/datum/fortress_state/proc/set_levy(mob/user, name, what)
	var/list/holding = holdings[name]
	if(!holding || !is_commander(user) || !(what in holding_levies(holding)))
		return FALSE
	holding["sends"] = what
	return TRUE

/// The fortress no longer holds name. Whoever is left there walks home, and the site is its old
/// owners' again, with part of its guards.
/datum/fortress_state/proc/holding_lost(name, text, line)
	var/list/holding = holdings[name]
	holdings -= name
	var/list/site = holding["site"]
	site["hostile"] = site["was_hostile"]
	mission_guards_fell(site, round(mission_guards(site) * 0.4))
	// It was left out of the list the lobby gave this time, when it was held already.
	var/datum/embark_site/place = embark_site()
	if(site["hostile"] && islist(place.neighbours))
		var/known = FALSE
		for(var/list/entry in place.neighbours)
			if(entry["name"] == name)
				known = TRUE
		if(!known)
			place.neighbours += list(list("name" = name, "type" = site["type"], "race" = site["race"], "civ" = site["civ"], "distance" = site["distance"]))
	holding_news(text, !line)
	garrison_goes_home(site, holding["garrison"], line || text)

// ---- saving and the window -----------------------------------------------------------------

/datum/fortress_state/proc/holdings_load(list/saved)
	for(var/name in saved)
		var/list/holding = saved[name]
		if(!islist(holding) || !islist(holding["site"]) || !isnum(holding["unrest"]) || !isnum(holding["next_season"]) || !isnum(holding["next_levy"]))
			continue
		holding["garrison"] = mission_load_soldiers(holding["garrison"])
		if(length(holding["garrison"]))
			holdings[name] = holding

/// What the fortress did to sites, for the world map: site name to "held" or "razed".
/datum/fortress_state/proc/sites_record()
	. = list()
	for(var/name in mission_marks)
		if(mission_marks[name]["razed"])
			.[name] = "razed"
	for(var/name in holdings)
		.[name] = "held"

/// How the people of a holding feel, for the window.
/proc/holding_mood(unrest)
	if(unrest < 15)
		return "calm"
	if(unrest < HOLDING_UNREST_RISES)
		return "grumbling"
	if(unrest < 70)
		return "restless"
	return "close to a revolt"

/// The holdings, for the Squads page.
/datum/fortress_state/proc/holdings_data(mob/user)
	. = list()
	var/commander = is_commander(user)
	for(var/name in holdings)
		var/list/holding = holdings[name]
		var/list/site = holding["site"]
		var/list/people = list()
		for(var/list/soldier as anything in holding["garrison"])
			people += list(list("key" = soldier["key"], "name" = soldier["name"], "wounded" = soldier["hurt"] >= MISSION_FALLS_AT / 3))
		var/list/threat = holding["threat"]
		. += list(list(
			"name" = name,
			"about" = "[site["type"]], taken from [site["civ"] || "the [site["race"]]"]",
			"people" = people,
			"need" = holding_need(holding),
			"sends" = holding["sends"],
			"levies" = commander ? holding_levies(holding) : list(),
			"goods" = holding_goods_count(holding),
			"levy_minutes" = max(CEILING(holding["next_levy"] - caravan_minutes, 1), 1),
			"mood" = holding_mood(holding["unrest"]),
			"rises" = holding["unrest"] > HOLDING_UNREST_RISES,
			"change" = SIGN(holding_unrest_change(holding)),
			"threat" = threat ? list("count" = threat["count"], "minutes" = max(CEILING(threat["due"] - caravan_minutes, 1), 1)) : null))

#undef HOLDING_SEASON
#undef HOLDING_UNREST_FIRST
#undef HOLDING_UNREST_GOODS
#undef HOLDING_UNREST_WORKERS
#undef HOLDING_UNREST_NOTHING
#undef HOLDING_UNREST_SHORT
#undef HOLDING_UNREST_SPARE
#undef HOLDING_UNREST_RISES
#undef HOLDING_THREAT_CHANCE
#undef HOLDING_THREAT_MINUTES
#undef HOLDING_HEALS

// The home civilization (Fortress Mode). A fortress founded from the lobby's world
// belongs to the dwarf civilization with the nearest settlement. The lobby writes it
// into the slot's cfg/fortress.json as "home":
//
// {"name": "The Bronze Halls", "population": 240, "settlements": 7,
//  "capital": "...", "nearest": "...", "distance": 9, "at_war": true}
//
// In the fortress:
// - Two fixed migrant waves come after HOME_FIXED_WAVE_MINUTES and twice that of
//   play (time with at least one player in a living dwarf), whatever the wealth.
// - Later waves follow the wealth the last liaison carried home (reported_wealth),
//   so wealth nobody has reported draws nobody.
// - A wave is capped by the people the civilization has left (one migrant for every
//   HOME_PEOPLE_PER_MIGRANT) and halved while it is at war. Migrants leave the
//   civilization's population.
// - Migrants arrive asleep at the map edge with a profession and a skill set by the
//   civilization's size. For HOME_MIGRANT_RESERVE they wait for roster members who
//   have no living dwarf; after that anyone who may join can wake one.
// - The liaison visits after HOME_FIRST_LIAISON_MINUTES of play and then every
//   HOME_LIAISON_MINUTES: reports the wealth home and raises the fortress to a
//   barony (town), county (city), duchy (metropolis) and finally the civilization's
//   mountainhome (a duchy that is a metropolis with an artifact).
//
// Everything here is saved with the fortress (fortress_save.dm).

#define HOME_FIXED_WAVE_MINUTES 30
#define HOME_FIRST_LIAISON_MINUTES 60
#define HOME_LIAISON_MINUTES 120
#define HOME_MIGRANT_RESERVE (10 MINUTES)
#define HOME_PEOPLE_PER_MIGRANT 40

#define HOME_RANK_NONE 0
#define HOME_RANK_BARONY 1
#define HOME_RANK_COUNTY 2
#define HOME_RANK_DUCHY 3
#define HOME_RANK_MOUNTAINHOME 4

/// Checks a "home" block. Returns null, or what is wrong.
/proc/home_civ_check(list/data)
	if(!islist(data))
		return "must be an object"
	if(!istext(data["name"]) || !length(data["name"]) || length(data["name"]) > 64)
		return "name must be text"
	if(!isnum(data["population"]) || data["population"] != round(data["population"]) || data["population"] < 0 || data["population"] > 100000)
		return "population must be a whole number from 0 to 100000"
	if(!isnull(data["settlements"]) && (!isnum(data["settlements"]) || data["settlements"] < 0))
		return "settlements must be a number"
	if(!isnull(data["distance"]) && (!isnum(data["distance"]) || data["distance"] < 0))
		return "distance must be a number"
	for(var/key in list("capital", "nearest"))
		if(!isnull(data[key]) && (!istext(data[key]) || length(data[key]) > 64))
			return "[key] must be text"
	return null

/datum/fortress_state
	/// The home civilization, as the site file gave it, with its population kept up
	/// to date; null outside Fortress Mode.
	var/list/home
	/// Minutes played with at least one player in a living dwarf.
	var/play_minutes = 0
	/// Fixed migrant waves already sent.
	var/fixed_waves = 0
	/// The wealth the last liaison carried home; later waves follow it.
	var/reported_wealth = 0
	/// play_minutes at which the liaison next visits.
	var/next_liaison = HOME_FIRST_LIAISON_MINUTES
	/// HOME_RANK_* the liaison has granted.
	var/noble_rank = HOME_RANK_NONE

/mob
	/// ckeys a newly arrived migrant waits for, and until when.
	var/list/fortress_reserved
	var/fortress_reserved_until = 0

/// Round start in a fortress: take the home civilization from the site (unless the
/// save brought it back) and let the first wagon arrive.
/proc/fortress_round_started()
	var/datum/embark_site/site = embark_site()
	if(!GLOB.fortress.home && site.from_file && islist(site.home))
		GLOB.fortress.home = site.home.Copy()
	fortress_embark_arrive()

/datum/fortress_state/proc/noble_rank_name(rank = noble_rank)
	switch(rank)
		if(HOME_RANK_BARONY)
			return "barony"
		if(HOME_RANK_COUNTY)
			return "county"
		if(HOME_RANK_DUCHY)
			return "duchy"
		if(HOME_RANK_MOUNTAINHOME)
			return "mountainhome"
	return null

/// TRUE while a player is in a living dwarf.
/datum/fortress_state/proc/anyone_playing()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.client && H.stat != DEAD)
			return TRUE
	return FALSE

/// Every half minute (SSfortress): counts play time, sends the fixed waves and
/// brings the liaison.
/datum/fortress_state/proc/check_home()
	if(!home || !anyone_playing())
		return
	play_minutes += 0.5
	if(fixed_waves < HOME_FIXED_WAVES && play_minutes >= (fixed_waves + 1) * HOME_FIXED_WAVE_MINUTES)
		fixed_waves++
		send_migrants(1 + fixed_waves)
	if(play_minutes >= next_liaison)
		next_liaison = play_minutes + HOME_LIAISON_MINUTES
		liaison_visit()

/// How many migrants the civilization can send now.
/datum/fortress_state/proc/migrant_cap()
	if(!home)
		return INFINITY
	var/cap = round(home["population"] / HOME_PEOPLE_PER_MIGRANT)
	if(home["at_war"])
		cap = round(cap / 2)
	return min(cap, home["population"])

/// Roster members with no living dwarf here: the first to be offered migrants.
/proc/fortress_dwarfless_members()
	var/datum/embark_site/site = embark_site()
	var/list/keys = site.roster.Copy()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD)
			continue
		keys -= H.ckey
		keys -= H.fortress_owner
	return keys

/// Sends up to count migrants from the home civilization. Returns the dwarves that
/// arrived.
/datum/fortress_state/proc/send_migrants(count)
	. = list()
	count = min(count, migrant_cap())
	if(count <= 0)
		if(home)
			add_chronicle("No migrants came: [home["name"]] has nobody left to send.")
		return
	var/obj/landmark = length(GLOB.start_landmarks_map_edge) ? pick(GLOB.start_landmarks_map_edge) : null
	var/turf/arrival = get_turf(landmark)
	if(!arrival)
		return
	var/list/spots = list()
	for(var/turf/T in range(3, arrival))
		if(!isclosedturf(T) && !T.is_blocked_turf())
			spots += T
	if(!length(spots))
		spots += arrival
	var/list/reserved = fortress_dwarfless_members()
	var/level = (home?["population"] >= 250) ? SKILL_LEVEL_ADEQUATE : SKILL_LEVEL_NOVICE
	for(var/n in 1 to count)
		var/profession = pick(home_migrant_professions())
		var/list/skills = list()
		skills[home_migrant_professions()[profession]] = level
		var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = "", "profession" = profession, "skills" = skills), pick(spots))
		if(length(reserved))
			H.fortress_reserved = reserved.Copy()
			H.fortress_reserved_until = world.time + HOME_MIGRANT_RESERVE
		. += H
	var/arrived = length(.)
	if(home)
		home["population"] = max(home["population"] - arrived, 0)
	var/from = home ? " from [home["nearest"] || home["name"]]" : ""
	var/text = "[arrived] migrant[arrived == 1 ? "" : "s"] arrived[from]."
	add_chronicle(text)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.client && H.stat != DEAD)
			to_chat(H, span_notice("A band of [arrived] migrant[arrived == 1 ? "" : "s"][from] has reached the fortress. They rest at the map edge until someone takes them."))
	for(var/client/C as anything in GLOB.clients)
		if((isobserver(C.mob) || isnewplayer(C.mob)) && fortress_admitted(C.ckey, C))
			to_chat(C, span_boldnotice("[text] Join the fortress to wake one[(C.ckey in reserved) ? "; one waits for you for [DisplayTimeText(HOME_MIGRANT_RESERVE)]" : ""]."))
	log_game("Home civilization: [text]")

/// Migrant profession = its main skill.
/proc/home_migrant_professions()
	var/static/list/professions = list(
		"Miner" = "mining",
		"Woodcutter" = "logging",
		"Mason" = "masonry",
		"Farmer" = "farming",
		"Cook" = "cooking",
		"Blacksmith" = "smithing",
		"Builder" = "construction")
	return professions

/// The liaison's visit: wealth reported home, and a noble rank if earned.
/datum/fortress_state/proc/liaison_visit()
	if(!home)
		return
	reported_wealth = created_wealth + exported_wealth
	home["population"] = min(home["population"] + round(home["population"] / 20) + 1, 100000)
	var/text = "The liaison of [home["name"]] came from [home["nearest"] || "the mountainhome"], toured the fortress and carried word of its wealth ([round(reported_wealth)]) home."
	add_chronicle(text)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.client && H.stat != DEAD)
			to_chat(H, span_boldnotice(text))
	var/earned = HOME_RANK_NONE
	if(title >= FORTRESS_TITLE_TOWN)
		earned = HOME_RANK_BARONY
	if(title >= FORTRESS_TITLE_CITY)
		earned = HOME_RANK_COUNTY
	if(title >= FORTRESS_TITLE_METROPOLIS)
		earned = HOME_RANK_DUCHY
		if(noble_rank >= HOME_RANK_DUCHY && length(artifacts))
			earned = HOME_RANK_MOUNTAINHOME
	if(earned <= noble_rank)
		return
	noble_rank = earned
	var/rank_text = earned == HOME_RANK_MOUNTAINHOME ? "The liaison proclaims the fortress the mountainhome of [home["name"]]." : "The liaison makes the fortress a [noble_rank_name()] of [home["name"]]."
	add_chronicle(rank_text)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.client && H.stat != DEAD)
			to_chat(H, span_boldnotice(rank_text))

/datum/fortress_state/proc/home_save_record(list/record)
	if(!home)
		return record
	record["home"] = home.Copy()
	record["play_minutes"] = play_minutes
	record["fixed_waves"] = fixed_waves
	record["reported_wealth"] = reported_wealth
	record["next_liaison"] = next_liaison
	record["noble_rank"] = noble_rank
	return record

/datum/fortress_state/proc/home_load_record(list/record)
	if(!islist(record["home"]) || home_civ_check(record["home"]))
		return
	home = record["home"]
	for(var/name in list("play_minutes", "fixed_waves", "reported_wealth", "next_liaison"))
		if(isnum(record[name]) && record[name] >= 0)
			vars[name] = record[name]
	if(isnum(record["noble_rank"]))
		noble_rank = clamp(round(record["noble_rank"]), HOME_RANK_NONE, HOME_RANK_MOUNTAINHOME)

/mob/living/carbon/human/verb/home_civilization()
	set name = "Home Civilization"
	set category = "IC"
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort.home)
		to_chat(src, span_notice("This fortress answers to no civilization."))
		return
	var/list/lines = list("<b>[html_encode(fort.home["name"])]</b>")
	lines += "People at home: [fort.home["population"]] in [fort.home["settlements"] || "?"] settlements; the nearest is [html_encode(fort.home["nearest"] || "unknown")], [fort.home["distance"] || "?"] regions away."
	if(fort.home["at_war"])
		lines += "The civilization is at war, so fewer migrants set out."
	lines += "Standing: [fort.noble_rank ? capitalize(fort.noble_rank_name()) : "an outpost of the civilization"]."
	lines += "Wealth the liaison reported: [round(fort.reported_wealth)]. Next liaison in about [max(round(fort.next_liaison - fort.play_minutes), 0)] minutes of play."
	if(fort.fixed_waves < HOME_FIXED_WAVES)
		lines += "The next migrant wave sets out in about [max(round((fort.fixed_waves + 1) * HOME_FIXED_WAVE_MINUTES - fort.play_minutes), 0)] minutes of play."
	else
		lines += "More migrants come once the liaison has reported [fort.next_migrant_wealth] wealth."
	to_chat(src, span_notice(lines.Join("<br>")))

#undef HOME_FIXED_WAVE_MINUTES
#undef HOME_FIRST_LIAISON_MINUTES
#undef HOME_LIAISON_MINUTES
#undef HOME_MIGRANT_RESERVE
#undef HOME_PEOPLE_PER_MIGRANT
#undef HOME_RANK_NONE
#undef HOME_RANK_BARONY
#undef HOME_RANK_COUNTY
#undef HOME_RANK_DUCHY
#undef HOME_RANK_MOUNTAINHOME

// What a squad does at the site it was sent to (missions.dm), step by step.
//
// Without players among them everything happens at once. Where somebody marched along
// (marching.dm), the mission stops at each step that leaves them a choice and waits for their
// answer a short while. Whoever gives none, is asleep or has left does what the others do, so
// nobody holds the squad up. A choice changes chances only: how likely one is to be struck,
// seen or saved. The soldiers nobody plays always take the plain way.
//
// /datum/fortress_mission/var/stage is the next step, saved with the mission. mission_step()
// does it and returns the one after it, or null when they are done there.
//
// The way through: "arrive", then for a fight in the open "muster", "fight", "aftermath" and
// "count", twice when the whole site has to fall ("second", "press"), and at last "spoils",
// "beaten" or "taken". Whoever comes by stealth goes "creep", "inside", "spoils", with the same
// fight between when the watch sees them.

/// How long an answer is waited for.
#define MISSION_ASK_TIME (40 SECONDS)
/// Rounds of a fight between two questions, and in all.
#define MISSION_ASK_ROUNDS 4
#define MISSION_MOST_ROUNDS 40
/// Lines of the story kept for those who march along.
#define MISSION_STORY_LINES 40
#define MISSION_RAID_LOOT 2
#define MISSION_ATTACK_LOOT 4
/// Relations a raid costs that a civilization at peace noticed.
#define MISSION_SEEN_COST 30

/datum/fortress_mission
	/// The next step at the site, or null.
	var/stage
	/// The step after the fight, when it is won.
	var/after
	/// The fight they are in: list("foes", "count", "round", "start", "won").
	var/list/fight
	/// What those who marched along are asked: list("number", "text", "choices" = list(list("id",
	/// "name", "about")), "who" = uids, "until" = world.time). Never saved.
	var/list/ask
	var/asked = 0
	/// Goods somebody found beside what everybody takes.
	var/more = 0
	/// What those who marched along were told: texts, the newest last.
	var/list/story = list()
	/// They have had something happen on the way there or home (marching.dm).
	var/met

/// The squad does what it came for. Returns TRUE when it is done, FALSE while somebody is asked.
/datum/fortress_state/proc/resolve_mission(datum/fortress_mission/M)
	M.state = MISSION_THERE
	M.stage = "arrive"
	if(M.ask)
		M.ask = null
		march_met_over(M)
	return mission_go_on(M)

/// Goes on with a mission at its site until somebody has to be asked, or they set off home.
/datum/fortress_state/proc/mission_go_on(datum/fortress_mission/M)
	if(M.state != MISSION_THERE)
		return TRUE
	while(M.stage && !M.ask)
		M.stage = mission_step(M)
	if(M.ask)
		return FALSE
	for(var/list/soldier as anything in M.party)
		soldier -= list("choice", "stance")
	M.state = MISSION_INBOUND
	M.due = caravan_minutes + mission_minutes(M.site)
	M.met = null
	if(length(M.party))
		march_tell(M, "You set off for home.")
	return TRUE

/// Asks those of soldiers who marched along and are here what they do. Without any nothing is asked.
/datum/fortress_state/proc/mission_ask(datum/fortress_mission/M, text, list/choices, list/soldiers)
	var/list/who = list()
	for(var/list/soldier as anything in soldiers)
		var/mob/living/carbon/human/body = march_body(soldier["record"])
		if(body && body.stat == CONSCIOUS && march_present(body))
			who += soldier["record"]["uid"]
	if(!length(who))
		return FALSE
	M.asked++
	M.ask = list("number" = M.asked, "text" = text, "choices" = choices, "who" = who, "until" = world.time + MISSION_ASK_TIME)
	addtimer(CALLBACK(src, PROC_REF(mission_ask_over), M, M.asked), MISSION_ASK_TIME)
	march_show(M, text)
	return TRUE

/proc/mission_choice(id, name, about)
	return list(list("id" = id, "name" = name, "about" = about))

/// Nobody is waited for any longer.
/datum/fortress_state/proc/mission_ask_over(datum/fortress_mission/M, number)
	if(M.ask?["number"] != number || missions[M.id] != M)
		return
	M.ask = null
	if(M.state == MISSION_THERE)
		mission_go_on(M)
	else
		march_met_over(M)

/// soldier answers what they are asked. Returns TRUE when it was a choice they had.
/datum/fortress_state/proc/mission_answer(datum/fortress_mission/M, list/soldier, choice)
	var/uid = soldier["record"]["uid"]
	if(!M.ask || !(uid in M.ask["who"]))
		return FALSE
	for(var/list/entry in M.ask["choices"])
		if(entry["id"] != choice)
			continue
		soldier["choice"] = choice
		M.ask["who"] -= uid
		if(!length(M.ask["who"]))
			mission_ask_over(M, M.ask["number"])
		return TRUE
	return FALSE

/// The answer of soldier, which is used up.
/proc/mission_take_choice(list/soldier)
	. = soldier["choice"]
	soldier -= "choice"

/proc/mission_fight_choices(running)
	. = mission_choice("front", "Stand in front", "You strike surer, and twice as many blows go at you.")
	. += mission_choice("ranks", "Stand in the ranks", "You take your share of the blows.")
	. += mission_choice("back", "Keep back", "Few blows go at you, and you strike worse.")
	if(running)
		. += mission_choice("run", "Run", "You get out of the fight. The others have to go on without you.")

/// The party takes on count guards. after is the step when it wins.
/datum/fortress_state/proc/mission_start_fight(datum/fortress_mission/M, count, after)
	M.after = after
	if(count <= 0)
		return after
	M.fight = list("foes" = mission_foes(M.site["race"], count), "count" = count, "round" = 0, "start" = length(mission_able(M.party)))
	return "fight"

/// Does the step M is at. Returns the next one, or null.
/datum/fortress_state/proc/mission_step(datum/fortress_mission/M)
	var/name = M.site["name"]
	switch(M.stage)
		if("arrive")
			return mission_arrives(M)
		if("muster")
			mission_take_stances(M)
			return mission_start_fight(M, mission_defenders(M.site), (M.kind in list("raze", "conquer")) ? "second" : "beaten")
		if("creep")
			return mission_creeps_in(M)
		if("fight")
			return mission_fights_on(M)
		if("aftermath")
			mission_ask_aftermath(M)
			return "count"
		if("count")
			var/won = M.fight["won"]
			mission_aftermath(M, won, M.fight["count"] - length(M.fight["foes"]))
			M.fight = null
			for(var/list/soldier as anything in M.party)
				switch(mission_take_choice(soldier))
					if("search")
						M.more += 2
					if("rest")
						soldier["hurt"] = max(soldier["hurt"] - 10, 0)
			return won ? M.after : null
		if("second")
			march_tell(M, "Those who came out are beaten. About [mission_guards(M.site)] more hold [name].")
			mission_ask(M, "The way in lies open.", mission_choice("on", "Press on", "Beat the rest of them.") + mission_choice("back", "Turn back", "Take what you can carry and go. The squad does it if most of those asked want to."), mission_able(M.party))
			return "press"
		if("press")
			var/votes = 0
			for(var/list/soldier as anything in M.party)
				switch(mission_take_choice(soldier))
					if("on")
						votes++
					if("back")
						votes--
			if(votes < 0)
				mission_note(M, "They turned back before the rest of [name] was beaten.")
				return "beaten"
			return mission_start_fight(M, mission_guards(M.site), "taken")
		if("beaten")
			mission_note(M, "They beat [mission_guards(M.site) > 0 ? "those who came out of" : "the garrison of"] [name] and took what they could carry.")
			mission_plunder(M)
		if("watch beaten")
			mission_note(M, "They beat the watch.")
			return "inside"
		if("watch driven off")
			mission_note(M, "They beat the watch and came away.")
		if("inside")
			mission_ask(M, "You are inside [name].", mission_choice("deeper", "Go deeper", "You may find more to carry, or a guard may find you. Ambushing helps.") + mission_choice("stay", "Stay with the others", "You do what you came for."), mission_able(M.party))
			return "spoils"
		if("spoils")
			mission_take_spoils(M)
		if("taken")
			mission_note(M, "They beat everybody in [name].")
			if(M.kind == "raze")
				mission_raze(M)
			else
				mission_conquer(M)
	return null

/datum/fortress_state/proc/mission_arrives(datum/fortress_mission/M)
	var/name = M.site["name"]
	if(M.kind == "garrison")
		mission_reinforce(M)
		return null
	if(M.site["name"] in holdings)
		mission_note(M, "[name] is the fortress's own by now, so they turned round.")
		return null
	if(site_gone(name))
		mission_note(M, "They found nothing left of [name].")
		return null
	march_tell(M, "You have reached [name]. About [mission_guards(M.site)] guards hold it.")
	if(M.kind == "tribute")
		return mission_tribute(M) ? mission_start_fight(M, mission_watch(M.site), "watch driven off") : null
	if(mission_is_open(M.kind))
		if(!M.site["hostile"] && !(M.site["civ"] in civ_wars))
			declare_war(M.site["civ"])
		mission_ask(M, "The guards of [name] come out to meet you.", mission_fight_choices(), mission_able(M.party))
		return "muster"
	mission_ask(M, "You have to get into [name] unseen.",
		mission_choice("scout", "Scout ahead", "Your skill in ambushing counts double. If the watch sees you, you stand in front.") + mission_choice("column", "Go with the others", "You are as likely to be seen as they are.") + mission_choice("rear", "Bring up the rear", "If the watch sees you, you stand at the back."),
		mission_able(M.party))
	return "creep"

/// Those who chose where to stand in a fight take their places.
/datum/fortress_state/proc/mission_take_stances(datum/fortress_mission/M)
	for(var/list/soldier as anything in M.party)
		var/choice = mission_take_choice(soldier)
		if(choice == "run")
			soldier["ran"] = TRUE
		else if(choice)
			soldier["stance"] = choice

/datum/fortress_state/proc/mission_creeps_in(datum/fortress_mission/M)
	var/name = M.site["name"]
	var/chance = mission_sneak_chance(M.party)
	for(var/list/soldier as anything in M.party)
		switch(mission_take_choice(soldier))
			if("scout")
				chance += 3 * (march_skill(soldier, /datum/skill/ambush) - 1)
				soldier["stance"] = "front"
			if("rear")
				soldier["stance"] = "back"
	var/unseen = prob(min(chance, 90))
	mission_learn(M, /datum/skill/ambush, unseen ? 60 : 35)
	if(unseen)
		mission_note(M, "They crept into [name] and nobody saw them.")
		return "inside"
	mission_note(M, "The watch of [name] saw them.")
	if(!M.site["hostile"] && !(M.site["civ"] in civ_wars))
		change_civ_relations(M.site["civ"], -MISSION_SEEN_COST)
	return mission_start_fight(M, mission_watch(M.site), "watch beaten")

/datum/fortress_state/proc/mission_fights_on(datum/fortress_mission/M)
	mission_take_stances(M)
	var/list/fight = M.fight
	var/list/foes = fight["foes"]
	var/list/up = mission_able(M.party)
	var/over
	for(var/n in 1 to (march_any(up) ? MISSION_ASK_ROUNDS : MISSION_MOST_ROUNDS))
		over = fight["round"]++ < MISSION_MOST_ROUNDS ? mission_exchange(up, foes, fight["start"]) : !length(foes)
		if(!isnull(over))
			break
	if(isnull(over) && !length(foes))
		over = TRUE
	if(!isnull(over))
		fight["won"] = over
		return "aftermath"
	march_tell(M, "The fight goes on: [fight["count"] - length(foes)] of [fight["count"]] guards are down, and [length(up)] of yours still stand.")
	mission_ask(M, "Where do you stand?", mission_fight_choices(TRUE), up)
	return "fight"

/datum/fortress_state/proc/mission_ask_aftermath(datum/fortress_mission/M)
	var/list/fallen = list()
	for(var/list/soldier as anything in M.party)
		if(soldier["fallen"])
			fallen += soldier["name"]
	var/list/up = mission_able(M.party)
	if(!M.fight["won"])
		if(length(fallen))
			mission_ask(M, "You are beaten. [english_list(fallen)] lie[length(fallen) > 1 ? "" : "s"] on the ground.", mission_choice("carry", "Carry somebody", "The fallen are likelier to get away. You will be struck for it.") + mission_choice("flee", "Run for it", "You get away."), up)
		return
	var/list/choices = list()
	if(length(fallen))
		choices += mission_choice("tend", "Tend the fallen", "They are likelier to live, the more so with skill in medicine.")
	choices += mission_choice("search", "Look for goods", "You find a little more to carry home.")
	choices += mission_choice("rest", "Catch your breath", "You bind your own wounds.")
	mission_ask(M, "The fight is won.[length(fallen) ? " [english_list(fallen)] lie[length(fallen) > 1 ? "" : "s"] on the ground." : ""]", choices, up)

/// They have the run of the place.
/datum/fortress_state/proc/mission_take_spoils(datum/fortress_mission/M)
	for(var/list/soldier as anything in M.party)
		if(mission_take_choice(soldier) != "deeper")
			continue
		if(prob(max(45 - 6 * march_skill(soldier, /datum/skill/ambush), 5)))
			soldier["hurt"] = min(soldier["hurt"] + rand(10, 25), max(MISSION_FALLS_AT - 1, soldier["hurt"]))
			march_tell(M, "A guard found [soldier["name"]], who got away with a wound.")
		else
			M.more += 3
			march_tell(M, "[soldier["name"]] found a store nobody watched.")
	switch(M.kind)
		if("rescue")
			if(!mission_free(M))
				mission_note(M, "They found nobody to free.")
		if("recover")
			if(!mission_recover(M))
				mission_note(M, "They found nothing of worth.")
		else
			mission_loot(M, MISSION_RAID_LOOT, M.more)
			return
	if(M.more)
		mission_loot(M, 0, M.more)

/// They take everything worth having: people, stolen things and goods.
/datum/fortress_state/proc/mission_plunder(datum/fortress_mission/M)
	mission_free(M)
	mission_recover(M)
	mission_loot(M, MISSION_ATTACK_LOOT, M.more)

/// Nothing is left of the site.
/datum/fortress_state/proc/mission_raze(datum/fortress_mission/M)
	var/name = M.site["name"]
	mission_plunder(M)
	var/list/mark = mission_mark(M.site)
	mark["razed"] = TRUE
	mission_note(M, "They burned [name] down.")
	add_chronicle("[M.squad_name] burned down [name], [M.site["type"]] of [M.site["civ"] || "the [M.site["race"]]"].")

/// They take the site, and some of them stay to hold it. Never a player: they would have
/// nothing to do there.
/datum/fortress_state/proc/mission_conquer(datum/fortress_mission/M)
	var/name = M.site["name"]
	var/list/staying = mission_who_stays(M)
	if(!length(staying))
		mission_note(M, "Nobody was fit to stay and hold [name], so they took what they could carry.")
		mission_plunder(M)
		return
	mission_note(M, "They hold [name] now. [english_list(M.stayed)] stayed there, and [M.stayed[1]] became its administrator.")
	add_chronicle("[M.squad_name] conquered [name], [M.site["type"]] of [M.site["civ"] || "the [M.site["race"]]"].")
	mission_plunder(M)
	found_holding(M.site, staying)

/// They join the garrison of a site the fortress holds.
/datum/fortress_state/proc/mission_reinforce(datum/fortress_mission/M)
	var/name = M.site["name"]
	var/list/holding = holdings[name]
	if(!holding)
		mission_note(M, "[name] was no longer the fortress's, so they turned round.")
		return
	var/list/staying = mission_who_stays(M)
	if(!length(staying))
		mission_note(M, "Nobody was fit to stay in [name].")
		return
	holding["garrison"] += staying
	mission_note(M, "[english_list(M.stayed)] joined the garrison of [name].")

/// Takes those who are to stay out of the party and out of their squads. The least wounded stay.
/datum/fortress_state/proc/mission_who_stays(datum/fortress_mission/M)
	RETURN_TYPE(/list)
	. = list()
	var/list/can = list()
	for(var/list/soldier as anything in mission_able(M.party))
		if(!soldier["record"]["owner"])
			can += list(soldier)
	var/count = M.stay || CEILING(length(can) / 2, 1)
	while(length(.) < count && length(can))
		var/list/best
		for(var/list/soldier as anything in can)
			if(!best || soldier["hurt"] < best["hurt"])
				best = soldier
		can -= list(best)
		M.party -= list(best)
		best -= list("stance", "choice")
		M.stayed += best["name"]
		. += list(best)
		for(var/id in squads)
			remove_squad_member(squads[id], best["key"], TRUE)

/// Puts back where a saved mission was.
/datum/fortress_state/proc/mission_steps_load(datum/fortress_mission/M, list/entry)
	if(istext(entry["stage"]))
		M.stage = entry["stage"]
	if(istext(entry["after"]))
		M.after = entry["after"]
	if(isnum(entry["more"]))
		M.more = entry["more"]
	if(islist(entry["story"]))
		M.story = entry["story"]
	M.met = entry["met"]
	var/list/fight = entry["fight"]
	if(islist(fight) && islist(fight["foes"]) && isnum(fight["count"]) && isnum(fight["round"]) && isnum(fight["start"]))
		M.fight = fight
	if(!M.fight && (M.stage in list("fight", "aftermath", "count")))
		M.stage = null
	for(var/list/soldier as anything in M.party)
		soldier -= "choice"

/// Tells those who marched along line, and keeps it for their window.
/datum/fortress_state/proc/march_tell(datum/fortress_mission/M, line)
	if(!march_followed(M))
		return
	if(findtext(line, "They ") == 1)
		line = "You [copytext(line, 6)]"
	line = replacetext(line, " them", " you")
	M.story += line
	if(length(M.story) > MISSION_STORY_LINES)
		M.story.Cut(1, 2)
	march_show(M, line)

#undef MISSION_ASK_TIME
#undef MISSION_ASK_ROUNDS
#undef MISSION_MOST_ROUNDS
#undef MISSION_STORY_LINES
#undef MISSION_RAID_LOOT
#undef MISSION_ATTACK_LOOT
#undef MISSION_SEEN_COST

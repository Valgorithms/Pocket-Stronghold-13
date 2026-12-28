// Petitions (Fortress Mode), after Dwarf Fortress: people ask something of the fortress, and
// whoever leads it says yes or no on the Petitions page of the Fortress window.
//
// - A performer who came for the tavern, or a scholar who came for the library (visitors.dm),
//   asks to stay for good.
// - A family driven from its home by goblins asks for shelter.
// - The fortress's own dwarves ask for a tavern, or for a temple, and a guild (guilds.dm) for
//   a guildhall. A yes is a promise with a year to keep it in: they are glad when it is
//   kept, and hold it against the fortress when it isn't.
//
// A petition that nobody answers lapses. While no player leads the fortress, a mayor nobody
// plays answers for itself after a while: it takes people in, and leaves promises of
// buildings to those who would have to build them.
//
// Times are minutes of play (caravan_minutes). Petitions and promises are saved with the
// fortress, but for those of visitors, who are not saved either.

#define PETITION_RESIDENCY "residency"
#define PETITION_SHELTER "shelter"
#define PETITION_TAVERN "tavern"
#define PETITION_TEMPLE "temple"
#define PETITION_GUILDHALL FORTRESS_GUILDHALL

/// How long a petition waits for an answer.
#define PETITION_LASTS 40
/// How long an unplayed mayor leaves it to the players.
#define PETITION_MAYOR_WAITS 5
/// How long nobody asks for the same thing again.
#define PETITION_REST CARAVAN_YEAR_MINUTES
#define PROMISE_MINUTES CARAVAN_YEAR_MINUTES
#define PETITION_MOST 5
/// The dwarves a fortress needs before they ask for a tavern, for a temple, and before others look to it for shelter.
#define PETITION_TAVERN_DWARVES 6
#define PETITION_TEMPLE_DWARVES 10
#define PETITION_SHELTER_DWARVES 7
/// The chance each half minute of a petition that could come.
#define PETITION_CHANCE 5
#define PETITION_SHELTER_CHANCE 1
/// The chance that a visitor whose stay is over would rather not go.
#define PETITION_STAY_CHANCE 35

/mob/living/carbon/human
	/// What this citizen performs in the tavern (visitor_kinds()), or null.
	var/performs
	/// TRUE for somebody of another people who lives here for good.
	var/fortress_citizen = FALSE
	var/tmp/next_performance = 0

/datum/fortress_state
	/// Unanswered: list(list("id", "kind", "from", "asked" and, for a visitor, "who")).
	var/list/petitions = list()
	/// Kept to: list(list("kind", "due")).
	var/list/promises = list()
	/// Kind = when it may be asked again.
	var/list/petition_rests = list()
	var/next_petition_id = 1

// ---- asking -----------------------------------------------------------------

/// The open petition of kind, or null. With craft, only that of the guild of it.
/datum/fortress_state/proc/petition_of(kind, craft)
	RETURN_TYPE(/list)
	for(var/list/petition as anything in petitions)
		if(petition["kind"] == kind && (!craft || petition["craft"] == craft))
			return petition

/datum/fortress_state/proc/promise_of(kind, craft)
	RETURN_TYPE(/list)
	for(var/list/promise as anything in promises)
		if(promise["kind"] == kind && (!craft || promise["craft"] == craft))
			return promise

/// TRUE when somebody may ask for kind now.
/datum/fortress_state/proc/petition_may_come(kind)
	return length(petitions) < PETITION_MOST && !petition_of(kind) && !promise_of(kind) && caravan_minutes >= petition_rests[kind]

/// What petition_rests keeps petition under: each guild asks for itself.
/proc/petition_rest_key(list/petition)
	return petition["craft"] ? "[petition["kind"]] [petition["craft"]]" : petition["kind"]

/// TRUE when the guild of craft may ask for a hall now, and feels like it.
/datum/fortress_state/proc/guild_may_ask(craft)
	if(length(petitions) >= PETITION_MOST || petition_of(PETITION_GUILDHALL) || promise_of(PETITION_GUILDHALL, craft))
		return FALSE
	return caravan_minutes >= petition_rests["[PETITION_GUILDHALL] [craft]"] && prob(PETITION_CHANCE)

/// The guild of craft is no more, and wants nothing.
/datum/fortress_state/proc/forget_guild_petitions(craft)
	petitions -= list(petition_of(PETITION_GUILDHALL, craft))
	promises -= list(promise_of(PETITION_GUILDHALL, craft))

/// The building that a petition or promise is about.
/datum/fortress_state/proc/petition_thing(list/petition)
	if(petition["kind"] == PETITION_GUILDHALL)
		var/list/guild = guilds[petition["craft"]]
		return "guildhall for [guild ? guild["name"] : "the [guild_crafts()[petition["craft"]]["who"]]"]"
	return petition["kind"]

/// What a petition asks, in a sentence.
/proc/petition_text(list/petition)
	switch(petition["kind"])
		if(PETITION_RESIDENCY)
			return "[petition["from"]] would like to live here for good, and [findtext(petition["from"], ", a scholar from ") ? "study in the library" : "perform in the tavern"]."
		if(PETITION_SHELTER)
			return "Goblins drove [petition["from"]] and their child from their home. They ask for shelter here, and will work for it."
		if(PETITION_TAVERN)
			return "The dwarves ask for a tavern with a table to sit at, within a year."
		if(PETITION_TEMPLE)
			return "The dwarves ask for a temple worth [TEMPLE_VALUE] or more, within a year."
		if(PETITION_GUILDHALL)
			return "[capitalize(petition["from"])], a guild of [guild_crafts()[petition["craft"]]["who"]], ask for a guildhall worth [GUILDHALL_VALUE] or more, within a year."

/// Puts a petition before the leader. Returns it.
/datum/fortress_state/proc/add_petition(kind, from, mob/who, craft)
	var/list/petition = list("id" = next_petition_id++, "kind" = kind, "from" = from, "asked" = caravan_minutes)
	if(who)
		petition["who"] = WEAKREF(who)
	if(craft)
		petition["craft"] = craft
	petitions += list(petition)
	var/text = petition_text(petition)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && (H.client || ps13_discord_mob_played(H)))
			to_chat(H, span_boldnotice("Petition: [text][can_answer_petitions(H) ? " Answer it on the Petitions page of the Fortress window." : ""]"), type = MESSAGE_TYPE_STORY)
	return petition

/// H's stay is over: it may ask to live here instead. TRUE when it waits for the answer.
/datum/fortress_state/proc/visitor_asks_to_stay(mob/living/carbon/human/H)
	if(H.stat != CONSCIOUS || H.visitor_info["kind"] == "sightseer" || !petition_may_come(PETITION_RESIDENCY) || !prob(PETITION_STAY_CHANCE))
		return FALSE
	add_petition(PETITION_RESIDENCY, "[H.real_name], a [H.visitor_info["kind"]] from [H.visitor_info["civ"]],", H)
	return TRUE

/datum/fortress_state/proc/visitor_waits_for_answer(mob/living/carbon/human/H)
	var/list/petition = petition_of(PETITION_RESIDENCY)
	var/datum/weakref/who = petition?["who"]
	return !!who && who.resolve() == H

/// TRUE when the fortress has a temple as rich as the dwarves ask for.
/datum/fortress_state/proc/has_true_temple()
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind == FORTRESS_TEMPLE && temple_rank(S.location_value()) >= 2)
			return TRUE
	return FALSE

/datum/fortress_state/proc/promise_kept(kind, craft)
	if(kind == PETITION_GUILDHALL)
		return !!guildhall_for(craft)
	return kind == PETITION_TEMPLE ? has_true_temple() : !!fortress_tavern()

// ---- answering --------------------------------------------------------------

/datum/fortress_state/proc/can_answer_petitions(mob/user)
	return is_leader(user) || !leader_alive()

/// Answers the petition with id. Returns what came of it, or null.
/datum/fortress_state/proc/answer_petition(id, accept, answerer)
	var/list/petition
	for(var/list/entry as anything in petitions)
		if(entry["id"] == id)
			petition = entry
	if(!petition)
		return null
	var/kind = petition["kind"]
	petitions -= list(petition)
	petition_rests[petition_rest_key(petition)] = caravan_minutes + PETITION_REST
	var/said = "[answerer] [accept ? "granted" : "refused"] a petition."
	switch(kind)
		if(PETITION_RESIDENCY)
			var/datum/weakref/who = petition["who"]
			var/mob/living/carbon/human/H = who?.resolve()
			if(!H || H.stat == DEAD)
				return null
			if(accept)
				make_citizen(H)
				said = "[H.real_name], a [H.performs], lives here from now on."
			else
				said = "[H.real_name] asked to live here and was turned away."
				visitor_leave(H)
		if(PETITION_SHELTER)
			if(accept)
				if(!shelter_family(petition["from"]))
					return null
				said = "[petition["from"]] and their child found shelter here."
			else
				said = "[petition["from"]] asked for shelter and were turned away."
				give_fortress_thought("petition", /datum/mood_event/petition_refused)
		else
			var/thing = petition_thing(petition)
			var/craft = petition["craft"]
			if(accept)
				var/list/promise = list("kind" = kind, "due" = caravan_minutes + PROMISE_MINUTES)
				if(craft)
					promise["craft"] = craft
				promises += list(promise)
				said = "[answerer] promised [craft ? "" : "the dwarves "]a [thing] within a year."
			else
				said = "[answerer] refused [craft ? "" : "the dwarves "]a [thing]."
				give_fortress_thought("petition", /datum/mood_event/petition_refused/building, craft ? "guildhall" : thing, craft)
	add_chronicle(said)
	tell_dwarves(span_boldnotice(said))
	return said

/// Everybody grown in the fortress has a thought, or with craft only those of that craft.
/datum/fortress_state/proc/give_fortress_thought(category, event_type, arg, craft)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && !H.is_child() && (!craft || craft_of(H) == craft))
			SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, category, event_type, null, null, arg)

/// The visitor H lives here from now on.
/datum/fortress_state/proc/make_citizen(mob/living/carbon/human/H)
	visitors -= H
	H.performs = H.visitor_info["kind"]
	H.visitor_info = null
	H.fortress_profession = capitalize(H.performs)
	H.fortress_wave = "visitors"
	H.fortress_citizen = !isdwarf(H)
	GLOB.dwarf_list |= H
	SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "petition", /datum/mood_event/petition_granted)
	if(dwarf_ai_allowed(H))
		dwarf_ai_take(H)
	else
		dwarf_ai_release(H)

/// The family called from comes to the map edge. TRUE when it arrived.
/datum/fortress_state/proc/shelter_family(from)
	var/turf/arrival = hidden_arrival()
	if(!arrival)
		return FALSE
	var/list/names = splittext(from, " and ")
	var/list/spots = fortress_arrival_spots(arrival)
	var/list/couple = list()
	for(var/gender in list(FEMALE, MALE))
		var/profession = pick(home_migrant_professions())
		var/list/skills = list()
		skills[home_migrant_professions()[profession]] = SKILL_LEVEL_NOVICE
		var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = names[length(couple) + 1], "profession" = profession, "skills" = skills, "wave" = "shelter-[world.time]"), fortress_take_spot(spots, arrival))
		H.become_gender(gender)
		SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "petition", /datum/mood_event/petition_granted)
		if(dwarf_ai_allowed(H))
			dwarf_ai_take(H)
		couple += H
	settle_family(couple[1], couple[2], fortress_take_spot(spots, arrival))
	return TRUE

// ---- every half minute ------------------------------------------------------

/// A leader that a player is in now, or null.
/datum/fortress_state/proc/played_leader()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && (H.client || ps13_discord_mob_played(H)) && is_leader(H))
			return H

/datum/fortress_state/proc/check_petitions()
	if(!anyone_playing())
		return
	for(var/list/promise as anything in promises.Copy())
		var/kind = promise["kind"]
		var/craft = promise["craft"]
		var/thing = petition_thing(promise)
		if(promise_kept(kind, craft))
			promises -= list(promise)
			var/text = craft ? "The fortress has the promised [thing]." : "The dwarves have the [thing] they were promised."
			add_chronicle(text)
			tell_dwarves(span_boldnotice(text))
			give_fortress_thought("petition", /datum/mood_event/petition_granted/building, craft ? "guildhall" : thing, craft)
		else if(caravan_minutes >= promise["due"])
			promises -= list(promise)
			var/text = craft ? "A [thing] was promised, and a year later there is none." : "The dwarves were promised a [thing], and a year later there is none."
			add_chronicle(text)
			tell_dwarves(span_boldwarning(text))
			give_fortress_thought("petition", /datum/mood_event/promise_broken, craft ? "guildhall" : thing, craft)
	for(var/list/petition as anything in petitions.Copy())
		if(petition["kind"] == PETITION_RESIDENCY)
			var/datum/weakref/who = petition["who"]
			var/mob/living/asker = who?.resolve()
			if(!asker || asker.stat == DEAD)
				petitions -= list(petition)
				continue
		if(caravan_minutes >= petition["asked"] + PETITION_LASTS)
			lapse_petition(petition)
		else if(caravan_minutes >= petition["asked"] + PETITION_MAYOR_WAITS)
			mayor_answers(petition)
	if(siege)
		return
	if(petition_may_come(PETITION_TAVERN) && population() >= PETITION_TAVERN_DWARVES && !fortress_tavern() && prob(PETITION_CHANCE))
		add_petition(PETITION_TAVERN, "the dwarves")
		return
	if(petition_may_come(PETITION_TEMPLE) && population() >= PETITION_TEMPLE_DWARVES && !has_true_temple() && prob(PETITION_CHANCE))
		add_petition(PETITION_TEMPLE, "the dwarves")
		return
	if(petition_may_come(PETITION_SHELTER) && population() >= PETITION_SHELTER_DWARVES && count_children() < children_cap() && prob(PETITION_SHELTER_CHANCE))
		add_petition(PETITION_SHELTER, "[dwarf_name()] and [dwarf_name()]")

/// A mayor nobody plays answers petition, unless a player leads the fortress now.
/datum/fortress_state/proc/mayor_answers(list/petition)
	var/mob/living/mayor = position_holder(FORTRESS_POSITION_MAYOR)
	if(!mayor || mayor.stat != CONSCIOUS || !fortress_position_is_npc(mayor) || played_leader())
		return FALSE
	if(!(petition["kind"] in list(PETITION_RESIDENCY, PETITION_SHELTER)))
		return FALSE
	return !!answer_petition(petition["id"], TRUE, mayor.real_name)

/// Nobody answered in time.
/datum/fortress_state/proc/lapse_petition(list/petition)
	petitions -= list(petition)
	petition_rests[petition_rest_key(petition)] = caravan_minutes + PETITION_REST
	if(petition["kind"] == PETITION_RESIDENCY)
		var/datum/weakref/who = petition["who"]
		var/mob/living/carbon/human/H = who?.resolve()
		if(H)
			visitor_leave(H)
	else if(petition["kind"] == PETITION_SHELTER)
		add_chronicle("[petition["from"]] asked for shelter, had no answer and went elsewhere.")

/// Citizens who are performers perform when they are in the tavern in company.
/datum/fortress_state/proc/check_performers()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(!H.performs || H.stat != CONSCIOUS || world.time < H.next_performance || !dwarf_ai_running(H))
			continue
		if(visitor_perform(H, H.performs))
			H.next_performance = world.time + 2 MINUTES

// ---- saving -----------------------------------------------------------------

/datum/fortress_state/proc/petitions_save_record(list/record)
	var/list/kept = list()
	for(var/list/petition as anything in petitions)
		if(!petition["who"])
			kept += list(petition)
	record["petitions"] = list("open" = kept, "promises" = promises, "rests" = petition_rests, "next_id" = next_petition_id)

/datum/fortress_state/proc/petitions_load_record(list/record)
	petitions = list()
	promises = list()
	petition_rests = list()
	var/list/saved = record["petitions"]
	if(!islist(saved))
		return
	for(var/list/petition in saved["open"])
		if(!isnum(petition["id"]) || !isnum(petition["asked"]))
			continue
		var/list/loaded = list("id" = petition["id"], "kind" = petition["kind"], "from" = "[petition["from"]]", "asked" = petition["asked"])
		if(petition["kind"] == PETITION_GUILDHALL && guild_crafts()[petition["craft"]])
			loaded["craft"] = petition["craft"]
		else if(!(petition["kind"] in list(PETITION_SHELTER, PETITION_TAVERN, PETITION_TEMPLE)))
			continue
		petitions += list(loaded)
	for(var/list/promise in saved["promises"])
		if(!isnum(promise["due"]))
			continue
		var/list/loaded = list("kind" = promise["kind"], "due" = promise["due"])
		if(promise["kind"] == PETITION_GUILDHALL && guild_crafts()[promise["craft"]])
			loaded["craft"] = promise["craft"]
		else if(!(promise["kind"] in list(PETITION_TAVERN, PETITION_TEMPLE)))
			continue
		promises += list(loaded)
	for(var/kind in saved["rests"])
		if(isnum(saved["rests"][kind]))
			petition_rests[kind] = saved["rests"][kind]
	if(isnum(saved["next_id"]))
		next_petition_id = saved["next_id"]

// ---- the page in the Fortress window ----------------------------------------

/// So many minutes of play, in words.
/proc/play_minutes_text(minutes)
	return DisplayTimeText(max(CEILING(minutes, 1), 1) MINUTES)

/datum/fortress_state/proc/promise_text(list/promise)
	switch(promise["kind"])
		if(PETITION_GUILDHALL)
			return "A [petition_thing(promise)], worth [GUILDHALL_VALUE] or more"
		if(PETITION_TEMPLE)
			return "A temple worth [TEMPLE_VALUE] or more"
	return "A tavern with a table to sit at"

/datum/fortress_page/petitions
	id = "petitions"

/datum/fortress_page/petitions/page_data(datum/fortress_window/window, mob/living/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/open = list()
	for(var/list/petition as anything in fort.petitions)
		open += list(list(
			"id" = petition["id"],
			"kind" = petition["kind"],
			"text" = petition_text(petition),
			"left" = play_minutes_text(petition["asked"] + PETITION_LASTS - fort.caravan_minutes),
		))
	var/list/promised = list()
	for(var/list/promise as anything in fort.promises)
		promised += list(list(
			"kind" = promise["kind"],
			"text" = fort.promise_text(promise),
			"left" = play_minutes_text(promise["due"] - fort.caravan_minutes),
		))
	return list("petitions" = open, "promises" = promised, "can_answer" = !!fort.can_answer_petitions(user))

/datum/fortress_page/petitions/page_act(datum/fortress_window/window, mob/living/carbon/human/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	var/datum/fortress_state/fort = GLOB.fortress
	if(action != "answer_petition" || !fort.can_answer_petitions(user))
		return FALSE
	var/said = fort.answer_petition(text2num("[params["id"]]"), !!text2num("[params["accept"]]"), user.real_name)
	if(!said)
		window.tell(user, "Nobody waits for that answer any more.", FALSE)
		return TRUE
	window.tell(user, said, quiet = TRUE)
	return TRUE

/mob/living/carbon/human/verb/fortress_petitions()
	set name = "Petitions"
	set category = "Fortress"
	set desc = "See what people ask of the fortress, and what it has promised."
	open_fortress_window(src, "petitions")

/datum/mood_event/petition_granted
	description = span_nicegreen("They let me live here.\n")
	mood_change = 5
	timeout = 30 MINUTES

/datum/mood_event/petition_granted/building/add_effects(thing)
	description = span_nicegreen("We have the [thing || "place"] we asked for.\n")

/datum/mood_event/petition_refused
	description = span_warning("We turned away a family in need.\n")
	mood_change = -2
	timeout = 20 MINUTES

/datum/mood_event/petition_refused/building/add_effects(thing)
	description = span_warning("We asked for a [thing || "place"] and were refused.\n")

/datum/mood_event/promise_broken
	mood_change = -4
	timeout = 30 MINUTES

/datum/mood_event/promise_broken/add_effects(thing)
	description = span_warning("We were promised a [thing || "place"] that was never built.\n")

#undef PETITION_RESIDENCY
#undef PETITION_SHELTER
#undef PETITION_TAVERN
#undef PETITION_TEMPLE
#undef PETITION_GUILDHALL
#undef PETITION_LASTS
#undef PETITION_MAYOR_WAITS
#undef PETITION_REST
#undef PROMISE_MINUTES
#undef PETITION_MOST
#undef PETITION_TAVERN_DWARVES
#undef PETITION_TEMPLE_DWARVES
#undef PETITION_SHELTER_DWARVES
#undef PETITION_CHANCE
#undef PETITION_SHELTER_CHANCE
#undef PETITION_STAY_CHANCE

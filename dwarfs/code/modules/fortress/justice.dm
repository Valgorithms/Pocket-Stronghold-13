// Justice (audit row "Justice"), after Dwarf Fortress's justice screen.
//
// Every dwarf can open Justice (IC tab) to see the fortress's cases and report a
// crime: what happened, who did it and to whom. A dwarf killed by another dwarf opens
// a murder case by itself, naming the killer, with the dwarves who saw it as
// witnesses.
//
// The sheriff (a position from hamlet, appointed by the leader) judges cases: convicts
// one of a case's suspects or dismisses it. With no sheriff the fortress's leader
// judges. A conviction gives a sentence in minutes by the crime. The convict serves
// it chained to a restraint, built from a blueprint; time only counts while chained.
// Nobody but the sheriff or the leader can free a dwarf with time left to serve, and
// the restraint lets the convict go when the sentence is over.
//
// Cases older than a year of play are cold. Cases and sentences are saved with the
// fortress.

#define JUSTICE_REPORT_COOLDOWN (2 MINUTES)
#define JUSTICE_MAX_OPEN 20
#define JUSTICE_MAX_DETAILS 200
#define JUSTICE_MAX_CLOSED 30

/// Crime name to sentence minutes.
/proc/justice_crimes()
	var/static/list/crimes = list(
		"murder" = 20,
		"assault" = 10,
		"theft" = 8,
		"vandalism" = 5,
		"disobeying a noble" = 5)
	return crimes

/datum/justice_case
	var/id
	var/crime
	var/details
	var/victim
	/// Suspect key to name.
	var/list/suspects = list()
	/// Witness names.
	var/list/witnesses = list()
	var/date
	/// caravan_minutes when it was opened, for cold cases.
	var/opened_at = 0
	var/closed = FALSE
	/// What came of it, once closed.
	var/outcome

/datum/fortress_state
	/// Case id to /datum/justice_case.
	var/list/justice_cases = list()
	var/next_case_id = 1
	/// Convict key to sentence minutes still to serve.
	var/list/sentences = list()
	/// Convict key to name, for the convicts list.
	var/list/convict_names = list()
	/// Reporter key to world.time of their last report. Not saved.
	var/list/last_reports = list()
	var/justice_registered = FALSE

/// Who judges: the sheriff, or the leader when there is none.
/datum/fortress_state/proc/is_judge(mob/M)
	if(!M)
		return FALSE
	if(position_holder(FORTRESS_POSITION_SHERIFF))
		return holds_position(M, FORTRESS_POSITION_SHERIFF)
	return is_leader(M)

/datum/fortress_state/proc/open_case_count()
	. = 0
	for(var/id in justice_cases)
		var/datum/justice_case/C = justice_cases[id]
		if(!C.closed)
			.++

/datum/fortress_state/proc/open_case(crime, victim, list/suspects, list/witnesses, details)
	if(!(crime in justice_crimes()))
		return null
	var/datum/justice_case/C = new
	C.id = "[next_case_id++]"
	C.crime = crime
	C.victim = victim
	C.details = details
	C.suspects = suspects ? suspects.Copy() : list()
	C.witnesses = witnesses ? witnesses.Copy() : list()
	C.date = date_text()
	C.opened_at = caravan_minutes
	justice_cases[C.id] = C
	var/mob/judge = position_holder(FORTRESS_POSITION_SHERIFF)
	if(judge)
		to_chat(judge, span_notice("A new case of [crime] has been opened. Open Justice to judge it."))
	return C

/// A dwarf reports a crime. suspect may be null for an unknown culprit.
/datum/fortress_state/proc/report_crime(mob/living/reporter, crime, mob/living/suspect, victim, details)
	if(!reporter || reporter.stat == DEAD)
		return null
	var/key = fortress_member_key(reporter)
	if(isnum(last_reports[key]) && world.time < last_reports[key] + JUSTICE_REPORT_COOLDOWN)
		to_chat(reporter, span_warning("You reported a crime only a moment ago."))
		return null
	if(open_case_count() >= JUSTICE_MAX_OPEN)
		to_chat(reporter, span_warning("There are too many open cases. The sheriff must deal with some first."))
		return null
	if(suspect == reporter)
		to_chat(reporter, span_warning("You cannot report yourself."))
		return null
	var/list/suspects = list()
	if(suspect)
		suspects[fortress_member_key(suspect)] = suspect.real_name
	details = copytext(trim(sanitize("[details]")), 1, JUSTICE_MAX_DETAILS)
	victim = copytext(trim(sanitize("[victim]")), 1, 64)
	var/datum/justice_case/C = open_case(crime, victim, suspects, list(reporter.real_name), details)
	if(!C)
		return null
	last_reports[key] = world.time
	to_chat(reporter, span_notice("You report the [crime]."))
	log_game("[key_name(reporter)] reported [crime] by [suspect ? key_name(suspect) : "an unknown dwarf"]: [details]")
	return C

/// A dwarf killed by another dwarf opens a murder case.
/datum/fortress_state/proc/on_mob_death(datum/source, mob/living/dead, gibbed)
	SIGNAL_HANDLER
	if(!(dead in GLOB.dwarf_list) || !dead.lastattacker)
		return
	var/mob/living/killer
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H != dead && H.stat != DEAD && H.real_name == dead.lastattacker)
			killer = H
			break
	if(!killer)
		return
	var/list/witnesses = list()
	for(var/mob/living/carbon/human/H in viewers(7, get_turf(dead)))
		if(H != killer && H != dead && H.stat == CONSCIOUS && (H in GLOB.dwarf_list))
			witnesses += H.real_name
	var/list/suspects = list()
	suspects[fortress_member_key(killer)] = killer.real_name
	open_case("murder", dead.real_name, suspects, witnesses, "[dead.real_name] was killed by [killer.real_name].")

/// Listens for deaths once the fortress runs.
/datum/fortress_state/proc/check_justice()
	if(!justice_registered)
		justice_registered = TRUE
		RegisterSignal(SSdcs, COMSIG_GLOB_MOB_DEATH, PROC_REF(on_mob_death))
	serve_sentences()

/// The judge convicts one of a case's suspects.
/datum/fortress_state/proc/convict(mob/judge, case_id, suspect_key)
	var/datum/justice_case/C = justice_cases["[case_id]"]
	if(!C || C.closed || !is_judge(judge) || !(suspect_key in C.suspects))
		return FALSE
	if(suspect_key == fortress_member_key(judge))
		to_chat(judge, span_warning("You cannot judge your own case."))
		return FALSE
	var/name = C.suspects[suspect_key]
	var/minutes = justice_crimes()[C.crime]
	sentences[suspect_key] = (sentences[suspect_key] || 0) + minutes
	convict_names[suspect_key] = name
	C.closed = TRUE
	C.outcome = "[name] was convicted by [judge.real_name] and sentenced to [minutes] minutes in chains."
	var/text = "[name] was convicted of [C.crime] and sentenced to [minutes] minutes in chains."
	add_chronicle(text)
	tell_dwarves(span_notice(text))
	var/mob/living/convict = dwarf_by_key(suspect_key)
	if(convict)
		SEND_SIGNAL(convict, COMSIG_ADD_MOOD_EVENT, "convicted", /datum/mood_event/convicted)
		to_chat(convict, span_userdanger("You have been convicted of [C.crime]. Serve [minutes] minutes chained to a restraint."))
	trim_closed_cases()
	return TRUE

/datum/fortress_state/proc/dismiss_case(mob/judge, case_id)
	var/datum/justice_case/C = justice_cases["[case_id]"]
	if(!C || C.closed || !is_judge(judge))
		return FALSE
	C.closed = TRUE
	C.outcome = "Dismissed by [judge.real_name]."
	trim_closed_cases()
	return TRUE

/// Keeps only the newest closed cases.
/datum/fortress_state/proc/trim_closed_cases()
	var/list/closed_ids = list()
	for(var/id in justice_cases)
		var/datum/justice_case/C = justice_cases[id]
		if(C.closed)
			closed_ids += id
	while(length(closed_ids) > JUSTICE_MAX_CLOSED)
		justice_cases -= closed_ids[1]
		closed_ids.Cut(1, 2)

/datum/fortress_state/proc/sentence_left(mob/living/M)
	return M ? (sentences[fortress_member_key(M)] || 0) : 0

/// Every half minute: convicts chained to a restraint serve their time.
/datum/fortress_state/proc/serve_sentences()
	for(var/obj/structure/restraint/R in GLOB.restraints)
		for(var/mob/living/M in R.buckled_mobs)
			var/key = fortress_member_key(M)
			if(!sentences[key] || M.stat == DEAD)
				continue
			sentences[key] = max(sentences[key] - 0.5, 0)
			if(sentences[key] > 0)
				continue
			sentences -= key
			R.unbuckle_mob(M, TRUE)
			to_chat(M, span_boldnotice("You have served your sentence and are free to go."))
			add_chronicle("[M.real_name] served their sentence.")

// ---- saving ------------------------------------------------------------------

/datum/fortress_state/proc/justice_save_record(list/record)
	var/list/cases = list()
	for(var/id in justice_cases)
		var/datum/justice_case/C = justice_cases[id]
		cases += list(list("id" = C.id, "crime" = C.crime, "details" = C.details, "victim" = C.victim, "suspects" = C.suspects.Copy(), "witnesses" = C.witnesses.Copy(), "date" = C.date, "opened_at" = C.opened_at, "closed" = C.closed, "outcome" = C.outcome))
	record["justice_cases"] = cases
	record["next_case_id"] = next_case_id
	record["sentences"] = sentences.Copy()
	record["convict_names"] = convict_names.Copy()
	return record

/datum/fortress_state/proc/justice_load_record(list/record)
	justice_cases = list()
	for(var/list/entry in record["justice_cases"])
		if(!istext(entry["crime"]) || !(entry["crime"] in justice_crimes()))
			continue
		var/datum/justice_case/C = new
		C.id = "[entry["id"]]"
		C.crime = entry["crime"]
		C.details = istext(entry["details"]) ? entry["details"] : ""
		C.victim = istext(entry["victim"]) ? entry["victim"] : ""
		var/list/suspects = entry["suspects"]
		if(islist(suspects))
			for(var/key in suspects)
				if(istext(key) && istext(suspects[key]))
					C.suspects[key] = suspects[key]
		for(var/name in entry["witnesses"])
			if(istext(name))
				C.witnesses += name
		C.date = istext(entry["date"]) ? entry["date"] : ""
		C.opened_at = isnum(entry["opened_at"]) ? entry["opened_at"] : 0
		C.closed = !!entry["closed"]
		C.outcome = istext(entry["outcome"]) ? entry["outcome"] : null
		justice_cases[C.id] = C
	if(isnum(record["next_case_id"]))
		next_case_id = max(record["next_case_id"], 1)
	sentences = list()
	var/list/saved = record["sentences"]
	if(islist(saved))
		for(var/key in saved)
			if(istext(key) && isnum(saved[key]) && saved[key] > 0)
				sentences[key] = saved[key]
	convict_names = list()
	saved = record["convict_names"]
	if(islist(saved))
		for(var/key in saved)
			if(istext(key) && istext(saved[key]))
				convict_names[key] = saved[key]

// ---- the window --------------------------------------------------------------

/mob/living/carbon/human/verb/fortress_justice()
	set name = "Justice"
	set category = "IC"
	set desc = "See the fortress's cases and report a crime."
	GLOB.justice_panel.ui_interact(src)

GLOBAL_DATUM_INIT(justice_panel, /datum/justice_panel, new)

/datum/justice_panel

/datum/justice_panel/ui_state(mob/user)
	return GLOB.conscious_state

/datum/justice_panel/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_Justice", "Justice")
		ui.open()
		ui.set_autoupdate(TRUE)

/datum/justice_panel/ui_data(mob/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/judge = fort.is_judge(user)
	var/list/data = list()
	var/list/cases = list()
	for(var/id in fort.justice_cases)
		var/datum/justice_case/C = fort.justice_cases[id]
		var/list/suspects = list()
		for(var/key in C.suspects)
			suspects += list(list("key" = key, "name" = C.suspects[key]))
		cases += list(list(
			"id" = C.id,
			"crime" = C.crime,
			"details" = C.details,
			"victim" = C.victim,
			"suspects" = suspects,
			"witnesses" = C.witnesses,
			"date" = C.date,
			"closed" = C.closed,
			"cold" = !C.closed && fort.caravan_minutes - C.opened_at >= CARAVAN_YEAR_MINUTES,
			"outcome" = C.outcome))
	data["cases"] = cases
	var/list/convicts = list()
	for(var/key in fort.sentences)
		var/mob/living/M = fort.dwarf_by_key(key)
		convicts += list(list("name" = fort.convict_names[key] || "someone", "left" = fort.sentences[key], "chained" = !!(M && istype(M.buckled, /obj/structure/restraint))))
	data["convicts"] = convicts
	data["judge"] = judge
	var/mob/sheriff = fort.position_holder(FORTRESS_POSITION_SHERIFF)
	data["sheriff"] = sheriff ? sheriff.real_name : null
	data["crimes"] = justice_crimes()
	var/list/dwarves = list()
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != DEAD && H != user)
			dwarves += H.real_name
	data["dwarves"] = sort_list(dwarves)
	data["max_details"] = JUSTICE_MAX_DETAILS
	return data

/datum/justice_panel/ui_act(action, params)
	. = ..()
	if(.)
		return
	var/mob/living/user = usr
	var/datum/fortress_state/fort = GLOB.fortress
	switch(action)
		if("report")
			var/mob/living/suspect
			var/suspect_name = params["suspect"]
			if(suspect_name)
				for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
					if(H.stat != DEAD && H.real_name == suspect_name)
						suspect = H
						break
			return !!fort.report_crime(user, "[params["crime"]]", suspect, params["victim"], params["details"])
		if("convict")
			return fort.convict(user, params["id"], "[params["key"]]")
		if("dismiss")
			return fort.dismiss_case(user, params["id"])

// ---- the restraint -----------------------------------------------------------

GLOBAL_LIST_EMPTY(restraints)

/obj/structure/restraint
	name = "restraint"
	desc = "Chains fixed to the floor. Convicts serve their sentence chained here."
	icon = 'icons/obj/items_and_weapons.dmi'
	icon_state = "handcuff"
	anchored = TRUE
	density = FALSE
	can_buckle = TRUE
	buckle_lying = 0
	max_integrity = 300

/obj/structure/restraint/Initialize(mapload)
	. = ..()
	GLOB.restraints += src

/obj/structure/restraint/Destroy()
	GLOB.restraints -= src
	return ..()

/obj/structure/restraint/examine(mob/user)
	. = ..()
	for(var/mob/living/M in buckled_mobs)
		var/left = GLOB.fortress.sentence_left(M)
		if(left)
			. += span_notice("[M] has [left] minutes left to serve.")

/obj/structure/restraint/user_unbuckle_mob(mob/living/buckled_mob, mob/user)
	var/datum/fortress_state/fort = GLOB.fortress
	if(fort.sentence_left(buckled_mob) && !fort.is_judge(user) && !fort.is_leader(user))
		to_chat(user, span_warning("[buckled_mob] has time left to serve. Only the sheriff can free [buckled_mob.p_them()]."))
		return null
	return ..()

/obj/structure/blueprint/restraint
	name = "restraint blueprint"
	desc = "Chains for holding convicts while they serve their sentence."
	target_structure = /obj/structure/restraint
	reqs = list(/obj/item/ingot=2)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 30

/datum/mood_event/convicted
	description = span_boldwarning("I was convicted of a crime.\n")
	mood_change = -6
	timeout = 20 MINUTES

#undef JUSTICE_REPORT_COOLDOWN
#undef JUSTICE_MAX_OPEN
#undef JUSTICE_MAX_DETAILS
#undef JUSTICE_MAX_CLOSED

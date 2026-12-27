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
// Interrogation (after DF's Justice and Intrigue): the judge or a fortress guard
// questions a dwarf. The interviewer's social skill against the target's decides
// whether the target talks. A target who talks gives a statement: a confession of a
// crime they are a suspect in, or what they know of a villainous plot (other members,
// under their aliases). Statements are evidence, never a verdict: the case stays
// open for the judge. Intelligence gathered makes leads: who to watch and who to
// question next.
//
// Villains belong to plots; a villain corrupts a resident through the same social
// contest, and members may go by aliases (pseudonyms). A lead or a statement's name
// resolves both the real name and the aliases to the one creature.
//
// The fortress guard is a list of dwarves the judge appoints; cases are assigned to
// guards (the guard who interrogates keeps the case), and the guard tab lists the
// cases each guard holds and the restraints built against the recommended one in
// ten dwarves.
//
// Cases older than a year of play are cold. Cases, sentences, guards, statements,
// leads, plots and aliases are saved with the fortress.

#define JUSTICE_REPORT_COOLDOWN (2 MINUTES)
#define JUSTICE_INTERROGATE_COOLDOWN (30 SECONDS)
#define JUSTICE_MAX_OPEN 20
#define JUSTICE_MAX_DETAILS 200
#define JUSTICE_MAX_CLOSED 30
#define JUSTICE_MAX_STATEMENTS 60
#define JUSTICE_MAX_LEADS 60
#define JUSTICE_MAX_PLOTS 10
/// The fortress guard wants about one restraint for every ten dwarves.
#define JUSTICE_GUARD_RATIO 0.1
/// The spread of the social contest's roll, either side of the social skill.
#define JUSTICE_SOCIAL_ROLL 50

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
	/// The guard holding the case, or null.
	var/guard_key
	var/guard_name
	/// Statements recorded for the case, oldest first.
	var/list/datum/justice_statement/statements = list()

/// What a dwarf told an interrogator.
/datum/justice_statement
	var/speaker_key
	var/speaker_name
	var/interrogator_name
	/// The case the interrogation was made under, or null.
	var/case_id
	/// "confession", "plot" or "nothing".
	var/topic = "nothing"
	var/text
	var/date

/// A name to watch or question next, drawn from a statement.
/datum/justice_lead
	/// "watch" or "question".
	var/kind = "question"
	var/name
	/// The creature's key when the name resolved, or null.
	var/key
	var/text
	var/case_id
	var/date

/// A villainous plot: its members and what it is up to.
/datum/justice_plot
	var/name
	var/goal
	/// TRUE once an interrogation has turned up the plot.
	var/known = FALSE
	/// Member key to real name.
	var/list/members = list()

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
	/// Fortress guard member key to name.
	var/list/justice_guards = list()
	/// Statements from interrogations, oldest first.
	var/list/datum/justice_statement/justice_statements = list()
	/// Leads from statements, oldest first.
	var/list/datum/justice_lead/justice_leads = list()
	/// Villainous plots.
	var/list/datum/justice_plot/justice_plots = list()
	/// Pseudonym to member key.
	var/list/justice_aliases = list()

/// Who judges: the sheriff, or the leader when there is none or the sheriff is an AI dwarf.
/datum/fortress_state/proc/is_judge(mob/M)
	if(!M)
		return FALSE
	var/mob/living/sheriff = position_holder(FORTRESS_POSITION_SHERIFF)
	if(sheriff)
		if(holds_position(M, FORTRESS_POSITION_SHERIFF))
			return TRUE
		return fortress_position_is_npc(sheriff) && is_leader(M)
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
	details = copytext(trim(strip_html_simple("[details]", JUSTICE_MAX_DETAILS)), 1, JUSTICE_MAX_DETAILS)
	victim = copytext(trim(strip_html_simple("[victim]", 64)), 1, 64)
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
		if(H != killer && H != dead && H.stat == CONSCIOUS && (H in GLOB.dwarf_list) && same_storey(H, dead))
			witnesses += H.real_name
	var/list/suspects = list()
	suspects[fortress_member_key(killer)] = killer.real_name
	open_case("murder", dead.real_name, suspects, witnesses, "[dead.real_name] was killed by [killer.real_name].")

/// Listens for deaths once the fortress runs.
/datum/fortress_state/proc/check_justice()
	if(!justice_registered)
		justice_registered = TRUE
		listen_for_deaths()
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
		var/old_id = closed_ids[1]
		var/datum/justice_case/old_case = justice_cases[old_id]
		justice_cases -= old_id
		if(old_case)
			QDEL_LIST(old_case.statements)
			qdel(old_case)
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

// ---- interrogation and intrigue ----------------------------------------------

/// A creature's social skill in the contest: the mean of its confidence and its
/// gregariousness, 0-100.
/datum/fortress_state/proc/social_skill(mob/living/carbon/human/H)
	if(!H)
		return 0
	var/datum/personality_profile/P = H.ensure_personality()
	var/confidence = P.get_facet(FACET_CONFIDENCE)
	var/gregariousness = P.get_facet(FACET_GREGARIOUSNESS)
	return round(((isnull(confidence) ? 50 : confidence) + (isnull(gregariousness) ? 50 : gregariousness)) / 2)

/// The social contest: the actor's social skill and a roll against the target's.
/// Returns TRUE when the actor wins and brings the target round.
/datum/fortress_state/proc/social_contest(mob/living/carbon/human/actor, mob/living/carbon/human/target)
	if(!actor || !target)
		return FALSE
	var/actor_score = social_skill(actor) + rand(0, JUSTICE_SOCIAL_ROLL)
	var/target_score = social_skill(target) + rand(0, JUSTICE_SOCIAL_ROLL)
	return actor_score > target_score

/datum/fortress_state/proc/is_guard(mob/M)
	return M && istext(justice_guards[fortress_member_key(M)])

/// TRUE when M may interrogate: the judge or a fortress guard.
/datum/fortress_state/proc/can_interrogate(mob/M)
	return is_judge(M) || is_guard(M)

/// Appoints a dwarf to the fortress guard (judge only), or removes them when on
/// is FALSE. Returns TRUE when the guard list changed.
/datum/fortress_state/proc/set_guard(mob/judge, mob/living/carbon/human/H, on = TRUE)
	if(!is_judge(judge) || !H || (on && H.stat == DEAD))
		return FALSE
	var/key = fortress_member_key(H)
	if(on)
		if(justice_guards[key])
			return FALSE
		justice_guards[key] = H.real_name
		to_chat(H, span_boldnotice("You are now one of the fortress's guards. Question suspects in Justice (IC tab)."))
		add_chronicle("[H.real_name] joined the fortress guard.")
		return TRUE
	if(!justice_guards[key])
		return FALSE
	justice_guards -= key
	return TRUE

/// Removes a fortress guard by member key (judge only), including dead or missing dwarves.
/datum/fortress_state/proc/remove_guard_by_key(mob/judge, key)
	if(!is_judge(judge) || !istext(key) || !justice_guards[key])
		return FALSE
	justice_guards -= key
	return TRUE

/// Gives a case to a guard, or takes it off their hands with a null guard_key.
/datum/fortress_state/proc/assign_guard(mob/judge, case_id, guard_key)
	var/datum/justice_case/C = justice_cases["[case_id]"]
	if(!C || !is_judge(judge))
		return FALSE
	if(!guard_key)
		C.guard_key = null
		C.guard_name = null
		return TRUE
	if(!istext(justice_guards[guard_key]))
		return FALSE
	C.guard_key = guard_key
	C.guard_name = justice_guards[guard_key]
	return TRUE

/// Guard key to the cases they hold, for the guard tab.
/datum/fortress_state/proc/guard_cases()
	var/list/by_guard = list()
	for(var/key in justice_guards)
		by_guard[key] = list()
	for(var/id in justice_cases)
		var/datum/justice_case/C = justice_cases[id]
		if(C.guard_key && by_guard[C.guard_key])
			by_guard[C.guard_key] += C
	return by_guard

/// How many restraints the guard wants for the fortress's population.
/datum/fortress_state/proc/restraints_wanted()
	var/population = 0
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != DEAD)
			population++
	return round(population * JUSTICE_GUARD_RATIO)

/// Starts a villainous plot. Returns it, or null when the name is blank.
/datum/fortress_state/proc/found_plot(name, goal)
	RETURN_TYPE(/datum/justice_plot)
	name = copytext(trim(strip_html_simple("[name]", 64)), 1, 64)
	if(!name)
		return null
	var/datum/justice_plot/P = new
	P.name = name
	P.goal = copytext(trim(strip_html_simple("[goal]", JUSTICE_MAX_DETAILS)), 1, JUSTICE_MAX_DETAILS)
	justice_plots += P
	while(length(justice_plots) > JUSTICE_MAX_PLOTS)
		justice_plots.Cut(1, 2)
	return P

/// Enrols a dwarf in a plot, under an alias (pseudonym) if one is given.
/datum/fortress_state/proc/plot_add_member(datum/justice_plot/P, mob/living/carbon/human/H, alias)
	if(!P || !H)
		return FALSE
	var/key = fortress_member_key(H)
	if(P.members[key])
		return FALSE
	P.members[key] = H.real_name
	if(istext(alias) && alias)
		add_alias(H, alias)
	return TRUE

/// Registers an alias (pseudonym) for a creature. Returns the cleaned alias or null.
/datum/fortress_state/proc/add_alias(mob/living/carbon/human/H, alias)
	alias = copytext(trim(strip_html_simple("[alias]", 64)), 1, 64)
	if(!H || !alias)
		return null
	justice_aliases[alias] = fortress_member_key(H)
	return alias

/// A plot member's name as they are known by the plot: their first alias, or their
/// real name when they have none.
/datum/fortress_state/proc/plot_member_name(datum/justice_plot/P, key)
	for(var/alias in justice_aliases)
		if(justice_aliases[alias] == key)
			return alias
	return P.members[key]

/// Resolves a real name or an alias to the creature's member key, or null.
/datum/fortress_state/proc/resolve_name_key(name)
	if(!istext(name) || !name)
		return null
	if(istext(justice_aliases[name]))
		return justice_aliases[name]
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.real_name == name)
			return fortress_member_key(H)
	return null

/// A villain tries to corrupt a resident through the social contest. On a win the
/// resident joins the plot. Returns TRUE when the resident is corrupted.
/datum/fortress_state/proc/corrupt_resident(datum/justice_plot/P, mob/living/carbon/human/villain, mob/living/carbon/human/target)
	if(!P || !villain || !target || target == villain || target.stat == DEAD)
		return FALSE
	if(!(fortress_member_key(villain) in P.members) || (fortress_member_key(target) in P.members))
		return FALSE
	if(!social_contest(villain, target))
		return FALSE
	P.members[fortress_member_key(target)] = target.real_name
	to_chat(villain, span_notice("You brought [target.real_name] into [P.name]."))
	return TRUE

/datum/fortress_state/proc/add_lead(kind, name, text, case_id)
	RETURN_TYPE(/datum/justice_lead)
	var/datum/justice_lead/L = new
	L.kind = kind
	L.name = name
	L.key = resolve_name_key(name)
	L.text = text
	L.case_id = case_id
	L.date = date_text()
	justice_leads += L
	while(length(justice_leads) > JUSTICE_MAX_LEADS)
		justice_leads.Cut(1, 2)
	return L

/// Interrogates target under case_id (or no case). The social contest decides whether
/// the target talks; on a win a statement is recorded and leads are made. Returns the
/// statement, or null when the target says nothing.
/datum/fortress_state/proc/interrogate(mob/living/interrogator, mob/living/carbon/human/target, case_id = null)
	RETURN_TYPE(/datum/justice_statement)
	if(!interrogator || interrogator.stat == DEAD || !can_interrogate(interrogator))
		return null
	if(!target || target == interrogator || target.stat == DEAD)
		return null
	var/datum/justice_case/C = case_id ? justice_cases["[case_id]"] : null
	if(case_id && (!C || C.closed))
		return null
	if(!C && !open_case_count())
		to_chat(interrogator, span_warning("There is no open case to interrogate for."))
		return null
	var/key = fortress_member_key(target)
	var/datum/justice_statement/S = new
	S.speaker_key = key
	S.speaker_name = target.real_name
	S.interrogator_name = interrogator.real_name
	S.case_id = C ? C.id : null
	S.date = date_text()
	if(!social_contest(interrogator, target))
		to_chat(interrogator, span_notice("[target.real_name] says nothing of use."))
		to_chat(target, span_notice("[interrogator.real_name] questions you, but you keep your mouth shut."))
		return null
	// What the target knows, in order: a villainous plot they belong to, that they are a
	// vampire, a case they are a suspect in, or nothing.
	var/datum/justice_plot/plot
	for(var/datum/justice_plot/P as anything in justice_plots)
		if(key in P.members)
			plot = P
			break
	if(plot)
		var/list/names = list()
		for(var/member_key in plot.members)
			if(member_key != key)
				names += plot_member_name(plot, member_key)
		S.topic = "plot"
		S.text = "[target.real_name] belongs to [plot.name]: [plot.goal].[length(names) ? " Names [english_list(names)]." : ""]"
		plot.known = TRUE
		for(var/member_name in names)
			add_lead("question", member_name, "Question [member_name]: named in [plot.name].", C ? C.id : null)
		add_lead("watch", target.real_name, "Watch [target.real_name]: belongs to [plot.name].", C ? C.id : null)
	else if(target.vampire)
		S.topic = "confession"
		S.text = vampire_confession(target, C)
		add_lead("watch", target.real_name, "Watch [target.real_name]: a vampire.", C ? C.id : null)
	else if(C && (key in C.suspects))
		S.topic = "confession"
		S.text = "[target.real_name] confesses to [C.crime][C.victim ? " against [C.victim]" : ""]."
		add_lead("watch", target.real_name, "Watch [target.real_name]: confessed to [C.crime] in case [C.id].", C.id)
	else
		S.text = "[target.real_name] knows nothing of any crime."
	justice_statements += S
	while(length(justice_statements) > JUSTICE_MAX_STATEMENTS)
		justice_statements.Cut(1, 2)
	if(C)
		C.statements += S
		if(is_guard(interrogator) && !C.guard_key)
			C.guard_key = fortress_member_key(interrogator)
			C.guard_name = justice_guards[C.guard_key]
	to_chat(interrogator, span_notice(S.text))
	to_chat(target, span_notice("You told [interrogator.real_name] what you know."))
	log_game("[key_name(interrogator)] interrogated [key_name(target)]: [S.text]")
	return S

// ---- saving ------------------------------------------------------------------

/// A statement as a plain save entry.
/datum/fortress_state/proc/statement_to_record(datum/justice_statement/S)
	return list("speaker_key" = S.speaker_key, "speaker_name" = S.speaker_name, "interrogator_name" = S.interrogator_name, "case_id" = S.case_id, "topic" = S.topic, "text" = S.text, "date" = S.date)

/// A statement rebuilt from a save entry.
/datum/fortress_state/proc/statement_from_record(list/entry)
	if(!islist(entry) || !istext(entry["text"]))
		return null
	var/datum/justice_statement/S = new
	S.speaker_key = istext(entry["speaker_key"]) ? entry["speaker_key"] : null
	S.speaker_name = istext(entry["speaker_name"]) ? entry["speaker_name"] : ""
	S.interrogator_name = istext(entry["interrogator_name"]) ? entry["interrogator_name"] : ""
	S.case_id = istext(entry["case_id"]) ? entry["case_id"] : null
	S.topic = istext(entry["topic"]) ? entry["topic"] : "nothing"
	S.text = entry["text"]
	S.date = istext(entry["date"]) ? entry["date"] : ""
	return S

/datum/fortress_state/proc/justice_save_record(list/record)
	var/list/cases = list()
	for(var/id in justice_cases)
		var/datum/justice_case/C = justice_cases[id]
		var/list/statements = list()
		for(var/datum/justice_statement/S as anything in C.statements)
			statements += list(statement_to_record(S))
		cases += list(list("id" = C.id, "crime" = C.crime, "details" = C.details, "victim" = C.victim, "suspects" = C.suspects.Copy(), "witnesses" = C.witnesses.Copy(), "date" = C.date, "opened_at" = C.opened_at, "closed" = C.closed, "outcome" = C.outcome, "guard_key" = C.guard_key, "guard_name" = C.guard_name, "statements" = statements))
	record["justice_cases"] = cases
	record["next_case_id"] = next_case_id
	record["sentences"] = sentences.Copy()
	record["convict_names"] = convict_names.Copy()
	record["justice_guards"] = justice_guards.Copy()
	record["justice_aliases"] = justice_aliases.Copy()
	var/list/statements = list()
	for(var/datum/justice_statement/S as anything in justice_statements)
		statements += list(statement_to_record(S))
	record["justice_statements"] = statements
	var/list/leads = list()
	for(var/datum/justice_lead/L as anything in justice_leads)
		leads += list(list("kind" = L.kind, "name" = L.name, "key" = L.key, "text" = L.text, "case_id" = L.case_id, "date" = L.date))
	record["justice_leads"] = leads
	var/list/plots = list()
	for(var/datum/justice_plot/P as anything in justice_plots)
		plots += list(list("name" = P.name, "goal" = P.goal, "known" = P.known, "members" = P.members.Copy()))
	record["justice_plots"] = plots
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
		C.guard_key = istext(entry["guard_key"]) ? entry["guard_key"] : null
		C.guard_name = istext(entry["guard_name"]) ? entry["guard_name"] : null
		C.statements = list()
		for(var/list/sentry in entry["statements"])
			var/datum/justice_statement/S = statement_from_record(sentry)
			if(S)
				C.statements += S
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
	justice_guards = list()
	saved = record["justice_guards"]
	if(islist(saved))
		for(var/key in saved)
			if(istext(key) && istext(saved[key]))
				justice_guards[key] = saved[key]
	justice_aliases = list()
	saved = record["justice_aliases"]
	if(islist(saved))
		for(var/alias in saved)
			if(istext(alias) && istext(saved[alias]))
				justice_aliases[alias] = saved[alias]
	justice_statements = list()
	for(var/list/sentry in record["justice_statements"])
		var/datum/justice_statement/S = statement_from_record(sentry)
		if(S)
			justice_statements += S
	justice_leads = list()
	for(var/list/lentry in record["justice_leads"])
		if(!islist(lentry) || !istext(lentry["text"]))
			continue
		var/datum/justice_lead/L = new
		L.kind = istext(lentry["kind"]) ? lentry["kind"] : "question"
		L.name = istext(lentry["name"]) ? lentry["name"] : ""
		L.key = istext(lentry["key"]) ? lentry["key"] : null
		L.text = lentry["text"]
		L.case_id = istext(lentry["case_id"]) ? lentry["case_id"] : null
		L.date = istext(lentry["date"]) ? lentry["date"] : ""
		justice_leads += L
	justice_plots = list()
	for(var/list/pentry in record["justice_plots"])
		if(!islist(pentry) || !istext(pentry["name"]))
			continue
		var/datum/justice_plot/P = new
		P.name = pentry["name"]
		P.goal = istext(pentry["goal"]) ? pentry["goal"] : ""
		P.known = !!pentry["known"]
		var/list/members = pentry["members"]
		if(islist(members))
			for(var/key in members)
				if(istext(key) && istext(members[key]))
					P.members[key] = members[key]
		justice_plots += P

// ---- the window --------------------------------------------------------------

/mob/living/carbon/human/verb/fortress_justice()
	set name = "Justice"
	set category = "IC"
	set desc = "See the fortress's cases and report a crime."
	GLOB.justice_panel.ui_interact(src)

GLOBAL_DATUM_INIT(justice_panel, /datum/justice_panel, new)

/datum/justice_panel
	/// "interrogator_key|target_key" to world.time of last UI interrogation attempt.
	var/list/last_interrogations = list()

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
		var/list/statements = list()
		for(var/datum/justice_statement/S as anything in C.statements)
			statements += list(list("speaker" = S.speaker_name, "text" = S.text, "date" = S.date, "interrogator" = S.interrogator_name))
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
			"outcome" = C.outcome,
			"guard" = C.guard_name,
			"statements" = statements))
	data["cases"] = cases
	var/list/convicts = list()
	for(var/key in fort.sentences)
		var/mob/living/M = fort.dwarf_by_key(key)
		convicts += list(list("name" = fort.convict_names[key] || "someone", "left" = fort.sentences[key], "chained" = !!(M && istype(M.buckled, /obj/structure/restraint))))
	data["convicts"] = convicts
	data["judge"] = judge
	data["can_interrogate"] = fort.can_interrogate(user)
	var/mob/sheriff = fort.position_holder(FORTRESS_POSITION_SHERIFF)
	data["sheriff"] = sheriff ? sheriff.real_name : null
	data["crimes"] = justice_crimes()
	var/list/dwarves = list()
	var/list/dwarf_keys = list()
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != DEAD && H != user)
			dwarves += H.real_name
			dwarf_keys[H.real_name] = fortress_member_key(H)
	dwarves = sort_list(dwarves)
	data["dwarves"] = dwarves
	var/list/dwarf_list = list()
	for(var/name in dwarves)
		dwarf_list += list(list("key" = dwarf_keys[name], "name" = name))
	data["dwarf_list"] = dwarf_list
	data["max_details"] = JUSTICE_MAX_DETAILS
	var/list/guards = list()
	var/list/by_guard = fort.guard_cases()
	var/list/guard_keys = list()
	for(var/key in fort.justice_guards)
		guard_keys += key
	sort_list(guard_keys, GLOBAL_PROC_REF(cmp_text_asc))
	for(var/key in guard_keys)
		var/list/held = list()
		for(var/datum/justice_case/C as anything in by_guard[key])
			held += list(list("id" = C.id, "crime" = C.crime, "date" = C.date, "closed" = C.closed, "cold" = !C.closed && fort.caravan_minutes - C.opened_at >= CARAVAN_YEAR_MINUTES))
		guards += list(list("key" = key, "name" = fort.justice_guards[key], "cases" = held))
	data["guards"] = guards
	data["restraints"] = length(GLOB.restraints)
	data["restraints_wanted"] = fort.restraints_wanted()
	var/list/leads = list()
	for(var/datum/justice_lead/L as anything in fort.justice_leads)
		leads += list(list("kind" = L.kind, "name" = L.name, "text" = L.text, "case_id" = L.case_id, "date" = L.date))
	data["leads"] = leads
	var/list/statements = list()
	for(var/datum/justice_statement/S as anything in fort.justice_statements)
		statements += list(list("speaker" = S.speaker_name, "interrogator" = S.interrogator_name, "text" = S.text, "date" = S.date))
	data["statements"] = statements
	var/list/plots = list()
	for(var/datum/justice_plot/P as anything in fort.justice_plots)
		if(!P.known)
			continue
		var/list/members = list()
		for(var/member_key in P.members)
			members += list(list("name" = P.members[member_key], "alias" = fort.plot_member_name(P, member_key) != P.members[member_key] ? fort.plot_member_name(P, member_key) : null))
		plots += list(list("name" = P.name, "goal" = P.goal, "members" = members))
	data["plots"] = plots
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
		if("interrogate")
			var/mob/living/carbon/human/target
			for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
				if(H.stat != DEAD && H.real_name == params["target"])
					target = H
					break
			if(!target || !user || !fort.can_interrogate(user))
				return FALSE
			var/cd_key = "[fortress_member_key(user)]|[fortress_member_key(target)]"
			if(isnum(last_interrogations[cd_key]) && world.time < last_interrogations[cd_key] + JUSTICE_INTERROGATE_COOLDOWN)
				to_chat(user, span_warning("You questioned [target.real_name] only a moment ago."))
				return FALSE
			last_interrogations[cd_key] = world.time
			return !!fort.interrogate(user, target, params["id"])
		if("add_guard")
			var/mob/living/carbon/human/guard
			for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
				if(H.stat != DEAD && fortress_member_key(H) == params["key"])
					guard = H
					break
			return fort.set_guard(user, guard, TRUE)
		if("remove_guard")
			return fort.remove_guard_by_key(user, "[params["key"]]")
		if("assign_guard")
			return fort.assign_guard(user, params["id"], istext(params["key"]) && params["key"] ? params["key"] : null)

// ---- the restraint -----------------------------------------------------------

GLOBAL_LIST_EMPTY(restraints)

/obj/structure/restraint
	name = "restraint"
	desc = "Chains fixed to the floor. Convicts serve their sentence chained here."
	icon = 'dwarfs/icons/structures/strongholds.dmi'
	icon_state = "chain"
	anchored = TRUE
	density = FALSE
	can_buckle = TRUE
	buckle_lying = 0
	max_integrity = 300
	materials = /datum/material/iron

/obj/structure/restraint/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/restraint/post_buckle_mob(mob/living/M)
	. = ..()
	update_appearance()

/obj/structure/restraint/post_unbuckle_mob(mob/living/M)
	. = ..()
	update_appearance()

// Whoever is on it has the shackles over their ankles.
/obj/structure/restraint/update_icon_state()
	. = ..()
	icon_state = has_buckled_mobs() ? "chain_held" : "chain"
	layer = has_buckled_mobs() ? ABOVE_MOB_LAYER : initial(layer)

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
	var/mob/living/carbon/human/captive = buckled_mob
	if(GLOB.adventure && istype(captive) && captive.is_adventure_captive())
		return GLOB.adventure.free_captive(captive, user, src)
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
#undef JUSTICE_INTERROGATE_COOLDOWN
#undef JUSTICE_MAX_OPEN
#undef JUSTICE_MAX_DETAILS
#undef JUSTICE_MAX_CLOSED
#undef JUSTICE_MAX_STATEMENTS
#undef JUSTICE_MAX_LEADS
#undef JUSTICE_MAX_PLOTS
#undef JUSTICE_GUARD_RATIO
#undef JUSTICE_SOCIAL_ROLL

/// Justice interrogation and intrigue: an interrogation records a statement and adds
/// a lead without deciding the case, pseudonyms and real names resolve to one
/// creature, a plot member names the others, a villain corrupts through the social
/// contest, the guard list gives each guard their cases, and it all saves.
/datum/unit_test/fortress_justice_interrogation/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("justice_cases", "next_case_id", "sentences", "convict_names", "last_reports", "title", "justice_guards", "justice_statements", "justice_leads", "justice_plots", "justice_aliases"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)
	fort.justice_cases = list()
	fort.sentences = list()
	fort.convict_names = list()
	fort.last_reports = list()
	fort.title = FORTRESS_TITLE_HAMLET
	fort.justice_guards = list()
	fort.justice_statements = list()
	fort.justice_leads = list()
	fort.justice_plots = list()
	fort.justice_aliases = list()

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/sheriff = allocate(/mob/living/carbon/human, base)
	sheriff.set_species(/datum/species/dwarf)
	sheriff.real_name = "Sheriff Test"
	sheriff.fortress_owner = "interrogate-sheriff"
	var/mob/living/carbon/human/guard = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y, base.z))
	guard.set_species(/datum/species/dwarf)
	guard.real_name = "Guard Test"
	guard.fortress_owner = "interrogate-guard"
	var/mob/living/carbon/human/suspect = allocate(/mob/living/carbon/human, locate(base.x + 2, base.y, base.z))
	suspect.set_species(/datum/species/dwarf)
	suspect.real_name = "Suspect Test"
	suspect.fortress_owner = "interrogate-suspect"
	var/mob/living/carbon/human/witness = allocate(/mob/living/carbon/human, locate(base.x + 3, base.y, base.z))
	witness.set_species(/datum/species/dwarf)
	witness.real_name = "Witness Test"
	witness.fortress_owner = "interrogate-witness"
	fort.set_position(FORTRESS_POSITION_SHERIFF, sheriff, TRUE)
	TEST_ASSERT(fort.is_judge(sheriff), "The sheriff judges")
	TEST_ASSERT(fort.can_interrogate(sheriff), "The judge may interrogate")

	// Social skill: pin the sheriff at the top and the suspect at the bottom.
	var/datum/personality_profile/ps = sheriff.ensure_personality()
	ps.facets[FACET_CONFIDENCE] = 100
	ps.facets[FACET_GREGARIOUSNESS] = 100
	var/datum/personality_profile/pt = suspect.ensure_personality()
	pt.facets[FACET_CONFIDENCE] = 0
	pt.facets[FACET_GREGARIOUSNESS] = 0
	TEST_ASSERT_EQUAL(fort.social_skill(sheriff), 100, "A confident, gregarious dwarf has the top social skill")
	TEST_ASSERT_EQUAL(fort.social_skill(suspect), 0, "A shy dwarf has no social skill")
	TEST_ASSERT(fort.social_contest(sheriff, suspect), "The top social skill beats the bottom")
	TEST_ASSERT(!fort.social_contest(suspect, sheriff), "The bottom social skill loses to the top")

	// Interrogation records a statement and adds a lead, not a verdict.
	var/datum/justice_case/case = fort.report_crime(witness, "theft", suspect, "the fortress", "Took the gold bars")
	TEST_ASSERT(case, "A report opens a case")
	TEST_ASSERT(isnull(fort.interrogate(witness, suspect, case.id)), "Only the judge or a guard may interrogate")
	var/datum/justice_statement/S = fort.interrogate(sheriff, suspect, case.id)
	TEST_ASSERT(S, "The sheriff makes the suspect talk")
	TEST_ASSERT_EQUAL(S.topic, "confession", "A suspect confesses to the case's crime")
	TEST_ASSERT(findtext(S.text, "confesses"), "The statement records the confession")
	TEST_ASSERT(S in case.statements, "The case keeps the statement")
	TEST_ASSERT(S in fort.justice_statements, "The intelligence keeps the statement")
	TEST_ASSERT(!case.closed && !fort.sentence_left(suspect), "Interrogation is evidence, not a verdict")
	var/datum/justice_lead/confession_lead
	for(var/datum/justice_lead/L as anything in fort.justice_leads)
		if(L.name == "Suspect Test")
			confession_lead = L
	TEST_ASSERT(confession_lead, "A confession adds a lead")
	TEST_ASSERT_EQUAL(confession_lead.kind, "watch", "A confession makes the confessor one to watch")
	TEST_ASSERT_EQUAL(confession_lead.key, fortress_member_key(suspect), "The lead resolves to the suspect")
	TEST_ASSERT_EQUAL(confession_lead.case_id, case.id, "The lead remembers the case")

	// A target who says nothing leaves no statement.
	pt.facets[FACET_CONFIDENCE] = 100
	pt.facets[FACET_GREGARIOUSNESS] = 100
	ps.facets[FACET_CONFIDENCE] = 0
	ps.facets[FACET_GREGARIOUSNESS] = 0
	var/statements_before = length(fort.justice_statements)
	TEST_ASSERT(isnull(fort.interrogate(sheriff, suspect, case.id)), "A target the sheriff cannot outwit says nothing")
	ps.facets[FACET_CONFIDENCE] = 100
	ps.facets[FACET_GREGARIOUSNESS] = 100
	TEST_ASSERT_EQUAL(length(fort.justice_statements), statements_before, "Saying nothing records no statement")
	pt.facets[FACET_CONFIDENCE] = 0
	pt.facets[FACET_GREGARIOUSNESS] = 0

	// Pseudonyms: two names resolve to one creature.
	var/mob/living/carbon/human/villain = allocate(/mob/living/carbon/human, locate(base.x + 4, base.y, base.z))
	villain.set_species(/datum/species/dwarf)
	villain.real_name = "Villain Test"
	villain.fortress_owner = "interrogate-villain"
	var/mob/living/carbon/human/accomplice = allocate(/mob/living/carbon/human, locate(base.x + 5, base.y, base.z))
	accomplice.set_species(/datum/species/dwarf)
	accomplice.real_name = "Accomplice Test"
	accomplice.fortress_owner = "interrogate-accomplice"
	var/datum/personality_profile/pv = villain.ensure_personality()
	pv.facets[FACET_CONFIDENCE] = 0
	pv.facets[FACET_GREGARIOUSNESS] = 0
	var/datum/justice_plot/plot = fort.found_plot("The Night Court", "To steal the artifact")
	TEST_ASSERT(plot, "A plot can be founded")
	TEST_ASSERT(fort.plot_add_member(plot, villain, "Grim Hood"), "A villain joins the plot under an alias")
	TEST_ASSERT(fort.plot_add_member(plot, accomplice, "Silent Fell"), "A second villain joins under an alias")
	TEST_ASSERT_EQUAL(fort.resolve_name_key("Grim Hood"), fortress_member_key(villain), "The alias resolves to the villain")
	TEST_ASSERT_EQUAL(fort.resolve_name_key("Villain Test"), fortress_member_key(villain), "The real name resolves to the villain too")
	TEST_ASSERT_EQUAL(fort.resolve_name_key("Grim Hood"), fort.resolve_name_key("Villain Test"), "Two names resolve to one creature")
	TEST_ASSERT(isnull(fort.resolve_name_key("Nobody At All")), "An unknown name resolves to nobody")
	fort.last_reports = list()
	var/datum/justice_case/case2 = fort.report_crime(witness, "assault", villain, witness.real_name, "Hit the witness")
	S = fort.interrogate(sheriff, villain, case2.id)
	TEST_ASSERT(S, "The sheriff makes the villain talk")
	TEST_ASSERT_EQUAL(S.topic, "plot", "A plot member tells of the plot")
	TEST_ASSERT(findtext(S.text, "The Night Court"), "The statement names the plot")
	TEST_ASSERT(findtext(S.text, "Silent Fell") && !findtext(S.text, "Accomplice Test"), "The statement names the other member by alias")
	TEST_ASSERT(plot.known, "The plot is now known")
	var/datum/justice_lead/plot_lead
	for(var/datum/justice_lead/L as anything in fort.justice_leads)
		if(L.name == "Silent Fell")
			plot_lead = L
	TEST_ASSERT(plot_lead, "Naming an accomplice adds a lead")
	TEST_ASSERT_EQUAL(plot_lead.kind, "question", "A named accomplice is one to question next")
	TEST_ASSERT_EQUAL(plot_lead.key, fortress_member_key(accomplice), "The alias lead resolves to the accomplice")

	// Corruption is a social contest too.
	pv.facets[FACET_CONFIDENCE] = 100
	pv.facets[FACET_GREGARIOUSNESS] = 100
	var/mob/living/carbon/human/resident = allocate(/mob/living/carbon/human, locate(base.x + 6, base.y, base.z))
	resident.set_species(/datum/species/dwarf)
	resident.real_name = "Resident Test"
	resident.fortress_owner = "interrogate-resident"
	var/datum/personality_profile/pr = resident.ensure_personality()
	pr.facets[FACET_CONFIDENCE] = 0
	pr.facets[FACET_GREGARIOUSNESS] = 0
	TEST_ASSERT(fort.corrupt_resident(plot, villain, resident), "A silver-tongued villain corrupts a shy resident")
	TEST_ASSERT(fortress_member_key(resident) in plot.members, "The corrupted resident joins the plot")
	TEST_ASSERT(!fort.corrupt_resident(plot, villain, resident), "A member is not corrupted twice")

	// The fortress guard and its cases.
	TEST_ASSERT(!fort.set_guard(witness, guard), "Only the judge appoints guards")
	TEST_ASSERT(fort.set_guard(sheriff, guard), "The judge appoints a guard")
	TEST_ASSERT(fort.is_guard(guard) && fort.can_interrogate(guard), "A guard may interrogate")
	TEST_ASSERT(!fort.is_guard(witness), "Other dwarves are not guards")
	var/datum/personality_profile/pg = guard.ensure_personality()
	pg.facets[FACET_CONFIDENCE] = 100
	pg.facets[FACET_GREGARIOUSNESS] = 100
	var/datum/personality_profile/pw = witness.ensure_personality()
	pw.facets[FACET_CONFIDENCE] = 0
	pw.facets[FACET_GREGARIOUSNESS] = 0
	fort.last_reports = list()
	var/datum/justice_case/case3 = fort.report_crime(sheriff, "vandalism", witness, "", "Broke a door")
	TEST_ASSERT(case3, "The sheriff reports a case")
	S = fort.interrogate(guard, witness, case3.id)
	TEST_ASSERT(S, "A guard interrogates")
	var/list/by_guard = fort.guard_cases()
	var/list/held = by_guard[fortress_member_key(guard)]
	TEST_ASSERT(held && (case3 in held), "The guard tab lists the case the guard interrogated under")
	TEST_ASSERT(!(case in held), "A case the guard never held is not theirs")
	TEST_ASSERT(fort.assign_guard(sheriff, case.id, fortress_member_key(guard)), "The judge gives a case to a guard")
	TEST_ASSERT(case.guard_key == fortress_member_key(guard) && case.guard_name == "Guard Test", "The case shows its guard")
	TEST_ASSERT(!fort.assign_guard(witness, case.id, fortress_member_key(guard)), "Only the judge assigns cases")
	TEST_ASSERT(!fort.assign_guard(sheriff, case.id, "nobody"), "A case goes only to a guard")
	var/population = 0
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat != DEAD)
			population++
	TEST_ASSERT_EQUAL(fort.restraints_wanted(), round(population * 0.1), "The guard wants a restraint for every ten dwarves")

	// Everything survives a save.
	var/list/record = fort.justice_save_record(list())
	fort.justice_cases = list()
	fort.justice_guards = list()
	fort.justice_statements = list()
	fort.justice_leads = list()
	fort.justice_plots = list()
	fort.justice_aliases = list()
	fort.justice_load_record(json_decode(json_encode(record)))
	var/datum/justice_case/loaded = fort.justice_cases[case.id]
	TEST_ASSERT(loaded && loaded.guard_key == fortress_member_key(guard), "A case's guard survives a save")
	TEST_ASSERT(loaded && length(loaded.statements) == 1, "A case's statements survive a save")
	TEST_ASSERT(istext(fort.justice_guards[fortress_member_key(guard)]), "Guards survive a save")
	TEST_ASSERT_EQUAL(fort.justice_aliases["Grim Hood"], fortress_member_key(villain), "Aliases survive a save")
	TEST_ASSERT(length(fort.justice_leads) >= 2, "Leads survive a save")
	TEST_ASSERT(length(fort.justice_plots) == 1 && fort.justice_plots[1].known && (fortress_member_key(resident) in fort.justice_plots[1].members), "Plots survive a save")

	fort.set_position(FORTRESS_POSITION_SHERIFF, null)
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)

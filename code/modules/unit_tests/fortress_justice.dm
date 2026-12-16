/// Justice: reports open cases, a dwarf killed by a dwarf opens a murder case, the
/// sheriff convicts, the convict serves the sentence chained to a restraint.
/datum/unit_test/fortress_justice/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("justice_cases", "next_case_id", "sentences", "convict_names", "last_reports", "title"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)
	fort.justice_cases = list()
	fort.sentences = list()
	fort.convict_names = list()
	fort.last_reports = list()
	fort.title = FORTRESS_TITLE_HAMLET

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/sheriff = allocate(/mob/living/carbon/human, base)
	sheriff.set_species(/datum/species/dwarf)
	var/mob/living/carbon/human/thief = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y, base.z))
	thief.set_species(/datum/species/dwarf)
	var/mob/living/carbon/human/witness = allocate(/mob/living/carbon/human, locate(base.x + 2, base.y, base.z))
	witness.set_species(/datum/species/dwarf)
	TEST_ASSERT(FORTRESS_POSITION_SHERIFF in fort.appointable_positions(), "A hamlet should have a sheriff to appoint")
	fort.set_position(FORTRESS_POSITION_SHERIFF, sheriff, TRUE)
	TEST_ASSERT(fort.is_judge(sheriff), "The sheriff should judge")
	TEST_ASSERT(!fort.is_judge(witness), "Other dwarves should not judge")

	var/datum/justice_case/case = fort.report_crime(witness, "theft", thief, "the fortress", "Took the gold bars")
	TEST_ASSERT(case, "A dwarf should be able to report a crime")
	TEST_ASSERT(fort.convict_names[fortress_member_key(thief)] == null, "Nobody is convicted on a report alone")
	TEST_ASSERT(isnull(fort.report_crime(witness, "theft", thief, "", "")), "Reports should wait a little between each")
	TEST_ASSERT(isnull(fort.report_crime(thief, "nonsense", null, "", "")), "Unknown crimes should be refused")
	TEST_ASSERT(!fort.convict(witness, case.id, fortress_member_key(thief)), "Only the judge can convict")
	TEST_ASSERT(!fort.convict(sheriff, case.id, fortress_member_key(witness)), "Only a suspect of the case can be convicted")
	TEST_ASSERT(fort.convict(sheriff, case.id, fortress_member_key(thief)), "The sheriff can convict a suspect")
	TEST_ASSERT(case.closed, "A conviction closes the case")
	TEST_ASSERT_EQUAL(fort.sentence_left(thief), justice_crimes()["theft"], "Theft should carry its sentence")

	var/obj/structure/restraint/chains = allocate(/obj/structure/restraint, locate(base.x + 1, base.y, base.z))
	fort.serve_sentences()
	TEST_ASSERT_EQUAL(fort.sentence_left(thief), justice_crimes()["theft"], "Time should not count before the convict is chained")
	chains.buckle_mob(thief, TRUE)
	TEST_ASSERT(thief.buckled == chains, "The convict should be chained")
	chains.user_unbuckle_mob(thief, witness)
	TEST_ASSERT(thief.buckled == chains, "Only the sheriff can free a convict with time left")
	fort.sentences[fortress_member_key(thief)] = 0.5
	fort.serve_sentences()
	TEST_ASSERT(!thief.buckled, "The restraint should let the convict go when the sentence is served")
	TEST_ASSERT(!fort.sentence_left(thief), "A served sentence should be gone")

	thief.lastattacker = witness.real_name
	fort.on_mob_death(null, thief, FALSE)
	var/datum/justice_case/murder
	for(var/id in fort.justice_cases)
		var/datum/justice_case/C = fort.justice_cases[id]
		if(C.crime == "murder")
			murder = C
	TEST_ASSERT(murder, "A dwarf killed by a dwarf should open a murder case")
	TEST_ASSERT(fortress_member_key(witness) in murder.suspects, "The killer should be the suspect")
	TEST_ASSERT(sheriff.real_name in murder.witnesses, "Dwarves who saw it should be witnesses")

	var/list/record = fort.justice_save_record(list())
	fort.justice_cases = list()
	fort.justice_load_record(json_decode(json_encode(record)))
	TEST_ASSERT_EQUAL(length(fort.justice_cases), 2, "Cases should survive a save")
	var/datum/justice_case/loaded = fort.justice_cases[murder.id]
	TEST_ASSERT(loaded && (fortress_member_key(witness) in loaded.suspects), "Suspects should survive a save")

	fort.set_position(FORTRESS_POSITION_SHERIFF, null)
	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)

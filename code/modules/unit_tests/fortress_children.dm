/// Children and petitions (fortress/families.dm, children.dm, petitions.dm).

/datum/unit_test/proc/family_dwarf(turf/T, name, gender)
	RETURN_TYPE(/mob/living/carbon/human)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, T)
	H.set_species(/datum/species/dwarf)
	H.real_name = name
	H.name = name
	H.gender = gender
	return H

/// Two married dwarves nobody plays have a child: it is carried, walks, plays, helps a little,
/// takes no part in what is for the grown, is spared by raiders, saves, and comes of age.
/datum/unit_test/fortress_children

/datum/unit_test/fortress_children/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/kept = list()
	for(var/name in list("bonds", "spouses", "grudges", "families", "expecting", "babies", "last_births", "child_hopes", "squads", "positions", "caravan_minutes"))
		kept[name] = fort.vars[name]
		if(islist(kept[name]))
			fort.vars[name] = list()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/mother = family_dwarf(base, "Doren Test", FEMALE)
	var/mob/living/carbon/human/father = family_dwarf(locate(base.x + 1, base.y, base.z), "Urist Test", MALE)

	// A dwarf nobody plays says yes at once.
	fort.add_bond("Doren Test", "Urist Test", 300)
	TEST_ASSERT(mother.can_propose_to(father), "A dwarf nobody plays can be asked")
	father.fortress_owner = "familytest"
	TEST_ASSERT(!mother.can_propose_to(father), "But not one whose player is away")
	father.fortress_owner = null
	mother.propose_to(father)
	TEST_ASSERT_EQUAL(fort.spouses["Doren Test"], "Urist Test", "They marry")

	// Whose wish counts.
	TEST_ASSERT_EQUAL(fort.hopeful_couples()[mother], father, "They may have a child")
	mother.fortress_owner = "familytest"
	TEST_ASSERT(!length(fort.hopeful_couples()), "A player's dwarf has none unasked")
	fort.child_hopes["Doren Test"] = TRUE
	TEST_ASSERT(length(fort.hopeful_couples()), "Until its player hopes for one")
	mother.fortress_owner = null

	fort.expect_child(mother, father)
	TEST_ASSERT(!length(fort.hopeful_couples()), "Nobody expects twice")
	TEST_ASSERT_EQUAL(fort.count_children(), 1, "A child on its way counts")
	var/list/baby = fort.give_birth(mother, "Urist Test")
	TEST_ASSERT_EQUAL(length(fort.babies), 1, "It is born")
	TEST_ASSERT(mother.overlays_standing[BABY_SLING_LAYER], "Its mother carries it for all to see")
	TEST_ASSERT_EQUAL(fort.kin_words("Doren Test", baby["name"]), baby["gender"] == FEMALE ? "daughter" : "son", "It is her child")
	TEST_ASSERT_EQUAL(fort.kin_words(baby["name"], "Urist Test"), "father", "And his")
	TEST_ASSERT(length(fort.family_notes(mother)), "The People page says so")

	// Somebody else takes the baby when its mother can't.
	mother.snatched = TRUE
	fort.check_babies()
	TEST_ASSERT_EQUAL(baby["carrier"], "Urist Test", "Its father takes it")
	TEST_ASSERT(father.overlays_standing[BABY_SLING_LAYER] && !mother.overlays_standing[BABY_SLING_LAYER], "And is seen with it")
	mother.snatched = FALSE
	father.stat = DEAD
	fort.check_babies()
	TEST_ASSERT_EQUAL(baby["carrier"], "Doren Test", "And back to its mother when he dies")
	TEST_ASSERT(!father.overlays_standing[BABY_SLING_LAYER], "Nobody sees it on him any more")
	father.stat = CONSCIOUS

	// It walks.
	fort.caravan_minutes += CARAVAN_YEAR_MINUTES / 4 + 1
	fort.check_babies()
	TEST_ASSERT(!length(fort.babies) && !mother.overlays_standing[BABY_SLING_LAYER], "Nobody carries it any more")
	var/mob/living/carbon/human/child = fort.dwarf_named(baby["name"])
	TEST_ASSERT(child?.is_child(), "It runs about as a child")
	allocated += child
	TEST_ASSERT(child in GLOB.dwarf_list, "It is one of the dwarves")
	TEST_ASSERT(child.w_uniform && HAS_TRAIT(child.w_uniform, TRAIT_NODROP), "It is dressed, and stays so")
	TEST_ASSERT(child.child_size < 1, "It is small")
	TEST_ASSERT(istype(child.ai_controller, /datum/ai_controller/dwarf), "It lives its own life")
	TEST_ASSERT(!fortress_dwarf_free(child), "Nobody can wake as it")
	fort.check_children()
	child.child_keep_dressed()

	// What is for the grown.
	TEST_ASSERT(!can_work_labor(child, FORTRESS_LABOR_MINE), "It doesn't mine")
	TEST_ASSERT(can_work_labor(child, FORTRESS_LABOR_HAUL), "It carries things")
	TEST_ASSERT(istext(fort.can_marry(child, father)), "It doesn't marry")
	TEST_ASSERT(!(child in fort.mood_candidates()), "It has no strange moods")
	TEST_ASSERT(spared_as_child(child) && !spared_as_child(father), "Raiders let it be")
	var/mob/living/simple_animal/hostile/beast = allocate(/mob/living/simple_animal/hostile, base)
	TEST_ASSERT(!beast.CanAttack(child), "And so do beasts")
	TEST_ASSERT(snatcher_wants(beast, child), "A snatcher wants it, awake or not")
	TEST_ASSERT(snatcher_wants(beast, child) && !snatcher_wants(beast, father), "But no grown dwarf that is up")
	var/obj/item/reagent_containers/glass/cup = allocate(/obj/item/reagent_containers/glass/cup/wooden, base)
	cup.reagents.add_reagent(/datum/reagent/consumable/ethanol/beer, 10)
	TEST_ASSERT(child_refuses_drink(cup), "It drinks no ale")

	// It plays.
	TEST_ASSERT(children_play(child), "It plays")
	TEST_ASSERT(child.child_playing(), "For a while")
	TEST_ASSERT_EQUAL(child.doing_words(), "playing", "As the People page says")

	// Kin are saved, and so is the child.
	var/list/record = list()
	fort.families_save_record(record)
	record = json_decode(json_encode(record))
	fort.families = list()
	fort.families_load_record(record)
	TEST_ASSERT_EQUAL(fort.kin_words(child.real_name, "Doren Test"), "mother", "Kin are saved")
	var/list/saved = json_decode(json_encode(SSworld_save.save_dwarf(child)))
	TEST_ASSERT_EQUAL(saved["child"], child.child_born, "A child is saved as one")
	var/mob/living/carbon/human/again = SSworld_save.load_dwarf(saved)
	allocated += again
	TEST_ASSERT(again.is_child() && again.child_size == child.child_size && HAS_TRAIT(again.w_uniform, TRAIT_NODROP), "And comes back as one")
	GLOB.dwarf_list -= again

	// It comes of age, with a trade of its parents.
	father.fortress_profession = home_migrant_professions()[1]
	fort.caravan_minutes += CARAVAN_YEAR_MINUTES
	fort.check_children()
	TEST_ASSERT(child.is_child() && child.child_size < 1, "It grows")
	fort.caravan_minutes += CARAVAN_YEAR_MINUTES
	child.stat = CONSCIOUS
	fort.check_children()
	TEST_ASSERT(!child.is_child() && child.child_size == 1, "It has come of age")
	TEST_ASSERT_EQUAL(child.fortress_profession, father.fortress_profession, "It takes up its father's trade")
	TEST_ASSERT(!HAS_TRAIT(child.w_uniform, TRAIT_NODROP), "It dresses as it likes")
	TEST_ASSERT(istext(fort.can_marry(child, father)), "Kin still don't marry")

	for(var/name in kept)
		fort.vars[name] = kept[name]

/// Petitions: a visitor who stays, a family let in, a promise kept and one broken; only the
/// leader answers, an unplayed mayor lets people in, and all of it is saved.
/datum/unit_test/fortress_petitions

/datum/unit_test/fortress_petitions/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/kept = list()
	for(var/name in list("bonds", "spouses", "grudges", "families", "babies", "expecting", "stockpiles", "visitors", "positions", "petitions", "promises", "petition_rests", "chronicle", "caravan_minutes"))
		kept[name] = fort.vars[name]
		if(islist(kept[name]))
			fort.vars[name] = list()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/urist = family_dwarf(base, "Urist Test", MALE)
	var/mob/living/carbon/human/doren = family_dwarf(locate(base.x + 1, base.y, base.z), "Doren Test", FEMALE)

	// A visitor asks to stay, and does.
	var/mob/living/carbon/human/guest = allocate(/mob/living/carbon/human, locate(base.x + 2, base.y, base.z))
	guest.real_name = "Ana Test"
	GLOB.dwarf_list -= guest
	guest.visitor_info = list("kind" = "dancer", "civ" = "Testland", "leaves_at" = 0)
	fort.visitors = list(guest)
	var/list/petition = fort.add_petition("residency", "Ana Test, a dancer from Testland,", guest)
	TEST_ASSERT(fort.visitor_waits_for_answer(guest), "She waits for the answer")
	TEST_ASSERT(!fort.petition_may_come("residency"), "One at a time")
	TEST_ASSERT(istext(fort.answer_petition(petition["id"], TRUE, "Urist Test")), "She may stay")
	TEST_ASSERT(!guest.visitor_info && !(guest in fort.visitors), "She is no visitor any more")
	TEST_ASSERT(guest in GLOB.dwarf_list, "She lives here")
	TEST_ASSERT_EQUAL(guest.performs, "dancer", "And still dances")
	TEST_ASSERT(istype(guest.ai_controller, /datum/ai_controller/dwarf), "She lives her own life")
	TEST_ASSERT(!fort.petition_may_come("residency"), "Nobody asks again for a while")
	TEST_ASSERT(!fort.answer_petition(petition["id"], TRUE, "Urist Test"), "Nothing is answered twice")
	var/list/saved = json_decode(json_encode(SSworld_save.save_dwarf(guest)))
	TEST_ASSERT(saved["citizen"] && saved["performs"] == "dancer", "She is saved")
	var/mob/living/carbon/human/again = SSworld_save.load_dwarf(saved)
	allocated += again
	TEST_ASSERT(!isdwarf(again) && (again in GLOB.dwarf_list) && again.performs == "dancer", "And comes back")
	GLOB.dwarf_list -= again

	// Only the leader answers.
	TEST_ASSERT(fort.can_answer_petitions(urist), "With no leader, anybody answers")
	fort.set_position(FORTRESS_POSITION_MAYOR, doren, TRUE)
	TEST_ASSERT(!fort.can_answer_petitions(urist), "With a mayor, not anybody")
	TEST_ASSERT(fort.can_answer_petitions(doren), "The mayor does")

	// A promise kept, and one broken.
	petition = fort.add_petition("tavern", "the dwarves")
	fort.answer_petition(petition["id"], TRUE, "Doren Test")
	TEST_ASSERT(fort.promise_of("tavern"), "A yes is a promise")
	var/list/record = list()
	fort.add_petition("temple", "the dwarves")
	fort.petitions_save_record(record)
	record = json_decode(json_encode(record))
	fort.petitions_load_record(record)
	TEST_ASSERT(fort.promise_of("tavern") && fort.petition_of("temple"), "Petitions and promises are saved")
	TEST_ASSERT(!fort.promise_kept("tavern"), "There is no tavern yet")
	fort.add_stockpile("Test Hall", FORTRESS_TAVERN, base.x, base.y, base.z, 3, 3)
	allocate(/obj/structure/table, locate(base.x + 2, base.y + 2, base.z))
	TEST_ASSERT(fort.promise_kept("tavern"), "Now there is")

	// An unplayed mayor lets people in, but promises no buildings.
	petition = fort.petition_of("temple")
	TEST_ASSERT(!fort.mayor_answers(petition), "It promises no temple by itself")
	fort.lapse_petition(petition)
	TEST_ASSERT(!length(fort.petitions), "A petition lapses")

	fort.set_position(FORTRESS_POSITION_MAYOR, null, TRUE)

	// A family.
	var/before = length(GLOB.dwarf_list)
	var/mob/living/carbon/human/kid = fort.settle_family(doren, urist, base)
	allocated += kid
	TEST_ASSERT_EQUAL(length(GLOB.dwarf_list), before + 1, "A family has a child with it")
	TEST_ASSERT(kid.is_child(), "Who is a child")
	TEST_ASSERT_EQUAL(fort.spouses["Doren Test"], "Urist Test", "Its parents are married")

	for(var/name in kept)
		fort.vars[name] = kept[name]

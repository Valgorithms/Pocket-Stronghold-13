/// Guilds and guildhalls: who belongs to which craft, a guild founded, asking for a hall and
/// getting it, a demonstration that teaches children too, and all of it saved.
/datum/unit_test/fortress_guilds
	var/turf/base

/datum/unit_test/proc/experience_of(mob/living/carbon/human/H, skill_type)
	var/datum/skill/skill = H.get_skill(skill_type)
	return skill.experience

/datum/unit_test/fortress_guilds/proc/dwarf(name, x, skill_type, level)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, locate(base.x + x, base.y, base.z))
	H.real_name = H.name = name
	GLOB.dwarf_list |= H
	if(skill_type)
		H.set_experience(skill_type, SKILL_EXP_LIST[level], TRUE)
	return H

/datum/unit_test/fortress_guilds/Destroy()
	for(var/mob/living/carbon/human/H in allocated)
		GLOB.dwarf_list -= H
	return ..()

/datum/unit_test/fortress_guilds/Run()
	base = run_loc_floor_bottom_left
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/kept = list()
	SSfortress.can_fire = FALSE // or it puts those nobody plays to sleep
	for(var/name in list("guilds", "stockpiles", "positions", "petitions", "promises", "petition_rests", "chronicle", "caravan_minutes", "bonds"))
		kept[name] = fort.vars[name]
		if(islist(kept[name]))
			fort.vars[name] = list()

	var/mob/living/carbon/human/teacher = dwarf("Urist Test", 0, /datum/skill/masonry, SKILL_LEVEL_PROFICIENT)
	var/mob/living/carbon/human/pupil = dwarf("Doren Test", 1, /datum/skill/mining, SKILL_LEVEL_NOVICE)
	var/mob/living/carbon/human/child = dwarf("Rith Test", 2)
	child.become_child()
	teacher.set_experience(/datum/skill/writing, SKILL_EXP_LEGEND, TRUE)
	TEST_ASSERT_EQUAL(craft_of(teacher), "stonework", "A mason belongs to the masons, however well they write")
	TEST_ASSERT_EQUAL(craft_of(pupil), "mining", "and a miner to the miners")
	TEST_ASSERT(isnull(craft_of(child)), "but a child to nobody")

	fort.found_guild("stonework")
	TEST_ASSERT(fort.guild_name_of(teacher), "The masons have a guild")
	TEST_ASSERT(isnull(fort.guild_name_of(pupil)), "The miners don't")

	// The guild asks for a hall, and is promised one.
	var/list/petition = fort.add_petition(FORTRESS_GUILDHALL, fort.guilds["stonework"]["name"], craft = "stonework")
	TEST_ASSERT(findtext(petition_text(petition), "a guild of masons, ask for a guildhall"), "The petition says who asks: [petition_text(petition)]")
	TEST_ASSERT(istext(fort.answer_petition(petition["id"], TRUE, "Doren Test")), "It is granted")
	TEST_ASSERT(fort.promise_of(FORTRESS_GUILDHALL, "stonework"), "A yes is a promise")
	TEST_ASSERT(!fort.promise_of(FORTRESS_GUILDHALL, "mining"), "to that guild only")

	// All of it is saved.
	var/list/record = list()
	fort.guilds_save_record(record)
	fort.petitions_save_record(record)
	record = json_decode(json_encode(record))
	fort.guilds_load_record(record)
	fort.petitions_load_record(record)
	TEST_ASSERT(fort.guild_name_of(teacher), "The guild is saved")
	TEST_ASSERT(fort.promise_of(FORTRESS_GUILDHALL, "stonework"), "and what it was promised")

	// The hall.
	var/datum/stockpile/hall = fort.add_stockpile("Test Hall", FORTRESS_GUILDHALL, base.x, base.y, base.z, 4, 3)
	TEST_ASSERT(istype(hall), "A guildhall can be marked out")
	TEST_ASSERT_EQUAL(hall.craft, "stonework", "The first one is for the guild that was promised it")
	TEST_ASSERT(!fort.promise_kept(FORTRESS_GUILDHALL, "stonework"), "An empty room is no guildhall")
	for(var/i in 1 to 12)
		if(hall.location_value() >= GUILDHALL_VALUE)
			break
		var/obj/item/codex/thing = allocate(/obj/item/codex, locate(base.x + 3, base.y + 2, base.z))
		thing.craft_value = 100
	TEST_ASSERT(fort.promise_kept(FORTRESS_GUILDHALL, "stonework"), "A rich one is, at [hall.location_value()]")
	var/datum/stockpile/again = new
	TEST_ASSERT(again.from_list(json_decode(json_encode(hall.to_list()))) && again.craft == "stonework", "The hall's craft is saved")
	qdel(again)

	// A lesson.
	TEST_ASSERT(isnull(teacher.demonstration_trouble()), "The mason can show how it is done")
	TEST_ASSERT(pupil.demonstration_trouble(), "The miner has nothing to show in the masons' hall")
	TEST_ASSERT_EQUAL(length(hall.pupils_for(teacher, /datum/skill/masonry)), 2, "Two can learn from it")
	var/learned = teacher.finish_demonstration(hall, /datum/skill/masonry)
	TEST_ASSERT_EQUAL(learned, 2, "Two learned from it")
	TEST_ASSERT(experience_of(pupil, /datum/skill/masonry) > 0, "The miner knows something of masonry")
	TEST_ASSERT(experience_of(child, /datum/skill/masonry) > 0, "and so does the child")
	TEST_ASSERT(!length(hall.pupils_for(teacher, /datum/skill/masonry)), "Nobody learns again at once")
	teacher.next_demonstration = world.time + 1 MINUTES
	TEST_ASSERT(teacher.demonstration_trouble(), "and the mason rests")

	// For every craft.
	TEST_ASSERT(fort.set_hall_craft(hall, null), "The hall can be for everybody")
	TEST_ASSERT(hall.serves_craft("mining"), "miners too")
	TEST_ASSERT(!fort.set_hall_craft(hall, "juggling"), "but not for a craft there is not")

	// The guild ends with its last member.
	fort.update_guilds()
	TEST_ASSERT(length(fort.guilds), "While a mason lives there is a guild")
	teacher.set_experience(/datum/skill/masonry, 0, TRUE)
	fort.update_guilds()
	TEST_ASSERT(!length(fort.guilds) && !length(fort.promises), "Without members there is no guild, and nothing owed to it")

	fort.remove_stockpile(hall)
	for(var/name in kept)
		fort.vars[name] = kept[name]
	SSfortress.can_fire = TRUE

/// Libraries: who studies, alone and together, an answer and its treatise, what that teaches,
/// scholars from elsewhere, and all of it saved.
/datum/unit_test/fortress_library

/datum/unit_test/fortress_library/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/kept = list()
	SSfortress.can_fire = FALSE // or it puts those nobody plays to sleep
	for(var/name in list("stockpiles", "positions", "studies", "discoveries", "unwritten", "studying", "chronicle", "visitors", "petitions", "petition_rests", "bonds"))
		kept[name] = fort.vars[name]
		if(islist(kept[name]))
			fort.vars[name] = list()

	var/mob/living/carbon/human/scholar = allocate(/mob/living/carbon/human, base)
	scholar.real_name = scholar.name = "Urist Test"
	GLOB.dwarf_list |= scholar
	var/datum/stockpile/library = fort.add_stockpile("Test Library", FORTRESS_LIBRARY, base.x, base.y, base.z, 4, 3)
	TEST_ASSERT(istype(library), "A library can be marked out")
	var/obj/structure/bookcase/shelf = allocate(/obj/structure/bookcase, locate(base.x + 2, base.y + 2, base.z))
	TEST_ASSERT(!fort.library_here(scholar), "Without a book it is no library")
	var/obj/item/written_quire/quire = allocate(/obj/item/written_quire, base)
	quire.title = "Test"
	quire.author = "Test"
	TEST_ASSERT(shelf.shelve(quire, scholar), "A written quire goes on the shelf")
	TEST_ASSERT_EQUAL(fort.library_here(scholar), library, "With one it is")

	TEST_ASSERT(fort.ponder_trouble(scholar), "Not just anybody studies")
	fort.set_position(FORTRESS_POSITION_SCHOLAR, scholar, TRUE)
	TEST_ASSERT(isnull(fort.ponder_trouble(scholar)), "The scholar does")
	TEST_ASSERT(istext(fort.ponder(scholar)), "The scholar ponders")
	var/topic = fort.study_topic()
	TEST_ASSERT_EQUAL(fort.studies[topic], 1, "and gets a little further")
	TEST_ASSERT(isnull(fort.ponder(scholar)), "but not twice at once")

	// A scholar from elsewhere, to talk it over with.
	var/mob/living/carbon/human/guest = fort.visitor_arrive(list("civ" = "Testland", "race" = "human"), library, "scholar")
	allocated += guest
	TEST_ASSERT(fort.is_scholar(guest), "The guest is a scholar")
	TEST_ASSERT(library.contains(get_turf(guest), storey_of(guest)), "and in the library")
	TEST_ASSERT(fort.visitor_perform(guest), "who studies there")
	TEST_ASSERT_EQUAL(fort.studies[topic], 3, "Two get further than one")

	// Saved halfway.
	var/list/record = list()
	fort.libraries_save_record(record)
	fort.libraries_load_record(json_decode(json_encode(record)))
	TEST_ASSERT(fort.studying == topic && fort.studies[topic] == 3, "The study is saved")

	// The answer, and its treatise.
	fort.answer_question(topic, scholar, guest)
	TEST_ASSERT(fort.discoveries[topic] && (topic in fort.unwritten), "The question is answered")
	TEST_ASSERT(fort.study_topic() != topic, "and another one taken up")
	record = list()
	fort.libraries_save_record(record)
	fort.libraries_load_record(json_decode(json_encode(record)))
	TEST_ASSERT(fort.discoveries[topic] && (topic in fort.unwritten), "The answer is saved")
	var/list/work
	for(var/list/subject as anything in writing_subjects(scholar))
		if(subject["topic"] == topic)
			work = subject
	TEST_ASSERT(work, "The scholar can write it down")
	var/mob/living/carbon/human/reader = allocate(/mob/living/carbon/human, base)
	TEST_ASSERT(!length(fort.treatise_subjects(reader)), "Others can't")
	var/obj/item/quire/blank = allocate(/obj/item/quire, base)
	scholar.set_experience(/datum/skill/writing, SKILL_EXP_LEGEND, TRUE) // so that it writes fast
	scholar.put_in_hands(blank)
	var/obj/item/written_quire/treatise = blank.write(scholar, work)
	allocated += treatise
	TEST_ASSERT(treatise?.manual_skill == study_topics()[topic]["skill"], "It is about its skill")
	TEST_ASSERT(!(topic in fort.unwritten), "It is written down")
	TEST_ASSERT(treatise.teach(reader), "It teaches")
	TEST_ASSERT(experience_of(reader, treatise.manual_skill) >= 120, "a great deal")

	fort.visitors -= guest
	fort.set_position(FORTRESS_POSITION_SCHOLAR, null, TRUE)
	GLOB.dwarf_list -= scholar
	fort.remove_stockpile(library)
	for(var/name in kept)
		fort.vars[name] = kept[name]
	SSfortress.can_fire = TRUE

/// Dwarves nobody plays go to a guildhall and hold a lesson there, and their scholar studies.
/datum/unit_test/fortress_guild_ai

/datum/unit_test/fortress_guild_ai/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/kept = list()
	SSfortress.can_fire = FALSE // or it puts those nobody plays to sleep
	for(var/name in list("stockpiles", "positions", "studies", "discoveries", "unwritten", "studying", "chronicle", "bonds"))
		kept[name] = fort.vars[name]
		if(islist(kept[name]))
			fort.vars[name] = list()
	var/list/people = list()
	for(var/i in 0 to 1)
		var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = "Test [i]", "profession" = "Miner", "skills" = list("mining" = i ? SKILL_LEVEL_NOVICE : SKILL_LEVEL_COMPETENT)), locate(base.x + i, base.y, base.z))
		allocated += H
		fortress_wake_dwarf(H)
		dwarf_ai_take(H)
		people += H
	var/mob/living/carbon/human/teacher = people[1]
	var/mob/living/carbon/human/pupil = people[2]
	var/datum/ai_controller/dwarf/mind = teacher.ai_controller
	TEST_ASSERT(istype(mind), "The teacher lives its own life")

	var/datum/stockpile/hall = fort.add_stockpile("Test Hall", FORTRESS_GUILDHALL, base.x, base.y, base.z, 3, 2)
	TEST_ASSERT(dwarf_ai_go_to_hall(teacher, mind), "A miner goes to a hall that is for every craft")
	var/datum/ai_behavior/dwarf_need/attend_hall/attend = new
	TEST_ASSERT(attend.use(teacher, mind, get_turf(teacher)), "and stays")
	TEST_ASSERT(hall.gathering_until > world.time, "which calls others")
	var/before = experience_of(pupil, /datum/skill/mining)
	TEST_ASSERT(dwarf_ai_in_hall(teacher, mind), "It shows its craft")
	TEST_ASSERT(hall.lesson_until > world.time, "to the other")
	var/give_up = world.time + 40 SECONDS
	while(world.time < give_up && experience_of(pupil, /datum/skill/mining) <= before)
		sleep(1 SECONDS)
	TEST_ASSERT(experience_of(pupil, /datum/skill/mining) > before, "who learns from it")
	fort.remove_stockpile(hall)

	// The scholar.
	var/datum/stockpile/library = fort.add_stockpile("Test Library", FORTRESS_LIBRARY, base.x, base.y, base.z, 3, 3)
	var/obj/structure/bookcase/shelf = allocate(/obj/structure/bookcase, locate(base.x + 2, base.y + 2, base.z))
	var/obj/item/codex/book = allocate(/obj/item/codex, shelf)
	book.title = "Test"
	book.author = "Test"
	fort.set_position(FORTRESS_POSITION_SCHOLAR, teacher, TRUE)
	TEST_ASSERT(dwarf_ai_scholar(teacher, mind), "The scholar studies")
	give_up = world.time + 40 SECONDS
	while(world.time < give_up && !teacher.last_pondered)
		sleep(1 SECONDS)
	TEST_ASSERT(teacher.last_pondered, "and ponders")
	var/obj/item/codex/loose = allocate(/obj/item/codex, locate(base.x + 1, base.y + 1, base.z))
	loose.title = "Loose"
	loose.author = "Test"
	TEST_ASSERT(dwarf_ai_shelve(teacher, mind), "It sees to a book that lies about")

	fort.set_position(FORTRESS_POSITION_SCHOLAR, null, TRUE)
	fort.remove_stockpile(library)
	for(var/mob/living/carbon/human/H as anything in people)
		GLOB.dwarf_list -= H
	for(var/name in kept)
		fort.vars[name] = kept[name]
	SSfortress.can_fire = TRUE

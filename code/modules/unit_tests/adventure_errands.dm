/// Quests to steal, to free somebody and to see somebody safely over the road
/// (dwarfs/code/modules/adventure/adventure_errands.dm).
/datum/unit_test/adventure_errands

/datum/unit_test/adventure_errands/proc/quest(kind, target, here = TRUE)
	. = list("id" = "[kind]-1-1", "kind" = kind, "text" = "[kind] [target].", "target" = target, "x" = here ? 7 : 1, "y" = here ? 9 : 1, "place" = "Testham",
		"home_x" = here ? 1 : 7, "home_y" = here ? 1 : 9, "home" = "Craggford", "coin" = 100, "renown" = 4, "state" = "open")
	if(kind != "steal")
		.["person"] = list("name" = target, "race" = "human", "gender" = FEMALE)

/datum/unit_test/adventure_errands/proc/hero(datum/adventure_state/A)
	var/mob/living/carbon/human/H = adventure_make_person(A.at(0, 0), "goblin", MALE, "Snik", /datum/outfit/captive)
	allocated += H
	A.bodies["somebody"] = H
	return H

/datum/unit_test/adventure_errands/Run()
	stealing()
	adventure_level_done()
	rescue()
	adventure_level_done()
	escort()

/datum/unit_test/adventure_errands/proc/stealing()
	for(var/kind in list("dark fortress", "tower", "cave"))
		var/datum/adventure_state/A = adventure_level(kind)
		A.build()
		var/list/quest = quest("steal", "silver amulet of the Vale family")
		A.quests = list(quest)
		A.settle_quests()
		A.settle_quests()
		var/list/found = list()
		for(var/obj/item/adventure_heirloom/stolen/thing in world)
			if(!QDELETED(thing))
				found += thing
		TEST_ASSERT_EQUAL(length(found), 1, "[kind]: the thing to steal is there once")
		var/obj/item/adventure_heirloom/stolen/loot = found[1]
		TEST_ASSERT_EQUAL(loot.icon_state, "amulet", "[kind]: and looks like one")
		TEST_ASSERT(istype(loot.loc, /obj/structure/closet/crate) || (kind == "cave" && isturf(loot.loc)), "[kind]: kept where its owner has an eye on it ([loot.loc])")
		var/obj/item/adventure_heirloom/stolen/again = SSworld_save.load_atom(json_decode(json_encode(SSworld_save.save_atom(loot))), A.centre)
		TEST_ASSERT(istype(again) && again.quest_id == loot.quest_id && again.name == loot.name && again.icon_state == "amulet", "[kind]: and the same after a save")
		qdel(again)
		if(kind != "cave")
			adventure_level_done()
			continue
		var/mob/living/carbon/human/H = hero(A)
		TEST_ASSERT(!A.pay_quest(quest), "nobody pays before")
		H.put_in_hands(loot)
		TEST_ASSERT_EQUAL(quest["state"], "done", "it is stolen once somebody has it")
		A.paid_for_quiet()
		TEST_ASSERT(quest["coin"] == 150 && quest["quiet"], "unseen, that is worth more")
		A.paid_for_quiet()
		TEST_ASSERT_EQUAL(quest["coin"], 150, "once")
		A.quests += list(quest("steal", "gold ring of the Vale family"))
		var/list/loud = A.quests[2]
		loud["state"] = "done"
		var/mob/living/foe = A.spawn_foe("kobold", A.at(0, 1))
		A.pick_foe(foe, list(H))
		A.paid_for_quiet()
		TEST_ASSERT_EQUAL(loud["coin"], 100, "but not once somebody came after them")
		A.place["x"] = 1
		A.place["y"] = 1
		TEST_ASSERT(A.pay_quest(quest) && QDELETED(loot), "its owners take it back and pay")
		TEST_ASSERT_EQUAL(A.coin, 150, "what they said")

/datum/unit_test/adventure_errands/proc/rescue()
	var/datum/adventure_state/A = adventure_level("dark fortress")
	A.build()
	var/list/quest = quest("rescue", "Mira Holt")
	A.quests = list(quest)
	GLOB.fortress.adventure_place["residents"] = A.make_residents()
	A.place_errands()
	var/list/chained = list()
	for(var/list/resident in GLOB.fortress.adventure_place["residents"])
		TEST_ASSERT(!chained["[resident["chain"]]"], "everybody has a chain of their own")
		chained["[resident["chain"]]"] = TRUE
	TEST_ASSERT(A.errand_person(quest["id"]), "whom the party looks for is among them")
	A.place_errands()
	TEST_ASSERT_EQUAL(length(chained), length(GLOB.fortress.adventure_place["residents"]), "once")
	var/list/resident = A.errand_person(quest["id"])
	var/mob/living/carbon/human/mira = A.spawn_resident(resident)
	allocated += mira
	mira.ai_controller.set_ai_status(AI_STATUS_OFF)
	TEST_ASSERT(istype(mira.buckled, /obj/structure/restraint) && mira.real_name == "Mira Holt", "she sits on it")
	var/mob/living/carbon/human/H = hero(A)
	H.forceMove(get_step(mira, mira.dir))
	TEST_ASSERT(A.free_captive(mira, H, mira.buckled), "the chain breaks")
	TEST_ASSERT(mira in A.charges, "and she comes along")
	TEST_ASSERT(!(mira in A.companions) && !A.errand_person(quest["id"]), "without being a companion")
	TEST_ASSERT_EQUAL(quest["state"], "open", "she isn't home yet")
	TEST_ASSERT(istype(mira.ai_controller, /datum/ai_controller/dwarf/companion), "she follows")

	// Saved, and home.
	var/list/saved = json_decode(json_encode(A.save_data()))
	TEST_ASSERT_EQUAL(length(saved["companions"]), 1, "she is saved with the party")
	A.charges.Cut()
	A.UnregisterSignal(mira, COMSIG_LIVING_DEATH)
	qdel(mira)
	A.quests = saved["quests"]
	quest = A.quests[1]
	A.place = list("kind" = "settlement", "name" = "Craggford", "race" = "human", "peaceful" = TRUE, "x" = 1, "y" = 1)
	GLOB.fortress.adventure_place["residents"] = list()
	mira = A.place_companion(saved["companions"][1])
	allocated += mira
	TEST_ASSERT((mira in A.charges) && !(mira in A.companions), "and still in its care after")
	A.settle_charges()
	TEST_ASSERT_EQUAL(quest["state"], "done", "at home the quest is done")
	TEST_ASSERT(!length(A.charges) && mira.adventure_role["role"] == "villager", "and she stays there")
	TEST_ASSERT_EQUAL(length(GLOB.fortress.adventure_place["residents"]), 1, "as one of them")
	TEST_ASSERT(A.pay_quest(quest), "they pay")

	// One who dies on the way.
	var/list/other = quest("rescue", "Tom Reeve")
	A.quests = list(other)
	A.renown = 5
	var/mob/living/carbon/human/tom = adventure_make_person(A.at(2, 2), "human", MALE, "Tom Reeve", /datum/outfit/captive)
	allocated += tom
	A.add_charge(tom, other["id"])
	tom.death()
	TEST_ASSERT(!length(A.quests) && !length(A.charges), "a dead charge ends the quest")
	TEST_ASSERT_EQUAL(A.renown, 3, "and people hear of it")

/datum/unit_test/adventure_errands/proc/escort()
	var/datum/adventure_state/A = adventure_level("settlement")
	A.place["peaceful"] = TRUE
	A.place["race"] = "human"
	A.build()
	var/list/offer = quest("escort", "Ada Miller", FALSE)
	offer["x"] = 3
	offer["y"] = 3
	offer["home_x"] = 3
	offer["home_y"] = 3
	offer["stops"] = 1
	offer -= "state"
	A.offers = list(offer)
	TEST_ASSERT(!A.accept_quest(offer["id"]), "nobody to go with yet")
	A.place_errands()
	A.place_errands()
	TEST_ASSERT_EQUAL(length(GLOB.fortress.adventure_place["residents"]), 1, "a traveller waits")
	var/mob/living/carbon/human/ada = A.spawn_resident(A.errand_person(offer["id"]), A.at(1, 0))
	allocated += ada
	ada.ai_controller.set_ai_status(AI_STATUS_OFF)
	var/mob/living/carbon/human/H = hero(A)
	var/datum/adventure_talk/talk = new(H, ada)
	var/datum/tgui/window = new(H, talk, "_AdventureTalk")
	window.status = UI_INTERACTIVE
	var/list/data = talk.ui_data(H)
	TEST_ASSERT_EQUAL(length(data["quests"]), 1, "and says where to")
	TEST_ASSERT(!talk.ui_act("accept", list("id" = "slay-1-1"), window), "they speak for nobody else")
	TEST_ASSERT(talk.ui_act("accept", list("id" = offer["id"]), window), "the party takes them along")
	qdel(window)
	qdel(talk)
	TEST_ASSERT(ada in A.charges, "they come")
	var/list/quest = A.quest_by_id(offer["id"])
	TEST_ASSERT(quest["under_way"] && A.quest_note(quest), "and the log says so")
	A.settle_charges()
	TEST_ASSERT(ada in A.charges, "they don't stay where they set out from")
	A.offers = list()
	A.place_errands()

	// In a fight they get behind the others.
	var/mob/living/carbon/human/guard = adventure_make_person(A.at(0, 1), "dwarf", MALE, "Bem", /datum/outfit/dwarf/swordsdwarf)
	A.add_companion(guard)
	guard.ai_controller.set_ai_status(AI_STATUS_OFF)
	var/mob/living/simple_animal/hostile/undead/foe = A.spawn_foe("skeleton", A.at(3, 3))
	foe.toggle_ai(AI_OFF)
	var/datum/ai_controller/dwarf/mind = ada.ai_controller
	var/datum/ai_planning_subtree/adventurer/plan = new
	plan.SelectBehaviors(mind, 1)
	for(var/datum/ai_behavior/behavior as anything in mind.current_behaviors)
		TEST_ASSERT(!istype(behavior, /datum/ai_behavior/dwarf_fight), "they don't fight")
	TEST_ASSERT(length(mind.current_behaviors), "they get away from it")
	mind.CancelActions()

	A.place["x"] = 3
	A.place["y"] = 3
	A.settle_charges()
	TEST_ASSERT(quest["state"] == "done" && A.quest_home_here(quest), "where they wanted to go, they are paid for")

/datum/unit_test/adventure_errands/Destroy()
	adventure_level_done()
	return ..()

/// The lobby's side: the world writes the quests, and a party with a traveller is stopped on the road.
/datum/unit_test/adventure_store/errands/Run()
	fdel(root)
	old_world = GLOB.fortress_world
	var/datum/world_params/params = new
	params.set_size(33)
	var/list/kinds = list()
	var/datum/fortress_world/made
	var/start = 0
	var/list/escort
	for(var/seed in 4242 to 4270)
		var/datum/fortress_world/candidate = new
		if(candidate.generate(params, seed))
			continue
		for(var/list/site in candidate.sites)
			if(!candidate.is_peaceful_settlement(site))
				continue
			var/list/roads = candidate.road_distances(site["tile"])
			for(var/list/quest in candidate.quest_offers(site["tile"], roads, list()))
				kinds[quest["kind"]] = TRUE
				TEST_ASSERT(istext(quest["text"]) && quest["coin"] > 0 && quest["renown"] > 0, "a [quest["kind"]] quest says what it is about and pays")
				if(quest["kind"] in list("rescue", "escort"))
					TEST_ASSERT(quest["person"]["name"] == quest["target"] && findtext(quest["text"], quest["target"]), "and names who")
				if(quest["kind"] == "escort" && !made)
					TEST_ASSERT(quest["home_x"] == quest["x"] && quest["home_y"] == quest["y"], "a traveller's own people pay")
					made = candidate
					start = site["tile"]
					escort = quest
		if(made && length(kinds & list("steal", "rescue", "escort")) == 3)
			break
	for(var/kind in list("steal", "rescue", "escort"))
		TEST_ASSERT(kinds[kind], "people ask for a [kind] somewhere")
	made.stamp = "errandstest"
	GLOB.fortress_world = made

	var/datum/fortress_store/store = new
	store.root = root
	store.load()
	var/datum/fortress_record/record = store.create_adventure("Road Band", "leadkey", list(), made, made.tile_x(start), made.tile_y(start))
	escort = escort.Copy()
	escort["state"] = "open"
	escort["under_way"] = TRUE
	escort["stops"] = 1
	record.state = FORTRESS_STATE_PARKED
	write_save(store, record, list("quests" = list(escort)))
	store.adventure_absorb(record)
	TEST_ASSERT(isnull(store.adventure_travel(record, escort["x"], escort["y"])), "the party sets out with the traveller")
	var/list/place = record.adventure["place"]
	TEST_ASSERT(place["x"] != escort["x"] || place["y"] != escort["y"], "and is stopped on the way")
	TEST_ASSERT(place["ambush"], "by robbers")
	TEST_ASSERT(findtext(place["text"], escort["home"]), "on the road there")
	var/datum/embark_site/check = new
	var/error = check.load(record.slot_config())
	TEST_ASSERT(isnull(error), "the slot can play that: [error]")
	var/list/quest = record.adventure["quests"][1]
	TEST_ASSERT_EQUAL(quest["stops"], 0, "once")

	record.state = FORTRESS_STATE_PARKED
	write_save(store, record, list())
	store.adventure_absorb(record)
	TEST_ASSERT(isnull(store.adventure_travel(record, escort["x"], escort["y"])), "they go on")
	place = record.adventure["place"]
	TEST_ASSERT(place["x"] == escort["x"] && place["y"] == escort["y"] && !place["ambush"], "and get there")

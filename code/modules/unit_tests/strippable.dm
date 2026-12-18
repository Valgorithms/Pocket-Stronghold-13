/datum/unit_test/strip_menu_ui_status/Run()
	// We just need something that doesn't have strippable by default, so we can add it ourselves.
	var/obj/target = allocate(/obj/item, run_loc_floor_bottom_left)
	var/datum/element/strippable/strippable = target.AddElement(/datum/element/strippable, list())

	var/mob/living/carbon/human/user = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	ADD_TRAIT(user, TRAIT_PRESERVE_UI_WITHOUT_CLIENT, TRAIT_SOURCE_UNIT_TESTS)

	var/datum/strip_menu/strip_menu = allocate(/datum/strip_menu, target, strippable)

	var/ui_state = strip_menu.ui_state(user)

	TEST_ASSERT_EQUAL(strip_menu.ui_status(user, ui_state), UI_INTERACTIVE, "Perfect conditions were not interactive.")

	user.set_body_position(LYING_DOWN)
	// Necessary for tying shoes.
	TEST_ASSERT_EQUAL(strip_menu.ui_status(user, ui_state), UI_INTERACTIVE, "Lying down was not interactive.")

	user.forceMove(locate(run_loc_floor_bottom_left.x + 2, run_loc_floor_bottom_left.y, run_loc_floor_bottom_left.z))
	TEST_ASSERT_EQUAL(strip_menu.ui_status(user, ui_state), UI_UPDATE, "Being too far away while lying down was not update-only.")

	user.set_body_position(STANDING_UP)
	TEST_ASSERT_EQUAL(strip_menu.ui_status(user, ui_state), UI_UPDATE, "Being too far away while standing up was not update-only.")

	var/handcuffs = allocate(/obj/item/restraints/handcuffs, user)
	user.forceMove(target.loc)
	user.set_handcuffed(handcuffs)
	user.update_handcuffed()
	TEST_ASSERT_EQUAL(strip_menu.ui_status(user, ui_state), UI_UPDATE, "Being within range but cuffed was not update-only.")
	user.set_handcuffed(null)
	qdel(handcuffs)

	user.set_body_position(LYING_DOWN)
	user.death()
	TEST_ASSERT_EQUAL(strip_menu.ui_status(user, ui_state), UI_UPDATE, "Being within range but dead was not update-only.")

	var/mob/dead/observer/observer = allocate(/mob/dead/observer)
	// observers set their own turf, so we can't just pass it into allocate
	observer.forceMove(run_loc_floor_bottom_left)

	// A mocked client is needed for providing view
	var/datum/client_interface/mock_client = new
	observer.mock_client = mock_client
	ADD_TRAIT(observer, TRAIT_PRESERVE_UI_WITHOUT_CLIENT, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT_EQUAL(strip_menu.ui_status(observer, ui_state), UI_UPDATE, "Being within range but an observer was not update-only.")

/// Looting a dead dwarf goes through the strip window. Its data has to be in the shape the window reads:
/// the window draws one button per alternate action, so a bare action ID (what boots used to send) breaks it.
/datum/unit_test/strip_menu_corpse_loot

/datum/unit_test/strip_menu_corpse_loot/Run()
	var/turf/corpse_turf = run_loc_floor_bottom_left
	var/turf/looter_turf = locate(corpse_turf.x + 1, corpse_turf.y, corpse_turf.z)

	var/mob/living/carbon/human/corpse = allocate(/mob/living/carbon/human, corpse_turf)
	corpse.set_species(/datum/species/dwarf)
	corpse.equipOutfit(/datum/outfit/dwarf/miner)
	// A dwarf nobody is playing gets picked up by the fortress AI and wanders off.
	GLOB.dwarf_list -= corpse
	corpse.death()

	var/mob/living/carbon/human/looter = allocate(/mob/living/carbon/human, looter_turf)
	looter.set_species(/datum/species/dwarf)
	GLOB.dwarf_list -= looter
	ADD_TRAIT(looter, TRAIT_PRESERVE_UI_WITHOUT_CLIENT, TRAIT_SOURCE_UNIT_TESTS)

	var/obj/item/clothing/shoes/boots = corpse.get_item_by_slot(ITEM_SLOT_FEET)
	TEST_ASSERT(istype(boots), "The dwarf outfit did not put boots on the corpse.")
	TEST_ASSERT(boots.can_be_tied, "Dwarf boots can no longer be tied, so this test no longer covers an alternate action.")
	var/obj/item/pickaxe = corpse.get_item_by_slot(ITEM_SLOT_BACK)
	TEST_ASSERT(!isnull(pickaxe), "The miner outfit did not put a pickaxe on the corpse's back.")

	var/datum/element/strippable/strippable = SSdcs.GetElement(list(/datum/element/strippable, GLOB.strippable_human_items, TYPE_PROC_REF(/mob/living/carbon/human, should_strip)))
	var/datum/strip_menu/strip_menu = allocate(/datum/strip_menu, corpse, strippable)
	TEST_ASSERT_EQUAL(strip_menu.ui_status(looter, strip_menu.ui_state(looter)), UI_INTERACTIVE, "A dwarf standing next to a corpse could not use its strip window.")

	var/list/items = strip_menu.ui_data(looter)["items"]
	for (var/key in items)
		var/list/item = items[key]
		if (isnull(item) || isnull(item["alternate"]))
			continue
		TEST_ASSERT(islist(item["alternate"]), "The strip window got \"[item["alternate"]]\" as the alternate action of [key]. It needs a list of action IDs.")

	var/list/boots_data = items[STRIPPABLE_ITEM_FEET]
	TEST_ASSERT_EQUAL(boots_data?["name"], boots.name, "The corpse's boots were not in the strip window's data.")
	var/list/boots_actions = boots_data["alternate"]
	TEST_ASSERT(islist(boots_actions), "Tied boots did not send their alternate action as a list.")
	TEST_ASSERT_EQUAL(length(boots_actions), 1, "Tied boots should offer exactly one alternate action.")
	TEST_ASSERT_EQUAL(boots_actions[1], "untie", "Tied boots should offer to be untied.")

	// Take the pickaxe the way the window does.
	var/datum/tgui/ui = new(looter, strip_menu, "StripMenu")
	ui.process_status()
	usr = looter
	strip_menu.ui_act("use", list("key" = STRIPPABLE_ITEM_BACK), ui, strip_menu.ui_state(looter))
	TEST_ASSERT(isnull(corpse.get_item_by_slot(ITEM_SLOT_BACK)), "Stripping the corpse's back slot left the pickaxe on it.")
	TEST_ASSERT_EQUAL(pickaxe.loc, corpse_turf, "The stripped pickaxe did not land on the corpse's tile.")
	TEST_ASSERT(looter.put_in_hands(pickaxe), "The looter could not pick up the stripped pickaxe.")
	qdel(ui)

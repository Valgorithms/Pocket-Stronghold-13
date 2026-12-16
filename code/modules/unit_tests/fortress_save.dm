/// A dwarf and the fortress's state survive a save: the dwarf keeps its name,
/// owner, skill, worn and held items and stays asleep until its owner joins;
/// the fortress keeps its wealth, title, chronicle and orders.
/datum/unit_test/fortress_save

/datum/unit_test/fortress_save/Run()
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human/species/dwarf)
	dwarf.real_name = "Urist Testbeard"
	dwarf.fortress_owner = "testowner"
	dwarf.hairstyle = "Bald"
	dwarf.set_experience(/datum/skill/mining, 900, TRUE)
	var/obj/item/clothing/under/tunic/tunic = allocate(/obj/item/clothing/under/tunic)
	TEST_ASSERT(dwarf.equip_to_slot_if_possible(tunic, ITEM_SLOT_ICLOTHING, disable_warning = TRUE, bypass_equip_delay_self = TRUE), "the tunic is worn")
	var/obj/item/pickaxe/pick = allocate(/obj/item/pickaxe)
	TEST_ASSERT(dwarf.put_in_hand(pick, 1, TRUE), "the pick is held")
	dwarf.take_overall_damage(12, 0)

	var/list/record = json_decode(json_encode(SSworld_save.save_dwarf(dwarf)))
	TEST_ASSERT_EQUAL(record["owner"], "testowner", "the owner is saved")
	qdel(dwarf)

	var/mob/living/carbon/human/back = SSworld_save.load_dwarf(record)
	TEST_ASSERT(back, "the dwarf is restored")
	allocated += back
	TEST_ASSERT_EQUAL(back.real_name, "Urist Testbeard", "the name is restored")
	TEST_ASSERT_EQUAL(back.fortress_owner, "testowner", "the owner is restored")
	TEST_ASSERT_EQUAL(fortress_member_key(back), "testowner", "the dwarf counts as its owner while they are away")
	var/datum/skill/mining = back.get_skill(/datum/skill/mining)
	TEST_ASSERT_EQUAL(mining.experience, 900, "the skill is restored")
	TEST_ASSERT(istype(back.w_uniform, /obj/item/clothing/under/tunic), "the tunic is worn again")
	TEST_ASSERT(istype(back.held_items[1], /obj/item/pickaxe), "the pick is held again")
	TEST_ASSERT(round(back.getBruteLoss()) == 12, "the wounds are restored")
	TEST_ASSERT_EQUAL(fortress_waiting_dwarf("testowner"), back, "the dwarf waits asleep for its owner")
	TEST_ASSERT(HAS_TRAIT(back, TRAIT_KNOCKEDOUT), "a dwarf nobody plays stays asleep")
	fortress_wake_dwarf(back)
	TEST_ASSERT(!HAS_TRAIT(back, TRAIT_KNOCKEDOUT), "the dwarf wakes for its owner")

	var/datum/fortress_state/fort = new
	fort.created_wealth = 1234
	fort.title = FORTRESS_TITLE_HAMLET
	fort.add_chronicle("The fortress was founded.")
	var/datum/job_order/order = new
	order.id = "1"
	order.text = "Dig a well"
	order.poster_key = "testowner"
	fort.orders[order.id] = order
	fort.next_order_id = 2
	var/datum/fortress_state/loaded = new
	loaded.load_record(json_decode(json_encode(fort.save_record())))
	TEST_ASSERT_EQUAL(loaded.created_wealth, 1234, "created wealth is restored")
	TEST_ASSERT_EQUAL(loaded.title, FORTRESS_TITLE_HAMLET, "the title is restored")
	TEST_ASSERT_EQUAL(length(loaded.chronicle), 1, "the chronicle is restored")
	var/datum/job_order/loaded_order = loaded.orders["1"]
	TEST_ASSERT_EQUAL(loaded_order?.text, "Dig a well", "the job board order is restored")
	TEST_ASSERT_EQUAL(loaded.next_order_id, 2, "order numbering carries on")

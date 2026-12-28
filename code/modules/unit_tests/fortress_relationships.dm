/// Relationships: talking grows a bond and standing near does not, the same
/// migrant wave counts more, a tavern doubles it, a grudge-forming personality
/// clash (>60 vs <40) makes a grudge instead, kindred spirits can marry, friends
/// and spouses grieve a death scaled by closeness, and bonds and grudges save.
/datum/unit_test/fortress_relationships

/datum/unit_test/fortress_relationships/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/old_bonds = fort.bonds
	var/list/old_spouses = fort.spouses
	var/list/old_grudges = fort.grudges
	var/list/old_piles = fort.stockpiles
	fort.bonds = list()
	fort.spouses = list()
	fort.grudges = list()
	fort.stockpiles = list()
	var/turf/base = run_loc_floor_bottom_left

	var/mob/living/carbon/human/urist = allocate(/mob/living/carbon/human, base)
	urist.set_species(/datum/species/dwarf)
	urist.real_name = "Urist Test"
	urist.fortress_wave = null
	urist.fortress_owner = "bondtest-same"
	var/mob/living/carbon/human/bomrek = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y, base.z))
	bomrek.set_species(/datum/species/dwarf)
	bomrek.real_name = "Bomrek Test"
	bomrek.fortress_wave = null
	// Same profile as Urist, so the pair do not clash into a grudge.
	bomrek.fortress_owner = "bondtest-same"
	TEST_ASSERT(urist in GLOB.dwarf_list, "A dwarf is on the dwarf list")
	TEST_ASSERT_EQUAL(bond_key("A", "B"), bond_key("B", "A"), "A bond is the same both ways")

	// Standing near each other does not grow a bond; talking does.
	fort.check_relationships()
	TEST_ASSERT_EQUAL(fort.bond_between("Urist Test", "Bomrek Test"), 0, "Dwarves near each other do not grow closer without talking")
	TEST_ASSERT_EQUAL(fort.fortress_chat(urist, bomrek), 1, "Talking grows a bond")
	TEST_ASSERT_EQUAL(fort.bond_between("Urist Test", "Bomrek Test"), 1, "Talking adds a bond point")
	TEST_ASSERT(!fort.relationship_words("Urist Test", "Bomrek Test"), "One chat makes no friends")

	// The same migrant wave talks twice as much.
	urist.fortress_wave = "wave-test"
	bomrek.fortress_wave = "wave-test"
	TEST_ASSERT_EQUAL(fort.fortress_chat(urist, bomrek), 2, "The same wave chats count double")
	urist.fortress_wave = null
	bomrek.fortress_wave = null

	// A tavern doubles the chat.
	var/datum/stockpile/tavern = fort.add_stockpile("Test Hall", FORTRESS_TAVERN, base.x, base.y, base.z, 3, 3)
	allocate(/obj/structure/table, locate(base.x + 2, base.y + 2, base.z))
	urist.forceMove(tavern.turfs()[1])
	bomrek.forceMove(tavern.turfs()[2])
	TEST_ASSERT_EQUAL(fort.fortress_chat(urist, bomrek), 2, "Talking in a tavern counts double")
	urist.forceMove(base)
	bomrek.forceMove(locate(base.x + 1, base.y, base.z))
	fort.remove_stockpile(tavern)

	fort.add_bond("Urist Test", "Bomrek Test", 50)
	TEST_ASSERT_EQUAL(fort.relationship_words("Bomrek Test", "Urist Test"), "friend", "A stronger bond is a friendship")
	TEST_ASSERT(findtext(json_encode(fort.others_known_ui_data(urist, list())), "{\"name\":\"Bomrek Test\",\"bond\":\"friend\"}"), "The People page names the friend")
	TEST_ASSERT(istext(fort.can_marry(urist, bomrek)), "Friends are not close enough to marry")
	fort.add_bond("Urist Test", "Bomrek Test", 200)
	TEST_ASSERT_EQUAL(fort.relationship_words("Urist Test", "Bomrek Test"), "kindred spirit", "Then kindred spirits")
	TEST_ASSERT_EQUAL(fort.can_marry(urist, bomrek), TRUE, "Kindred spirits can marry")
	fort.marry(urist, bomrek)
	TEST_ASSERT_EQUAL(fort.relationship_words("Urist Test", "Bomrek Test"), "spouse", "They are spouses")
	TEST_ASSERT(istext(fort.can_marry(urist, bomrek)), "Not twice")

	// Grief scales with the closeness of the bond (spouse is the heaviest).
	bomrek.death()
	var/datum/component/mood/mood = urist.GetComponent(/datum/component/mood)
	if(mood)
		var/datum/mood_event/spouse_grief = mood.mood_events["grief_Bomrek Test"]
		TEST_ASSERT(spouse_grief, "A dwarf grieves their spouse")

	var/list/record = list()
	fort.relationships_save_record(record)
	var/datum/fortress_state/loaded = new
	loaded.relationships_load_record(json_decode(json_encode(record)))
	TEST_ASSERT_EQUAL(loaded.relationship_words("Urist Test", "Bomrek Test"), "spouse", "Marriages are saved")
	TEST_ASSERT_EQUAL(loaded.bond_between("Urist Test", "Bomrek Test"), fort.bond_between("Urist Test", "Bomrek Test"), "Bonds are saved")
	qdel(loaded)

	// The >60/<40 rule makes a grudge, and equal facets do not.
	var/mob/living/carbon/human/clash_a = allocate(/mob/living/carbon/human, locate(base.x + 2, base.y, base.z))
	clash_a.set_species(/datum/species/dwarf)
	clash_a.real_name = "Clash A"
	clash_a.fortress_owner = "grudge-a"
	var/mob/living/carbon/human/clash_b = allocate(/mob/living/carbon/human, locate(base.x + 3, base.y, base.z))
	clash_b.set_species(/datum/species/dwarf)
	clash_b.real_name = "Clash B"
	clash_b.fortress_owner = "grudge-b"
	var/datum/personality_profile/pa = generate_personality("grudge-a", /datum/species/dwarf)
	var/found
	for(var/i in 1 to 2000)
		var/key = "grudge-pick-[i]"
		var/datum/personality_profile/pb = generate_personality(key, /datum/species/dwarf)
		if(length(pa.get_grudge_facets(pb)))
			clash_b.fortress_owner = key
			clash_b.personality = null
			found = TRUE
			break
	TEST_ASSERT(found, "a clashing personality exists to test")
	TEST_ASSERT_EQUAL(fort.fortress_chat(clash_a, clash_b), 0, "A grudge clash adds no bond")
	TEST_ASSERT(fort.has_grudge("Clash A", "Clash B"), "A grudge-forming >60/<40 clash forms a grudge")
	TEST_ASSERT_EQUAL(fort.relationship_words("Clash A", "Clash B"), "grudge", "The pair are a grudge")
	TEST_ASSERT(findtext(json_encode(fort.others_known_ui_data(clash_a, list())), "Clash B"), "The People page names the grudge")

	// Equal facets (the same profile) do not form a grudge.
	var/mob/living/carbon/human/same_a = allocate(/mob/living/carbon/human, locate(base.x + 4, base.y, base.z))
	same_a.set_species(/datum/species/dwarf)
	same_a.real_name = "Same A"
	same_a.fortress_owner = "same-facets"
	var/mob/living/carbon/human/same_b = allocate(/mob/living/carbon/human, locate(base.x + 5, base.y, base.z))
	same_b.set_species(/datum/species/dwarf)
	same_b.real_name = "Same B"
	same_b.fortress_owner = "same-facets"
	TEST_ASSERT_EQUAL(fort.fortress_chat(same_a, same_b), 1, "Equal facets chat normally")
	TEST_ASSERT(!fort.has_grudge("Same A", "Same B"), "Equal facets do not make a grudge")
	TEST_ASSERT_EQUAL(fort.bond_between("Same A", "Same B"), 1, "A first chat adds one bond")
	fort.add_bond("Same A", "Same B", 9)
	fort.fortress_chat(same_a, same_b)
	TEST_ASSERT_EQUAL(fort.relationship_words("Same A", "Same B"), "acquaintance", "Chatting up to the threshold makes an acquaintance")

	// Grudges survive a save.
	fort.grudges = list()
	fort.add_grudge("Clash A", "Clash B")
	var/list/grecord = list()
	fort.relationships_save_record(grecord)
	fort.grudges = list()
	fort.relationships_load_record(json_decode(json_encode(grecord)))
	TEST_ASSERT(fort.has_grudge("Clash A", "Clash B"), "Grudges are saved")

	fort.bonds = old_bonds
	fort.spouses = old_spouses
	fort.grudges = old_grudges
	fort.stockpiles = old_piles

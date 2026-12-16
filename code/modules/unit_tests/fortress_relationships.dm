/// Relationships: dwarves near each other grow closer, kindred spirits can marry,
/// friends and spouses grieve a death, and bonds are saved.
/datum/unit_test/fortress_relationships

/datum/unit_test/fortress_relationships/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/old_bonds = fort.bonds
	var/list/old_spouses = fort.spouses
	fort.bonds = list()
	fort.spouses = list()
	var/turf/base = run_loc_floor_bottom_left

	var/mob/living/carbon/human/urist = allocate(/mob/living/carbon/human, base)
	urist.set_species(/datum/species/dwarf)
	urist.real_name = "Urist Test"
	var/mob/living/carbon/human/bomrek = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y, base.z))
	bomrek.set_species(/datum/species/dwarf)
	bomrek.real_name = "Bomrek Test"
	TEST_ASSERT(urist in GLOB.dwarf_list, "A dwarf is on the dwarf list")
	TEST_ASSERT_EQUAL(bond_key("A", "B"), bond_key("B", "A"), "A bond is the same both ways")

	fort.check_relationships()
	TEST_ASSERT_EQUAL(fort.bond_between("Urist Test", "Bomrek Test"), 1, "Dwarves near each other grow closer")
	TEST_ASSERT(!fort.relationship_words("Urist Test", "Bomrek Test"), "One meeting makes no friends")

	fort.add_bond("Urist Test", "Bomrek Test", 50)
	TEST_ASSERT_EQUAL(fort.relationship_words("Bomrek Test", "Urist Test"), "friend", "A stronger bond is a friendship")
	TEST_ASSERT(findtext(fort.relationships_report(urist), "Bomrek Test"), "The report names the friend")
	TEST_ASSERT(istext(fort.can_marry(urist, bomrek)), "Friends are not close enough to marry")
	fort.add_bond("Urist Test", "Bomrek Test", 200)
	TEST_ASSERT_EQUAL(fort.relationship_words("Urist Test", "Bomrek Test"), "kindred spirit", "Then kindred spirits")
	TEST_ASSERT_EQUAL(fort.can_marry(urist, bomrek), TRUE, "Kindred spirits can marry")
	fort.marry(urist, bomrek)
	TEST_ASSERT_EQUAL(fort.relationship_words("Urist Test", "Bomrek Test"), "spouse", "They are spouses")
	TEST_ASSERT(istext(fort.can_marry(urist, bomrek)), "Not twice")

	var/list/record = list()
	fort.relationships_save_record(record)
	var/datum/fortress_state/loaded = new
	loaded.relationships_load_record(json_decode(json_encode(record)))
	TEST_ASSERT_EQUAL(loaded.relationship_words("Urist Test", "Bomrek Test"), "spouse", "Marriages are saved")
	TEST_ASSERT_EQUAL(loaded.bond_between("Urist Test", "Bomrek Test"), fort.bond_between("Urist Test", "Bomrek Test"), "Bonds are saved")
	qdel(loaded)

	bomrek.death()
	var/datum/component/mood/mood = urist.GetComponent(/datum/component/mood)
	if(mood)
		TEST_ASSERT(mood.mood_events["grief_Bomrek Test"], "A dwarf grieves their spouse")

	fort.bonds = old_bonds
	fort.spouses = old_spouses

/// Engravings: tiled floors take an engraving with a subject from the chronicle,
/// it adds beauty and wealth, shows when examined, is saved, and goes with the stone.
/datum/unit_test/fortress_engraving/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("engravings", "applied_engravings", "created_wealth"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)
	fort.engravings = list()
	fort.applied_engravings = list()

	var/turf/base = run_loc_floor_bottom_left
	var/turf/spot = locate(base.x + 1, base.y + 1, base.z)
	var/old_type = spot.type
	var/turf/open/floor/tiles/floor = spot.ChangeTurf(/turf/open/floor/tiles)
	TEST_ASSERT(can_engrave_turf(floor), "A tiled floor can be engraved")
	var/mob/living/carbon/human/mason = allocate(/mob/living/carbon/human, base)
	mason.set_species(/datum/species/dwarf)
	fort.add_chronicle("The test fortress was founded.")
	TEST_ASSERT("The test fortress was founded." in fort.engraving_subjects(), "Chronicle entries can be engraved")
	var/grade = fort.engraving_grade(mason)
	TEST_ASSERT(grade >= 1 && grade <= 6, "The grade should be between 1 and 6")

	var/area/A = get_area(floor)
	var/beauty_before = A.totalbeauty
	var/wealth_before = fort.created_wealth
	TEST_ASSERT(fort.engrave(floor, mason, "the fortress itself", 3), "The floor takes an engraving")
	TEST_ASSERT(!fort.engrave(floor, mason, "again", 3), "A floor takes one engraving")
	TEST_ASSERT(A.totalbeauty > beauty_before, "An engraving makes the room more beautiful")
	TEST_ASSERT(fort.created_wealth > wealth_before, "An engraving adds wealth")
	TEST_ASSERT(findtext(fort.engraving_text(floor), "superior engraving of the fortress itself"), "Examining shows the engraving")

	var/list/pictures = icon_states('dwarfs/icons/effects/fortress.dmi')
	for(var/i in 0 to 7)
		var/turf/T = locate(floor.x + i, floor.y, floor.z)
		var/mutable_appearance/mark = engraving_mark(3, T)
		TEST_ASSERT(mark.icon_state in pictures, "The carving [mark.icon_state] has no picture")

	var/list/record = fort.engravings_save_record(list())
	fort.engravings_load_record(json_decode(json_encode(record)))
	TEST_ASSERT(fort.engravings[engraving_key(floor)], "Engravings should survive a save")
	fort.check_engravings()
	TEST_ASSERT(engraving_key(floor) in fort.applied_engravings, "A loaded engraving is put back on its stone")
	var/old_key = "[floor.x],[floor.y],[floor.z]"
	fort.engravings_load_record(list("engravings" = list("[old_key]" = list("subject" = "old times", "grade" = 2, "maker" = "Urist"))))
	fort.check_engravings()
	TEST_ASSERT(fort.engravings[engraving_key(floor)] && !fort.engravings[old_key], "An engraving saved before storeys moves to storey 0")

	fort.engravings = list()
	fort.applied_engravings = list()
	fort.engrave(floor, mason, "the fortress itself", 2)
	var/beauty_engraved = A.totalbeauty
	floor.ChangeTurf(old_type)
	TEST_ASSERT(isnull(fort.engravings[engraving_key(spot)]), "Rebuilding the stone destroys the engraving")
	TEST_ASSERT(A.totalbeauty < beauty_engraved, "A destroyed engraving takes its beauty away")

	// Below ground the storey's own stone takes it, and loses it with the stone.
	var/obj/structure/storey/dug/cell = storey_place_cell(spot, -1)
	TEST_ASSERT(!fort.engrave(spot, mason, "the deep", 3, -1), "Rough rock takes no engraving")
	storey_build_turf(spot, -1, /turf/open/floor/tiles)
	TEST_ASSERT(fort.engrave(spot, mason, "the deep", 3, -1), "Tiles below ground take an engraving")
	TEST_ASSERT_EQUAL(cell.engraved, 3, "The storey's piece bears it")
	fort.engravings_load_record(json_decode(json_encode(fort.engravings_save_record(list()))))
	cell.engraved = 0
	fort.check_engravings()
	TEST_ASSERT_EQUAL(cell.engraved, 3, "An engraving below ground comes back with a save")
	qdel(cell)
	TEST_ASSERT(isnull(fort.engravings[engraving_key(spot, -1)]), "It goes with its stone")

	// A person's hat shows on them whatever their species.
	var/mob/living/carbon/human/soldier = allocate(/mob/living/carbon/human)
	soldier.set_species(/datum/species/human)
	soldier.equip_to_slot_if_possible(allocate(/obj/item/clothing/head/leather_helmet), ITEM_SLOT_HEAD)
	TEST_ASSERT(soldier.overlays_standing[HEAD_LAYER], "A human's helmet is drawn")

	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)

/// A player's fortress a party visits: its dwarves get up and go on with their work, and one
/// who passes the memorial of a friend stops at it for a moment.
/datum/unit_test/adventure_visit
	var/datum/stockpile/pile
	var/list/old_bonds

/datum/unit_test/adventure_visit/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	old_bonds = fort.bonds.Copy()
	var/datum/adventure_state/A = adventure_level("fortress")
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Host", "profession" = "Miner"), A.at(-5, 0))
	allocated += dwarf
	fortress_put_to_sleep(dwarf)
	var/turf/larder = A.at(6, 0)
	pile = fort.add_stockpile("Guest larder", "food", larder.x, larder.y, larder.z, 1, 1)
	TEST_ASSERT(istype(pile), "a larder is marked out: [pile]")
	var/obj/item/food/meat/meat = allocate(/obj/item/food/meat, A.at(-4, 0))
	var/obj/structure/memorial_slab/slab = allocate(/obj/structure/memorial_slab, A.at(1, 1))
	slab.engraved_name = "Old Friend"
	fort.add_bond("Urist Host", "Old Friend", 100)

	A.arrive()
	TEST_ASSERT(dwarf_ai_running(dwarf), "a dwarf of the fortress is up when the party comes")
	A.tick()
	dwarf.set_nutrition(NUTRITION_LEVEL_FULL)
	dwarf.hydration = HYDRATION_LEVEL_NORMAL
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	var/give_up = world.time + 30 SECONDS
	UNTIL(controller.blackboard["dwarf_memorial_at"] || meat.loc == larder || world.time > give_up)
	TEST_ASSERT(controller.blackboard["dwarf_memorial_at"], "on its way it comes past the memorial of a friend")
	TEST_ASSERT(get_dist(dwarf, slab) <= 1 && (dwarf.dir & get_dir(dwarf, slab)), "turns to it")
	TEST_ASSERT(!COOLDOWN_FINISHED(controller, movement_cooldown), "and stops")
	give_up = world.time + 30 SECONDS
	UNTIL(meat.loc == larder || world.time > give_up)
	TEST_ASSERT_EQUAL(meat.loc, larder, "then it goes on and puts the meat away")

/datum/unit_test/adventure_visit/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	if(istype(pile))
		fort.remove_stockpile(pile)
	if(old_bonds)
		fort.bonds = old_bonds
	adventure_level_done()
	return ..()

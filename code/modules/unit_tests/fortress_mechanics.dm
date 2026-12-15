/// A lever tied by cord to a fence gate and a stone-fall trap opens the gate and drops the trap.
/datum/unit_test/mechanism_lever/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/obj/structure/mechanism/lever/lever = allocate(/obj/structure/mechanism/lever, base)
	var/obj/structure/gate/wooden/gate = allocate(/obj/structure/gate/wooden, locate(base.x + 2, base.y, base.z))
	var/obj/structure/stone_fall_trap/trap = allocate(/obj/structure/stone_fall_trap, locate(base.x, base.y + 2, base.z))
	lever.links = list("2,0", "0,2")
	TEST_ASSERT(!gate.open, "Gate should start shut")
	TEST_ASSERT_EQUAL(lever.pull(TRUE), 2, "Throwing the lever should move both tied targets")
	TEST_ASSERT(gate.open, "Thrown lever should open the gate")
	TEST_ASSERT(!trap.loaded, "Thrown lever should drop the trap")
	TEST_ASSERT_EQUAL(lever.pull(FALSE), 1, "Throwing the lever back should only shut the gate")
	TEST_ASSERT(!gate.open, "Lever thrown back should shut the gate")

/// A pressure plate fires for a stranger and not for a dwarf of the fortress.
/datum/unit_test/mechanism_pressure_plate/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/plate_turf = locate(base.x + 1, base.y + 1, base.z)
	var/obj/structure/mechanism/pressure_plate/plate = allocate(/obj/structure/mechanism/pressure_plate, plate_turf)
	var/obj/structure/stone_fall_trap/trap = allocate(/obj/structure/stone_fall_trap, locate(base.x + 3, base.y + 1, base.z))
	plate.links = list("2,0")
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, base)
	dwarf.set_species(/datum/species/dwarf)
	dwarf.forceMove(plate_turf)
	TEST_ASSERT(trap.loaded, "A dwarf should not set off the plate")
	dwarf.forceMove(base)
	var/mob/living/carbon/human/stranger = allocate(/mob/living/carbon/human, base)
	stranger.set_species(/datum/species/goblin)
	stranger.forceMove(plate_turf)
	TEST_ASSERT(!trap.loaded, "A goblin should set off the plate")

/// A magma forge beside lava burns without fuel; one with no lava beside it is cold.
/datum/unit_test/magma_forge/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/obj/structure/forge/magma/cold = allocate(/obj/structure/forge/magma, locate(base.x + 4, base.y + 4, base.z))
	TEST_ASSERT(!cold.working, "A magma forge with no lava beside it should be cold")
	var/turf/lava_turf = locate(base.x, base.y + 1, base.z)
	lava_turf.ChangeTurf(/turf/open/lava)
	var/obj/structure/forge/magma/hot = allocate(/obj/structure/forge/magma, base)
	TEST_ASSERT(hot.working, "A magma forge beside lava should be lit")
	hot.process(1)
	TEST_ASSERT(hot.working && hot.fuel, "A magma forge beside lava should stay lit without fuel")
	lava_turf.ChangeTurf(test_turf_type)
	hot.process(1)
	TEST_ASSERT(!hot.working, "A magma forge should go cold once the lava is gone")

/// Created wealth follows material value and quality.
/datum/unit_test/fortress_wealth/Run()
	var/obj/item/ingot/iron = allocate(/obj/item/ingot)
	iron.grade = 1
	TEST_ASSERT_EQUAL(fortress_item_value(iron), 10, "A plain iron ingot should be worth 10")
	iron.grade = 6
	TEST_ASSERT_EQUAL(fortress_item_value(iron), 120, "A top-grade iron ingot should be worth 12 times as much")
	var/before = GLOB.fortress_created_wealth
	record_created_wealth(iron)
	TEST_ASSERT_EQUAL(GLOB.fortress_created_wealth, before + 120, "Recording a made item should add its worth")
	GLOB.fortress_created_wealth = before

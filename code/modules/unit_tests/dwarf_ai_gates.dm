/// Dwarves and townsfolk open doors and fence gates on their way, shut the gate behind them,
/// and never walk into a fence.
/datum/unit_test/dwarf_ai_gates

/datum/unit_test/dwarf_ai_gates/Run()
	var/turf/start = run_loc_floor_bottom_left
	var/turf/middle = get_step(start, NORTH)
	var/turf/beyond = get_step(middle, NORTH)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	H.forceMove(middle)
	var/obj/structure/fence/wooden/fence = new(middle)
	TEST_ASSERT(dwarf_ai_fenced(middle, beyond, 0), "a fence stands at the far side of its tile")
	TEST_ASSERT(!dwarf_ai_fenced(start, middle, 0), "and lets people up to it")
	qdel(fence)
	var/obj/structure/gate/wooden/gate = allocate(/obj/structure/gate/wooden, middle)
	gate.setDir(SOUTH)
	TEST_ASSERT(!dwarf_ai_fenced(middle, beyond, 0), "a gate is a way through")
	H.Move(beyond, NORTH)
	TEST_ASSERT(H.loc == middle, "but not while it is shut")
	H.ai_controller = new /datum/ai_controller/dwarf(H)
	dwarf_ai_open_doors(H, beyond)
	TEST_ASSERT(gate.open, "so it is opened")
	H.Move(beyond, NORTH)
	TEST_ASSERT(H.loc == beyond, "and walked through")
	dwarf_ai_shut_gate(H.ai_controller, middle)
	TEST_ASSERT(!gate.open, "and shut again")
	QDEL_NULL(H.ai_controller)
	var/obj/structure/mineral_door/door = allocate(/obj/structure/mineral_door, start)
	TEST_ASSERT(dwarf_ai_can_step(H, middle, start, 0), "a closed door is on the way")
	var/datum/component/lock/lock = door.AddComponent(/datum/component/lock, "key")
	if(istype(lock))
		lock.locked = TRUE
		TEST_ASSERT(!dwarf_ai_can_step(H, middle, start, 0), "a locked one is not")

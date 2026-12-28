/// Loose water and magma (dwarfs/code/modules/liquids): how they run and fall, what holds them, what they do, and pumps.
/datum/unit_test/fortress_liquids

/datum/unit_test/fortress_liquids/New()
	..()
	SSfortress.can_fire = FALSE // or it hands the test's dwarves to the AI
	SSliquids.can_fire = FALSE // the test turns it
	for(var/x in 0 to 4)
		for(var/y in 0 to 4)
			var/turf/T = spot(x, y)
			T.ChangeTurf(/turf/open/floor/rock)

/datum/unit_test/fortress_liquids/Destroy()
	for(var/obj/effect/liquid/L as anything in SSliquids.all_liquids())
		qdel(L)
	for(var/x in 0 to 4)
		for(var/y in 0 to 4)
			var/turf/T = spot(x, y)
			for(var/obj/structure/storey/P in T)
				qdel(P)
			for(var/obj/item/stack/ore/O in T)
				qdel(O)
			T.ChangeTurf(test_turf_type)
	SSliquids.fed_liquids() // drops the feeds
	SSliquids.active.Cut()
	SSliquids.thirsty = FALSE
	SSfortress.can_fire = TRUE
	SSliquids.can_fire = TRUE
	return ..()

/datum/unit_test/fortress_liquids/proc/spot(x, y)
	RETURN_TYPE(/turf)
	return locate(run_loc_floor_bottom_left.x + x, run_loc_floor_bottom_left.y + y, run_loc_floor_bottom_left.z)

/datum/unit_test/fortress_liquids/proc/person(turf/T)
	var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = "Urist", "profession" = "Miner"), T)
	allocated += H
	dwarf_ai_take(H) // wakes it
	H.ai_controller.set_ai_status(AI_STATUS_OFF)
	return H

/// Lets everything run until it rests. Returns how many turns that took.
/datum/unit_test/fortress_liquids/proc/settle(most = 200)
	for(var/turn in 1 to most)
		var/list/moving = list()
		for(var/thing in SSliquids.active)
			moving += thing
		if(!length(moving))
			if(!SSliquids.thirsty)
				return turn
			SSliquids.wake_feeds()
			continue
		for(var/datum/thing as anything in moving)
			if(QDELETED(thing))
				SSliquids.active -= thing
				continue
			var/obj/effect/liquid/L = thing
			var/datum/liquid_feed/F = thing
			if(istype(L))
				L.flow(turn * LIQUID_MAGMA_PACE)
			else
				F.pour(turn * LIQUID_MAGMA_PACE)
	return most

/datum/unit_test/fortress_liquids/proc/depth(turf/T, storey = 0)
	var/obj/effect/liquid/L = liquid_at(T, storey)
	return L ? L.depth : 0

/datum/unit_test/fortress_liquids/proc/all_depths()
	. = 0
	for(var/obj/effect/liquid/L as anything in SSliquids.all_liquids())
		. += L.depth

/// Walls the outside of the test ground, so that nothing runs off it.
/datum/unit_test/fortress_liquids/proc/wall_in()
	for(var/x in 0 to 4)
		for(var/y in 0 to 4)
			if(x == 0 || y == 0 || x == 4 || y == 4)
				spot(x, y).ChangeTurf(/turf/closed/wall)

/// It spreads evenly, none is lost, channels fill first, and walls hold it.
/datum/unit_test/fortress_liquids/Run()
	wall_in()
	liquid_give(spot(1, 1), 0, LIQUID_WATER, 7)
	liquid_give(spot(2, 1), 0, LIQUID_WATER, 7)
	TEST_ASSERT(settle() < 200, "it comes to rest")
	TEST_ASSERT_EQUAL(all_depths(), 14, "no water is lost or made")
	for(var/x in 1 to 3)
		for(var/y in 1 to 3)
			for(var/turf/beside as anything in list(spot(x, y + 1), spot(x + 1, y)))
				if(!beside.density)
					TEST_ASSERT(abs(depth(beside) - depth(spot(x, y))) <= 1, "it lies even")
	spot(2, 2).set_dug_up()
	settle()
	TEST_ASSERT_EQUAL(depth(spot(2, 2)), 7, "a channel fills first")
	TEST_ASSERT_EQUAL(all_depths(), 14, "and still none is lost")
	spot(3, 3).ChangeTurf(/turf/closed/wall)
	TEST_ASSERT(!liquid_at(spot(3, 3), 0), "a wall built on it takes its place")
	// Seeping
	spot(2, 2).ChangeTurf(/turf/open/floor/dirt)
	spot(2, 2).set_dug_up()
	var/was = depth(spot(2, 2))
	TEST_ASSERT(was > 1, "changing the ground leaves the water")
	SSliquids.seep()
	TEST_ASSERT_EQUAL(depth(spot(2, 2)), was - 1, "it seeps into soil")

/// A lake runs into a channel beside it, not over the floor, and a floodgate holds it.
/datum/unit_test/fortress_liquids/lake/Run()
	wall_in()
	spot(1, 2).ChangeTurf(/turf/open/water)
	settle()
	TEST_ASSERT(!length(SSliquids.liquids), "a lake keeps to itself")
	var/obj/structure/floodgate/gate = allocate(/obj/structure/floodgate, spot(2, 2))
	spot(3, 2).set_dug_up()
	spot(3, 1).set_dug_up()
	settle()
	TEST_ASSERT(!length(SSliquids.liquids), "a shut gate holds it")
	gate.cord_pulled(TRUE)
	settle()
	TEST_ASSERT_EQUAL(depth(spot(3, 2)), 7, "open, the channel fills")
	TEST_ASSERT_EQUAL(depth(spot(3, 1)), 7, "to its end")
	TEST_ASSERT_EQUAL(depth(spot(3, 3)), 0, "and not over its banks")
	var/obj/effect/liquid/end = liquid_at(spot(3, 1), 0)
	end.take(1)
	settle()
	TEST_ASSERT_EQUAL(depth(spot(3, 1)), 7, "what is drawn from its end comes after")
	SSliquids.seep()
	TEST_ASSERT_EQUAL(depth(spot(3, 1)), 7, "what a lake feeds does not dry")
	TEST_ASSERT(liquid_shape(spot(1, 2), 0, LIQUID_WATER) & EAST, "the lake joins the channel")
	gate.cord_pulled(FALSE)
	TEST_ASSERT(!liquid_at(spot(2, 2), 0), "shut, the gate has no water under it")
	var/obj/effect/liquid/L = liquid_at(spot(3, 1), 0)
	L.take(7)
	settle()
	TEST_ASSERT(depth(spot(3, 2)) + depth(spot(3, 1)) == 7, "and nothing comes after")

/// Down stairs, and up again on the other side as high as the lake; doors hold it below.
/datum/unit_test/fortress_liquids/storeys/Run()
	for(var/x in 1 to 3)
		storey_place_cell(spot(x, 2), -1)
	wall_in()
	var/obj/structure/storey/stairs/down = new(spot(1, 2), 0, -1)
	TEST_ASSERT(down && liquid_drop(spot(1, 2), 0), "a stairwell is a hole")
	var/obj/structure/mineral_door/door = storey_new(/obj/structure/mineral_door, spot(2, 2), -1)
	allocated += door
	liquid_give(spot(1, 2), 0, LIQUID_WATER, 6)
	settle()
	TEST_ASSERT_EQUAL(depth(spot(1, 2), -1), 6, "it falls down the stairs and a shut door holds it")
	TEST_ASSERT_EQUAL(depth(spot(1, 2), 0), 0, "none stays over them")
	qdel(door)
	settle()
	TEST_ASSERT_EQUAL(all_depths(), 6, "none is lost below")
	TEST_ASSERT(depth(spot(3, 2), -1) && depth(spot(1, 2), -1) <= 3, "it spreads there")
	// A second shaft: pressure lifts it to the lake's level and no higher.
	new /obj/structure/storey/stairs(spot(3, 2), 0, -1)
	spot(1, 1).ChangeTurf(/turf/open/water)
	liquid_ground_changed(spot(1, 2), 0)
	settle(400)
	TEST_ASSERT_EQUAL(depth(spot(2, 2), -1), 7, "a lake fills the storey below")
	TEST_ASSERT_EQUAL(depth(spot(3, 2), 0), 7, "and rises in the other shaft")
	TEST_ASSERT_EQUAL(depth(spot(3, 3), 0), 0, "but not over its top")

/// A channel in a cave.
/datum/unit_test/fortress_liquids/cave_channel/Run()
	for(var/x in 1 to 3)
		storey_place_cell(spot(x, 2), -1, x == 1 ? "!" : ".")
	settle()
	TEST_ASSERT(channel_room(spot(2, 2), -1) && !channel_room(spot(1, 2), -1), "a channel goes into the floor, not into magma")
	storey_dig_channel(spot(2, 2), -1)
	storey_dig_channel(spot(3, 2), -1)
	settle()
	var/obj/effect/liquid/L = liquid_at(spot(3, 2), -1)
	TEST_ASSERT(L && L.kind == LIQUID_MAGMA && L.depth == 7, "magma runs down it")
	TEST_ASSERT(L.invisibility, "out of sight of the surface")
	var/obj/structure/forge/magma/forge = allocate(/obj/structure/forge/magma, spot(3, 3))
	TEST_ASSERT(!magma_beside(forge), "magma below is no use above")
	forge.set_storey(-1)
	TEST_ASSERT(magma_beside(forge), "a magma forge takes its heat from a channel")
	liquid_give(spot(3, 2), -1, LIQUID_WATER, 7)
	TEST_ASSERT(!liquid_at(spot(3, 2), -1), "water and magma put an end to each other")
	TEST_ASSERT(storey_locate_at(/obj/item/stack/ore/stone, spot(3, 2), -1), "and leave stone")

/// What it does to people and fires.
/datum/unit_test/fortress_liquids/people/Run()
	wall_in()
	var/turf/T = spot(2, 2)
	for(var/dir in GLOB.cardinals)
		get_step(T, dir).ChangeTurf(/turf/closed/wall)
	var/mob/living/carbon/human/urist = allocate(/mob/living/carbon/human, T)
	var/dry = urist.cached_multiplicative_slowdown
	urist.adjust_fire_stacks(5)
	urist.IgniteMob()
	liquid_give(T, 0, LIQUID_WATER, 4)
	var/obj/effect/liquid/L = liquid_at(T, 0)
	L.touch_things()
	TEST_ASSERT(!urist.on_fire, "it puts out whoever burns")
	TEST_ASSERT(urist.cached_multiplicative_slowdown > dry + 1, "and slows them")
	for(var/i in 1 to 10)
		L.touch_things()
	TEST_ASSERT(!urist.getOxyLoss(), "up to the chest nobody drowns")
	L.set_depth(7)
	for(var/i in 1 to 6)
		L.touch_things()
	TEST_ASSERT(!urist.getOxyLoss(), "they struggle and hold their breath a while")
	for(var/i in 1 to 10)
		L.touch_things()
	TEST_ASSERT(urist.getOxyLoss() > 0, "then they drown")
	var/wet = urist.cached_multiplicative_slowdown
	qdel(L)
	TEST_ASSERT(urist.cached_multiplicative_slowdown < wet - 1, "the ground is dry again")
	liquid_give(T, 0, LIQUID_MAGMA, 2)
	TEST_ASSERT(urist.getFireLoss() > 0 && urist.on_fire, "magma burns")
	// On a bridge over the channel nothing reaches them
	T.set_dug_up()
	allocate(/obj/structure/drawbridge, T)
	L = liquid_at(T, 0)
	L.set_depth(7)
	urist.fully_heal()
	L.touch_things()
	TEST_ASSERT(!urist.getFireLoss() && !liquid_shunned(T, 0), "whoever stands on a bridge is safe")
	TEST_ASSERT(!liquid_slowdown(T, 0), "and not slowed")

/// A pump lifts water from a channel onto the floor, and from the storey below.
/datum/unit_test/fortress_liquids/pump/Run()
	wall_in()
	spot(1, 2).set_dug_up()
	liquid_give(spot(1, 2), 0, LIQUID_WATER, 7)
	var/obj/structure/screw_pump/pump = allocate(/obj/structure/screw_pump, spot(2, 2))
	pump.setDir(EAST)
	for(var/turf/T as anything in list(spot(2, 1), spot(2, 3)))
		T.ChangeTurf(/turf/closed/wall)
	settle()
	TEST_ASSERT_EQUAL(depth(spot(1, 2)), 7, "a pump holds water back")
	TEST_ASSERT(pump.stroke(), "a turn of the crank lifts some")
	TEST_ASSERT_EQUAL(depth(spot(1, 2)), 2, "out of the channel")
	TEST_ASSERT_EQUAL(depth(spot(3, 2)), 5, "onto the floor before it")
	settle()
	TEST_ASSERT_EQUAL(all_depths(), 7, "no more than there was")
	pump.stroke()
	TEST_ASSERT(!pump.stroke() && pump.idle_reason(), "dry, it lifts nothing")
	liquid_give(spot(1, 2), 0, LIQUID_WATER, 7)
	// A dwarf nobody plays.
	var/mob/living/carbon/human/urist = person(spot(1, 1))
	var/datum/ai_controller/dwarf/mind = urist.ai_controller
	TEST_ASSERT(!dwarf_ai_pump(urist, mind), "nobody touches a pump without orders")
	pump.orders = PUMP_ORDER_WORK
	TEST_ASSERT(dwarf_ai_pump(urist, mind), "a dwarf goes to one that is to be kept going")
	mind.CancelActions()
	TEST_ASSERT(urist.Adjacent(pump), "standing beside it")
	pump.work(urist, 1)
	TEST_ASSERT_EQUAL(depth(spot(1, 2)), 2, "it turns the crank")
	TEST_ASSERT(!pump.turner, "and leaves it")
	// Magma, up from below.
	qdel(liquid_at(spot(1, 2), 0))
	spot(1, 2).ChangeTurf(/turf/open/floor/rock)
	for(var/obj/effect/liquid/L as anything in SSliquids.all_liquids())
		qdel(L)
	new /obj/structure/storey/stairs(spot(1, 2), 0, -1)
	storey_place_cell(spot(1, 2), -1)
	liquid_give(spot(1, 2), -1, LIQUID_MAGMA, 7)
	TEST_ASSERT(pump.stroke(), "it draws from the storey below")
	TEST_ASSERT(liquid_at(spot(3, 2), 0)?.kind == LIQUID_MAGMA, "magma too")

/// Dwarves nobody plays: out of a flood, round deep water, and channels they are told to dig.
/datum/unit_test/fortress_liquids/dwarves/Run()
	var/mob/living/carbon/human/urist = person(spot(1, 1))
	var/datum/ai_controller/dwarf/mind = urist.ai_controller
	TEST_ASSERT(!dwarf_ai_leave_liquid(urist, mind), "dry feet stay")
	liquid_give(spot(1, 1), 0, LIQUID_WATER, 6)
	liquid_give(spot(2, 1), 0, LIQUID_WATER, 6)
	TEST_ASSERT(dwarf_ai_leave_liquid(urist, mind), "it makes for dry ground")
	var/turf/goal = mind.current_movement_target
	TEST_ASSERT(goal && !liquid_at(goal, 0), "that is dry")
	mind.CancelActions()
	urist.forceMove(spot(2, 0))
	TEST_ASSERT(!dwarf_ai_can_step(urist, spot(2, 0), spot(2, 1), 0, 0), "nobody walks into deep water")
	TEST_ASSERT(dwarf_ai_can_step(urist, spot(2, 1), spot(2, 0), 0, 0), "but out of it")
	TEST_ASSERT(dwarf_ai_loose_water(urist, mind, 5), "it finds water to drink")
	for(var/obj/effect/liquid/L as anything in SSliquids.all_liquids())
		qdel(L)

	var/datum/fortress_state/fort = GLOB.fortress
	var/turf/marked = spot(3, 0)
	TEST_ASSERT(fort.designate(marked, 0, DESIGNATE_CHANNEL), "floor is marked for a channel")
	TEST_ASSERT(dwarf_ai_labour(urist, mind), "a miner goes to dig it")
	mind.CancelActions()
	marked.set_dug_up()
	fort.check_designations()
	TEST_ASSERT(!length(fort.designations), "the mark goes once it is dug")

/// Loose water, dug channels in caves and pumps' orders are saved, and older floodgates let their water go.
/datum/unit_test/fortress_liquids/saving/Run()
	var/turf/T = spot(2, 2)
	liquid_give(T, 0, LIQUID_MAGMA, 5)
	var/obj/effect/liquid/L = liquid_at(T, 0)
	TEST_ASSERT(SSworld_save.saveable(L) || !GLOB.world_save_tracking, "loose liquid is saved")
	var/list/record = SSworld_save.save_atom(L)
	qdel(L)
	SSworld_save.load_atom(record, T)
	L = liquid_at(T, 0)
	TEST_ASSERT(L && L.depth == 5 && L.kind == LIQUID_MAGMA && L.name == "magma", "it comes back as deep as it was")
	qdel(L)

	var/obj/structure/screw_pump/pump = new(T)
	pump.orders = PUMP_ORDER_WORK
	pump.setDir(WEST)
	record = SSworld_save.save_atom(pump)
	qdel(pump)
	pump = SSworld_save.load_atom(record, T)
	allocated += pump
	TEST_ASSERT(pump.orders == PUMP_ORDER_WORK && pump.dir == WEST, "a pump keeps its orders")

	var/turf/lake = spot(3, 3)
	lake.set_dug_up()
	lake = lake.PlaceOnTop(/turf/open/water)
	var/obj/structure/floodgate/gate = allocate(/obj/structure/floodgate, spot(2, 3))
	gate.world_save_extra_loaded(list("channel" = list("1,0")))
	gate.free_old_channel()
	lake = spot(3, 3)
	TEST_ASSERT(lake.is_dug_up() && depth(lake) == 7, "a channel of older saves is a channel again")

/// Fire: burns what is flammable, spreads to fuel, goes out with nothing left,
/// and water puts it out.
/datum/unit_test/fortress_fire

/datum/unit_test/fortress_fire/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/next = locate(base.x + 1, base.y, base.z)
	TEST_ASSERT(!start_fortress_fire(base), "Bare floor does not catch fire")

	var/obj/item/log/log = allocate(/obj/item/log, base)
	TEST_ASSERT(fortress_flammable(log), "A log burns")
	var/obj/item/ingot/bar = allocate(/obj/item/ingot, base)
	TEST_ASSERT(!fortress_flammable(bar), "A metal bar does not")
	var/obj/effect/fortress_fire/fire = start_fortress_fire(base)
	TEST_ASSERT(istype(fire), "A fire starts where there is fuel")
	TEST_ASSERT(!start_fortress_fire(base), "One fire to a tile")

	var/integrity = log.get_integrity()
	fire.burn_tile()
	TEST_ASSERT(QDELETED(log) || log.get_integrity() < integrity, "The fire burns the log")

	var/obj/item/log/other = allocate(/obj/item/log, next)
	var/spread = FALSE
	for(var/n in 1 to 40)
		if(QDELETED(fire))
			break
		fire.burn_tile()
		if(fortress_fire_at(next))
			spread = TRUE
			break
	TEST_ASSERT(spread, "Fire spreads to fuel next door")

	var/datum/reagents/water = new(30)
	water.add_reagent(/datum/reagent/water, 30)
	water.expose(next, TOUCH)
	TEST_ASSERT(!fortress_fire_at(next), "Water puts the fire out")
	qdel(water)

	for(var/obj/effect/fortress_fire/left in base)
		qdel(left)
	for(var/obj/item/log/rest in base)
		qdel(rest)
	var/obj/effect/fortress_fire/empty = new(base)
	empty.burn_tile()
	TEST_ASSERT(QDELETED(empty), "A fire with nothing to burn goes out")
	if(!QDELETED(other))
		qdel(other)

	// A large fire is many different flames, not one repeated in step.
	var/list/states = icon_states('icons/effects/fire.dmi')
	var/list/seen = list()
	for(var/n in 1 to 16)
		var/obj/effect/fortress_fire/burning = new(base)
		TEST_ASSERT(burning.icon_state in states, "Flame picture [burning.icon_state] is missing")
		seen["[burning.icon_state] [burning.pixel_x] [burning.pixel_y]"] = TRUE
		qdel(burning)
	TEST_ASSERT(length(seen) > 4, "Burning tiles all look alike")
	for(var/n in 1 to FIRE_FLAME_STATES)
		TEST_ASSERT("flame[n]" in states, "Flame picture flame[n] is missing")

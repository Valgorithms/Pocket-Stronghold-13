/// Power from wind and water (dwarfs/code/modules/power): gear trains, windmills, water wheels, axles, gears, millstones and pumps.
/datum/unit_test/fortress_power
	var/list/saved = list()
	var/area/old_area

/datum/unit_test/fortress_power/New()
	..()
	SSfortress.can_fire = FALSE // or it hands the test's dwarves to the AI
	SSliquids.can_fire = FALSE
	SSmillworks.can_fire = FALSE // the test turns it
	for(var/x in 0 to 4)
		for(var/y in 0 to 4)
			var/turf/T = spot(x, y)
			T.ChangeTurf(/turf/open/floor/rock)
	var/datum/fortress_state/fort = GLOB.fortress
	saved["wind"] = fort.wind
	saved["wind_until"] = fort.wind_until
	saved["wet"] = fort.wet_weather
	saved["minutes"] = fort.caravan_minutes
	saved["season"] = fort.applied_season
	saved["surface_z"] = GLOB.surface_z
	saved["sky"] = GLOB.outdoors.sky_areas()
	GLOB.surface_z = run_loc_floor_bottom_left.z
	old_area = run_loc_floor_bottom_left.loc
	GLOB.outdoors.sky = list(old_area)
	fort.applied_season = CALENDAR_SPRING
	fort.wind = WIND_FRESH

/datum/unit_test/fortress_power/Destroy()
	for(var/obj/effect/liquid/L as anything in SSliquids.all_liquids())
		qdel(L)
	for(var/x in 0 to 4)
		for(var/y in 0 to 4)
			var/turf/T = spot(x, y)
			for(var/obj/structure/S in T)
				qdel(S)
			for(var/obj/item/I in T)
				qdel(I)
			T.ChangeTurf(test_turf_type)
	SSliquids.fed_liquids() // drops the feeds
	SSliquids.active.Cut()
	SSliquids.thirsty = FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	fort.wind = saved["wind"]
	fort.wind_until = saved["wind_until"]
	fort.wet_weather = saved["wet"]
	fort.caravan_minutes = saved["minutes"]
	fort.applied_season = saved["season"]
	GLOB.outdoors.sky = saved["sky"]
	GLOB.surface_z = saved["surface_z"]
	SSfortress.can_fire = TRUE
	SSliquids.can_fire = TRUE
	SSmillworks.can_fire = TRUE
	return ..()

/datum/unit_test/fortress_power/proc/spot(x, y)
	RETURN_TYPE(/turf)
	return locate(run_loc_floor_bottom_left.x + x, run_loc_floor_bottom_left.y + y, run_loc_floor_bottom_left.z)

/datum/unit_test/fortress_power/proc/person(turf/T)
	var/mob/living/carbon/human/H = embark_make_dwarf(list("name" = "Urist", "profession" = "Miller"), T)
	allocated += H
	dwarf_ai_take(H) // wakes it
	H.ai_controller.set_ai_status(AI_STATUS_OFF)
	H.drop_all_held_items()
	return H

/// Puts a part on x, y. way is the way it lies.
/datum/unit_test/fortress_power/proc/part(type, x, y, way = SOUTH, storey = 0)
	RETURN_TYPE(/obj/structure)
	var/obj/structure/S = storey_new(type, spot(x, y), storey)
	S.setDir(way)
	return S

/// What the subsystem does between two ticks.
/datum/unit_test/fortress_power/proc/settle()
	SSmillworks.fit()
	SSmillworks.look_at_water()
	SSmillworks.look_again()

/// Has S do its work for that many rounds.
/datum/unit_test/fortress_power/proc/work(obj/structure/S, rounds = 1)
	for(var/i in 1 to rounds)
		SSmillworks.work(S)

/// What is given and taken adds up along the shafts, and the whole train stands still when it falls short.
/datum/unit_test/fortress_power/Run()
	var/obj/structure/millwork/windmill/mill = part(/obj/structure/millwork/windmill, 2, 2)
	settle()
	TEST_ASSERT(mill.turning && mill.train.supply == 2 * POWER_WINDMILL && !mill.train.need, "a windmill turns by itself in a fresh wind")
	var/obj/structure/millwork/axle/axle = part(/obj/structure/millwork/axle, 3, 2, NORTH)
	settle()
	TEST_ASSERT(axle.train != mill.train && !axle.turning, "an axle joins nothing beside it")
	axle.setDir(EAST)
	var/obj/structure/millwork/gears/gears = part(/obj/structure/millwork/gears, 4, 2)
	settle()
	TEST_ASSERT(axle.turning && gears.turning && gears.train == mill.train, "it carries on to its ends")
	TEST_ASSERT_EQUAL(gears.train.need, POWER_AXLE + POWER_GEARS, "and takes a little itself")
	TEST_ASSERT_EQUAL(axle.icon_state, "axle_turning", "it is seen to turn")
	TEST_ASSERT(gears.shaft_ends == WEST && length(gears.shaft_overlays(FALSE)) == 1, "the end of its shaft is seen in the gears")
	var/obj/structure/millwork/axle/up = part(/obj/structure/millwork/axle, 4, 3, NORTH)
	var/obj/structure/quern/millstone/stone = part(/obj/structure/quern/millstone, 4, 4)
	settle()
	TEST_ASSERT(up.turning && stone.turning, "gears carry it round a corner")
	TEST_ASSERT_EQUAL(stone.train.need, 2 * POWER_AXLE + POWER_GEARS + POWER_MACHINE, "a machine takes its share when it is idle too")
	var/obj/structure/screw_pump/pump = part(/obj/structure/screw_pump, 4, 1)
	var/obj/structure/screw_pump/second = part(/obj/structure/screw_pump, 4, 0)
	settle()
	TEST_ASSERT(pump.turning && second.turning, "pumps side by side hand it on")
	TEST_ASSERT_EQUAL(pump.train.need, 37, "all of it needs 37")
	GLOB.fortress.set_wind(WIND_LIGHT)
	settle()
	TEST_ASSERT(!mill.turning && !stone.turning && !pump.turning && pump.train.supply == 20, "too little, and all of it stands still")
	TEST_ASSERT_EQUAL(pump.icon_state, "pump", "it is seen to stand still")
	qdel(pump)
	settle()
	TEST_ASSERT(!second.train.supply && stone.train.supply, "without the pump the one behind it is cut off")
	TEST_ASSERT(stone.turning, "and the rest turns with what is left")
	qdel(axle)
	settle()
	TEST_ASSERT(mill.turning && !stone.turning && !gears.turning, "a gap in the shaft stops what is behind it")
	TEST_ASSERT(!length(SSmillworks.changed) && !length(SSmillworks.unsure), "and then nothing is left to reckon")

/// Upright axles go through floors, and nothing else does but windmills and pumps.
/datum/unit_test/fortress_power/storeys/Run()
	for(var/storey in list(-1, -2))
		for(var/x in 1 to 3)
			storey_place_cell(spot(x, 2), storey)
	var/obj/structure/millwork/windmill/mill = part(/obj/structure/millwork/windmill, 1, 2)
	var/obj/structure/millwork/gears/top = part(/obj/structure/millwork/gears, 1, 2, SOUTH, -1)
	var/obj/structure/millwork/gears/low = part(/obj/structure/millwork/gears, 1, 2, SOUTH, -2)
	settle()
	TEST_ASSERT(top.turning && top.train == mill.train, "a windmill's shaft comes out under its floor")
	TEST_ASSERT(low.train != top.train && !low.turning, "gears don't reach through a floor")
	qdel(top)
	var/obj/structure/millwork/upright_axle/upright = part(/obj/structure/millwork/upright_axle, 1, 2, SOUTH, -1)
	var/obj/structure/millwork/gears/beside = part(/obj/structure/millwork/gears, 2, 2, SOUTH, -1)
	settle()
	TEST_ASSERT(upright.turning && low.turning, "an upright axle does")
	TEST_ASSERT(!beside.turning, "and joins nothing beside it")
	TEST_ASSERT_EQUAL(low.train.need, POWER_AXLE + POWER_GEARS, "two storeys down it takes no more than its parts")
	upright.set_storey(0)
	settle()
	TEST_ASSERT(!low.turning, "taken away it leaves a gap")

/// Gears are let out of line by hand and by cord.
/datum/unit_test/fortress_power/gears/Run()
	part(/obj/structure/millwork/windmill, 1, 2)
	var/obj/structure/millwork/gears/gears = part(/obj/structure/millwork/gears, 2, 2)
	var/obj/structure/quern/millstone/stone = part(/obj/structure/quern/millstone, 3, 2)
	settle()
	TEST_ASSERT(stone.turning, "it turns")
	TEST_ASSERT(mechanism_actuator_on(spot(2, 2), 0) == gears, "a cord can be tied to gears")
	var/obj/structure/mechanism/lever/lever = part(/obj/structure/mechanism/lever, 2, 0)
	lever.links += "0,2"
	lever.pull(TRUE)
	settle()
	TEST_ASSERT(!gears.engaged && !gears.turning && !stone.turning, "a lever thrown over lets them out of line")
	TEST_ASSERT_EQUAL(gears.icon_state, "gears_apart", "which is seen")
	lever.pull(FALSE)
	settle()
	TEST_ASSERT(gears.engaged && stone.turning, "thrown back, it all turns again")
	var/obj/structure/mechanism/pressure_plate/plate = part(/obj/structure/mechanism/pressure_plate, 1, 0)
	plate.links += "1,2"
	plate.pull(null)
	settle()
	TEST_ASSERT(!stone.turning, "a pressure plate puts them the other way")
	var/mob/living/carbon/human/urist = person(spot(2, 1))
	gears.attack_hand(urist)
	settle()
	TEST_ASSERT(gears.engaged && stone.turning, "and so does a hand")

/// What a windmill needs, and how the wind goes.
/datum/unit_test/fortress_power/wind/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/obj/structure/millwork/windmill/mill = part(/obj/structure/millwork/windmill, 2, 2)
	settle()
	TEST_ASSERT_EQUAL(mill.gives, 40, "a fresh wind")
	fort.set_wind(WIND_STILL)
	settle()
	TEST_ASSERT(!mill.gives && !mill.turning, "none")
	fort.set_wind(WIND_LIGHT)
	settle()
	TEST_ASSERT(mill.gives == 20 && mill.turning, "a light one")
	for(var/path in list(/obj/structure/millwork/windmill, /obj/structure/plant/tree/apple))
		var/obj/structure/beside = part(path, 3, 3)
		var/obj/structure/plant/tree/tree = beside
		if(istype(tree))
			mill.power_look()
			TEST_ASSERT(mill.gives, "a sapling is no hindrance")
			tree.set_growthstage(5)
		mill.power_look()
		TEST_ASSERT(!mill.gives && mill.sheltered(), "[beside] takes the wind from it")
		qdel(beside)
		mill.power_look()
		TEST_ASSERT_EQUAL(mill.gives, 20, "until it is gone")
	spot(1, 2).ChangeTurf(/turf/closed/wall)
	fort.check_wind()
	TEST_ASSERT(!mill.gives, "a wall does too")
	spot(1, 2).ChangeTurf(/turf/open/floor/rock)
	var/obj/structure/storey/floor/roof = new(spot(2, 2), 1)
	mill.power_look()
	TEST_ASSERT(!mill.gives, "and so does a roof")
	qdel(roof)
	mill.power_look()
	TEST_ASSERT(mill.gives, "under the open sky it turns")
	var/obj/structure/storey/floor/high = new(spot(4, 4), 2)
	var/obj/structure/millwork/windmill/tall = part(/obj/structure/millwork/windmill, 4, 4, SOUTH, 2)
	settle()
	TEST_ASSERT_EQUAL(tall.gives, 40, "two storeys up it blows fresher")
	qdel(tall)
	qdel(high)

	// It changes a step at a time, when its time has come.
	fort.set_wind(WIND_STILL, 5)
	fort.caravan_minutes += 4
	fort.check_wind()
	TEST_ASSERT_EQUAL(fort.wind, WIND_STILL, "not before")
	var/list/seen = list(0, 0, 0)
	for(var/i in 1 to 200)
		var/before = fort.wind
		fort.caravan_minutes = fort.wind_until
		fort.check_wind()
		TEST_ASSERT(abs(fort.wind - before) <= 1 && fort.wind_until > fort.caravan_minutes, "one step")
		seen[fort.wind + 1]++
	TEST_ASSERT(seen[2] > 20 && seen[3] > 20, "it blows most of the time: [jointext(seen, ", ")]")
	fort.wet_weather = FALSE
	var/dry = fort.wind_chance()
	fort.wet_weather = TRUE
	TEST_ASSERT(fort.wind_chance() > dry, "more in the rain")
	fort.wet_weather = FALSE
	fort.set_wind(WIND_FRESH, 7)
	var/list/record = list()
	fort.wind_save_record(record)
	var/until = fort.wind_until
	fort.set_wind(WIND_STILL)
	fort.wind_load_record(json_decode(json_encode(record)))
	TEST_ASSERT(fort.wind == WIND_FRESH && fort.wind_until == until, "the wind is saved")
	fort.wind_load_record(list())
	TEST_ASSERT_EQUAL(fort.wind, WIND_LIGHT, "older saves have a light one")

/// Water wheels turn in lakes and in water that runs, and stop in ice.
/datum/unit_test/fortress_power/water/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	spot(1, 2).ChangeTurf(/turf/open/water)
	var/obj/structure/millwork/water_wheel/wheel = part(/obj/structure/millwork/water_wheel, 1, 2, SOUTH)
	var/obj/structure/millwork/axle/axle = part(/obj/structure/millwork/axle, 1, 1, SOUTH)
	var/obj/structure/millwork/axle/side = part(/obj/structure/millwork/axle, 2, 2, EAST)
	settle()
	TEST_ASSERT(wheel.gives == 90 && axle.turning, "a wheel in a lake turns")
	TEST_ASSERT(!side.turning, "its shaft goes one way only")
	// Frost, only where winters are cold.
	fort.applied_season = CALENDAR_WINTER
	if(surface_is_frozen())
		SSliquids.season_changed()
		settle()
		TEST_ASSERT(!wheel.gives && !axle.turning, "in ice it stands still")
	fort.applied_season = CALENDAR_SPRING
	SSliquids.season_changed()
	settle()
	TEST_ASSERT(axle.turning, "and it turns when that thaws")
	qdel(wheel)
	qdel(side)
	spot(1, 2).ChangeTurf(/turf/open/floor/rock)

	// Loose water: deep enough, and only while it runs.
	for(var/x in 0 to 4)
		for(var/y in 0 to 4)
			if(x == 0 || y == 0 || x == 4 || y == 4)
				spot(x, y).ChangeTurf(/turf/closed/wall)
	spot(2, 3).set_dug_up()
	spot(3, 3).set_dug_up()
	wheel = part(/obj/structure/millwork/water_wheel, 3, 3, SOUTH)
	settle()
	TEST_ASSERT(!wheel.gives, "a dry channel turns nothing")
	liquid_give(spot(2, 3), 0, LIQUID_WATER, 3)
	liquid_give(spot(3, 3), 0, LIQUID_WATER, 3)
	settle()
	TEST_ASSERT(!wheel.gives && findtext(wheel.idle_reason(), "shallow"), "shallow water doesn't either")
	liquid_give(spot(2, 3), 0, LIQUID_WATER, 4)
	liquid_give(spot(3, 3), 0, LIQUID_WATER, 4)
	TEST_ASSERT(SSmillworks.water_stirred, "the wheels are told when water moves")
	settle()
	TEST_ASSERT(!wheel.gives && findtext(wheel.idle_reason(), "still"), "nor does a pool")
	spot(1, 3).ChangeTurf(/turf/open/water)
	settle()
	TEST_ASSERT_EQUAL(wheel.gives, 90, "but a channel that a lake feeds does")
	spot(1, 3).ChangeTurf(/turf/open/floor/rock)
	settle()
	TEST_ASSERT(!wheel.gives, "until it is cut off")
	var/obj/structure/screw_pump/pump = part(/obj/structure/screw_pump, 2, 2, SOUTH)
	TEST_ASSERT(pump.stroke(), "a pump lifts out of it")
	liquid_give(spot(2, 3), 0, LIQUID_WATER, 7)
	settle()
	TEST_ASSERT_EQUAL(wheel.gives, 90, "and has it run")

/// A pump that power turns lifts by itself.
/datum/unit_test/fortress_power/pump/Run()
	for(var/x in 0 to 4)
		for(var/y in 0 to 4)
			if(x == 0 || y == 0 || x == 4 || y == 4)
				spot(x, y).ChangeTurf(/turf/closed/wall)
	spot(1, 2).set_dug_up()
	liquid_give(spot(1, 2), 0, LIQUID_WATER, 7)
	var/obj/structure/screw_pump/pump = part(/obj/structure/screw_pump, 2, 2, EAST)
	pump.orders = PUMP_ORDER_WORK
	settle()
	TEST_ASSERT(!(pump in SSmillworks.workers), "without power it waits for hands")
	new /obj/structure/storey/stairs(spot(2, 2), 0, 1) // no matter to the pump: its shaft goes through floors
	part(/obj/structure/millwork/upright_axle, 2, 2, SOUTH, 1)
	var/obj/structure/millwork/windmill/mill = part(/obj/structure/millwork/windmill, 2, 2, SOUTH, 2)
	settle()
	TEST_ASSERT(mill.train == pump.train, "a windmill over it drives it through the floors: [mill.sheltered()]")
	TEST_ASSERT(pump.turning && (pump in SSmillworks.workers) && pump.icon_state == "pump_working", "it goes to work")
	work(pump)
	TEST_ASSERT(liquid_at(spot(1, 2), 0)?.depth == 2 && liquid_at(spot(3, 2), 0)?.depth == 5, "it lifts as much as a dwarf at the crank")
	work(pump, 5)
	TEST_ASSERT(pump in SSmillworks.workers, "dry, it goes on looking")
	var/mob/living/carbon/human/urist = person(spot(1, 1))
	TEST_ASSERT(!dwarf_ai_pump(urist, urist.ai_controller), "and no dwarf is sent to its crank")
	pump.work(urist, 1)
	TEST_ASSERT(!pump.turner, "nor needed there")
	GLOB.fortress.set_wind(WIND_STILL)
	mill.gives = 0
	SSmillworks.unsure[mill.train] = TRUE
	settle()
	qdel(liquid_at(spot(3, 2), 0))
	liquid_give(spot(1, 2), 0, LIQUID_WATER, 7)
	work(pump)
	TEST_ASSERT(!(pump in SSmillworks.workers), "when the train stops it rests")
	TEST_ASSERT(dwarf_ai_pump(urist, urist.ai_controller), "and dwarves come to it again")
	urist.ai_controller.CancelActions()

/// A millstone grinds what is in its hopper while it turns, for whoever fills it.
/datum/unit_test/fortress_power/millstone/Run()
	var/obj/structure/quern/millstone/stone = part(/obj/structure/quern/millstone, 2, 2)
	var/mob/living/carbon/human/urist = person(spot(2, 1))
	var/list/wheat = list()
	for(var/i in 1 to 3)
		wheat += new /obj/item/growable/cave_wheat(spot(2, 1))
	stone.attackby(wheat[1], urist)
	stone.attackby(wheat[2], urist)
	settle()
	TEST_ASSERT(length(stone.contents) == 2 && !(stone in SSmillworks.workers), "it holds grain and waits for power")
	var/obj/structure/millwork/windmill/mill = part(/obj/structure/millwork/windmill, 3, 2)
	settle()
	TEST_ASSERT(stone in SSmillworks.workers, "with power it goes to work")
	work(stone, 4)
	TEST_ASSERT(!length(stone.contents) && stone.reagents.get_reagent_amount(/datum/reagent/flour/cave_wheat) == 20, "and grinds it all to flour")
	work(stone)
	TEST_ASSERT(!(stone in SSmillworks.workers), "then it has nothing to do")
	stone.attackby(wheat[3], urist)
	TEST_ASSERT(stone in SSmillworks.workers, "until somebody fills it")
	var/obj/item/growable/dimple_cup/cup = new(spot(2, 1))
	stone.attackby(cup, urist)
	TEST_ASSERT(cup.loc != stone, "it won't mix dye with flour")
	work(stone, 2)
	TEST_ASSERT_EQUAL(stone.reagents.get_reagent_amount(/datum/reagent/flour/cave_wheat), 30, "wheat grinds to flour, whatever else can be ground")
	stone.reagents.add_reagent(/datum/reagent/flour/cave_wheat, 270)
	stone.attackby(new /obj/item/growable/cave_wheat(spot(2, 1)), urist)
	work(stone)
	TEST_ASSERT(length(stone.contents) == 1 && !(stone in SSmillworks.workers), "a full trough stops it")
	var/obj/item/reagent_containers/glass/sack/sack = new(spot(2, 1))
	stone.attackby(sack, urist)
	TEST_ASSERT(sack.reagents.total_volume && (stone in SSmillworks.workers), "scooped out, it goes on")
	stone.reagents.clear_reagents()
	stone.set_fine(FALSE)
	work(stone, 3)
	TEST_ASSERT_EQUAL(stone.reagents.get_reagent_amount(/datum/reagent/grain/cave_wheat), 10, "with its stones set coarse grain stays grain")
	stone.set_fine(TRUE)
	TEST_ASSERT(stone in SSmillworks.workers, "set fine it goes over it again")
	work(stone, 2)
	TEST_ASSERT_EQUAL(stone.reagents.get_reagent_amount(/datum/reagent/flour/cave_wheat), 10, "and makes flour of it")
	stone.reagents.clear_reagents()
	stone.attackby(cup, urist)
	work(stone, 2)
	TEST_ASSERT_EQUAL(stone.reagents.get_reagent_amount(/datum/reagent/dye/blue), 10, "it grinds dye as well")

	// A work order counts what it grinds.
	stone.reagents.clear_reagents()
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/job_order/order = fort.post_workshop_order(urist, "Mill: flour (quern)", /datum/reagent/flour, 1)
	stone.attackby(new /obj/item/growable/barley(spot(2, 1)), urist)
	work(stone, 3)
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_DONE, "a work order counts its flour")

	// Saved, it is full again and turns again.
	stone.keep_fed = TRUE
	stone.fine = FALSE
	stone.attackby(new /obj/item/growable/barley(spot(2, 1)), urist)
	var/list/record = SSworld_save.save_atom(stone)
	qdel(stone)
	settle()
	stone = SSworld_save.load_atom(record, spot(2, 2))
	settle()
	TEST_ASSERT(stone.turning && stone.train == mill.train && stone.keep_fed && !stone.fine, "it comes back as it was set")
	TEST_ASSERT(length(stone.contents) == 1 && stone.reagents.get_reagent_amount(/datum/reagent/flour/barley) == 10, "with what was in it")
	TEST_ASSERT(stone in SSmillworks.workers, "and goes on grinding")

/// The rest of a train is saved too.
/datum/unit_test/fortress_power/saving/Run()
	var/obj/structure/millwork/windmill/mill = part(/obj/structure/millwork/windmill, 1, 2, WEST)
	var/obj/structure/millwork/axle/axle = part(/obj/structure/millwork/axle, 1, 1, NORTH)
	var/obj/structure/millwork/gears/gears = part(/obj/structure/millwork/gears, 1, 0)
	gears.set_engaged(FALSE)
	settle()
	TEST_ASSERT(axle.turning, "it turns before")
	var/list/records = list()
	for(var/obj/structure/S as anything in list(mill, axle, gears))
		TEST_ASSERT(SSworld_save.saveable(S) || !GLOB.world_save_tracking, "[S] is saved")
		records += list(list(SSworld_save.save_atom(S), S.loc))
		qdel(S)
	settle()
	TEST_ASSERT(!length(GLOB.windmills), "none is left")
	for(var/list/record in records)
		SSworld_save.load_atom(record[1], record[2])
	settle()
	mill = locate(/obj/structure/millwork/windmill) in spot(1, 2)
	axle = locate(/obj/structure/millwork/axle) in spot(1, 1)
	gears = locate(/obj/structure/millwork/gears) in spot(1, 0)
	TEST_ASSERT(mill?.dir == WEST && mill.turning, "a windmill faces the same way")
	TEST_ASSERT(axle?.dir == NORTH && axle.turning && axle.icon_state == "axle_turning", "an axle turns again")
	TEST_ASSERT(gears && !gears.engaged && !gears.turning && gears.icon_state == "gears_apart", "and gears stay out of line")

/// Dwarves nobody plays mark out nothing, but build it, and feed a millstone.
/datum/unit_test/fortress_power/dwarves/Run()
	var/mob/living/carbon/human/urist = person(spot(1, 1))
	var/datum/ai_controller/dwarf/mind = urist.ai_controller
	var/obj/structure/quern/quern = part(/obj/structure/quern, 0, 2)
	var/obj/structure/quern/millstone/stone = part(/obj/structure/quern/millstone, 2, 2)
	settle()
	TEST_ASSERT(dwarf_ai_find_mill(urist, mind, /datum/reagent/flour) == quern, "a millstone that stands still is no use")
	var/obj/structure/millwork/windmill/mill = part(/obj/structure/millwork/windmill, 3, 2)
	settle()
	TEST_ASSERT(dwarf_ai_find_mill(urist, mind, /datum/reagent/flour) == stone, "one that turns is better than a quern")
	var/obj/item/growable/cave_wheat/wheat = new(spot(1, 1))
	urist.put_in_active_hand(wheat)
	TEST_ASSERT(dwarf_ai_mill_quern(urist, mind), "a dwarf goes to feed it")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/bench_quern_load/millstone) in mind.current_behaviors, "with the wheat in hand")
	mind.CancelActions()
	mind.blackboard["dwarf_failed"] = list()
	var/datum/ai_behavior/dwarf_need/bench_quern_load/millstone/load = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/bench_quern_load/millstone)
	TEST_ASSERT(load.use(urist, mind, stone) && (wheat in stone.contents), "it goes into the hopper")
	TEST_ASSERT(!dwarf_ai_mill_quern(urist, mind), "while it grinds there is nothing to do")
	work(stone, 3)
	var/obj/item/reagent_containers/glass/sack/sack = new(spot(1, 1))
	urist.put_in_active_hand(sack)
	TEST_ASSERT(dwarf_ai_mill_quern(urist, mind), "then somebody comes for the flour")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/millstone_scoop) in mind.current_behaviors, "with a sack")
	mind.CancelActions()
	mind.blackboard["dwarf_failed"] = list()
	var/datum/ai_behavior/dwarf_need/millstone_scoop/scoop = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/millstone_scoop)
	TEST_ASSERT(scoop.use(urist, mind, stone), "and scoops it out")
	TEST_ASSERT(!stone.reagents.total_volume && sack.reagents.get_reagent_amount(/datum/reagent/flour/cave_wheat) == 10, "all of it")
	urist.drop_all_held_items()
	qdel(sack)

	// For beer they set its stones coarse.
	urist.put_in_active_hand(new /obj/item/growable/barley(spot(1, 1)))
	TEST_ASSERT(dwarf_ai_mill_quern(urist, mind, want_grain_only = TRUE), "a brewer goes there too")
	mind.CancelActions()
	mind.blackboard["dwarf_failed"] = list()
	load.use(urist, mind, stone)
	TEST_ASSERT(!stone.fine, "and sets the stones coarse")
	work(stone, 2)
	TEST_ASSERT_EQUAL(stone.reagents.get_reagent_amount(/datum/reagent/grain/barley), 10, "for grain")
	stone.reagents.clear_reagents()

	// Only with orders do they feed it unasked.
	urist.put_in_active_hand(new /obj/item/growable/barley(spot(1, 1)))
	TEST_ASSERT(!dwarf_ai_feed_millstone(urist, mind), "nobody feeds it without orders")
	stone.keep_fed = TRUE
	stone.set_fine(TRUE)
	TEST_ASSERT(dwarf_ai_feed_millstone(urist, mind), "but with them they do")
	mind.CancelActions()
	mind.blackboard["dwarf_failed"] = list()
	mill.gives = 0
	SSmillworks.unsure[mill.train] = TRUE
	settle()
	TEST_ASSERT(!dwarf_ai_feed_millstone(urist, mind), "though not while it stands still")
	urist.drop_all_held_items()
	qdel(mill)
	qdel(quern)
	qdel(stone)

	// They build it all from blueprints.
	var/obj/item/builder_hammer/hammer = new(spot(1, 1))
	var/obj/structure/blueprint/axle/plan = part(/obj/structure/blueprint/axle, 2, 1)
	urist.put_in_active_hand(hammer)
	var/obj/item/stack/sheet/planks/planks = new(spot(1, 2), 5)
	TEST_ASSERT(dwarf_ai_find_blueprint_mat(urist, mind, plan, /obj/item/stack/sheet/planks) == planks, "they find planks for it")
	plan.add_material(urist, planks)
	part(/obj/structure/millwork/gears, 3, 1)
	plan.build_time = 0.1 SECONDS
	plan.attackby(hammer, urist)
	var/obj/structure/millwork/axle/axle = locate() in spot(2, 1)
	TEST_ASSERT(axle && QDELETED(plan), "an axle is built")
	settle()
	TEST_ASSERT(axle.dir & (EAST | WEST), "and lies the way that joins something")
	TEST_ASSERT_EQUAL(length(axle.train.parts), 2, "it is joined to the gears")
	var/obj/structure/blueprint/gears/second = part(/obj/structure/blueprint/gears, 2, 1)
	TEST_ASSERT_EQUAL(second.in_the_way(), axle, "two parts don't fit on a tile")

	// A wheel is built in water, from the bank.
	spot(1, 2).ChangeTurf(/turf/open/water)
	var/obj/structure/blueprint/water_wheel/wheel_plan = part(/obj/structure/blueprint/water_wheel, 1, 2, NORTH)
	wheel_plan.add_material(urist, new /obj/item/stack/sheet/planks(spot(1, 1), 8))
	wheel_plan.add_material(urist, new /obj/item/ingot(spot(1, 1)))
	wheel_plan.build_time = 0.1 SECONDS
	wheel_plan.attackby(hammer, urist)
	var/obj/structure/millwork/water_wheel/wheel = locate() in spot(1, 2)
	settle()
	TEST_ASSERT(wheel?.dir == NORTH && wheel.turning, "a wheel stands in the lake and turns")

	// The hammer marks through loose water.
	spot(0, 0).set_dug_up()
	liquid_give(spot(0, 0), 0, LIQUID_WATER, 7)
	var/obj/effect/liquid/L = liquid_at(spot(0, 0), 0)
	hammer.selected_blueprint = /obj/structure/blueprint/water_wheel
	L.attackby(hammer, urist)
	TEST_ASSERT(locate(/obj/structure/blueprint/water_wheel) in spot(0, 0), "a blueprint is marked out under water")

/// Evil land: every region has its own rain and fog, foul rain dirties and hurts whoever is out in it, fog
/// harms whom it reaches and spares whoever is indoors, bodies left outside rise and those buried, burned or
/// butchered don't, and all of it saves.
/datum/unit_test/evil_land
	var/list/saved = list()
	var/list/saved_site = list()
	var/area/old_area
	var/list/turf/ground = list()

/datum/unit_test/evil_land/proc/kept_vars()
	return list("caravan_minutes", "applied_season", "wet_weather", "foul_weather", "weather_until", "fog_due", "memorials", "unburied_since", "fortress_ghosts")

/datum/unit_test/evil_land/proc/set_up(evil = 100)
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/name in kept_vars())
		saved[name] = fort.vars[name]
	var/datum/embark_site/site = embark_site()
	for(var/name in list("evil", "evil_rain", "evil_fog", "seed"))
		saved_site[name] = site.vars[name]
	saved["surface_z"] = GLOB.surface_z
	saved["sky"] = GLOB.outdoors.sky_areas()
	var/turf/base = run_loc_floor_bottom_left
	GLOB.surface_z = base.z
	old_area = base.loc
	GLOB.outdoors.sky = list(old_area)
	fort.wet_weather = FALSE
	fort.foul_weather = FALSE
	fort.applied_season = CALENDAR_SPRING
	fort.memorials = list()
	fort.unburied_since = list()
	fort.fortress_ghosts = list()
	site.evil = evil

/datum/unit_test/evil_land/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	QDEL_LIST(fort.fog_banks)
	fort.fog_banks = list()
	for(var/name in saved_site)
		embark_site().vars[name] = saved_site[name]
	for(var/name in kept_vars())
		fort.vars[name] = saved[name]
	GLOB.outdoors.shine("#ffffff", 255)
	old_area.set_base_lighting(initial(old_area.base_lighting_color), initial(old_area.base_lighting_alpha))
	GLOB.outdoors.sky = saved["sky"]
	GLOB.surface_z = saved["surface_z"]
	for(var/turf/T as anything in ground)
		T.ChangeTurf(ground[T])
	return ..()

/datum/unit_test/evil_land/proc/make_ground(turf/T, path)
	ground[T] ||= T.type
	return T.ChangeTurf(path)

/datum/unit_test/evil_land/proc/spot(across, up)
	var/turf/base = run_loc_floor_bottom_left
	return locate(base.x + across, base.y + up, base.z)

/datum/unit_test/evil_land/proc/make_dwarf(turf/T, name = "Test Dwarf")
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, T)
	H.set_species(/datum/species/dwarf)
	H.real_name = name
	H.name = name
	GLOB.dwarf_list |= H
	return H

/datum/unit_test/evil_land/Run()
	set_up()
	test_sites()
	test_world()
	test_look()
	test_rain()
	test_fog()

/datum/unit_test/evil_land/proc/test_sites()
	var/datum/embark_site/site = new
	TEST_ASSERT_EQUAL(site.evil_strength(), 0, "A site nobody chose is not evil")
	TEST_ASSERT(!site.foul_rain() && !site.fog_kind(), "And has no foul rain or fog")
	site.evil = EVIL_LAND - 1
	TEST_ASSERT_EQUAL(site.evil_strength(), 0, "Land is evil from [EVIL_LAND] up")
	site.evil = EVIL_LAND
	var/mild = site.evil_strength()
	site.evil = 100
	TEST_ASSERT(mild > 0 && site.evil_strength() == 1, "And at its worst at 100")
	site.seed = 12345
	TEST_ASSERT(site.foul_rain() && site.foul_rain() == site.foul_rain() && site.fog_kind(), "A site from before the kinds has them by its seed")
	TEST_ASSERT(isnull(site.load(list("evil" = 80, "evil_rain" = "slime", "evil_fog" = "numbing"))), "A site may name its rain and fog")
	TEST_ASSERT_EQUAL(site.foul_rain().id, "slime", "The rain it names falls")
	TEST_ASSERT_EQUAL(site.fog_kind().id, "numbing", "The fog it names comes")
	TEST_ASSERT(site.load(list("evil_rain" = "tea")), "But not any rain at all")
	TEST_ASSERT(length(foul_rains()) >= 3 && length(evil_fogs()) >= 3, "There are several kinds of both")

/datum/unit_test/evil_land/proc/test_world()
	var/datum/fortress_world/world_map = new
	world_map.width = 8
	world_map.height = 8
	world_map.seed = 77
	world_map.evil = list()
	for(var/i in 1 to 64)
		world_map.evil += 10
	for(var/i in list(1, 2, 10, 11)) // one region, corner to corner
		world_map.evil[i] = 70
	world_map.evil[64] = 90
	TEST_ASSERT_EQUAL(length(world_map.evil_site(30)), 0, "Other land has no foul rain or fog")
	TEST_ASSERT_EQUAL(length(world_map.evil_lines(30)), 0, "And the map says nothing of it")
	TEST_ASSERT_EQUAL(world_map.evil_region(11), world_map.evil_region(1), "Evil tiles that touch are one region")
	TEST_ASSERT_NOTEQUAL(world_map.evil_region(64), world_map.evil_region(1), "Others are another")
	TEST_ASSERT_EQUAL(json_encode(world_map.evil_site(11)), json_encode(world_map.evil_site(1)), "A region has one rain and one fog")
	world_map.evil_regions = null
	TEST_ASSERT_EQUAL(json_encode(world_map.evil_site(2)), json_encode(world_map.evil_site(10)), "And keeps them")
	TEST_ASSERT_EQUAL(length(world_map.evil_lines(1)), 3, "The map tells of the rain, the fog and the dead")
	var/list/seen = list()
	for(var/seed in 1 to 60)
		world_map.seed = seed
		var/list/site = world_map.evil_site(64)
		seen["[site["evil_rain"]]"] = TRUE
		seen["[site["evil_fog"]]"] = TRUE
	TEST_ASSERT_EQUAL(length(seen), length(foul_rains()) + length(evil_fogs()), "Every kind turns up somewhere")

/datum/unit_test/evil_land/proc/test_look()
	TEST_ASSERT_EQUAL(surface_look(), "blight", "Evil land has withered grass")
	var/turf/open/floor/dirt/grass/meadow = make_ground(spot(4, 4), /turf/open/floor/dirt/grass)
	TEST_ASSERT(findtext(meadow.icon_state, "blight-") && icon_exists(meadow.icon, meadow.icon_state), "New grass there is withered: [meadow.icon_state]")
	var/obj/structure/plant/tree/apple/tree = allocate(/obj/structure/plant/tree/apple, spot(3, 4))
	for(var/stage in 1 to 7)
		TEST_ASSERT(icon_exists(tree.icon, "apple-[stage]-bare"), "A bare apple tree has a picture at stage [stage]")
	GLOB.outdoors.shine("#ffffff", 255)
	TEST_ASSERT(GLOB.outdoors.brightness() < 0.92 && GLOB.outdoors.brightness() > 0.6, "The light is duller there: [GLOB.outdoors.brightness()]")
	embark_site().evil = 0
	TEST_ASSERT(surface_look() != "blight", "Other land is green")
	TEST_ASSERT(!blighted_tree(tree), "With leaves on its trees")
	GLOB.outdoors.shine("#ffffff", 255)
	TEST_ASSERT_EQUAL(GLOB.outdoors.brightness(), 1, "And bright")
	embark_site().evil = 100

/datum/unit_test/evil_land/proc/test_rain()
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/embark_site/site = embark_site()
	var/turf/out = spot(1, 1)
	var/turf/indoors = spot(3, 1)
	indoors.roofed = TRUE
	TEST_ASSERT(fort.foul_chance() > 50, "Foul rain is common in the worst land")
	for(var/id in foul_rains())
		site.evil_rain = id
		fort.set_weather(TRUE, 4, TRUE)
		TEST_ASSERT_EQUAL(fort.falling(), FALLING_FOUL, "Foul rain falls")
		var/datum/foul_rain/rain = foul_rains()[id]
		TEST_ASSERT(findtext(fort.outdoors_text(), rain.name), "The hour tells of it")
		var/mob/living/carbon/human/wet = make_dwarf(out)
		var/mob/living/carbon/human/dry = make_dwarf(indoors)
		for(var/i in 1 to 40)
			fort.rain_down()
		var/datum/component/filth/filth = wet.GetComponent(/datum/component/filth)
		TEST_ASSERT(filth && filth.id == id, "[id] leaves filth on whoever is out in it")
		TEST_ASSERT(wet.overlays_standing[FILTH_LAYER], "Which shows")
		TEST_ASSERT(!dry.GetComponent(/datum/component/filth) && !dry.getFireLoss(), "But not on whoever is under a roof")
		var/datum/component/mood/mood = wet.GetComponent(/datum/component/mood)
		if(mood)
			TEST_ASSERT(mood.mood_events["weather"] && mood.mood_events["filth"], "They mind it")
		switch(id)
			if("slime")
				TEST_ASSERT(wet.has_syndrome(/datum/syndrome/slime_sickness), "Slime makes sick")
			if("stinging")
				TEST_ASSERT(wet.getFireLoss() > 10 && wet.stat != DEAD, "Bile blisters, but kills nobody: [wet.getFireLoss()]")
		var/datum/reagents/bucket = new(50)
		bucket.my_atom = wet
		bucket.add_reagent(/datum/reagent/water, 30)
		bucket.expose(wet, TOUCH)
		TEST_ASSERT(!wet.GetComponent(/datum/component/filth) && !wet.overlays_standing[FILTH_LAYER], "Water washes it off")
		if(mood)
			TEST_ASSERT(!mood.mood_events["filth"], "And the thought with it")
		bucket.my_atom = null
		qdel(bucket)
	var/datum/fortress_state/other = new
	other.weather_load_record(json_decode(json_encode(fort.weather_save_record(list()))))
	TEST_ASSERT_EQUAL(other.falling(), FALLING_FOUL, "Foul rain saves")
	fort.set_weather(FALSE)
	TEST_ASSERT(!fort.falling() && !fort.foul_weather, "And stops")
	site.evil = 0
	fort.set_weather(TRUE, 4, TRUE)
	TEST_ASSERT_NOTEQUAL(fort.falling(), FALLING_FOUL, "It never falls on other land")
	fort.set_weather(FALSE)
	site.evil = 100
	indoors.roofed = FALSE

/datum/unit_test/evil_land/proc/test_fog()
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/embark_site/site = embark_site()
	fort.fog_due = null
	fort.check_fog()
	TEST_ASSERT(fort.fog_due > fort.caravan_minutes, "The first fog takes its time")
	var/turf/out = spot(2, 2)
	var/turf/indoors = spot(2, 3)
	indoors.roofed = TRUE
	for(var/id in evil_fogs())
		site.evil_fog = id
		var/mob/living/carbon/human/caught = make_dwarf(out)
		var/mob/living/carbon/human/safe = make_dwarf(indoors)
		var/datum/fog_bank/bank = fort.send_fog(out, EAST)
		TEST_ASSERT(bank && bank.middle.x < out.x + 1, "Fog comes from upwind")
		bank.middle = out
		bank.left = 40
		for(var/i in 1 to 10)
			bank.way = NONE // it stands still over them
			bank.drift()
		TEST_ASSERT(bank.holds(caught), "It lies where it came to")
		TEST_ASSERT(!bank.holds(safe), "But not under a roof")
		TEST_ASSERT(evil_weather_at(out, 0) && !evil_weather_at(indoors, 0), "Whoever knows it stays in")
		TEST_ASSERT(!safe.getToxLoss() && !safe.getBruteLoss() && !safe.IsSleeping(), "It harms nobody indoors")
		switch(id)
			if("choking")
				TEST_ASSERT(caught.getToxLoss() > 5 && caught.has_syndrome(/datum/syndrome/fog_cough), "It chokes")
			if("numbing")
				TEST_ASSERT(caught.IsSleeping(), "It puts to sleep")
			if("withering")
				TEST_ASSERT(caught.getBruteLoss() > 5, "It withers")
				caught.death()
				bank.drift()
				TEST_ASSERT(caught.walks_undead(), "Whoever dies in it gets up at once")
				qdel(caught.loc)
		var/list/puffs = bank.puffs.Copy()
		bank.left = 0
		for(var/i in 1 to 10)
			if(!QDELETED(bank))
				bank.drift()
		TEST_ASSERT(QDELETED(bank) && !length(fort.fog_banks), "It thins out and is gone")
		for(var/obj/effect/evil_fog/puff as anything in puffs)
			TEST_ASSERT(QDELETED(puff), "Every puff of it")
	var/list/record = fort.weather_save_record(list())
	TEST_ASSERT_EQUAL(record["weather"]["fog"], fort.fog_due, "When the next one comes saves")
	indoors.roofed = FALSE

// ---- the dead -----------------------------------------------------------------------------------------

/datum/unit_test/evil_land/dead/Run()
	set_up()
	test_rising()
	test_beasts()
	test_burying()
	test_burning()
	test_saving()

/datum/unit_test/evil_land/dead/proc/test_rising()
	var/datum/fortress_state/fort = GLOB.fortress
	var/turf/out = spot(1, 1)
	var/mob/living/carbon/human/body = make_dwarf(out, "Test Walker")
	body.death()
	TEST_ASSERT(body.can_rise(), "A body under the sky may rise")
	out.roofed = TRUE
	TEST_ASSERT(!body.can_rise(), "One under a roof does not")
	out.roofed = FALSE
	fort.wake_the_dead(1 MINUTES)
	TEST_ASSERT(!body.walks_undead(), "It lies for a while first")
	fort.wake_the_dead(3 MINUTES)
	var/mob/living/simple_animal/hostile/undead/risen/walker = body.loc
	TEST_ASSERT(istype(walker), "Then it gets up")
	TEST_ASSERT(findtext(walker.name, "Test Walker") && length(walker.overlays), "And looks like whoever it was")
	TEST_ASSERT_EQUAL(walker.limb_masks, body.dna.species.limb_masks, "With limbs of their kind")
	fort.check_ghosts()
	TEST_ASSERT(isnull(fort.unburied_since[REF(body)]), "No ghost comes while it walks")
	walker.forceMove(spot(2, 2))
	walker.death()
	TEST_ASSERT_EQUAL(body.loc, spot(2, 2), "Struck down, the body lies where it fell")
	TEST_ASSERT(QDELETED(walker) && body.stat == DEAD, "And is dead")
	fort.wake_the_dead(10 MINUTES)
	TEST_ASSERT(body.walks_undead(), "It may rise again")
	qdel(body.loc)
	embark_site().evil = 20
	TEST_ASSERT(!body.can_rise(), "Nobody rises where the land is not evil")
	embark_site().evil = 100

/datum/unit_test/evil_land/dead/proc/test_beasts()
	for(var/path in list(/mob/living/simple_animal/goat, /mob/living/simple_animal/chicken, /mob/living/simple_animal/sheep, /mob/living/simple_animal/hostile/bear, /mob/living/simple_animal/hostile/troll))
		var/mob/living/simple_animal/beast = allocate(path, spot(3, 3))
		beast.death()
		TEST_ASSERT(beast.can_rise(), "A dead [beast.name] may rise")
		var/mob/living/simple_animal/hostile/undead/risen/walker = beast.rise_from_death()
		TEST_ASSERT(walker && icon_exists(walker.icon, walker.icon_state) && !findtext(walker.icon_state, "dead"), "And looks alive: [walker?.icon_state]")
		TEST_ASSERT(walker.health > 0 && walker.melee_damage_upper > 0, "And can fight")
		walker.death()
		TEST_ASSERT(beast.stat == DEAD && isturf(beast.loc), "Its body can be butchered then")
		qdel(beast)
	for(var/path in typesof(/mob/living/simple_animal/hostile/undead/beast))
		var/mob/living/simple_animal/hostile/undead/beast/beast = allocate(path, spot(3, 3))
		TEST_ASSERT(icon_exists(beast.icon, beast.icon_state), "[path] has a picture")
		TEST_ASSERT_EQUAL(beast.health, beast.sturdy, "[path] is as sturdy as it should be")
		beast.death()
		var/obj/item/bone = locate(/obj/item/stack/sheet/bone) in spot(3, 3)
		TEST_ASSERT(QDELETED(beast) && bone, "[path] falls to bones")
		QDEL_NULL(bone)
	TEST_ASSERT_EQUAL(length(evil_wildlife(list())), 3, "Dead beasts roam evil land")
	embark_site().evil = 0
	TEST_ASSERT_EQUAL(length(evil_wildlife(list())), 0, "And no other")
	embark_site().evil = 100

/datum/unit_test/evil_land/dead/proc/test_burying()
	var/datum/fortress_state/fort = GLOB.fortress
	var/turf/hard = spot(1, 3)
	var/turf/soil = make_ground(spot(2, 3), /turf/open/floor/dirt)
	TEST_ASSERT(!grave_ground(hard) && grave_ground(soil), "Graves are dug in soil")
	var/mob/living/carbon/human/body = make_dwarf(soil, "Test Buried")
	var/mob/living/carbon/human/digger = make_dwarf(hard, "Test Digger")
	body.death()
	var/obj/item/shovel/shovel = allocate(/obj/item/shovel)
	digger.put_in_active_hand(shovel)
	digger.a_intent = INTENT_HELP
	shovel.toolspeed = 0.02
	body.attackby(shovel, digger)
	var/obj/structure/grave/grave = body.loc
	TEST_ASSERT(istype(grave), "A shovel buries a body")
	TEST_ASSERT(findtext(grave.name, "Test Buried"), "The grave has a name")
	TEST_ASSERT(fort.laid_to_rest(body) && !body.can_rise(), "And whoever lies in it is at rest")
	TEST_ASSERT(!grave_ground(soil), "One grave to a tile")
	grave.attackby(shovel, digger)
	TEST_ASSERT(QDELETED(grave) && body.loc == soil, "A shovel opens it again")
	digger.a_intent = INTENT_HARM
	TEST_ASSERT(!body.tend_body(shovel, digger), "Whoever means harm digs no graves")

/datum/unit_test/evil_land/dead/proc/test_burning()
	var/turf/there = make_ground(spot(4, 1), /turf/open/floor/dirt/grass)
	var/mob/living/carbon/human/body = make_dwarf(there, "Test Burned")
	var/obj/item/clothing/under/tunic/tunic = new(there)
	body.equip_to_slot_if_possible(tunic, ITEM_SLOT_ICLOTHING)
	body.death()
	var/obj/effect/fortress_fire/fire = new(there)
	fire.burn_tile()
	var/datum/component/pyre/pyre = body.GetComponent(/datum/component/pyre)
	TEST_ASSERT(pyre, "A body in a fire burns")
	if(!QDELETED(fire))
		qdel(fire)
	TEST_ASSERT(!body.can_rise(), "And doesn't get up")
	TEST_ASSERT(pyre.burn(10 SECONDS), "For a while")
	pyre.burn(60 SECONDS)
	TEST_ASSERT(QDELETED(body) && (locate(/obj/effect/decal/cleanable/ash) in there), "Until only ash is left")
	TEST_ASSERT(!QDELETED(tunic) && tunic.loc == there, "And what it had on")
	TEST_ASSERT(!(locate(/obj/effect/pyre_flames) in there), "The flames are gone too")
	qdel(tunic)
	for(var/obj/effect/decal/cleanable/ash/ash in there)
		qdel(ash)

/datum/unit_test/evil_land/dead/proc/test_saving()
	var/turf/soil = spot(2, 3)
	if(!istype(soil, /turf/open/floor/dirt))
		soil = make_ground(soil, /turf/open/floor/dirt)
	var/mob/living/carbon/human/body = make_dwarf(soil, "Test Saved")
	body.death()
	var/obj/structure/grave/grave = allocate(/obj/structure/grave, soil)
	grave.take_in(body)
	var/list/record = json_decode(json_encode(SSworld_save.save_dwarf(body)))
	var/mob/living/carbon/human/again = SSworld_save.load_dwarf(record)
	TEST_ASSERT_EQUAL(again.loc, grave, "Whoever is buried is buried after a load")
	qdel(again)
	grave.open_up()
	body.rise_from_death()
	TEST_ASSERT(body.walks_undead(), "The body rises")
	record = json_decode(json_encode(SSworld_save.save_dwarf(body)))
	again = SSworld_save.load_dwarf(record)
	TEST_ASSERT(again.stat == DEAD && again.loc == soil, "After a load it lies there")
	GLOB.fortress.wake_the_dead(1)
	TEST_ASSERT(again.walks_undead(), "But is soon up again")
	qdel(again.loc)
	qdel(again)
	qdel(body.loc)

// ---- what dwarves do about it ---------------------------------------------------------------------------

/datum/unit_test/evil_land/dwarves/Run()
	set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	embark_site().evil_rain = "stinging"
	var/turf/shed = spot(4, 1)
	shed.roofed = TRUE
	var/mob/living/carbon/human/H = make_dwarf(spot(1, 1), "Test Runner")
	var/datum/ai_controller/dwarf/controller = new(H)
	H.ai_controller = controller
	controller.set_ai_status(AI_STATUS_OFF)
	TEST_ASSERT(!dwarf_ai_shelter(H, controller), "Nobody runs from a clear sky")
	fort.set_weather(TRUE, 5, TRUE)
	TEST_ASSERT(dwarf_ai_shelter(H, controller), "Foul rain sends a dwarf in")
	var/list/found = dwarf_ai_shelter_spot(H, controller)
	TEST_ASSERT_EQUAL(found?[1], shed, "To the nearest roof")
	H.forceMove(shed)
	TEST_ASSERT(!dwarf_ai_shelter(H, controller), "Where it stays")
	TEST_ASSERT(!dwarf_ai_can_step(H, shed, spot(3, 1), 0, 0), "It doesn't walk back out")
	controller.blackboard["dwarf_threat"] = H
	TEST_ASSERT(dwarf_ai_can_step(H, shed, spot(3, 1), 0, 0), "Unless it runs for its life")
	controller.blackboard["dwarf_threat"] = null
	fort.set_weather(FALSE)
	shed.roofed = FALSE

	// Filth.
	H.AddComponent(/datum/component/filth, "blood")
	var/obj/structure/barrel/barrel = allocate(/obj/structure/barrel, spot(3, 1))
	barrel.reagents.add_reagent(/datum/reagent/water, 30)
	TEST_ASSERT(dwarf_ai_wash(H, controller), "A dirty dwarf goes to wash")
	var/datum/ai_behavior/dwarf_need/wash/washing = new
	washing.use(H, controller, barrel)
	TEST_ASSERT(!H.GetComponent(/datum/component/filth), "And is clean")

	// The dead.
	var/turf/soil = make_ground(spot(2, 3), /turf/open/floor/dirt)
	var/mob/living/carbon/human/body = make_dwarf(soil, "Test Fallen")
	body.death()
	embark_site().evil = 0
	TEST_ASSERT(!dwarf_ai_should_bury(body), "Friends have a while to say goodbye")
	body.timeofdeath = world.time - 10 MINUTES
	TEST_ASSERT(dwarf_ai_should_bury(body), "Then the dead are buried anywhere")
	body.timeofdeath = world.time
	embark_site().evil = 100
	TEST_ASSERT(dwarf_ai_should_bury(body), "And at once in evil land")
	TEST_ASSERT(!dwarf_ai_bury(H, controller), "Without a shovel or a sarcophagus nobody can")
	var/obj/item/shovel/shovel = allocate(/obj/item/shovel)
	H.put_in_active_hand(shovel)
	shovel.toolspeed = 0.02
	H.forceMove(spot(1, 3))
	controller.blackboard["dwarf_failed"] = null
	TEST_ASSERT(dwarf_ai_bury(H, controller), "With a shovel a dwarf buries the body")
	TEST_ASSERT(dwarf_ai_start_grave(H, controller, body), "It starts to dig")
	var/deadline = world.time + 5 SECONDS
	while(!istype(body.loc, /obj/structure/grave) && world.time < deadline)
		stoplag(1)
	TEST_ASSERT(istype(body.loc, /obj/structure/grave), "And the body is in the ground")
	var/obj/structure/grave/grave = body.loc
	grave?.open_up()

	var/obj/structure/closet/crate/sarcophagus/coffin = allocate(/obj/structure/closet/crate/sarcophagus, spot(4, 3))
	TEST_ASSERT_EQUAL(dwarf_ai_coffin_for(H, controller, body), coffin, "A free sarcophagus comes first")
	var/datum/ai_behavior/dwarf_need/take_body/taking = new
	TEST_ASSERT(taking.use(H, controller, body) && H.pulling == body, "The body is pulled along")
	H.forceMove(spot(3, 3))
	H.start_pulling(body)
	var/datum/ai_behavior/dwarf_need/lay_in_coffin/laying = new
	TEST_ASSERT(laying.use(H, controller, coffin), "And laid in it")
	TEST_ASSERT(body.loc == coffin && coffin.locked && fort.laid_to_rest(body), "Where it is at rest")
	coffin.locked = FALSE
	coffin.open()

/// A meadow under the open sky for the hunting tests, and what they change put back after them.
/datum/unit_test/hunting
	/// A level of its own, made once.
	var/static/ground
	var/area/surface/meadow
	var/turf/corner
	var/list/turf/tiles
	var/old_surface
	var/list/old_wild
	var/list/old_kinds
	var/list/old_tracks
	var/list/kept = list()

/datum/unit_test/hunting/New()
	. = ..()
	SSfortress.can_fire = FALSE
	SSwildlife.can_fire = FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/name in list("hunting_mode", "hunting_spared", "hunters_most", "hunting_lacks", "hunters", "game_home", "wet_weather", "siege", "work_details", "work_overrides", "stockpiles", "caravan_minutes"))
		kept[name] = fort.vars[name]
	fort.hunting_spared = list("bear", "spider", "crab")
	fort.hunters = list()
	fort.game_home = list()
	fort.work_details = list()
	fort.work_overrides = list()
	fort.stockpiles = list()
	fort.wet_weather = FALSE
	fort.siege = null
	old_wild = SSwildlife.wild
	old_kinds = SSwildlife.kinds_by_z
	old_tracks = SSwildlife.tracks
	SSwildlife.wild = list()
	SSwildlife.tracks = list()

/// Lays the meadow out: a level of grass by day.
/datum/unit_test/hunting/proc/lay_out()
	if(!ground)
		var/datum/space_level/level = SSmapping.add_new_zlevel("Meadow", list())
		ground = level.z_value
	corner = locate(1, 1, ground)
	meadow = new /area/surface()
	tiles = block(corner, locate(world.maxx, world.maxy, ground))
	old_surface = GLOB.surface_z
	GLOB.surface_z = ground
	GLOB.outdoors.sky_areas() // looks them up the first time
	GLOB.outdoors.sky += meadow
	for(var/turf/T as anything in tiles)
		T.ChangeTurf(/turf/open/floor/dirt/grass)
		meadow.contents += T
	SSwildlife.kinds_by_z = list("[corner.z]:0" = list(new /datum/wildlife_kind(/mob/living/simple_animal/goat, 10, 2, 2)))
	GLOB.fortress.caravan_minutes = 1
	GLOB.outdoors.pass_time(GLOB.fortress, 0)

/datum/unit_test/hunting/proc/at(x, y)
	return locate(corner.x + x, corner.y + y, corner.z)

/// A wild animal that stands still until it is asked.
/datum/unit_test/hunting/proc/wild_one(type, x, y, still = TRUE)
	RETURN_TYPE(/mob/living/simple_animal)
	var/mob/living/simple_animal/A = allocate(type, at(x, y))
	SSwildlife.adopt(A)
	if(still)
		A.toggle_ai(AI_OFF)
	return A

/datum/unit_test/hunting/proc/person(x, y, level = SKILL_EXP_NONE)
	RETURN_TYPE(/mob/living/carbon/human)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, at(x, y))
	H.set_species(/datum/species/dwarf)
	H.set_experience(/datum/skill/hunting, level, TRUE)
	return H

/datum/unit_test/hunting/Destroy()
	for(var/thing in allocated)
		qdel(thing)
	QDEL_LIST(SSwildlife.wild)
	for(var/obj/effect/animal_track/track as anything in SSwildlife.tracks.Copy())
		qdel(track)
	SSwildlife.wild = old_wild
	SSwildlife.kinds_by_z = old_kinds
	SSwildlife.tracks = old_tracks
	SSwildlife.startling = null
	SSwildlife.can_fire = TRUE
	for(var/name in kept)
		GLOB.fortress.vars[name] = kept[name]
	GLOB.outdoors.pass_time(GLOB.fortress, 0)
	SSfortress.can_fire = TRUE
	if(meadow)
		GLOB.surface_z = old_surface
		GLOB.outdoors.sky -= meadow
		for(var/turf/T as anything in tiles)
			for(var/atom/movable/AM as anything in T)
				qdel(AM)
			var/area/rest = GLOB.areas_by_type[world.area]
			rest.contents += T
		qdel(meadow)
	return ..()

/datum/unit_test/hunting/Run()
	return

/// How much H has learned of hunting.
/datum/unit_test/hunting/proc/hunting_learned(mob/living/carbon/human/H)
	var/datum/skill/S = H.get_skill(/datum/skill/hunting)
	return S.experience

/// The orders: when, what and how many, who is given it by name, what is never game, and the save.
/datum/unit_test/hunting/orders/Run()
	lay_out()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/simple_animal/goat = wild_one(/mob/living/simple_animal/goat, 3, 3)
	var/mob/living/simple_animal/bear = wild_one(/mob/living/simple_animal/hostile/bear, 8, 8)
	TEST_ASSERT(fort.is_game(goat), "a wild goat is game")
	TEST_ASSERT(!fort.is_game(bear), "a bear is left alone unless told")
	TEST_ASSERT(fort.toggle_hunting_spared("bear"), "the leader can order bears hunted")
	TEST_ASSERT(fort.is_game(bear), "then they are game")
	TEST_ASSERT(!fort.toggle_hunting_spared("troll") && !fort.toggle_hunting_spared(list("goat")), "there is no order for anything else")
	fort.toggle_hunting_spared("goat")
	TEST_ASSERT(!fort.is_game(goat), "goats can be spared")
	fort.toggle_hunting_spared("goat")
	var/mob/living/simple_animal/pet = allocate(/mob/living/simple_animal/goat, at(4, 4))
	TEST_ASSERT(!fort.is_game(pet), "an animal that wasn't born wild is no game")
	goat.pasture_name = "Test"
	TEST_ASSERT(!fort.is_game(goat), "nor is one in a pasture")
	goat.pasture_name = null
	goat.follow_key = "somebody"
	TEST_ASSERT(!fort.is_game(goat), "nor one that follows somebody")
	goat.follow_key = null
	goat.tame = TRUE
	TEST_ASSERT(!fort.is_game(goat), "nor a tame one")
	goat.tame = FALSE
	var/mob/living/carbon/human/herder = person(3, 4)
	herder.start_pulling(goat, supress_message = TRUE)
	TEST_ASSERT(!fort.is_game(goat), "nor one that somebody leads")
	herder.stop_pulling()

	TEST_ASSERT(!fort.set_hunting_mode("sometimes"), "there are three ways to hunt")
	fort.set_hunting_mode(HUNT_NEVER)
	TEST_ASSERT(!fort.wants_game(), "never means never")
	fort.set_hunting_mode(HUNT_ALWAYS)
	TEST_ASSERT(fort.wants_game(), "always means always")
	fort.set_hunting_mode(HUNT_SHORT)
	fort.hunting_lacks = null
	TEST_ASSERT(!fort.wants_game(), "nobody goes out while there is enough")
	fort.hunting_lacks = "meat"
	TEST_ASSERT(fort.wants_game(), "but they do when it is short")
	for(var/i in 1 to 3)
		var/mob/living/simple_animal/chicken/dead = allocate(/mob/living/simple_animal/chicken, at(1, i))
		dead.death()
		fort.game_home += WEAKREF(dead)
	TEST_ASSERT(!fort.wants_game(), "or when three carcasses wait at home")
	fort.game_home = list()
	fort.set_hunters_most(99)
	TEST_ASSERT_EQUAL(fort.hunters_most, HUNTERS_MOST, "no more hunters than a fortress can have")
	TEST_ASSERT(!fort.set_hunters_most("many"), "a number is a number")

	fort.default_work_detail()
	TEST_ASSERT(can_work_labor(herder, FORTRESS_LABOR_HUNT), "anybody may hunt at first")
	TEST_ASSERT(!labor_given_by_name(herder, FORTRESS_LABOR_HUNT), "but nobody was made a hunter")
	var/datum/work_detail/hunters = fort.add_work_detail("Hunters", list(FORTRESS_LABOR_HUNT))
	TEST_ASSERT(!can_work_labor(herder, FORTRESS_LABOR_HUNT), "a group keeps hunting to itself")
	fort.toggle_work_detail_member(hunters, herder)
	TEST_ASSERT(labor_given_by_name(herder, FORTRESS_LABOR_HUNT), "whoever is in it was made a hunter")

	fort.set_hunters_most(3)
	fort.set_hunting_mode(HUNT_ALWAYS)
	var/list/record = json_decode(json_encode(fort.hunting_save_record(list()) || list("hunting" = list("mode" = fort.hunting_mode, "spared" = fort.hunting_spared, "most" = fort.hunters_most))))
	var/datum/fortress_state/other = new
	other.hunting_load_record(record)
	TEST_ASSERT_EQUAL(other.hunting_mode, HUNT_ALWAYS, "the save keeps when they hunt")
	TEST_ASSERT_EQUAL(other.hunters_most, 3, "and how many")
	TEST_ASSERT(!("bear" in other.hunting_spared) && ("spider" in other.hunting_spared), "and what")
	other.hunting_load_record(list())
	TEST_ASSERT_EQUAL(other.hunting_mode, HUNT_ALWAYS, "a save from before leaves it")

/// How game notices people: later when they walk, stand or are skilled, never with grain in hand; and how it bolts.
/datum/unit_test/hunting/prey/Run()
	lay_out()
	var/mob/living/simple_animal/goat = wild_one(/mob/living/simple_animal/goat, 20, 20)
	var/mob/living/simple_animal/mate = wild_one(/mob/living/simple_animal/goat, 22, 21)
	var/mob/living/simple_animal/hen = wild_one(/mob/living/simple_animal/chicken, 21, 19)
	var/mob/living/carbon/human/H = person(20, 13)
	H.limb_stepped_at = world.time
	H.m_intent = MOVE_INTENT_RUN
	var/running = game_notices_from(H, goat)
	H.m_intent = MOVE_INTENT_WALK
	var/walking = game_notices_from(H, goat)
	TEST_ASSERT(walking < running, "somebody who walks is noticed later")
	H.limb_stepped_at = world.time - 1 MINUTES
	TEST_ASSERT(game_notices_from(H, goat) < walking, "somebody who stands still later yet")
	H.limb_stepped_at = world.time
	H.set_experience(/datum/skill/hunting, SKILL_EXP_LEGEND, TRUE)
	TEST_ASSERT(game_notices_from(H, goat) <= walking * 0.6, "a skilled hunter gets close")
	H.set_experience(/datum/skill/hunting, SKILL_EXP_NONE, TRUE)
	var/obj/item/growable/barley/grain = allocate(/obj/item/growable/barley, H.loc)
	H.put_in_hands(grain)
	H.a_intent = INTENT_HELP
	TEST_ASSERT_EQUAL(game_notices_from(H, goat), 0, "somebody with grain scares none")
	qdel(grain)

	// Seven tiles off it doesn't mind somebody who walks, but it does somebody who runs.
	TEST_ASSERT(!goat.wild_sense.think() || !goat.wild_sense.alarm, "it grazes on")
	H.m_intent = MOVE_INTENT_RUN
	SSwildlife.startling = null
	goat.wild_sense.think()
	TEST_ASSERT(goat.wild_sense.alarm > 0 && !goat.wild_sense.bolting(), "it looks up")
	for(var/i in 1 to 4)
		goat.wild_sense.think()
	TEST_ASSERT(goat.wild_sense.bolting(), "then it bolts")
	TEST_ASSERT(mate.wild_sense.bolting(), "and its herd with it")
	TEST_ASSERT(!hen.wild_sense.bolting(), "but not the hen")
	TEST_ASSERT(get_dist(goat.wild_sense.bolts_to, H) > get_dist(goat, H), "away from who scared it")
	var/turf/from = goat.loc
	sleep(2 SECONDS)
	TEST_ASSERT(get_dist(from, goat) >= 3, "it runs")
	goat.wild_sense.bolts_until = 0
	H.forceMove(run_loc_floor_bottom_left)
	SSwildlife.startling = null
	goat.wild_sense.think()
	TEST_ASSERT(!goat.wild_sense.bolting(), "and stops")
	for(var/i in 1 to 5)
		goat.wild_sense.think()
	TEST_ASSERT_EQUAL(goat.wild_sense.alarm, 0, "and calms down")

	// Hurt it bolts at once, slower the worse it is, and whoever took it unawares learns from it.
	H.forceMove(get_step(goat, NORTH))
	H.a_intent = INTENT_HARM
	var/lag = goat.wild_sense.bolt_lag()
	var/obj/item/spear/spear = allocate(/obj/item/spear, H.loc)
	H.put_in_active_hand(spear)
	goat.adjustBruteLoss(goat.maxHealth * 0.5)
	SEND_SIGNAL(goat, COMSIG_PARENT_ATTACKBY, spear, H)
	sleep(0.3 SECONDS)
	TEST_ASSERT(goat.wild_sense.bolting(), "a blow makes it bolt")
	TEST_ASSERT(goat.wild_sense.bolt_lag() > lag, "a hurt one is slower")
	var/learned = hunting_learned(H)
	TEST_ASSERT(learned > 0, "the hunter learns from a blow that came unseen")
	goat.death()
	TEST_ASSERT(hunting_learned(H) > learned, "and from the kill")
	TEST_ASSERT(goat.wild_born, "the body is game")
	// What was tamed bolts no more.
	mate.tame = TRUE
	TEST_ASSERT(SSwildlife.claimed(mate), "a tamed goat is nobody's game")
	SSwildlife.release(mate)
	TEST_ASSERT(!mate.wild_sense && !mate.wild_born, "and minds nobody")

/// Tracks: where they are left, what one reads in them, and that they don't pile up.
/datum/unit_test/hunting/tracks/Run()
	lay_out()
	var/mob/living/simple_animal/goat = wild_one(/mob/living/simple_animal/goat, 2, 5)
	for(var/i in 1 to 30)
		goat.Move(get_step(goat, EAST), EAST)
	TEST_ASSERT_EQUAL(length(goat.wild_sense.tracks), 8, "an animal has only so many tracks")
	var/obj/effect/animal_track/track = goat.wild_sense.tracks[8]
	TEST_ASSERT_EQUAL(track.dir, EAST, "they point where it went")
	TEST_ASSERT_EQUAL(track.icon_state, "hoof", "a goat leaves hooves")
	TEST_ASSERT(!findtext(track.reads_as(SKILL_LEVEL_NONE), "goat"), "somebody who never hunted can't tell what it was")
	TEST_ASSERT(findtext(track.reads_as(SKILL_LEVEL_NONE), "east"), "but sees where it went")
	TEST_ASSERT(findtext(track.reads_as(SKILL_LEVEL_NOVICE), "goat"), "a hunter can tell")
	TEST_ASSERT(findtext(track.reads_as(SKILL_LEVEL_ADEQUATE), "fresh"), "a better one how old they are")
	TEST_ASSERT(findtext(track.reads_as(SKILL_LEVEL_PROFICIENT), "near"), "and a good one whether it is still about")
	for(var/look in list("hoof", "bird", "paw", "claws", "foot"))
		TEST_ASSERT(icon_exists(track.icon, look) && icon_exists(track.icon, "[look]_blood"), "[look] has no picture")
	goat.adjustBruteLoss(goat.maxHealth * 0.5)
	goat.Move(get_step(goat, NORTH), NORTH)
	goat.Move(get_step(goat, NORTH), NORTH)
	goat.Move(get_step(goat, NORTH), NORTH)
	track = goat.wild_sense.tracks[length(goat.wild_sense.tracks)]
	TEST_ASSERT(track.bloody, "a hurt animal leaves blood")

	var/mob/living/carbon/human/H = person(39, 39)
	var/told = jointext(track.examine(H), " ")
	TEST_ASSERT(findtext(told, "closer"), "nobody reads tracks from afar")
	TEST_ASSERT_EQUAL(hunting_learned(H), 0, "or learns from it")
	H.forceMove(get_step(track, NORTH))
	track.examine(H)
	var/learned = hunting_learned(H)
	TEST_ASSERT(learned > 0, "from near one learns")
	track.examine(H)
	TEST_ASSERT_EQUAL(hunting_learned(H), learned, "once")
	GLOB.fortress.wet_weather = TRUE
	for(var/i in 1 to 40)
		SSwildlife.wash_tracks()
	TEST_ASSERT_EQUAL(length(SSwildlife.tracks), 0, "rain washes them away")

	// The rock of a floor takes none.
	goat.forceMove(run_loc_floor_bottom_left)
	goat.wild_sense.track_at = null
	goat.Move(get_step(goat, EAST), EAST)
	TEST_ASSERT_EQUAL(length(SSwildlife.tracks), 0, "rock takes no tracks")

/// Game comes about for hunters nobody plays, a smaller share of it, and never more than all hunters may have.
/datum/unit_test/hunting/spawning/Run()
	lay_out()
	var/mob/living/carbon/human/H = person(20, 20)
	TEST_ASSERT_EQUAL(length(SSwildlife.visitors()), 0, "nobody is about")
	var/datum/hunting_trip/trip = new
	trip.home = H.loc
	H.hunting_trip = trip
	GLOB.fortress.hunters |= WEAKREF(H)
	var/list/visitors = SSwildlife.visitors()
	TEST_ASSERT_EQUAL(length(visitors), 1, "a hunter counts")
	for(var/i in 1 to 40)
		SSwildlife.cycle(visitors)
	TEST_ASSERT_EQUAL(length(SSwildlife.wild), SSwildlife.hunter_share, "and gets a hunter's share")
	SSwildlife.cycle(list(list(H.loc, 0)))
	TEST_ASSERT(length(SSwildlife.wild) > SSwildlife.hunter_share, "a player in the same place gets more")
	var/cap = SSwildlife.hunter_cap
	SSwildlife.hunter_cap = 2
	QDEL_LIST(SSwildlife.wild)
	SSwildlife.wild = list()
	for(var/i in 1 to 40)
		SSwildlife.cycle(visitors)
	TEST_ASSERT_EQUAL(length(SSwildlife.wild), 2, "all hunters together have only so much")
	SSwildlife.hunter_cap = cap
	trip.homeward = TRUE
	visitors = SSwildlife.visitors()
	TEST_ASSERT_EQUAL(length(visitors), 0, "none comes for somebody on the way home")
	SSwildlife.cycle(visitors)
	TEST_ASSERT_EQUAL(length(SSwildlife.wild), 0, "and what nobody hunts goes")
	trip.finish(H)
	TEST_ASSERT(!H.hunting_trip && H.next_hunt > world.time, "then the hunter rests")

/// A dwarf nobody plays: when it goes out and turns back, and a whole hunt from the bow on the ground to the meat.
/datum/unit_test/hunting/hunter/Run()
	lay_out()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Track", "profession" = "Mason"), at(20, 8))
	allocated += dwarf
	dwarf.unequip_everything()
	for(var/obj/item/I in dwarf.loc)
		qdel(I)
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	controller.set_ai_status(AI_STATUS_OFF) // step by step at first
	dwarf.set_experience(/datum/skill/hunting, SKILL_EXP_MASTER, TRUE)
	dwarf.set_experience(/datum/skill/ranged/bow, SKILL_EXP_MASTER, TRUE)
	dwarf.set_experience(/datum/skill/skinning, SKILL_EXP_LEGEND, TRUE)
	dwarf.set_experience(/datum/skill/butchering, SKILL_EXP_MASTER, TRUE)
	fort.set_hunting_mode(HUNT_ALWAYS)
	TEST_ASSERT(!dwarf_ai_go_hunting(dwarf, controller), "nobody hunts with bare hands")
	dwarf.next_hunt = 0
	var/obj/item/gun/bow/bow = allocate(/obj/item/gun/bow, at(21, 8))
	TEST_ASSERT(!dwarf_ai_go_hunting(dwarf, controller), "or with a bow and nothing to shoot")
	dwarf.next_hunt = 0
	var/obj/item/storage/quiver/quiver = allocate(/obj/item/storage/quiver/arrows/full/steel, at(19, 8))
	TEST_ASSERT(dwarf_ai_go_hunting(dwarf, controller) && !dwarf.hunting_trip, "with both in reach it gets ready")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fetch_tool) in controller.current_behaviors, "first the bow")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	dwarf_ai_take_item(dwarf, bow, controller)
	TEST_ASSERT(dwarf_ai_go_hunting(dwarf, controller), "then the arrows")
	var/datum/ai_behavior/dwarf_need/take_quiver/take = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/take_quiver)
	TEST_ASSERT(take in controller.current_behaviors, "in their quiver")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	TEST_ASSERT(take.use(dwarf, controller, quiver) && quiver.loc == dwarf, "it puts the quiver on")

	fort.wet_weather = TRUE
	TEST_ASSERT(!dwarf_ai_go_hunting(dwarf, controller), "nobody goes out in the rain")
	fort.wet_weather = FALSE
	dwarf.next_hunt = 0
	fort.caravan_minutes = 12
	GLOB.outdoors.pass_time(fort, 0)
	TEST_ASSERT(!dwarf_ai_go_hunting(dwarf, controller), "or by night")
	fort.caravan_minutes = 1
	GLOB.outdoors.pass_time(fort, 0)
	dwarf.next_hunt = 0
	fort.hunting_spared += "goat"
	TEST_ASSERT(!dwarf_ai_go_hunting(dwarf, controller), "or for what is spared")
	fort.hunting_spared -= "goat"
	dwarf.next_hunt = 0
	fort.set_work_override(dwarf, FORTRESS_LABOR_HUNT, FALSE)
	TEST_ASSERT(!dwarf_ai_go_hunting(dwarf, controller), "or when it may not")
	fort.set_work_override(dwarf, FORTRESS_LABOR_HUNT, null)
	TEST_ASSERT(dwarf_ai_go_hunting(dwarf, controller), "on a fine day it goes")
	var/datum/hunting_trip/trip = dwarf.hunting_trip
	TEST_ASSERT(trip && trip.seeking() && (dwarf in fort.hunters_out()), "it is out hunting")
	TEST_ASSERT(istype(get_area(trip.ground), /area/surface), "under the open sky")
	TEST_ASSERT(!dwarf_ai_go_hunting(dwarf, controller), "one hunt at a time")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	fort.caravan_minutes = 12
	GLOB.outdoors.pass_time(fort, 0)
	dwarf_ai_on_hunt(dwarf, controller)
	TEST_ASSERT(dwarf.hunting_trip ? trip.homeward : TRUE, "it turns back at nightfall")
	controller.CancelActions()
	trip.finish(dwarf)
	fort.caravan_minutes = 1
	GLOB.outdoors.pass_time(fort, 0)
	controller.blackboard["dwarf_failed"] = list()

	// A bear in sight ends the hunt, unless bears are hunted.
	dwarf.next_hunt = 0
	dwarf_ai_go_hunting(dwarf, controller)
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	trip = dwarf.hunting_trip
	var/mob/living/simple_animal/bear = wild_one(/mob/living/simple_animal/hostile/bear, 20, 13)
	TEST_ASSERT(!dwarf_ai_faces_game(dwarf, controller, bear), "nobody faces a bear unasked")
	fort.toggle_hunting_spared("bear")
	TEST_ASSERT(dwarf_ai_faces_game(dwarf, controller, bear), "a hunter told to does")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_fight/hunt) in controller.current_behaviors, "and fights")
	fort.toggle_hunting_spared("bear")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	qdel(bear)
	trip.finish(dwarf)

	// Now the whole of it, by itself.
	dwarf.next_hunt = 0
	var/obj/item/kitchen/knife/knife = allocate(/obj/item/kitchen/knife, at(20, 7))
	wild_one(/mob/living/simple_animal/goat, 20, 28, FALSE)
	wild_one(/mob/living/simple_animal/goat, 21, 29, FALSE)
	TEST_ASSERT(dwarf_ai_go_hunting(dwarf, controller), "it goes out again")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	dwarf.hunting_trip.ground = at(20, 24)
	fort.set_work_override(dwarf, FORTRESS_LABOR_HUNT, TRUE)
	fort.set_hunters_most(1)
	controller.set_ai_status(AI_STATUS_ON)
	var/brought = FALSE
	var/list/stages = list()
	for(var/i in 1 to 240)
		sleep(1 SECONDS)
		dwarf.set_nutrition(NUTRITION_LEVEL_FED)
		dwarf.set_hydration(400)
		if(length(fort.carcasses_home()))
			brought = TRUE
		if(dwarf.hunting_trip?.body)
			stages |= "body"
		if(brought && storey_locate_at(/obj/item/food/meat/slab, get_turf(knife), 0))
			break
		if(brought && !length(fort.carcasses_home()))
			break
	log_test("hunt: [english_list(stages)], [length(SSwildlife.wild)] wild, brought [brought], dwarf at [dwarf.x - corner.x],[dwarf.y - corner.y] trip [dwarf.hunting_trip ? "on" : "over"] snags [dwarf.hunting_trip?.snags] doing [english_list(controller.current_behaviors)]")
	TEST_ASSERT(brought, "it brings its kill home")
	var/meat = 0
	for(var/turf/T as anything in tiles)
		for(var/obj/item/food/meat/slab/slab in T)
			meat++
	TEST_ASSERT(meat, "and there is meat")
	controller.set_ai_status(AI_STATUS_OFF)
	dwarf.unequip_everything()
	GLOB.dwarf_list -= dwarf

/// The body comes down the ladder with the hunter who drags it.
/datum/unit_test/hunting/ladder/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/turf/top = locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z)
	for(var/turf/T as anything in list(top, get_step(top, EAST), get_step(get_step(top, EAST), EAST), locate(top.x + 3, top.y, top.z)))
		allocate(/obj/structure/storey/dug, T, -1)
	allocate(/obj/structure/storey/ladder, top, 0, -1)
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Lug", "profession" = "Hunter"), get_step(top, NORTH))
	allocated += dwarf
	TEST_ASSERT(dwarf_ai_loaded_bow(dwarf), "a hunter comes with a bow and arrows")
	TEST_ASSERT(dwarf_ai_hunting_blade(dwarf), "and a knife")
	var/mob/living/simple_animal/goat = allocate(/mob/living/simple_animal/goat, get_step(dwarf, NORTH))
	goat.wild_born = TRUE
	goat.death()
	fortress_wake_dwarf(dwarf)
	dwarf_ai_take(dwarf)
	var/datum/hunting_trip/trip = new
	trip.home = locate(top.x + 3, top.y, top.z)
	trip.home_storey = -1
	trip.ground = dwarf.loc
	trip.body = WEAKREF(goat)
	trip.ends_at = world.time + 5 MINUTES
	dwarf.hunting_trip = trip
	fort.set_work_override(dwarf, FORTRESS_LABOR_HUNT, TRUE)
	for(var/i in 1 to 30)
		sleep(1 SECONDS)
		if(length(fort.carcasses_home()))
			break
	TEST_ASSERT_EQUAL(length(fort.carcasses_home()), 1, "it brings the body home")
	TEST_ASSERT_EQUAL(storey_of(goat), -1, "down the ladder")
	TEST_ASSERT(!dwarf.hunting_trip && !goat.pulledby, "and lets go of it")
	dwarf_ai_release(dwarf)
	dwarf.unequip_everything()
	GLOB.dwarf_list -= dwarf

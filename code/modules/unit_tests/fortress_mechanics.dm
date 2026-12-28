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
	var/before = GLOB.fortress.created_wealth
	record_created_wealth(iron)
	TEST_ASSERT_EQUAL(GLOB.fortress.created_wealth, before + 120, "Recording a made item should add its worth")
	GLOB.fortress.created_wealth = before

/// An arrow slit lets a shot from right behind it through, while the wall still stops people.
/datum/unit_test/fortification/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/wall_spot = locate(base.x + 2, base.y + 2, base.z)
	var/turf/closed/wall/stone/wall = wall_spot.ChangeTurf(/turf/closed/wall/stone)
	var/obj/projectile/shot = allocate(/obj/projectile, locate(base.x + 2, base.y + 1, base.z))
	shot.starting = get_turf(shot)
	TEST_ASSERT(!wall.CanPass(shot, NORTH), "A plain wall should stop a shot")
	wall.set_fortified(NORTH)
	TEST_ASSERT(!wall.opacity, "A wall with an arrow slit should be seen through")
	TEST_ASSERT(wall.CanPass(shot, NORTH), "A shot from right behind the slit should pass")
	var/mob/living/carbon/human/archer = allocate(/mob/living/carbon/human, locate(base.x + 2, base.y + 1, base.z))
	TEST_ASSERT(!wall.CanPass(archer, NORTH), "A wall with an arrow slit should still stop people")
	wall.ChangeTurf(test_turf_type)

/// A broken wall leaves a floor players know, also after a save, and never the generator's green template tile.
/datum/unit_test/broken_wall_floor/Run()
	for(var/turf/closed/wall/path as anything in typesof(/turf/closed/wall))
		TEST_ASSERT(!ispath(initial(path.baseturfs), /turf/open/genturf), "[path] stands on ungenerated turf")
	var/turf/spot = locate(run_loc_floor_bottom_left.x + 2, run_loc_floor_bottom_left.y + 2, run_loc_floor_bottom_left.z)
	var/turf/closed/wall/wall = spot.ChangeTurf(/turf/closed/wall/stone)
	wall.dismantle_wall()
	TEST_ASSERT(istype(spot, /turf/open/floor/rock), "A broken wall with nothing known under it left [spot.type]")

	spot.ChangeTurf(/turf/open/floor/wooden, /turf/open/floor/dirt)
	spot.PlaceOnTop(/turf/closed/wall/wooden)
	var/list/cell = json_decode(json_encode(list("turf" = SSworld_save.save_atom_turf(spot))))
	spot.ChangeTurf(/turf/open/floor/dirt/grass)
	SSworld_save.load_cell(spot, cell)
	GLOB.world_save_dirty -= spot
	TEST_ASSERT(istype(spot, /turf/closed/wall/wooden), "The wall loads")
	wall = spot
	wall.dismantle_wall()
	TEST_ASSERT(istype(spot, /turf/open/floor/wooden), "A wall broken after a load left [spot.type], not the floor it was built on")
	spot.ScrapeAway()
	TEST_ASSERT(istype(spot, /turf/open/floor/dirt), "Floor dug up after a load left [spot.type], not the dirt under it")

	spot.ChangeTurf(/turf/open/floor/bigtiles, /turf/open/floor/dirt)
	cell = json_decode(json_encode(list("turf" = SSworld_save.save_atom_turf(spot))))
	spot.ChangeTurf(/turf/open/floor/dirt/grass)
	SSworld_save.load_cell(spot, cell)
	GLOB.world_save_dirty -= spot
	spot.ScrapeAway()
	TEST_ASSERT(istype(spot, /turf/open/floor/dirt), "Paving dug up after a load left [spot.type], not the dirt under it")

	spot.ChangeTurf(/turf/open/floor/bigtiles, /turf/open/floor/dirt)
	cell = json_decode(json_encode(list("turf" = SSworld_save.save_atom_turf(spot))))
	SSworld_save.load_cell(spot, cell)
	TEST_ASSERT_EQUAL(length(spot.baseturfs), length(spot.baseturf_materials), "Each layer under a loaded floor has its materials")
	cell["turf"]["b"] = list("/turf/no/longer/in/the/game")
	SSworld_save.load_cell(spot, cell)
	GLOB.world_save_dirty -= spot
	TEST_ASSERT(ispath(islist(spot.baseturfs) ? spot.baseturfs[1] : spot.baseturfs, /turf), "A layer the game no longer has is dropped")
	for(var/obj/item/stack/sheet/sheets in spot)
		qdel(sheets)
	spot.ChangeTurf(test_turf_type)

/// A mined tile with no wall or rock near it is unsupported; a wall nearby holds the ceiling up.
/datum/unit_test/cave_in_support/Run()
	var/turf/center = locate(run_loc_floor_bottom_left.x + 2, run_loc_floor_bottom_left.y + 2, run_loc_floor_bottom_left.z)
	TEST_ASSERT(cave_in_unsupported(center, 1), "An open 3x3 should be unsupported")
	var/turf/side = locate(center.x + 1, center.y, center.z)
	side.ChangeTurf(/turf/closed/wall/stone)
	TEST_ASSERT(!cave_in_unsupported(center, 1), "A wall beside the tile should hold the ceiling up")
	side.ChangeTurf(test_turf_type)

/// No forgotten beast wakes before dwarves dig on the deepest level.
/datum/unit_test/forgotten_beast_needs_breach/Run()
	var/old_breach = GLOB.deep_breach_turf
	var/old_wealth = GLOB.fortress.created_wealth
	GLOB.deep_breach_turf = null
	GLOB.fortress.created_wealth = 100000
	var/datum/round_event_control/forgotten_beast/control = new
	control.earliest_start = -INFINITY
	control.min_players = 0
	TEST_ASSERT(!control.canSpawnEvent(10), "A forgotten beast should not wake before the deep caverns are breached")
	GLOB.deep_breach_turf = run_loc_floor_bottom_left
	TEST_ASSERT(control.canSpawnEvent(10), "A forgotten beast should wake once the deep caverns are breached and the fortress is rich")
	GLOB.deep_breach_turf = old_breach
	GLOB.fortress.created_wealth = old_wealth
	qdel(control)
	var/mob/living/simple_animal/hostile/cave_dragon/forgotten/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/forgotten)
	TEST_ASSERT(findtext(beast.name, " the Forgotten Beast"), "A forgotten beast should get a name of its own")
	TEST_ASSERT(beast.body_plan, "A forgotten beast should wake with a body")
	var/list/pictures = icon_states(beast.icon)
	for(var/plan in list("spider", "blob", "brute"))
		beast.set_body_plan(plan)
		TEST_ASSERT(beast.icon_state in pictures, "A forgotten [plan] should have a picture")
		TEST_ASSERT(beast.icon_dead in pictures, "A forgotten [plan] should have a dead picture")
	beast.death(FALSE)
	TEST_ASSERT_EQUAL(beast.icon_state, "forgotten_brute_dead", "A dead forgotten beast should look dead")

/// A murder hole drops what is let go through it on whoever stands under it, and pours containers on them.
/datum/unit_test/murder_hole/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/under = locate(base.x + 3, base.y + 3, base.z)
	var/obj/structure/murder_hole/hole = allocate(/obj/structure/murder_hole, base)
	var/mob/living/carbon/human/defender = allocate(/mob/living/carbon/human, base)
	var/mob/living/carbon/human/raider = allocate(/mob/living/carbon/human, under)
	var/obj/item/stone = allocate(/obj/item/stack/sheet/stone, base)
	defender.put_in_active_hand(stone)
	hole.drop(stone, defender, under)
	TEST_ASSERT_EQUAL(get_turf(stone), under, "A dropped stone should land under the hole")
	TEST_ASSERT(raider.getBruteLoss() > 0, "A dropped stone should hurt whoever stands under the hole")
	var/obj/item/reagent_containers/glass/bucket = allocate(/obj/item/reagent_containers/glass/bucket, base)
	bucket.reagents.add_reagent(/datum/reagent/water, 50)
	hole.pour(bucket, defender, under)
	TEST_ASSERT_EQUAL(bucket.reagents.total_volume, 20, "A pour should empty 30 units through the hole")
	var/obj/effect/temp_visual/pouring/stream = locate() in under
	TEST_ASSERT_EQUAL(stream?.icon_state, "fall", "And be seen coming down under it")

/// The fortress title follows population and created wealth, and only counts exports once there is trade.
/datum/unit_test/fortress_titles/Run()
	var/datum/fortress_state/fort = new
	TEST_ASSERT_EQUAL(fort.earned_title(10, 5000, 0), FORTRESS_TITLE_HAMLET, "10 dwarves and 5000 wealth should make a hamlet")
	TEST_ASSERT_EQUAL(fort.earned_title(9, 5000, 0), FORTRESS_TITLE_OUTPOST, "9 dwarves should stay an outpost")
	TEST_ASSERT_EQUAL(fort.earned_title(30, 5000, 0), FORTRESS_TITLE_HAMLET, "Population alone should not raise the title past what the wealth allows")
	TEST_ASSERT_EQUAL(fort.earned_title(20, 100000, 0), FORTRESS_TITLE_TOWN, "20 dwarves and 100000 wealth should make a town")
	fort.trade_enabled = TRUE
	TEST_ASSERT_EQUAL(fort.earned_title(20, 100000, 0), FORTRESS_TITLE_OUTPOST, "Once trade exists, exports should count too")
	fort.trade_enabled = FALSE
	fort.title = FORTRESS_TITLE_VILLAGE
	TEST_ASSERT(!fort.update_title(), "A title should never drop")
	TEST_ASSERT_EQUAL(fort.title, FORTRESS_TITLE_VILLAGE, "A title should never drop")
	qdel(fort)

/// Goblins leave outposts alone and raid from hamlet on.
/datum/unit_test/goblin_raid_needs_hamlet/Run()
	var/old_title = GLOB.fortress.title
	var/datum/round_event_control/goblin_raid/control = new
	control.earliest_start = -INFINITY
	control.min_players = 0
	GLOB.fortress.title = FORTRESS_TITLE_OUTPOST
	TEST_ASSERT(!control.canSpawnEvent(10), "Goblins should not raid an outpost")
	GLOB.fortress.title = FORTRESS_TITLE_HAMLET
	TEST_ASSERT(control.canSpawnEvent(10), "Goblins should raid a hamlet")
	GLOB.fortress.title = old_title
	qdel(control)

/// An order goes from posted to claimed to done, and the one who did it is named in the chronicle.
/datum/unit_test/job_board_orders/Run()
	var/datum/fortress_state/fort = new
	var/mob/living/carbon/human/poster = allocate(/mob/living/carbon/human)
	var/mob/living/carbon/human/worker = allocate(/mob/living/carbon/human)
	var/mob/living/carbon/human/other = allocate(/mob/living/carbon/human)
	worker.real_name = "Urist"
	var/datum/job_order/order = fort.post_order(poster, "10 iron bars")
	TEST_ASSERT(order, "With no leader alive, any dwarf should be able to post an order")
	TEST_ASSERT(fort.claim_order(worker, order), "An open order should be claimable")
	TEST_ASSERT(!fort.claim_order(other, order), "A claimed order should not be claimed twice")
	TEST_ASSERT(!fort.finish_order(other, order), "Only the claimant should mark an order done")
	TEST_ASSERT(fort.finish_order(worker, order), "The claimant should mark the order done")
	TEST_ASSERT(!fort.confirm_order(other, order), "Only the poster or leader should check an order off")
	TEST_ASSERT(fort.confirm_order(poster, order), "The poster should check the order off")
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_DONE, "A checked order should be done")
	var/list/entry = fort.chronicle[fort.chronicle.len]
	TEST_ASSERT(findtext(entry["text"], "Urist"), "The chronicle should name who finished the order")
	TEST_ASSERT(!fort.post_order(poster, "<>"), "An order with no text should not be posted")
	qdel(fort)

/// The mayor is elected by vote, leads the fortress and can appoint a manager who posts orders.
/datum/unit_test/fortress_nobles/Run()
	var/datum/fortress_state/fort = new
	var/mob/living/carbon/human/alice = allocate(/mob/living/carbon/human)
	var/mob/living/carbon/human/bob = allocate(/mob/living/carbon/human)
	var/mob/living/carbon/human/cara = allocate(/mob/living/carbon/human)
	alice.real_name = "Alice"
	bob.real_name = "Bob"
	fort.title = FORTRESS_TITLE_VILLAGE
	TEST_ASSERT(fort.needs_election(), "A village without a mayor should hold an election")
	fort.election = new
	for(var/mob/M in list(alice, bob, cara))
		fort.election.candidates[fortress_member_key(M)] = WEAKREF(M)
	fort.cast_vote(alice, bob)
	fort.cast_vote(cara, bob)
	fort.cast_vote(bob, alice)
	TEST_ASSERT_EQUAL(fort.finish_election(), bob, "The dwarf with the most votes should be elected")
	TEST_ASSERT(fort.holds_position(bob, FORTRESS_POSITION_MAYOR), "The winner should be mayor")
	TEST_ASSERT(fort.is_leader(bob), "The mayor should lead the fortress")
	TEST_ASSERT(!fort.needs_election(), "No election should follow right after one")
	TEST_ASSERT(!fort.can_post_orders(alice), "An ordinary dwarf should not post orders while the fortress has a leader")
	fort.set_position(FORTRESS_POSITION_MANAGER, alice)
	TEST_ASSERT(fort.can_post_orders(alice), "The manager should post orders")
	fort.set_position(FORTRESS_POSITION_MANAGER, null)
	TEST_ASSERT(!fort.holds_position(alice, FORTRESS_POSITION_MANAGER), "An emptied position should have no holder")
	fort.set_position(FORTRESS_POSITION_MAYOR, null)
	fort.set_position(FORTRESS_POSITION_MANAGER, null)

	// A dwarf without a player votes for the friend they like best, and only for a player's dwarf.
	cara.real_name = "Cara"
	cara.ai_controller = new /datum/ai_controller/dwarf(cara)
	GLOB.dwarf_list |= cara
	fort.add_bond("Cara", "Alice", 5)
	fort.election = new
	for(var/mob/M in list(alice, bob, cara))
		fort.election.candidates[fortress_member_key(M)] = WEAKREF(M)
	TEST_ASSERT_EQUAL(fort.finish_election(), alice, "The friend of a dwarf without a player gets their vote")
	fort.set_position(FORTRESS_POSITION_MAYOR, null)
	GLOB.dwarf_list -= cara
	qdel(fort)

/// A mandate counts the items made toward it, and is broken when time runs out.
/datum/unit_test/fortress_mandates/Run()
	var/datum/fortress_state/fort = new
	var/mob/living/carbon/human/mayor = allocate(/mob/living/carbon/human)
	var/datum/fortress_mandate/met = fort.issue_mandate(mayor, "stone", /obj/item/stack/sheet/stone, 3)
	var/obj/item/stack/sheet/stone/stone = allocate(/obj/item/stack/sheet/stone, run_loc_floor_bottom_left, 2)
	fort.on_item_made(stone)
	TEST_ASSERT_EQUAL(met.made, 2, "A stack should count each sheet toward the mandate")
	fort.on_item_made(stone)
	TEST_ASSERT(!(met in fort.mandates), "A mandate should end once it is met")
	var/datum/fortress_mandate/late = fort.issue_mandate(mayor, "stone", /obj/item/stack/sheet/stone, 3)
	late.deadline = world.time - 1
	fort.check_mandates()
	TEST_ASSERT(!(late in fort.mandates), "A mandate past its time should be broken")
	var/list/entry = fort.chronicle[fort.chronicle.len]
	TEST_ASSERT(findtext(entry["text"], "broken"), "A broken mandate should go into the chronicle")
	TEST_ASSERT(length(fort.mandate_choices()) > 0, "There should be crafted things to ask for")
	qdel(fort)

/// A strange mood wants a workshop and materials, and makes a named artifact once they are brought.
/datum/unit_test/strange_mood/Run()
	var/datum/fortress_state/fort = new
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	dwarf.real_name = "Urist"
	var/datum/strange_mood/mood = fort.start_mood(dwarf, "fey")
	TEST_ASSERT(mood, "A dwarf should be struck by a mood")
	TEST_ASSERT(!fort.start_mood(dwarf, "fey"), "Only one mood should run at a time")
	var/obj/structure/crafter/workshop = allocate(mood.workshop_type, run_loc_floor_bottom_left)
	TEST_ASSERT(fort.claim_mood_workshop(dwarf, workshop), "The dwarf should claim the workshop the mood wants")
	for(var/path in mood.demands.Copy())
		var/obj/item/I
		if(ispath(path, /obj/item/stack))
			I = allocate(path, run_loc_floor_bottom_left, mood.demands[path])
		else
			for(var/i in 1 to mood.demands[path])
				I = allocate(path, run_loc_floor_bottom_left)
				TEST_ASSERT(fort.give_mood_item(I), "A demanded item should be taken")
			continue
		TEST_ASSERT(fort.give_mood_item(I), "A demanded item should be taken")
	TEST_ASSERT(fort.mood_demands_met(), "Every demand should be met")
	var/obj/item/artifact = fort.make_artifact()
	TEST_ASSERT(artifact, "Meeting the demands should make an artifact")
	TEST_ASSERT_EQUAL(artifact.grade, 6, "An artifact should be a masterwork")
	TEST_ASSERT(fort.artifact_makers[fortress_member_key(dwarf)], "A dwarf should make only one artifact")
	TEST_ASSERT(!fort.mood, "The mood should end with the artifact")
	TEST_ASSERT(!length(fort.mood_candidates() & list(dwarf)), "A dwarf who made an artifact should not be struck again")
	qdel(artifact)
	qdel(fort)

/// A mood that runs out of time leaves the dwarf melancholic.
/datum/unit_test/strange_mood_fails/Run()
	var/datum/fortress_state/fort = new
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	var/datum/strange_mood/mood = fort.start_mood(dwarf, "secretive")
	mood.deadline = world.time - 1
	fort.check_mood()
	TEST_ASSERT(!fort.mood, "A late mood should end")
	var/datum/component/mood/mood_component = dwarf.GetComponent(/datum/component/mood)
	if(mood_component)
		TEST_ASSERT(mood_component.mood_events["strange_mood_failed"], "A failed mood should leave a lasting melancholy")
	qdel(fort)

/// Stress follows the mood component's sanity, spoils work, and peaks in a breakdown that names its cause.
/datum/unit_test/fortress_stress/Run()
	var/datum/fortress_state/fort = new
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human)
	var/datum/component/mood/mood = dwarf.GetComponent(/datum/component/mood) || dwarf.AddComponent(/datum/component/mood)
	mood.setSanity(SANITY_GREAT, override = TRUE)
	TEST_ASSERT_EQUAL(dwarf_stress(dwarf), 0, "A dwarf at great sanity should be calm")
	TEST_ASSERT_EQUAL(fort.stress_grade_penalty(dwarf), 0, "A calm dwarf's work should not suffer")
	mood.setSanity(SANITY_CRAZY - 5, override = TRUE)
	TEST_ASSERT(dwarf_stress(dwarf) >= 80, "A dwarf near insanity should be close to breaking")
	TEST_ASSERT_EQUAL(fort.stress_grade_penalty(dwarf), 1, "A very stressed dwarf should make worse things")
	SEND_SIGNAL(dwarf, COMSIG_ADD_MOOD_EVENT, "test_bad", /datum/mood_event/drank_no_booze)
	TEST_ASSERT(fort.start_breakdown(dwarf), "A stressed dwarf should break down")
	TEST_ASSERT(fort.in_breakdown(dwarf), "The breakdown should be running")
	TEST_ASSERT_EQUAL(fort.stress_grade_penalty(dwarf), 2, "A breakdown should spoil work further")
	var/datum/mood_event/breakdown = mood.mood_events["stress_breakdown"]
	TEST_ASSERT(breakdown && findtext(breakdown.description, "non-alcoholic"), "The breakdown should name its cause")
	TEST_ASSERT(!fort.start_breakdown(dwarf), "A dwarf should not break down again right away")
	var/datum/job_order/order = fort.post_order(dwarf, "dig a well")
	fort.claim_order(dwarf, order)
	fort.finish_order(dwarf, order)
	fort.confirm_order(dwarf, order)
	TEST_ASSERT(mood.mood_events["finished_order"], "Finishing an order should give a good thought")
	qdel(fort)

/// A lever works a whole drawbridge span over a gap: thrown back it stands up on the lever's side and leaves the rest
/// of its tiles free, thrown it comes down, reaches onto the far bank and crushes whoever is there.
/datum/unit_test/mechanism_drawbridge

/// Waits until bridge has stopped moving.
/datum/unit_test/mechanism_drawbridge/proc/wait_for(obj/structure/drawbridge/bridge)
	var/give_up = world.time + 5 SECONDS
	while(!isnull(bridge.swing_angle) && world.time < give_up)
		sleep(world.tick_lag)
	TEST_ASSERT(isnull(bridge.swing_angle), "A bridge should come to rest")

/datum/unit_test/mechanism_drawbridge/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/A = locate(base.x + 1, base.y + 1, base.z)
	var/turf/B = get_step(A, EAST)
	var/turf/bank = get_step(B, EAST)
	var/old_type = A.type
	A = A.ChangeTurf(/turf/open/water)
	B = B.ChangeTurf(/turf/open/water)
	var/obj/structure/mechanism/lever/lever = allocate(/obj/structure/mechanism/lever, locate(base.x, base.y + 1, base.z))
	lever.links = list("1,0")
	var/obj/structure/drawbridge/near = allocate(/obj/structure/drawbridge, A)
	var/obj/structure/drawbridge/far = allocate(/obj/structure/drawbridge, B)
	near.settle()
	TEST_ASSERT_EQUAL(length(near.span()), 2, "Segments side by side are one bridge")
	TEST_ASSERT(near.dir == EAST && far.dir == EAST, "A bridge falls away from its lever")
	var/obj/structure/drawbridge/landing/end = locate() in bank
	TEST_ASSERT(end && end.of == far, "A bridge over a gap reaches onto the far bank")
	TEST_ASSERT(!(locate(/obj/structure/drawbridge/landing) in lever.loc), "It has one end only")

	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human, B)
	TEST_ASSERT(!near.density && near.CanPass(walker, EAST), "A lowered bridge can be walked on")
	TEST_ASSERT_EQUAL(lever.pull(TRUE), 0, "A lowered bridge stays lowered when the lever is thrown")
	TEST_ASSERT_EQUAL(lever.pull(FALSE), 1, "Throwing the lever back raises the bridge")
	TEST_ASSERT(near.raised && far.raised && end.raised, "The whole span rises")
	TEST_ASSERT(near.density && !near.opacity, "A rising bridge blocks the way, and one sees past it")
	TEST_ASSERT(!far.density && !far.opacity && !end.density, "A raised bridge leaves its other tiles free")
	TEST_ASSERT(get_turf(walker) != B, "A rising bridge throws off whoever stood on it")
	TEST_ASSERT(!(near.obj_flags & BLOCK_Z_OUT_DOWN), "A raised bridge no longer holds anyone up")
	wait_for(near)
	TEST_ASSERT(near.density && near.opacity && !far.opacity, "A raised bridge blocks the way and the sight where it stands")
	TEST_ASSERT_EQUAL(near.icon_state, "raised", "It is seen standing at its hinge")
	TEST_ASSERT_EQUAL(far.icon_state, "folded", "It is not seen further out")

	var/mob/living/carbon/human/under = allocate(/mob/living/carbon/human, bank)
	var/mob/living/carbon/human/beside = allocate(/mob/living/carbon/human, get_step(bank, NORTH))
	var/hurt = beside.getBruteLoss()
	walker.forceMove(base)
	TEST_ASSERT_EQUAL(lever.pull(TRUE), 1, "Throwing the lever lowers the bridge")
	TEST_ASSERT(under.stat != DEAD && !far.is_floor(), "Nobody is hit before the bridge is down")
	wait_for(near)
	TEST_ASSERT(!near.raised && !far.raised && !far.density && !near.density, "The whole span comes down")
	TEST_ASSERT(near.obj_flags & BLOCK_Z_OUT_DOWN, "A lowered bridge holds walkers up over open air")
	TEST_ASSERT_EQUAL(under.stat, DEAD, "A bridge crushes whoever it comes down on")
	TEST_ASSERT(beside.stat != DEAD && beside.getBruteLoss() == hurt, "It leaves whoever stands beside it alone")

	// Something built under it keeps it up.
	TEST_ASSERT(near.work(FALSE), "The bridge rises again")
	wait_for(near)
	var/obj/structure/post = new /obj/structure(B)
	post.anchored = TRUE
	post.set_density(TRUE)
	TEST_ASSERT(!near.work(TRUE) && near.raised, "A bridge does not come down through what is built under it")
	qdel(post)
	TEST_ASSERT(near.work(TRUE), "It comes down once that is gone")
	wait_for(near)

	// Hung on its other side it falls the other way.
	TEST_ASSERT(near.hangs_from(EAST), "A bridge can hang from the far bank")
	near.settle(EAST)
	TEST_ASSERT(far.dir == WEST && QDELETED(end) && (locate(/obj/structure/drawbridge/landing) in lever.loc), "Hung the other way, its end lies on the other bank")

	// The end goes with the bridge.
	qdel(near)
	TEST_ASSERT(!(locate(/obj/structure/drawbridge/landing) in lever.loc), "The end of a bridge goes with its last segment")
	qdel(far)
	A.ChangeTurf(old_type)
	B.ChangeTurf(old_type)

/// Waits until cage has shut on somebody, and looks at once: the gate falls for no more than a moment.
/datum/unit_test/cage_trap/proc/wait_for_captive(obj/structure/cage_trap/cage)
	var/give_up = world.time + 5 SECONDS
	while(!cage.captive && world.time < give_up)
		sleep(world.tick_lag)

/// A cage trap lets a dwarf pass, catches a stranger, and lets it out again.
/datum/unit_test/cage_trap/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/cage_turf = locate(base.x + 1, base.y + 1, base.z)
	var/obj/structure/cage_trap/cage = allocate(/obj/structure/cage_trap, cage_turf)
	var/bare_overlays = length(cage.update_overlays())
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, base)
	dwarf.set_species(/datum/species/dwarf)
	dwarf.forceMove(cage_turf)
	TEST_ASSERT(cage.loaded && !cage.captive, "A dwarf of the fortress walks through a cage trap")
	dwarf.forceMove(base)
	var/mob/living/carbon/human/stranger = allocate(/mob/living/carbon/human, base)
	stranger.set_species(/datum/species/goblin)
	stranger.limbs_watched = TRUE
	stranger.limbs_watched_at = world.time + 1 HOURS
	stranger.forceMove(get_step(cage_turf, WEST))
	stranger.Move(cage_turf, EAST, DELAY_TO_GLIDE_SIZE(0.4 SECONDS))
	TEST_ASSERT(!cage.captive && stranger.loc == cage_turf && stranger.limb_rig, "A goblin who walks in is seen to walk in")
	TEST_ASSERT(!stranger.Move(get_step(cage_turf, EAST), EAST) && stranger.loc == cage_turf, "It can't walk on")
	wait_for_captive(cage)
	TEST_ASSERT_EQUAL(cage.captive, stranger, "A goblin is caught")
	var/mutable_appearance/behind_bars = cage.captive_picture()
	TEST_ASSERT(cage.snapping && behind_bars.alpha == 255, "It is seen inside while the gate falls")
	TEST_ASSERT_EQUAL(cage.dir, EAST, "It looks the way it walked in")
	TEST_ASSERT(stranger.loc == cage && cage.density && !cage.loaded, "The captive is shut inside")
	TEST_ASSERT_EQUAL(length(cage.update_overlays()), bare_overlays + 1, "The captive shows behind the bars")
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon, base)
	TEST_ASSERT(!cage.catches(beast), "A megabeast is too big for a cage")
	cage.release()
	TEST_ASSERT(stranger.loc == cage_turf && !cage.captive && !cage.density, "Released, the captive steps out")
	TEST_ASSERT_EQUAL(length(cage.update_overlays()), bare_overlays, "An empty cage shows nobody")
	cage.loaded = TRUE
	var/mob/living/simple_animal/hostile/troll/troll = new(base)
	troll.forceMove(cage_turf)
	wait_for_captive(cage)
	TEST_ASSERT_EQUAL(cage.captive, troll, "A troll is caught")
	qdel(troll)
	TEST_ASSERT(!cage.captive && !cage.density, "A cage whose captive is gone is empty")
	var/list/states = icon_states(initial(cage.icon))
	for(var/state in list("cage", "back", "front_open", "front_shut", "front_closing"))
		TEST_ASSERT(state in states, "Cage picture [state] is missing")

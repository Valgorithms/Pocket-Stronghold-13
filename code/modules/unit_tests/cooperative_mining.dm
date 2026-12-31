/// Cooperative mining: shared per-tick progress across surface mineral walls, rock storeys,
/// two-phase floor digging, mid-dig departure preservation, and AI miner assistance.
/datum/unit_test/cooperative_mining
	var/list/made = list()

/datum/unit_test/cooperative_mining/Destroy()
	GLOB.coop_mining_sessions.Cut()
	var/datum/fortress_state/fort = GLOB.fortress
	if(fort)
		for(var/key in fort.designations.Copy())
			fort.undesignate(key)
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()

/datum/unit_test/cooperative_mining/proc/miner_exp(mob/living/carbon/human/H)
	var/datum/skill/S = H.get_skill(/datum/skill/mining)
	return S ? S.experience : 0

/datum/unit_test/cooperative_mining/proc/make_miner(turf/where, skill_exp = SKILL_EXP_PROFICIENT, slowdown = 0.4)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, where)
	H.set_species(/datum/species/dwarf)
	H.set_experience(/datum/skill/mining, skill_exp, TRUE)
	H.cached_multiplicative_actions_slowdown = slowdown
	var/obj/item/pickaxe/P = allocate(/obj/item/pickaxe, where)
	P.hardness = 1
	P.toolspeed = 1
	TEST_ASSERT(H.put_in_active_hand(P), "miner holds active pickaxe")
	return H

/datum/unit_test/cooperative_mining/proc/async_attackby(atom/target, obj/item/tool, mob/user, list/done_box, index)
	target.attackby(tool, user)
	done_box[index] = world.time

/datum/unit_test/cooperative_mining/proc/async_storey_dig(turf/T, storey, obj/item/tool, mob/user, list/done_box, index)
	storey_cell_attackby(T, storey, tool, user, FALSE)
	done_box[index] = world.time

/datum/unit_test/cooperative_mining/proc/async_floor_dig(turf/open/floor/F, obj/item/tool, mob/user, list/done_box, index)
	F.try_digdown(tool, user)
	done_box[index] = world.time

/datum/unit_test/cooperative_mining/Run()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/center = locate(origin.x + 2, origin.y + 2, origin.z)
	var/turf/west = get_step(center, WEST)
	var/turf/east = get_step(center, EAST)
	var/turf/south = get_step(center, SOUTH)
	var/turf/north = get_step(center, NORTH)
	TEST_ASSERT(center && west && east && south && north, "test arena has cardinal neighbours")

	var/mob/living/carbon/human/m1 = make_miner(west)
	var/mob/living/carbon/human/m2 = make_miner(east)
	var/mob/living/carbon/human/m3 = make_miner(south)
	var/obj/item/pick1 = m1.get_active_held_item()
	var/obj/item/pick2 = m2.get_active_held_item()
	var/obj/item/pick3 = m3.get_active_held_item()

	// 1. Solo baseline on a mineral wall (hardness 1 / pick 1 = 1 -> 3s * 0.4 slowdown = 12 ds).
	var/turf/closed/mineral/stone/wall1 = center.ChangeTurf(/turf/closed/mineral/stone)
	wall1.hardness = 1
	var/t0 = world.time
	wall1.attackby(pick1, m1)
	var/solo_elapsed = world.time - t0
	TEST_ASSERT(!ismineralturf(center), "solo miner drilled mineral wall")
	TEST_ASSERT(solo_elapsed >= 10, "solo mining waited full scaled duration ([solo_elapsed] ds)")

	// 2. Two equal miners pool work rates (~2x speedup), spawn single ore stack, and share XP conserving tile total.
	var/turf/closed/mineral/stone/wall2 = center.ChangeTurf(/turf/closed/mineral/stone)
	wall2.hardness = 1
	wall2.mineralType = /obj/item/stack/ore/smeltable/iron
	wall2.mineralAmt = 3
	var/exp1_before = miner_exp(m1)
	var/exp2_before = miner_exp(m2)
	var/list/done2 = list(0, 0)
	t0 = world.time
	INVOKE_ASYNC(src, PROC_REF(async_attackby), wall2, pick1, m1, done2, 1)
	INVOKE_ASYNC(src, PROC_REF(async_attackby), wall2, pick2, m2, done2, 2)
	while((!done2[1] || !done2[2]) && (world.time - t0) < 60)
		stoplag(1)
	var/two_elapsed = max(done2[1], done2[2]) - t0
	TEST_ASSERT(!ismineralturf(center), "two cooperative miners drilled mineral wall")
	TEST_ASSERT(two_elapsed < solo_elapsed && two_elapsed <= round(solo_elapsed * 0.7, 1), "two miners finished faster than solo ([two_elapsed] vs [solo_elapsed] ds)")

	var/iron_stacks = 0
	for(var/atom/movable/AM as anything in storey_contents(center, 0))
		if(istype(AM, /obj/item/stack/ore/smeltable/iron))
			iron_stacks++
			qdel(AM)
	TEST_ASSERT_EQUAL(iron_stacks, 1, "cooperative mining spawned exactly one ore stack")

	var/gain1 = miner_exp(m1) - exp1_before
	var/gain2 = miner_exp(m2) - exp2_before
	TEST_ASSERT(gain1 > 0 && gain2 > 0, "both cooperative miners received mining skill XP ([gain1], [gain2])")
	TEST_ASSERT_EQUAL(length(GLOB.coop_mining_sessions), 0, "completed cooperative session cleaned up")

	// 3. Three equal miners finish faster than two (~3x speedup).
	var/turf/closed/mineral/stone/wall3 = center.ChangeTurf(/turf/closed/mineral/stone)
	wall3.hardness = 1
	var/list/done3 = list(0, 0, 0)
	t0 = world.time
	INVOKE_ASYNC(src, PROC_REF(async_attackby), wall3, pick1, m1, done3, 1)
	INVOKE_ASYNC(src, PROC_REF(async_attackby), wall3, pick2, m2, done3, 2)
	INVOKE_ASYNC(src, PROC_REF(async_attackby), wall3, pick3, m3, done3, 3)
	while((!done3[1] || !done3[2] || !done3[3]) && (world.time - t0) < 60)
		stoplag(1)
	var/three_elapsed = max(done3[1], max(done3[2], done3[3])) - t0
	TEST_ASSERT(!ismineralturf(center), "three cooperative miners drilled mineral wall")
	TEST_ASSERT(three_elapsed < two_elapsed, "three miners finished faster than two ([three_elapsed] vs [two_elapsed] ds)")

	// 4. Novice helper never degrades a legendary miner's ore yield roll.
	var/mob/living/carbon/human/novice = make_miner(north, SKILL_EXP_NONE, 0.25)
	m1.set_experience(/datum/skill/mining, SKILL_EXP_LEGEND, TRUE)
	var/obj/item/novice_pick = novice.get_active_held_item()
	var/turf/closed/mineral/stone/wall_ore = center.ChangeTurf(/turf/closed/mineral/stone)
	wall_ore.hardness = 1
	wall_ore.mineralType = /obj/item/stack/ore/smeltable/gold
	wall_ore.mineralAmt = 2 // novice solo min/max mod is -1 -> 2-1=1 fails; legendary is +3 -> 5 succeeds
	var/list/done_ore = list(0, 0)
	t0 = world.time
	INVOKE_ASYNC(src, PROC_REF(async_attackby), wall_ore, pick1, m1, done_ore, 1)
	INVOKE_ASYNC(src, PROC_REF(async_attackby), wall_ore, novice_pick, novice, done_ore, 2)
	while((!done_ore[1] || !done_ore[2]) && (world.time - t0) < 60)
		stoplag(1)
	var/gold_stacks = 0
	for(var/atom/movable/AM as anything in storey_contents(center, 0))
		if(istype(AM, /obj/item/stack/ore/smeltable/gold))
			gold_stacks++
			qdel(AM)
	TEST_ASSERT_EQUAL(gold_stacks, 1, "novice helper preserved legendary miner's guaranteed ore yield")
	m1.set_experience(/datum/skill/mining, SKILL_EXP_PROFICIENT, TRUE)

	// 5. Two-phase floor digging (try_digdown) stops cleanly at Phase 1 (digged_up) without opening a pit.
	var/turf/open/floor/rock/rock_floor = center.ChangeTurf(/turf/open/floor/rock)
	rock_floor.hardness = 1
	TEST_ASSERT(!rock_floor.digged_up, "fresh rock floor starts undug")
	var/list/done_floor = list(0, 0)
	t0 = world.time
	INVOKE_ASYNC(src, PROC_REF(async_floor_dig), rock_floor, pick1, m1, done_floor, 1)
	INVOKE_ASYNC(src, PROC_REF(async_floor_dig), rock_floor, pick2, m2, done_floor, 2)
	while((!done_floor[1] || !done_floor[2]) && (world.time - t0) < 60)
		stoplag(1)
	TEST_ASSERT(istype(center, /turf/open/floor/rock) && rock_floor.digged_up, "cooperative Phase-1 floor dig dug up stones without chaining into Phase-2 pit")
	TEST_ASSERT(!storey_piece_at(center, 0, /obj/structure/storey/stairs), "no stairs dug during Phase-1 stone excavation")

	// 6. Underground rock storey (-1) cooperative digging and lead-miner departure progress retention.
	var/obj/structure/storey/dug/dug_w = allocate(/obj/structure/storey/dug, west, -1)
	var/obj/structure/storey/dug/dug_e = allocate(/obj/structure/storey/dug, east, -1)
	m1.set_storey(-1)
	m2.set_storey(-1)
	TEST_ASSERT(!storey_dug(center, -1), "rock storey -1 starts undug at center")
	var/s_exp1 = miner_exp(m1)
	var/s_exp2 = miner_exp(m2)
	var/list/done_storey = list(0, 0)
	t0 = world.time
	INVOKE_ASYNC(src, PROC_REF(async_storey_dig), center, -1, pick1, m1, done_storey, 1)
	INVOKE_ASYNC(src, PROC_REF(async_storey_dig), center, -1, pick2, m2, done_storey, 2)
	while((!done_storey[1] || !done_storey[2]) && (world.time - t0) < 60)
		stoplag(1)
	TEST_ASSERT(storey_dug(center, -1), "underground rock storey cell dug cooperatively")
	TEST_ASSERT(miner_exp(m1) > s_exp1 && miner_exp(m2) > s_exp2, "both underground miners earned XP")
	var/obj/structure/storey/dug/dug_c = storey_piece_at(center, -1, /obj/structure/storey/dug)

	// Solo baseline on the underground rock storey (its dig time differs from the mineral wall's solo time above).
	var/turf/sw = get_step(south, WEST)
	var/obj/structure/storey/dug/dug_sw = allocate(/obj/structure/storey/dug, sw, -1)
	m2.forceMove(sw)
	TEST_ASSERT(!storey_dug(south, -1), "south rock storey cell starts undug")
	var/list/done_solo_storey = list(0, 0)
	t0 = world.time
	INVOKE_ASYNC(src, PROC_REF(async_storey_dig), south, -1, pick2, m2, done_solo_storey, 2)
	while(!done_solo_storey[2] && (world.time - t0) < 120)
		stoplag(1)
	var/solo_storey_elapsed = done_solo_storey[2] - t0
	TEST_ASSERT(storey_dug(south, -1), "solo miner dug underground rock cell")

	// Lead miner walks away mid-swing on north rock cell; remaining miner keeps progress and finishes faster than solo.
	m1.forceMove(center)
	var/turf/nw = get_step(north, WEST)
	var/obj/structure/storey/dug/dug_nw = allocate(/obj/structure/storey/dug, nw, -1)
	m2.forceMove(nw)
	TEST_ASSERT(!storey_dug(north, -1), "north rock storey cell starts undug")
	var/list/done_leave = list(0, 0)
	t0 = world.time
	INVOKE_ASYNC(src, PROC_REF(async_storey_dig), north, -1, pick1, m1, done_leave, 1)
	INVOKE_ASYNC(src, PROC_REF(async_storey_dig), north, -1, pick2, m2, done_leave, 2)
	stoplag(3)
	m1.forceMove(west) // m1 steps away mid-dig, aborting m1's wait
	while((!done_leave[1] || !done_leave[2]) && (world.time - t0) < 120)
		stoplag(1)
	var/leave_elapsed = done_leave[2] - t0
	TEST_ASSERT(storey_dug(north, -1), "remaining miner finished underground rock cell after lead stepped away")
	TEST_ASSERT(leave_elapsed < solo_storey_elapsed, "chipped progress from departing lead reduced remaining time ([leave_elapsed] < [solo_storey_elapsed] ds)")
	var/obj/structure/storey/dug/dug_n = storey_piece_at(north, -1, /obj/structure/storey/dug)

	m1.set_storey(0)
	m2.set_storey(0)
	qdel(dug_w)
	qdel(dug_e)
	qdel(dug_nw)
	qdel(dug_sw)
	if(dug_c)
		qdel(dug_c)
	if(dug_n)
		qdel(dug_n)

	// 7. Fortress AI idle miner joins an already-claimed dig designation from a second free cardinal side.
	var/datum/fortress_state/fort = GLOB.fortress
	if(fort)
		center.ChangeTurf(/turf/open/floor/tiles)
		var/turf/ai_rock = center.ChangeTurf(/turf/closed/mineral/stone)
		var/mob/living/carbon/human/ai1 = embark_make_dwarf(list("name" = "Urist Lead", "profession" = "Miner"), west)
		var/mob/living/carbon/human/ai2 = embark_make_dwarf(list("name" = "Urist Helper", "profession" = "Miner"), east)
		made += ai1
		made += ai2
		dwarf_ai_take(ai1)
		dwarf_ai_take(ai2)
		var/datum/ai_controller/dwarf/c1 = ai1.ai_controller
		var/datum/ai_controller/dwarf/c2 = ai2.ai_controller
		TEST_ASSERT(fort.designate(ai_rock, 0, DESIGNATE_DIG), "single rock tile marked for AI digging")
		TEST_ASSERT(dwarf_ai_labour(ai1, c1), "first AI miner claims the dig designation")
		TEST_ASSERT(dwarf_ai_labour(ai2, c2), "second idle AI miner joins from an unclaimed side")
		TEST_ASSERT_NOTEQUAL(c1.current_movement_target, c2.current_movement_target, "AI miners claim distinct adjacent standing sides")
		c1.CancelActions()
		c2.CancelActions()
		ai_rock.ChangeTurf(/turf/open/floor/tiles)
		fort.check_designations()

	TEST_ASSERT_EQUAL(length(GLOB.coop_mining_sessions), 0, "all cooperative mining sessions cleaned up after test")

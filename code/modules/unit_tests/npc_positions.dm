/// Verifies Rank 6: leader can appoint unplayed (AI) dwarves to fortress positions,
/// AI holders confer real utility (appraisal, doctor tending, manager check-off) without
/// softlocking players, players can take over AI-held offices, and rekey preserves offices.
/datum/unit_test/npc_positions
	var/list/made = list()
	var/datum/fortress_state/old_fort

/datum/unit_test/npc_positions/Run()
	old_fort = GLOB.fortress
	var/datum/fortress_state/fort = new
	GLOB.fortress = fort
	fort.title = FORTRESS_TITLE_VILLAGE

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/leader = embark_make_dwarf(list("name" = "Urist Leader", "profession" = "Miner"), base)
	var/mob/living/carbon/human/npc = embark_make_dwarf(list("name" = "Urist Helper", "profession" = "Miner"), locate(base.x + 1, base.y, base.z))
	made += leader
	made += npc
	REMOVE_TRAIT(leader, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	leader.set_stat(CONSCIOUS)
	leader.mind_initialize()
	leader.mind.add_antag_datum(/datum/antagonist/expedition_leader)
	dwarf_ai_take(npc)

	// 1. Leader appoints an unplayed AI dwarf as broker, manager, sheriff, commander, and doctor.
	TEST_ASSERT(fort.appoint_position(leader, FORTRESS_POSITION_BROKER, npc), "leader can appoint an AI dwarf as broker")
	TEST_ASSERT_EQUAL(fort.position_holder(FORTRESS_POSITION_BROKER), npc, "AI dwarf holds broker")
	TEST_ASSERT(fort.position_held_by_npc(FORTRESS_POSITION_BROKER), "broker is recognized as AI-held")

	// AI broker grants appraisal skill while still allowing players to trade (no softlock).
	npc.mind_initialize()
	npc.set_experience(/datum/skill/appraisal, SKILL_EXP_LEGEND, TRUE)
	TEST_ASSERT(fort.may_trade(leader), "player can still trade while an AI dwarf holds broker")
	TEST_ASSERT(fort.effective_appraisal_level(leader) >= npc.get_skill_level(/datum/skill/appraisal), "trade uses living AI broker's higher appraisal skill")

	// 2. AI sheriff and commander do not softlock the leader from judging or commanding squads.
	TEST_ASSERT(fort.appoint_position(leader, FORTRESS_POSITION_SHERIFF, npc), "leader can appoint AI dwarf as sheriff")
	TEST_ASSERT(fort.is_judge(leader), "leader can still judge cases when sheriff is an AI dwarf")
	TEST_ASSERT(fort.appoint_position(leader, FORTRESS_POSITION_COMMANDER, npc), "leader can appoint AI dwarf as commander")
	TEST_ASSERT(fort.is_commander(leader), "leader can still manage squads when commander is an AI dwarf")

	// 3. AI manager automatically confirms finished job board orders on check_positions().
	TEST_ASSERT(fort.appoint_position(leader, FORTRESS_POSITION_MANAGER, npc), "leader can appoint AI dwarf as manager")
	var/datum/job_order/order = fort.post_order(leader, "Clear the entrance")
	TEST_ASSERT(istype(order), "leader posts an order")
	TEST_ASSERT(fort.claim_order(npc, order), "worker claims order")
	TEST_ASSERT(fort.finish_order(npc, order), "worker marks order waiting check")
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_CHECK, "order awaits manager confirmation")
	fort.check_positions()
	TEST_ASSERT_EQUAL(order.state, JOB_ORDER_DONE, "AI manager confirms completed job-board orders")

	// 4. AI doctor confers +2 medicine skill bonus.
	TEST_ASSERT(fort.appoint_position(leader, FORTRESS_POSITION_DOCTOR, npc), "leader can appoint AI dwarf as chief medical dwarf")
	var/base_med = npc.get_skill_level(/datum/skill/medicine)
	TEST_ASSERT_EQUAL(medicine_level(npc), base_med + 2, "AI doctor gets +2 medicine bonus")

	// 5. rekey_fortress_member preserves position holder_key when a player claims an AI dwarf.
	var/old_key = fortress_member_key(npc)
	fort.rekey_fortress_member(old_key, "claimedplayerkey")
	var/datum/fortress_position/doc_pos = fort.positions[FORTRESS_POSITION_DOCTOR]
	TEST_ASSERT_EQUAL(doc_pos.holder_key, "claimedplayerkey", "rekey_fortress_member updates held position keys")
	fort.rekey_fortress_member("claimedplayerkey", old_key)

	// 6. Player takeover via Discord-played/active flag transfers an AI-held office cleanly.
	var/datum/discord_activity/ps13/DA = discord_activity()
	if(!islist(DA.watches))
		DA.watches = list()
	var/datum/discord_watch/ps13/watch = new
	watch.playing = TRUE
	watch.target_ref = REF(leader)
	DA.watches["test_takeover"] = watch
	TEST_ASSERT(fort.can_take_over_position(leader, FORTRESS_POSITION_BROKER), "player dwarf can take over AI-held broker")
	TEST_ASSERT(fort.take_over_position(leader, FORTRESS_POSITION_BROKER), "player dwarf takes over AI-held broker")
	TEST_ASSERT_EQUAL(fort.position_holder(FORTRESS_POSITION_BROKER), leader, "player now holds broker")
	TEST_ASSERT(!fort.position_held_by_npc(FORTRESS_POSITION_BROKER), "broker is no longer AI-held")
	DA.watches -= "test_takeover"
	qdel(watch)

	// 7. Save/load round-trip restores AI-held positions cleanly.
	var/list/saved = fort.save_record()
	var/datum/fortress_state/reloaded = new
	reloaded.load_record(saved)
	TEST_ASSERT_EQUAL(reloaded.position_holder(FORTRESS_POSITION_DOCTOR), npc, "AI-held doctor survives save/load round-trip")
	qdel(reloaded)

/datum/unit_test/npc_positions/Destroy()
	var/datum/discord_activity/ps13/DA = discord_activity()
	if(islist(DA?.watches))
		DA.watches -= "test_takeover"
	for(var/mob/M as anything in made)
		if(!QDELETED(M))
			qdel(M)
	made.Cut()
	if(old_fort)
		qdel(GLOB.fortress)
		GLOB.fortress = old_fort
	return ..()

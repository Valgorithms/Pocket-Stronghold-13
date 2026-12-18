/// Syndrome test log shared by the marker effect subtypes below.
GLOBAL_LIST_EMPTY(syndrome_test_log)

/datum/syndrome_effect/syndrome_test_marker
	var/label = "marker"

/datum/syndrome_effect/syndrome_test_marker/on_start(mob/living/target, datum/active_syndrome/active)
	GLOB.syndrome_test_log += "[label]:start"

/datum/syndrome_effect/syndrome_test_marker/on_tick(mob/living/target, datum/active_syndrome/active, delta_time)
	GLOB.syndrome_test_log += "[label]:tick"

/datum/syndrome_effect/syndrome_test_marker/on_end(mob/living/target, datum/active_syndrome/active)
	GLOB.syndrome_test_log += "[label]:end"

/datum/syndrome_effect/syndrome_test_marker/first
	label = "first"

/datum/syndrome_effect/syndrome_test_marker/second
	label = "second"

/datum/syndrome_stage/syndrome_test/first
	effect_type = /datum/syndrome_effect/syndrome_test_marker/first
	delay = 0
	duration = 2 SECONDS

/datum/syndrome_stage/syndrome_test/second
	effect_type = /datum/syndrome_effect/syndrome_test_marker/second
	delay = 1 SECONDS
	duration = 2 SECONDS

/datum/syndrome_stage/syndrome_test/chronic
	effect_type = /datum/syndrome_effect/syndrome_test_marker/first

/datum/syndrome_stage/syndrome_test/merge_chronic
	effect_type = /datum/syndrome_effect/syndrome_test_marker/first

/datum/syndrome_stage/syndrome_test/merge_pending
	effect_type = /datum/syndrome_effect/syndrome_test_marker/second
	delay = 5 SECONDS
	duration = SYNDROME_STAGE_CHRONIC

/datum/syndrome_stage/syndrome_test/merge_timed
	effect_type = /datum/syndrome_effect/syndrome_test_marker/second
	delay = 0
	duration = 4 SECONDS

/datum/syndrome/syndrome_test_timed
	name = "test timed"
	stages = list(
		/datum/syndrome_stage/syndrome_test/first,
		/datum/syndrome_stage/syndrome_test/second,
	)

/datum/syndrome/syndrome_test_chronic
	name = "test chronic"
	stages = list(/datum/syndrome_stage/syndrome_test/chronic)

/datum/syndrome/syndrome_test_route
	name = "test route"
	transmission_routes = SYNDROME_ROUTE_INGESTED|SYNDROME_ROUTE_INJECTED
	stages = list(/datum/syndrome_stage/syndrome_test/chronic)

/datum/syndrome/syndrome_test_merge
	name = "test merge"
	identifier = "SYNDROME_TEST_MERGE"
	concentration_added = 100
	max_concentration = 300
	stages = list(/datum/syndrome_stage/syndrome_test/merge_pending)

/datum/syndrome/syndrome_test_merge_small
	name = "test merge small"
	identifier = "SYNDROME_TEST_MERGE"
	concentration_added = 100
	max_concentration = 200
	stages = list(/datum/syndrome_stage/syndrome_test/merge_pending)

/datum/syndrome/syndrome_test_clamped
	name = "test clamped"
	identifier = "SYNDROME_TEST_CLAMPED"
	concentration_added = 500
	max_concentration = 200
	stages = list(/datum/syndrome_stage/syndrome_test/chronic)

/datum/syndrome/syndrome_test_merge_timed
	name = "test merge timed"
	identifier = "SYNDROME_TEST_MERGE_TIMED"
	concentration_added = 100
	max_concentration = 1000
	stages = list(
		/datum/syndrome_stage/syndrome_test/merge_chronic,
		/datum/syndrome_stage/syndrome_test/merge_timed,
	)

/datum/reagent/syndrome_test_reagent
	name = "syndrome test reagent"
	transmitted_syndromes = list(/datum/syndrome/syndrome_test_route)

/// Syndrome stages start in delay order, keep ticking their effects, and expire
/// in order, removing the syndrome when the last stage ends.
/datum/unit_test/syndrome_stages/Run()
	GLOB.syndrome_test_log.Cut()
	var/mob/living/carbon/human/patient = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	var/datum/active_syndrome/active = patient.apply_syndrome(/datum/syndrome/syndrome_test_timed)
	TEST_ASSERT(active, "the syndrome is applied")
	TEST_ASSERT(patient.has_syndrome(/datum/syndrome/syndrome_test_timed), "the mob tracks the active syndrome")
	TEST_ASSERT_EQUAL(active.stages.len, 2, "both stages are tracked")
	TEST_ASSERT(active.stages[1].started, "the first stage starts immediately")
	TEST_ASSERT(!active.stages[2].started, "the delayed stage has not started")
	TEST_ASSERT_EQUAL(GLOB.syndrome_test_log.Join(","), "first:start", "application starts due stages without ticking them")

	active.tick(1)
	TEST_ASSERT(active.stages[2].started, "the second stage starts at its delay")
	TEST_ASSERT(!active.stages[1].ended, "the first stage has not expired yet")
	TEST_ASSERT_EQUAL(GLOB.syndrome_test_log.Join(","), "first:start,first:tick,second:start", "the second stage starts at the end of the tick with no active time yet")

	active.tick(1)
	TEST_ASSERT(active.stages[1].ended, "the first stage expires at its duration")
	TEST_ASSERT(!active.stages[2].ended, "the second stage is still running")
	TEST_ASSERT(!active.finished, "the syndrome persists while a stage runs")

	active.tick(1)
	TEST_ASSERT(active.finished, "the syndrome ends when every stage expired")
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/syndrome_test_timed), "the expired syndrome is removed from the mob")
	TEST_ASSERT(!LAZYLEN(patient.active_syndromes), "the active list no longer holds it")
	TEST_ASSERT_EQUAL(length(active.stages), 0, "the finished syndrome releases its stage records")
	TEST_ASSERT(isnull(active.syndrome), "the finished syndrome releases its definition")

	var/first_start = GLOB.syndrome_test_log.Find("first:start")
	var/second_start = GLOB.syndrome_test_log.Find("second:start")
	var/first_end = GLOB.syndrome_test_log.Find("first:end")
	var/second_end = GLOB.syndrome_test_log.Find("second:end")
	TEST_ASSERT(first_start && second_start && first_start < second_start, "stages start in order")
	TEST_ASSERT(first_end && second_end && first_end < second_end, "stages end in order")

/// A chronic stage persists on its own, the status tab lists the affliction,
/// and curing removes every stage, running or pending.
/datum/unit_test/syndrome_chronic_cure/Run()
	GLOB.syndrome_test_log.Cut()
	var/mob/living/carbon/human/patient = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	var/datum/active_syndrome/chronic = patient.apply_syndrome(/datum/syndrome/syndrome_test_chronic)
	TEST_ASSERT(chronic, "the chronic syndrome is applied")
	TEST_ASSERT_EQUAL(GLOB.syndrome_test_log.Join(","), "first:start", "a delay-zero stage starts on application without ticking")
	patient.process_syndromes(100)
	TEST_ASSERT(!chronic.finished, "a chronic stage persists")
	TEST_ASSERT(chronic in patient.active_syndromes, "the chronic syndrome stays on the mob")
	TEST_ASSERT(chronic.stages[1].started && !chronic.stages[1].ended, "the chronic stage is still running")
	var/list/status_tab = patient.get_status_tab_items()
	TEST_ASSERT(findtext(status_tab.Join("\n"), "test chronic"), "the status tab lists the affliction")

	TEST_ASSERT(patient.cure_syndrome(/datum/syndrome/syndrome_test_chronic), "curing reports that it removed the syndrome")
	TEST_ASSERT(chronic.finished, "curing ends the active syndrome")
	TEST_ASSERT(chronic.stages.len == 0, "curing releases the running stage record")
	TEST_ASSERT(isnull(chronic.syndrome), "curing releases the syndrome definition")
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/syndrome_test_chronic), "the cured syndrome is gone")
	TEST_ASSERT(isnull(patient.syndrome_status_text()), "status text is null when no syndrome names remain")
	var/list/cleared_status = patient.get_status_tab_items()
	TEST_ASSERT(!findtext(cleared_status.Join("\n"), "Afflictions:"), "the status tab hides the affliction entry after curing")
	TEST_ASSERT(GLOB.syndrome_test_log.Find("first:end"), "curing runs the running stage's on_end")

	GLOB.syndrome_test_log.Cut()
	var/datum/active_syndrome/timed = patient.apply_syndrome(/datum/syndrome/syndrome_test_timed)
	TEST_ASSERT(timed.stages[1].started && !timed.stages[2].started, "one stage runs while the next is pending")
	TEST_ASSERT(patient.cure_syndrome(/datum/syndrome/syndrome_test_timed), "curing reports that it removed a syndrome")
	TEST_ASSERT(timed.finished, "curing ends the timed syndrome")
	TEST_ASSERT(timed.stages.len == 0, "curing removes running and pending stage records")
	TEST_ASSERT(isnull(timed.syndrome), "curing releases the timed definition")
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/syndrome_test_timed), "no stage survives the cure")
	TEST_ASSERT(!LAZYLEN(patient.active_syndromes), "the cured syndrome is not left on the mob")
	TEST_ASSERT(GLOB.syndrome_test_log.Find("first:end"), "the running stage receives on_end")
	TEST_ASSERT(!GLOB.syndrome_test_log.Find("second:start"), "the pending stage never starts")

/// Reagent exposure transmits a syndrome only over its declared routes and
/// skips zero-volume exposures.
/datum/unit_test/syndrome_routes/Run()
	var/mob/living/carbon/human/patient = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	var/datum/reagent/syndrome_test_reagent/reagent = new
	reagent.expose_mob(patient, TOUCH, 5)
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/syndrome_test_route), "a contact exposure does not transmit an ingested or injected syndrome")

	reagent.expose_mob(patient, INGEST, 0)
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/syndrome_test_route), "a zero-volume exposure does not transmit a syndrome")

	reagent.expose_mob(patient, INGEST, 5)
	TEST_ASSERT(patient.has_syndrome(/datum/syndrome/syndrome_test_route), "ingestion transmits the syndrome")
	patient.cure_syndrome(/datum/syndrome/syndrome_test_route)

	reagent.expose_mob(patient, INJECT, 5)
	TEST_ASSERT(patient.has_syndrome(/datum/syndrome/syndrome_test_route), "injection transmits the syndrome")
	qdel(reagent)

/// Same-identifier exposures merge concentration up to the incoming exposure's
/// cap, refresh active or expired stages, and leave pending stage delays alone.
/datum/unit_test/syndrome_merge/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/patient = allocate(/mob/living/carbon/human, base)
	var/datum/active_syndrome/active = patient.apply_syndrome(/datum/syndrome/syndrome_test_merge)
	TEST_ASSERT(active, "the mergeable syndrome is applied")
	TEST_ASSERT_EQUAL(active.concentration, 100, "one exposure adds its starting concentration")
	TEST_ASSERT(!active.stages[1].started, "the pending stage has not started")

	active.tick(3)
	TEST_ASSERT_EQUAL(active.stages[1].elapsed, 3 SECONDS, "the pending stage counts down its delay")
	var/datum/active_syndrome/merged = patient.apply_syndrome(/datum/syndrome/syndrome_test_merge_small)
	TEST_ASSERT_EQUAL(merged, active, "same-identifier exposure merges into the active syndrome")
	TEST_ASSERT_EQUAL(active.stages[1].elapsed, 3 SECONDS, "merging preserves the pending stage's countdown")
	TEST_ASSERT_EQUAL(active.concentration, 200, "merging adds concentration and caps at the incoming exposure's max")
	active.tick(2)
	TEST_ASSERT(active.stages[1].started, "the pending stage starts when its original delay elapses")

	patient.apply_syndrome(/datum/syndrome/syndrome_test_merge_small)
	TEST_ASSERT_EQUAL(active.concentration, 200, "a lower-cap exposure does not lower or exceed its cap")
	patient.apply_syndrome(/datum/syndrome/syndrome_test_merge)
	TEST_ASSERT_EQUAL(active.concentration, 300, "a higher-cap exposure raises concentration further")
	patient.apply_syndrome(/datum/syndrome/syndrome_test_merge)
	TEST_ASSERT_EQUAL(active.concentration, 300, "concentration caps at the syndrome max")

	var/mob/living/carbon/human/clamped_mob = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y, base.z))
	var/datum/active_syndrome/clamped = clamped_mob.apply_syndrome(/datum/syndrome/syndrome_test_clamped)
	TEST_ASSERT_EQUAL(clamped.concentration, 200, "initial concentration clamps to max_concentration")

	var/mob/living/carbon/human/timed_patient = allocate(/mob/living/carbon/human, locate(base.x + 2, base.y, base.z))
	var/datum/active_syndrome/timed_active = timed_patient.apply_syndrome(/datum/syndrome/syndrome_test_merge_timed)
	var/datum/active_syndrome_stage/chronic_run
	var/datum/active_syndrome_stage/timed_run
	for(var/datum/active_syndrome_stage/run as anything in timed_active.stages)
		if(istype(run.stage, /datum/syndrome_stage/syndrome_test/merge_chronic))
			chronic_run = run
		else if(istype(run.stage, /datum/syndrome_stage/syndrome_test/merge_timed))
			timed_run = run
	TEST_ASSERT(chronic_run && timed_run, "the timed merge syndrome has both stages")
	TEST_ASSERT(chronic_run.started && timed_run.started, "delay-zero stages start on application")

	timed_active.tick(2)
	TEST_ASSERT(!timed_run.ended, "the timed stage is still running before the merge")
	timed_patient.apply_syndrome(/datum/syndrome/syndrome_test_merge_timed)
	TEST_ASSERT(!timed_run.ended, "merging keeps the active timed stage")
	timed_active.tick(2)
	TEST_ASSERT(!timed_run.ended, "merging refreshes an active timed stage's duration")
	timed_active.tick(2)
	TEST_ASSERT(timed_run.ended, "the timed stage expires after its refreshed duration")
	TEST_ASSERT(!timed_active.finished, "the chronic stage keeps the syndrome active")
	timed_patient.apply_syndrome(/datum/syndrome/syndrome_test_merge_timed)
	TEST_ASSERT(timed_run.started && !timed_run.ended, "merging restarts an expired stage")

/// Inebriation proof: drinking and injecting alcohol apply the inebriation
/// syndrome and its stages in order, threshold effects run while drunk, and
/// curing sobers the mob.
/datum/unit_test/syndrome_inebriation/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/drunkard = allocate(/mob/living/carbon/human, base)
	drunkard.set_hydration(HYDRATION_LEVEL_NORMAL)
	TEST_ASSERT(!drunkard.has_syndrome(/datum/syndrome/inebriation), "a sober mob has no inebriation")

	var/obj/item/reagent_containers/food/drinks/drinkingglass/glass = allocate(/obj/item/reagent_containers/food/drinks/drinkingglass, base)
	glass.reagents.add_reagent(/datum/reagent/consumable/ethanol/beer, 10)
	glass.attack(drunkard, drunkard)
	var/datum/active_syndrome/inebriation = drunkard.has_syndrome(/datum/syndrome/inebriation)
	TEST_ASSERT(inebriation, "drinking alcohol applies the inebriation syndrome")
	TEST_ASSERT(inebriation.stages[1].started, "the euphoria stage starts at once")
	TEST_ASSERT(!inebriation.stages[2].started, "dizziness waits for its delay")
	TEST_ASSERT(!inebriation.stages[3].started, "blackout symptoms wait for their delay")
	var/list/status_tab = drunkard.get_status_tab_items()
	TEST_ASSERT(findtext(status_tab.Join("\n"), "inebriation"), "the status tab shows inebriation")

	var/datum/component/mood/mood = drunkard.GetComponent(/datum/component/mood)
	TEST_ASSERT(mood, "the drunkard has a mood component")
	drunkard.drunkenness = 50
	drunkard.process_syndromes(2)
	TEST_ASSERT(drunkard.drunkenness > 0 && drunkard.drunkenness < 50, "the euphoria stage decays drunkenness")
	TEST_ASSERT(mood.mood_events["drunk"], "the drunk mood event applies above the drunk threshold")
	TEST_ASSERT_EQUAL(drunkard.sound_environment_override, SOUND_ENVIRONMENT_PSYCHOTIC, "the drunk sound environment applies")

	drunkard.drunkenness = 100
	drunkard.process_syndromes(8)
	TEST_ASSERT(inebriation.stages[2].started, "dizziness starts after its delay")
	TEST_ASSERT(!inebriation.stages[3].started, "blackout symptoms wait longer")
	TEST_ASSERT(drunkard.drunkenness > INEBRIATION_VOMIT_THRESHOLD, "the mob is still heavily drunk")
	drunkard.process_syndromes(1)
	TEST_ASSERT(drunkard.dizziness > 0, "dizzy symptoms apply while heavily drunk")
	drunkard.process_syndromes(9)
	TEST_ASSERT(inebriation.stages[3].started, "blackout symptoms start after their delay")
	TEST_ASSERT(!inebriation.stages[2].ended && !inebriation.stages[3].ended, "symptom stages persist while drunk")

	TEST_ASSERT(drunkard.cure_syndrome(/datum/syndrome/inebriation), "inebriation can be cured")
	TEST_ASSERT(!drunkard.has_syndrome(/datum/syndrome/inebriation), "curing removes inebriation")
	TEST_ASSERT_EQUAL(drunkard.drunkenness, 0, "curing inebriation sobers the mob")
	TEST_ASSERT(!LAZYLEN(drunkard.active_syndromes), "curing clears the active syndrome list")

	var/mob/living/carbon/human/sober = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y, base.z))
	sober.sound_environment_override = SOUND_ENVIRONMENT_PSYCHOTIC
	var/datum/active_syndrome/direct = sober.apply_syndrome(/datum/syndrome/inebriation)
	TEST_ASSERT(direct, "inebriation can be applied directly")
	TEST_ASSERT(!direct.finished, "direct application does not tick and finish immediately")
	TEST_ASSERT(direct.stages[1].started && !direct.stages[2].started, "direct application starts only due stages")
	sober.process_syndromes(SSMOBS_DT)
	TEST_ASSERT(direct.finished, "direct inebriation on a sober mob finishes on its next tick")
	TEST_ASSERT(!sober.has_syndrome(/datum/syndrome/inebriation), "the sober mob has no active inebriation")
	TEST_ASSERT_EQUAL(sober.sound_environment_override, SOUND_ENVIRONMENT_PSYCHOTIC, "sober inebriation does not clear another source's sound override")

	var/mob/living/carbon/human/injected = allocate(/mob/living/carbon/human, locate(base.x + 2, base.y, base.z))
	var/datum/reagents/syringe = new(10, INJECTABLE)
	syringe.add_reagent(/datum/reagent/consumable/ethanol/beer, 5)
	syringe.trans_to(injected, 5, methods = INJECT)
	qdel(syringe)
	TEST_ASSERT(injected.has_syndrome(/datum/syndrome/inebriation), "injected alcohol applies the inebriation syndrome")

/// Non-alcoholic young alcohol clears ethanol's inherited inebriation syndrome.
/datum/unit_test/syndrome_young_alcohol/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/patient = allocate(/mob/living/carbon/human, base)
	patient.set_hydration(HYDRATION_LEVEL_NORMAL)
	var/obj/item/reagent_containers/food/drinks/drinkingglass/glass = allocate(/obj/item/reagent_containers/food/drinks/drinkingglass, base)
	glass.reagents.add_reagent(/datum/reagent/consumable/ethanol/young/beer, 10)
	glass.attack(patient, patient)
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/inebriation), "young beer does not apply inebriation")

/// Direct drunkenness is reapplied as the syndrome on a life tick, and full
/// heal cures active syndromes instead of only zeroing the drunkenness meter.
/datum/unit_test/syndrome_inebriation_reapply/Run()
	var/mob/living/carbon/human/patient = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	patient.drunkenness = 25
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/inebriation), "direct drunkenness starts without a syndrome")
	patient.handle_status_effects(SSMOBS_DT, 1)
	var/datum/active_syndrome/reapplied = patient.has_syndrome(/datum/syndrome/inebriation)
	TEST_ASSERT(reapplied, "a life tick reapplies inebriation when drunkenness is set directly")
	TEST_ASSERT(!reapplied.finished, "the reapplied inebriation syndrome is active")
	TEST_ASSERT_EQUAL(reapplied.concentration, INEBRIATION_CONCENTRATION_ADDED, "the reapplied syndrome gets the starting concentration")

	patient.fully_heal()
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/inebriation), "full heal cures inebriation")
	TEST_ASSERT(!LAZYLEN(patient.active_syndromes), "full heal clears active syndromes")
	TEST_ASSERT_EQUAL(patient.drunkenness, 0, "full heal sobers the mob")

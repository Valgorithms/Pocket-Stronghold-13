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
	TEST_ASSERT_EQUAL(GLOB.syndrome_test_log.Join(","), "first:start,first:tick", "only the first stage ran at application")

	active.tick(1)
	TEST_ASSERT(active.stages[2].started, "the second stage starts at its delay")
	TEST_ASSERT(!active.stages[1].ended, "the first stage has not expired yet")
	TEST_ASSERT_EQUAL(GLOB.syndrome_test_log.Join(","), "first:start,first:tick,first:tick,second:start,second:tick", "the second stage runs after the first")

	active.tick(1)
	TEST_ASSERT(active.stages[1].ended, "the first stage expires at its duration")
	TEST_ASSERT(!active.stages[2].ended, "the second stage is still running")
	TEST_ASSERT(!active.finished, "the syndrome persists while a stage runs")

	active.tick(1)
	TEST_ASSERT(active.stages[2].ended, "the second stage expires")
	TEST_ASSERT(active.finished, "the syndrome ends when every stage expired")
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/syndrome_test_timed), "the expired syndrome is removed from the mob")
	TEST_ASSERT(!(active in patient.active_syndromes), "the active list no longer holds it")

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
	patient.process_syndromes(100)
	TEST_ASSERT(!chronic.finished, "a chronic stage persists")
	TEST_ASSERT(chronic in patient.active_syndromes, "the chronic syndrome stays on the mob")
	TEST_ASSERT(chronic.stages[1].started && !chronic.stages[1].ended, "the chronic stage is still running")
	var/list/status_tab = patient.get_status_tab_items()
	TEST_ASSERT(findtext(status_tab.Join("\n"), "test chronic"), "the status tab lists the affliction")

	patient.cure_syndrome(/datum/syndrome/syndrome_test_chronic)
	TEST_ASSERT(chronic.finished, "curing ends the active syndrome")
	TEST_ASSERT(chronic.stages[1].ended, "curing ends the chronic stage")
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/syndrome_test_chronic), "the cured syndrome is gone")

	var/datum/active_syndrome/timed = patient.apply_syndrome(/datum/syndrome/syndrome_test_timed)
	TEST_ASSERT(timed.stages[1].started && !timed.stages[2].started, "one stage runs while the next is pending")
	TEST_ASSERT(patient.cure_syndrome(/datum/syndrome/syndrome_test_timed), "curing reports that it removed a syndrome")
	TEST_ASSERT(timed.finished, "curing ends the timed syndrome")
	TEST_ASSERT(timed.stages[1].ended && timed.stages[2].ended, "curing removes running and pending stages")
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/syndrome_test_timed), "no stage survives the cure")

/// Reagent exposure transmits a syndrome only over its declared routes:
/// ingestion and injection here, not contact.
/datum/unit_test/syndrome_routes/Run()
	var/mob/living/carbon/human/patient = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	var/datum/reagent/syndrome_test_reagent/reagent = new
	reagent.expose_mob(patient, TOUCH, 5)
	TEST_ASSERT(!patient.has_syndrome(/datum/syndrome/syndrome_test_route), "a contact exposure does not transmit an ingested or injected syndrome")

	reagent.expose_mob(patient, INGEST, 5)
	TEST_ASSERT(patient.has_syndrome(/datum/syndrome/syndrome_test_route), "ingestion transmits the syndrome")
	patient.cure_syndrome(/datum/syndrome/syndrome_test_route)

	reagent.expose_mob(patient, INJECT, 5)
	TEST_ASSERT(patient.has_syndrome(/datum/syndrome/syndrome_test_route), "injection transmits the syndrome")
	qdel(reagent)

/// Inebriation proof: drinking and injecting alcohol apply the inebriation
/// syndrome and its stages in order, and the status tab shows it.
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

	drunkard.process_syndromes(10)
	TEST_ASSERT(inebriation.stages[2].started, "dizziness starts after its delay")
	TEST_ASSERT(!inebriation.stages[3].started, "blackout symptoms wait longer")
	drunkard.process_syndromes(10)
	TEST_ASSERT(inebriation.stages[3].started, "blackout symptoms start after their delay")

	TEST_ASSERT(drunkard.cure_syndrome(/datum/syndrome/inebriation), "inebriation can be cured")
	TEST_ASSERT(!drunkard.has_syndrome(/datum/syndrome/inebriation), "curing removes inebriation")
	TEST_ASSERT_EQUAL(drunkard.drunkenness, 0, "curing inebriation sobers the mob")

	var/mob/living/carbon/human/injected = allocate(/mob/living/carbon/human, locate(base.x + 1, base.y, base.z))
	var/datum/reagents/syringe = new(10, INJECTABLE)
	syringe.add_reagent(/datum/reagent/consumable/ethanol/beer, 5)
	syringe.trans_to(injected, 5, methods = INJECT)
	qdel(syringe)
	TEST_ASSERT(injected.has_syndrome(/datum/syndrome/inebriation), "injected alcohol applies the inebriation syndrome")

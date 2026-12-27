/// Broken bones, splints and crutches; dirty wounds, infections and soap; surgery and
/// wooden limbs; what a save keeps of them; and an unplayed doctor doing all of it.
/datum/unit_test/fortress_medicine

/datum/unit_test/fortress_medicine/proc/make_dwarf(turf/T, level = SKILL_LEVEL_NONE)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, T)
	H.set_species(/datum/species/dwarf)
	if(level > SKILL_LEVEL_NONE)
		H.mind_initialize()
		H.set_experience(/datum/skill/medicine, SKILL_EXP_LIST[level], TRUE)
	H.cached_multiplicative_actions_slowdown = 0.1 // so the test needn't wait long
	GLOB.dwarf_list -= H // or the fortress hands it to the AI while a test waits
	return H

/datum/unit_test/fortress_medicine/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/patient = make_dwarf(base)
	bones(patient)
	infections(patient)
	surgery(patient)
	saving(patient)
	fires(base)
	unplayed(base)

/datum/unit_test/fortress_medicine/proc/bones(mob/living/carbon/human/patient)
	var/obj/item/bodypart/leg = patient.get_bodypart(BODY_ZONE_L_LEG)
	TEST_ASSERT(leg.break_bone(), "A leg can break")
	TEST_ASSERT(leg.bodypart_disabled, "A broken leg can't be stood on")
	TEST_ASSERT_EQUAL(patient.usable_legs, 1, "One leg is left")
	var/limp = patient.limb_slowdown()
	var/obj/item/crutch/crutch = allocate(/obj/item/crutch, get_turf(patient))
	patient.put_in_hands(crutch)
	TEST_ASSERT(patient.limb_slowdown() < limp, "A crutch helps on one leg")
	var/datum/movespeed_modifier/slow = LAZYACCESS(patient.movespeed_modification, "[/datum/movespeed_modifier/limbless]")
	TEST_ASSERT(slow && slow.multiplicative_slowdown < limp, "Taking the crutch in hand speeds the walk up")
	patient.dropItemToGround(crutch)
	slow = LAZYACCESS(patient.movespeed_modification, "[/datum/movespeed_modifier/limbless]")
	TEST_ASSERT_EQUAL(slow?.multiplicative_slowdown, limp, "Without it the limp is back")
	TEST_ASSERT(length(medical_diagnosis(patient)), "The diagnosis finds the broken leg")

	var/before = leg.broken
	leg.injury_life(10)
	TEST_ASSERT_EQUAL(leg.broken, before - 10, "A bone knits by itself")
	leg.splinted = TRUE
	before = leg.broken
	leg.injury_life(10)
	TEST_ASSERT_EQUAL(leg.broken, before - 40, "A splinted bone knits four times as fast")
	leg.injury_life(BONE_KNIT_TIME)
	TEST_ASSERT(!leg.broken && !leg.splinted && !leg.bodypart_disabled, "A knit leg works again")
	TEST_ASSERT_EQUAL(patient.usable_legs, 2, "Both legs carry again")

	var/obj/item/bodypart/head = patient.get_bodypart(BODY_ZONE_HEAD)
	TEST_ASSERT(!head.break_bone(), "Only arms and legs break")

/datum/unit_test/fortress_medicine/proc/infections(mob/living/carbon/human/patient)
	var/obj/item/bodypart/arm = patient.get_bodypart(BODY_ZONE_R_ARM)
	arm.receive_damage(20, attack_type = SHARP)
	TEST_ASSERT(arm.open_wound, "A cut opens a wound")
	TEST_ASSERT(limb_needs_washing(arm), "It wants washing")
	arm.infection = 10
	arm.injury_life(100)
	TEST_ASSERT(arm.infection > 10, "An infection left alone grows")
	wash_limb(arm)
	TEST_ASSERT(!arm.open_wound && !limb_needs_washing(arm), "A washed wound is clean")
	var/before = arm.infection
	arm.injury_life(10)
	TEST_ASSERT(arm.infection < before, "Washing drives an infection back")
	arm.washed_until = 0
	arm.infection = INFECTION_MAX
	var/blood = patient.blood_volume
	arm.injury_life(100)
	TEST_ASSERT(patient.blood_volume < blood, "A grave infection costs blood")
	patient.fully_heal(TRUE)
	arm = patient.get_bodypart(BODY_ZONE_R_ARM)
	TEST_ASSERT(!arm.infection && !patient.injured, "A full heal takes everything away")

/datum/unit_test/fortress_medicine/proc/surgery(mob/living/carbon/human/patient)
	var/turf/beside = locate(patient.x + 1, patient.y, patient.z)
	var/mob/living/carbon/human/surgeon = make_dwarf(beside, SKILL_LEVEL_LEGEND)
	surgeon.a_intent = INTENT_HELP
	var/obj/item/kitchen/knife/knife = allocate(/obj/item/kitchen/knife, beside)
	surgeon.put_in_hands(knife)
	patient.set_resting(TRUE, TRUE, TRUE)
	TEST_ASSERT(isnull(surgery_mess(patient)), "Nobody is operated on on the ground")
	var/obj/structure/table/optable/wooden/table = allocate(/obj/structure/table/optable/wooden, patient.loc)
	TEST_ASSERT_EQUAL(surgery_mess(patient), 0, "A surgery table is the best place")
	TEST_ASSERT_EQUAL(table.lying_patient(), patient, "The table knows who lies on it")
	TEST_ASSERT(surgery_chance(surgeon, 0) > surgery_chance(patient, 0), "A better surgeon fails less")

	var/obj/item/bodypart/arm = patient.get_bodypart(BODY_ZONE_L_ARM)
	arm.break_bone()
	arm.infection = 50
	TEST_ASSERT_EQUAL(length(surgery_needed(patient)), 2, "The arm wants setting and cleaning")
	for(var/i in 1 to 20) // A surgeon's knife may slip.
		if(operate(surgeon, patient, knife, SURGERY_SET, BODY_ZONE_L_ARM))
			break
	TEST_ASSERT(arm.bone_set, "Surgery sets a bone")
	for(var/i in 1 to 20)
		if(operate(surgeon, patient, knife, SURGERY_CLEAN, BODY_ZONE_L_ARM))
			break
	TEST_ASSERT(!arm.infection, "Surgery cuts an infection out")
	patient.fully_heal(TRUE)

	var/obj/item/bodypart/leg = patient.get_bodypart(BODY_ZONE_R_LEG)
	leg.drop_limb()
	qdel(leg)
	TEST_ASSERT(!operate(surgeon, patient, knife, SURGERY_FIT, BODY_ZONE_R_LEG), "Fitting a leg takes a leg")
	var/obj/item/wooden_limb/leg/peg = allocate(/obj/item/wooden_limb/leg, beside)
	for(var/i in 1 to 20)
		if(operate(surgeon, patient, knife, SURGERY_FIT, BODY_ZONE_R_LEG))
			break
	leg = patient.get_bodypart(BODY_ZONE_R_LEG)
	TEST_ASSERT(leg?.wooden_item && QDELETED(peg), "The wooden leg is fitted")
	TEST_ASSERT_EQUAL(patient.usable_legs, 2, "It can be stood on")
	TEST_ASSERT(patient.limb_slowdown() > 0 && patient.limb_slowdown() < 3, "It walks a little slower than a leg")
	var/health = patient.health
	leg.receive_damage(20, attack_type = SHARP)
	TEST_ASSERT(!leg.open_wound && !leg.broken, "Wood has no wounds")
	TEST_ASSERT_EQUAL(patient.health, health, "Damage to wood doesn't hurt")
	leg.receive_damage(100, wound_bonus = CANT_WOUND)
	TEST_ASSERT(leg.bodypart_disabled, "Split wood carries nobody")
	var/obj/item/stack/sheet/planks/planks = allocate(/obj/item/stack/sheet/planks, beside, 5)
	TEST_ASSERT(planks.mend_wooden_limb(surgeon, patient, leg), "A plank goes into the leg")
	TEST_ASSERT(!leg.bodypart_disabled, "A plank mends it")
	leg.drop_limb()
	var/obj/item/wooden_limb/leg/off = locate() in patient.loc
	TEST_ASSERT(off, "A wooden leg that comes off is a thing again")
	qdel(off)
	patient.set_resting(FALSE, TRUE, TRUE)

/datum/unit_test/fortress_medicine/proc/saving(mob/living/carbon/human/patient)
	patient.fully_heal(TRUE)
	TEST_ASSERT(isnull(save_limbs(patient)), "Whole limbs take no room in a save")
	for(var/zone in list(BODY_ZONE_L_ARM, BODY_ZONE_R_LEG))
		var/obj/item/bodypart/lost = patient.get_bodypart(zone)
		lost.drop_limb(TRUE)
		qdel(lost)
	fit_wooden_limb(patient, BODY_ZONE_R_LEG)
	var/obj/item/bodypart/arm = patient.get_bodypart(BODY_ZONE_R_ARM)
	arm.break_bone()
	arm.splinted = TRUE
	arm.infection = 33
	var/list/saved = json_decode(json_encode(save_limbs(patient)))
	var/mob/living/carbon/human/loaded = make_dwarf(get_turf(patient))
	load_limbs(loaded, saved)
	TEST_ASSERT(!loaded.get_bodypart(BODY_ZONE_L_ARM), "A lost arm stays lost")
	var/obj/item/bodypart/peg = loaded.get_bodypart(BODY_ZONE_R_LEG)
	TEST_ASSERT(peg?.wooden_item, "A wooden leg stays")
	arm = loaded.get_bodypart(BODY_ZONE_R_ARM)
	TEST_ASSERT(arm.broken && arm.splinted && arm.bodypart_disabled, "A broken arm stays broken and splinted")
	TEST_ASSERT_EQUAL(arm.infection, 33, "An infection stays")

/datum/unit_test/fortress_medicine/proc/fires(turf/base)
	var/obj/structure/stove/stove = allocate(/obj/structure/stove, locate(base.x, base.y + 2, base.z))
	var/obj/item/log/log = allocate(/obj/item/log, base)
	stove.leave_ash(log)
	stove.leave_ash(log)
	var/obj/item/stack/sheet/ash/ash = locate() in get_turf(stove)
	TEST_ASSERT_EQUAL(ash?.amount, 2, "Two logs leave two handfuls of ash in one heap")
	allocated += ash

/// An unplayed doctor washes, splints and operates by itself, step by step.
/datum/unit_test/fortress_medicine/proc/unplayed(turf/base)
	var/turf/place = locate(base.x + 2, base.y + 2, base.z)
	var/mob/living/carbon/human/doctor = make_dwarf(locate(place.x + 1, place.y, place.z), SKILL_LEVEL_LEGEND)
	var/mob/living/carbon/human/hurt = make_dwarf(place)
	var/datum/ai_controller/dwarf/controller = new(doctor)
	allocated += controller
	controller.set_ai_status(AI_STATUS_OFF) // The test takes its steps.
	allocate(/obj/structure/table/optable/wooden, place)
	hurt.set_resting(TRUE, TRUE, TRUE)
	var/obj/item/bodypart/leg = hurt.get_bodypart(BODY_ZONE_L_LEG)
	leg.receive_damage(15, attack_type = SHARP, wound_bonus = 0)
	leg.generic_bleedstacks = 3
	leg.break_bone()
	TEST_ASSERT(hurt in dwarf_ai_patients(doctor, controller), "The doctor sees the patient")
	TEST_ASSERT(isnull(dwarf_ai_next_care(doctor, controller, hurt)), "Empty hands can do nothing")
	for(var/path in list(/obj/item/soap/tallow, /obj/item/stack/bandage, /obj/item/stack/splint, /obj/item/kitchen/knife))
		var/obj/item/thing = allocate(path, doctor.loc)
		doctor.dropItemToGround(doctor.get_active_held_item())
		doctor.put_in_hands(thing)
	var/list/done = list()
	for(var/i in 1 to 30)
		var/list/care = dwarf_ai_next_care(doctor, controller, hurt)
		if(!care)
			break
		done |= care[1]
		TEST_ASSERT(dwarf_ai_wield(doctor, care[3]), "The doctor takes [care[3]] in hand")
		dwarf_ai_give_care(doctor, controller, hurt, care)
	TEST_ASSERT_EQUAL(done.Join(" "), "wash bind splint set", "It washes, binds, splints and sets, in that order")
	TEST_ASSERT(leg.splinted && leg.bone_set && !leg.open_wound, "The leg is seen to")

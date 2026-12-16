/// The hospital: bandages stop bleeding and close wounds, a hospital bed heals its
/// patient and heals faster when tended, and the chief medical dwarf tends better.
/datum/unit_test/fortress_hospital

/datum/unit_test/fortress_hospital/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/patient = allocate(/mob/living/carbon/human, base)
	patient.set_species(/datum/species/dwarf)
	var/mob/living/carbon/human/doctor = allocate(/mob/living/carbon/human, base)
	doctor.set_species(/datum/species/dwarf)

	var/obj/item/bodypart/arm = patient.get_bodypart(BODY_ZONE_L_ARM)
	arm.receive_damage(30)
	arm.generic_bleedstacks = 5
	TEST_ASSERT(arm.get_bleed_rate(), "A cut arm bleeds")
	TEST_ASSERT(length(medical_diagnosis(patient)), "The diagnosis finds the wound")
	bandage_limb(arm, SKILL_LEVEL_NONE)
	TEST_ASSERT(!arm.get_bleed_rate(), "A bandage stops the bleeding")
	TEST_ASSERT_EQUAL(arm.brute_dam, 25, "A novice's bandage closes 5 damage")
	bandage_limb(arm, SKILL_LEVEL_NONE + 3)
	TEST_ASSERT_EQUAL(arm.brute_dam, 11, "A better doctor closes more")

	var/obj/structure/bed/hospital/bed = allocate(/obj/structure/bed/hospital, locate(base.x + 1, base.y, base.z))
	patient.forceMove(get_turf(bed))
	bed.buckle_mob(patient, force = TRUE)
	TEST_ASSERT_EQUAL(bed.patient(), patient, "The patient lies in the bed")
	var/untended = bed.heal_rate()
	bed.process(10)
	TEST_ASSERT(arm.brute_dam < 11, "A hospital bed heals its patient")
	bed.set_tended(doctor)
	var/tended = bed.heal_rate()
	TEST_ASSERT(tended > untended, "Tending speeds healing")
	TEST_ASSERT_EQUAL(bed.tended_by, doctor.real_name, "The bed remembers who tended the patient")

	var/datum/fortress_state/fort = GLOB.fortress
	var/old_level = medicine_level(doctor)
	fort.set_position(FORTRESS_POSITION_DOCTOR, doctor, TRUE)
	TEST_ASSERT_EQUAL(medicine_level(doctor), old_level + 2, "The chief medical dwarf tends two levels better")
	bed.set_tended(doctor)
	TEST_ASSERT(bed.heal_rate() > tended, "The chief medical dwarf's tending heals faster still")
	fort.set_position(FORTRESS_POSITION_DOCTOR, null)
	bed.unbuckle_mob(patient, force = TRUE)
	TEST_ASSERT(!bed.tended_until, "Leaving the bed ends the tending")

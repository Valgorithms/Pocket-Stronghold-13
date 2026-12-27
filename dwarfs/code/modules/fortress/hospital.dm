// The hospital (Fortress Mode), after Dwarf Fortress's hospitals and chief medical
// dwarf. Dwarves heal on their own only by drinking; a hospital mends them.
//
// - Bandages, cut from cloth at a tailor's table, stop a limb bleeding and close
//   some of its wounds. Better doctors close more, and faster.
// - A hospital bed heals whoever lies in it, slowly. A dwarf who tends the patient
//   (an empty hand on the bed) makes it heal faster for HOSPITAL_TEND_TIME, the more
//   so the better their Medicine. Looking at the bed tells what is hurt and where.
// - Broken bones, dirty and infected wounds, missing limbs and surgery are in medicine.dm.
// - The chief medical dwarf (from hamlet, appointed by the leader) tends as if two
//   levels better, and a patient tended by them feels looked after.
//
// Art: the bandage reuses the cloth sprite, whitened; the bed reuses the wooden bed.

#define HOSPITAL_TEND_TIME (10 MINUTES)
#define HOSPITAL_TEND_DELAY (5 SECONDS)
#define HOSPITAL_BASE_HEAL 0.2
#define BANDAGE_DELAY (3 SECONDS)
#define DWARF_RESCUE_SIGHT 15

GLOBAL_LIST_EMPTY(hospital_beds)

/// A doctor's Medicine level, counting the chief medical dwarf's two extra levels.
/proc/medicine_level(mob/living/doctor)
	if(!istype(doctor))
		return SKILL_LEVEL_NONE
	. = doctor.get_skill_level(/datum/skill/medicine)
	if(GLOB.fortress.holds_position(doctor, FORTRESS_POSITION_DOCTOR))
		. += 2

/// What is hurt on H, limb by limb, as text lines.
/proc/medical_diagnosis(mob/living/carbon/human/H)
	. = list()
	for(var/obj/item/bodypart/BP as anything in H.bodyparts)
		var/list/hurts = list()
		if(BP.brute_dam >= 1)
			hurts += BP.brute_dam >= 30 ? "badly wounded" : "wounded"
		if(BP.burn_dam >= 1)
			hurts += BP.burn_dam >= 30 ? "badly burned" : "burned"
		if(BP.get_bleed_rate())
			hurts += "bleeding"
		hurts += BP.injury_words()
		if(length(hurts))
			. += "[BP.name]: [english_list(hurts)]"
	for(var/zone in H.lost_limbs())
		. += "[parse_zone(zone)]: missing"
	if(H.blood_volume < BLOOD_VOLUME_SAFE)
		. += "lost a lot of blood"
	. += hidden_threat_marks(H)

// ---- bandages -------------------------------------------------------------------

/obj/item/stack/bandage
	name = "bandages"
	desc = "Strips of clean cloth. Bind a limb with them to stop it bleeding and close its wounds."
	singular_name = "bandage"
	icon = 'dwarfs/icons/items/components.dmi'
	icon_state = "cloth"
	color = "#f4f0e4"
	w_class = WEIGHT_CLASS_SMALL
	max_amount = 10
	novariants = TRUE

/obj/item/stack/bandage/attack(mob/living/M, mob/living/user, params)
	if(!ishuman(M))
		return ..()
	var/mob/living/carbon/human/H = M
	var/obj/item/bodypart/BP = H.get_bodypart(check_zone(user.zone_selected))
	if(!BP)
		to_chat(user, span_warning("[H] has no [parse_zone(user.zone_selected)]."))
		return TRUE
	if(BP.brute_dam < 1 && !BP.get_bleed_rate())
		to_chat(user, span_notice("[H]'s [BP.name] needs no bandage."))
		return TRUE
	var/level = medicine_level(user)
	var/delay = BANDAGE_DELAY * user.get_skill_modifier(/datum/skill/medicine, SKILL_SPEED_MODIFIER) * (H == user ? 1.5 : 1)
	user.visible_message(span_notice("[user] starts binding [H]'s [BP.name]."), span_notice("You start binding [H == user ? "your" : "[H]'s"] [BP.name]."))
	user.limb_work_as("treat")
	if(!do_after(user, delay, H) || QDELETED(src) || QDELETED(user) || user.stat != CONSCIOUS || QDELETED(H) || H.stat == DEAD || QDELETED(BP) || BP.owner != H || !same_storey(user, H))
		return TRUE
	if(!use(1))
		return TRUE
	bandage_limb(BP, level)
	user.adjust_experience(/datum/skill/medicine, rand(3, 6))
	user.visible_message(span_notice("[user] binds [H]'s [BP.name]."), span_notice("You bind [H == user ? "your" : "[H]'s"] [BP.name]."))
	return TRUE

/// Stops a limb bleeding and heals some of its wounds; more for a better doctor.
/proc/bandage_limb(obj/item/bodypart/BP, level)
	BP.generic_bleedstacks = 0
	BP.covered = TRUE
	BP.heal_damage(5 + 3 * max(level - SKILL_LEVEL_NONE, 0), 0)
	BP.owner?.update_damage_overlays()

/datum/crafter_recipe/tailor_recipe/bandages
	name = "bandages"
	reqs = list(/obj/item/stack/sheet/cloth=1)
	result = /obj/item/stack/bandage
	result_amount = 3

// ---- hospital beds --------------------------------------------------------------

/obj/structure/bed/hospital
	name = "hospital bed"
	desc = "A bed with a frame for slings and splints. Whoever lies here heals, faster when a dwarf tends them. Tend the patient with an empty hand."
	color = "#e8e0d0"
	/// When the patient's tending wears off.
	var/tended_until = 0
	/// The tending doctor's Medicine level.
	var/tend_level = SKILL_LEVEL_NONE
	var/tended_by

/obj/structure/bed/hospital/Initialize(mapload)
	. = ..()
	GLOB.hospital_beds += src

/obj/structure/bed/hospital/Destroy()
	GLOB.hospital_beds -= src
	STOP_PROCESSING(SSobj, src)
	return ..()

/obj/structure/bed/hospital/post_buckle_mob(mob/living/M)
	. = ..()
	START_PROCESSING(SSobj, src)

/obj/structure/bed/hospital/post_unbuckle_mob(mob/living/M)
	. = ..()
	tended_until = 0
	tended_by = null
	if(!has_buckled_mobs())
		STOP_PROCESSING(SSobj, src)

/// The patient in the bed, or null.
/obj/structure/bed/hospital/proc/patient()
	for(var/mob/living/carbon/human/H in buckled_mobs)
		return H
	return null

/// How much the patient heals each second.
/obj/structure/bed/hospital/proc/heal_rate()
	. = HOSPITAL_BASE_HEAL
	if(world.time < tended_until)
		. *= 2 + max(tend_level - SKILL_LEVEL_NONE, 0) * 0.5

/obj/structure/bed/hospital/process(delta_time)
	var/mob/living/carbon/human/H = patient()
	if(!H)
		return PROCESS_KILL
	if(H.stat == DEAD)
		return
	var/amount = heal_rate() * delta_time
	H.heal_overall_damage(amount, amount)
	if(world.time < tended_until)
		for(var/obj/item/bodypart/BP as anything in H.bodyparts)
			BP.generic_bleedstacks = 0

/obj/structure/bed/hospital/examine(mob/user)
	. = ..()
	var/mob/living/carbon/human/H = patient()
	if(!H)
		return
	var/list/diagnosis = medical_diagnosis(H)
	. += span_notice("[H]: [length(diagnosis) ? jointext(diagnosis, "; ") : "no injuries left"].")
	if(world.time < tended_until)
		. += span_notice("Tended by [tended_by] for another [DisplayTimeText(tended_until - world.time, 1)].")
	else
		. += span_notice("Nobody is tending [H.p_them()].")

/obj/structure/bed/hospital/attack_hand(mob/living/user)
	var/mob/living/carbon/human/H = patient()
	if(!H || H == user || user.a_intent == INTENT_HARM)
		return ..()
	var/choice = tgui_alert(user, "What do you do for [H]?", "Hospital bed", list("Tend", "Take out of bed"))
	if(!choice || QDELETED(src) || QDELETED(user) || user.stat != CONSCIOUS || patient() != H || !user.Adjacent(src) || !same_storey(user, src))
		return TRUE
	if(choice == "Tend")
		tend(user)
		return TRUE
	return ..()

/// user tends the patient. Returns TRUE when done.
/obj/structure/bed/hospital/proc/tend(mob/living/user)
	var/mob/living/carbon/human/H = patient()
	if(!H)
		return FALSE
	user.visible_message(span_notice("[user] starts tending [H]."), span_notice("You start tending [H]."))
	var/delay = HOSPITAL_TEND_DELAY * user.get_skill_modifier(/datum/skill/medicine, SKILL_SPEED_MODIFIER)
	user.limb_work_as("treat")
	if(!do_after(user, delay, src) || QDELETED(src) || QDELETED(user) || user.stat != CONSCIOUS || QDELETED(H) || H.stat == DEAD || patient() != H || !same_storey(user, src))
		return FALSE
	set_tended(user)
	user.adjust_experience(/datum/skill/medicine, rand(4, 8))
	to_chat(user, span_notice("You clean and dress [H]'s wounds. [length(medical_diagnosis(H)) ? jointext(medical_diagnosis(H), "; ") : "Nothing is left to heal"]."))
	return TRUE

/obj/structure/bed/hospital/proc/set_tended(mob/living/doctor)
	var/mob/living/carbon/human/H = patient()
	tend_level = medicine_level(doctor)
	tended_until = world.time + HOSPITAL_TEND_TIME
	tended_by = doctor.real_name
	if(H && GLOB.fortress.holds_position(doctor, FORTRESS_POSITION_DOCTOR))
		SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "hospital_care", /datum/mood_event/hospital_care)

/datum/mood_event/hospital_care
	description = span_nicegreen("The chief medical dwarf looked after me.\n")
	mood_change = 3
	timeout = 15 MINUTES

/obj/structure/blueprint/hospital_bed
	name = "hospital bed"
	desc = "A bed where the hurt heal, faster when tended."
	target_structure = /obj/structure/bed/hospital
	reqs = list(/obj/item/stack/sheet/planks=8, /obj/item/stack/sheet/cloth=2)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 90

// ---- AI hospital rescue & tending -----------------------------------------------

/// Finds a free hospital bed for H (same storey preferred, connected storey fallback).
/proc/dwarf_ai_find_hospital_bed(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, allow_connected = TRUE)
	if(!H)
		return null
	var/best_same
	var/best_same_dist = INFINITY
	var/best_conn
	var/best_conn_dist = INFINITY
	for(var/obj/structure/bed/hospital/bed as anything in GLOB.hospital_beds)
		if(QDELETED(bed) || !isturf(bed.loc) || bed.z != H.z || length(bed.buckled_mobs))
			continue
		if(controller?.has_failed(bed))
			continue
		var/dist = get_dist(H, bed)
		if(dist > DWARF_RESCUE_SIGHT)
			continue
		if(same_storey(H, bed))
			if(dist < best_same_dist)
				best_same_dist = dist
				best_same = bed
		else if(allow_connected && abs(storey_of(H) - storey_of(bed)) <= 2)
			if(dist < best_conn_dist)
				best_conn_dist = dist
				best_conn = bed
	return best_same || best_conn

/// Finds an injured dwarf in a hospital bed needing tending, on same or nearby storey.
/proc/dwarf_ai_find_untended_bed(mob/living/carbon/human/doctor, datum/ai_controller/dwarf/controller)
	for(var/obj/structure/bed/hospital/bed as anything in GLOB.hospital_beds)
		if(QDELETED(bed) || !isturf(bed.loc) || bed.z != doctor.z || world.time < bed.tended_until)
			continue
		if(controller?.has_failed(bed) || get_dist(doctor, bed) > DWARF_RESCUE_SIGHT)
			continue
		if(!same_storey(doctor, bed) && abs(storey_of(doctor) - storey_of(bed)) > 2)
			continue
		var/mob/living/carbon/human/patient = bed.patient()
		if(!patient || patient == doctor || patient.stat == DEAD)
			continue
		if(patient.health < patient.maxHealth * 0.9 || length(medical_diagnosis(patient)))
			return bed
	return null

/// Finds a downed or critically injured dwarf outside a hospital bed to rescue.
/// One without a usable leg is carried too, when nobody plays it.
/proc/dwarf_ai_find_downed_patient(mob/living/carbon/human/doctor, datum/ai_controller/dwarf/controller)
	var/best
	var/best_dist = INFINITY
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H) || H == doctor || H.stat == DEAD || !isturf(H.loc) || H.z != doctor.z)
			continue
		if(istype(H.buckled, /obj/structure/bed/hospital) || (istype(H.buckled, /obj/structure/restraint) && GLOB.fortress?.sentence_left(H)) || controller?.has_failed(H))
			continue
		if(!same_storey(doctor, H) && abs(storey_of(doctor) - storey_of(H)) > 2)
			continue
		// A dwarf that went to sleep by itself is left to sleep (sleep.dm).
		if((H.stat != UNCONSCIOUS || H.asleep_since) && H.health >= H.maxHealth * 0.4 && (H.usable_legs || !dwarf_ai_running(H)))
			continue
		var/dist = get_dist(doctor, H)
		if(dist <= DWARF_RESCUE_SIGHT && dist < best_dist)
			best_dist = dist
			best = H
	return best

/// Uses a bandage carried by doctor on patient's worst wounded/bleeding limb if available.
/proc/dwarf_ai_bandage_patient(mob/living/carbon/human/doctor, mob/living/carbon/human/patient)
	if(QDELETED(doctor) || QDELETED(patient) || patient.stat == DEAD)
		return FALSE
	var/obj/item/stack/bandage/bandages
	for(var/obj/item/stack/bandage/B in doctor.held_items)
		bandages = B
		break
	if(!bandages)
		for(var/obj/item/stack/bandage/B in doctor.GetAllContents())
			bandages = B
			break
	if(!bandages || bandages.amount < 1)
		return FALSE
	var/obj/item/bodypart/worst
	var/worst_score = 0
	for(var/obj/item/bodypart/BP as anything in patient.bodyparts)
		var/score = BP.brute_dam + BP.get_bleed_rate() * 10
		if(score >= 1 && score > worst_score)
			worst_score = score
			worst = BP
	if(!worst || !bandages.use(1))
		return FALSE
	bandage_limb(worst, medicine_level(doctor))
	doctor.adjust_experience(/datum/skill/medicine, rand(3, 6))
	doctor.visible_message(span_notice("[doctor] binds [patient]'s [worst.name]."))
	return TRUE

/// Chooses hospital rescue or tending work for an idle dwarf/doctor.
/proc/dwarf_ai_rescue_or_tend(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!H || H.stat != CONSCIOUS || H.health < H.maxHealth * 0.6)
		return FALSE
	var/datum/weakref/patient_ref = controller.blackboard["dwarf_rescue_patient"]
	var/mob/living/carbon/human/carried = patient_ref?.resolve()
	if(carried)
		if(QDELETED(carried) || carried.stat == DEAD || istype(carried.buckled, /obj/structure/bed/hospital))
			controller.blackboard["dwarf_rescue_patient"] = null
		else
			var/obj/structure/bed/hospital/bed = dwarf_ai_find_hospital_bed(H, controller, TRUE)
			if(bed)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/rescue_drop, bed)
				return TRUE
			controller.blackboard["dwarf_rescue_patient"] = null
			return FALSE
	var/obj/structure/bed/hospital/untended = dwarf_ai_find_untended_bed(H, controller)
	if(untended)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/tend_patient, untended)
		return TRUE
	var/mob/living/carbon/human/downed = dwarf_ai_find_downed_patient(H, controller)
	if(downed && dwarf_ai_find_hospital_bed(H, controller, TRUE))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/rescue_pick, downed)
		return TRUE
	return FALSE

/datum/ai_behavior/dwarf_need/tend_patient/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/bed/hospital/bed)
	var/mob/living/carbon/human/patient = bed?.patient()
	return !QDELETED(bed) && patient && patient.stat != DEAD && world.time >= bed.tended_until

/datum/ai_behavior/dwarf_need/tend_patient/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/bed/hospital/bed)
	var/mob/living/carbon/human/patient = bed.patient()
	if(!patient || patient.stat == DEAD || !same_storey(H, bed))
		return FALSE
	bed.set_tended(H)
	dwarf_ai_bandage_patient(H, patient)
	H.adjust_experience(/datum/skill/medicine, rand(4, 8))
	H.face_atom(patient)
	H.limb_work_for("treat", 4 SECONDS)
	return TRUE

/datum/ai_behavior/dwarf_need/rescue_pick/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/patient)
	if(QDELETED(patient) || patient.stat == DEAD || istype(patient.buckled, /obj/structure/bed/hospital))
		return FALSE
	if(istype(patient.buckled, /obj/structure/restraint) && GLOB.fortress?.sentence_left(patient))
		return FALSE
	return TRUE

/datum/ai_behavior/dwarf_need/rescue_pick/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/patient)
	if(QDELETED(patient) || patient.stat == DEAD || !same_storey(H, patient))
		return FALSE
	if(istype(patient.buckled, /obj/structure/restraint) && GLOB.fortress?.sentence_left(patient))
		return FALSE
	if(patient.buckled)
		patient.buckled.unbuckle_mob(patient)
	controller.blackboard["dwarf_rescue_patient"] = WEAKREF(patient)
	var/obj/structure/bed/hospital/bed = dwarf_ai_find_hospital_bed(H, controller, TRUE)
	if(!bed)
		controller.blackboard["dwarf_rescue_patient"] = null
		return FALSE
	patient.visible_message(span_notice("[H] lifts [patient] to carry [patient.p_them()] to a hospital bed."))
	H.limb_act_at(patient, "pick up")
	return TRUE

/datum/ai_behavior/dwarf_need/rescue_drop/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/bed/hospital/bed)
	var/datum/weakref/patient_ref = controller.blackboard["dwarf_rescue_patient"]
	var/mob/living/carbon/human/patient = patient_ref?.resolve()
	return !QDELETED(bed) && !length(bed.buckled_mobs) && !QDELETED(patient) && patient.stat != DEAD

/datum/ai_behavior/dwarf_need/rescue_drop/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/bed/hospital/bed)
	var/datum/weakref/patient_ref = controller.blackboard["dwarf_rescue_patient"]
	var/mob/living/carbon/human/patient = patient_ref?.resolve()
	controller.blackboard["dwarf_rescue_patient"] = null
	if(QDELETED(patient) || patient.stat == DEAD || length(bed.buckled_mobs) || !same_storey(H, bed))
		return FALSE
	patient.forceMove(get_turf(bed))
	patient.set_storey(storey_of(bed))
	bed.buckle_mob(patient, force = TRUE)
	if(bed.patient() != patient)
		return FALSE
	bed.set_tended(H)
	dwarf_ai_bandage_patient(H, patient)
	H.face_atom(patient)
	H.limb_work_for("treat", 4 SECONDS)
	return TRUE

#undef HOSPITAL_TEND_TIME
#undef HOSPITAL_TEND_DELAY
#undef HOSPITAL_BASE_HEAL
#undef BANDAGE_DELAY
#undef DWARF_RESCUE_SIGHT

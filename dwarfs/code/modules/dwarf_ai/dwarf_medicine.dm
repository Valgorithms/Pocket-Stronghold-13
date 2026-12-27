// What unplayed dwarves do about broken bones, dirty wounds, infections and lost limbs
// (fortress/medicine.dm), with the same things and the same procs a player uses:
//
// - Somebody hurt that way lies down on a free surgery table when surgery is needed and
//   somebody could do it, or else in a hospital bed, and waits a while for a doctor. When
//   nobody came it treats itself as well as it can.
// - Whoever is free treats a waiting patient: washes and binds wounds, splints bones, does
//   the surgery and mends wooden limbs, fetching what that takes. The best doctor awake cuts,
//   unless the patient has waited long. Players are only cut open on a surgery table.
// - Somebody with one good leg takes a crutch along when a hand is free.

/// How long somebody lies waiting for a doctor, and how long until it tries again.
#define CARE_WAIT (4 MINUTES)
#define CARE_RETRY (8 MINUTES)
/// How long it stays on the table after the surgery, for the cut to be bound.
#define CARE_AFTER (30 SECONDS)
/// How long a patient waits for the best doctor.
#define CARE_BEST_WAIT (1 MINUTES)
#define CARE_SIGHT 32
/// The least chance of success an unplayed surgeon cuts with.
#define CARE_LEAST_CHANCE 50
#define CARE_WASH "wash"
#define CARE_BIND "bind"
#define CARE_SPLINT "splint"
#define CARE_MEND "mend"

/mob/living/carbon/human
	/// Until when an unplayed dwarf lies waiting for a doctor, since when, and when it tries that again.
	var/tmp/care_until = 0
	var/tmp/care_since = 0
	var/tmp/next_care = 0

/// TRUE when I is the crutch H walks on.
/proc/dwarf_ai_leans_on(mob/living/carbon/human/H, obj/item/I)
	return istype(I, /obj/item/crutch) && H.usable_legs == 1

/// TRUE when a doctor with the right things could do something for H.
/proc/dwarf_ai_needs_care(mob/living/carbon/human/H)
	if(!H.injured)
		return FALSE
	for(var/obj/item/bodypart/BP as anything in H.bodyparts)
		if(limb_needs_splint(BP) || limb_needs_washing(BP))
			return TRUE
	return dwarf_ai_needs_cutting(H)

/// TRUE when a bone of H wants setting or an infection cutting out.
/proc/dwarf_ai_needs_cutting(mob/living/carbon/human/H)
	for(var/obj/item/bodypart/BP as anything in H.bodyparts)
		if((BP.broken && !BP.bone_set) || BP.infection >= INFECTION_DEEP)
			return TRUE
	return FALSE

/// TRUE when H may lie waiting for a doctor any longer.
/proc/dwarf_ai_awaiting_care(mob/living/carbon/human/H)
	if(!H.care_until)
		return FALSE
	if(!dwarf_ai_needs_care(H)) // All seen to, so it may come back at once with something new.
		H.care_until = 0
		H.next_care = 0
	return world.time < H.care_until

/// TRUE while H waits on a surgery table or is operated on there; gets it up after that.
/proc/dwarf_ai_on_surgery_table(mob/living/carbon/human/H)
	if(!H.care_until || !H.resting)
		return FALSE
	if(H.carer_until > world.time)
		return TRUE
	if(storey_locate(/obj/structure/table/optable, H.loc, H) && (length(H.lost_limbs()) ? world.time < H.care_until : dwarf_ai_awaiting_care(H)))
		return TRUE
	H.care_until = 0
	H.set_resting(FALSE, TRUE)
	return FALSE

/// The best free surgeon for patient that is awake and near, or null when nobody would dare.
/proc/dwarf_ai_surgeon(mob/living/carbon/human/patient, mess)
	RETURN_TYPE(/mob/living/carbon/human)
	var/best_level = 0
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H) || H == patient || H.stat != CONSCIOUS || H.z != patient.z || get_dist(H, patient) > CARE_SIGHT || !dwarf_ai_running(H))
			continue
		var/level = medicine_level(H)
		if(level > best_level && surgery_chance(H, mess) >= CARE_LEAST_CHANCE)
			best_level = level
			. = H

/// The closest free surgery table H can get to, or null.
/proc/dwarf_ai_free_surgery_table(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/best_dist = CARE_SIGHT + 1
	for(var/obj/structure/table/optable/wooden/table as anything in GLOB.surgery_tables)
		if(QDELETED(table) || !isturf(table.loc) || table.z != H.z || controller.has_failed(table) || table.lying_patient())
			continue
		if(!same_storey(H, table) && abs(storey_of(H) - storey_of(table)) > 2)
			continue
		var/dist = get_dist(H, table)
		if(dist < best_dist)
			best_dist = dist
			. = table

/// Medicine for whoever needs it. TRUE when H went to do something about it.
/proc/dwarf_ai_medicine(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(H.usable_legs == 1 && !H.is_holding_item_of_type(/obj/item/crutch) && length(H.get_empty_held_indexes()))
		var/obj/item/crutch = dwarf_ai_find(H, controller, /obj/item/crutch)
		if(crutch)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, crutch)
			return TRUE
	for(var/mob/living/carbon/human/patient as anything in dwarf_ai_patients(H, controller))
		if(dwarf_ai_start_care(H, controller, patient))
			return TRUE
	if(world.time < H.next_care)
		return dwarf_ai_needs_care(H) && dwarf_ai_start_care(H, controller, H)
	return dwarf_ai_seek_care(H, controller)

/// H goes to lie down where a doctor can treat it, when it needs one.
/proc/dwarf_ai_seek_care(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/lost = FALSE
	for(var/zone in H.lost_limbs())
		for(var/obj/item/wooden_limb/limb in oview(9, H))
			if(limb.fits[zone] && dwarf_ai_item_accessible(H, controller, limb))
				lost = TRUE
	if(!lost && !dwarf_ai_needs_care(H))
		return FALSE
	var/atom/movable/place
	if((lost || dwarf_ai_needs_cutting(H)) && dwarf_ai_surgeon(H, 0))
		place = dwarf_ai_free_surgery_table(H, controller)
	if(!place && dwarf_ai_needs_care(H))
		place = dwarf_ai_find_hospital_bed(H, controller)
	if(!place) // All taken, or none built.
		H.next_care = world.time + 1 MINUTES
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/lie_for_care, place)
	return TRUE

/datum/ai_behavior/dwarf_need/lie_for_care/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/movable/place)
	if(!dwarf_ai_storey_near(H, place))
		return FALSE
	var/obj/structure/table/optable/wooden/table = place
	if(istype(table))
		return !table.lying_patient()
	return !length(place.buckled_mobs)

/datum/ai_behavior/dwarf_need/lie_for_care/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/movable/place)
	if(!same_storey(H, place))
		return FALSE
	if(istype(place, /obj/structure/bed))
		place.buckle_mob(H, check_loc = FALSE)
		if(H.buckled != place)
			return FALSE
	else
		H.forceMove(place.loc)
		H.set_storey(storey_of(place))
		H.set_resting(TRUE, TRUE)
		H.visible_message(span_notice("[H] lies down on [place]."))
	H.care_since = world.time
	H.care_until = world.time + CARE_WAIT
	H.next_care = world.time + CARE_WAIT + CARE_RETRY
	return TRUE

/// Who lies in a hospital bed or on a surgery table near doctor, not treated by another.
/proc/dwarf_ai_patients(mob/living/carbon/human/doctor, datum/ai_controller/dwarf/controller)
	. = list()
	if(doctor.health < doctor.maxHealth * 0.6)
		return
	var/list/patients = list()
	for(var/obj/structure/table/optable/wooden/table as anything in GLOB.surgery_tables)
		if(table.z == doctor.z)
			patients += table.lying_patient()
	for(var/obj/structure/bed/hospital/bed as anything in GLOB.hospital_beds)
		if(bed.z == doctor.z)
			patients += bed.patient()
	for(var/mob/living/carbon/human/patient in patients)
		if(patient == doctor || patient.stat == DEAD || controller.has_failed(patient) || get_dist(doctor, patient) > CARE_SIGHT)
			continue
		if(!same_storey(doctor, patient) && abs(storey_of(doctor) - storey_of(patient)) > 2)
			continue
		if(patient.carer_until > world.time && !IS_WEAKREF_OF(doctor, patient.carer))
			continue
		. += patient

/// A thing of type that doctor carries anywhere, or the closest one it can fetch, or null.
/proc/dwarf_ai_care_item(mob/living/carbon/human/doctor, datum/ai_controller/dwarf/controller, type)
	for(var/obj/item/I in doctor.GetAllContents())
		if(istype(I, type) && !controller.has_failed(I))
			return I
	return dwarf_craft_find_part(doctor, controller, type)

/// What doctor does next for patient, as list(kind, zone, item, wooden limb), or null.
/proc/dwarf_ai_next_care(mob/living/carbon/human/doctor, datum/ai_controller/dwarf/controller, mob/living/carbon/human/patient)
	var/obj/item/bodypart/dirty
	var/obj/item/bodypart/unbound
	var/obj/item/bodypart/unsplinted
	for(var/obj/item/bodypart/BP as anything in patient.bodyparts)
		if(limb_needs_washing(BP))
			dirty ||= BP
		if(BP.generic_bleedstacks > 0 || (BP.open_wound && !BP.covered))
			unbound ||= BP
		if(limb_needs_splint(BP))
			unsplinted ||= BP
	var/obj/item/thing
	if(dirty)
		thing = dwarf_ai_care_item(doctor, controller, /obj/item/soap/tallow)
		if(thing)
			return list(CARE_WASH, dirty.body_zone, thing)
	if(unbound)
		thing = dwarf_ai_care_item(doctor, controller, /obj/item/stack/bandage)
		if(thing)
			return list(CARE_BIND, unbound.body_zone, thing)
	if(unsplinted)
		thing = dwarf_ai_care_item(doctor, controller, /obj/item/stack/splint)
		if(thing)
			return list(CARE_SPLINT, unsplinted.body_zone, thing)
	. = dwarf_ai_next_cut(doctor, controller, patient)
	if(.)
		return
	var/obj/item/bodypart/split = split_wooden_limb(patient)
	if(split && split.get_damage() >= 10)
		thing = dwarf_ai_care_item(doctor, controller, /obj/item/stack/sheet/planks)
		if(thing)
			return list(CARE_MEND, split.body_zone, thing)
	return null

/// The surgery doctor does next on patient, as dwarf_ai_next_care() has it, or null.
/proc/dwarf_ai_next_cut(mob/living/carbon/human/doctor, datum/ai_controller/dwarf/controller, mob/living/carbon/human/patient)
	var/mess = surgery_mess(patient)
	if(patient == doctor || isnull(mess) || (mess && !dwarf_ai_running(patient)) || surgery_chance(doctor, mess) < CARE_LEAST_CHANCE)
		return null
	if(patient.health < patient.maxHealth * 0.4 || patient.blood_volume < BLOOD_VOLUME_OKAY)
		return null
	var/list/needs = surgery_needed(patient)
	if(!length(needs))
		return null
	var/mob/living/carbon/human/best = dwarf_ai_surgeon(patient, mess)
	if(best && best != doctor && medicine_level(best) > medicine_level(doctor) && world.time < patient.care_since + CARE_BEST_WAIT)
		return null
	var/obj/item/knife = dwarf_ai_care_item(doctor, controller, /obj/item/kitchen/knife) || dwarf_ai_care_item(doctor, controller, /obj/item/dagger)
	if(!knife)
		return null
	for(var/list/need in needs)
		if(need[1] != SURGERY_FIT)
			return list(need[1], need[2], knife)
		var/is_arm = need[2] == BODY_ZONE_L_ARM || need[2] == BODY_ZONE_R_ARM
		var/obj/item/limb = dwarf_ai_care_item(doctor, controller, is_arm ? /obj/item/wooden_limb/arm : /obj/item/wooden_limb/leg)
		if(limb)
			return list(need[1], need[2], knife, limb)
	return null

/// doctor fetches what the next treatment of patient takes, or goes to do it. TRUE when it did either.
/proc/dwarf_ai_start_care(mob/living/carbon/human/doctor, datum/ai_controller/dwarf/controller, mob/living/carbon/human/patient)
	var/list/care = dwarf_ai_next_care(doctor, controller, patient)
	if(!care)
		return FALSE
	// Others leave this patient alone while the doctor walks. Lying longer is fine once somebody comes.
	patient.carer = WEAKREF(doctor)
	patient.carer_until = world.time + 15 SECONDS
	if(patient.care_until)
		patient.care_until = max(patient.care_until, world.time + 1 MINUTES)
	for(var/i in length(care) to 3 step -1) // The wooden limb first, so the knife is in hand last.
		var/obj/item/thing = care[i]
		if(!(thing in doctor.GetAllContents()))
			controller.blackboard["dwarf_care_item"] = i == 3 && length(care) > 3 ? WEAKREF(care[4]) : null
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_care, thing)
			return TRUE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/give_care, patient)
	return TRUE

/datum/ai_behavior/dwarf_need/fetch_care/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/thing)
	return dwarf_ai_item_accessible(H, controller, thing)

/datum/ai_behavior/dwarf_need/fetch_care/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/thing)
	var/datum/weakref/kept_ref = controller.blackboard["dwarf_care_item"]
	var/obj/item/kept = kept_ref?.resolve()
	if(kept && !dwarf_ai_free_hand(H, kept, controller))
		return FALSE
	return dwarf_ai_take_item(H, thing, controller)

/datum/ai_behavior/dwarf_need/give_care/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/patient)
	return !QDELETED(patient) && patient.stat != DEAD && same_storey(H, patient)

/datum/ai_behavior/dwarf_need/give_care/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/patient)
	var/list/care = dwarf_ai_next_care(H, controller, patient)
	if(!care)
		return FALSE
	var/obj/item/thing = care[3]
	if(!(thing in H.GetAllContents()))
		return TRUE // The planner fetches it.
	if(!dwarf_ai_wield(H, thing))
		return FALSE
	controller.blackboard["dwarf_busy_until"] = world.time + 40 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_give_care), H, controller, patient, care)
	return TRUE

/// Treats patient the way a player's click would. Lets the planner go on after.
/proc/dwarf_ai_give_care(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/patient, list/care)
	var/obj/item/thing = care[3]
	var/zone = care[2]
	var/obj/item/bodypart/BP = patient.get_bodypart(zone)
	H.a_intent = INTENT_HELP
	H.face_atom(patient)
	H.zone_selected = zone
	switch(care[1])
		if(CARE_WASH)
			var/obj/item/soap/tallow/soap = thing
			soap.wash_wound(H, patient, BP)
		if(CARE_BIND)
			thing.attack(patient, H)
		if(CARE_SPLINT)
			var/obj/item/stack/splint/splints = thing
			splints.splint(H, patient, BP)
		if(CARE_MEND)
			var/obj/item/stack/sheet/planks/planks = thing
			planks.mend_wooden_limb(H, patient, BP)
		else
			if(operate(H, patient, thing, care[1], zone) && patient.care_until && !dwarf_ai_needs_cutting(patient) && !length(patient.lost_limbs()))
				patient.care_until = min(patient.care_until, world.time + CARE_AFTER)
	if(!QDELETED(patient) && IS_WEAKREF_OF(H, patient.carer))
		patient.carer_until = 0
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

#undef CARE_WAIT
#undef CARE_RETRY
#undef CARE_AFTER
#undef CARE_BEST_WAIT
#undef CARE_SIGHT
#undef CARE_LEAST_CHANCE
#undef CARE_WASH
#undef CARE_BIND
#undef CARE_SPLINT
#undef CARE_MEND

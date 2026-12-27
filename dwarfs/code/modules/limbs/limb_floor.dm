/*
 * Moving limbs, part six: resting on the ground.
 *
 * People can sit, lounge or lie on bare ground in any of the ways of limb_floor_ways(), by "Sit on the Ground", by an
 * emote or from code: person.rest_on_ground("legs out"), and person.rise_from_ground() to get up. They can shift from
 * one way to another without standing up. The engine takes them for standing all the while: this is not "Lie down",
 * and it changes nothing but how they look.
 *
 * They can eat, drink, talk, make music and do handwork there. A step, a blow given or taken, a fall, a chair and any
 * other work make them get up. The poses are the shared core's: core/core/modules/limbs/limb_moves_floor.dm.
 */

/// How often somebody on the ground is looked after, for whoever comes near and sees them.
#define GROUND_REST_LOOK (0.5 SECONDS)

/// The way this person rests on the ground, one of limb_floor_ways(), or null.
/mob/living/carbon/human/var/tmp/ground_rest = null
/// The number of the ground_rest_watch() that goes on; an older one ends.
/mob/living/carbon/human/var/tmp/ground_rest_number = 0

/// Sits or lies down on the ground in the way of this name, or shifts to it from another. Returns TRUE when they do.
/mob/living/carbon/human/proc/rest_on_ground(way = "cross-legged")
	if(!limb_floor_ways()[way] || !can_rest_on_ground())
		return FALSE
	if(ground_rest == way)
		return TRUE
	limb_stepped_at = world.time
	var/fresh = !ground_rest
	ground_rest = way
	if(fresh)
		RegisterSignal(src, list(COMSIG_MOVABLE_MOVED, COMSIG_LIVING_SET_BODY_POSITION, COMSIG_MOB_STATCHANGE), PROC_REF(ground_rest_broken))
		RegisterSignal(src, COMSIG_MOB_APPLY_DAMAGE, PROC_REF(ground_rest_hurt))
		ground_rest_watch()
	else if(limb_rig?.low)
		limb_rig.settle_down(way)
	return TRUE

/// Gets up from the ground. With at_once they jump up to do something else.
/mob/living/carbon/human/proc/rise_from_ground(at_once = FALSE)
	if(!ground_rest)
		return FALSE
	limb_stepped_at = world.time
	ground_rest = null
	UnregisterSignal(src, list(COMSIG_MOVABLE_MOVED, COMSIG_LIVING_SET_BODY_POSITION, COMSIG_MOB_STATCHANGE, COMSIG_MOB_APPLY_DAMAGE))
	var/obj/effect/limb_rig/R = limb_rig
	if(!R)
		return TRUE
	if(!at_once && R.mode == LIMBS_SITTING && R.low)
		R.get_up()
		return TRUE
	R.leave_floor()
	if(R.mode == LIMBS_SITTING || R.mode == LIMBS_ROUTINE)
		R.rest(2)
	else if(R.mode == LIMBS_WORKING) // goes on with the work on straight legs
		R.strike_all(list(), 2, "out", "lower")
	return TRUE

/// TRUE while this person can stay on the ground or go down on it.
/mob/living/carbon/human/proc/can_rest_on_ground()
	if(stat != CONSCIOUS || buckled || throwing || body_position == LYING_DOWN || !isturf(loc) || incapacitated(ignore_restraints = TRUE))
		return FALSE
	return limb_gait(0) != "wade"

/mob/living/carbon/human/proc/ground_rest_broken(datum/source)
	SIGNAL_HANDLER
	rise_from_ground(TRUE)

/mob/living/carbon/human/proc/ground_rest_hurt(datum/source, damage, damagetype)
	SIGNAL_HANDLER
	if(damage > 0 && (damagetype == BRUTE || damagetype == BURN))
		rise_from_ground(TRUE)

/// Keeps somebody on the ground on limbs of their own while a player is near enough to see them.
/mob/living/carbon/human/proc/ground_rest_watch()
	set waitfor = FALSE
	var/number = ++ground_rest_number
	var/first = TRUE
	while(ground_rest && number == ground_rest_number && !QDELETED(src))
		if(!can_rest_on_ground())
			rise_from_ground(TRUE)
			return
		if(!limbs_seen())
			if(limb_rig?.mode == LIMBS_SITTING)
				qdel(limb_rig)
		else if(limbs_can() && (!limb_rig || limb_rig.mode == LIMBS_IDLE || limb_rig.mode == LIMBS_GAIT))
			var/obj/effect/limb_rig/R = limbs()
			R?.settle_down(ground_rest, first ? null : 0)
		first = FALSE
		sleep(GROUND_REST_LOOK)

/// Work that people do where they sit. For anything else they get up.
/mob/living/carbon/human/proc/works_on_ground(kind)
	var/static/list/kinds = list("eat", "drink", "feed", "pour", "read", "write", "sew", "treat", "tinker", "search", "stir", "grind",
		"gather", "chisel", "kindle", "pray", "scrub", "spin thread")
	return kind in kinds

// ---- For players ----

/// Asks how to rest on the ground.
/mob/living/carbon/human/verb/sit_on_ground()
	set name = "Sit on the Ground"
	set desc = "Sit, lounge or lie down where you are, shift to another way of it, or get up again."
	set category = "IC"

	var/list/choices = ground_rest_choices()
	if(!length(choices))
		return
	var/list/lines = list()
	for(var/choice in choices)
		var/does = limb_floor_ways()[lowertext(choice)]
		lines += list(pick_line(choice, choice, does ? "[capitalize(does)]." : null, icon = does ? "chair" : "walking"))
	ground_rest_chosen(pick_one(src, "Sit on the Ground", "How do you want to rest?", lines))

/// The names a player picks from, or null with a word to them when they can't.
/mob/living/carbon/human/proc/ground_rest_choices()
	if(!can_rest_on_ground())
		to_chat(src, span_warning("You can't sit down on the ground right now."))
		return null
	. = list()
	if(ground_rest)
		. += "Get up"
	for(var/way in limb_floor_ways())
		if(way != ground_rest)
			. += capitalize(way)

/// Does what a player picked from ground_rest_choices().
/mob/living/carbon/human/proc/ground_rest_chosen(choice)
	if(!choice)
		return FALSE
	if(choice == "Get up")
		if(!rise_from_ground())
			return FALSE
		visible_message(span_notice("[src] gets up."), span_notice("You get up."))
		return TRUE
	for(var/datum/emote/living/carbon/human/ground/E as anything in subtypesof(/datum/emote/living/carbon/human/ground))
		if(initial(E.way) == lowertext(choice))
			return emote(initial(E.key), intentional = TRUE)
	return FALSE

/datum/emote/living/carbon/human/ground
	/// One of limb_floor_ways(), or null to get up.
	var/way = null

/datum/emote/living/carbon/human/ground/New()
	..()
	if(way)
		message = "[limb_floor_ways()[way]]."

/datum/emote/living/carbon/human/ground/can_run_emote(mob/user, status_check = TRUE, intentional)
	. = ..()
	var/mob/living/carbon/human/H = user
	if(. && status_check && (!istype(H) || !H.can_rest_on_ground()))
		return FALSE

/datum/emote/living/carbon/human/ground/run_emote(mob/user, params, type_override, intentional = FALSE)
	. = ..()
	var/mob/living/carbon/human/H = user
	if(. && istype(H))
		H.rest_on_ground(way)

/datum/emote/living/carbon/human/ground/sit
	key = "sit"
	key_third_person = "sits"
	way = "cross-legged"

/datum/emote/living/carbon/human/ground/sit_back
	key = "sitback"
	key_third_person = "sitsback"
	way = "legs out"

/datum/emote/living/carbon/human/ground/knees_up
	key = "kneesup"
	key_third_person = "drawsupknees"
	way = "knees up"

/datum/emote/living/carbon/human/ground/kneel
	key = "kneel"
	key_third_person = "kneels"
	way = "kneeling"

/datum/emote/living/carbon/human/ground/lounge
	key = "lounge"
	key_third_person = "lounges"
	way = "lounging"

/datum/emote/living/carbon/human/ground/lie_back
	key = "lieback"
	key_third_person = "liesback"
	way = "on the back"

/datum/emote/living/carbon/human/getup
	key = "getup"
	key_third_person = "getsup"
	message = "gets up."

/datum/emote/living/carbon/human/getup/can_run_emote(mob/user, status_check = TRUE, intentional)
	. = ..()
	var/mob/living/carbon/human/H = user
	if(. && status_check && (!istype(H) || !H.ground_rest))
		return FALSE

/datum/emote/living/carbon/human/getup/run_emote(mob/user, params, type_override, intentional = FALSE)
	. = ..()
	var/mob/living/carbon/human/H = user
	if(. && istype(H))
		H.rise_from_ground()

#undef GROUND_REST_LOOK

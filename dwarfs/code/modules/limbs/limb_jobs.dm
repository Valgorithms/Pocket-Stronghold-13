/*
 * Moving limbs, part three: what work looks like.
 *
 * Every timed action waits in do_after(), do_mob() or do_after_mob(), and all three start and stop the work motion
 * here. Which one it is comes from the job itself where it says so (limb_work_as() just before the wait, or
 * limb_work on the thing worked on), else from the tool in hand, else from what is worked on. A new timed action
 * gets a fitting motion with nothing added to it.
 *
 * The motions and their names are the shared core's: core/core/modules/limbs/limb_moves_work.dm, and any single
 * movement of limb_moves_everyday.dm and limb_moves_furniture.dm besides.
 */

/// Waits shorter than this show no work.
#define LIMB_WORK_SHORTEST (0.8 SECONDS)

/// The motion of work on this thing with bare hands or with something that is no tool, or null.
/atom/var/limb_work = null

/// What this tool does, whatever it is used on, or null to go by its tool_behaviour.
/obj/item/var/limb_tool_work = null

/// What the thing looks like in a hand, for the core to turn it by: LIMB_HELD_ flags.
/obj/item/var/limb_shape = 0

/// TRUE for a thing carried head down whose handle stands out far above the hand. Seen from the side the core would take
/// the end of that handle for the head, and work with it turned about.
/obj/item/var/limb_head_low = FALSE

/// Starts the motion of a timed action. Returns the number to end it with, or 0 when none shows.
/mob/proc/limb_work_start(atom/target, delay)
	return 0

/// Ends the motion of a timed action, if it is still the one going on.
/mob/proc/limb_work_stop(number)
	return

/// Names the work the timed action that starts next looks like. other_hand is for work whose main thing, a crossbow being loaded, is in the hand not in use.
/mob/proc/limb_work_as(kind, other_hand = FALSE)
	return

/mob/living/carbon/human
	/// The work named for the timed action that starts next, and when.
	var/tmp/limb_work_named = null
	var/tmp/limb_work_named_at = -1
	var/tmp/limb_work_named_other = FALSE
	/// The number of the work shown by limb_work_for(), or 0.
	var/tmp/limb_work_loose = 0

/mob/living/carbon/human/limb_work_as(kind, other_hand = FALSE)
	limb_work_named = kind
	limb_work_named_other = other_hand
	limb_work_named_at = world.time

/mob/living/carbon/human/limb_work_start(atom/target, delay)
	if(delay < LIMB_WORK_SHORTEST)
		limb_work_quick(target, delay)
		return 0
	if(limb_work_named && limb_work_named_at != world.time)
		limb_work_named = null
		limb_work_named_other = FALSE
	if(body_position == LYING_DOWN || pulledby || !limbs_can() || !limbs_seen())
		limb_work_named = null
		limb_work_named_other = FALSE
		return 0
	var/obj/effect/limb_rig/person/R = limbs()
	if(!istype(R) || !R.ready())
		limb_work_named = null
		limb_work_named_other = FALSE
		return 0
	// People turn to what they do.
	var/turf/there = get_turf(target)
	if(there && there != loc && !buckled)
		setDir(get_cardinal_dir(src, there))
	var/left = limb_left() && !!get_active_held_item()
	if(limb_work_named && limb_work_named_other)
		left = !limb_left()
	var/kind = limb_work_kind(target, get_active_held_item())
	if(!works_on_ground(kind))
		rise_from_ground(TRUE)
	limbs_seat_first(R)
	return R.work(kind, target, left)

/mob/living/carbon/human/limb_work_stop(number)
	var/obj/effect/limb_rig/person/R = limb_rig
	if(number && istype(R))
		R.work_ended(number)

/// One swing for a tool whose work is over at once, as a master miner's is, or as much of a named work as there is time for.
/mob/living/carbon/human/proc/limb_work_quick(atom/target, time)
	if(limb_work_named && limb_work_named_at == world.time)
		var/kind = limb_work_named
		var/other = limb_work_named_other
		limb_work_named = null
		limb_work_named_other = FALSE
		return limb_work_for(kind, time, limb_left() != other)
	if(limb_work_named)
		limb_work_named = null
		limb_work_named_other = FALSE
	var/obj/item/tool = get_active_held_item()
	switch(tool?.limb_work_with())
		if("mine", "chop")
			rise_from_ground(TRUE)
			return limb_act_at(target, get_inactive_held_item() && !HAS_TRAIT(tool, TRAIT_WIELDED) ? "chop" : "chop both")
		if("hammer")
			rise_from_ground(TRUE)
			return limb_act_at(target, "chop")
	if(!target?.limb_work)
		return FALSE
	if(!works_on_ground(target.limb_work))
		rise_from_ground(TRUE)
	return limb_act_at(target, target.limb_work)

/// Shows work that nothing waits for, a prayer say, for so long or until the next step.
/mob/living/carbon/human/proc/limb_work_for(kind, time, left = FALSE)
	if(body_position == LYING_DOWN || !limbs_can() || !limbs_seen())
		return FALSE
	if(!works_on_ground(kind))
		rise_from_ground(TRUE)
	var/obj/effect/limb_rig/person/R = limbs()
	limbs_seat_first(R)
	var/number = istype(R) && R.work(kind, null, left)
	if(!number) // the work going on now keeps its number, so the next step still ends it
		return FALSE
	limb_work_loose = number
	addtimer(CALLBACK(R, TYPE_PROC_REF(/obj/effect/limb_rig/person, work_ended), number), time)
	return TRUE

/// The motion that suits work at target with this tool.
/mob/living/carbon/human/proc/limb_work_kind(atom/target, obj/item/tool)
	if(limb_work_named && limb_work_named_at == world.time)
		. = limb_work_named
		limb_work_named = null
		limb_work_named_other = FALSE
		return
	if(limb_work_named)
		limb_work_named = null
		limb_work_named_other = FALSE
	. = tool?.limb_work_with()
	if(.)
		return
	if(tool?.limb_mouth_work)
		return target == src ? tool.limb_mouth_work : "feed"
	if(target?.limb_work)
		return target.limb_work
	if(isliving(target) && target != src)
		return "treat"
	return isturf(target) ? "gather" : "tinker"

/// The motion of working with this tool, or null when it is none.
/obj/item/proc/limb_work_with()
	if(limb_tool_work)
		return limb_tool_work
	switch(tool_behaviour)
		if(TOOL_PICKAXE)
			return "mine"
		if(TOOL_SHOVEL)
			return "dig"
		if(TOOL_AXE)
			return "chop"
		if(TOOL_HOE)
			return "till"
		if(TOOL_BUILDER_HAMMER, TOOL_SMITHING_HAMMER)
			return "hammer"
		if(TOOL_CHISEL)
			return "chisel"
		if(TOOL_SAW)
			return "saw"
		if(TOOL_KNIFE)
			return "butcher"
		if(TOOL_ROLLINGPIN)
			return "grind"
		if(TOOL_SCALPEL, TOOL_HEMOSTAT, TOOL_RETRACTOR, TOOL_CAUTERY, TOOL_BONESET, TOOL_BLOODFILTER)
			return "treat"
	return null

/// A stroke landed: the thing worked on gives a little under it, besides the bits that fly.
/obj/effect/limb_rig/person/dweller/work_landed(atom/target, paint)
	..()
	if(!owner || !isstructure(target) || QDELETED(target))
		return
	var/push = SIGN(target.x - owner.x)
	// Relative, so that it ends where it stood however many strike it at once.
	animate(target, pixel_w = push, time = 0.5, flags = ANIMATION_RELATIVE|ANIMATION_PARALLEL)
	animate(pixel_w = -push, time = 1.5, flags = ANIMATION_RELATIVE)

#undef LIMB_WORK_SHORTEST

// ---- How things lie in the hand ----

/obj/item/axe/limb_shape = LIMB_HELD_HAFT|LIMB_HELD_EDGE
/obj/item/battleaxe/limb_shape = LIMB_HELD_HAFT|LIMB_HELD_EDGE
/obj/item/halberd/limb_shape = LIMB_HELD_HAFT|LIMB_HELD_EDGE
/obj/item/pickaxe/limb_shape = LIMB_HELD_HAFT
/obj/item/smithing_hammer/limb_shape = LIMB_HELD_HAFT
/obj/item/builder_hammer/limb_shape = LIMB_HELD_HAFT
/obj/item/warhammer/limb_shape = LIMB_HELD_HAFT
/obj/item/hoe/limb_shape = LIMB_HELD_HAFT
/obj/item/gun/crossbow/limb_shape = LIMB_HELD_GUN
/obj/item/gun/bow/limb_shape = LIMB_HELD_BOW

/obj/item/shovel/limb_head_low = TRUE
/obj/item/axe/limb_head_low = TRUE

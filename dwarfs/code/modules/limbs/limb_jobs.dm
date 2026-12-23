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

/// Starts the motion of a timed action. Returns the number to end it with, or 0 when none shows.
/mob/proc/limb_work_start(atom/target, delay)
	return 0

/// Ends the motion of a timed action, if it is still the one going on.
/mob/proc/limb_work_stop(number)
	return

/// Names the work the timed action that starts next looks like.
/mob/proc/limb_work_as(kind)
	return

/mob/living/carbon/human
	/// The work named for the timed action that starts next, and when.
	var/tmp/limb_work_named = null
	var/tmp/limb_work_named_at = -1

/mob/living/carbon/human/limb_work_as(kind)
	limb_work_named = kind
	limb_work_named_at = world.time

/mob/living/carbon/human/limb_work_start(atom/target, delay)
	if(delay < LIMB_WORK_SHORTEST || body_position == LYING_DOWN || pulledby || !limbs_can() || !limbs_seen())
		return 0
	var/obj/effect/limb_rig/person/R = limbs()
	if(!istype(R) || !R.ready())
		return 0
	// People turn to what they do.
	var/turf/there = get_turf(target)
	if(there && there != loc && !buckled)
		setDir(get_cardinal_dir(src, there))
	return R.work(limb_work_kind(target, get_active_held_item()), target, limb_left() && !!get_active_held_item())

/mob/living/carbon/human/limb_work_stop(number)
	var/obj/effect/limb_rig/person/R = limb_rig
	if(number && istype(R))
		R.work_ended(number)

/// The motion that suits work at target with this tool.
/mob/living/carbon/human/proc/limb_work_kind(atom/target, obj/item/tool)
	if(limb_work_named && limb_work_named_at == world.time)
		. = limb_work_named
		limb_work_named = null
		return
	. = tool?.limb_work_with()
	if(.)
		return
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
	if(!isstructure(target) || QDELETED(target))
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

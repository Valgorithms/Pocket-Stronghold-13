// The motion of work: someone digging, felling, chiselling or harvesting leans into it
// again and again until the work is done or broken off.

/// Between one swing and the next.
#define WORK_SWING_TIME (0.8 SECONDS)
/// How far a swing leans towards the work, in pixels.
#define WORK_SWING_REACH 7
/// And how far it tips the body over, in degrees.
#define WORK_SWING_TILT 14

/// Swings at target for as long as this mob's do_after() on it lasts. Call it just before the do_after().
/mob/proc/work_swings(atom/target)
	if(ismob(target) || LAZYACCESS(do_afters, target)) // do_after() refuses a second job on the same thing
		return
	swing_again(target)

/mob/proc/swing_again(atom/target)
	work_swing(target)
	// By reference: a unique timer tells its arguments apart by their text, and two heaps of debris read the same.
	addtimer(CALLBACK(src, PROC_REF(keep_swinging), REF(target)), WORK_SWING_TIME, TIMER_UNIQUE)

/mob/proc/keep_swinging(target_ref)
	var/atom/target = locate(target_ref)
	if(!QDELETED(src) && !QDELETED(target) && LAZYACCESS(do_afters, target))
		swing_again(target)

/// One swing at target. The lean is relative, so it adds up with walking and shivering.
/mob/proc/work_swing(atom/target)
	var/direction = get_dir(src, target)
	var/lean_x = direction & EAST ? WORK_SWING_REACH : direction & WEST ? -WORK_SWING_REACH : 0
	var/lean_y = direction & NORTH ? WORK_SWING_REACH : direction & SOUTH ? -WORK_SWING_REACH : 0
	if(!direction)
		lean_y = -4 // the work lies at one's feet
	var/tilt = direction & WEST ? -WORK_SWING_TILT : WORK_SWING_TILT
	animate(src, pixel_x = lean_x, pixel_y = lean_y, time = 2, easing = BACK_EASING|EASE_IN, flags = ANIMATION_RELATIVE|ANIMATION_PARALLEL)
	animate(pixel_x = -lean_x, pixel_y = -lean_y, time = 4, easing = SINE_EASING, flags = ANIMATION_RELATIVE)
	// A relative turn would not add up to nothing, so tip over and back to the stance held now.
	var/matrix/stance = matrix(transform)
	var/matrix/tipped = matrix(transform)
	tipped.Turn(tilt)
	animate(src, transform = tipped, time = 2, easing = BACK_EASING|EASE_IN, flags = ANIMATION_PARALLEL)
	animate(transform = stance, time = 4, easing = SINE_EASING)

#undef WORK_SWING_TIME
#undef WORK_SWING_REACH
#undef WORK_SWING_TILT

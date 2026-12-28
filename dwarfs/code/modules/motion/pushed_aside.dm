// Nobody jumps when a step begins before the last one is over, as when somebody swaps places with them. BYOND glides a
// picture to its tile from where it is seen, but from one tile away at most, and not at all after two steps in one tick:
// it drops the rest, which is shown here instead.

/// What is left out of a step, in pixels, that nobody sees missing.
#define GLIDE_UNSEEN 3

/mob/living
	/// How far from their tile BYOND began to draw their last step, in pixels, when that was, and the pixels it goes a tick.
	var/tmp/glide_x = 0
	var/tmp/glide_y = 0
	var/tmp/glide_began = 0
	var/tmp/glide_pace = 8

/// Told of each step from old to where they are now. The view of whoever plays them glides along by itself, and a rider
/// stays with what they ride.
/mob/living/proc/glide_on(turf/old)
	if(client || buckled || length(buckled_mobs) || !isturf(old) || !isturf(loc) || old.z != z || get_dist(old, src) > 1)
		glide_x = glide_y = 0
		return
	var/gone = (world.time - glide_began) / world.tick_lag * glide_pace
	var/across = (old.x - x) * world.icon_size + SIGN(glide_x) * max(0, abs(glide_x) - gone)
	var/up = (old.y - y) * world.icon_size + SIGN(glide_y) * max(0, abs(glide_y) - gone)
	// Two whole tiles are two steps in this tick.
	glide_x = abs(across) < world.icon_size * 2 ? clamp(across, -world.icon_size, world.icon_size) : 0
	glide_y = abs(up) < world.icon_size * 2 ? clamp(up, -world.icon_size, world.icon_size) : 0
	glide_began = world.time
	glide_pace = max(glide_size, 1)
	across -= glide_x
	up -= glide_y
	if(max(abs(across), abs(up)) > GLIDE_UNSEEN)
		pixel_w += across
		pixel_z += up
		animate(src, pixel_w = -across, pixel_z = -up, time = world.icon_size / glide_pace * world.tick_lag, flags = ANIMATION_RELATIVE|ANIMATION_PARALLEL)

/// Puts it on the turf T beside it, whatever is in the way, where it slides within time.
/atom/movable/proc/shoved_to(turf/T, time = 0.3 SECONDS)
	set_glide_size(DELAY_TO_GLIDE_SIZE(time))
	return forceMove(T)

#undef GLIDE_UNSEEN

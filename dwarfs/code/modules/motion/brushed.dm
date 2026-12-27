// What grows or hangs low gives way to whoever walks through it, and swings back. Dust flies
// where rock breaks or something heavy is set down.
//
// Art of the dust: tools/sprites/create_motion_effects.py.

/// A picture of a tile's height leaned by share of that height, its foot where it was.
/proc/lean_matrix(share)
	return matrix(1, share, share * world.icon_size / 2, 0, 1, 0)

/// Everything low on this mob's tile and storey that it walks through gives way.
/mob/living/proc/brush_past()
	if(!isturf(loc) || (movement_type & (FLYING|FLOATING)))
		return
	for(var/obj/structure/S in loc) // any storey: asked last, below, as few things give way
		if(!S.density && S.gives_way && same_storey(S, src))
			S.brushed(src)

/obj/structure
	/// TRUE for what bends or shakes when somebody walks through it.
	var/tmp/gives_way = FALSE

/// Somebody walks through this.
/obj/structure/proc/brushed(mob/living/by)
	return

/obj/structure/plant
	gives_way = TRUE

/// Bends the way they go, and swings back.
/obj/structure/plant/brushed(mob/living/by)
	var/way = by.dir & EAST ? 1 : (by.dir & WEST ? -1 : pick(-1, 1))
	animate(src, transform = lean_matrix(0.28 * way), time = 2, easing = SINE_EASING)
	animate(transform = lean_matrix(-0.1 * way), time = 4, easing = SINE_EASING)
	animate(transform = lean_matrix(0.04 * way), time = 3, easing = SINE_EASING)
	animate(transform = matrix(), time = 3, easing = SINE_EASING)

/obj/structure/spider/stickyweb
	gives_way = TRUE

/obj/structure/spider/stickyweb/brushed(mob/living/by)
	quiver(istype(by, /mob/living/simple_animal/hostile/giant_spider) ? 0.04 : 0.1)

/// The threads swing by share of the web's height, less each time.
/obj/structure/spider/stickyweb/proc/quiver(share)
	var/way = pick(-1, 1)
	animate(src, transform = lean_matrix(share * way), time = 1.5, easing = SINE_EASING)
	animate(transform = lean_matrix(share * -0.7 * way), time = 2, easing = SINE_EASING)
	animate(transform = lean_matrix(share * 0.4 * way), time = 2, easing = SINE_EASING)
	animate(transform = matrix(), time = 2, easing = SINE_EASING)

/obj/effect/temp_visual/motion/puff
	name = "dust"
	icon_state = "build_dust"
	duration = 0.95 SECONDS

/// A puff of dust on storey of T. state: build_dust, or dig_dust with chips of stone in it.
/proc/raise_dust(turf/T, storey, state)
	var/obj/effect/temp_visual/motion/puff/puff = storey_new(/obj/effect/temp_visual/motion/puff, T, storey)
	puff?.icon_state = state
	return puff

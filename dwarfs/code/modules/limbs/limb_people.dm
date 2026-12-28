/*
 * Moving limbs, part two: when people walk, work and fight with them.
 *
 * - Every step tells the core how far it went and how long it takes (Move), and the legs keep pace with it.
 * - Every timed action, do_after() and do_mob(), shows the work it is (limb_jobs.dm).
 * - Every blow shows in the arm that strikes it, and every hit in the body that takes it (limb_fights.dm).
 *
 * A person with nobody near enough to see them has no limbs: they cost the server and the players nothing.
 */

/// How near a player's eye has to be for somebody's limbs to move, in tiles.
#define LIMBS_WATCH_RANGE 14
/// How long the answer to that is kept.
#define LIMBS_WATCH_TIME (1 SECONDS)

// How fast somebody goes in each gait at most, in pixels per tenth of a second.
#define LIMBS_WALK_PACE 8.5
#define LIMBS_JOG_PACE 13

/mob/living
	/// Whether a player was near enough to see this mob when last asked, and when that was.
	var/tmp/limbs_watched = FALSE
	var/tmp/limbs_watched_at = -LIMBS_WATCH_TIME

/// TRUE when a player is near enough to see this mob.
/mob/living/proc/limbs_seen()
	if(client)
		return TRUE
	if(world.time < limbs_watched_at + LIMBS_WATCH_TIME)
		return limbs_watched
	limbs_watched_at = world.time
	limbs_watched = FALSE
	var/turf/here = get_turf(src)
	if(here)
		for(var/client/C as anything in GLOB.clients)
			var/turf/there = get_turf(C.eye)
			if(there && there.z == here.z && get_dist(here, there) <= LIMBS_WATCH_RANGE)
				limbs_watched = TRUE
				break
		if(!limbs_watched && ps13_discord_mob_seen(src, LIMBS_WATCH_RANGE))
			limbs_watched = TRUE
	return limbs_watched

/// TRUE while this mob can be drawn with limbs of its own: awake and standing in the open.
/mob/living/proc/limbs_can()
	return stat == CONSCIOUS && isturf(loc) && !HAS_TRAIT(src, TRAIT_KNOCKEDOUT)

/// The rig of a dwarf, a goblin or a human.
/obj/effect/limb_rig/person/dweller

// People are drawn as one picture (KEEP_TOGETHER), which the see-through body would take its limbs along in.
/obj/effect/limb_rig/person/dweller/take_over()
	..()
	if(!owner)
		return
	owner.appearance_flags &= ~KEEP_TOGETHER
	owner.limbs_to_picture()
	storey_hung_changed(owner)

/obj/effect/limb_rig/person/dweller/fresh_piece(part)
	. = ..()
	if(owner)
		storey_hung_changed(owner)

/obj/effect/limb_rig/person/dweller/give_back()
	var/mob/M = owner
	if(M)
		M.appearance_flags |= initial(M.appearance_flags) & KEEP_TOGETHER
	..()
	if(M)
		M.limbs_restore_body()
		M.creature_depth_retarget()

/obj/effect/limb_rig/person/dweller/watched()
	var/mob/living/L = owner
	return L?.limbs_seen()

/obj/effect/limb_rig/person/dweller/can_show()
	var/mob/living/L = owner
	return L?.limbs_can()

// limb_habits.dm
/obj/effect/limb_rig/person/dweller/breathes()
	var/mob/living/carbon/human/H = owner
	return istype(H) && H.limb_stands_about()

/obj/effect/limb_rig/person/dweller/held_shape(s)
	var/mob/living/carbon/human/H = owner
	var/obj/item/I = istype(H) ? H.limb_held(s) : null
	return I ? I.limb_shape : 0

/obj/effect/limb_rig/person/dweller/held_pointed(s, list/hold, list/at, turn, amount, angle, sign, slide)
	var/mob/living/carbon/human/H = owner
	var/obj/item/tool = istype(H) ? H.limb_held(s) : null
	if((facing & (EAST|WEST)) && tool?.limb_head_low)
		angle += 180
	return ..()

/// What is in this person's right ("r") or left ("l") hand.
/mob/living/carbon/human/proc/limb_held(s)
	return get_item_for_held_index(s == "r" ? RIGHT_HANDS : LEFT_HANDS)

/// TRUE when the hand in use is the left one.
/mob/living/carbon/human/proc/limb_left()
	return !!(active_hand_index % 2)

// ---- Walking ----

/mob/living/carbon/human/Move(atom/newloc, direct, glide_size_override)
	var/turf/from = loc
	// A step at a slant is two steps to the engine; the outer call tells of the whole of it.
	var/inner = moving_diagonally
	. = ..()
	if(inner || loc == from || !isturf(from) || !isturf(loc))
		return
	limbs_step(loc.x - from.x, loc.y - from.y)

/// Swings the legs for a step of so many tiles, as fast as the step is drawn.
/mob/living/carbon/human/proc/limbs_step(tiles_x, tiles_y)
	limb_stepped_at = world.time
	// Whoever walks off stops praying, dancing or playing at once.
	if(limb_rig && (limb_rig.mode == LIMBS_ROUTINE || (limb_rig.mode == LIMBS_WORKING && limb_rig.run == limb_work_loose)))
		limb_rig.rest(1)
	limb_work_loose = 0
	if(throwing || buckled || pulledby || !limbs_can() || !limbs_seen())
		if(limb_rig && limb_rig.mode == LIMBS_GAIT)
			qdel(limb_rig)
		return
	var/time = max(world.tick_lag, 32 / max(glide_size, 1) * world.tick_lag)
	var/pace = 32 * max(abs(tiles_x), abs(tiles_y)) / time
	limbs_moved(limb_gait(pace), tiles_x * 32, tiles_y * 32, time)

/// The name of the way this person moves now, at a pace in pixels per tenth of a second.
/mob/living/carbon/human/proc/limb_gait(pace)
	if(body_position == LYING_DOWN)
		return "crawl"
	if(in_deep_water())
		return "swim"
	if(sneak && !pulling)
		return "sneak"
	if(length(GLOB.loose_liquids) && liquid_slowdown(loc, storey) >= 0.6)
		return "wade"
	if(!storey)
		var/turf/open/water/water = loc
		if(istype(water) && !water.frozen && !storey_floor_thing(water, 0))
			return "wade"
	else if(STOREY_IS_ROCK(storey) && isturf(loc))
		var/obj/structure/storey/dug/dug = storey_piece_at(loc, storey, /obj/structure/storey/dug)
		if(dug?.fluid == "water")
			return "wade"
	if(siege_crew?.pushes(src))
		return "roll engine"
	if(pulling && isturf(pulling.loc))
		var/hand = limb_held("r") && !limb_held("l") ? " l" : ""
		return (isliving(pulling) || pulling.density ? "haul" : "tow") + hand
	var/bad = limb_limps()
	if(bad)
		return bad == "l" ? "limp l" : "limp"
	if(pace <= LIMBS_WALK_PACE)
		return "walk"
	return pace <= LIMBS_JOG_PACE ? "jog" : "sprint"

/// "r" or "l" for a leg too badly hurt to walk on evenly, or null.
/mob/living/carbon/human/proc/limb_limps()
	for(var/zone in list(BODY_ZONE_R_LEG, BODY_ZONE_L_LEG))
		var/obj/item/bodypart/leg = get_bodypart(zone)
		if(!leg || leg.bodypart_disabled || leg.get_damage() >= leg.max_damage * 0.6)
			return zone == BODY_ZONE_R_LEG ? "r" : "l"
	return null

#undef LIMBS_WATCH_RANGE
#undef LIMBS_WATCH_TIME
#undef LIMBS_WALK_PACE
#undef LIMBS_JOG_PACE

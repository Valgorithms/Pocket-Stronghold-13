// Riding a horse (mobs/horse.dm), in both modes.
//
// - Mount a tame, grown horse by Alt-clicking it, by dragging yourself onto it or with its "Ride" verb, and get down the
//   same way or by resisting. It goes where its rider goes: at a gallop when the rider runs, at a walk when they walk.
//   A horse takes stairs like any other animal, and never a ladder.
// - The Riding skill grows with every tile. It keeps the rider in the saddle, and from RIDE_FAST_LEVEL a saddled horse
//   gallops faster.
// - A rider can be thrown: when the horse is hurt, when they are hurt themselves, and, while they are new to it, by the
//   gallop alone. A saddle helps. Whoever is knocked out or knocked over falls off, and so does the rider of a horse
//   that dies.
// - From the saddle a weapon strikes harder, and harder still at the end of a gallop of RIDE_CHARGE_TILES in one line,
//   a spear most of all.
//   A horse ridden at somebody by a rider who means harm runs them down.
// - The rider sits on moving limbs (limbs/limb_uses.dm) in limb_ride_pose().
//
// Whoever the game plays rides by the same rules: companions in Adventure Mode take a spare horse of the party when
// its leader rides (adventure/adventure_animals.dm).

/// Tenths of a second for a step of a horse: at a walk, at a gallop, and at the gallop of a good rider with a saddle.
#define RIDE_WALK_WAIT 3
#define RIDE_GALLOP_WAIT 1.5
#define RIDE_FAST_WAIT 1
#define RIDE_FAST_LEVEL 6
/// A step at a slant takes so many times as long.
#define RIDE_SLANT 1.5
#define RIDE_MOUNT_TIME (1.5 SECONDS)
/// Damage below this throws nobody.
#define RIDE_JOLT_LEAST 5
/// How sure of their seat a rider is, in percent: at the least, for every level, and with a saddle.
#define RIDE_SEAT 30
#define RIDE_SEAT_LEVEL 6
#define RIDE_SEAT_SADDLE 20
/// Riders below this level may lose their seat at a gallop, with this chance in percent for every tile of the greenest.
#define RIDE_GREEN_LEVEL 4
#define RIDE_GREEN_CHANCE 0.5
#define RIDE_CHARGE_TILES 3
/// A charge is over this long after the last step of it.
#define RIDE_CHARGE_TIME (0.6 SECONDS)
#define RIDE_EXPERIENCE 0.5

/mob/living/simple_animal/livestock/horse/proc/rider()
	RETURN_TYPE(/mob/living)
	return length(buckled_mobs) ? buckled_mobs[1] : null

/// The horse this person rides, or null.
/mob/living/proc/ridden_horse()
	RETURN_TYPE(/mob/living/simple_animal/livestock/horse)
	return istype(buckled, /mob/living/simple_animal/livestock/horse) ? buckled : null

// ---- up and down ----

/// Why user can't get on it now, or null.
/mob/living/simple_animal/livestock/horse/proc/mount_refusal(mob/living/user)
	if(stat != CONSCIOUS)
		return "[src] is in no state to be ridden."
	if(young)
		return "[src] is too young to be ridden."
	if(GLOB.adventure && !party_animal)
		return "[src] belongs to somebody here."
	if(!tame)
		return "[src] won't let you on its back."
	if(packs)
		return "[src] carries pack bags. Take them off before you ride it."
	if(has_buckled_mobs())
		return "Somebody is riding [src]."
	if(!ishuman(user) || user.incapacitated() || user.buckled || user.body_position == LYING_DOWN || !isturf(user.loc))
		return "You can't get on [src] now."
	if(!within_reach(user, src, 1))
		return "You are too far from [src]."
	return null

/// user gets on its back. at_once: without taking the time for it. Returns TRUE when they sit on it.
/mob/living/simple_animal/livestock/horse/proc/mount(mob/living/user, at_once = FALSE)
	var/refusal = mount_refusal(user)
	if(refusal)
		to_chat(user, span_warning(refusal))
		return FALSE
	if(!at_once)
		stop_walking()
		stop_automated_movement = TRUE
		user.face_atom(src)
		user.limb_work_as("climb")
		var/done = do_after(user, RIDE_MOUNT_TIME, src)
		if(QDELETED(src))
			return FALSE
		stop_automated_movement = initial(stop_automated_movement)
		if(!done || QDELETED(user) || mount_refusal(user))
			return FALSE
	walk_way = null
	stop_walking()
	user.stop_pulling()
	pulledby?.stop_pulling()
	if(user.loc != loc && !user.Move(loc)) // another horse and its rider may stand on the same tile and be in the way
		user.forceMove(loc)
	buckle_mob(user, check_loc = FALSE)
	if(user.buckled != src)
		return FALSE
	user.visible_message(span_notice("[user] gets on [src]."), span_notice("You get on [src]."))
	return TRUE

/// user gets down beside it.
/mob/living/simple_animal/livestock/horse/proc/dismount(mob/living/user)
	if(!user || user.buckled != src || !unbuckle_mob(user))
		return FALSE
	step_off(user, 3)
	user.visible_message(span_notice("[user] gets off [src]."), span_notice("You get off [src]."))
	return TRUE

/// Moves somebody who was on its back to a free tile beside it, at a step of wait. Returns TRUE when there was one.
/mob/living/simple_animal/livestock/horse/proc/step_off(mob/living/user, wait)
	var/on_storey = storey_of(user)
	for(var/way in list(turn(dir, 90), turn(dir, -90), turn(dir, 180), dir))
		var/turf/T = get_step(src, way)
		if(!T || !storey_walkable(T, on_storey) || T.is_blocked_turf(TRUE, storey = on_storey) || !on_storey && (istype(T, /turf/open/water) || istype(T, /turf/open/openspace)))
			continue
		if(user.Move(T, way, DELAY_TO_GLIDE_SIZE(wait)))
			return TRUE
	return FALSE

/mob/living/simple_animal/livestock/horse/user_buckle_mob(mob/living/M, mob/user, check_loc = TRUE)
	return M == user && mount(user)

/mob/living/simple_animal/livestock/horse/user_unbuckle_mob(mob/living/buckled_mob, mob/user)
	if(buckled_mob == user)
		return dismount(user) ? user : null
	if(!buckled_mob.incapacitated()) // nobody is lifted off against their will
		return null
	return ..()

/mob/living/simple_animal/livestock/horse/AltClick(mob/living/user)
	if(!istype(user) || !user.can_interact_with(src))
		return FALSE
	if(user.buckled == src)
		return dismount(user)
	if(young || packs)
		return ..()
	mount(user)
	return TRUE

/mob/living/simple_animal/livestock/horse/verb/ride()
	set name = "Ride"
	set category = null
	set src in oview(1)
	var/mob/living/user = usr
	if(!istype(user))
		return
	if(user.buckled == src)
		dismount(user)
	else
		mount(user)

// A door in the way is the rider's to open.
/mob/living/simple_animal/livestock/horse/proc/knock_at(atom/A)
	var/mob/living/rider = rider()
	if(rider && istype(A, /obj/structure/mineral_door))
		A.Bumped(rider)
		return TRUE
	return FALSE

/mob/living/simple_animal/livestock/horse/post_buckle_mob(mob/living/M)
	var/datum/component/riding/creature/horse/seat = GetComponent(/datum/component/riding/creature/horse)
	seat?.vehicle_mob_buckle(src, M)
	charge = 0
	update_appearance(UPDATE_OVERLAYS)
	M.limbs_sit()

/mob/living/simple_animal/livestock/horse/post_unbuckle_mob(mob/living/M)
	ride_wait = 0
	charge = 0
	show_pace(INFINITY)
	update_appearance(UPDATE_OVERLAYS)
	M.limbs_stand()

// ---- going ----

/// How long a step takes it with this rider, in tenths of a second.
/mob/living/simple_animal/livestock/horse/proc/wait_with(mob/living/rider)
	if(rider.m_intent == MOVE_INTENT_WALK)
		return RIDE_WALK_WAIT
	. = saddle && rider.get_skill_level(/datum/skill/riding) >= RIDE_FAST_LEVEL ? RIDE_FAST_WAIT : RIDE_GALLOP_WAIT
	if(health < maxHealth / 2)
		. += 0.5

/mob/living/simple_animal/livestock/horse/creature_step_time()
	return ride_wait && has_buckled_mobs() ? ride_wait : ..()

/// Carries rider, whom the game plays, on to T next to it. Returns how long that takes, in tenths of a second.
/mob/living/simple_animal/livestock/horse/proc/carry_to(turf/T, mob/living/rider)
	. = wait_with(rider)
	var/way = get_dir(src, T)
	if(way & (way - 1))
		. *= RIDE_SLANT
	var/turf/from = loc
	ride_wait = SSai_movement.step_time(.)
	Move(T, way, DELAY_TO_GLIDE_SIZE(ride_wait))
	ridden_from(from, rider)

/// Its rider had it take a step from from. It may be the one that throws them.
/mob/living/simple_animal/livestock/horse/proc/ridden_from(turf/from, mob/living/rider)
	if(!isturf(from) || loc == from)
		return
	var/way = get_dir(from, loc)
	var/galloped = rider.m_intent != MOVE_INTENT_WALK
	var/straight = way == charge_way && world.time <= charged_at + RIDE_CHARGE_TIME
	charge = galloped ? (straight ? charge : 0) + 1 : 0
	charge_way = way
	charged_at = world.time
	rider.adjust_experience(/datum/skill/riding, RIDE_EXPERIENCE)
	var/level = rider.get_skill_level(/datum/skill/riding)
	if(galloped && level < RIDE_GREEN_LEVEL && prob(RIDE_GREEN_CHANCE * (RIDE_GREEN_LEVEL - level) / (RIDE_GREEN_LEVEL - 1) * (saddle ? 0.4 : 1)))
		throw_rider(rider)

/// TRUE when rider keeps their seat after a jolt.
/mob/living/simple_animal/livestock/horse/proc/keeps_seat(mob/living/rider, jolt)
	return prob(RIDE_SEAT + rider.get_skill_level(/datum/skill/riding) * RIDE_SEAT_LEVEL + (saddle ? RIDE_SEAT_SADDLE : 0) - jolt)

/// rider goes over its side and lands on the ground.
/mob/living/simple_animal/livestock/horse/proc/throw_rider(mob/living/rider)
	if(!rider || rider.buckled != src || !unbuckle_mob(rider, TRUE))
		return FALSE
	rider.visible_message(span_warning("[rider] is thrown off [src]!"), span_userdanger("You are thrown off [src]!"))
	step_off(rider, 2)
	rider.Knockdown(2 SECONDS)
	rider.adjustBruteLoss(rand(3, 8))
	playsound(rider, 'sound/weapons/thudswoosh.ogg', 40, TRUE)
	return TRUE

/mob/living/simple_animal/livestock/horse/adjustHealth(amount, updating_health = TRUE, forced = FALSE)
	. = ..()
	var/mob/living/rider = rider()
	if(rider && stat == CONSCIOUS && amount >= RIDE_JOLT_LEAST && !keeps_seat(rider, amount * 1.5))
		throw_rider(rider)

/datum/component/riding/creature/horse

/datum/component/riding/creature/horse/Initialize(mob/living/riding_mob, force, ride_check_flags, potion_boost)
	. = ..()
	if(. == COMPONENT_INCOMPATIBLE)
		return
	RegisterSignal(riding_mob, COMSIG_MOB_APPLY_DAMAGE, PROC_REF(rider_hurt))
	RegisterSignal(riding_mob, list(SIGNAL_ADDTRAIT(TRAIT_FLOORED), SIGNAL_ADDTRAIT(TRAIT_KNOCKEDOUT)), PROC_REF(rider_down))

/datum/component/riding/creature/horse/vehicle_mob_unbuckle(mob/living/living_parent, mob/living/former_rider, force = FALSE)
	UnregisterSignal(former_rider, list(COMSIG_MOB_APPLY_DAMAGE, SIGNAL_ADDTRAIT(TRAIT_FLOORED), SIGNAL_ADDTRAIT(TRAIT_KNOCKEDOUT)))
	return ..()

/datum/component/riding/creature/horse/handle_specials()
	. = ..()
	// Where the rider sits, and nowhere over the horse's own layer: what of it stands before them is a picture of its own.
	set_riding_offsets(RIDING_OFFSET_ALL, list(TEXT_NORTH = list(-1, 19), TEXT_SOUTH = list(-1, 19), TEXT_EAST = list(-5, 21), TEXT_WEST = list(5, 21)))
	for(var/way in GLOB.cardinals)
		set_vehicle_dir_offsets(way, -16, 0)
		set_vehicle_dir_layer(way, RIDDEN_LAYER)

/datum/component/riding/creature/horse/vehicle_turned(datum/source, _old_dir, new_dir)
	handle_vehicle_offsets(new_dir)
	handle_vehicle_layer(new_dir)

// Seen by the side it shows, whichever way it was moved.
/datum/component/riding/creature/horse/vehicle_moved(datum/source, oldloc, dir, forced)
	var/atom/movable/horse = parent
	return ..(source, oldloc, horse.dir, forced)

/// Somebody hit the rider.
/datum/component/riding/creature/horse/proc/rider_hurt(mob/living/rider, damage)
	SIGNAL_HANDLER
	var/mob/living/simple_animal/livestock/horse/horse = parent
	if(damage >= RIDE_JOLT_LEAST && !horse.keeps_seat(rider, damage))
		INVOKE_ASYNC(horse, TYPE_PROC_REF(/mob/living/simple_animal/livestock/horse, throw_rider), rider)

/// The rider was knocked over or knocked out.
/datum/component/riding/creature/horse/proc/rider_down(mob/living/rider)
	SIGNAL_HANDLER
	INVOKE_ASYNC(parent, TYPE_PROC_REF(/mob/living/simple_animal/livestock/horse, throw_rider), rider)

/datum/component/riding/creature/horse/ride_check(mob/living/rider, consequences = TRUE)
	if(rider.body_position != LYING_DOWN && !rider.incapacitated(TRUE, TRUE))
		return TRUE
	if(consequences)
		var/mob/living/simple_animal/livestock/horse/horse = parent
		horse.throw_rider(rider)
	return FALSE

/datum/component/riding/creature/horse/driver_move(atom/movable/movable_parent, mob/living/user, direction)
	// Not COOLDOWN_FINISHED(), which is a tick late: the glide would stop between any two steps.
	if(world.time < vehicle_move_cooldown || !ride_check(user))
		return COMPONENT_DRIVER_BLOCK_MOVE
	var/mob/living/simple_animal/livestock/horse/horse = parent
	if(horse.stat != CONSCIOUS || !(horse.mobility_flags & MOBILITY_MOVE))
		return COMPONENT_DRIVER_BLOCK_MOVE
	var/turf/from = horse.loc
	vehicle_move_delay = horse.wait_with(user)
	if(direction & (direction - 1))
		vehicle_move_delay = CEILING(vehicle_move_delay * RIDE_SLANT, world.tick_lag)
	horse.ride_wait = vehicle_move_delay
	COOLDOWN_START(src, vehicle_move_cooldown, vehicle_move_delay)
	horse.set_glide_size(DELAY_TO_GLIDE_SIZE(vehicle_move_delay))
	step(horse, direction)
	horse.ridden_from(from, user)

// ---- fighting from the saddle ----

/// How many times harder this person's blow with I falls than on foot.
/mob/living/proc/mounted_force(obj/item/I)
	var/mob/living/simple_animal/livestock/horse/horse = ridden_horse()
	if(!horse)
		return 1
	. = 1.1 + 0.02 * get_skill_level(/datum/skill/riding)
	if(horse.charge >= RIDE_CHARGE_TILES && world.time <= horse.charged_at + RIDE_CHARGE_TIME)
		horse.charge = 0
		. += I?.melee_skill == /datum/skill/melee/spear ? 0.8 : 0.4
	adjust_experience(/datum/skill/riding, RIDE_EXPERIENCE * 4)

// Ridden at somebody by a rider who means harm, it runs them down.
/mob/living/simple_animal/livestock/horse/Bump(atom/A)
	if(knock_at(A))
		return
	var/mob/living/rider = rider()
	var/mob/living/victim = A
	if(rider?.client && rider.a_intent == INTENT_HARM && ride_wait && ride_wait < RIDE_WALK_WAIT && istype(victim) && victim.stat != DEAD && victim.body_position != LYING_DOWN && same_storey(src, victim))
		run_down(victim, rider)
		return
	return ..()

/mob/living/simple_animal/livestock/horse/proc/run_down(mob/living/victim, mob/living/rider)
	victim.visible_message(span_danger("[rider] rides [victim] down!"), span_userdanger("[rider] rides you down!"))
	log_combat(rider, victim, "rode down")
	playsound(victim, 'sound/weapons/punch1.ogg', 40, TRUE)
	victim.apply_damage(rand(6, 10) + min(charge, 6), BRUTE)
	if(victim.mob_size < MOB_SIZE_LARGE)
		victim.Knockdown(2 SECONDS)
	charge = 0
	ride_wait = 0
	rider.adjust_experience(/datum/skill/riding, RIDE_EXPERIENCE * 4)

// ---- the seat ----

/mob/living/simple_animal/livestock/horse/limb_seat_pose()
	return GLOBAL_PROC_REF(limb_ride_pose)

/// How a rider sits, seen from facing: the thighs over the horse's back, the shins at its sides and the hands on the reins.
/proc/limb_ride_pose(facing)
	var/list/side = limb_pose(ra = 42, re = 34, la = 42, le = 34, rl = 34, rk = -46, ll = 34, lk = -46, lean = facing == EAST ? 2 : -2) + list("steady" = 2)
	if(facing & (EAST | WEST))
		return side
	var/list/front = limb_pose(ra = 28, re = -70, la = 28, le = -70, rl = 26, rk = -18, ll = 26, lk = -18) + list("steady" = 2, "r_short" = 1, "l_short" = 1)
	// Both hands hold the reins, over the horse's neck.
	return limb_arms_rounded(limb_hands_apart(front, side, 2.5, 2.5, facing == NORTH), side, TRUE, FALSE)

#undef RIDE_WALK_WAIT
#undef RIDE_GALLOP_WAIT
#undef RIDE_FAST_WAIT
#undef RIDE_FAST_LEVEL
#undef RIDE_SLANT
#undef RIDE_MOUNT_TIME
#undef RIDE_JOLT_LEAST
#undef RIDE_SEAT
#undef RIDE_SEAT_LEVEL
#undef RIDE_SEAT_SADDLE
#undef RIDE_GREEN_LEVEL
#undef RIDE_GREEN_CHANCE
#undef RIDE_CHARGE_TILES
#undef RIDE_CHARGE_TIME
#undef RIDE_EXPERIENCE

/*
 * Moving limbs, part five: things done in one movement.
 *
 * What touching something with a bare hand looks like is on the thing (touch_act), and so is putting something to
 * it (use_act). UnarmedAttack(), melee_attack_chain() and the AI dwarves, who call attack_hand() and attackby()
 * themselves, come through limb_touch() and limb_use(). A timed action the touch starts takes the arms over at once.
 *
 * The names are the shared core's: core/core/modules/limbs/limb_moves_everyday.dm, limb_moves_furniture.dm and
 * limb_moves_music.dm.
 */

/// How long a beat of a dance is, and how long somebody dances of their own accord.
#define LIMB_DANCE_BEAT 4
#define LIMB_DANCE_TIME (10 SECONDS)
/// How long somebody goes on with a dance they chose, unless they walk off or stop.
#define LIMB_CHOSEN_DANCE_TIME (2 MINUTES)
/// How long a note on an instrument is.
#define LIMB_NOTE 2.5

/// The movement of touching this with a bare hand, or null.
/atom/var/touch_act = null
/// The movement of using something on this, or null.
/atom/var/use_act = null

/// Touches A with the hand in use.
/mob/proc/limb_touch(atom/A)
	return FALSE

/// Uses I, held in either hand, on A.
/mob/proc/limb_use(atom/A, obj/item/I)
	return FALSE

/mob/living/carbon/human/limb_touch(atom/A)
	// Something in a bag is taken out of it.
	if(isitem(A) && isitem(A.loc))
		return limb_reach_into(A.loc)
	return A && limb_act_at(A, A.limb_touch_act())

/mob/living/carbon/human/limb_use(atom/A, obj/item/I)
	return A && I && limb_act_at(A, A.limb_use_act(I), limb_held("l") == I)

/// Plays the movement of a friendly hand on other. With both, other does the same if they face this person.
/mob/proc/limb_greet(mob/living/other, name, both = FALSE)
	return FALSE

/mob/living/carbon/human/limb_greet(mob/living/other, name, both = FALSE)
	if(!other || other == src)
		return FALSE
	. = limb_act_at(other, name)
	var/mob/living/carbon/human/H = other
	if(both && istype(H) && H.stat == CONSCIOUS && (get_dir(H, src) & H.dir))
		H.limb_act(name, H.limb_left())

/// Plays a movement towards A with the hand in use, or the left or right one.
/mob/living/carbon/human/proc/limb_act_at(atom/A, name, left = limb_left())
	if(!name)
		return FALSE
	var/turf/there = get_turf(A)
	if(there && there != loc && !buckled)
		setDir(get_cardinal_dir(src, there))
	return limb_act(name, left)

/atom/proc/limb_touch_act()
	return touch_act

/atom/proc/limb_use_act(obj/item/I)
	// A tool has its own work to do on a thing.
	if(!I || I.tool_behaviour)
		return null
	// Whatever holds a liquid is poured out of.
	if((use_act || is_refillable()) && istype(I, /obj/item/reagent_containers/glass) && I.reagents?.total_volume)
		return "tip in"
	return use_act

// Things lie on the ground, or on a table.
/obj/item/limb_touch_act()
	if(touch_act || !isturf(loc) || anchored)
		return touch_act
	return storey_locate(/obj/structure/table, loc, src) ? "reach" : "pick up"

/obj/structure/closet/touch_act = "open door"
/obj/structure/closet/use_act = "put"
/obj/structure/closet/crate/touch_act = "lift lid"
/obj/structure/closet/crate/use_act = "put low"
/obj/structure/mineral_door/touch_act = "open door"
/obj/structure/gate/touch_act = "open door"
/obj/structure/table/use_act = "put"
/obj/structure/mechanism/lever/touch_act = "pull lever"
/obj/structure/well/touch_act = "reach"
/obj/structure/well/use_act = "put"
/obj/structure/barrel/use_act = "put"
/obj/structure/demijohn/use_act = "put"
/obj/structure/composter/use_act = "put"
/obj/structure/stove/touch_act = "reach"
/obj/structure/stove/use_act = "put"
/obj/structure/oven/touch_act = "reach"
/obj/structure/oven/use_act = "put low"
/obj/structure/brewery/touch_act = "reach"
/obj/structure/brewery/use_act = "put"
/obj/structure/press/touch_act = "reach"
/obj/structure/press/use_act = "put"
/obj/structure/quern/use_act = "put"
/obj/structure/quern/millstone/touch_act = "reach"
/obj/structure/millwork/gears/touch_act = "pull lever"
/obj/structure/loom/use_act = "put"
/obj/structure/tanning_rack/touch_act = "take down"
/obj/structure/tanning_rack/use_act = "put"
/obj/structure/anvil/touch_act = "reach"
/obj/structure/anvil/use_act = "put"
/obj/structure/forge/use_act = "put"
/obj/structure/forge/limb_work = "stoke"
/obj/structure/smelter/use_act = "put"
/obj/structure/alloy_smelter/use_act = "put"
/obj/structure/crafter/touch_act = "reach"
/obj/structure/crafter/use_act = "put"
/obj/structure/gemcutter/use_act = "put"
/obj/structure/dye_vat/use_act = "put"
/obj/structure/hive/use_act = "put"
/obj/structure/bookcase/use_act = "put"
/obj/structure/dwarf_altar/use_act = "put"
/obj/structure/sconce/touch_act = "take down"
/obj/structure/sconce/use_act = "put"
/obj/structure/minecart/touch_act = "put low"
/obj/structure/minecart/use_act = "put low"
/obj/structure/blueprint/use_act = "put low"
/obj/structure/sapling_pot/use_act = "put low"
/obj/structure/farm_plot/touch_act = "put low"
/obj/structure/farm_plot/use_act = "put low"
/turf/open/floor/tilled/touch_act = "put low"
/turf/open/floor/tilled/use_act = "put low"
/obj/structure/job_board/touch_act = "read board"
/obj/structure/trade_depot/touch_act = "reach"
/obj/structure/caravan_wagon/touch_act = "reach"
/turf/open/water/touch_act = "cup hands"
/turf/open/water/use_act = "put low"

// A bar is held in the fire with tongs, not put there.
/obj/structure/forge/limb_use_act(obj/item/I)
	return istype(I, /obj/item/tongs) ? "stoke" : ..()

// A line is cast, which the fishing shows itself.
/turf/open/water/limb_use_act(obj/item/I)
	return istype(I, /obj/item/fishing_rod) ? null : ..()

// Anything at all is put down on a table.
/obj/structure/table/limb_use_act(obj/item/I)
	return ..() || use_act

/// Empties a bucket or a bowl over something in one swing.
/mob/proc/limb_splash(atom/target)
	return FALSE

/mob/living/carbon/human/limb_splash(atom/target)
	return limb_act_at(target, "tip in")

// ---- Food and drink ----

/// The work of taking this by the mouth, or null when nobody does.
/obj/item/var/limb_mouth_work = null

/obj/item/food/limb_mouth_work = "eat"
/obj/item/reagent_containers/food/drinks/limb_mouth_work = "drink"
/obj/item/reagent_containers/glass/limb_mouth_work = "drink"
/obj/item/reagent_containers/glass/rag/limb_mouth_work = null

// ---- Bows and crossbows ----

/// The stance this is aimed in, and the movement of letting go from it, or null.
/obj/item/gun/var/limb_aim = null

/obj/item/gun/crossbow/limb_aim = "level"
/obj/item/gun/bow/limb_aim = "bow drawn"

/// How long somebody goes on aiming after a shot or a new bolt.
#define LIMB_AIM_TIME (4 SECONDS)

/// Holds gun ready to shoot for a while, if it has a stance.
/mob/proc/limb_take_aim(obj/item/gun/gun)
	return FALSE

/mob/living/carbon/human/limb_take_aim(obj/item/gun/gun)
	if(!gun)
		return FALSE
	rise_from_ground(TRUE)
	var/obj/effect/limb_rig/person/R = gun.limb_aim && limbs_can() && limbs_seen() && !buckled ? limbs() : null
	return istype(R) && R.take_stance(gun.limb_aim, limb_held("l") == gun, LIMB_AIM_TIME)

/// Shows a shot from gun at target.
/mob/proc/limb_shoot(obj/item/gun/gun, atom/target)
	return FALSE

/mob/living/carbon/human/limb_shoot(obj/item/gun/gun, atom/target)
	if(!gun || !gun.limb_aim)
		return FALSE
	if(!buckled && target && get_turf(target) != loc)
		setDir(get_cardinal_dir(src, target))
	limb_take_aim(gun)
	return limb_act("[gun.limb_aim] shot", limb_held("l") == gun)

#undef LIMB_AIM_TIME

// A stance ends with the thing it is done with.
/obj/effect/limb_rig/person/dweller/stance_ok()
	var/mob/living/carbon/human/H = owner
	for(var/obj/item/gun/gun in H?.held_items)
		if(gun.limb_aim == stance)
			return can_show() && watched()
	return FALSE

// ---- Sitting ----

/// TRUE for a seat people sit upright in.
/obj/structure/proc/limb_seat()
	return FALSE

/obj/structure/chair/limb_seat()
	return TRUE

/// The proc that says how people sit upright on it (limb_sit_pose() and the like), or null when nobody does.
/atom/movable/proc/limb_seat_pose()
	return null

/obj/structure/limb_seat_pose()
	return limb_seat() ? GLOBAL_PROC_REF(limb_sit_pose) : null

/// Sits this person down in the seat they are buckled to, on limbs of their own.
/mob/living/proc/limbs_sit()
	return FALSE

/mob/living/carbon/human/limbs_sit()
	if(ground_rest)
		if(!buckled)
			if(!limbs_can() || !limbs_seen())
				return FALSE
			var/obj/effect/limb_rig/lying = limbs()
			lying?.settle_down(ground_rest, 0)
			return !!lying
		rise_from_ground(TRUE)
	var/sits = buckled?.limb_seat_pose()
	if(!sits || !limbs_can() || !limbs_seen())
		return FALSE
	var/obj/effect/limb_rig/person/R = limbs()
	return istype(R) && R.sit(sits)

/// Gets up from a seat.
/mob/living/proc/limbs_stand()
	return

/mob/living/carbon/human/limbs_stand()
	var/obj/effect/limb_rig/person/R = limb_rig
	if(!istype(R))
		return
	if(R.mode == LIMBS_SITTING)
		R.rest(3)
	else if(R.mode == LIMBS_WORKING) // goes on with the work on straight legs
		for(var/obj/effect/limb_rig/other in R.rigs())
			other.strike(list(), 3, "out", "lower")

// Who works in a chair stays seated.
/obj/effect/limb_rig/person/dweller/seated()
	var/mob/living/carbon/human/H = owner
	return ..() || owner?.buckled?.limb_seat_pose() || (istype(H) && H.ground_rest)

// A chair that is turned takes the sitter with it.
/mob/living/carbon/human/setDir(newdir)
	. = ..()
	if(limb_rig?.mode == LIMBS_SITTING && limb_rig.facing != limb_facing(dir))
		limbs_sit()
	if(limb_stills || limb_rig?.breathing)
		limbs_turned() // who stands still, seen at an angle, or breathes

/// Sits down before the arms do anything: whoever sat while nobody watched has no limbs yet.
/mob/living/carbon/human/proc/limbs_seat_first(obj/effect/limb_rig/person/R)
	if((buckled || ground_rest) && !QDELETED(R) && R.mode == LIMBS_IDLE)
		limbs_sit()

// ---- Gestures ----

/// Shows an emote of this key. params: what was written after it, for a dance its name.
/mob/proc/limb_emote(key, params)
	return FALSE

/mob/living/carbon/human/limb_emote(key, params)
	// Emotes whose movement goes by the same name in the core.
	var/static/list/known = list("wave", "raise", "signal", "salute", "clap", "point", "bow", "nod", "shake", "shrug",
		"laugh", "chuckle", "giggle", "cry", "whimper", "scream", "cough", "sneeze", "burp", "sniff", "gasp", "yawn", "shiver",
		"tremble", "jump", "scratch")
	// And those that look like another.
	var/static/list/like = list("look" = "look round", "stretch" = "roll shoulders", "sigh" = "breathe", "inhale" = "breathe", "exhale" = "breathe",
		"sway" = "shift weight", "twitch" = "shiver", "twitch_s" = "shiver", "choke" = "gasp", "gag" = "cough")
	if(key == "dance" && params && (lowertext(params) in limb_dance_names()))
		return limbs_perform("dance [lowertext(params)]", LIMB_CHOSEN_DANCE_TIME)
	if(key == "dance")
		return limbs_perform("dance [pick(limb_dance_names())]", LIMB_DANCE_TIME)
	return ((key in known) && limb_act(key, limb_left())) || (like[key] && limb_aside(like[key]))

// ---- Music, dancing and telling ----

/// Dances or tells something for so long: "dance " and one of limb_dance_names(), or a list of acts to go through.
/mob/living/carbon/human/proc/limbs_perform(what, time)
	if(islist(what))
		return limbs_show(new /datum/limb_routine/show/acts(time, what), 1)
	return limbs_show(new /datum/limb_routine/show/dance(time, copytext(what, length("dance ") + 1)), LIMB_DANCE_BEAT)

/// The name of the dance this person is dancing, or null.
/mob/living/carbon/human/proc/limb_dancing()
	var/datum/limb_routine/show/dance/dance = limb_rig?.routine
	return istype(dance) ? dance.name : null

/// Stops dancing. Returns FALSE when they weren't.
/mob/living/carbon/human/proc/limb_stop_dancing()
	if(!limb_dancing())
		return FALSE
	limb_rig.rest(3)
	return TRUE

/// Plays an instrument from the hands for so long. lie is how far the long side of its picture is turned anticlockwise from lying with its far end to the right.
/mob/living/carbon/human/proc/limbs_play(obj/item/instrument, kind, lie, time)
	return limbs_show(new /datum/limb_routine/tune/show(kind, instrument, lie, time), LIMB_NOTE, TRUE)

/mob/living/carbon/human/proc/limbs_show(datum/limb_routine/show, beat, seated = FALSE)
	if(!seated)
		rise_from_ground(TRUE)
	else if(limb_floor_lies(ground_rest)) // nobody plays lying down
		rest_on_ground("cross-legged")
	if(!limbs_showing(world.time + 1, seated))
		return FALSE
	var/obj/effect/limb_rig/person/R = limbs()
	if(!istype(R) || !R.ready())
		return FALSE
	if(seated)
		limbs_seat_first(R)
	R.perform(show, beat)
	return TRUE

/// TRUE while a performance that ends at until can go on: nobody dances asleep or with nobody to see it, or in a chair, where music can be played.
/mob/living/carbon/human/proc/limbs_showing(until, seated = FALSE)
	if(buckled)
		if(!seated || !buckled.limb_seat_pose())
			return FALSE
	if(ground_rest && !seated)
		return FALSE
	return world.time < until && body_position != LYING_DOWN && limbs_can() && limbs_seen()

/// A performance that ends by itself, or when the performer walks off or falls.
/datum/limb_routine/show
	var/ends_at = 0

/datum/limb_routine/show/New(time)
	..()
	ends_at = world.time + time

/datum/limb_routine/show/can_go_on(obj/effect/limb_rig/R)
	var/mob/living/carbon/human/H = R?.owner
	return istype(H) && H.limbs_showing(ends_at)

/datum/limb_routine/show/dance
	wrist = 0.3
	/// One of limb_dance_names().
	var/name

/datum/limb_routine/show/dance/New(time, _name)
	..()
	name = _name

/datum/limb_routine/show/dance/round_for(obj/effect/limb_rig/R)
	return limb_dance_steps(name)

/// Goes through acts, a beat of one for each tenth of a second the core gives them.
/datum/limb_routine/show/acts
	var/list/acts

/datum/limb_routine/show/acts/New(time, list/_acts)
	..()
	acts = _acts

/datum/limb_routine/show/acts/round_for(obj/effect/limb_rig/R)
	. = list()
	for(var/act in acts)
		for(var/list/move in limb_act_moves(act, R.facing, FALSE))
			. += list(list(move[1], move[2], 0, move[3]))

/datum/limb_routine/tune/show
	var/ends_at = 0

/datum/limb_routine/tune/show/New(_kind, obj/_instrument, _lie, time)
	..()
	ends_at = world.time + time

/datum/limb_routine/tune/show/can_go_on(obj/effect/limb_rig/R)
	var/mob/living/carbon/human/H = R?.owner
	return ..() && istype(H) && H.limbs_showing(ends_at, TRUE)

// Whoever plays in a chair keeps a sitter's legs.
/datum/limb_routine/tune/show/round_for(obj/effect/limb_rig/R)
	. = ..()
	var/sits = R?.owner?.buckled?.limb_seat_pose()
	if(!sits)
		return
	var/list/seat = call(sits)(R.facing)
	for(var/list/move in .)
		var/list/pose = move[4]
		pose = pose.Copy()
		for(var/part in list("steady", "r_leg", "r_knee", "l_leg", "l_knee", "r_short", "l_short"))
			if(part in seat)
				pose[part] = seat[part]
		move[4] = pose

// And stays seated after.
/datum/limb_routine/tune/show/left_by(obj/effect/limb_rig/person/R)
	var/mob/living/carbon/human/H = R?.owner
	if(H?.buckled)
		addtimer(CALLBACK(H, TYPE_PROC_REF(/mob/living/carbon/human, limbs_seat_first), R), 1)

#undef LIMB_DANCE_BEAT
#undef LIMB_DANCE_TIME
#undef LIMB_CHOSEN_DANCE_TIME
#undef LIMB_NOTE

// How wild animals mind what goes on around them. The animals SSwildlife owns (wildlife.dm) have it; tamed
// ones and those in a pasture don't.
//
// - A goat, a sheep or a chicken notices people and hunting beasts that come near. First it looks up, then it
//   bolts, and the herd bolts with it. How near one gets depends on how one goes: somebody who runs is noticed
//   from far away, somebody who walks later, and somebody who stands still hardly at all. The dark, rain and
//   the hunting skill help. The rule is the same for a player and for a dwarf nobody plays.
// - One that is hurt bolts at once, more slowly the worse it is hurt.
// - Left alone it calms down, grazes and keeps to its herd.
// - Somebody with grain in hand who walks up in peace scares none.
// - Bears, spiders and crabs don't bolt. They leave tracks like the others (animal_tracks.dm).

/// How far away game notices somebody who runs, who walks, who stands still, and a beast.
#define NOTICE_RUNNING 9
#define NOTICE_WALKING 6
#define NOTICE_STILL 4
#define NOTICE_LYING 3
#define NOTICE_BEAST 7
/// How long after the last step somebody counts as standing still.
#define NOTICE_STILL_AFTER (3 SECONDS)
/// It looks up from this much alarm on, and bolts from that much.
#define ALARM_WARY 35
#define ALARM_BOLT 100
/// What it forgets each time it looks round and sees nothing.
#define ALARM_CALM 20
/// How far it runs, and how long at most.
#define BOLT_NEAR 10
#define BOLT_FAR 14
#define BOLT_TIME (8 SECONDS)
/// How far the fright goes round a herd, and how far apart the herd grazes.
#define HERD_FRIGHT 7
#define HERD_SIGHT 14
#define HERD_APART 4
/// How long the one who hit it last counts as its hunter.
#define HUNTED_TIME (3 MINUTES)

/mob/living/simple_animal
	/// It was born wild, and nobody has tamed it since. Its body is game.
	var/tmp/wild_born = FALSE
	var/tmp/datum/component/wild_sense/wild_sense

/datum/controller/subsystem/wildlife
	/// Everybody and everything game minds, as of startling_at.
	var/list/startling
	var/startling_at = 0

/// Who may startle game: people out of doors or below, and wild hunting beasts. Looked up once a second.
/datum/controller/subsystem/wildlife/proc/who_startles()
	if(startling && world.time < startling_at + 1 SECONDS)
		return startling
	startling = list()
	startling_at = world.time
	for(var/mob/living/carbon/human/H as anything in GLOB.human_list)
		if(H.stat == CONSCIOUS && isturf(H.loc))
			startling += H
	for(var/mob/living/simple_animal/hostile/beast in wild)
		if(beast.stat == CONSCIOUS)
			startling += beast
	return startling

/// How far away wild animal A notices L, as L goes about now.
/proc/game_notices_from(mob/living/L, mob/living/simple_animal/A)
	if(!ishuman(L))
		return NOTICE_BEAST
	var/mob/living/carbon/human/H = L
	. = H.m_intent == MOVE_INTENT_WALK ? NOTICE_WALKING : NOTICE_RUNNING
	if(!H.limb_stepped_at || world.time > H.limb_stepped_at + NOTICE_STILL_AFTER)
		. = NOTICE_STILL
	if(H.body_position == LYING_DOWN)
		. = min(., NOTICE_LYING)
	else if(. < NOTICE_RUNNING && H.a_intent == INTENT_HELP && holds_grain(H))
		return 0
	. *= H.get_skill_modifier(/datum/skill/hunting, SKILL_SPEED_MODIFIER)
	if(!storey_of(A))
		if(!GLOB.outdoors.sun_is_up())
			. *= 0.75
		if(GLOB.fortress?.falling())
			. *= 0.85

/proc/holds_grain(mob/living/carbon/human/H)
	for(var/obj/item/growable/G in H.held_items)
		if(G.food_flags & GRAIN)
			return TRUE
	return FALSE

/// TRUE when an animal could stand on T, on storey: open, dry and outside the fortress.
/proc/game_ground(turf/T, storey)
	return T && storey_walkable(T, storey) && !T.is_blocked_turf(TRUE, storey = storey) && !liquid_covers(T, storey, 1) \
		&& !istype(T, /turf/open/water) && !istype(T, /turf/open/lava) && !istype(T, /turf/open/openspace) && !istype(T.loc, /area/fortress)

/datum/component/wild_sense
	dupe_mode = COMPONENT_DUPE_UNIQUE
	/// FALSE for a beast that hunts others.
	var/timid = TRUE
	var/alarm = 0
	/// Where it runs to, and until when.
	var/turf/bolts_to
	var/bolts_until = 0
	/// Who hit it last, and when.
	var/datum/weakref/hunter
	var/hit_at = 0
	/// Where it left a track last, and those that are still there, oldest first.
	var/turf/track_at
	var/list/obj/effect/animal_track/tracks = list()

/datum/component/wild_sense/Initialize()
	var/mob/living/simple_animal/A = parent
	if(!istype(A))
		return COMPONENT_INCOMPATIBLE
	timid = !istype(A, /mob/living/simple_animal/hostile)
	A.wild_sense = src

/datum/component/wild_sense/RegisterWithParent()
	RegisterSignal(parent, COMSIG_MOVABLE_MOVED, PROC_REF(on_moved))
	RegisterSignal(parent, COMSIG_ATOM_BULLET_ACT, PROC_REF(on_shot))
	RegisterSignal(parent, COMSIG_PARENT_ATTACKBY, PROC_REF(on_struck))
	RegisterSignal(parent, COMSIG_ATOM_ATTACK_HAND, PROC_REF(on_hand))
	RegisterSignal(parent, COMSIG_LIVING_DEATH, PROC_REF(on_death))

/datum/component/wild_sense/UnregisterFromParent()
	UnregisterSignal(parent, list(COMSIG_MOVABLE_MOVED, COMSIG_ATOM_BULLET_ACT, COMSIG_PARENT_ATTACKBY, COMSIG_ATOM_ATTACK_HAND, COMSIG_LIVING_DEATH))

/datum/component/wild_sense/Destroy(force, silent)
	var/mob/living/simple_animal/A = parent
	if(A?.wild_sense == src)
		A.wild_sense = null
	if(bolts_to && !QDELETED(A))
		A.stop_walking()
	bolts_to = null
	track_at = null
	tracks.Cut()
	return ..()

/datum/component/wild_sense/proc/bolting()
	return !!bolts_to

/// Looks round. TRUE when the animal has something better to do than stroll about.
/datum/component/wild_sense/proc/think()
	var/mob/living/simple_animal/A = parent
	if(!timid || A.stat != CONSCIOUS || A.client || A.pulledby || A.buckled || !isturf(A.loc))
		return FALSE
	if(bolts_to)
		if(world.time < bolts_until && A.loc != bolts_to)
			return TRUE
		end_bolt()
	var/most = 0
	var/mob/living/nearest
	var/storey = storey_of(A)
	for(var/mob/living/L as anything in SSwildlife.who_startles())
		if(QDELETED(L) || L == A || L.z != A.z || !isturf(L.loc) || storey_of(L) != storey)
			continue
		var/distance = get_dist(A, L)
		if(distance > NOTICE_RUNNING)
			continue
		var/reach = game_notices_from(L, A)
		if(distance > reach || !storey_line_clear(A.loc, L.loc, storey, list()))
			continue
		var/fright = 15 + 100 * (1 - distance / (reach + 1))
		if(fright > most)
			most = fright
			nearest = L
	alarm = most ? alarm + most : max(alarm - ALARM_CALM, 0)
	if(alarm >= ALARM_BOLT)
		return bolt(nearest)
	if(alarm >= ALARM_WARY)
		if(nearest)
			A.face_atom(nearest)
		A.creature_plays("look")
		return TRUE
	return prob(30) && keep_to_herd()

/// Runs from whoever scared it, and the herd with it. TRUE when it found a way.
/datum/component/wild_sense/proc/bolt(atom/from, alone = FALSE)
	var/mob/living/simple_animal/A = parent
	if(!timid || A.stat != CONSCIOUS || A.client || A.pulledby || A.buckled || !isturf(A.loc))
		return FALSE
	var/turf/goal = way_out(from)
	alarm = ALARM_BOLT / 2 // it stays wary when it stops
	if(!goal)
		return FALSE
	bolts_to = goal
	bolts_until = world.time + BOLT_TIME
	A.set_off_to(goal, 0, bolt_lag())
	if(!alone)
		for(var/mob/living/simple_animal/mate as anything in SSwildlife.wild)
			if(mate != A && mate.type == A.type && mate.z == A.z && same_storey(mate, A) && get_dist(mate, A) <= HERD_FRIGHT && mate.wild_sense && !mate.wild_sense.bolts_to)
				mate.wild_sense.bolt(from, TRUE)
	return TRUE

/datum/component/wild_sense/proc/end_bolt()
	var/mob/living/simple_animal/A = parent
	bolts_to = null
	A.stop_walking()

/// How long each of its steps takes, in tenths of a second: longer the worse it is hurt.
/datum/component/wild_sense/proc/bolt_lag()
	var/mob/living/simple_animal/A = parent
	var/left = A.health / max(A.maxHealth, 1)
	return left > 0.6 ? 2.5 : (left > 0.35 ? 4 : 6)

/// Where to run from from, or null when it is cornered.
/datum/component/wild_sense/proc/way_out(atom/from)
	var/mob/living/simple_animal/A = parent
	var/turf/here = A.loc
	var/turf/there = get_turf(from)
	var/storey = storey_of(A)
	var/away = there && there != here ? arctan(here.x - there.x, here.y - there.y) : rand(0, 359)
	for(var/spread in list(15, 30, 50, 80, 110, 110))
		var/angle = away + rand(-spread, spread)
		var/distance = rand(BOLT_NEAR, BOLT_FAR)
		var/turf/T = locate(round(here.x + distance * cos(angle), 1), round(here.y + distance * sin(angle), 1), here.z)
		if(game_ground(T, storey))
			return T
	return null

/// One step towards the nearest of its kind when they have drifted apart. TRUE when it took one.
/datum/component/wild_sense/proc/keep_to_herd()
	var/mob/living/simple_animal/A = parent
	var/mob/living/simple_animal/mate
	var/nearest = HERD_SIGHT + 1
	for(var/mob/living/simple_animal/other as anything in SSwildlife.wild)
		if(other == A || other.type != A.type || other.z != A.z || other.stat == DEAD || !same_storey(other, A))
			continue
		var/distance = get_dist(A, other)
		if(distance < nearest)
			nearest = distance
			mate = other
	return mate && nearest > HERD_APART && A.step_nearer(mate, HERD_APART, 0.8 SECONDS)

// ---- being hunted ------------------------------------------------------------------------

/datum/component/wild_sense/proc/on_shot(datum/source, obj/projectile/shot)
	SIGNAL_HANDLER
	hit_by(shot?.firer)

/datum/component/wild_sense/proc/on_struck(datum/source, obj/item/weapon, mob/living/user)
	SIGNAL_HANDLER
	if(user?.a_intent == INTENT_HARM && weapon?.force)
		hit_by(user)

/datum/component/wild_sense/proc/on_hand(datum/source, mob/living/user)
	SIGNAL_HANDLER
	if(user?.a_intent == INTENT_HARM)
		hit_by(user)

/datum/component/wild_sense/proc/hit_by(mob/living/who)
	var/mob/living/simple_animal/A = parent
	if(!istype(who) || who == A || A.stat == DEAD)
		return
	if(timid && alarm < ALARM_WARY && !bolts_to)
		who.adjust_experience(/datum/skill/hunting, 10) // it never saw them coming
	hunter = WEAKREF(who)
	hit_at = world.time
	// Once the blow has landed, so that it runs as fast as it still can.
	addtimer(CALLBACK(src, PROC_REF(bolt), who), 0.1 SECONDS, TIMER_UNIQUE)

/datum/component/wild_sense/proc/on_death(mob/living/simple_animal/source, gibbed)
	SIGNAL_HANDLER
	if(bolts_to)
		end_bolt()
	var/mob/living/who = hunter?.resolve()
	if(who && world.time < hit_at + HUNTED_TIME)
		who.adjust_experience(/datum/skill/hunting, 20 + round(source.maxHealth / 4))

/datum/component/wild_sense/proc/on_moved(mob/living/simple_animal/source, atom/old_loc, direction)
	SIGNAL_HANDLER
	if(source.stat != DEAD && !source.pulledby && !source.throwing && isturf(old_loc))
		leave_track(get_dir(old_loc, source) || source.dir)

#undef NOTICE_RUNNING
#undef NOTICE_WALKING
#undef NOTICE_STILL
#undef NOTICE_LYING
#undef NOTICE_BEAST
#undef NOTICE_STILL_AFTER
#undef ALARM_WARY
#undef ALARM_BOLT
#undef ALARM_CALM
#undef BOLT_NEAR
#undef BOLT_FAR
#undef BOLT_TIME
#undef HERD_FRIGHT
#undef HERD_SIGHT
#undef HERD_APART
#undef HUNTED_TIME

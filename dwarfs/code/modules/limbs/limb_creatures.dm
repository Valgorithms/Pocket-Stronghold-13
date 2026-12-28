/*
 * Moving creatures.
 *
 * - Those on two legs (trolls, kobolds, plump men, the undead, bears) move on limbs cut from their picture, as people
 *   do: they walk in a manner of their own, and strike and flinch with the core's movements. A new one needs a plan in
 *   tools/sprites/create_creature_masks.py, a /datum/limb_joints here, and limb_masks and limb_joints_type on its type.
 * - The others have moving pictures. BYOND itself shows the "movement" state of their icon while they glide, and
 *   an attack plays the state "[icon_state]_attack" once. With nothing to do they play "[icon_state]_idle" or "_look".
 *   Some have the same from between their sides, for the turned 2.5D view (creature_slants.dm).
 *   tools/sprites/create_creature_gaits.py draws these, and create_megabeasts.py those of the big beasts.
 */

/// How long a creature that takes a single step is on its way.
#define CREATURE_CALM_STEP (0.6 SECONDS)
/// Two steps further apart than this are not one walk.
#define CREATURE_WALK_GAP (0.8 SECONDS)
/// Above these, in pixels per tenth of a second, a big creature runs, and then sprints.
#define CREATURE_WALK_PACE 9
#define CREATURE_RUN_PACE 14
/// How likely one with nothing to do shifts about, each time it is looked at, which is every two seconds.
#define CREATURE_IDLE_CHANCE 35
/// How long one of its own pictures plays at most. It starts no other in that time.
#define CREATURE_IDLE_TIME (4 SECONDS)

/mob/living/simple_animal
	/// The masks that cut this creature into moving limbs, or null for one that has none.
	var/limb_masks = null
	var/limb_joints_type = null
	/// How it walks: one of limb_creature_gaits(), or null to walk as people do.
	var/limb_manner = null
	/// The movements it strikes with, by turns.
	var/list/limb_blows = null
	/// What it does with its limbs when it has nothing to do.
	var/list/limb_fidgets = null
	/// Until then a picture of its own plays, which limbs would hide.
	var/tmp/limbs_after = 0
	/// When it last took a step.
	var/tmp/stepped_at = 0
	/// Tenths of a second from one step to the next while set_off_to() walks it somewhere, or 0.
	var/tmp/walk_lag = 0
	/// Set while it may be grazing, pecking or the like, which a step breaks off.
	var/tmp/passing_time = FALSE
	/// Until when it may be.
	var/tmp/passing_until = 0

/mob/living/simple_animal/hostile/troll
	limb_masks = 'dwarfs/icons/effects/limb_masks_troll.dmi'
	limb_joints_type = /datum/limb_joints/troll
	limb_manner = "lumber"
	limb_blows = list("smash both", "slash", "round punch")
	limb_fidgets = list("scratch", "breathe", "roll shoulders", "look round")

/mob/living/simple_animal/hostile/retaliate/kobold
	limb_masks = 'dwarfs/icons/effects/limb_masks_kobold.dmi'
	limb_joints_type = /datum/limb_joints/kobold
	limb_manner = "scurry"
	limb_blows = list("stab", "slash", "jab")
	limb_fidgets = list("look round", "look round", "scratch", "shift weight")

/mob/living/simple_animal/hostile/retaliate/plumpman
	limb_masks = 'dwarfs/icons/effects/limb_masks_plumpman.dmi'
	limb_joints_type = /datum/limb_joints/plumpman
	limb_manner = "waddle"
	limb_blows = list("jab", "shove")
	limb_fidgets = list("look round", "shift weight", "shrug")

// The undead are drawn on a human body.
/mob/living/simple_animal/hostile/undead
	limb_masks = 'dwarfs/icons/effects/limb_masks_human.dmi'
	limb_joints_type = /datum/limb_joints
	limb_blows = list("slash", "jab", "stab")
	limb_fidgets = list("look round", "shift weight")

/mob/living/simple_animal/hostile/undead/zombie
	limb_manner = "shamble"
	limb_blows = list("slash", "bite", "shove")
	limb_fidgets = list("tremble", "look round")

/mob/living/simple_animal/hostile/bear
	limb_masks = 'dwarfs/icons/effects/limb_masks_bear.dmi'
	limb_joints_type = /datum/limb_joints/bear
	limb_manner = "lumber"
	limb_blows = list("slash", "bite", "slash")
	limb_fidgets = list("scratch", "breathe", "look round")

// Read off the pictures: a row counted from the top is at 15.5 minus that row here, or 31.5 in a picture of 64.
/datum/limb_joints/troll
	crown_y = 14.5
	neck_y = 5
	shoulder_y = 7.5
	elbow_y = 0.5
	waist_y = -5
	hip_y = -5.5
	hand_y = -9
	fist_y = -7
	knee_y = -10.5
	middle = 0
	shoulder_out = 8.5
	elbow_out = 11
	hip_out = 4.5
	shoulder_back = 4.5
	hip_back = 0
	fill_shift = 7

/datum/limb_joints/kobold
	crown_y = 3.5
	neck_y = -7
	shoulder_y = -8.5
	elbow_y = -10.5
	waist_y = -11
	hip_y = -11.5
	hand_y = -12
	fist_y = -11.5
	knee_y = -13.5
	middle = 0
	shoulder_out = 4
	elbow_out = 5.5
	hip_out = 2.5
	shoulder_back = 2
	hip_back = 0

/// The one with the long nose.
/datum/limb_joints/kobold/snout
	crown_y = -2.5
	neck_y = -9
	shoulder_y = -9.5
	hip_y = -12.5
	shoulder_out = 4.5
	hip_out = 2
	fill_shift = 2

/datum/limb_joints/plumpman
	crown_y = 9.5
	neck_y = -5.5
	shoulder_y = -7
	elbow_y = -9.5
	waist_y = -12
	hip_y = -12.5
	hand_y = -13.5
	fist_y = -12
	knee_y = -14.5
	middle = 0
	shoulder_out = 5.5
	elbow_out = 6.8
	hip_out = 2.3
	shoulder_back = 2.7
	fill_shift = 5

/datum/limb_joints/bear
	icon_size = 64
	crown_y = 25.5
	neck_y = 9
	shoulder_y = 3.5
	elbow_y = -4.5
	waist_y = -16.5
	hip_y = -19.5
	hand_y = -14.5
	fist_y = -11.5
	knee_y = -25.5
	foot_y = -32
	middle = 0
	shoulder_out = 9
	elbow_out = 10.3
	hip_out = 7
	shoulder_back = -0.5
	hip_back = 0
	fill_shift = -9

// ---- How they look ----

/// What the core has to know to draw this creature in pieces, or null while it can't be.
/mob/living/simple_animal/proc/limb_look()
	if(!limb_masks || stat == DEAD || world.time < limbs_after)
		return null
	var/datum/limb_joints/kind = limb_joints_type
	var/datum/limb_state/state = new
	state.body = initial(kind.icon_size) == 64 ? 'dwarfs/icons/effects/limb_blank_64.dmi' : 'dwarfs/icons/effects/limb_blank.dmi'
	state.worn = list(image(icon, icon_state)) + overlays
	return state

// The load is one of the things that hang on the kobold, which nobody sees while its limbs move.
/mob/living/simple_animal/hostile/retaliate/kobold/limb_look()
	var/datum/limb_state/state = ..()
	if(state && load)
		var/mutable_appearance/picture = new(load)
		picture.plane = FLOAT_PLANE
		picture.layer = FLOAT_LAYER
		state.worn += picture
	return state

/// Sends C the masks ahead of time. One that only arrives with the first step hides whoever takes it for a moment.
/proc/limbs_send_masks(client/C)
	var/static/list/masks = list(
		'dwarfs/icons/effects/limb_masks_dwarf.dmi', 'dwarfs/icons/effects/limb_masks_goblin.dmi', 'dwarfs/icons/effects/limb_masks_human.dmi',
		'dwarfs/icons/effects/limb_masks_elf.dmi',
		'dwarfs/icons/effects/limb_masks_troll.dmi', 'dwarfs/icons/effects/limb_masks_kobold.dmi', 'dwarfs/icons/effects/limb_masks_kobold2.dmi',
		'dwarfs/icons/effects/limb_masks_plumpman.dmi', 'dwarfs/icons/effects/limb_masks_bear.dmi',
		'dwarfs/icons/effects/limb_blank.dmi', 'dwarfs/icons/effects/limb_blank_64.dmi')
	for(var/mask in masks)
		C << load_resource(mask, -1)

/// The rig of a creature on two legs.
/obj/effect/limb_rig/person/dweller/creature

// It has nothing in its hands, and takes no stance.
/obj/effect/limb_rig/person/dweller/creature/stance_ok()
	return FALSE

// ---- Walking ----

/// The gaits of creatures, as limb_gait_size() in the core has them: degrees a leg swings, pixels of ground one round covers, shortest round.
/proc/limb_creature_gaits()
	return list(
		"lumber" = list(24, 26, 5),
		"scurry" = list(32, 11, 2.4),
		"waddle" = list(34, 13, 3),
		"shamble" = list(20, 18, 5))

/// The numbers of their steps (limb_step_size() in the core), for a leg of 11 pixels: what is shorter takes shorter steps.
/proc/limb_creature_steps()
	return list(
		"lumber" = limb_step_like("walk", list("round" = 5.5, "least" = 4, "twist" = 9, "sway" = 1.2)),
		"scurry" = limb_step_like("jog", list("ground" = 13, "round" = 2.6, "fold" = 40, "lift" = 8, "lean" = 6, "twist" = 5)),
		"waddle" = limb_step_like("walk", list("ground" = 12, "round" = 3.5, "fold" = 14, "loaded" = 4, "leaving" = 10, "lift" = 3, "twist" = 5, "sway" = 1)),
		"shamble" = limb_step_like("limp", list("round" = 6)))

/obj/effect/limb_rig/person/dweller/creature/gait_pose(which, angle)
	return limb_creature_pose(which, angle, facing, step_pose(which, angle)) || ..()

/// The pose of a creature's gait at an angle of its round, or null for a gait it shares with people. steps has its legs.
/proc/limb_creature_pose(which, angle, facing, list/steps)
	var/side = facing & (EAST|WEST)
	var/ahead = facing == EAST ? 1 : -1
	var/s = sin(angle)
	var/onto = limb_step_onto(steps, s)
	var/twice = sin(angle * 2)
	var/list/P
	switch(which)
		if("lumber")
			// All its weight goes from one leg onto the other, and the arms hang.
			P = steps || limb_gait_pose("walk", angle, facing)
			limb_arm_held(P, "r", side, -24 * s, 10, 7)
			limb_arm_held(P, "l", side, 24 * s, 10, 7)
			P["lean"] = side ? ahead * (6 + 3 * twice) : 5 * onto
			P["head"] = side ? ahead * -4 : -4 * onto
			P["hip"] = side ? 0 : 1.2 * onto
			P["nod"] = 0.6 + 0.6 * twice
		if("scurry")
			// Quick short steps on legs that hardly bend, with the hands held up in front.
			P = steps || limb_gait_pose("walk", angle, facing)
			limb_arm_held(P, "r", side, 22 - 14 * s, 40)
			limb_arm_held(P, "l", side, 22 + 14 * s, 40)
			P["lean"] = side ? ahead * (6 + 3 * twice) : 4 * onto
			P["head"] = side ? ahead * -4 : -4 * onto
			P["nod"] = 0.5 + 0.5 * twice
		if("waddle")
			// Legs too short to bend: it rocks from foot to foot.
			P = steps || limb_gait_pose("walk", angle, facing)
			limb_arm_held(P, "r", side, -12 * s, 0, 14 + 8 * s)
			limb_arm_held(P, "l", side, 12 * s, 0, 14 - 8 * s)
			P["lean"] = side ? ahead * 4 * twice : 9 * onto
			P["head"] = side ? ahead * -3 * twice : -7 * onto
		if("shamble")
			// One leg drags, and the arms reach for whatever is ahead.
			P = limb_way_pose("limp", angle, facing, null, steps)
			limb_arm_held(P, "r", side, 80 + 5 * s, 6, 8)
			limb_arm_held(P, "l", side, 66 - 5 * s, 14, 8)
	return P

// They glide for as long as the step takes, so that they walk over the ground and don't dart from tile to tile.
/mob/living/simple_animal/Move(atom/newloc, direct, glide_size_override)
	var/turf/from = loc
	// A step at a slant is two steps to the engine; the outer call tells of the whole of it.
	var/inner = moving_diagonally
	if(!inner && !glide_size_override && !pulledby && !throwing && !client && isturf(from))
		set_glide_size(DELAY_TO_GLIDE_SIZE(creature_step_time()))
	if(!inner && livestock && isturf(from)) // before it glides: a picture that changes on the way stops the movement
		show_pace(glide_size_override ? 32 / glide_size_override * world.tick_lag : creature_step_time())
	. = ..()
	if(inner || loc == from || !isturf(from) || !isturf(loc))
		return
	stepped_at = world.time
	if(passing_time)
		passing_time = FALSE
		creature_flick()
	if(limb_masks)
		creature_step(loc.x - from.x, loc.y - from.y)

/// How long the step it takes now lasts: what set_off_to() was told, or else as long as the one before when it is on
/// its way somewhere.
/mob/living/simple_animal/proc/creature_step_time()
	if(walk_lag)
		return walk_lag
	var/since = world.time - stepped_at
	return since > 0 && since <= CREATURE_WALK_GAP ? since : CREATURE_CALM_STEP

/// Sends it after goal, up to near tiles from it, a step every lag tenths of a second. Use it instead of walk_to(), whose
/// steps don't tell how long they last, and stop_walking() to end it.
/mob/living/simple_animal/proc/set_off_to(atom/goal, near = 0, lag = 3)
	walk_lag = max(1, lag)
	walk_to(src, goal, near, lag)

/mob/living/simple_animal/proc/stop_walking()
	walk_lag = 0
	walk(src, 0)

/// One step nearer to goal, up to near tiles from it. It glides for as long as wait, after which the next one comes.
/mob/living/simple_animal/proc/step_nearer(atom/goal, near = 0, wait = 0.3 SECONDS)
	var/turf/next = get_step_to(src, goal, near)
	return next ? Move(next, get_dir(src, next), DELAY_TO_GLIDE_SIZE(wait)) : FALSE

/// Swings the legs for a step of so many tiles, as fast as the step is drawn.
/mob/living/simple_animal/proc/creature_step(tiles_x, tiles_y)
	if(throwing || buckled || pulledby || world.time < limbs_after || !limbs_can() || !limbs_seen())
		if(limb_rig?.mode == LIMBS_GAIT)
			qdel(limb_rig)
		return
	var/time = max(world.tick_lag, 32 / max(glide_size, 1) * world.tick_lag)
	limbs_moved(creature_gait(32 * max(abs(tiles_x), abs(tiles_y)) / time), tiles_x * 32, tiles_y * 32, time)

/// The name of the way it moves at a pace in pixels per tenth of a second.
/mob/living/simple_animal/proc/creature_gait(pace)
	if(limb_manner && limb_manner != "lumber")
		return limb_manner
	if(pace <= CREATURE_WALK_PACE)
		return limb_manner || "walk"
	return pace <= CREATURE_RUN_PACE ? "jog" : "sprint"

// ---- Fighting ----

/mob/living/simple_animal/limb_act(name, left = FALSE)
	if(!limb_masks || world.time < limbs_after || !limbs_can() || !limbs_seen())
		return FALSE
	var/obj/effect/limb_rig/person/R = limbs()
	return istype(R) && R.act(name, left)

/// Strikes at target with a claw, a fist or its teeth. Returns TRUE when it shows.
/mob/living/simple_animal/proc/creature_blow(atom/target)
	if(!target || target == src || stat != CONSCIOUS)
		return FALSE
	if(get_turf(target) != loc)
		setDir(get_cardinal_dir(src, target))
	if(length(limb_blows))
		return limb_act(pick(limb_blows), prob(50))
	return creature_plays("attack")

/// Plays one of its own moving pictures once, if it has it. Returns TRUE when it does.
/mob/living/simple_animal/proc/creature_plays(what)
	if(stat != CONSCIOUS)
		return FALSE
	if(livestock)
		show_pace(INFINITY) // these pictures are called after how it stands
	if(!limb_has_state(icon, "[icon_state]_[what]"))
		return FALSE
	creature_flick("_[what]")
	return TRUE

// The arm or the jaw strikes, so the body need not tip over.
/mob/living/simple_animal/attack_tilt(atom/A, visual_effect_icon)
	return creature_blow(A) ? 0 : ..()

/mob/living/simple_animal/do_damaged_animation(atom/attacker)
	var/obj/effect/limb_rig/person/R = limb_rig
	if(attacker && !(istype(R) && R.acting))
		var/from = get_dir(src, attacker)
		var/way = limb_facing(dir)
		limb_act(from & turn(way, 180) ? "hit back" : "hit front", prob(50))
	return ..()

// ---- Nothing to do ----

/// Now and then one that stands about scratches itself, looks round, grazes or pecks.
/mob/living/simple_animal/proc/creature_idle()
	if(stat != CONSCIOUS || client || pulledby || has_buckled_mobs() || world.time < stepped_at + CREATURE_WALK_GAP || !prob(CREATURE_IDLE_CHANCE) || !isturf(loc) || !limbs_seen())
		return FALSE
	if(!length(limb_fidgets))
		if(world.time < passing_until)
			return FALSE
		passing_time = prob(50) && creature_plays("look") || creature_plays("idle")
		if(passing_time)
			passing_until = world.time + CREATURE_IDLE_TIME
		return passing_time
	return (!limb_rig || limb_rig.mode == LIMBS_IDLE) && limb_act(pick(limb_fidgets))

/mob/living/simple_animal/hostile/creature_idle()
	return !target && ..()

#undef CREATURE_CALM_STEP
#undef CREATURE_WALK_GAP
#undef CREATURE_WALK_PACE
#undef CREATURE_RUN_PACE
#undef CREATURE_IDLE_CHANCE
#undef CREATURE_IDLE_TIME

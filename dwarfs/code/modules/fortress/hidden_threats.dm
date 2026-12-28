// Hidden threats (Fortress Mode), after Dwarf Fortress's thieves, snatchers, ambushes,
// werebeasts and vampires.
//
// What they have in common is here: staying out of sight, the way in and out, and what is
// kept in the save. The threats themselves are in thieves.dm, snatchers.dm, ambushes.dm,
// werebeasts.dm and vampires.dm.
//
// Somebody who skulks (/datum/component/skulking) is seen by nobody until a dwarf that is
// awake, or a tame animal, spots them. Every second each of those within SKULK_SIGHT tiles
// on the same storey, with nothing in the way, may notice; within SKULK_SURE tiles they
// always do. Played and unplayed dwarves see equally well. Whoever was spotted is in plain
// sight from then on.

#define SKULK_SIGHT 7
#define SKULK_CLOSE 4
#define SKULK_SURE 2
/// Chance each second for a dwarf close by, and for one farther off.
#define SKULK_CLOSE_CHANCE 25
#define SKULK_FAR_CHANCE 6
/// How far a tame animal notices, and its chances.
#define SKULK_ANIMAL_SIGHT 5
#define SKULK_ANIMAL_CHANCE 20
/// Nobody's nose reaches farther than a dog's.
#define SKULK_DOG_SIGHT 9
/// How near the map edge somebody has to be to be gone.
#define SKULK_EDGE_REACH 2
/// Somebody who can't reach the edge any more is gone after this long.
#define SKULK_LEAVE_TIME (6 MINUTES)
/// How long it takes to pick a lock.
#define SKULK_LOCK_TIME (6 SECONDS)

/mob/living
	/// SKULK_HIDDEN while nobody has seen it, SKULK_SEEN once it was spotted and runs, or 0.
	var/skulking = 0
	/// TRUE for those who open doors on their way, and pick the locked ones.
	var/picks_locks = FALSE

/// Whoever notices the hidden mob M right now, or null.
/proc/skulker_seen_by(mob/living/M)
	var/turf/here = get_turf(M)
	if(!here)
		return null
	var/storey = storey_of(M)
	var/list/clear = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.z != here.z || H.stat != CONSCIOUS || H.is_blind() || storey_of(H) != storey)
			continue
		var/distance = get_dist(H, here)
		if(distance > SKULK_SIGHT)
			continue
		if(distance > SKULK_SURE && !prob(distance <= SKULK_CLOSE ? SKULK_CLOSE_CHANCE : SKULK_FAR_CHANCE))
			continue
		if(storey_line_clear(H.loc, here, storey, clear))
			return H
	for(var/mob/living/simple_animal/A in range(SKULK_DOG_SIGHT, here))
		if(A.stat != CONSCIOUS || !(A.tame || A.pasture_name || A.follow_key) || !same_storey(A, M)) // Wild ones don't care.
			continue
		if(prob(A.notices_hidden(get_dist(A, here))) && storey_line_clear(A.loc, here, storey, clear))
			A.raise_alarm(M)
			return A
	return null

/// The chance, in percent, that this animal notices somebody hidden so many tiles from it. Dogs have a better nose (mobs/dog.dm).
/mob/living/simple_animal/proc/notices_hidden(distance)
	return distance <= SKULK_SURE ? 100 : distance <= SKULK_ANIMAL_SIGHT ? SKULK_ANIMAL_CHANCE : 0

/// It has just noticed M, who was hidden.
/mob/living/simple_animal/proc/raise_alarm(mob/living/M)
	return

/// TRUE when a dwarf that is awake, other than those in but, sees storey of T.
/proc/dwarf_witnesses(turf/T, storey, list/but, range = SKULK_SIGHT)
	. = list()
	var/list/clear = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if((H in but) || H.z != T.z || H.stat != CONSCIOUS || H.is_blind() || storey_of(H) != storey || get_dist(H, T) > range)
			continue
		if(storey_line_clear(H.loc, T, storey, clear))
			. += H

/// Somewhere on the map edge, or null.
/proc/hidden_arrival()
	return length(GLOB.start_landmarks_map_edge) ? get_turf(pick(GLOB.start_landmarks_map_edge)) : null

/// Opens the lock of a shut door on storey of T, which takes a while. Sleeps.
/proc/skulker_pick_lock(mob/living/walker, turf/T, storey)
	var/obj/structure/mineral_door/door = storey_locate_at(/obj/structure/mineral_door, T, storey)
	var/datum/component/lock/lock = door?.GetComponent(/datum/component/lock)
	if(!lock?.locked || door.door_opened)
		return
	playsound(door, 'sound/effects/stonelock.ogg', 25, TRUE)
	sleep(SKULK_LOCK_TIME)
	if(QDELETED(walker) || walker.stat != CONSCIOUS || QDELETED(lock) || !lock.locked || get_dist(walker, T) > 1)
		return
	lock.toggle_lock()
	playsound(door, 'sound/effects/stonelock.ogg', 45, TRUE)

// ---- keeping out of sight ----------------------------------------------------------------

/datum/component/skulking
	/// On its way out, to home.
	var/leaving = FALSE
	var/leaving_since = 0
	var/turf/home
	/// When it gives up what it came for.
	var/leave_at = 0
	/// Set while act() is under way.
	var/acting = FALSE

/datum/component/skulking/Initialize(turf/came_from, stay = 10 MINUTES)
	if(!isliving(parent))
		return COMPONENT_INCOMPATIBLE
	home = came_from || get_turf(parent)
	leave_at = world.time + stay
	hide()
	START_PROCESSING(SSprocessing, src)

/datum/component/skulking/Destroy(force, silent)
	STOP_PROCESSING(SSprocessing, src)
	home = null
	if(!QDELETED(parent))
		show()
		var/mob/living/M = parent
		M.skulking = 0
	return ..()

/datum/component/skulking/RegisterWithParent()
	RegisterSignal(parent, COMSIG_LIVING_DEATH, PROC_REF(on_death))

/datum/component/skulking/UnregisterFromParent()
	UnregisterSignal(parent, COMSIG_LIVING_DEATH)

/datum/component/skulking/proc/hide()
	var/mob/living/M = parent
	M.skulking = SKULK_HIDDEN
	M.storey_base_invisibility = null
	M.invisibility = SKULK_INVISIBILITY

/// In plain sight from now on.
/datum/component/skulking/proc/show()
	var/mob/living/M = parent
	M.skulking = SKULK_SEEN
	if(M.invisibility != SKULK_INVISIBILITY)
		return
	M.invisibility = initial(M.invisibility)
	M.storey_visibility_update()

/datum/component/skulking/proc/on_death(datum/source)
	SIGNAL_HANDLER
	qdel(src)

/datum/component/skulking/process(delta_time)
	var/mob/living/M = parent
	if(M.stat == DEAD)
		qdel(src)
		return
	if(!isturf(M.loc))
		return
	if(M.skulking == SKULK_HIDDEN)
		var/mob/living/seer = skulker_seen_by(M)
		if(seer)
			show()
			spotted(seer)
			if(QDELETED(src))
				return
	if(acting || M.stat)
		return
	if(leaving)
		if(!M.storey && M.z == home.z && get_dist(M, home) <= SKULK_EDGE_REACH || world.time > leaving_since + SKULK_LEAVE_TIME && !length(dwarf_witnesses(M.loc, storey_of(M), null, SKULK_SIGHT * 2)))
			gone()
		return
	if(world.time >= leave_at)
		leave()
		return
	acting = TRUE
	INVOKE_ASYNC(src, PROC_REF(take_a_step))

/datum/component/skulking/proc/take_a_step()
	act()
	acting = FALSE

/// What it came for, looked at every second until it leaves. May sleep.
/datum/component/skulking/proc/act()
	return

/// seer has just spotted it.
/datum/component/skulking/proc/spotted(mob/living/seer)
	leave()

/// It has got away.
/datum/component/skulking/proc/gone()
	qdel(parent)

/datum/component/skulking/proc/go_to(turf/goal, storey = 0)
	var/datum/component/siege_march/march = parent.GetComponent(/datum/component/siege_march)
	if(march)
		march.send_to(goal, storey)
	else
		parent.AddComponent(/datum/component/siege_march, goal, storey)

/// TRUE when it has looked for the way to where it goes a few times and found none.
/datum/component/skulking/proc/no_way()
	var/datum/component/siege_march/march = parent.GetComponent(/datum/component/siege_march)
	return march && march.tries >= 2

/datum/component/skulking/proc/leave()
	if(leaving)
		return
	leaving = TRUE
	leaving_since = world.time
	go_to(home)

// ---- saving ------------------------------------------------------------------------------

/datum/fortress_state/proc/hidden_threats_save_record(list/record)
	record["hidden_threats"] = list("thefts" = kobold_thefts, "captives" = captives, "next_werebeast" = next_werebeast)

/datum/fortress_state/proc/hidden_threats_load_record(list/record)
	var/list/saved = record["hidden_threats"]
	if(!islist(saved))
		return
	kobold_thefts = isnum(saved["thefts"]) ? max(saved["thefts"], 0) : 0
	next_werebeast = isnum(saved["next_werebeast"]) ? saved["next_werebeast"] : 0
	captives = list()
	for(var/list/entry in saved["captives"])
		if(istext(entry["name"]) && isnum(entry["since"]) && islist(entry["record"]))
			captives += list(entry)

/// What a look at H shows of a vampire's visit or a werebeast's bite, as a list of words.
/proc/hidden_threat_marks(mob/living/carbon/human/H)
	. = list()
	if(H.fang_marks_until > world.time)
		. += "two small marks on the neck"
	if(H.werebeast)
		. += "a beast's bite that will not close"

#undef SKULK_SIGHT
#undef SKULK_CLOSE
#undef SKULK_SURE
#undef SKULK_CLOSE_CHANCE
#undef SKULK_FAR_CHANCE
#undef SKULK_ANIMAL_SIGHT
#undef SKULK_ANIMAL_CHANCE
#undef SKULK_DOG_SIGHT
#undef SKULK_EDGE_REACH
#undef SKULK_LEAVE_TIME
#undef SKULK_LOCK_TIME

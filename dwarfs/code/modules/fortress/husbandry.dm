// Animal husbandry (Fortress Mode), after Dwarf Fortress's pastures and war animals.
//
// - Pastures: a stockpile of kind FORTRESS_PASTURE, marked out on the Fortress window's
//   Plan. Animals sent there on its Animals page stay in their pasture: one that strays
//   is walked back. Goats, sheep, chickens, cattle and horses on grass in their pasture graze
//   and are fed, so they breed and lay without hand feeding. Pigs and dogs eat the scraps
//   that lie there.
// - Companions: a dwarf can have a tame animal (bred here, or tamed from a cage trap)
//   follow them, over stairs too, and tell it to stay. Tame hostile animals fight for the fortress.
// - Dogs (mobs/dog.dm) guard a spot, and are trained for war.
// - Fertile eggs hatch only lying on the ground (ingredients.dm hatch()).
//
// Pasture, companion and spot are vars on the animal, so they are saved with it. In Adventure Mode
// the animals that follow somebody of the party travel with it (adventure/adventure_animals.dm).

#define PASTURE_GRAZE_TIME (2 MINUTES)
#define ANIMAL_NEAR_RANGE 3
/// How far an animal goes for scraps in its pasture.
#define PASTURE_SCRAP_RANGE 7
/// An animal that found no way looks for one again after this long.
#define ANIMAL_WAY_TIME (6 SECONDS)

/mob/living/simple_animal
	/// The name of the pasture this animal is kept in, or null.
	var/pasture_name
	/// The fortress member key of the dwarf it follows, or null.
	var/follow_key
	var/last_grazed = 0
	/// The spot it guards, as "x,y,z,storey", or null.
	var/guard_spot
	/// The rest of its way to somewhere on another storey: turfs, one step each.
	var/tmp/list/walk_way
	var/tmp/next_way_time = 0
	/// What walk_after() last sent it after.
	var/tmp/datum/weakref/walks_after

/// TRUE when A can be kept in a pasture or follow a dwarf: alive, unplayed, and
/// tame or not hostile.
/proc/husbandry_keeps(mob/living/simple_animal/A)
	if(!istype(A) || A.stat == DEAD || A.ckey)
		return FALSE
	return A.tame || !istype(A, /mob/living/simple_animal/hostile)

/// Animal kind to count for the animals kept in pasture S.
/datum/fortress_state/proc/pasture_animal_counts(datum/stockpile/S)
	. = list()
	for(var/mob/living/simple_animal/A in GLOB.mob_living_list)
		if(A.pasture_name == S.name && A.stat != DEAD)
			.[A.name] = (.[A.name] || 0) + 1

/// The pasture called name, or null.
/datum/fortress_state/proc/pasture_named(name)
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind == FORTRESS_PASTURE && S.name == name)
			return S
	return null

/// Puts the keepable animals near user in pasture S (or out of any, when S is null). Returns how many.
/datum/fortress_state/proc/pasture_animals_near(mob/user, datum/stockpile/S)
	. = 0
	for(var/mob/living/simple_animal/A in range(ANIMAL_NEAR_RANGE, user))
		if(!husbandry_keeps(A) || !same_storey(A, user))
			continue
		animal_stop_following(A)
		A.pasture_name = S?.name
		.++

/// Every half minute: strays walk back to their pasture, and grazers eat. Companions and guards see to themselves (Life()).
/datum/fortress_state/proc/check_animals()
	for(var/mob/living/simple_animal/A in GLOB.mob_living_list)
		if(A.stat == DEAD || A.ckey || (!A.pasture_name && !A.follow_key))
			continue
		if(A.pulledby || A.buckled || A.has_buckled_mobs())
			continue
		if(A.follow_key)
			animal_follow(A)
		else
			animal_pasture(A)
		CHECK_TICK

/// Every Life(): a companion keeps up with its owner, and a guard goes back to its spot.
/mob/living/simple_animal/proc/husbandry_life()
	if(stat != CONSCIOUS || ckey || !(follow_key || guard_spot) || pulledby || buckled || has_buckled_mobs())
		return
	if(follow_key)
		GLOB.fortress?.animal_follow(src)
	else
		animal_guard(src)

/// The dwarf A follows, wherever they are, or null when they are dead or gone.
/proc/animal_owner(mob/living/simple_animal/A)
	RETURN_TYPE(/mob/living/carbon/human)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && fortress_member_key(H) == A.follow_key)
			return H
	return null

/datum/fortress_state/proc/animal_follow(mob/living/simple_animal/A)
	var/mob/living/carbon/human/H = animal_owner(A)
	if(!H)
		// The dwarf is gone: it stays about where it is.
		A.stop_automated_movement = initial(A.stop_automated_movement)
		return
	if(A.is_occupied())
		return
	// Its own wandering would end the walk after a step or two.
	A.stop_automated_movement = TRUE
	A.walk_after(H, storey_of(H), 2, A.follow_lag(H))

/// TRUE while it has better to do than follow or keep guard.
/mob/living/simple_animal/proc/is_occupied()
	return FALSE

/mob/living/simple_animal/hostile/is_occupied()
	return !!target

/// How long a step takes it on the way after owner, in tenths of a second.
/mob/living/simple_animal/proc/follow_lag(mob/living/owner)
	return 3

/// The same for an animal on fast legs: it keeps up with a rider, and hurries when it has fallen behind.
/mob/living/simple_animal/proc/fast_follow_lag(mob/living/owner)
	if(owner.ridden_horse())
		return 1.5
	return get_dist(src, owner) > 4 ? 2 : 3

// One that goes after its owner pushes doors and gates open on the way, unless they are locked.
/mob/living/simple_animal/Bump(atom/A)
	if(follow_key && !ckey && !has_buckled_mobs() && (istype(A, /obj/structure/mineral_door) || istype(A, /obj/structure/gate)))
		dwarf_ai_open_doors(src, A.loc == loc ? get_step(src, dir) : A.loc, storey_of(src))
	return ..()

/// Goes to goal on goal_storey, up to near tiles from it, a step every lag tenths of a second. On its own storey it just
/// walks up to it. Another one it reaches over stairs, never by a ladder.
/mob/living/simple_animal/proc/walk_after(atom/goal, goal_storey, near, lag)
	var/turf/there = get_turf(goal)
	if(!there || there.z != z || !isturf(loc))
		return FALSE
	if(storey_of(src) == goal_storey)
		if(get_dist(src, there) <= near)
			walk_way = null
			return TRUE
		if(!length(walk_way) && (!walk_lag || walks_after?.resolve() != goal))
			walks_after = WEAKREF(goal)
			set_off_to(goal, near, lag)
		return TRUE
	if(length(walk_way))
		return TRUE
	if(world.time < next_way_time)
		return FALSE
	stop_walking()
	next_way_time = world.time + ANIMAL_WAY_TIME
	var/list/way = dwarf_ai_path(src, there, near, goal_storey)
	for(var/step in way)
		if(!isturf(step)) // a ladder
			return FALSE
	if(!length(way))
		return FALSE
	walk_way = way
	walk_way_step(lag)
	return TRUE

/// Takes the next step of its way over the stairs.
/mob/living/simple_animal/proc/walk_way_step(lag)
	if(!length(walk_way) || stat != CONSCIOUS || pulledby || has_buckled_mobs() || is_occupied())
		walk_way = null
		return
	var/turf/next = walk_way[1]
	dwarf_ai_open_doors(src, next, storey_step_target(src, loc, next))
	if(get_dist(src, next) > 1 || !Move(next, get_dir(src, next), DELAY_TO_GLIDE_SIZE(lag)) || loc != next)
		walk_way = null // somebody is in the way, or a door is shut
		return
	walk_way?.Cut(1, 2)
	if(length(walk_way))
		addtimer(CALLBACK(src, PROC_REF(walk_way_step), lag), lag)

/// A follows nobody and guards nothing any more.
/proc/animal_stop_following(mob/living/simple_animal/A)
	if(!A.follow_key && !A.guard_spot)
		return
	A.guard_spot = null
	A.follow_key = null
	A.walk_way = null
	A.stop_automated_movement = initial(A.stop_automated_movement)
	A.stop_walking()

// ---- guards ----

/// A guards the tile user stands on.
/proc/animal_set_guard(mob/living/simple_animal/A, mob/living/user)
	var/turf/T = get_turf(user)
	if(!T)
		return FALSE
	animal_stop_following(A)
	A.pasture_name = null
	A.guard_spot = "[T.x],[T.y],[T.z],[storey_of(user)]"
	animal_guard(A)
	return TRUE

/// Where A keeps guard: list(turf, storey), or null.
/proc/animal_guard_place(mob/living/simple_animal/A)
	var/list/spot = splittext(A.guard_spot, ",")
	if(length(spot) != 4)
		return null
	var/turf/T = locate(text2num(spot[1]), text2num(spot[2]), text2num(spot[3]))
	return T ? list(T, text2num(spot[4])) : null

/// A goes back to the spot it guards.
/proc/animal_guard(mob/living/simple_animal/A)
	var/list/place = animal_guard_place(A)
	if(!place)
		A.guard_spot = null
		A.stop_automated_movement = initial(A.stop_automated_movement)
		return
	if(A.is_occupied())
		return
	A.stop_automated_movement = TRUE
	A.walk_after(place[1], place[2], 0, 3)

// ---- pastures ----

/datum/fortress_state/proc/animal_pasture(mob/living/simple_animal/A)
	var/datum/stockpile/S = pasture_named(A.pasture_name)
	if(!S)
		A.pasture_name = null
		A.stop_automated_movement = initial(A.stop_automated_movement)
		return
	var/turf/T = get_turf(A)
	if(!S.contains(T, storey_of(A)))
		if(T?.z == S.z && storey_of(A) == S.storey)
			A.stop_automated_movement = TRUE
			A.set_off_to(locate(round((S.x1 + S.x2) / 2), round((S.y1 + S.y2) / 2), S.z), 0, 4)
		return
	A.stop_automated_movement = initial(A.stop_automated_movement)
	A.stop_walking()
	if(world.time < A.last_grazed + PASTURE_GRAZE_TIME)
		return
	if(A.livestock && !A.fed && !A.young && animal_scraps(A, S))
		return
	var/animal_storey = storey_of(A)
	var/on_grass = FALSE
	if(!animal_storey)
		on_grass = istype(T, /turf/open/floor/dirt/grass)
	else if(!STOREY_IS_ROCK(animal_storey))
		var/obj/structure/storey/floor/F = storey_piece_at(T, animal_storey, /obj/structure/storey/floor)
		on_grass = F?.is_grassy()
	if(!on_grass)
		return
	A.last_grazed = world.time
	animal_graze(A)

/// A looks for something to eat on the ground of its pasture S and goes to it. Returns TRUE when there is something.
/proc/animal_scraps(mob/living/simple_animal/A, datum/stockpile/S)
	var/obj/item/best
	var/nearest = INFINITY
	for(var/obj/item/I in range(PASTURE_SCRAP_RANGE, A))
		var/distance = get_dist(A, I)
		if(distance >= nearest || !isturf(I.loc) || !same_storey(A, I) || !S.contains(I.loc, S.storey) || !A.livestock_eats(I))
			continue
		best = I
		nearest = distance
	if(!best)
		return FALSE
	A.last_grazed = world.time
	if(nearest <= 1)
		A.face_atom(best)
		A.creature_plays("idle")
		A.livestock_eat(best)
	else
		A.stop_automated_movement = TRUE
		A.set_off_to(best, 1, 4)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(animal_reach_scraps), A, best), nearest * 5 + 5)
	return TRUE

/// A has had time to get to I, and eats it if it is there.
/proc/animal_reach_scraps(mob/living/simple_animal/A, obj/item/I)
	if(QDELETED(A))
		return
	A.stop_walking()
	A.stop_automated_movement = initial(A.stop_automated_movement)
	if(QDELETED(I) || !isturf(I.loc) || !within_reach(A, I, 1))
		return
	A.face_atom(I)
	A.creature_plays("idle")
	A.livestock_eat(I)

/// A grazing animal eats its fill.
/proc/animal_graze(mob/living/simple_animal/A)
	A.graze()

/mob/living/simple_animal/proc/graze()
	return

/mob/living/simple_animal/goat/graze()
	fed = TRUE

/mob/living/simple_animal/sheep/graze()
	fed = TRUE

/mob/living/simple_animal/chicken/graze()
	food += 20

/mob/living/simple_animal/livestock/cattle/graze()
	fed = TRUE

/mob/living/simple_animal/livestock/horse/graze()
	fed = TRUE

// ---- the page in the Fortress window --------------------------------------------

/// TRUE when user is close enough to A to drive it or call it.
/proc/husbandry_near(mob/user, mob/living/simple_animal/A)
	return husbandry_keeps(A) && A.z == user.z && get_dist(A, user) <= ANIMAL_NEAR_RANGE && same_storey(A, user)

/// The name of the dwarf A follows, or null.
/proc/animal_followed_name(mob/living/simple_animal/A)
	var/mob/living/dwarf = A.follow_key ? GLOB.fortress.dwarf_by_key(A.follow_key) : null
	return dwarf?.real_name

/datum/fortress_page/animals
	id = "animals"

/datum/fortress_page/animals/page_data(datum/fortress_window/window, mob/living/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/key = fortress_member_key(user)
	var/list/near = list()
	var/list/following = list()
	for(var/mob/living/simple_animal/A in GLOB.mob_living_list)
		var/beside = husbandry_near(user, A)
		if(!beside && (A.stat == DEAD || A.follow_key != key))
			continue
		var/list/entry = list(
			"ref" = REF(A),
			"name" = A.name,
			"tame" = !!A.tame,
			"near" = beside,
			"pasture" = A.pasture_name,
			"follows" = animal_followed_name(A),
			"mine" = A.follow_key == key,
			"where" = squad_direction_text(user, get_turf(A), storey_of(A)),
			"guards" = !!A.guard_spot,
			"dog" = null,
		)
		var/mob/living/simple_animal/hostile/dog/dog = A
		if(istype(dog) && !dog.young)
			entry["dog"] = list("war" = dog.war_trained, "asked" = dog.train_asked)
		if(A.follow_key == key)
			following += list(entry)
		else
			near += list(entry)
	var/list/pastures = list()
	for(var/datum/stockpile/S as anything in fort.stockpiles)
		if(S.kind != FORTRESS_PASTURE)
			continue
		var/list/held = fort.pasture_animal_counts(S)
		var/list/counts = list()
		for(var/kind in held)
			counts += list(list("kind" = kind, "count" = held[kind]))
		pastures += list(list(
			"name" = S.name,
			"holds" = counts,
			"where" = squad_direction_text(user, locate(round((S.x1 + S.x2) / 2), round((S.y1 + S.y2) / 2), S.z), S.storey),
		))
	return list("near" = near, "following" = following, "pastures" = pastures)

/datum/fortress_page/animals/page_act(datum/fortress_window/window, mob/living/carbon/human/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	var/datum/fortress_state/fort = GLOB.fortress
	if(action == "pasture_all")
		var/datum/stockpile/pasture = istext(params["pasture"]) ? fort.pasture_named(params["pasture"]) : null
		if(params["pasture"] && !pasture)
			return FALSE
		var/count = fort.pasture_animals_near(user, pasture)
		if(!count)
			window.tell(user, "No animals near you will go.", FALSE)
			return FALSE
		window.tell(user, pasture ? "You drive [count] animal\s to the [pasture.name] pasture." : "[count] animal\s may roam.")
		return TRUE
	var/mob/living/simple_animal/A = istext(params["ref"]) ? (locate(params["ref"]) in GLOB.mob_living_list) : null
	if(!istype(A))
		return FALSE
	switch(action)
		if("animal_stay") // called from afar too, as nobody else can tell it to
			if(A.follow_key != fortress_member_key(user))
				return FALSE
			animal_stop_following(A)
			window.tell(user, "[A] stays where it is.")
			return TRUE
		if("animal_follow")
			if(!A.tame || !husbandry_near(user, A))
				return FALSE
			if(GLOB.adventure && !A.party_animal)
				window.tell(user, "[A] belongs to somebody here.", FALSE)
				return FALSE
			animal_stop_following(A)
			A.follow_key = fortress_member_key(user)
			A.pasture_name = null
			fort.animal_follow(A)
			window.tell(user, "[A] follows you now.")
			return TRUE
		if("animal_pasture")
			if(!husbandry_near(user, A))
				return FALSE
			var/datum/stockpile/pasture = istext(params["pasture"]) ? fort.pasture_named(params["pasture"]) : null
			if(params["pasture"] && !pasture)
				return FALSE
			animal_stop_following(A)
			A.pasture_name = pasture?.name
			window.tell(user, pasture ? "You drive [A] to the [pasture.name] pasture." : "[A] may roam.")
			return TRUE
	var/mob/living/simple_animal/hostile/dog/dog = A
	if(!istype(dog) || dog.young || !dog.tame || !husbandry_near(user, dog))
		return FALSE
	if(GLOB.adventure && !dog.party_animal)
		window.tell(user, "[dog] belongs to somebody here.", FALSE)
		return FALSE
	switch(action)
		if("animal_guard")
			animal_set_guard(dog, user)
			window.tell(user, "[dog] guards this spot now.")
			return TRUE
		if("animal_train")
			var/refusal = dog.training_refusal(user)
			if(refusal)
				window.tell(user, refusal, FALSE)
				return FALSE
			INVOKE_ASYNC(dog, TYPE_PROC_REF(/mob/living/simple_animal/hostile/dog, train_for_war), user)
			return TRUE
		if("animal_have_trained")
			if(dog.war_trained)
				return FALSE
			dog.train_asked = !dog.train_asked
			window.tell(user, dog.train_asked ? "The next one with time for the farm trains [dog] for war." : "[dog] is left as it is.")
			return TRUE
	return FALSE

/mob/living/carbon/human/verb/fortress_animals()
	set name = "Animals"
	set category = "Fortress"
	set desc = "Keep the animals near you in a pasture, have a tame one follow you, or have a dog trained."
	open_fortress_window(src, "animals")

#undef PASTURE_GRAZE_TIME
#undef ANIMAL_NEAR_RANGE
#undef PASTURE_SCRAP_RANGE
#undef ANIMAL_WAY_TIME

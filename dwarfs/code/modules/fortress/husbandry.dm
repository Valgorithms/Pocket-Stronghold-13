// Animal husbandry (Fortress Mode), after Dwarf Fortress's pastures and war animals.
//
// - Pastures: a stockpile of kind FORTRESS_PASTURE (Stockpiles, IC tab). Animals
//   (Animals, IC tab: "Pasture the animals near me") stay in their pasture: one
//   that strays is walked back. Goats, sheep and chickens on grass in their pasture graze
//   and are fed, so they breed and lay without hand feeding.
// - Companions: a dwarf can have a tame animal (bred here, or tamed from a cage trap)
//   follow them, and tell it to stay. Tame hostile animals fight for the fortress.
// - Fertile eggs hatch only lying on the ground (ingredients.dm hatch()).
//
// Pasture and companion are vars on the animal, so they are saved with it.

#define PASTURE_GRAZE_TIME (2 MINUTES)
#define ANIMAL_NEAR_RANGE 3

/mob/living/simple_animal
	/// The name of the pasture this animal is kept in, or null.
	var/pasture_name
	/// The fortress member key of the dwarf it follows, or null.
	var/follow_key
	var/last_grazed = 0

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

/// Every half minute: strays walk back to their pasture, grazers eat, companions follow.
/datum/fortress_state/proc/check_animals()
	for(var/mob/living/simple_animal/A in GLOB.mob_living_list)
		if(A.stat == DEAD || A.ckey || (!A.pasture_name && !A.follow_key))
			continue
		if(A.pulledby || A.buckled)
			continue
		if(A.follow_key)
			animal_follow(A)
		else
			animal_pasture(A)
		CHECK_TICK

/datum/fortress_state/proc/animal_follow(mob/living/simple_animal/A)
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(fortress_member_key(H) != A.follow_key)
			continue
		if(H.stat == DEAD)
			break
		// Its own wandering would end the walk after a step or two.
		A.stop_automated_movement = TRUE
		if(H.z == A.z && same_storey(A, H) && get_dist(A, H) > 2)
			walk_to(A, H, 2, 3)
		return
	// The dwarf is gone: it stays about where it is.
	A.stop_automated_movement = initial(A.stop_automated_movement)

/// A follows nobody any more.
/proc/animal_stop_following(mob/living/simple_animal/A)
	if(!A.follow_key)
		return
	A.follow_key = null
	A.stop_automated_movement = initial(A.stop_automated_movement)
	walk(A, 0)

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
			walk_to(A, locate(round((S.x1 + S.x2) / 2), round((S.y1 + S.y2) / 2), S.z), 0, 4)
		return
	A.stop_automated_movement = initial(A.stop_automated_movement)
	walk(A, 0)
	var/animal_storey = storey_of(A)
	var/on_grass = FALSE
	if(!animal_storey)
		on_grass = istype(T, /turf/open/floor/dirt/grass)
	else if(!STOREY_IS_ROCK(animal_storey))
		var/turf/open/floor/dirt/grass/grass = /turf/open/floor/dirt/grass
		var/obj/structure/storey/floor/F = storey_piece_at(T, animal_storey, /obj/structure/storey/floor)
		on_grass = F && F.icon == initial(grass.icon) && (F.icon_state == initial(grass.icon_state) || F.icon_state == "snow-0")
	if(world.time < A.last_grazed + PASTURE_GRAZE_TIME || !on_grass)
		return
	A.last_grazed = world.time
	animal_graze(A)

/// A grazing animal eats its fill.
/proc/animal_graze(mob/living/simple_animal/A)
	if(istype(A, /mob/living/simple_animal/goat))
		var/mob/living/simple_animal/goat/G = A
		G.fed = TRUE
	else if(istype(A, /mob/living/simple_animal/chicken))
		var/mob/living/simple_animal/chicken/C = A
		C.food += 20
	else if(istype(A, /mob/living/simple_animal/sheep))
		var/mob/living/simple_animal/sheep/S = A
		S.fed = TRUE

// ---- companions -----------------------------------------------------------------

/mob/living/carbon/human/verb/fortress_animals()
	set name = "Animals"
	set category = "IC"
	set desc = "Keep the animals near you in a pasture, or have a tame one follow you."
	var/datum/fortress_state/fort = GLOB.fortress
	var/choice = tgui_input_list(src, "Animals", "Animals", list("Pasture the animals near me", "Let the animals near me roam", "Have a tame animal follow me", "Tell my animals to stay"))
	switch(choice)
		if("Pasture the animals near me")
			var/list/pastures = list()
			for(var/datum/stockpile/S as anything in fort.stockpiles)
				if(S.kind == FORTRESS_PASTURE)
					pastures[S.name] = S
			if(!length(pastures))
				to_chat(src, span_warning("The fortress has no pasture. Mark one out in Stockpiles."))
				return
			var/name = tgui_input_list(src, "Which pasture?", "Animals", pastures)
			if(!name || QDELETED(src) || stat != CONSCIOUS)
				return
			var/datum/stockpile/target = fort.pasture_named(name)
			if(!target)
				return
			var/count = fort.pasture_animals_near(src, target)
			to_chat(src, count ? span_notice("You drive [count] animal\s to the [name] pasture.") : span_warning("No animals near you will go."))
		if("Let the animals near me roam")
			if(QDELETED(src) || stat != CONSCIOUS)
				return
			var/count = fort.pasture_animals_near(src, null)
			to_chat(src, span_notice("[count] animal\s may roam."))
		if("Have a tame animal follow me")
			var/list/choices = list()
			for(var/mob/living/simple_animal/A in range(ANIMAL_NEAR_RANGE, src))
				if(A.tame && husbandry_keeps(A) && same_storey(A, src))
					choices["[A.name] ([REF(A)])"] = A
			if(!length(choices))
				to_chat(src, span_warning("No tame animal is near you."))
				return
			var/pick = tgui_input_list(src, "Which animal?", "Animals", choices)
			var/mob/living/simple_animal/A = choices[pick]
			if(QDELETED(src) || stat != CONSCIOUS || QDELETED(A) || !A.tame || !husbandry_keeps(A) || z != A.z || get_dist(A, src) > ANIMAL_NEAR_RANGE || !same_storey(A, src))
				return
			A.follow_key = fortress_member_key(src)
			A.pasture_name = null
			fort.animal_follow(A)
			to_chat(src, span_notice("[A] follows you now."))
		if("Tell my animals to stay")
			if(QDELETED(src) || stat != CONSCIOUS)
				return
			var/key = fortress_member_key(src)
			var/count = 0
			for(var/mob/living/simple_animal/A in GLOB.mob_living_list)
				if(A.follow_key == key)
					animal_stop_following(A)
					count++
			to_chat(src, span_notice("[count] animal\s stay where they are."))

#undef PASTURE_GRAZE_TIME
#undef ANIMAL_NEAR_RANGE

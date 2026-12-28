// Animal husbandry (Fortress Mode), after Dwarf Fortress's pastures and war animals.
//
// - Pastures: a stockpile of kind FORTRESS_PASTURE, marked out on the Fortress window's
//   Plan. Animals sent there on its Animals page stay in their pasture: one that strays
//   is walked back. Goats, sheep and chickens on grass in their pasture graze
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
			A.set_off_to(H, 2, 3)
		return
	// The dwarf is gone: it stays about where it is.
	A.stop_automated_movement = initial(A.stop_automated_movement)

/// A follows nobody any more.
/proc/animal_stop_following(mob/living/simple_animal/A)
	if(!A.follow_key)
		return
	A.follow_key = null
	A.stop_automated_movement = initial(A.stop_automated_movement)
	A.stop_walking()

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
		)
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
	return FALSE

/mob/living/carbon/human/verb/fortress_animals()
	set name = "Animals"
	set category = "Fortress"
	set desc = "Keep the animals near you in a pasture, or have a tame one follow you."
	open_fortress_window(src, "animals")

#undef PASTURE_GRAZE_TIME
#undef ANIMAL_NEAR_RANGE

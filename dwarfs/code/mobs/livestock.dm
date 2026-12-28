// Livestock: what dogs, cattle, pigs and horses have in common.
//
// - Every kind has a /datum/livestock: its coats, the names and pictures of a female, a male and a young one, how
//   many it bears, how long it carries them and how long they take to grow up.
// - A female that has eaten and has a male of her kind near carries young for a while, as long as there are not too
//   many of them about already. Young take the coat of either parent, and stay in their mother's pasture.
// - They go at two paces: "[icon_state]" while they walk and "[icon_state]_run" while they are in a hurry. Both have a
//   movement state, drawn by tools/sprites/create_working_animals.py.
// - Goats and cows are milked alike.

/// This many of a kind within LIVESTOCK_RANGE of each other, and no more are born.
#define LIVESTOCK_MOST 10
#define LIVESTOCK_RANGE 15
/// How near a male has to be.
#define LIVESTOCK_COURT_RANGE 7
#define LIVESTOCK_COURT_TIME (20 SECONDS)
/// Steps closer together than this are taken at a run.
#define LIVESTOCK_RUN_WAIT 2.6
#define MILK_TIME (6 SECONDS)

/datum/livestock
	var/list/coats
	/// The names of a female, a male and a young one.
	var/list/names
	/// What their pictures are called before the coat.
	var/list/looks
	/// What is born, and what it grows into.
	var/little
	var/adult
	var/least_born = 1
	var/most_born = 1
	/// Seconds a female carries her young, and seconds they take to grow up.
	var/carries = 600
	var/grows = 480

/// The one description of a kind of livestock.
/proc/livestock_kind(path)
	RETURN_TYPE(/datum/livestock)
	var/static/list/kinds = list()
	if(!path)
		return null
	if(!kinds[path])
		kinds[path] = new path
	return kinds[path]

/mob/living/simple_animal
	/// What it is bred as, a /datum/livestock path, or null.
	var/livestock = null
	/// One of the coats of its kind.
	var/coat = null
	/// Not grown up yet, and for how many seconds it has been growing.
	var/young = FALSE
	var/growth = 0
	/// It has eaten, so it can have young.
	var/fed = FALSE
	/// Seconds until it bears its young, or 0, and the coat of their father.
	var/expecting = 0
	var/sire_coat = null
	/// It can be milked now.
	var/milk = FALSE
	var/last_produced_milk = 0
	/// The least and the most milk it gives at a time, or 0 for an animal that gives none.
	var/milk_least = 0
	var/milk_most = 0

/// Gives a new animal its sex and coat, and shows them.
/mob/living/simple_animal/proc/livestock_setup(_gender, _coat)
	var/datum/livestock/kind = livestock_kind(livestock)
	if(!kind)
		return
	if(_gender == MALE || _gender == FEMALE)
		gender = _gender
	coat = (_coat in kind.coats) ? _coat : pick(kind.coats)
	last_produced_milk = world.time
	livestock_look()

/// Names and pictures it by its sex, age and coat.
/mob/living/simple_animal/proc/livestock_look()
	var/datum/livestock/kind = livestock_kind(livestock)
	if(!kind)
		return
	if(!(coat in kind.coats)) // from a save that knew other coats
		coat = kind.coats[1]
	var/which = young ? 3 : gender == MALE ? 2 : 1
	name = livestock_name(kind.names[which])
	real_name = name
	icon_living = "[kind.looks[which]]_[coat]"
	icon_dead = "[icon_living]_dead"
	icon_state = stat == DEAD ? icon_dead : icon_living

/mob/living/simple_animal/proc/livestock_name(usual)
	return usual

/// Those of its kind within LIVESTOCK_RANGE of it, itself too.
/mob/living/simple_animal/proc/livestock_near()
	. = list()
	for(var/mob/living/simple_animal/other in range(LIVESTOCK_RANGE, src))
		if(other.livestock == livestock && other.stat != DEAD && same_storey(src, other))
			. += other

/// Every Life(): young ones grow, mothers bear, and those that have eaten court.
/mob/living/simple_animal/proc/livestock_life(delta_time)
	var/datum/livestock/kind = livestock_kind(livestock)
	if(!kind || stat == DEAD)
		return
	if(young)
		growth += delta_time
		if(growth >= kind.grows)
			livestock_grow_up()
		return
	if(milk_most)
		milk_life()
	if(expecting > 0)
		expecting = max(expecting - delta_time, 0.1)
		if(expecting <= 0.1)
			livestock_bear()
	else
		livestock_court()

/// A female that has eaten finds a male. Returns TRUE when she is with young.
/mob/living/simple_animal/proc/livestock_court()
	if(gender != FEMALE || !fed || expecting || stat || world.time < next_scan_time)
		return FALSE
	next_scan_time = world.time + LIVESTOCK_COURT_TIME
	var/list/near = livestock_near()
	if(length(near) >= LIVESTOCK_MOST)
		return FALSE
	for(var/mob/living/simple_animal/other as anything in near)
		if(other.gender != MALE || other.young || other.stat || get_dist(src, other) > LIVESTOCK_COURT_RANGE)
			continue
		var/datum/livestock/kind = livestock_kind(livestock)
		expecting = kind.carries
		sire_coat = other.coat
		fed = FALSE
		return TRUE
	return FALSE

/// Her time has come. Returns the young, or null while there is no room for them.
/mob/living/simple_animal/proc/livestock_bear()
	if(!isturf(loc))
		return null
	var/datum/livestock/kind = livestock_kind(livestock)
	var/room = LIVESTOCK_MOST + kind.most_born - length(livestock_near())
	. = list()
	for(var/i in 1 to min(rand(kind.least_born, kind.most_born), room))
		var/mob/living/simple_animal/little = new kind.little(loc, null, prob(50) && sire_coat ? sire_coat : coat)
		livestock_hand_down(little)
		if(!party_animal)
			little.follow_key = null
		. += little
	expecting = 0
	sire_coat = null
	if(length(.))
		visible_message(span_notice("[src] bears [length(.) == 1 ? "a [kind.names[3]]" : "[length(.)] [kind.names[3]]s"]."))

/// Another animal takes its place in the fortress: its owner, pasture, side and storey.
/mob/living/simple_animal/proc/livestock_hand_down(mob/living/simple_animal/other)
	other.tame = tame
	other.pasture_name = pasture_name
	other.follow_key = follow_key
	other.party_animal = party_animal
	other.faction = faction.Copy()
	if(storey_of(src))
		other.set_storey(storey_of(src))

/mob/living/simple_animal/proc/livestock_grow_up()
	if(!isturf(loc) || ckey)
		return null
	var/datum/livestock/kind = livestock_kind(livestock)
	var/mob/living/simple_animal/grown = new kind.adult(loc, gender, coat)
	livestock_hand_down(grown)
	grown.setDir(dir)
	. = grown
	qdel(src)

/// What it eats from the hand, or off the ground.
/mob/living/simple_animal/proc/livestock_eats(obj/item/I)
	return FALSE

/// It eats I. user is who holds it out, or null when it found I by itself.
/mob/living/simple_animal/proc/livestock_eat(obj/item/I, mob/user)
	if(QDELETED(I) || stat == DEAD || !livestock_eats(I))
		return FALSE
	if(user)
		to_chat(user, span_notice("You feed [I] to [src]."))
	else
		visible_message(span_notice("[src] eats [I]."), vision_distance = 4)
	playsound(src, 'sound/items/eatfood.ogg', rand(10, 40), TRUE)
	qdel(I)
	fed = TRUE
	return TRUE

/// What examining it tells besides.
/mob/living/simple_animal/proc/livestock_told()
	. = list()
	var/datum/livestock/kind = livestock_kind(livestock)
	if(!kind || stat == DEAD)
		return
	if(young)
		. += "It is still growing up."
	else if(expecting)
		. += "She is going to have young."

// ---- pace ----

/// Shows the pace it goes at, a step every wait tenths of a second.
/mob/living/simple_animal/proc/show_pace(wait)
	if(!livestock || stat == DEAD)
		return FALSE
	var/going = wait <= LIVESTOCK_RUN_WAIT ? "[icon_living]_run" : icon_living
	if(icon_state == going)
		return FALSE
	icon_state = going
	return TRUE

// ---- milk ----

/mob/living/simple_animal/proc/milk_life()
	if(gender == FEMALE && !milk && !young && DT_PROB(1, (world.time - last_produced_milk) / 10))
		milk = TRUE

/// Why user can't milk it into I now, or null.
/mob/living/simple_animal/proc/milk_refusal(obj/item/I)
	if(gender != FEMALE)
		return "What are you trying to milk?"
	if(young)
		return "[src] can't produce milk yet!"
	if(!milk)
		return "[src] doesn't have any milk yet!"
	if(!I?.reagents || I.reagents.total_volume >= I.reagents.maximum_volume)
		return "[I] is full."
	return null

/// user milks it into I. Returns TRUE when there was milk.
/mob/living/simple_animal/proc/milk_into(mob/user, obj/item/I)
	var/refusal = milk_refusal(I)
	if(refusal)
		to_chat(user, span_warning(refusal))
		return FALSE
	to_chat(user, span_notice("You start milking [src]..."))
	user.limb_work_as("milk")
	if(!do_after(user, MILK_TIME, src))
		return FALSE
	if(QDELETED(src) || QDELETED(user) || QDELETED(I) || stat == DEAD || milk_refusal(I) || (I.loc != user && !user.Adjacent(I)))
		return FALSE
	I.reagents.add_reagent(/datum/reagent/consumable/milk, rand(milk_least, milk_most))
	I.update_appearance()
	milk = FALSE
	last_produced_milk = world.time
	to_chat(user, span_notice("You milk [src]."))
	user.adjust_experience(/datum/skill/farming, 4)
	playsound(src, 'dwarfs/sounds/mobs/goat/milk_short.ogg', rand(20, 50), TRUE)
	return TRUE

// ---- the ones that harm nobody: cattle, pigs and horses ----

/mob/living/simple_animal/livestock
	name = "animal"
	icon = 'dwarfs/icons/mob/big_animals.dmi'
	pixel_x = -16
	base_pixel_x = -16
	mob_size = MOB_SIZE_LARGE
	mob_biotypes = MOB_ORGANIC|MOB_BEAST
	minbodytemp = 200
	maxbodytemp = 400
	turns_per_move = 4
	footstep_type = FOOTSTEP_MOB_SHOE
	response_help_continuous = "pats"
	response_help_simple = "pat"
	response_harm_continuous = "hits"
	response_harm_simple = "hit"
	deathsound = 'dwarfs/sounds/mobs/goat/death.wav'

/mob/living/simple_animal/livestock/Initialize(mapload, _gender, _coat)
	. = ..()
	livestock_setup(_gender, _coat)

/mob/living/simple_animal/livestock/world_save_loaded()
	. = ..()
	livestock_look()

/mob/living/simple_animal/livestock/Life(delta_time = SSMOBS_DT, times_fired)
	. = ..()
	livestock_life(delta_time)

/mob/living/simple_animal/livestock/examine(mob/user)
	. = ..()
	for(var/line in livestock_told())
		. += "<br>[line]"

/mob/living/simple_animal/livestock/attackby(obj/item/I, mob/user, params)
	if(stat != DEAD && user.a_intent != INTENT_HARM)
		if(livestock_eats(I))
			livestock_eat(I, user)
			return TRUE
		if(milk_most && I.is_refillable())
			milk_into(user, I)
			return TRUE
	return ..()

/// Grain, roots, greens and fruit.
/mob/living/simple_animal/livestock/livestock_eats(obj/item/I)
	var/obj/item/growable/crop = I
	return istype(crop) && !istype(crop, /obj/item/growable/seeds) && ((crop.food_flags & GRAIN) || (crop.foodtypes & (GRAIN|VEGETABLES|FRUIT)))

#undef LIVESTOCK_MOST
#undef LIVESTOCK_RANGE
#undef LIVESTOCK_COURT_RANGE
#undef LIVESTOCK_COURT_TIME
#undef LIVESTOCK_RUN_WAIT
#undef MILK_TIME

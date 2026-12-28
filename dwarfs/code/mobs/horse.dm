// Horses, after Dwarf Fortress: ridden with or without a saddle (modules/riding/riding.dm), or loaded with pack bags and
// led. They graze in their pasture like cattle.
//
// A saddle or pack bags are things in the horse's contents, so they are saved with it and fall off when it dies.

/datum/livestock/horse
	coats = list("bay", "black", "dun", "grey")
	names = list("mare", "stallion", "foal")
	looks = list("horse", "horse", "foal")
	little = /mob/living/simple_animal/livestock/horse/foal
	adult = /mob/living/simple_animal/livestock/horse
	carries = 1500
	grows = 900

/mob/living/simple_animal/livestock/horse
	name = "horse"
	desc = "A sturdy hill horse, not tall, and sure of its feet."
	icon_state = "horse_bay"
	icon_living = "horse_bay"
	icon_dead = "horse_bay_dead"
	livestock = /datum/livestock/horse
	maxHealth = 120
	health = 120
	can_buckle = TRUE
	buckle_lying = 0
	butcher_results = list(/obj/item/food/meat/slab = list(5, 7), /obj/item/stack/sheet/tallow = list(1, 3), /obj/item/stack/sheet/bone = list(4, 6))
	hide_type = /obj/item/stack/sheet/animalhide/horse
	/// What is on its back, in its contents.
	var/tmp/obj/item/horse_saddle/saddle
	var/tmp/obj/item/storage/pack_bags/packs
	/// It stands still until then for whoever is on the way to mount it, and who that is.
	var/tmp/waits_until = 0
	var/tmp/datum/weakref/waits_for
	/// How long the step takes it that its rider has it take now, in tenths of a second.
	var/tmp/ride_wait = 0
	/// How many tiles it has galloped in one direction, and when it took the last of them.
	var/tmp/charge = 0
	var/tmp/charge_way = 0
	var/tmp/charged_at = 0

/mob/living/simple_animal/livestock/horse/Initialize(mapload, _gender, _coat)
	. = ..()
	AddElement(/datum/element/ridable, /datum/component/riding/creature/horse)

/mob/living/simple_animal/livestock/horse/Destroy()
	QDEL_NULL(saddle)
	QDEL_NULL(packs)
	return ..()

/mob/living/simple_animal/livestock/horse/world_save_loaded()
	. = ..()
	saddle = locate() in contents
	packs = locate() in contents
	// It may have been saved with a rider.
	layer = initial(layer)
	pixel_x = base_pixel_x
	pixel_y = base_pixel_y

/mob/living/simple_animal/livestock/horse/examine(mob/user)
	. = ..()
	if(saddle)
		. += "<br>It is saddled."
	else if(packs)
		. += "<br>It carries pack bags."

/mob/living/simple_animal/livestock/horse/follow_lag(mob/living/owner)
	return fast_follow_lag(owner)

/mob/living/simple_animal/livestock/horse/is_occupied()
	return world.time < waits_until

/mob/living/simple_animal/livestock/horse/show_pace(wait)
	. = ..()
	if(.)
		update_appearance(UPDATE_OVERLAYS)

/mob/living/simple_animal/livestock/horse/update_overlays()
	. = ..()
	if(stat == DEAD || young)
		return
	var/way = icon_state == icon_living ? "" : "_run"
	if(saddle)
		. += mutable_appearance(icon, "saddle[way]")
	if(packs)
		. += mutable_appearance(icon, "packs[way]")
	if(has_buckled_mobs())
		// Its head hides the rider's legs from ahead, and its rump from behind.
		. += mutable_appearance(icon, "[icon_living][way]_front", RIDER_FRONT_LAYER)

/mob/living/simple_animal/livestock/horse/death(gibbed)
	for(var/mob/living/rider in buckled_mobs)
		throw_rider(rider)
	unload()
	. = ..()
	cut_overlays()
	update_appearance()

// ---- what it carries ----

/mob/living/simple_animal/livestock/horse/attackby(obj/item/I, mob/user, params)
	if(stat != DEAD && user.a_intent != INTENT_HARM && (istype(I, /obj/item/horse_saddle) || istype(I, /obj/item/storage/pack_bags)))
		put_on(I, user)
		return TRUE
	return ..()

/// Why nothing can be put on its back, or null.
/mob/living/simple_animal/livestock/horse/proc/gear_refusal()
	if(young)
		return "[src] is too young to carry anything."
	if(!tame)
		return "[src] won't stand still for you."
	if(saddle)
		return "[src] has a saddle on already."
	if(packs)
		return "[src] has pack bags on already."
	if(has_buckled_mobs())
		return "Somebody is riding [src]."
	return null

/// user puts a saddle or pack bags on it. Returns TRUE when they are on.
/mob/living/simple_animal/livestock/horse/proc/put_on(obj/item/I, mob/user)
	var/refusal = gear_refusal()
	if(refusal)
		to_chat(user, span_warning(refusal))
		return FALSE
	user.limb_work_as("dress")
	if(!do_after(user, 2 SECONDS, src) || QDELETED(src) || QDELETED(I) || stat == DEAD || gear_refusal() || !user.is_holding(I))
		return FALSE
	if(!user.temporarilyRemoveItemFromInventory(I))
		return FALSE
	carry(I)
	to_chat(user, span_notice("You put [I] on [src]."))
	return TRUE

/// Puts a saddle or pack bags on its back at once.
/mob/living/simple_animal/livestock/horse/proc/carry(obj/item/I)
	I.forceMove(src)
	if(istype(I, /obj/item/horse_saddle))
		saddle = I
	else
		packs = I
	update_appearance(UPDATE_OVERLAYS)

/// Drops what is on its back beside it. Returns TRUE when there was something.
/mob/living/simple_animal/livestock/horse/proc/unload()
	var/turf/T = get_turf(src)
	for(var/obj/item/I in list(saddle, packs))
		I.forceMove(T)
		if(T && storey_of(src))
			I.set_storey(storey_of(src))
		. = TRUE
	saddle = null
	packs = null
	update_appearance(UPDATE_OVERLAYS)

/mob/living/simple_animal/livestock/horse/attack_hand(mob/living/carbon/human/M)
	if(packs && stat == CONSCIOUS && M.a_intent == INTENT_HELP)
		var/datum/component/storage/S = packs.GetComponent(/datum/component/storage/concrete)
		if(S)
			S.show_to(M)
			return TRUE
	return ..()

/mob/living/simple_animal/livestock/horse/verb/take_off_gear()
	set name = "Take Off Saddle or Bags"
	set category = null
	set src in oview(1)
	var/mob/living/user = usr
	if(!istype(user) || user.incapacitated() || !within_reach(user, src, 1))
		return
	if(has_buckled_mobs())
		to_chat(user, span_warning("Somebody is riding [src]."))
		return
	if(!saddle && !packs)
		to_chat(user, span_warning("[src] has nothing on its back."))
		return
	user.limb_work_as("dress")
	if(!do_after(user, 2 SECONDS, src) || QDELETED(src) || QDELETED(user) || has_buckled_mobs())
		return
	if(unload())
		to_chat(user, span_notice("You take the load off [src]."))

/obj/item/horse_saddle
	name = "saddle"
	desc = "Leather over a wooden tree, with stirrups. A rider falls off less with one, and a good rider goes faster."
	icon = 'dwarfs/icons/items/animal_gear.dmi'
	icon_state = "saddle"
	w_class = WEIGHT_CLASS_BULKY
	materials = /datum/material/leather

/obj/item/storage/pack_bags
	name = "pack bags"
	desc = "Two big bags on a strap, for the back of a horse."
	icon = 'dwarfs/icons/items/animal_gear.dmi'
	icon_state = "packs"
	w_class = WEIGHT_CLASS_BULKY

/obj/item/storage/pack_bags/PopulateContents()
	var/datum/component/storage/S = GetComponent(/datum/component/storage/concrete)
	S.max_items = 40
	S.max_combined_w_class = 160
	S.max_w_class = WEIGHT_CLASS_BULKY

// Full bags on the ground are opened there: they are too heavy to go into another bag.
/obj/item/storage/pack_bags/attack_hand(mob/user, list/modifiers)
	if(isturf(loc) && length(contents) && user.a_intent == INTENT_HELP)
		var/datum/component/storage/S = GetComponent(/datum/component/storage/concrete)
		S?.show_to(user)
		return TRUE
	return ..()

// ---- its young and its hide ----

/mob/living/simple_animal/livestock/horse/mare
	name = "mare"
	gender = FEMALE

/mob/living/simple_animal/livestock/horse/stallion
	name = "stallion"
	gender = MALE

/mob/living/simple_animal/livestock/horse/foal
	name = "foal"
	desc = "All legs. It will be a while before it carries anybody."
	icon_state = "foal_bay"
	icon_living = "foal_bay"
	icon_dead = "foal_bay_dead"
	young = TRUE
	can_buckle = FALSE
	maxHealth = 40
	health = 40
	butcher_results = list(/obj/item/food/meat/slab = list(1, 2), /obj/item/stack/sheet/tallow = list(0, 1), /obj/item/stack/sheet/bone = list(1, 2))

/obj/item/stack/sheet/animalhide/horse
	name = "horsehide"
	desc = "The hide of a horse, short-haired and tough."
	singular_name = "horsehide piece"
	icon = 'dwarfs/icons/items/animal_gear.dmi'
	icon_state = "hide_horse"
	leather_amount = 8
	damaged_type = /obj/item/stack/sheet/animalhide/horse/damaged

/obj/item/stack/sheet/animalhide/horse/damaged
	name = "torn horsehide"
	leather_amount = 4
	singular_name = "torn horsehide piece"

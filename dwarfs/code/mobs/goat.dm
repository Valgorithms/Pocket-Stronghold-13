#define MAX_GOATS_RANGE 15
#define MAX_GOATS_NEARBY 10

/mob/living/simple_animal/goat
	name = "goat"
	desc = "Common cattle used for their variety of produce."
	icon = 'dwarfs/icons/mob/animals.dmi'
	icon_state = "goat_brown_m"
	maxHealth = 50
	health = 50
	childtype = list(/mob/living/simple_animal/goat/baby)
	animal_species = /mob/living/simple_animal/goat
	butcher_results = list(/obj/item/food/meat/slab = list(2,3), /obj/item/stack/sheet/tallow = list(1,4), /obj/item/stack/sheet/bone = list(2, 4))
	deathsound = 'dwarfs/sounds/mobs/goat/death.wav'

	// Used for icon state: see ./Initialize
	var/color_txt = "brown"
	// Does it have a bag mounted
	var/bag = FALSE
	// UNUSED yet
	var/lantern = FALSE
	milk_least = 10
	milk_most = 30

/mob/living/simple_animal/goat/examine(mob/user)
	. = ..()
	. += "<br>It seems to be a [gender]."

/mob/living/simple_animal/goat/Initialize(mapload, _gender=null, _color=null)
	. = ..()
	gender = _gender ? _gender : pick(MALE, FEMALE)
	color_txt = _color ? _color : pick("brown", "blue")
	icon_dead = "goat_[color_txt]_[gender == MALE ? "m" : "f"]_dead"
	icon_state = "goat_[color_txt]_[gender == MALE ? "m" : "f"]"
	last_produced_milk = world.time
	hide_type = color_txt == "brown" ? /obj/item/stack/sheet/animalhide/goat : /obj/item/stack/sheet/animalhide/goat/blue

/mob/living/simple_animal/goat/death(gibbed)
	. = ..()
	if(bag)
		bag = FALSE // in case somehow it gets revived
		var/obj/item/I = locate(/obj/item/storage/goat) in contents
		if(I)
			var/turf/drop = get_turf(src)
			I.forceMove(drop)
			if(drop && storey_of(src))
				I.set_storey(storey_of(src))
		update_appearance()

/mob/living/simple_animal/goat/update_overlays()
	. = ..()
	if(bag)
		. += mutable_appearance(icon, "goat_bag_[gender == MALE ? "m" : "f"]")

/mob/living/simple_animal/goat/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/storage/goat))
		if(stat == DEAD || isstrictlytype(src, /mob/living/simple_animal/goat/baby))
			to_chat(user, span_warning("Cannot mount a bag on [src]!"))
			return
		if(bag)
			to_chat(user, span_warning("[src] already has a bag mounted!"))
			return
		if(I.loc == user && !user.temporarilyRemoveItemFromInventory(I))
			return
		to_chat(user, span_notice("You mount [I] onto [src]."))
		I.forceMove(src)
		bag = TRUE
		update_appearance()
	else if(isgrowable(I))
		var/obj/item/growable/G = I
		if(G.food_flags & GRAIN)
			to_chat(user, span_notice("You feed [src]."))
			playsound(src, 'sound/items/eatfood.ogg', rand(10,50), TRUE)
			qdel(G)
			fed = TRUE
	else if(I.is_refillable())
		if(stat == DEAD)
			return ..()
		milk_into(user, I)
	else
		. = ..()

/mob/living/simple_animal/goat/attack_hand(mob/living/carbon/human/M)
	if(bag && !stat && M.a_intent == INTENT_HELP)
		var/obj/item/I = locate(/obj/item/storage/goat) in contents
		var/datum/component/storage/S = I?.GetComponent(/datum/component/storage/concrete)
		if(S)
			S.show_to(M)
			return
	. = ..()

/mob/living/simple_animal/goat/m
/mob/living/simple_animal/goat/m/Initialize(mapload, _gender, _color)
	. = ..(mapload, MALE)
/mob/living/simple_animal/goat/f
/mob/living/simple_animal/goat/f/Initialize(mapload, _gender, _color)
	. = ..(mapload, FEMALE)


/mob/living/simple_animal/goat/baby
	name = "baby goat"
	icon_state = "goat_brown_baby"
	young = TRUE
	butcher_results = list(/obj/item/food/meat/slab = list(0,1), /obj/item/stack/sheet/tallow = list(0,1), /obj/item/stack/sheet/bone = list(0, 1))

/mob/living/simple_animal/goat/baby/Initialize(mapload)
	. = ..()
	icon_state = "goat_[color_txt]_baby"
	icon_dead = "goat_[color_txt]_baby_dead"
	addtimer(CALLBACK(src, PROC_REF(grow_up)), 4 MINUTES)

/mob/living/simple_animal/goat/baby/proc/grow_up()
	if(QDELETED(src) || stat == DEAD || !isturf(loc))
		return
	var/mob/living/simple_animal/goat/G = new(loc, gender, color_txt)
	if(storey_of(src))
		G.set_storey(storey_of(src))
	qdel(src)


/mob/living/simple_animal/goat/make_babies()
	if(!fed)
		return

	var/count = 0
	for(var/mob/living/simple_animal/goat/goat in range(MAX_GOATS_RANGE, src))
		if(!same_storey(src, goat))
			continue
		if(count > MAX_GOATS_NEARBY)
			return
		count++
	fed = FALSE
	. = ..()

/mob/living/simple_animal/goat/Life(delta_time, times_fired)
	. = ..()
	if(stat == DEAD)
		return
	make_babies()
	milk_life()
	if(prob(10))
		playsound(src, file("dwarfs/sounds/mobs/goat/goat[rand(1,4)].wav"), rand(20, 60), TRUE)

#undef MAX_GOATS_NEARBY
#undef MAX_GOATS_RANGE

// Sheep, after Dwarf Fortress: kept for their wool, which is cut with shears and grows again.
// They graze and breed like goats. The wool is spun and woven in tailoring/wool.dm.

#define MAX_SHEEP_RANGE 15
#define MAX_SHEEP_NEARBY 10
/// How long a fleece takes to grow, about half a year of the fortress.
#define SHEEP_WOOL_TIME (60 MINUTES)
/// How long shearing takes somebody who has never done it, before their skill.
#define SHEEP_SHEAR_TIME (6 SECONDS)

/mob/living/simple_animal/sheep
	name = "sheep"
	desc = "A stout hill sheep with a dark face, kept for its wool."
	icon = 'dwarfs/icons/mob/animals.dmi'
	icon_state = "sheep_f"
	maxHealth = 40
	health = 40
	childtype = list(/mob/living/simple_animal/sheep/lamb)
	animal_species = /mob/living/simple_animal/sheep
	butcher_results = list(/obj/item/food/meat/slab = list(2, 3), /obj/item/stack/sheet/tallow = list(1, 3), /obj/item/stack/sheet/bone = list(2, 4))
	hide_type = /obj/item/stack/sheet/animalhide/sheep
	deathsound = 'dwarfs/sounds/mobs/goat/death.wav'
	/// Has eaten, so it can have a lamb.
	var/fed = FALSE
	/// How long its fleece has been growing, up to SHEEP_WOOL_TIME.
	var/wool_age = SHEEP_WOOL_TIME

/mob/living/simple_animal/sheep/Initialize(mapload, _gender)
	. = ..()
	gender = _gender || pick(MALE, FEMALE)
	show_fleece()

/mob/living/simple_animal/sheep/examine(mob/user)
	. = ..()
	. += "<br>It is a [gender == MALE ? "ram" : "ewe"]. [is_woolly() ? "Its fleece can be cut with shears." : "Its fleece is still growing."]"

/// TRUE when it has a fleece to cut.
/mob/living/simple_animal/sheep/proc/is_woolly()
	return wool_age >= SHEEP_WOOL_TIME

/// Shows the sheep in its fleece or without it.
/mob/living/simple_animal/sheep/proc/show_fleece()
	var/look = "sheep_[gender == MALE ? "m" : "f"][is_woolly() ? "" : "_shorn"]"
	icon_living = look
	icon_dead = "[look]_dead"
	icon_state = stat == DEAD ? icon_dead : look

/mob/living/simple_animal/sheep/death(gibbed)
	// The wool of a dead sheep comes off with the meat.
	if(stat != DEAD && is_woolly())
		butcher_results = butcher_results.Copy()
		butcher_results[/obj/item/stack/sheet/wool] = list(1, 2)
	return ..()

/mob/living/simple_animal/sheep/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/shears) && stat != DEAD && user.a_intent != INTENT_HARM)
		shear(user, I)
		return
	if(isgrowable(I) && stat != DEAD)
		var/obj/item/growable/G = I
		if(G.food_flags & GRAIN)
			to_chat(user, span_notice("You feed [src]."))
			playsound(src, 'sound/items/eatfood.ogg', rand(10, 50), TRUE)
			qdel(G)
			fed = TRUE
			return
	return ..()

/// user cuts the fleece off with shears. Returns the wool, or null.
/mob/living/simple_animal/sheep/proc/shear(mob/user, obj/item/shears/shears)
	if(!is_woolly())
		to_chat(user, span_warning("[src] has no fleece to cut yet."))
		return
	to_chat(user, span_notice("You start shearing [src]..."))
	user.limb_work_as("milk")
	// It holds still meanwhile.
	var/wandered = stop_automated_movement
	stop_automated_movement = TRUE
	walk(src, 0)
	var/done = do_after(user, SHEEP_SHEAR_TIME * user.get_skill_modifier(/datum/skill/farming, SKILL_SPEED_MODIFIER) * shears.toolspeed, src)
	stop_automated_movement = wandered
	if(!done || QDELETED(src) || QDELETED(user) || QDELETED(shears) || stat == DEAD || !is_woolly() || !user.is_holding(shears) || !within_reach(user, src, 1))
		return
	wool_age = 0
	show_fleece()
	playsound(src, 'sound/weapons/slice.ogg', 40, TRUE)
	var/amount = max(3 + rand(0, 1) + round(user.get_skill_level(/datum/skill/farming) / 4), 1)
	var/obj/item/stack/sheet/wool/wool = new(get_turf(src), amount, FALSE)
	if(storey_of(src))
		wool.set_storey(storey_of(src))
	record_created_wealth(wool)
	GLOB.fortress?.count_workshop_orders(wool)
	user.adjust_experience(/datum/skill/farming, 12)
	to_chat(user, span_notice("You shear [src] and get [amount] bundles of wool."))
	return wool

/mob/living/simple_animal/sheep/make_babies()
	if(!fed)
		return
	var/count = 0
	for(var/mob/living/simple_animal/sheep/other in range(MAX_SHEEP_RANGE, src))
		if(!same_storey(src, other))
			continue
		count++
		if(count > MAX_SHEEP_NEARBY)
			return
	fed = FALSE
	. = ..()
	var/mob/living/lamb = .
	if(istype(lamb) && storey_of(src))
		lamb.set_storey(storey_of(src))

/mob/living/simple_animal/sheep/Life(delta_time, times_fired)
	. = ..()
	if(stat == DEAD)
		return
	if(!is_woolly())
		wool_age += delta_time * (1 SECONDS)
		if(is_woolly())
			show_fleece()
	make_babies()
	if(prob(8))
		playsound(src, file("dwarfs/sounds/mobs/goat/goat[rand(1, 4)].wav"), rand(20, 50), TRUE, frequency = 0.85)

/mob/living/simple_animal/sheep/m
/mob/living/simple_animal/sheep/m/Initialize(mapload, _gender)
	return ..(mapload, MALE)

/mob/living/simple_animal/sheep/f
/mob/living/simple_animal/sheep/f/Initialize(mapload, _gender)
	return ..(mapload, FEMALE)

/mob/living/simple_animal/sheep/lamb
	name = "lamb"
	desc = "A young sheep. Its wool is too short to cut."
	icon_state = "sheep_lamb"
	maxHealth = 20
	health = 20
	wool_age = 0
	butcher_results = list(/obj/item/food/meat/slab = list(0, 1), /obj/item/stack/sheet/tallow = list(0, 1), /obj/item/stack/sheet/bone = list(0, 1))

/mob/living/simple_animal/sheep/lamb/Initialize(mapload, _gender)
	. = ..()
	addtimer(CALLBACK(src, PROC_REF(grow_up)), 4 MINUTES)

/mob/living/simple_animal/sheep/lamb/is_woolly()
	return FALSE

/mob/living/simple_animal/sheep/lamb/make_babies()
	return

/mob/living/simple_animal/sheep/lamb/show_fleece()
	icon_living = "sheep_lamb"
	icon_dead = "sheep_lamb_dead"
	icon_state = stat == DEAD ? icon_dead : icon_living

/mob/living/simple_animal/sheep/lamb/proc/grow_up()
	if(QDELETED(src) || stat == DEAD || !isturf(loc))
		return
	var/mob/living/simple_animal/sheep/S = new(loc, gender)
	S.wool_age = SHEEP_WOOL_TIME / 2
	S.show_fleece()
	S.pasture_name = pasture_name
	S.follow_key = follow_key
	S.tame = tame
	if(storey_of(src))
		S.set_storey(storey_of(src))
	qdel(src)

#undef MAX_SHEEP_RANGE
#undef MAX_SHEEP_NEARBY
#undef SHEEP_WOOL_TIME
#undef SHEEP_SHEAR_TIME

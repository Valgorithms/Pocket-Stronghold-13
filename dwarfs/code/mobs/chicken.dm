
#define CHICK_LIMIT 30
/mob/living/simple_animal/chicken
	name = "chicken"
	desc = "Loved for its industrial-like quality of mass producing eggs."
	icon = 'dwarfs/icons/mob/animals.dmi'
	icon_state = "chicken_brown"
	maxHealth = 25
	health = 25
	butcher_results = list(/obj/item/food/meat/slab=list(1,4), /obj/item/stack/sheet/bone = list(1, 1))
	childtype = list(/mob/living/simple_animal/chicken/baby)
	animal_species = /mob/living/simple_animal/chicken
	// Used for icon state: see ./Initialize
	gender = NEUTER
	deathsound = 'dwarfs/sounds/mobs/chicken/death.ogg'
	var/list/idle_sounds = list(
		'dwarfs/sounds/mobs/chicken/idle1.ogg',
		'dwarfs/sounds/mobs/chicken/idle2.ogg',
		'dwarfs/sounds/mobs/chicken/idle3.ogg'
	)
	var/color_txt = "brown"
	var/egg_progress = 0
	var/food = 0
	var/fertile = 0

/mob/living/simple_animal/chicken/Initialize(mapload, _gender=null, _color=null, set_gender_icon=TRUE)
	. = ..()
	if(!set_gender_icon)
		return
	if(gender == NEUTER)
		gender = _gender ? _gender : pick(MALE, FEMALE)
	if(gender == MALE)
		name = "rooster"
		icon_state = "chicken_brown"
		icon_dead = "chicken_brown_dead"
	else
		name = "hen"
		icon_state = "chicken_white"
		icon_dead = "chicken_white_dead"

/mob/living/simple_animal/chicken/Life(delta_time, times_fired)
	. = ..()
	if(stat == DEAD)
		return
	if(prob(10))
		playsound(src, pick(idle_sounds), rand(20, 60), TRUE)
	if(gender == FEMALE)
		egg_progress++
		if(food)
			egg_progress += 2
			food = max(food - 2, 0)
		if(egg_progress > 299)
			lay_egg()
	if(gender == MALE)
		make_babies()

/mob/living/simple_animal/chicken/attackby(obj/item/O, mob/user, params)
	if(isgrowable(O))
		var/obj/item/growable/G = O
		if(G.food_flags & GRAIN)
			to_chat(user, span_notice("You feed [src] [G]."))
			playsound(src, 'sound/items/eatfood.ogg', rand(10,50), TRUE)
			qdel(G)
			food += 100
			return
	. = ..()


/mob/living/simple_animal/chicken/baby
	name = "chick"
	icon_state = "chicken_baby"
	icon_dead = "chicken_baby_dead"

/mob/living/simple_animal/chicken/baby/Initialize(mapload)
	. = ..()
	name = "chick"
	icon_state = "chicken_baby"
	icon_dead = "chicken_baby_dead"
	addtimer(CALLBACK(src, PROC_REF(grow_up)), 4 MINUTES)

/mob/living/simple_animal/chicken/baby/proc/grow_up()
	if(QDELETED(src) || stat == DEAD || !isturf(loc))
		return
	var/mob/living/simple_animal/chicken/C = new(loc, gender, color_txt, TRUE)
	if(storey_of(src))
		C.set_storey(storey_of(src))
	qdel(src)

/mob/living/simple_animal/chicken/proc/lay_egg()
	if(!isturf(loc))
		return
	egg_progress = 0
	if(fertile)
		storey_new(/obj/item/food/egg/fertile, loc, storey_of(src))
		fertile = FALSE
	else
		storey_new(/obj/item/food/egg, loc, storey_of(src))

/mob/living/simple_animal/chicken/make_babies()
	if(stat || next_scan_time > world.time || !childtype || !animal_species || !SSticker.IsRoundInProgress())
		return
	next_scan_time = world.time + 400
	var/chick_count = 0
	for(var/mob/living/simple_animal/chicken/C in oview(7, src))
		if(same_storey(src, C))
			chick_count++
	if(chick_count > CHICK_LIMIT)
		return
	var/alone = TRUE
	var/mob/living/simple_animal/partner
	var/children = 0
	var/friends = 0
	for(var/mob/M in view(7, src))
		if(M.stat != CONSCIOUS || !same_storey(src, M)) //Check if it's conscious and on our storey FIRST.
			continue
		var/is_child = is_type_in_list(M, childtype)
		var/is_same_species = istype(M, animal_species)
		if(is_child) //Check for children SECOND.
			children++
		else if(is_same_species)
			friends++
			if(M.ckey)
				continue
			else if(!is_child && M.gender == FEMALE && !(M.flags_1 & HOLOGRAM_1)) //Better safe than sorry ;_;
				partner = M
		else if(isliving(M) && !faction_check_mob(M)) //shyness check. we're not shy in front of things that share a faction with us.
			return //we never mate when not alone, so just abort early
	if(alone && partner && (children < 3) && (friends < 8))
		if(istype(partner, /mob/living/simple_animal/chicken) && partner.gender == FEMALE)
			var/mob/living/simple_animal/chicken/H = partner
			if(!H.fertile)
				set_off_to(H, 0, 6)
				sleep(max(1, get_dist(src, H) * max(speed, 1)))
				if(QDELETED(src))
					return
				stop_walking()
				if(QDELETED(H) || stat == DEAD || H.stat == DEAD || !same_storey(src, H))
					return
				fertilize(H)

/mob/living/simple_animal/chicken/proc/fertilize(mob/living/simple_animal/chicken/H)
	if(!QDELETED(H) && !H.fertile)
		H.fertile = TRUE

/mob/living/simple_animal/chicken/hen
	name = "hen"
	gender = FEMALE
	icon_state = "chicken_white"
	icon_dead = "chicken_white_dead"



/mob/living/simple_animal/chicken/rooster
	name = "rooster"
	gender = MALE
	idle_sounds = list(
		'dwarfs/sounds/mobs/chicken/idle1.ogg',
		'dwarfs/sounds/mobs/chicken/idle2.ogg',
		'dwarfs/sounds/mobs/chicken/idle3.ogg',
		'dwarfs/sounds/mobs/chicken/idle_rooster.ogg',
	)



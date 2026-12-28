/mob/living/simple_animal/hostile/troll
	name = "troll"
	desc = "Cute. Might kill you later."
	icon = 'dwarfs/icons/mob/hostile.dmi'
	icon_state = "troll"
	icon_living = "troll"
	icon_dead = "troll_dead"
	gender = NEUTER
	speak_chance = 0
	turns_per_move = 2
	speed = 2
	maxHealth = 350
	health = 350
	faction = list("mining")
	weather_immunities = list("lava","ash")
	see_in_dark = 8
	butcher_results = list(/obj/item/food/meat/slab/troll = list(2,4), /obj/item/stack/ore/stone = list(3,6), /obj/item/stack/ore/coal = list(1,5),/obj/item/food/intestines=list(2,4), /obj/item/stack/sheet/bone = list(4, 7))
	hide_type = /obj/item/stack/sheet/animalhide/troll
	melee_damage_lower = 15
	melee_damage_upper = 25
	minbodytemp = 0
	maxbodytemp = INFINITY
	gold_core_spawnable = HOSTILE_SPAWN
	stat_attack = HARD_CRIT
	robust_searching = 1
	var/rockfalling_last = 0

/mob/living/simple_animal/hostile/troll/Initialize()
	. = ..()
	show_flick("troll_spawn", src)
	limbs_after = world.time + 0.9 SECONDS

/mob/living/simple_animal/hostile/troll/Life()
	. = ..()
	if(stat == DEAD)
		return
	var/own_storey = storey_of(src)
	if(target && rockfalling_last < world.time && prob(50) && (STOREY_IS_ROCK(own_storey) || z != GLOB.surface_z))
		rockfalling_last = world.time + 60 SECONDS
		for(var/turf/T in RANGE_TURFS(7, src))
			if(STOREY_IS_ROCK(own_storey))
				if(!storey_walkable(T, own_storey) || T.is_blocked_turf(storey = own_storey))
					continue
				if(storey_piece_at(T, own_storey, /obj/structure/storey/stairs) || storey_piece_at(T, own_storey, /obj/structure/storey/ladder))
					continue
			else
				if(!isopenturf(T) || T.is_blocked_turf() || isopenspace(T))
					continue
			if(prob(5))
				var/delay = rand(30, 60)
				var/obj/effect/temp_visual/dust_trickle/trickle = new(T, delay)
				if(own_storey)
					trickle.set_storey(own_storey)
				addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(troll_rockfall_start), T, own_storey), delay)

/proc/troll_rockfall_start(turf/T, fall_storey = 0)
	if(!isturf(T))
		return
	storey_new(/obj/effect/temp_visual/rockfall, T, fall_storey)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(troll_rockfall_impact), T, fall_storey), 3)

/proc/troll_rockfall_impact(turf/T, fall_storey = 0)
	if(!isturf(T))
		return
	for(var/mob/living/L in T) // any storey: filtered to fall_storey below
		if(storey_of(L) != fall_storey)
			continue
		L.apply_damage_type(20, BRUTE)
		L.Paralyze(100)
		to_chat(L, span_userdanger("A PILE OF STONE IS FALLING ON ME!"))
	if(STOREY_IS_ROCK(fall_storey))
		if(storey_walkable(T, fall_storey) && !storey_piece_at(T, fall_storey, /obj/structure/storey/stairs) && !storey_piece_at(T, fall_storey, /obj/structure/storey/ladder))
			storey_new(/obj/structure/debris/rock/large, T, fall_storey)
	else if(!fall_storey && T.z != GLOB.surface_z)
		T.PlaceOnTop(/turf/closed/mineral/stone)

/// Dust and grit running from a ceiling that is about to give way.
/obj/effect/temp_visual/dust_trickle
	name = "falling dust"
	icon = 'dwarfs/icons/effects/fortress.dmi'
	icon_state = "dust_trickle"
	randomdir = FALSE

/obj/effect/temp_visual/dust_trickle/Initialize(mapload, how_long)
	if(how_long)
		duration = how_long
	return ..()

/obj/effect/temp_visual/dust_trickle/ex_act()
	return

/// Stones coming down in a cloud of dust, over the rock they leave. Each direction is another fall.
/obj/effect/temp_visual/rockfall
	name = "falling rock"
	icon = 'dwarfs/icons/effects/rockfall.dmi'
	icon_state = "rockfall"
	pixel_x = -16
	pixel_y = -16
	duration = 18 // as long as its animation

/obj/effect/temp_visual/rockfall/ex_act()
	return

/obj/effect/temp_visual/rockfall/Initialize(mapload)
	. = ..()
	INVOKE_ASYNC(src, PROC_REF(fall))

/obj/effect/temp_visual/rockfall/proc/fall()
	var/turf/T = get_turf(src)
	playsound(T,'sound/magic/fleshtostone.ogg', 80, TRUE)

/mob/living/simple_animal/hostile/troll/death(gibbed)
	. = ..()
	playsound(src, 'dwarfs/sounds/mobs/troll/troll_death.ogg', 70, TRUE)

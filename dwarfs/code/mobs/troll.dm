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
	butcher_results = list(/obj/item/food/meat/slab/troll = list(2,4), /obj/item/stack/ore/stone = list(3,6), /obj/item/stack/ore/coal = list(1,5),/obj/item/food/intestines=list(2,4))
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
	flick("troll_spawn", src)

/mob/living/simple_animal/hostile/troll/Life()
	. = ..()
	if(target && rockfalling_last < world.time && prob(50) && z != GLOB.surface_z)
		rockfalling_last = world.time + 60 SECONDS
		for(var/turf/open/T in view(7, src))
			if(T.is_blocked_turf() || isopenspace(T))
				continue
			if(prob(5))
				var/delay = rand(30, 60)
				new /obj/effect/temp_visual/dust_trickle(T, delay)
				spawn(delay)
					new /obj/effect/temp_visual/rockfall(T)
					sleep(3) // the stones land
					for(var/mob/living/L in T.contents)
						L.apply_damage_type(20, BRUTE)
						L.Paralyze(100)
						to_chat(L, span_userdanger("A PILE OF STONE IS FALLING ON ME!"))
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

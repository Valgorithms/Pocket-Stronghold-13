/// How far a bear chases from where it first took offence.
#define BEAR_CHASE_RANGE 10
/// How long it leaves people alone after giving up a chase.
#define BEAR_CALM_TIME (1 MINUTES)

/mob/living/simple_animal/hostile/bear
	name = "bear"
	desc = "Perfect for hugging. Don't complain later."
	icon = 'dwarfs/icons/mob/64x64.dmi'
	pixel_x = -16
	base_pixel_x = -16
	icon_state = "bear"
	icon_living = "bear"
	icon_dead = "bear_dead"
	gender = NEUTER
	speak_chance = 0
	turns_per_move = 2
	speed = 1.5
	maxHealth = 350
	health = 350
	faction = list("surface")
	see_in_dark = 1
	butcher_results = list(/obj/item/food/meat/slab = list(2,4), /obj/item/food/intestines=list(2,4), /obj/item/stack/sheet/tallow=list(4,6), /obj/item/stack/sheet/bone = list(4, 6))
	hide_type = /obj/item/stack/sheet/animalhide/bear
	melee_damage_lower = 15
	melee_damage_upper = 25
	attack_vis_effect = ATTACK_EFFECT_CLAW
	attack_verb_simple = "claw"
	attack_verb_continuous = "claws"
	attack_sound = 'sound/weapons/slice.ogg'
	gold_core_spawnable = HOSTILE_SPAWN
	a_intent = INTENT_HARM
	stat_attack = HARD_CRIT
	atck_type = SHARP // bear claws are sharp
	robust_searching = 1
	vision_range = 5
	aggro_vision_range = 7
	deathsound = 'dwarfs/sounds/mobs/bear/death.ogg'
	/// Where its chase began.
	var/turf/chase_start
	/// It chases nobody before this time, unless hurt.
	var/calm_until = 0
	var/list/idle_sounds = list('dwarfs/sounds/mobs/bear/idle1.ogg', 'dwarfs/sounds/mobs/bear/idle2.ogg')

/mob/living/simple_animal/hostile/bear/Life(delta_time, times_fired)
	. = ..()
	if(prob(10))
		playsound(src, pick(idle_sounds), rand(20, 60), TRUE)
	if(target && chase_start && get_dist(src, chase_start) > BEAR_CHASE_RANGE)
		calm_until = world.time + BEAR_CALM_TIME
		LoseTarget()

/mob/living/simple_animal/hostile/bear/Aggro()
	. = ..()
	chase_start ||= get_turf(src)

/mob/living/simple_animal/hostile/bear/LoseTarget()
	. = ..()
	chase_start = null

/mob/living/simple_animal/hostile/bear/CanAttack(atom/the_target)
	return world.time >= calm_until && ..()

/mob/living/simple_animal/hostile/bear/adjustHealth(amount, updating_health = TRUE, forced = FALSE)
	if(amount > 0)
		calm_until = 0
	return ..()

#undef BEAR_CHASE_RANGE
#undef BEAR_CALM_TIME

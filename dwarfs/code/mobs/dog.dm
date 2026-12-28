// Dogs, after Dwarf Fortress. Every dog belongs to somebody: none run wild.
//
// - A dog follows its owner over stairs, or guards a spot (fortress/husbandry.dm). It notices hidden thieves farther off
//   and surer than any other animal, and barks at them.
// - A dog bites back whoever attacks it, and any enemy who gets up to its owner. One trained for war goes for every enemy it sees, wears a coat of
//   leather and is harder to kill. Anybody trains it from the Animals page, in lessons, and farm hands do it when asked.
// - It does not chase an enemy far from its owner or from the spot it guards.
// - Dogs breed once they have eaten meat or bones, from the hand or off the ground of their pasture.

#define DOG_LESSONS 3
#define DOG_LESSON_TIME (6 SECONDS)
/// How long a dog remembers who hurt it or came at its owner.
#define DOG_GRUDGE_TIME (40 SECONDS)
/// How far from its owner or its spot it goes after somebody.
#define DOG_LEASH 9
/// It is sure of somebody hidden this near, and has a fair chance up to DOG_NOSE tiles.
#define DOG_NOSE_SURE 4
#define DOG_NOSE 9
#define DOG_NOSE_CHANCE 45

/datum/livestock/dog
	coats = list("brown", "grey", "tan")
	names = list("dog", "dog", "puppy")
	looks = list("dog", "dog", "dog")
	little = /mob/living/simple_animal/hostile/dog/puppy
	adult = /mob/living/simple_animal/hostile/dog
	most_born = 3
	carries = 600
	grows = 480

/mob/living/simple_animal/hostile/dog
	name = "dog"
	desc = "A lean, prick-eared dog with a good nose."
	icon = 'dwarfs/icons/mob/working_animals.dmi'
	icon_state = "dog_brown"
	icon_living = "dog_brown"
	icon_dead = "dog_brown_dead"
	livestock = /datum/livestock/dog
	faction = list("neutral")
	maxHealth = 60
	health = 60
	mob_size = MOB_SIZE_SMALL
	mob_biotypes = MOB_ORGANIC|MOB_BEAST
	minbodytemp = 200
	maxbodytemp = 400
	see_in_dark = 7
	turns_per_move = 4
	vision_range = 7
	move_to_delay = 2
	environment_smash = ENVIRONMENT_SMASH_NONE
	obj_damage = 0
	melee_damage_lower = 5
	melee_damage_upper = 9
	atck_type = PIERCE
	attack_verb_continuous = "bites"
	attack_verb_simple = "bite"
	attack_sound = 'sound/weapons/bite.ogg'
	footstep_type = FOOTSTEP_MOB_CLAW
	response_help_continuous = "pets"
	response_help_simple = "pet"
	response_disarm_continuous = "pushes aside"
	response_disarm_simple = "push aside"
	response_harm_continuous = "kicks"
	response_harm_simple = "kick"
	pet_bonus = TRUE
	pet_bonus_emote = "wags its tail!"
	speak_chance = 1
	emote_see = list("wags its tail.", "sniffs at the ground.", "pricks up its ears.")
	butcher_results = list(/obj/item/food/meat/slab = list(1, 2), /obj/item/stack/sheet/tallow = list(0, 1), /obj/item/stack/sheet/bone = list(1, 3))
	hide_type = /obj/item/stack/sheet/animalhide/dog
	/// It attacks every enemy it sees.
	var/war_trained = FALSE
	/// Lessons it had so far, and whether the fortress wants it trained.
	var/war_lessons = 0
	var/train_asked = FALSE
	/// Whoever hurt it or came at its owner, by reference, and until when it remembers them.
	var/list/grudges

/mob/living/simple_animal/hostile/dog/Initialize(mapload, _gender, _coat)
	. = ..()
	livestock_setup(_gender, _coat)
	if(war_trained)
		show_training()

/mob/living/simple_animal/hostile/dog/Destroy()
	grudges = null
	return ..()

/mob/living/simple_animal/hostile/dog/world_save_loaded()
	. = ..()
	livestock_look() // what training gives is saved

/mob/living/simple_animal/hostile/dog/livestock_look()
	..()
	if(young)
		icon_living = "dog_[coat]_pup"
	else if(war_trained)
		icon_living = "dog_[coat]_war"
	icon_dead = "dog_[coat][young ? "_pup" : ""]_dead"
	icon_state = stat == DEAD ? icon_dead : icon_living

/mob/living/simple_animal/hostile/dog/livestock_name(usual)
	return war_trained && !young ? "war dog" : usual

/mob/living/simple_animal/hostile/dog/livestock_eats(obj/item/I)
	return istype(I, /obj/item/stack/sheet/bone) || istype(I, /obj/item/food/meat) || istype(I, /obj/item/food/sausage) || istype(I, /obj/item/food/intestines)

/mob/living/simple_animal/hostile/dog/Life(delta_time = SSMOBS_DT, times_fired)
	. = ..()
	livestock_life(delta_time)

/mob/living/simple_animal/hostile/dog/examine(mob/user)
	. = ..()
	for(var/line in livestock_told())
		. += "<br>[line]"
	if(stat != DEAD && war_lessons && !war_trained)
		. += "<br>It has had [war_lessons] of [DOG_LESSONS] lessons for war."

/mob/living/simple_animal/hostile/dog/attackby(obj/item/I, mob/user, params)
	if(stat != DEAD && user.a_intent != INTENT_HARM && livestock_eats(I))
		if(istype(I, /obj/item/stack))
			var/obj/item/stack/stack = I
			if(stack.get_amount() > 1)
				stack.use(1)
				to_chat(user, span_notice("You throw [src] a bone."))
				playsound(src, 'sound/items/eatfood.ogg', rand(10, 40), TRUE)
				fed = TRUE
				return TRUE
		livestock_eat(I, user)
		return TRUE
	return ..()

// ---- whom it bites ----

/// TRUE for somebody who fights the side this dog is on.
/mob/living/simple_animal/hostile/dog/proc/is_enemy(mob/living/L)
	if(L == src || L.stat || L.lurking || L.skulking == SKULK_HIDDEN)
		return FALSE
	if(L.skulking) // a thief or a snatcher somebody has seen
		return TRUE
	// Raiders are people too, and share the faction everybody starts with (dwarf_ai_threats()).
	var/datum/ai_controller/goblin/raider = L.ai_controller
	if(istype(raider))
		return !(raider.ally_faction in faction)
	return istype(L, /mob/living/simple_animal/hostile) && !faction_check_mob(L)

/mob/living/simple_animal/hostile/dog/CanAttack(atom/the_target)
	var/mob/living/L = the_target
	if(young || !istype(L) || (L.status_flags & GODMODE) || !same_storey(src, L) || see_invisible < L.invisibility || !is_enemy(L))
		return FALSE
	return war_trained || grudges?[REF(L)] > world.time

/// It remembers who hurt it or came at its owner, and tells whether that is worth a fight.
/mob/living/simple_animal/hostile/dog/proc/bear_grudge(mob/living/L)
	if(!istype(L) || !is_enemy(L))
		return FALSE
	LAZYSET(grudges, REF(L), world.time + DOG_GRUDGE_TIME)
	if(AIStatus == AI_IDLE)
		toggle_ai(AI_ON)
	if(!target && !ckey)
		FindTarget(list(L), 1)
	return TRUE

/mob/living/simple_animal/hostile/dog/attacked_by(obj/item/I, mob/living/user)
	bear_grudge(user)
	return ..()

/mob/living/simple_animal/hostile/dog/attack_animal(mob/living/simple_animal/M)
	. = ..()
	bear_grudge(M)

/mob/living/simple_animal/hostile/dog/bullet_act(obj/projectile/P)
	bear_grudge(P.firer)
	return ..()

// Beside its owner it stands up to whoever comes at them.
/mob/living/simple_animal/hostile/dog/husbandry_life()
	if(follow_key && !young && !target && stat == CONSCIOUS && !ckey)
		var/mob/living/owner = animal_owner(src)
		if(owner?.z == z && same_storey(src, owner) && get_dist(src, owner) <= DOG_LEASH)
			for(var/mob/living/L in range(1, owner))
				if(same_storey(owner, L) && bear_grudge(L))
					break
	return ..()

/mob/living/simple_animal/hostile/dog/follow_lag(mob/living/owner)
	return fast_follow_lag(owner)

/// Where it belongs now: list(turf, storey) of its owner or of the spot it guards, or null.
/mob/living/simple_animal/hostile/dog/proc/post()
	if(guard_spot)
		return animal_guard_place(src)
	var/mob/living/owner = follow_key ? animal_owner(src) : null
	return owner ? list(get_turf(owner), storey_of(owner)) : null

/mob/living/simple_animal/hostile/dog/handle_automated_action()
	if(target)
		var/list/post = post()
		var/turf/there = post?[1]
		if(there && (there.z != z || get_dist(src, there) > DOG_LEASH))
			LoseTarget()
			return FALSE
	return ..()

// Losing nobody is no reason to stop on the way after its owner.
/mob/living/simple_animal/hostile/dog/LoseTarget()
	if(target || approaching_target)
		..()
	stop_automated_movement = !!(follow_key || guard_spot)

/mob/living/simple_animal/hostile/dog/AIShouldSleep(list/possible_targets)
	return !war_trained && ..()

/mob/living/simple_animal/hostile/dog/death(gibbed)
	. = ..()
	guard_spot = null

// ---- its nose ----

/mob/living/simple_animal/hostile/dog/notices_hidden(distance)
	if(young)
		return ..()
	return distance <= DOG_NOSE_SURE ? 100 : distance <= DOG_NOSE ? DOG_NOSE_CHANCE : 0

/mob/living/simple_animal/hostile/dog/raise_alarm(mob/living/M)
	face_atom(M)
	audible_message(span_warning("<b>[src]</b> barks at [M]!"), span_warning("<b>[src]</b> bares its teeth at [M]!"))
	if(AIStatus == AI_IDLE && war_trained)
		toggle_ai(AI_ON)

// ---- training ----

/mob/living/simple_animal/hostile/dog/proc/show_training()
	maxHealth = 100
	updatehealth()
	melee_damage_lower = 11
	melee_damage_upper = 17
	livestock_look()

/// Why user can't train it for war now, or null.
/mob/living/simple_animal/hostile/dog/proc/training_refusal(mob/living/user)
	if(war_trained)
		return "[src] is trained already."
	if(young)
		return "[src] is too young to be trained."
	if(stat || !tame)
		return "[src] can't be trained."
	if(target)
		return "[src] has other things on its mind."
	if(!within_reach(user, src, 1))
		return "Go up to [src] first."
	return null

/// user teaches it to fight, lesson by lesson, until it can. Returns TRUE once it can.
/mob/living/simple_animal/hostile/dog/proc/train_for_war(mob/living/carbon/human/user)
	var/refusal = training_refusal(user)
	if(refusal)
		to_chat(user, span_warning(refusal))
		return FALSE
	if(DOING_INTERACTION_WITH_TARGET(user, src))
		return FALSE
	to_chat(user, span_notice("You start to train [src] for war..."))
	while(!war_trained)
		stop_automated_movement = TRUE
		stop_walking()
		user.face_atom(src)
		user.limb_act_at(src, "point")
		creature_plays("attack")
		var/done = do_after(user, DOG_LESSON_TIME * user.get_skill_modifier(/datum/skill/farming, SKILL_SPEED_MODIFIER), src)
		if(QDELETED(src))
			return FALSE
		stop_automated_movement = !!(follow_key || guard_spot)
		if(!done || QDELETED(user) || training_refusal(user))
			return FALSE
		war_lessons++
		user.adjust_experience(/datum/skill/farming, 8)
		if(war_lessons >= DOG_LESSONS)
			war_trained = TRUE
	train_asked = FALSE
	show_training()
	user.visible_message(span_notice("[user] has trained [src] for war."), span_notice("[src] is trained for war now, and will attack your enemies."))
	return TRUE

// ---- its young, and dogs for sale ----

/mob/living/simple_animal/hostile/dog/female
	gender = FEMALE

/mob/living/simple_animal/hostile/dog/male
	gender = MALE

/mob/living/simple_animal/hostile/dog/war
	name = "war dog"
	icon_state = "dog_brown_war"
	icon_living = "dog_brown_war"
	war_trained = TRUE

/mob/living/simple_animal/hostile/dog/puppy
	name = "puppy"
	desc = "All paws and ears."
	icon_state = "dog_brown_pup"
	icon_living = "dog_brown_pup"
	icon_dead = "dog_brown_pup_dead"
	young = TRUE
	maxHealth = 20
	health = 20
	melee_damage_lower = 1
	melee_damage_upper = 2
	butcher_results = list(/obj/item/food/meat/slab = list(0, 1), /obj/item/stack/sheet/bone = list(0, 1))

/obj/item/stack/sheet/animalhide/dog
	name = "dog hide"
	desc = "The skin of a dog."
	singular_name = "dog hide piece"
	icon = 'dwarfs/icons/items/animal_gear.dmi'
	icon_state = "hide_dog"
	leather_amount = 2
	damaged_type = /obj/item/stack/sheet/animalhide/dog/damaged

/obj/item/stack/sheet/animalhide/dog/damaged
	name = "torn dog hide"
	leather_amount = 1
	singular_name = "torn dog hide piece"

#undef DOG_LESSONS
#undef DOG_LESSON_TIME
#undef DOG_GRUDGE_TIME
#undef DOG_LEASH
#undef DOG_NOSE_SURE
#undef DOG_NOSE
#undef DOG_NOSE_CHANCE

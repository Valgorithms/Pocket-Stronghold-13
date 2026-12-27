/// How long before it hatches a cocoon starts to move.
#define COCOON_SQUIRMS (10 SECONDS)

/obj/structure/spider
	name = "web"
	icon = 'dwarfs/icons/structures/spider.dmi'
	desc = "It's stringy and sticky."
	anchored = TRUE
	density = FALSE
	max_integrity = 15
	hit_sound = 'dwarfs/sounds/structures/web_hit.ogg'
	var/datum/callback/web_sensed
	var/datum/callback/web_unsensed

/obj/structure/spider/run_obj_armor(damage_amount, damage_type, damage_flag = 0, attack_dir)
	if(damage_flag == "melee")
		switch(damage_type)
			if(BURN)
				damage_amount *= 2
			if(BRUTE)
				damage_amount *= 0.25
	. = ..()

/obj/structure/spider/stickyweb
	icon_state = "stickyweb1"

/obj/structure/spider/stickyweb/Initialize(mapload)
	. = ..()
	icon_state = "stickyweb[rand(1,2)]"

/obj/structure/spider/stickyweb/Destroy()
	var/turf/T = get_turf(src)
	if(T)
		UnregisterSignal(T, list(COMSIG_ATOM_ENTERED, COMSIG_ATOM_EXITED))
	web_sensed = null
	web_unsensed = null
	return ..()

/obj/structure/spider/stickyweb/proc/register_spider(enter_callback,leave_callback)
	var/turf/T = get_turf(src)
	if(!T)
		return
	web_sensed = enter_callback
	web_unsensed = leave_callback
	RegisterSignal(T, COMSIG_ATOM_ENTERED, PROC_REF(on_entered))
	RegisterSignal(T, COMSIG_ATOM_EXITED, PROC_REF(on_exited))

/obj/structure/spider/stickyweb/proc/on_entered(datum/source, atom/movable/arrived, atom/old_loc, list/atom/old_locs)
	SIGNAL_HANDLER
	if(web_sensed && same_storey(src, arrived))
		web_sensed.InvokeAsync(arrived)

/obj/structure/spider/stickyweb/proc/on_exited(atom/movable/source, atom/movable/gone, direction)
	SIGNAL_HANDLER
	if(!web_unsensed || !same_storey(src, gone))
		return
	var/turf/next_turf = get_step(src, direction)
	if(!next_turf || !storey_locate(/obj/structure/spider/stickyweb, next_turf, src))
		web_unsensed.InvokeAsync(gone)

/obj/structure/spider/stickyweb/CanAllowThrough(atom/movable/mover, turf/target)
	. = ..()
	if(istype(mover, /mob/living/simple_animal/hostile/giant_spider))
		return TRUE
	else if(isliving(mover))
		if(istype(mover.pulledby, /mob/living/simple_animal/hostile/giant_spider))
			return TRUE
		if(prob(50))
			to_chat(mover, "<span class='danger'>You get stuck in \the [src] for a moment.</span>")
			quiver(0.16)
			return FALSE

/obj/structure/spider/stickyweb/attack_hand(mob/user)
	to_chat(user, span_notice("You start collecting [src]..."))
	user.limb_work_as("gather")
	if(!do_after(user, 5 SECONDS, src) || QDELETED(src) || QDELETED(user))
		return
	to_chat(user, span_notice("You collect some webs."))
	var/obj/item/stack/sheet/string/string = new(get_turf(src), rand(1, 3))
	if(storey_of(src))
		string.set_storey(storey_of(src))
	string.apply_material(/datum/material/cloth/silk)
	qdel(src)

/obj/structure/spider/cocoon
	name = "cocoon"
	desc = "contains very poor prey to be sucked up by the huntress."
	icon_state = "cocoon1"
	max_integrity = 50
	var/mob/living/carbon/human/prey
	var/child =  /mob/living/simple_animal/hostile/giant_spider
	var/hatch_time = 2 MINUTES

/obj/structure/spider/cocoon/proc/encase(mob/living/carbon/human/target)
	prey = target
	target.forceMove(src)
	target.death(FALSE)

/obj/structure/spider/cocoon/Initialize()
	. = ..()
	addtimer(CALLBACK(src, PROC_REF(hatch)), hatch_time)
	addtimer(CALLBACK(src, PROC_REF(squirm)), max(hatch_time - COCOON_SQUIRMS, 0))
	icon_state = "cocoon[rand(1,4)]"

/obj/structure/spider/cocoon/Destroy()
	if(prey && !QDELETED(prey) && prey.loc == src)
		var/turf/drop = get_turf(src)
		prey.forceMove(drop)
		if(drop && storey_of(src))
			prey.set_storey(storey_of(src))
	prey = null
	return ..()

/// What is inside wants out.
/obj/structure/spider/cocoon/proc/squirm()
	animate(src, transform = lean_matrix(0.08), time = 3, loop = -1, easing = SINE_EASING)
	animate(transform = lean_matrix(-0.05), time = 2, easing = SINE_EASING)
	animate(transform = matrix(), time = 2, easing = SINE_EASING)
	animate(transform = matrix(), time = 5)

/obj/structure/spider/cocoon/proc/hatch()
	if(!QDELETED(src) && child && isturf(loc))
		storey_new(child, loc, storey_of(src))
		if(prey && !QDELETED(prey))
			prey.gib(TRUE, FALSE, FALSE, TRUE)
		prey = null
		qdel(src)

#undef COCOON_SQUIRMS

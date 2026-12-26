/obj/structure/oven
	name = "oven"
	desc = "One of essentials for delicious cuisine. Warm meal is what you need."
	icon = 'dwarfs/icons/structures/32x64.dmi'
	icon_state = "oven_empty"
	anchored = TRUE
	density = TRUE
	light_range = 2
	light_color = "#BB661E"
	materials = list(PART_STONE=/datum/material/stone, PART_INGOT=/datum/material/pig_iron)
	var/fuel = 0
	var/fuel_consumption = 0.5
	var/working = FALSE
	var/cooking_time = 10 SECONDS
	var/timerid
	particles = new/particles/smoke/oven

/obj/structure/oven/Initialize()
	. = ..()
	START_PROCESSING(SSprocessing, src)
	update_appearance()
	set_light_on(working)
	update_light()

/obj/structure/oven/Destroy()
	. = ..()
	STOP_PROCESSING(SSprocessing, src)

/// A save keeps that it burned and what is inside, not its light, its smoke or the cooking.
/obj/structure/oven/world_save_loaded()
	. = ..()
	particles.spawning = working ? 0.3 : 0
	set_light_on(working)
	update_light()
	if(working && length(contents))
		timerid = addtimer(CALLBACK(src, PROC_REF(try_cook), contents[1]), cooking_time, TIMER_STOPPABLE)

/obj/structure/oven/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_INGOT], materials[PART_STONE]))

/obj/structure/oven/update_icon_state()
	. = ..()
	if(working)
		icon_state = "oven_on"
	else if(fuel)
		icon_state = "oven_fueled"
	else
		icon_state = "oven_empty"

/obj/structure/oven/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/reagent_containers/glass/baking_sheet) || istype(I, /obj/item/reagent_containers/glass/cake_pan))
		if(contents.len)
			to_chat(user, span_warning("There is already something cooking inside."))
			return
		I.forceMove(src)
		to_chat(user, span_notice("You place \the [I] inside [src]."))
		if(working)
			timerid = addtimer(CALLBACK(src, PROC_REF(try_cook), I, user), cooking_time, TIMER_STOPPABLE)
	else if(I.get_temperature())
		if(!fuel)
			to_chat(user, span_warning("[src] has no fuel."))
			return
		if(working)
			to_chat(user, span_warning("[src] is already lit."))
			return
		to_chat(user, span_notice("You light up [src]."))
		playsound(src, 'dwarfs/sounds/effects/ignite.ogg', 50, TRUE)
		working = TRUE
		particles.spawning = 0.3
		set_light_on(TRUE)
		update_light()
		if(contents.len)
			timerid = addtimer(CALLBACK(src, PROC_REF(try_cook), contents[1], user), cooking_time, TIMER_STOPPABLE)
		update_appearance()
	else if(I.get_fuel())
		fuel += I.get_fuel()
		qdel(I)
		user.visible_message(span_notice("[user] throws [I] into [src]."), span_notice("You throw [I] into [src]."))
		update_appearance()
	else if(working && I.is_drainable())
		if(!I.reagents.remove_reagent(/datum/reagent/water, rand(8, 15)))
			to_chat(user, span_warning("\The [I] does not contain enough water to extinguish [src]."))
			return
		to_chat(user, span_notice("You extinguish \the [src]."))
		playsound(src, 'dwarfs/sounds/effects/extinguish.ogg', 60, TRUE)
		working = FALSE
		particles.spawning = 0
		set_light_on(FALSE)
		update_light()
		update_appearance()
		remove_timer()
	else
		. = ..()

/obj/structure/oven/proc/try_cook(obj/item/I, mob/user)
	var/list/possible_recipes = list()
	if(istype(I, /obj/item/reagent_containers/glass/baking_sheet))
		possible_recipes = subtypesof(/datum/cooking_recipe/oven/sheet)
	else if(istype(I, /obj/item/reagent_containers/glass/cake_pan))
		possible_recipes = subtypesof(/datum/cooking_recipe/oven/cake)
	var/datum/cooking_recipe/R = find_recipe(possible_recipes, I.contents, I.reagents.reagent_list)
	if(!R?.result)
		return
	QDEL_LAZYLIST(I.contents)
	I.reagents.clear_reagents()
	I.update_appearance()
	var/obj/O = storey_new(R.result, get_turf(src), storey_of(src))
	if(O)
		O.apply_material(I.materials)
		record_created_wealth(O)
	if(user && !QDELETED(user))
		user.adjust_experience(/datum/skill/cooking, R.exp_gain)
	if(R.consume_container)
		qdel(I)
	else
		I.forceMove(get_turf(src))

/obj/structure/oven/proc/remove_timer()
	if(active_timers)
		deltimer(timerid)
		timerid = null

/obj/structure/oven/process(delta_time)
	if(!working)
		return
	if(prob(20))
		playsound(src, 'dwarfs/sounds/effects/fire_cracking_short.ogg', 100, TRUE)
	if(fuel<1)
		working = FALSE
		particles.spawning = 0
		set_light_on(FALSE)
		update_light()
		update_appearance()
		remove_timer()
	fuel = max(fuel-fuel_consumption, 0)

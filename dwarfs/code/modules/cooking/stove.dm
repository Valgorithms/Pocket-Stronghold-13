/obj/structure/stove
	name = "stove"
	desc = "Slowfire stove. Great for cooking and boiling stuff."
	icon = 'dwarfs/icons/structures/workshops.dmi'
	icon_state = "stove_closed_empty"
	density = 1
	anchored = 1
	materials = list(PART_INGOT=/datum/material/iron, PART_STONE=/datum/material/stone)
	light_range = 2
	light_color = "#BB661E"
	var/open = FALSE
	var/fuel = 0
	var/fuel_consumption = 0.5
	var/working = FALSE
	var/heat = 500
	var/list/timers = list(null, null)
	var/cook_time = 10 SECONDS
	/// To remember which is placed where
	var/obj/item/reagent_containers/glass/left_item
	var/obj/item/reagent_containers/glass/right_item

/obj/structure/stove/Initialize()
	. = ..()
	if(working)
		START_PROCESSING(SSprocessing, src)
	set_light_on(working)
	update_light()

/obj/structure/stove/Destroy()
	remove_timer(3)
	STOP_PROCESSING(SSprocessing, src)
	left_item = null
	right_item = null
	return ..()

/obj/structure/stove/world_save_loaded()
	. = ..()
	left_item = null
	right_item = null
	for(var/obj/item/reagent_containers/glass/G in contents)
		if(!left_item)
			left_item = G
		else if(!right_item)
			right_item = G
	set_light_on(working)
	update_light()
	update_appearance()
	if(working)
		START_PROCESSING(SSprocessing, src)
		start_cooking()

/obj/structure/stove/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_INGOT], materials[PART_STONE]))

/obj/structure/stove/examine(mob/user)
	. = ..()
	. += "<hr>"
	. += span_notice("Alt-click to toggle open.")

/obj/structure/stove/update_icon_state()
	. = ..()
	give_off_smoke(/particles/smoke/campfire/stove, working ? 0.2 : 0)
	if(working)
		icon_state = "stove_working"
	else if(open)
		if(fuel)
			icon_state = "stove_open_fueled"
		else
			icon_state = "stove_open_empty"
	else
		if(fuel)
			icon_state = "stove_closed_fueled"
		else
			icon_state = "stove_closed_empty"

/obj/structure/stove/update_overlays()
	. = ..()
	if(!contents.len)
		return
	if(left_item)
		var/mutable_appearance/M
		if(istype(left_item, /obj/item/reagent_containers/glass/cooking_pot))
			var/obj/item/reagent_containers/glass/cooking_pot/P = left_item
			M = mutable_appearance(left_item.icon, "[P.open ? "cooking_pot_world_open" : "cooking_pot_world_closed"]")
			if(P.reagents.total_volume && P.open)
				var/mutable_appearance/O = mutable_appearance('dwarfs/icons/items/kitchen.dmi', "cooking_pot_world_overlay")
				O.color = mix_color_from_reagents(P.reagents.reagent_list)
				M.overlays+=O
		else
			M = mutable_appearance(left_item.icon, "skillet_world")
		M.pixel_x = clamp(10 - 16, -(world.icon_size/2), world.icon_size/2)
		.+=M
	if(right_item)
		var/mutable_appearance/M
		if(istype(right_item, /obj/item/reagent_containers/glass/cooking_pot))
			var/obj/item/reagent_containers/glass/cooking_pot/P = right_item
			M = mutable_appearance(right_item.icon, "[P.open ? "cooking_pot_world_open" : "cooking_pot_world_closed"]")
			if(P.reagents.total_volume && P.open)
				var/mutable_appearance/O = mutable_appearance('dwarfs/icons/items/kitchen.dmi', "cooking_pot_world_overlay")
				O.color = mix_color_from_reagents(P.reagents.reagent_list)
				M.overlays+=O
		else
			M = mutable_appearance(right_item.icon, "skillet_world")
		M.pixel_x = clamp(24 - 16, -(world.icon_size/2), world.icon_size/2)
		.+=M

/obj/structure/stove/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/reagent_containers/glass/cooking_pot) || istype(I, /obj/item/reagent_containers/glass/pan))
		if(left_item)
			to_chat(user, span_warning("This place is already occupied by [left_item]."))
			return TRUE
		if(!user.transferItemToLoc(I, src))
			return TRUE
		left_item = I
		update_appearance()
		if(working)
			start_cooking(I, 1, user)
	else if(I.get_temperature())
		if(!fuel)
			to_chat(user, span_warning("[src] has no fuel."))
			return TRUE
		if(open)
			to_chat(user, span_warning("[src] has to be closed first."))
			return TRUE
		if(working)
			to_chat(user, span_warning("[src] is already lit."))
			return TRUE
		working = TRUE
		START_PROCESSING(SSprocessing, src)
		set_light_on(TRUE)
		update_light()
		update_appearance()
		to_chat(user, span_notice("You light up [src]."))
		playsound(src, 'dwarfs/sounds/effects/ignite.ogg', 50, TRUE)
		start_cooking(user=user)
	else if(I.get_fuel())
		if(!open)
			to_chat(user, span_warning("[src] has to be opened first."))
			return
		if(!user.temporarilyRemoveItemFromInventory(I))
			return
		fuel += I.get_fuel()
		leave_ash(I)
		user.visible_message(span_notice("[user] throws [I] into [src]."), span_notice("You throw [I] into [src]."))
		qdel(I)
		update_appearance()
	else if(working && I.is_drainable())
		if(!I.reagents.remove_reagent(/datum/reagent/water, rand(8, 15)))
			to_chat(user, span_warning("\The [I] does not contain enough water to extinguish [src]."))
			return
		to_chat(user, span_notice("You extinguish \the [src]."))
		playsound(src, 'dwarfs/sounds/effects/extinguish.ogg', 60, TRUE)
		working = FALSE
		STOP_PROCESSING(SSprocessing, src)
		set_light_on(FALSE)
		update_light()
		update_appearance()
		remove_timer(3)
	else
		. = ..()

/obj/structure/stove/attackby_secondary(obj/item/I, mob/user, params)
	. = SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
	if(istype(I, /obj/item/reagent_containers/glass/cooking_pot) || istype(I, /obj/item/reagent_containers/glass/pan))
		if(right_item)
			to_chat(user, span_warning("This place is already occupied by [right_item]."))
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		if(!user.transferItemToLoc(I, src))
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		right_item = I
		update_appearance()
		if(working)
			start_cooking(I, 2, user)
	else
		. = ..()

/obj/structure/stove/attack_hand(mob/user)
	if(!left_item)
		return
	var/obj/item/taken = left_item
	if(!user.put_in_active_hand(taken, FALSE, FALSE))
		taken.forceMove(get_turf(src))
		if(storey_of(src))
			taken.set_storey(storey_of(src))
	left_item = null
	update_appearance()
	remove_timer(1)

/obj/structure/stove/attack_hand_secondary(mob/user, list/modifiers)
	. = SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
	if(!right_item)
		return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
	var/obj/item/taken = right_item
	if(!user.put_in_active_hand(taken, FALSE, FALSE))
		taken.forceMove(get_turf(src))
		if(storey_of(src))
			taken.set_storey(storey_of(src))
	right_item = null
	update_appearance()
	remove_timer(2)

/obj/structure/stove/AltClick(mob/user)
	if(!CanReach(user))
		return
	if(working)
		to_chat(user, span_warning("Cannot open while [src] is working."))
		return
	open = !open
	user.limb_lid(src, "open door")
	update_appearance()
	to_chat(user, span_notice("You [open?"open":"close"] [src]."))
	playsound(src, 'dwarfs/sounds/structures/toggle_open.ogg', 50, TRUE)

/obj/structure/stove/process(delta_time)
	if(!working)
		return PROCESS_KILL
	if(prob(20))
		playsound(src, 'dwarfs/sounds/effects/fire_cracking_short.ogg', 100, TRUE)
	if(!fuel)
		working = FALSE
		set_light_on(FALSE)
		update_light()
		visible_message(span_notice("[src]'s flames die out."))
		update_appearance()
		remove_timer(3)
		return PROCESS_KILL
	fuel = max(fuel - fuel_consumption * delta_time, 0)

/obj/structure/stove/proc/remove_timer(item_slot)
	switch(item_slot)
		if(1,2)
			if(timers[item_slot])
				deltimer(timers[item_slot])
				timers[item_slot] = null
		if(3)
			for(var/i=1;i<=2;i++)
				if(timers[i])
					deltimer(timers[i])
					timers[i] = null


/obj/structure/stove/proc/start_cooking(obj/item/I=null, item_slot=null, mob/user)
	if(item_slot && I)
		remove_timer(item_slot)
		timers[item_slot] = addtimer(CALLBACK(src, PROC_REF(try_cook), I, user), cook_time, TIMER_STOPPABLE)
	else
		if(left_item)
			remove_timer(1)
			timers[1] = addtimer(CALLBACK(src, PROC_REF(try_cook), left_item, user), cook_time, TIMER_STOPPABLE)
		if(right_item)
			remove_timer(2)
			timers[2] = addtimer(CALLBACK(src, PROC_REF(try_cook), right_item, user), cook_time, TIMER_STOPPABLE)

/obj/structure/stove/proc/try_cook(obj/item/I, mob/user)
	if(left_item == I)
		timers[1] = null
	else if(right_item == I)
		timers[2] = null
	if(QDELETED(src) || QDELETED(I) || I.loc != src || !working)
		return
	var/list/possible_recipes = list()
	if(istype(I, /obj/item/reagent_containers/glass/cooking_pot))
		possible_recipes = subtypesof(/datum/cooking_recipe/pot)
	else if(istype(I, /obj/item/reagent_containers/glass/pan))
		possible_recipes = subtypesof(/datum/cooking_recipe/pan)
	var/datum/cooking_recipe/R = find_recipe(possible_recipes, I.contents, I.reagents.reagent_list)
	if(!R?.result)
		return
	for(var/atom/movable/AM as anything in I.contents.Copy())
		qdel(AM)
	I.reagents.clear_reagents()
	update_appearance()
	I.update_appearance()
	var/obj/item/food/F = storey_new(R.result, get_turf(src), storey_of(src))
	if(F)
		F.apply_material(I.materials)
		record_created_wealth(F)
	if(user && !QDELETED(user))
		user.adjust_experience(/datum/skill/cooking, R.exp_gain)
	if(R.consume_container)
		if(left_item == I)
			left_item = null
		else if(right_item == I)
			right_item = null
		qdel(I)
	update_appearance()

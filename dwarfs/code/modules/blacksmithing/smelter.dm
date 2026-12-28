/obj/structure/smelter
	name = "smelter"
	desc = "Smelts that precious mineral you mined into useful ingot."
	icon = 'dwarfs/icons/structures/workshops.dmi'
	icon_state = "smelter"
	density = TRUE
	anchored = TRUE
	light_range = 3
	light_color = "#BB661E"
	materials = /datum/material/stone
	particles = new/particles/smoke/smelter
	/// Alist of smelted item type containing a list of materials and amount of smelted ingots
	var/list/smelting_buffer = list()
	/// Whether the smelter is turned on
	var/working = FALSE
	/// How much fuel do we have
	var/fuel = 0
	/// How much fuel do we consume per second
	var/fuel_consumption = 0.5
	/// How long does it take to smelt 1 ingot
	var/smelting_time = 30 SECONDS
	/// Max items you can put in queue
	var/max_items = 5
	/// Internal timerid for smelting
	var/timerid

/obj/structure/smelter/Initialize()
	. = ..()
	if(working)
		START_PROCESSING(SSprocessing, src)
	set_light_on(working)
	update_light()

/obj/structure/smelter/Destroy()
	remove_timer()
	STOP_PROCESSING(SSprocessing, src)
	return ..()

/obj/structure/smelter/world_save_loaded()
	. = ..()
	particles.spawning = working ? 0.3 : 0
	set_light_on(working)
	update_light()
	if(working)
		START_PROCESSING(SSprocessing, src)
		if(contents.len)
			start_timer()

/obj/structure/smelter/world_save_extra()
	. = ..()
	if(length(smelting_buffer))
		. = list("buffer" = smelting_buffer)

/obj/structure/smelter/world_save_extra_loaded(list/extra)
	. = ..()
	var/list/buffer = SSworld_save.load_value(extra["buffer"])
	for(var/smelted_type in buffer)
		var/list/amounts = buffer[smelted_type]
		if(!ispath(smelted_type, /obj) || !islist(amounts))
			continue
		for(var/smelted_material in amounts)
			if(ispath(smelted_material, /datum/material) && isnum(amounts[smelted_material]))
				add_smeted_amount(smelted_type, smelted_material, amounts[smelted_material])

/obj/structure/smelter/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/smelter/examine(mob/user)
	. = ..()
	if(contents.len)
		. += "<br>\The [src] is smelting \a [contents[1]]."
	else
		. += "<br>\The [src] is empty!"

/obj/structure/smelter/update_icon_state()
	. = ..()
	if(working)
		icon_state = "smelter_working"
	else if(fuel)
		icon_state = "smelter_fueled"
	else
		icon_state = "smelter"

/obj/structure/smelter/proc/smelted_thing()
	timerid = null
	if(!contents.len)
		return
	var/obj/item/I = contents[1]
	I.forceMove(get_turf(src))
	if(storey_of(src))
		I.set_storey(storey_of(src))
	if(contents.len)
		start_timer()

/obj/structure/smelter/proc/start_timer()
	// Sanity check. We never should have more than one timer running
	if(timerid)
		return
	timerid = addtimer(CALLBACK(src, PROC_REF(smelted_thing)), smelting_time, TIMER_STOPPABLE)

/obj/structure/smelter/proc/remove_timer()
	if(timerid)
		deltimer(timerid)
		timerid = null

/obj/structure/smelter/proc/add_smeted_amount(smelted_type, smelted_material, smelted_amount)
	if(!(smelted_type in smelting_buffer))
		smelting_buffer[smelted_type] = list()
	smelting_buffer[smelted_type][smelted_material] += smelted_amount

/obj/structure/smelter/proc/check_smelting_buffer()
	for(var/smelted_type in smelting_buffer)
		for(var/smelted_material in smelting_buffer[smelted_type])
			var/smelted_amount = &smelting_buffer[smelted_type][smelted_material]
			while((*smelted_amount) >= 1)
				var/obj/O = new smelted_type(src)
				O.apply_material(smelted_material)
				O.update_stats()
				record_created_wealth(O)
				(*smelted_amount)--

/obj/structure/smelter/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent == INTENT_HARM)
		return ..()
	if(I.is_smeltable())
		if(contents.len >= max_items)
			to_chat(user, span_warning("[src] is full!"))
			return
		if(!I.can_smelt())
			to_chat(user, span_warning("Cannot smelt [I]."))
			return
		to_chat(user, span_notice("You place [I] into [src]."))
		var/is_smelting = contents.len // if there's an ingot inside, we already have a timer running
		add_smeted_amount(I.get_smelted_type(), I.get_smelted_materials(), I.get_smelted_amount())
		check_smelting_buffer()
		I.smelt()
		// if smelter is turned on and we didn't have an ingot inside but we do now, start a timer
		if(working && contents.len && !is_smelting)
			start_timer()
	else if(I.get_temperature())
		if(!fuel)
			to_chat(user, span_warning("[src] has no fuel."))
			return
		if(working)
			to_chat(user, span_warning("[src] is already lit."))
			return
		set_light_on(TRUE)
		update_light()
		to_chat(user, span_notice("You light up [src]."))
		playsound(src, 'dwarfs/sounds/effects/ignite.ogg', 50, TRUE)
		working = TRUE
		START_PROCESSING(SSprocessing, src)
		particles.spawning = 0.3
		if(contents.len)
			start_timer()
		update_appearance()
	else if(I.get_fuel())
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
		particles.spawning = 0
		set_light_on(FALSE)
		update_light()
		update_appearance()
		remove_timer()
	else
		. = ..()

/obj/structure/smelter/process(delta_time)
	if(!working)
		return PROCESS_KILL
	if(prob(20))
		playsound(src, 'dwarfs/sounds/effects/fire_cracking_short.ogg', 100, TRUE)
	if(!fuel)
		working = FALSE
		set_light_on(FALSE)
		update_light()
		update_appearance()
		remove_timer()
		particles.spawning = 0
		return PROCESS_KILL
	fuel = max(fuel - fuel_consumption * delta_time, 0)

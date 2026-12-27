/obj/structure/forge
	name = "forge"
	desc = "Heats up various things, sometimes even ingots."
	icon = 'dwarfs/icons/structures/32x64.dmi'
	icon_state = "forge"
	light_range = 6
	light_color = "#BB661E"
	density = TRUE
	anchored = TRUE
	materials = /datum/material/stone
	particles = new/particles/smoke/forge
	var/fuel = 0
	var/fuel_consumption = 0.5 // consumes x fuel per second
	var/working = FALSE

/obj/structure/forge/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/forge/update_icon_state()
	. = ..()
	if(working)
		icon_state = "forge_working"
	else if(fuel)
		icon_state = "forge_fueled"
	else
		icon_state = "forge"

/obj/structure/forge/Initialize(mapload)
	. = ..()
	if(working)
		START_PROCESSING(SSprocessing, src)
	set_light_on(working)
	update_light()

/obj/structure/forge/Destroy(force)
	STOP_PROCESSING(SSprocessing, src)
	return ..()

/// A save keeps that it burned, not its light and smoke.
/obj/structure/forge/world_save_loaded()
	. = ..()
	particles.spawning = working ? 0.5 : 0
	if(working)
		START_PROCESSING(SSprocessing, src)
	set_light_on(working)
	update_light()

/obj/structure/forge/process(delta_time)
	if(!working)
		return PROCESS_KILL
	if(prob(20))
		playsound(src, 'dwarfs/sounds/effects/fire_cracking_short.ogg', 100, TRUE)
	if(!fuel)
		particles.spawning = 0
		working = FALSE
		update_appearance()
		set_light_on(FALSE)
		update_light()
		return PROCESS_KILL
	fuel = clamp(fuel-fuel_consumption*delta_time, 0, fuel)

/obj/structure/forge/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent == INTENT_HARM)
		return ..()
	if(I.get_fuel())
		if(!user.temporarilyRemoveItemFromInventory(I))
			return
		user.visible_message(span_notice("[user] throws [I] into [src]."), span_notice("You throw [I] into [src]."))
		fuel+=I.get_fuel()
		leave_ash(I)
		qdel(I)
		update_appearance()
	else if(I.get_temperature())
		if(working)
			to_chat(user, span_warning("[src] is already lit."))
			return
		if(!fuel)
			to_chat(user, span_warning("[src] has no fuel."))
			return
		particles.spawning = 0.5
		working = TRUE
		START_PROCESSING(SSprocessing, src)
		set_light_on(TRUE)
		update_light()
		update_appearance()
		to_chat(user, span_notice("You light up [src]."))
		playsound(src, 'dwarfs/sounds/effects/ignite.ogg', 50, TRUE)
	else if(istype(I, /obj/item/tongs))
		if(!working)
			to_chat(user, span_warning("[src] has to be lit up first."))
			return
		if(I.contents.len)
			if(istype(I.contents[I.contents.len], /obj/item/ingot))
				if(I.use_tool(src, user, 2 SECONDS) && !QDELETED(src) && !QDELETED(I) && !QDELETED(user) && working && I.contents.len)
					var/obj/item/ingot/N = I.contents[I.contents.len]
					if(istype(N))
						N.set_temp(350)
						to_chat(user, span_notice("You heat up [N]."))
		else
			to_chat(user, span_warning("[I] has nothing to heat up."))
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
	else
		return ..()

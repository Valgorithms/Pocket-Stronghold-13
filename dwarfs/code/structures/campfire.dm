/// Logs burning in a ring of stones. It gives light, takes wood, and goes out when the wood
/// is gone or water is poured on it.
/obj/structure/campfire
	name = "campfire"
	desc = "Logs in a ring of stones."
	icon = 'dwarfs/icons/structures/camp.dmi' // tools/sprites/create_camp.py
	icon_state = "fire_ring"
	anchored = TRUE
	density = TRUE
	pass_flags_self = PASSTABLE
	layer = BELOW_OBJ_LAYER
	light_color = "#ffb46a"
	light_range = 7
	light_power = 1.8
	light_on = FALSE
	/// Minutes it still burns for.
	var/fuel = 0
	var/burning = FALSE

/obj/structure/campfire/lit
	fuel = 60
	burning = TRUE

/// What still smoulders after a great fire. It needs no more wood than there is.
/obj/structure/campfire/embers
	name = "smouldering wood"
	desc = "It has burned for days."
	icon = 'dwarfs/icons/structures/debris.dmi'
	icon_state = "planks_small"
	density = FALSE
	light_range = 4
	light_power = 1.2
	materials = /datum/material/wood/pine/treated
	fuel = INFINITY
	burning = TRUE

/obj/structure/campfire/embers/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/campfire/embers/lay_fire()
	return burning ? list(fire_layer("small_flames", TRUE)) : list()

/obj/structure/campfire/Initialize(mapload)
	. = ..()
	START_PROCESSING(SSobj, src)
	set_burning(burning)

/obj/structure/campfire/Destroy(force)
	STOP_PROCESSING(SSobj, src)
	return ..()

/obj/structure/campfire/world_save_loaded()
	. = ..()
	set_burning(burning)

/obj/structure/campfire/proc/set_burning(now)
	burning = now && fuel > 0
	set_light_on(burning)
	update_light()
	update_appearance()

/// One layer of the fire. moving: it has several states that begin at another frame, so that
/// two fires don't flicker in step.
/obj/structure/campfire/proc/fire_layer(state, moving = FALSE)
	if(moving)
		state += "[hex2num(copytext(REF(src), -4, -1)) % 3 + 1]"
	var/mutable_appearance/drawn = mutable_appearance('dwarfs/icons/structures/camp.dmi', state)
	drawn.appearance_flags = RESET_COLOR
	return drawn

/// What lies in the ring, from the back to the front.
/obj/structure/campfire/proc/lay_fire()
	. = list()
	if(fuel > 0)
		. += fire_layer(burning ? "fire_logs_lit" : "fire_logs")
	if(burning)
		. += fire_layer("fire_flames", TRUE)
	. += fire_layer("fire_stones")

/obj/structure/campfire/update_overlays()
	. = ..()
	. += lay_fire()

/obj/structure/campfire/process(delta_time)
	if(!burning)
		return
	fuel -= delta_time / 60
	if(fuel <= 0)
		fuel = 0
		set_burning(FALSE)
	else if(DT_PROB(2, delta_time))
		playsound(src, 'dwarfs/sounds/effects/fire_cracking_short.ogg', 60, TRUE)

/obj/structure/campfire/examine(mob/user)
	. = ..()
	if(!burning)
		. += span_notice((fuel > 0 ? "It is not lit." : "Only ash is left. It needs wood."))
	else if(fuel < 5)
		. += span_notice("It is burning low.")

/obj/structure/campfire/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent == INTENT_HARM)
		return ..()
	if(I.get_fuel())
		user.visible_message(span_notice("[user] lays [I] on [src]."), span_notice("You lay [I] on [src]."))
		fuel += I.get_fuel() / 5 // a log burns for ten minutes
		qdel(I)
		update_appearance()
		return TRUE
	if(I.get_temperature())
		if(burning || fuel <= 0)
			to_chat(user, span_warning((burning ? "[src] burns already." : "[src] has no wood.")))
			return TRUE
		user.visible_message(span_notice("[user] lights [src]."), span_notice("You light [src]."))
		playsound(src, 'dwarfs/sounds/effects/ignite.ogg', 50, TRUE)
		set_burning(TRUE)
		return TRUE
	if(burning && I.is_drainable() && I.reagents.remove_reagent(/datum/reagent/water, 10))
		user.visible_message(span_notice("[user] pours water on [src]."), span_notice("You pour water on [src]."))
		extinguish()
		return TRUE
	return ..()

/obj/structure/campfire/extinguish()
	. = ..()
	if(burning)
		playsound(src, 'dwarfs/sounds/effects/extinguish.ogg', 60, TRUE)
		set_burning(FALSE)

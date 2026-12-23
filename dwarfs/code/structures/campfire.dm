/// Seconds a pot or a pan takes over a fire.
#define CAMPFIRE_COOKING 15

/// Logs burning in a ring of stones. It gives light, takes wood, cooks what is in a pot or a
/// pan, and goes out when the wood is gone or water is poured on it.
/obj/structure/campfire
	name = "campfire"
	desc = "Logs in a ring of stones."
	icon = 'dwarfs/icons/structures/debris.dmi'
	icon_state = "rock_small"
	anchored = TRUE
	density = TRUE
	pass_flags_self = PASSTABLE
	layer = BELOW_OBJ_LAYER
	light_color = LIGHT_COLOR_FIRE
	light_range = 5
	light_power = 1
	light_on = FALSE
	materials = /datum/material/stone
	/// Minutes it still burns for.
	var/fuel = 0
	var/burning = FALSE
	/// What the wood is, and how large the flame is.
	var/wood = "log"
	var/flame_size = 1
	/// The pot or pan over it, the seconds that has been there, and who put it there.
	var/obj/item/reagent_containers/glass/pot
	var/cooked = 0
	var/datum/weakref/cook

/obj/structure/campfire/lit
	fuel = 60
	burning = TRUE

/// What still smoulders after a great fire. It needs no more wood than there is.
/obj/structure/campfire/embers
	name = "smouldering wood"
	desc = "It has burned for days."
	icon_state = "planks_small"
	density = FALSE
	light_range = 3
	light_power = 0.7
	materials = /datum/material/wood/pine/treated
	fuel = INFINITY
	burning = TRUE
	wood = null
	flame_size = 0.6

/obj/structure/campfire/Initialize(mapload)
	. = ..()
	START_PROCESSING(SSobj, src)
	set_burning(burning)

/obj/structure/campfire/Destroy(force)
	STOP_PROCESSING(SSobj, src)
	return ..()

/obj/structure/campfire/world_save_loaded()
	. = ..()
	pot = locate() in src
	set_burning(burning)

/obj/structure/campfire/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/campfire/proc/set_burning(now)
	burning = now && fuel > 0
	set_light_on(burning)
	update_light()
	update_appearance()

/obj/structure/campfire/update_overlays()
	. = ..()
	if(wood && fuel > 0)
		var/icon/logs = create_material_icon(null, 'dwarfs/icons/items/components.dmi', null, /datum/material/wood/pine)
		for(var/angle in list(25, -40))
			var/mutable_appearance/laid = mutable_appearance(logs, wood)
			laid.transform = turn(matrix().Scale(0.8), angle)
			laid.appearance_flags = RESET_COLOR | PIXEL_SCALE
			. += laid
	if(burning)
		// Fires differ, so that two of them don't flicker in step.
		var/mutable_appearance/flame = mutable_appearance('icons/effects/fire.dmi', "flame[hex2num(copytext(REF(src), -4, -1)) % FIRE_FLAME_STATES + 1]")
		flame.transform = matrix().Scale(flame_size)
		flame.pixel_y = 6 * flame_size
		flame.appearance_flags = RESET_COLOR | PIXEL_SCALE
		. += flame
	if(pot)
		var/mutable_appearance/hung = mutable_appearance(pot.icon, istype(pot, /obj/item/reagent_containers/glass/pan) ? "skillet_world" : "cooking_pot_world_open")
		hung.pixel_y = 9
		hung.appearance_flags = RESET_COLOR | PIXEL_SCALE
		if(pot.reagents.total_volume && istype(pot, /obj/item/reagent_containers/glass/cooking_pot))
			var/mutable_appearance/broth = mutable_appearance('dwarfs/icons/items/kitchen.dmi', "cooking_pot_world_overlay")
			broth.color = mix_color_from_reagents(pot.reagents.reagent_list)
			hung.overlays += broth
		. += hung

/obj/structure/campfire/process(delta_time)
	if(!burning)
		return
	fuel -= delta_time / 60
	if(fuel <= 0)
		fuel = 0
		set_burning(FALSE)
		return
	if(pot && (length(pot.contents) || pot.reagents.total_volume))
		cooked += delta_time
		if(cooked >= CAMPFIRE_COOKING && length(pot.contents))
			cook_pot()
	if(DT_PROB(2, delta_time))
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
	if(istype(I, /obj/item/reagent_containers/glass/cooking_pot) || istype(I, /obj/item/reagent_containers/glass/pan))
		if(pot)
			to_chat(user, span_warning("[pot] hangs over it already."))
		else if(user.transferItemToLoc(I, src))
			user.visible_message(span_notice("[user] hangs [I] over [src]."), span_notice("You hang [I] over [src]."))
			hang(I, user)
		return TRUE
	if(pot && (istype(I, /obj/item/food) || istype(I, /obj/item/growable)))
		pot.attackby(I, user, params)
		cooked = 0
		cook = WEAKREF(user)
		return TRUE
	var/obj/item/reagent_containers/vessel = I
	if(pot && istype(vessel) && I.is_drainable() && I.reagents.total_volume)
		var/poured = I.reagents.trans_to(pot, vessel.amount_per_transfer_from_this || 10, transfered_by = user)
		to_chat(user, (poured ? span_notice("You pour some of [I] into [pot].") : span_warning("[pot] is full.")))
		update_appearance()
		return TRUE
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

/obj/structure/campfire/attack_hand(mob/living/user, list/modifiers)
	if(!pot)
		return ..()
	var/obj/item/taken = pot
	user.put_in_hands(taken)
	to_chat(user, span_notice("You take [taken] off [src]."))
	return TRUE

/obj/structure/campfire/Exited(atom/movable/gone, direction)
	. = ..()
	if(gone == pot)
		pot = null
		update_appearance()

/// Hangs a pot or a pan that is already inside over the fire.
/obj/structure/campfire/proc/hang(obj/item/reagent_containers/glass/thing, mob/user)
	pot = thing
	cooked = 0
	cook = user && WEAKREF(user)
	update_appearance()

/// What was in the pot is done.
/obj/structure/campfire/proc/cook_pot()
	cooked = 0
	var/kind = istype(pot, /obj/item/reagent_containers/glass/pan) ? /datum/cooking_recipe/pan : /datum/cooking_recipe/pot
	var/datum/cooking_recipe/recipe = find_recipe(subtypesof(kind), pot.contents, pot.reagents.reagent_list)
	QDEL_LAZYLIST(pot.contents)
	pot.reagents.clear_reagents()
	pot.update_appearance()
	var/obj/item/food/meal = new recipe.result(drop_location())
	meal.apply_material(pot.materials)
	visible_message(span_notice("[meal] is done."))
	var/mob/living/who = cook?.resolve()
	who?.adjust_experience(/datum/skill/cooking, recipe.exp_gain)
	if(recipe.consume_container)
		qdel(pot)
	update_appearance()

#undef CAMPFIRE_COOKING

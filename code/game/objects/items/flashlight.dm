/obj/item/flashlight
	name = "flashlight"
	desc = "A source of light in the dark."
	custom_price = PAYCHECK_EASY
	icon = 'dwarfs/icons/items/equipment.dmi'
	icon_state = "flashlight"
	inhand_icon_state = "flashlight"
	worn_icon_state = "flashlight"
	w_class = WEIGHT_CLASS_SMALL
	flags_1 = CONDUCT_1
	light_system = MOVABLE_LIGHT_DIRECTIONAL
	light_range = 4
	light_power = 1
	light_on = FALSE
	light_color = "#ffeac1"
	var/on = FALSE
	var/sound_on = 'sound/weapons/magin.ogg'
	var/sound_off = 'sound/weapons/magout.ogg'


/obj/item/flashlight/Initialize()
	. = ..()
	if(icon_state == "[initial(icon_state)]_on")
		on = TRUE
	update_brightness()

/obj/item/flashlight/proc/update_brightness(mob/user)
	if(on)
		icon_state = "[initial(icon_state)]_on"
	else
		icon_state = initial(icon_state)
	set_light_on(on)
	if(light_system == STATIC_LIGHT)
		update_light()


/obj/item/flashlight/attack_self(mob/user)
	toggle_on(user)
	return TRUE

/obj/item/flashlight/proc/toggle_on(mob/user, enable=null)
	on = isnull(enable) ? !on : enable
	playsound(src, on ? sound_on : sound_off, 40, TRUE)
	update_brightness(user)
	for(var/X in actions)
		var/datum/action/A = X
		A.UpdateButtonIcon()

/obj/item/flashlight/suicide_act(mob/living/carbon/human/user)
	if (user.is_blind())
		user.visible_message(span_suicide("[user] is putting [src] close to [user.p_their()] eyes and turning it on... but [user.p_theyre()] blind!"))
		return SHAME
	user.visible_message(span_suicide("[user] is putting [src] close to [user.p_their()] eyes and turning it on! It looks like [user.p_theyre()] trying to commit suicide!"))
	return (FIRELOSS)

/obj/item/flashlight/attack(mob/living/carbon/M, mob/living/carbon/human/user)
	add_fingerprint(user)
	if(istype(M) && on && (user.zone_selected in list(BODY_ZONE_PRECISE_EYES, BODY_ZONE_PRECISE_MOUTH)))

		if((HAS_TRAIT(user, TRAIT_CLUMSY) || HAS_TRAIT(user, TRAIT_DUMB)) && prob(50))	//too dumb to use flashlight properly
			return ..()	//just hit them in the head

		if(!ISADVANCEDTOOLUSER(user))
			to_chat(user, span_warning("You lack the dexterity to use this!"))
			return

		if(!M.get_bodypart(BODY_ZONE_HEAD))
			to_chat(user, span_warning("[M] has no head!"))
			return

		if(light_power < 1)
			to_chat(user, span_warning("[src] isn't bright enough for this!"))
			return

		switch(user.zone_selected)
			if(BODY_ZONE_PRECISE_EYES)
				if((M.head && M.head.flags_cover & HEADCOVERSEYES) || (M.wear_mask && M.wear_mask.flags_cover & MASKCOVERSEYES) || (M.glasses && M.glasses.flags_cover & GLASSESCOVERSEYES))
					to_chat(user, span_warning("You're going to need to remove that [(M.head && M.head.flags_cover & HEADCOVERSEYES) ? "helmet" : (M.wear_mask && M.wear_mask.flags_cover & MASKCOVERSEYES) ? "mask": "glasses"] first!"))
					return

				var/obj/item/organ/eyes/E = M.getorganslot(ORGAN_SLOT_EYES)
				if(!E)
					to_chat(user, span_warning("[M] has no eyes!"))
					return

				if(M == user)	//they're using it on themselves
					if(M.flash_act(visual = 1))
						M.visible_message(span_notice("[M] directs [src] to [M.p_their()] eyes."), span_notice("You wave the light in front of your eyes! Trippy!"))
					else
						M.visible_message(span_notice("[M] directs [src] to [M.p_their()] eyes."), span_notice("You wave the light in front of your eyes."))
				else
					user.visible_message(span_warning("[user] directs [src] to [M]'s eyes."), \
						span_danger("You direct [src] to [M]'s eyes."))
					if(M.stat == DEAD || (M.is_blind()) || !M.flash_act(visual = 1)) //mob is dead or fully blind
						to_chat(user, span_warning("[M]'s pupils don't react to the light!"))
					else //they're okay!
						to_chat(user, span_notice("[M]'s pupils narrow."))

			if(BODY_ZONE_PRECISE_MOUTH)

				if(M.is_mouth_covered())
					to_chat(user, span_warning("You're going to need to remove that [(M.head && M.head.flags_cover & HEADCOVERSMOUTH) ? "helmet" : "mask"] first!"))
					return

				var/their = M.p_their()

				var/list/mouth_organs = new
				for(var/obj/item/organ/O in M.internal_organs)
					if(O.zone == BODY_ZONE_PRECISE_MOUTH)
						mouth_organs.Add(O)
				var/organ_list = ""
				var/organ_count = LAZYLEN(mouth_organs)
				if(organ_count)
					for(var/I in 1 to organ_count)
						if(I > 1)
							if(I == mouth_organs.len)
								organ_list += ", and "
							else
								organ_list += ", "
						var/obj/item/organ/O = mouth_organs[I]
						organ_list += (O.gender == "plural" ? O.name : " [O.name]")

				if(M == user)
					M.visible_message(span_notice("[M] directs [src] to [their] mouth."), \
					span_notice("You point [src] into your mouth."))
					if(organ_count)
						to_chat(user, span_notice("Inside your mouth [organ_count > 1 ? "are" : "is"] [organ_list]."))
					else
						to_chat(user, span_notice("There's nothing inside your mouth."))

				else
					user.visible_message(span_notice("[user] directs [src] to [M]'s mouth."),\
						span_notice("You direct [src] to [M]'s mouth."))
					if(organ_count)
						to_chat(user, span_notice("Inside [their] mouth [organ_count > 1 ? "are" : "is"] [organ_list]."))
					else
						to_chat(user, span_notice("[M] doesn't have any organs in [their] mouth."))

	else
		return ..()

// FUELED LAMPS

/obj/item/flashlight/fueled
	name = "torch"
	desc = "Torch."
	w_class = WEIGHT_CLASS_SMALL
	light_range = 7 // Pretty bright.
	icon_state = "flare"
	inhand_icon_state = "flare"
	worn_icon_state = "flare"
	actions_types = list()
	heat = 1000
	light_color = LIGHT_COLOR_ORANGE
	light_system = MOVABLE_LIGHT
	sound_on = 'dwarfs/sounds/effects/ignite3.ogg'
	sound_off = 'dwarfs/sounds/effects/extinguish2.ogg'
	/// How many seconds of fuel we have left
	var/fuel = 0
	var/icon_state_burned
	var/can_disable = FALSE

/obj/item/flashlight/fueled/Initialize()
	. = ..()
	fuel = rand(1600, 2000)

/obj/item/flashlight/fueled/Destroy()
	. = ..()
	STOP_PROCESSING(SSobj, src)

/// A save keeps whether it burned, not its light.
/obj/item/flashlight/fueled/world_save_loaded()
	. = ..()
	if(on)
		START_PROCESSING(SSobj, src)
	else
		STOP_PROCESSING(SSobj, src)
	update_brightness()

/obj/item/flashlight/fueled/toggle_on(mob/user, enable)
	. = ..()
	if(on)
		damtype = BURN
		START_PROCESSING(SSobj, src)
	else
		STOP_PROCESSING(SSobj, src)
		turned_off()

/obj/item/flashlight/fueled/process(delta_time)
	open_flame(heat)
	fuel = max(fuel -= delta_time, 0)
	if(fuel <= 0 || !on)
		toggle_on(null, FALSE)
		if(!fuel)
			if(icon_state_burned)
				icon_state = "[initial(icon_state)]_burned"
			else
				icon_state = "[initial(icon_state)]"

/obj/item/flashlight/fueled/ignition_effect(atom/A, mob/user)
	. = fuel && on ? span_notice("[user] ignites [A.name] with [src.name].")  : ""

/obj/item/flashlight/fueled/proc/turned_off()
	on = FALSE
	damtype = initial(src.damtype)
	if(ismob(loc))
		var/mob/U = loc
		update_brightness(U)
		U.regenerate_icons() // because we don't know where the worn item is
	else if(isobj(loc)) // lanterns can be on fences and need to be updated when they run out
		update_brightness(null)
		var/obj/O = loc
		O.update_appearance()
	else
		update_brightness(null)

/obj/item/flashlight/fueled/update_brightness(mob/user = null)
	..()
	if(on)
		inhand_icon_state = "[initial(inhand_icon_state)]_on"
	else
		inhand_icon_state = "[initial(inhand_icon_state)]"

/obj/item/flashlight/fueled/attack_self(mob/user)

	// Usual checks
	if(fuel <= 0)
		to_chat(user, span_warning("[src] doesn't have any fuel!"))
		return
	if(on && !can_disable)
		to_chat(user, span_warning("[src] is already burning!"))
		return

	. = ..()
	if(.)
		user.visible_message(span_notice("[user] [on ? "ignites" : "extinguishes"] [src].") , span_notice("You [on ? "ignite" : "extinguish"] [src]."))

/obj/item/flashlight/fueled/get_temperature()
	return on * heat

/obj/item/flashlight/fueled/torch
	name = "torch"
	desc = "Uhghh!"
	w_class = WEIGHT_CLASS_BULKY
	light_range = 5
	icon_state = "torch"
	icon_state_burned = "torch_burned"
	inhand_icon_state = "torch"
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	light_color = LIGHT_COLOR_ORANGE
	light_system = MOVABLE_LIGHT

/obj/item/flashlight/fueled/torch/Initialize()
	. = ..()
	fuel = rand(8000, 9000)

/obj/item/flashlight/fueled/torch/turned_off()
	. = ..()
	if(istype(loc, /obj/structure/sconce))
		loc.update_appearance()

/obj/item/flashlight/fueled/torch/lit

/obj/item/flashlight/fueled/torch/lit/Initialize()
	. = ..()
	on = TRUE
	update_brightness()
	START_PROCESSING(SSobj, src)

/obj/item/flashlight/fueled/torch/attackby(obj/item/I, mob/user, params)
	if(!fuel && (istype(I, /obj/item/growable/cave_wheat) || istype(I, /obj/item/growable/barley)))
		fuel = rand(8000, 9000)
		to_chat(user, span_notice("You add [I] to [src] making it usable once again."))
		icon_state = "torch"
	else
		. = ..()

/obj/item/flashlight/fueled/candle
	name = "candle"
	desc = "A tallow candle. Light it with anything that burns."
	w_class = WEIGHT_CLASS_TINY
	light_range = 3
	icon_state = "candle"
	inhand_icon_state = "candle"
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	light_color = LIGHT_COLOR_YELLOW
	light_system = MOVABLE_LIGHT
	can_disable = TRUE

/obj/item/flashlight/fueled/candle/turned_off()
	if(fuel <= 0)
		qdel(src) // candle disappears once it's burned out

/obj/item/flashlight/fueled/lantern
	name = "lantern"
	icon_state = "lantern"
	inhand_icon_state = "lantern"
	worn_icon_state = "lantern"
	desc = "A casing with a candle inside. Due to it's structure the candle light has higher range."
	worn_icon = 'dwarfs/icons/mob/clothing/belt.dmi'
	light_range = 6			// luminosity when on
	light_system = MOVABLE_LIGHT
	light_color = "#e7c16d"
	slot_flags = ITEM_SLOT_BELT
	materials = /datum/material/iron
	can_disable = TRUE

/obj/item/flashlight/fueled/lantern/lit

/obj/item/flashlight/fueled/lantern/lit/Initialize()
	. = ..()
	fuel = rand(8000, 9000)
	on = TRUE
	update_brightness()
	START_PROCESSING(SSobj, src)

/obj/item/flashlight/fueled/lantern/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/flashlight/fueled/lantern/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/flashlight/fueled/candle))
		if(fuel)
			to_chat(user, span_warning("[src] already has a candle inside."))
			return
		to_chat(user, span_notice("You place a candle inside [src]."))
		var/obj/item/flashlight/fueled/candle/C = I
		fuel += C.fuel
		if(C.on && !on)
			on = TRUE
			damtype = BURN
			update_brightness(user)
			START_PROCESSING(SSobj, src)
		qdel(C)
	else
		. = ..()

/obj/item/flashlight/fueled/lantern/examine(mob/user)
	. = ..()
	. += fuel ? "\nIt has a candle inside." : "\n\The [src] is empty."

/obj/item/flashlight/fueled/lantern/turned_off()
	worn_icon_state = "lantern"
	. = ..()

/obj/item/flashlight/fueled/lantern/update_brightness(mob/user)
	. = ..()
	if(on)
		worn_icon_state = "lantern_on"
	else
		worn_icon_state = "lantern"
		damtype = BLUNT

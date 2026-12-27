/obj/structure/anvil
	name = "anvil"
	desc = "Sturdy enough to withstand all those missed hits."
	icon = 'dwarfs/icons/structures/workshops.dmi'
	icon_state = "anvil"
	density = TRUE
	anchored = TRUE
	materials = /datum/material/iron
	var/obj/item/ingot/current_ingot = null
	var/tmp/next_blow = 0

/obj/structure/anvil/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/anvil/apply_material(list/_materials)
	. = ..()
	name = "[get_material_name(materials)] anvil"

/// A save keeps what lies on it, not that it is being worked.
/obj/structure/anvil/world_save_loaded()
	. = ..()
	current_ingot = locate() in src

/obj/structure/anvil/Destroy()
	current_ingot = null
	return ..()

/obj/structure/anvil/update_overlays()
	. = ..()
	if(current_ingot)
		var/mutable_appearance/I = mutable_appearance(create_material_icon(null, 'dwarfs/icons/structures/workshops.dmi', null, current_ingot.materials), "anvil_ingot")
		I.color = current_ingot.get_temperature_color()
		. += I

/// Embers hopping off a glowing ingot under the hammer.
/obj/effect/temp_visual/anvil_sparks
	icon = 'dwarfs/icons/effects/fortress.dmi'
	icon_state = "anvil_sparks"
	randomdir = FALSE
	duration = 7

/obj/structure/anvil/proc/hit(mob/user, obj/item/hammer)
	if(!current_ingot)
		return
	var/mob/living/carbon/human/H = user
	show_blow(user, TRUE)
	if(current_ingot.progress_current == current_ingot.progress_need)
		var/old_value = fortress_item_value(current_ingot)
		current_ingot.progress_current++
		current_ingot.update_stats()
		var/new_value = fortress_item_value(current_ingot)
		if(new_value > old_value && GLOB.fortress)
			GLOB.fortress.add_created_wealth(new_value - old_value)
		playsound(src, 'dwarfs/sounds/tools/anvil/anvil_hit.ogg', 70, TRUE)
		to_chat(user, span_notice("[current_ingot] is ready. Cool it down, or go on with it for finer work."))
	else
		playsound(src, 'dwarfs/sounds/tools/anvil/anvil_hit.ogg', 70, TRUE)
		user.visible_message(span_notice("<b>[user]</b> hits \the anvil with \a hammer.") , \
						span_notice("You hit \the anvil with \a hammer."))
		current_ingot.progress_current++
		if(istype(H))
			var/max_stam_loss = H.get_skill_modifier(/datum/skill/smithing, SKILL_AMOUNT_MAX_MODIFIER)
			H.adjustStaminaLoss(rand(0, max_stam_loss))
			H.adjust_experience(/datum/skill/smithing, rand(1, 4) * current_ingot.grade)

/obj/structure/anvil/proc/miss(mob/user, obj/item/hammer)
	if(!current_ingot)
		return
	show_blow(user, FALSE)
	current_ingot.durability--
	if(current_ingot.durability <= 0)
		to_chat(user, span_warning("the ingot crumbles into countless metal pieces..."))
		QDEL_NULL(current_ingot)
		for(var/atom/movable/AM as anything in contents.Copy())
			AM.forceMove(drop_location())
			if(storey_of(src))
				AM.set_storey(storey_of(src))
		update_appearance()
		SStgui.close_uis(src)
	playsound(src, 'dwarfs/sounds/tools/anvil/anvil_miss.ogg', 70, TRUE)
	user.visible_message(span_warning("<b>[user]</b> hits \the anvil with \a hammer incorrectly.") , \
						span_warning("You hit \the anvil with \a hammer incorrectly."))
	return

/obj/structure/anvil/attackby(obj/item/I, mob/living/user, params)

	if(user.a_intent == INTENT_HARM)
		return ..()

	if(!ishuman(user))
		to_chat(user, span_warning("My hands are too weak to do this!"))
		return

	if(I.tool_behaviour == TOOL_SMITHING_HAMMER)
		if(current_ingot)
			if(current_ingot.heattemp <= 0)
				update_appearance()
				to_chat(user, span_warning("\The [current_ingot] is too cold to keep working."))
				return
			ui_interact(user)
		else
			to_chat(user, span_warning("Nothing to forge here."))

	else if(istype(I, /obj/item/tongs))
		if(current_ingot)
			if(I.contents.len)
				to_chat(user, span_warning("You are already holding something!"))
				return
			else
				current_ingot.forceMove(I)
				current_ingot = null
				SStgui.close_uis(src)
				to_chat(user, span_notice("You grab the ingot with \the [I]."))
				I.update_appearance()
				update_appearance()
		else
			if(I.contents.len)
				if(current_ingot)
					to_chat(user, span_warning("You are already holding \a [current_ingot]."))
					return
				var/obj/item/ingot/N = I.contents[I.contents.len]
				if(!istype(N))
					return
				N.forceMove(src)
				current_ingot = N
				to_chat(user, span_notice("You place \the [current_ingot] onto \the [src]."))
				update_appearance()
				I.update_appearance()
			else
				to_chat(user, span_warning("Nothing to grab with [I]."))
	else
		return ..()

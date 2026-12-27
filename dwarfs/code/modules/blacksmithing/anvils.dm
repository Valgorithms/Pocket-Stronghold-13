/obj/structure/anvil
	name = "anvil"
	desc = "Sturdy enough to withstand all those missed hits."
	icon = 'dwarfs/icons/structures/workshops.dmi'
	icon_state = "anvil"
	density = TRUE
	anchored = TRUE
	materials = /datum/material/iron
	var/obj/item/ingot/current_ingot = null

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
	QDEL_NULL(forging)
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

/// A blow that lands well. work is how far it brings the piece.
/obj/structure/anvil/proc/hit(mob/user, obj/item/hammer, work = 1)
	if(!current_ingot || current_ingot.progress_current > current_ingot.progress_need)
		return
	show_blow(user, TRUE)
	// A true blow rings clear, the others each a little differently.
	playsound(src, 'dwarfs/sounds/tools/anvil/anvil_hit.ogg', 70, work == 1, frequency = work > 1 ? 50000 : null)
	work = min(work, current_ingot.progress_need + 1 - current_ingot.progress_current)
	current_ingot.progress_current += work
	var/mob/living/carbon/human/H = user
	if(istype(H))
		H.adjustStaminaLoss(rand(0, H.get_skill_modifier(/datum/skill/smithing, SKILL_AMOUNT_MAX_MODIFIER)))
		H.adjust_experience(/datum/skill/smithing, work * rand(1, 4) * current_ingot.grade)
	if(current_ingot.progress_current <= current_ingot.progress_need)
		return
	var/old_value = fortress_item_value(current_ingot)
	current_ingot.shaped = TRUE
	current_ingot.update_stats()
	var/new_value = fortress_item_value(current_ingot)
	if(new_value > old_value && GLOB.fortress)
		GLOB.fortress.add_created_wealth(new_value - old_value)
	to_chat(user, span_notice("[current_ingot] is ready. Cool it down, or go on with it for finer work."))

/// A blow that slides off beside the spot it was meant for.
/obj/structure/anvil/proc/glance(mob/user)
	show_blow(user, FALSE)
	playsound(src, 'dwarfs/sounds/tools/anvil/anvil_miss.ogg', 35, TRUE)

/// A blow on metal that didn't need it.
/obj/structure/anvil/proc/miss(mob/user, obj/item/hammer)
	if(!current_ingot)
		return
	show_blow(user, FALSE)
	playsound(src, 'dwarfs/sounds/tools/anvil/anvil_miss.ogg', 70, TRUE)
	current_ingot.durability--
	if(current_ingot.durability > 0)
		return
	to_chat(user, span_warning("The ingot crumbles into countless metal pieces..."))
	QDEL_NULL(current_ingot)
	for(var/atom/movable/AM as anything in contents.Copy())
		AM.forceMove(drop_location())
		if(storey_of(src))
			AM.set_storey(storey_of(src))
	update_appearance()
	// Long enough to see it fall apart.
	addtimer(CALLBACK(src, PROC_REF(put_window_away)), 2 SECONDS)

/// Closes the window of an anvil on which nothing lies.
/obj/structure/anvil/proc/put_window_away()
	if(!current_ingot)
		SStgui.close_uis(src)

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
				// With the hammer ready in the other hand the work can begin.
				if(current_ingot.heattemp > 0 && user.is_holding_tool(TOOL_SMITHING_HAMMER) && (user.client || ps13_discord_watch_for_mob(user)))
					SStgui.close_uis(src) // it may still show the last piece falling apart
					ui_interact(user)
			else
				to_chat(user, span_warning("Nothing to grab with [I]."))
	else
		return ..()

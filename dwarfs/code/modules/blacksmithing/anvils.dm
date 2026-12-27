#define ANVIL_BLOW_COOLDOWN (0.3 SECONDS)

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

/obj/structure/anvil/Topic(href, list/href_list)
	. = ..()
	if(.)
		return .
	if(!ishuman(usr) || usr.stat != CONSCIOUS || usr.incapacitated() || !within_reach(usr, src, 1) || !usr.is_holding_tool(TOOL_SMITHING_HAMMER))
		usr << browse(null, "window=Anvil")
		return
	var/obj/item/hammer = usr.is_holding_tool(TOOL_SMITHING_HAMMER)
	if(!current_ingot)
		to_chat(usr, span_warning("[src] doesn't have an ingot!"))
		usr << browse(null, "window=Anvil")
		update_appearance()
		return
	if(current_ingot.heattemp <= 0)
		to_chat(usr, span_warning("\The [current_ingot] is too cold to keep working."))
		usr << browse(null, "window=Anvil")
		update_appearance()
		return
	if(current_ingot.hardness > hardness+1)
		to_chat(usr, span_warning("\The [src] is too soft to work on [current_ingot]."))
		usr << browse(null, "window=Anvil")
		return
	if(current_ingot.hardness > hammer.hardness+1)
		to_chat(usr, span_warning("\The [hammer] is too soft to work on [current_ingot]."))
		usr << browse(null, "window=Anvil")
		return
	if(href_list["hit"] || href_list["miss"])
		if(!current_ingot.recipe || current_ingot.progress_current > current_ingot.progress_need)
			usr << browse(null, "window=Anvil")
			return
		if(world.time < next_blow)
			return
		next_blow = world.time + ANVIL_BLOW_COOLDOWN
		if(href_list["hit"])
			hit(usr, hammer)
		else
			miss(usr, hammer)
	else if(href_list["switch_tab"])
		var/selected_tab = href_list["switch_tab"]
		var/i = SSmaterials.smithing_recipes.Find(selected_tab)
		if(i)
			select_recipe(usr, i)
	else if(href_list["select_recipe"])
		var/recipe_type = istext(href_list["select_recipe"]) ? text2path(href_list["select_recipe"]) : null
		usr << browse(null, "window=anvil_select")
		if(!(recipe_type in SSmaterials.smithing_recipes_type))
			return
		if(!current_ingot)
			return
		var/datum/R = SSmaterials.smithing_recipes_type[recipe_type]
		if(!R)
			to_chat(usr, span_warning("You did not decide what to forge yet."))
			return
		if(current_ingot.recipe)
			to_chat(usr, span_warning("Too late to change your mind."))
			return
		current_ingot.recipe = R
		playsound(src, 'dwarfs/sounds/tools/anvil/anvil_hit.ogg', 70, TRUE)
		to_chat(usr, span_notice("You begin to forge..."))

/// Embers hopping off a glowing ingot under the hammer.
/obj/effect/temp_visual/anvil_sparks
	icon = 'dwarfs/icons/effects/fortress.dmi'
	icon_state = "anvil_sparks"
	randomdir = FALSE
	duration = 7

/// Shows user's hammer coming down on the anvil, with embers off the ingot when the blow lands well.
/obj/structure/anvil/proc/show_blow(mob/user, landed)
	user.limb_act("chop", !!(user.active_hand_index % 2))
	if(landed)
		storey_new(/obj/effect/temp_visual/anvil_sparks, get_turf(src), storey_of(src))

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
		to_chat(user, span_notice("[current_ingot] is ready. Hit it again to keep smithing or cool it down."))
		user << browse(null, "window=Anvil")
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
		user << browse(null, "window=Anvil")
	playsound(src, 'dwarfs/sounds/tools/anvil/anvil_miss.ogg', 70, TRUE)
	user.visible_message(span_warning("<b>[user]</b> hits \the anvil with \a hammer incorrectly.") , \
						span_warning("You hit \the anvil with \a hammer incorrectly."))
	return

/obj/structure/anvil/proc/load_slider(obj/item/smithing_hammer/hammer, mob/living/carbon/human/H)
	var/html = file2text('dwarfs/code/modules/blacksmithing/minigames/slider.html')
	var/list/to_replace = list("HITHERE", "MISSHERE", "SPEEDHERE", "WIDTHHERE")
	var/list/replaceble = list("byond://?src=[REF(src)];hit=1", "byond://?src=[REF(src)];miss=1", "[1+current_ingot.grade]", "[20+H.get_skill_modifier(/datum/skill/smithing, SKILL_SMITHING_MODIFIER)+hammer.grade*3]")
	for(var/i in 1 to length(to_replace))
		html = replacetext(html, to_replace[i], replaceble[i])
	return html

/obj/structure/anvil/attackby(obj/item/I, mob/living/user, params)

	if(user.a_intent == INTENT_HARM)
		return ..()

	if(!ishuman(user))
		to_chat(user, span_warning("My hands are too weak to do this!"))
		return

	var/mob/living/carbon/human/H = user

	if(I.tool_behaviour == TOOL_SMITHING_HAMMER)
		var/obj/item/smithing_hammer/hammer = I
		if(current_ingot)
			if(current_ingot.heattemp <= 0)
				update_appearance()
				to_chat(user, span_warning("\The [current_ingot] is too cold to keep working."))
				return
			if(current_ingot.recipe)
				var/height = 30
				var/html = load_slider(hammer, H)
				html = format_text(html)
				if(current_ingot.progress_current <= current_ingot.progress_need)
					var/datum/browser/popup = new(user, "Anvil", "Anvil", 500, height+120)
					popup.set_content(html)
					popup.open()
					return
				if(current_ingot.progress_current > current_ingot.progress_need)
					current_ingot.progress_current = 0
					current_ingot.grade++
					current_ingot.progress_need = round(current_ingot.progress_need * 1.1)
					show_blow(user, TRUE)
					to_chat(user, span_notice("You hit \the anvil with \a [hammer]."))
					playsound(src, 'dwarfs/sounds/tools/anvil/anvil_hit.ogg', 70, TRUE)
					to_chat(user, span_notice("You begin to upgrade \the [current_ingot]."))
			else
				select_recipe(user)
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

/obj/structure/anvil/proc/select_recipe(mob/user, tab=1)
	var/list/dat = list()
	var/selected_tab = SSmaterials.smithing_recipes[tab]

	dat += "<div><center>"

	for(var/category in SSmaterials.smithing_recipes)
		dat += "<a [category == selected_tab ? "class='linkOn'" : ""] href='byond://?src=[REF(src)];switch_tab=[category]'>[category]</a>"

	dat += "</center></div>"
	dat += "<hr>"
	for(var/datum/smithing_recipe/recipe in SSmaterials.smithing_recipes[selected_tab])
		if(recipe.whitelisted_materials && !(current_ingot.materials in recipe.whitelisted_materials))
			continue
		if(recipe.blacklisted_materials && (current_ingot.materials in recipe.blacklisted_materials))
			continue
		dat += "<a href='byond://?src=[REF(src)];select_recipe=[recipe.type]'>[recipe.name]</a><br>"

	var/datum/browser/popup = new(user, "anvil_select", "<div align='center'>What to make?</div>", 300, 450)
	popup.set_content(dat.Join())
	popup.open(FALSE)
	onclose(user, "anvil_select", src)

#undef ANVIL_BLOW_COOLDOWN

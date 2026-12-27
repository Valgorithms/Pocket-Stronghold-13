/// Base class for crafting tables. All of them behave similarly so here we are
/obj/structure/crafter
	name = "basic crafter"
	desc = "If you see this, yell at coders."
	anchored = TRUE
	/// Is somebody interacting with src?
	var/busy = FALSE
	/// Is the recipe ready to be assembled
	var/ready = FALSE
	/// Current selected recipe
	var/datum/crafter_recipe/selected_recipe
	/// What recipe subtypes do we use?
	var/used_recipe_type = /datum/crafter_recipe
	/// What sound is played when a player crafts something
	var/craft_sound = 'dwarfs/sounds/tools/anvil/anvil_hit.ogg'

/obj/structure/crafter/Destroy()
	QDEL_NULL(selected_recipe)
	return ..()

/// The grade an assembled result comes out at: the recipe's quality roll for
/// non-minigame recipes, the highest part grade otherwise, less stress.
/obj/structure/crafter/proc/roll_craft_grade(mob/living/user, datum/crafter_recipe/recipe, obj/item/result, base_grade)
	if(recipe?.affecting_skill && !recipe.minigame && result)
		base_grade = max(base_grade, roll_item_quality(user, recipe.affecting_skill, result))
	if(istype(user, /mob/living/carbon/human))
		GLOB.fortress.satisfy_need(user, NEED_CRAFT)
		GLOB.fortress.satisfy_need(user, NEED_CREATE)
	return max(1, base_grade - GLOB.fortress.stress_grade_penalty(user))

/// Returns highest grade among all items in the contents
/obj/structure/crafter/proc/get_highest_grade(minigame_grade=null)
	if(minigame_grade)
		return minigame_grade
	. = 1
	for(var/obj/I in contents)
		if(I.grade > .)
			. = I.grade

/// Return TRUE/FALSE depending whether the selected recipe requires that item
/obj/structure/crafter/proc/is_item_required(obj/item/I)
	. = FALSE
	for(var/O in selected_recipe.reqs)
		if(istype(I, O))
			return TRUE

/// Check if there are enough items for the assembly, updates the `ready` var and returns the result
/obj/structure/crafter/proc/check_ready()
	. = TRUE
	for(var/type in selected_recipe.reqs)
		if((selected_recipe.reqs[type] - type_amount(type)) > 0)
			. = FALSE
			break
	ready = .

/// Returns an obj inside src by type if there is one, otherwise null
/obj/structure/crafter/proc/get_item_by_type(item_type)
	for(var/obj/O in contents)
		if(istype(O, item_type))
			return O
	return null

/// Returns amount of items inside src by item type
/obj/structure/crafter/proc/type_amount(type)
	. = 0
	for(var/obj/item/I in contents)
		if(istype(I, type))
			if(istype(I, /obj/item/stack))
				var/obj/item/stack/S = I
				.+=S.amount
			else
				.++

/obj/structure/crafter/examine(mob/user)
	. = ..()
	if(selected_recipe)
		.+="<br>[capitalize(selected_recipe.name)] is being assembled."
		if(!ready)
			var/text = "<br>Required:"
			for(var/type in selected_recipe.reqs)
				var/obj/O = type
				var/amount = selected_recipe.reqs[O]
				if(amount - type_amount(O))
					text += "<br>[amount - type_amount(O)] [initial(O.name)]"
			.+=text
		else
			.+="<hr>[capitalize(selected_recipe)] is ready to be assembled."
		if(!contents.len)
			. += "<br>[span_notice("Click it with an empty hand to pick something else.")]"
	else
		.+="<br>[src] is empty!"

/obj/structure/crafter/attack_hand(mob/user)
	if(busy)
		to_chat(user, span_warning("Somebody is already using [src]."))
	else if(ready)
		busy = TRUE
		to_chat(user, span_notice("You start assembling [selected_recipe]..."))
		var/res_grade = selected_recipe.start_crafting(user)

		// minigame was aborted or state changed while yielding
		if(QDELETED(src) || QDELETED(user) || !selected_recipe || !ready || (!res_grade && selected_recipe.minigame))
			busy = FALSE
			return

		res_grade = get_highest_grade(res_grade)
		var/final_grade = res_grade
		var/channel = playsound(src, craft_sound, 60, TRUE)
		var/assembly_time = selected_recipe.crafting_time

		if(selected_recipe.affecting_skill)
			assembly_time *= user.get_skill_modifier(selected_recipe.affecting_skill, SKILL_SPEED_MODIFIER)

		if(!do_after(user, assembly_time, src) || QDELETED(src) || QDELETED(user) || !selected_recipe || !ready)
			busy = FALSE
			stop_sound_channel_nearby(src, channel)
			return
		stop_sound_channel_nearby(src, channel)

		if(!selected_recipe.result || selected_recipe.result_amount <= 0)
			busy = FALSE
			return

		var/list/_materials = list()
		var/list/_parts = list()
		var/obj/O

		for(var/obj/I in contents)
			if(I.obj_flags & USES_GRADES)
				_parts[I.type] = I.grade
			if(I.materials)
				_materials[I.part_name] = I.materials

		// if we have only one component, we just use that material, no need for a part list
		if(length(_materials) == 1)
			var/part_name = _materials[1]
			_materials = _materials[part_name]

		var/own_storey = storey_of(src)
		for(var/i in 1 to selected_recipe.result_amount)
			O = new selected_recipe.result(loc)
			if(own_storey)
				O.set_storey(own_storey)
			O.pixel_x += rand(-8, 8)
			O.pixel_z += rand(-8, 8)
			O.apply_material(_materials)

			if(length(_parts) > 1)
				O.grade_parts = _parts

			final_grade = roll_craft_grade(user, selected_recipe, O, res_grade)
			O.grade = final_grade
			if(selected_recipe.affecting_skill && !selected_recipe.minigame)
				O.update_stats(final_grade)
			else
				O.update_stats()
			record_created_wealth(O)

		if(O && selected_recipe.affecting_skill)
			if(selected_recipe.minigame)
				var/mob/last_user = selected_recipe.minigame.last_user?.resolve() || user
				if(last_user)
					last_user.adjust_experience(selected_recipe.affecting_skill, selected_recipe.exp_gain * final_grade)
			else
				user.adjust_experience(selected_recipe.affecting_skill, selected_recipe.exp_gain * final_grade)

		if(O)
			to_chat(user, span_notice("You assemble \a [O]."))
		QDEL_NULL(selected_recipe)
		for(var/atom/movable/M as anything in contents.Copy())
			qdel(M)
		update_appearance()
		ready = FALSE
		busy = FALSE
	else if(selected_recipe && contents.len)
		var/answer = tgui_alert(user, "Cancel current assembly?", capitalize(name), list("Yes", "No"))
		if(answer != "Yes" || !answer || QDELETED(src) || QDELETED(user) || !user.Adjacent(src) || !same_storey(user, src) || busy || !selected_recipe)
			return

		for(var/I in contents.Copy())
			var/atom/movable/M = I
			M.forceMove(drop_location())
			if(storey_of(src))
				M.set_storey(storey_of(src))

		to_chat(user, span_notice("You cancel the assembly of [selected_recipe]."))
		QDEL_NULL(selected_recipe)
		ready = FALSE
		update_appearance()
	else
		var/list/recipes = list()
		for(var/t in subtypesof(used_recipe_type))
			var/datum/crafter_recipe/recipe_type = t
			var/recipe_name = initial(recipe_type.name)
			recipes[recipe_name] = recipe_type
		// Until something lies on the table the choice can still be changed.
		var/datum/crafter_recipe/old_recipe = selected_recipe
		var/answer = tgui_input_list(user, "What to assemble?", capitalize(name), recipes)
		if(!answer || !(answer in recipes) || QDELETED(src) || QDELETED(user) || !user.Adjacent(src) || !same_storey(user, src) || selected_recipe != old_recipe || !set_recipe(recipes[answer]))
			return
		to_chat(user, span_notice("You select [selected_recipe.name] for assembly."))

/// Picks recipe_type in place of what was chosen before. FALSE while the table is in use.
/obj/structure/crafter/proc/set_recipe(recipe_type)
	if(busy || contents.len)
		return FALSE
	QDEL_NULL(selected_recipe)
	selected_recipe = new recipe_type(src)
	ready = FALSE
	return TRUE

/obj/structure/crafter/attackby(obj/item/I, mob/user, params)
	if(user.a_intent == INTENT_HARM)
		return ..()
	if(!selected_recipe)
		to_chat(user, span_warning("Click [src] with an empty hand first to choose what to make."))
		return TRUE
	else if(busy)
		to_chat(user, span_warning("Somebody is already using [src]."))
		return
	else if(is_item_required(I))
		if((selected_recipe.reqs[I.type] - type_amount(I.type)) > 0)
			var/obj/existing_obj = get_item_by_type(I.type)

			if(existing_obj && existing_obj.materials != I.materials)
				to_chat(user, span_warning("You have to use [existing_obj.name] made from [get_material_name(existing_obj.materials)]."))
				return

			var/item_name = I.name
			if(istype(I, /obj/item/stack))
				var/obj/item/stack/S = I
				if(!S.use(1))
					return
				var/added = FALSE

				for(var/obj/item/stack/O in contents)
					if(O.type == I.type)
						O.amount++
						O.update_appearance()
						added = TRUE
						break

				if(!added)
					var/obj/item/stack/O = new S.type(src, 1)
					O.apply_material(I.materials)
			else
				if(I.loc == user && !user.temporarilyRemoveItemFromInventory(I))
					return
				I.forceMove(src)

			user.visible_message(span_notice("[user] places [item_name] on \the [src]."), span_notice("You place [item_name] on \the [src]."))
			check_ready()
			update_appearance()
		else
			to_chat(user, span_warning("There is enough of [I.name]."))
	else
		to_chat(user, span_warning("[capitalize(selected_recipe.name)] doesn't need [I]."))
		return TRUE

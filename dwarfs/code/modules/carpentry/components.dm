/obj/item/weapon_hilt
	name = "weapon hilt"
	desc = "Protects you from slide cutting your hands off."
	icon = 'dwarfs/icons/items/components.dmi'
	icon_state = "weapon_hilt"
	part_name = PART_HANDLE

/obj/item/weapon_hilt/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/weapon_hilt/get_fuel()
	return 3

/obj/item/stick
	name = "stick"
	desc = "Stick. That's just stick."
	icon = 'dwarfs/icons/items/components.dmi'
	icon_state = "stick"
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	part_name = PART_HANDLE

/obj/item/stick/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/stick/get_fuel()
	return 5

/obj/item/stick/Initialize()
	. = ..()
	AddComponent(/datum/component/storage/concrete/cooking/stick)

/obj/item/stick/update_overlays()
	. = ..()
	for(var/i=1;i<=contents.len;i++)
		var/obj/item/item = contents[i]
		var/mutable_appearance/M = mutable_appearance(item.icon, item.icon_state)
		M.pixel_x = (12 + 3*(i-1))-16
		M.pixel_y = (12 + 3*(i-1))-16
		M.transform = turn(M.transform, 360*sin(i*30))
		M.transform *= 0.6
		.+=M

/obj/item/stick/attackby(obj/item/I, mob/user, params)
	if(isgrowable(I))
		var/obj/item/growable/G = I
		if(!(G.food_flags & GRAIN))
			return
		if(!user.temporarilyRemoveItemFromInventory(I))
			return
		var/own_storey = storey_of(user) || storey_of(src)
		var/obj/item/flashlight/fueled/torch/T = storey_new(/obj/item/flashlight/fueled/torch, get_turf(user) || get_turf(src), own_storey)
		qdel(src)
		qdel(I)
		if(ishuman(user))
			var/mob/living/carbon/human/H = user
			H.put_in_hands(T)
	else if(istype(I, /obj/item/stack/bandage))
		make_splint(I, user)
		return TRUE
	else if(I.get_temperature())
		var/datum/cooking_recipe/R = find_recipe(subtypesof(/datum/cooking_recipe/stick), contents)
		if(!R?.result)
			to_chat(user, span_warning("There is nothing on [src] to cook."))
			return TRUE
		for(var/atom/movable/AM as anything in contents.Copy())
			qdel(AM)
		update_appearance()
		var/own_storey = storey_of(user) || storey_of(src)
		var/obj/item/food/dish/F = storey_new(R.result, get_turf(user) || get_turf(src), own_storey)
		F.apply_material(materials)
		user.adjust_experience(/datum/skill/cooking, R.exp_gain)
		if(R.consume_container)
			qdel(src)
		if(ishuman(user))
			var/mob/living/carbon/human/H = user
			H.put_in_hands(F)
	else
		. = ..()
		update_appearance()

/obj/item/stick/apply_part_grade(grade, obj/item/parent)
	APPLY_GRADES_ADD(parent.melee_cd, 3, 2, 1, 0, -1, -2)
	APPLY_GRADES_MUL(parent.toolspeed, 2.5, 2, 1, 0.9, 0.8, 0.6)

/obj/item/weapon_hilt/apply_part_grade(grade, obj/item/parent)
	APPLY_GRADES_ADD(parent.melee_cd, 3, 2, 1, 0, -1, -2)
	APPLY_GRADES_MUL(parent.toolspeed, 2.5, 2, 1, 0.9, 0.8, 0.6)

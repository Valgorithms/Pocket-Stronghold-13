/obj/structure/well
	name = "well"
	desc = "A good source of water in remote areas."
	icon = 'dwarfs/icons/structures/workshops.dmi'
	icon_state = "well"
	density = 1
	anchored = 1
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron, PART_STONE=/datum/material/stone)
	var/working = FALSE
	//IMPORTANT: work_time should be somewhat the same as "well_working" animation duration otherwise it will look crappy
	var/work_time = 3.9 SECONDS
	/// What reagent does well add to the bucket. Var for admemes
	var/datum/reagent/used_reagent = /datum/reagent/water

/obj/structure/well/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_PLANKS], materials[PART_INGOT], materials[PART_STONE]))

/// Whoever was drawing water when the world was saved has stopped.
/obj/structure/well/world_save_loaded()
	. = ..()
	working = FALSE

/obj/structure/well/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/reagent_containers/glass/bucket))
		if(contents.len)
			to_chat(user, span_warning("[src] already has a bucket!"))
			return
		I.forceMove(src)
		to_chat(user, span_notice("You attach [I] to [src]."))
		update_appearance()
	else
		return ..()

/obj/structure/well/attack_hand(mob/user)
	if(!contents.len)
		to_chat(user, span_warning("[src] doesn't have a bucket!"))
		return
	var/obj/item/reagent_containers/glass/bucket/B = contents[1]
	if(!istype(B) || !B.reagents)
		return
	if(B.reagents.total_volume >= B.volume)//bucket is full
		if(!ishuman(user))
			return
		to_chat(user, span_notice("You remove [B] from [src]."))
		var/mob/living/carbon/human/H = user
		if(!H.put_in_active_hand(B))
			B.forceMove(get_turf(src))
			if(storey_of(src))
				B.set_storey(storey_of(src))
		update_appearance()
	else//has unfilled volume
		if(working)
			to_chat(user, span_warning("Somebody is already operating [src]!"))
			return
		working = TRUE//busy!!
		to_chat(user, span_notice("You start working at [src]..."))
		show_flick("well_working", src)
		user.limb_work_as("pull rope")
		if(do_after(user, work_time, src))
			if(!QDELETED(B) && (B in contents) && B.reagents)
				B.reagents.add_reagent(used_reagent, B.volume - B.reagents.total_volume)
		working = FALSE
		update_appearance()

/obj/structure/well/update_icon_state()
	. = ..()
	if(!contents.len)
		icon_state = "well"
	else
		var/obj/item/reagent_containers/glass/bucket/B = contents[1]
		if(istype(B) && B.reagents && B.reagents.total_volume >= B.volume)//bucket is full
			icon_state = "well_water"
		else//has unfilled volume
			icon_state = "well_bucket"


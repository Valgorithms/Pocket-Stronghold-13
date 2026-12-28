/// Every rack there is: a fortress with one wants hides (hunting.dm).
GLOBAL_LIST_EMPTY(tanning_racks)

/obj/structure/tanning_rack
	name = "tanning rack"
	desc = "Used for drying wet hide."
	icon = 'dwarfs/icons/structures/workshops.dmi'
	icon_state = "tanning_rack"
	anchored = TRUE
	density = TRUE
	materials = /datum/material/wood/pine/treated
	var/tanning_time = 1 MINUTES
	var/timerid

/obj/structure/tanning_rack/Initialize(mapload)
	. = ..()
	GLOB.tanning_racks += src

/obj/structure/tanning_rack/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/tanning_rack/attackby(obj/item/I, mob/user, params)
	if(istype(I, /obj/item/stack/sheet/wethide))
		if(contents.len)
			to_chat(user, span_warning("There is already something on [src]."))
			return
		if(I.loc == user && !user.temporarilyRemoveItemFromInventory(I))
			return
		I.forceMove(src)
		to_chat(user, span_notice("You attach [I] to [src]."))
		update_appearance()
		timerid = addtimer(CALLBACK(src, PROC_REF(dry)), tanning_time, TIMER_STOPPABLE)
	else
		. = ..()

/obj/structure/tanning_rack/world_save_loaded()
	. = ..()
	if(length(contents) && istype(contents[1], /obj/item/stack/sheet/wethide) && !timerid)
		timerid = addtimer(CALLBACK(src, PROC_REF(dry)), tanning_time, TIMER_STOPPABLE)

/obj/structure/tanning_rack/Destroy()
	GLOB.tanning_racks -= src
	if(timerid)
		deltimer(timerid)
		timerid = null
	return ..()

/obj/structure/tanning_rack/attack_hand(mob/user)
	if(!contents.len || !ishuman(user))
		return
	var/obj/item/I = contents[1]
	var/finished = istype(I, /obj/item/stack/sheet/dryhide)
	var/mob/living/carbon/human/H = user
	to_chat(user, span_notice("You remove [I] from [src]."))
	if(!H.put_in_active_hand(I))
		I.forceMove(get_turf(src))
		if(storey_of(src))
			I.set_storey(storey_of(src))
	if(finished)
		H.adjust_experience(/datum/skill/skinning, rand(6, 12))
	if(timerid)
		deltimer(timerid)
		timerid = null
	update_appearance()

/obj/structure/tanning_rack/proc/dry()
	if(timerid)
		deltimer(timerid)
		timerid = null
	if(!contents.len)
		return
	var/obj/item/stack/sheet/wethide/W = contents[1]
	if(!istype(W))
		return
	var/obj/item/stack/sheet/dryhide/D = new(src)
	D.leather_amount = W.leather_amount
	qdel(W)
	record_created_wealth(D)
	update_appearance()

/obj/structure/tanning_rack/update_icon_state()
	. = ..()
	if(!contents.len)
		icon_state = "tanning_rack"
	else
		if(istype(contents[1], /obj/item/stack/sheet/wethide))
			icon_state = "tanning_rack_wet_hide"
		else if(istype(contents[1], /obj/item/stack/sheet/dryhide))
			icon_state = "tanning_rack_dry_hide"

/obj/structure/quern
	name = "quern"
	desc = "Manual whole grain mill. At least you eat healthy."
	icon = 'dwarfs/icons/structures/workshops.dmi'
	icon_state = "millstone"
	density = TRUE
	anchored = TRUE
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_STONE=/datum/material/stone)
	var/max_volume = 150
	var/work_time = 3 SECONDS
	var/open = FALSE
	var/busy_operating = FALSE

/obj/structure/quern/Initialize()
	. = ..()
	create_reagents(max_volume)

/obj/structure/quern/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_PLANKS], materials[PART_STONE]))

/obj/structure/quern/examine(mob/user)
	. = ..()
	if(length(contents))
		.+="<br>It has "
		for(var/obj/O in uniquePathList(contents))
			var/amt = count_by_type(contents, O.type)
			.+="[amt] [O.name][amt > 1 ? "s" : ""]"
		.+=" in it."
	if(reagents.total_volume)
		.+="<br>It has [reagents.get_reagent_names()] in it."
	if(!length(contents) && !reagents.total_volume)
		.+="<br>It's empty."
	. += "<hr>"
	. += span_notice(use_hint())

/obj/structure/quern/proc/use_hint()
	return "Alt-click to toggle open. Ctrl-click to take out what is in it."

/obj/structure/quern/attackby(obj/item/I, mob/user, params)
	if(SEND_SIGNAL(I, COMSIG_CAN_GRIND))
		if(!open)
			to_chat(user, span_warning("[src] has to be opened first."))
			return TRUE
		if(contents.len > 3)
			to_chat(user, span_warning("[src] is already full."))
			return TRUE
		I.forceMove(src)
	else if(istype(I, /obj/item/reagent_containers/glass/sack))
		if(!reagents.total_volume)
			to_chat(user, span_warning("[src] is empty."))
			return TRUE
		if(!open)
			to_chat(user, span_warning("[src] has to be opened first."))
			return TRUE
		var/obj/item/reagent_containers/glass/sack/S = I
		var/vol = reagents.trans_to(S, S.amount_per_transfer_from_this, transfered_by=user)
		if(vol)
			to_chat(user, span_notice("You scoop [vol]u from [src]"))
		S.update_appearance()
	update_appearance()

/obj/structure/quern/attackby_secondary(obj/item/I, mob/user, params)
	. = SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
	if(istype(I, /obj/item/reagent_containers/glass/sack))
		var/obj/item/reagent_containers/glass/sack/S = I
		if(!S.reagents.total_volume)
			to_chat(user, span_warning("[S] is empty."))
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		if(!open)
			to_chat(user, span_warning("[src] has to be opened first."))
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		show_pouring(S, user)
		var/vol = S.reagents.trans_to(src, S.amount_per_transfer_from_this, transfered_by=user)
		if(vol)
			to_chat(user, span_notice("You transfer [vol]u to [src]"))
		S.update_appearance()
		update_appearance()

/obj/structure/quern/attack_hand(mob/user)
	if(open)
		to_chat(user, span_warning("[src] has to be closed first."))
		return
	if(!contents.len && !reagents.has_reagent_subtype(/datum/reagent/grain))
		to_chat(user, span_warning("[src] has nothing to grind."))
		return
	if(busy_operating)
		to_chat(user, span_warning("Somebody is already working on [src]."))
		return
	busy_operating = TRUE
	update_appearance()
	to_chat(user, span_notice("You start working at [src]."))
	var/channel = playsound(src, 'dwarfs/sounds/tools/quern/quern_mill_long.ogg', 70, TRUE)
	user.limb_work_as("grind")
	if(do_after(user, work_time, src) && !QDELETED(src) && !QDELETED(user) && !open)
		grind_once()
		to_chat(user, span_notice("You finish working at [src]."))
	else if(!QDELETED(src))
		stop_sound_channel_nearby(src, channel)
	if(!QDELETED(src))
		busy_operating = FALSE
		update_appearance()

/// Grinds the first thing in it, or else some of its grain, and counts what comes of it for the work orders.
/obj/structure/quern/proc/grind_once(grain_first = FALSE)
	var/flour_before = reagents.get_reagent_amount(/datum/reagent/flour)
	var/list/dye_before = list()
	for(var/datum/reagent/dye/D in reagents.reagent_list)
		dye_before[D.type] = D.volume
	var/datum/reagent/existing_flour = reagents.has_reagent_subtype(/datum/reagent/flour)
	if(existing_flour)
		flour_before = existing_flour.volume
	var/datum/reagent/grain/grain = reagents.has_reagent_subtype(/datum/reagent/grain)
	if(contents.len && !(grain_first && grain))
		var/obj/item/growable/G = contents[1]
		SEND_SIGNAL(G, COMSIG_ITEM_GRINDED, src)
	else if(grain)
		SEND_SIGNAL(grain, COMSIG_REAGENT_GRINDED, src)
	var/datum/reagent/after_flour = reagents.has_reagent_subtype(/datum/reagent/flour)
	if(after_flour && after_flour.volume > flour_before && GLOB.fortress)
		GLOB.fortress.count_reagent_orders(after_flour.type, after_flour.volume - flour_before)
	for(var/datum/reagent/dye/D in reagents.reagent_list)
		if(D.volume > dye_before[D.type])
			GLOB.fortress?.count_reagent_orders(D.type, D.volume - dye_before[D.type])

/obj/structure/quern/AltClick(mob/user)
	if(!CanReach(user))
		return
	if(busy_operating)
		to_chat(user, span_warning("Cannot open [src] while it's rotating."))
		return
	open = !open
	user.limb_lid(src)
	to_chat(user, span_notice("You [open?"open":"close"] [src]."))
	update_appearance()

/obj/structure/quern/CtrlClick(mob/user)
	if(!CanReach(user))
		return
	if(busy_operating)
		to_chat(user, span_warning("Cannot empty [src] while it's rotating."))
		return
	if(!contents.len)
		to_chat(user, span_warning("[src] is empty."))
		return
	to_chat(user, span_notice("You empty [src]."))
	for(var/obj/item/I as anything in contents.Copy())
		I.forceMove(get_turf(src))
		if(storey_of(src))
			I.set_storey(storey_of(src))
	update_appearance()

/obj/structure/quern/update_icon_state()
	. = ..()
	if(busy_operating)
		icon_state = "millstone_working"
	else if(open)
		if(contents.len || reagents.has_reagent_subtype(/datum/reagent/grain))
			icon_state = "millstone_open_grain"
		else if(reagents.has_reagent_subtype(/datum/reagent/flour))
			icon_state = "millstone_open_flour"
		else if(main_dye(reagents))
			icon_state = "millstone_open_dye_[main_dye(reagents).dye]"
		else
			icon_state = "millstone_open"
	else
		icon_state = "millstone"

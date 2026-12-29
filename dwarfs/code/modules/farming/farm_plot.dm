/// How much dirt a farm plot on a floor takes.
#define FARM_PLOT_DIRT 5

/obj/structure/farm_plot/muddy
	name = "muddy plot"
	desc = "A pile of mud collected together to grow cave plants in."
	allowed_species = list("cave_wheat", "pig_tail", "plump_helmet", "sweet_pod", "dimple_cup")

/obj/structure/farm_plot/soil
	name = "soil plot"
	desc = "A pile of dirt collected together to grow surface plants in."
	allowed_species = list("barley", "cotton", "turnip", "carrot", "potato", "onion", "hide_root", "blade_weed", "sliver_barb")

/obj/structure/farm_plot
	name = "plot"
	icon = 'dwarfs/icons/turf/floors.dmi'
	icon_state = "soil_tilled_wet"
	layer = LOW_OBJ_LAYER
	anchored = TRUE
	///The amount of water in the tray (max 100)
	// var/waterlevel = 100
	// var/watermax = 100
	// var/waterrate = 1
	var/fertlevel = 0
	var/fertmax = 100
	var/fertrate = 1
	var/list/allowed_species
	///The currently planted plant
	var/obj/structure/plant/myplant = null
	/// Weeds were pulled here a short while ago.
	var/weeded = FALSE
	/// Active weed regrowth timer id.
	var/weed_timerid

/// Every laid farm plot across storeys.
GLOBAL_LIST_EMPTY(farm_plots)

/obj/structure/farm_plot/Initialize(mapload)
	. = ..()
	GLOB.farm_plots += src

/// TRUE when seeds grow in this plot.
/obj/structure/farm_plot/proc/takes_seeds(obj/item/growable/seeds/seeds)
	return seeds.plant && (!length(allowed_species) || (initial(seeds.plant.species) in allowed_species))

/// P grows in this plot from now on.
/obj/structure/farm_plot/proc/take_plant(obj/structure/plant/P)
	myplant = P
	P.plot = src
	clear_stubble(loc, storey)
	// A save keeps no timers, so weeds are back when the place is.
	if(weed_timerid)
		deltimer(weed_timerid)
		weed_timerid = null
	weeded = FALSE
	P.growth_modifiers?.Remove("weeded")
	TRAY_NAME_UPDATE
	P.update_appearance()
	RegisterSignal(P, COMSIG_PLANT_EAT_TICK, PROC_REF(on_eat))

/// Clears the weeds: what grows here grows faster until they come up again.
/obj/structure/farm_plot/proc/weed()
	if(!myplant)
		return
	weeded = TRUE
	if(!myplant.growth_modifiers)
		myplant.growth_modifiers = list()
	myplant.growth_modifiers["weeded"] = 0.85
	if(weed_timerid)
		deltimer(weed_timerid)
	weed_timerid = addtimer(CALLBACK(src, PROC_REF(weeds_grow)), 5 MINUTES, TIMER_STOPPABLE)

/obj/structure/farm_plot/proc/weeds_grow()
	weed_timerid = null
	weeded = FALSE
	myplant?.growth_modifiers?.Remove("weeded")

/// The crop uses up fertilizer and grows faster on it.
/obj/structure/farm_plot/proc/on_eat(obj/structure/plant/source, delta_time)
	SIGNAL_HANDLER
	fertlevel = clamp(fertlevel - source.fertilizer_rate * delta_time, 0, fertmax)
	if(!source.growth_modifiers)
		source.growth_modifiers = list()
	source.growth_modifiers["fertilizer"] = fertlevel ? 0.8 : 1

/// TRUE when a plot fits on storey at T. Tells user why not.
/proc/storey_room_for_plot(turf/T, storey, obj/item/stack/dirt/dirt, mob/user)
	if(!storey_floor_at(T, storey) || storey_wall_at(T, storey) || storey_piece_at(T, storey, /obj/structure/storey/stairs))
		to_chat(user, span_warning("There is no floor to spread [dirt] on."))
		return FALSE
	var/obj/structure/storey/dug/cell = storey_piece_at(T, storey, /obj/structure/storey/dug)
	if(cell?.fluid || cell?.channel || liquid_covers(T, storey, 1) || T.is_blocked_turf(TRUE, storey = storey) || storey_locate_at(/obj/structure/farm_plot, T, storey) || storey_locate_at(/obj/structure/plant, T, storey))
		to_chat(user, span_warning("There is no room for a farm plot here."))
		return FALSE
	return TRUE

/// Lays a plot of soil on the floor of storey at T, for the dirt user holds: cave crops grow in it below
/// ground, surface crops on a hilltop or a roof. Returns TRUE when it did.
/proc/storey_lay_plot(turf/T, storey, obj/item/stack/dirt/dirt, mob/user)
	if(!storey_room_for_plot(T, storey, dirt, user))
		return FALSE
	if(dirt.get_amount() < FARM_PLOT_DIRT)
		to_chat(user, span_warning("You need [FARM_PLOT_DIRT] dirt for a farm plot."))
		return FALSE
	to_chat(user, span_notice("You start spreading [dirt] on the floor..."))
	user.limb_work_as("dig")
	if(!do_after(user, 3 SECONDS, T) || !storey_room_for_plot(T, storey, dirt, user) || !dirt.use(FARM_PLOT_DIRT))
		return FALSE
	storey_new(STOREY_IS_ROCK(storey) ? /obj/structure/farm_plot/muddy : /obj/structure/farm_plot/soil, T, storey)
	user.adjust_experience(/datum/skill/farming, 7)
	to_chat(user, span_notice("You lay a farm plot."))
	return TRUE

/obj/structure/farm_plot/examine(mob/user)
	. = ..()
	.+="<hr>"
	if(myplant)
		.+="There is \a [myplant] growing here."
	else
		.+="It's empty."
	var/fert_text = "<br>"
	switch(fertlevel)
		if(60 to 100)
			fert_text+="There is plenty of fertilizer in it."
		if(30 to 59)
			fert_text+="There is some fertilizer in it."
		if(1 to 29)
			fert_text+="There is almost no fertilizer in it."
		else
			fert_text+="There is no fertilizer in it."
	.+=fert_text
	// var/water_text = "<br>"
	// switch(waterlevel)
	// 	if(60 to 100)
	// 		water_text+="Looks very moist."
	// 	if(30 to 59)
	// 		water_text+="Looks normal."
	// 	if(1 to 29)
	// 		water_text+="Looks a bit dry."
	// 	else
	// 		water_text+="Looks extremely dry."
	// .+=water_text

/obj/structure/farm_plot/Destroy()
	GLOB.farm_plots -= src
	if(weed_timerid)
		deltimer(weed_timerid)
		weed_timerid = null
	if(myplant)
		QDEL_NULL(myplant)
	return ..()


/obj/structure/farm_plot/attackby(obj/item/O, mob/user, params)
	//Called when mob user "attacks" it with object O
	if(istype(O, /obj/item/growable/seeds))
		if(!myplant)
			if(winter_holds(src))
				to_chat(user, span_warning("The ground is frozen. Sow it in spring, or farm underground."))
				return
			var/obj/item/growable/seeds/S = O
			if(!takes_seeds(S))
				to_chat(user, span_warning("This will not grow here!"))
				return
			if(!user.temporarilyRemoveItemFromInventory(S))
				return
			to_chat(user, span_notice("You plant [S]."))
			take_plant(storey_new(S.plant, loc, storey))
			qdel(S)
			return
		else
			to_chat(user, span_warning("[capitalize(src.name)] already has seeds in it!"))
			return

	else if(O.tool_behaviour == TOOL_HOE)
		if(!myplant || myplant.dead)
			to_chat(user, span_warning("Nothing grows here to weed round."))
			return
		if(weeded)
			to_chat(user, span_notice("There are no weeds here for now."))
			return
		to_chat(user, span_notice("You start hoeing out the weeds round [myplant]..."))
		if(O.use_tool(src, user, 5 SECONDS, volume=50, used_skill=/datum/skill/farming) && myplant && !weeded)
			user.visible_message(span_notice("[user] clears the weeds from [src]."), span_notice("You clear the weeds from [src]. [capitalize("[myplant]")] will grow faster for a while."))
			user.adjust_experience(/datum/skill/farming, 2)
			weed()

	else if(istype(O, /obj/item/shovel))
		if(!myplant)
			to_chat(user, span_warning("There is nothing planted in [src]."))
			return
		user.visible_message(span_notice("[user] starts digging out [src]'s plants...") ,
			span_notice("You start digging out [src]'s plants..."))
		if(O.use_tool(src, user, 50, volume=50) && !QDELETED(src) && myplant)
			user.visible_message(span_notice("[user] digs out the plants in [src]!") , span_notice("You dig out all of [src]'s plants!"))
			QDEL_NULL(myplant)
			name = initial(name)
			desc = initial(desc)
			update_appearance()
			return
	else if(istype(O, /obj/item/stack/fertilizer))
		var/obj/item/stack/fertilizer/F = O
		if(!F.use(1))
			return
		user.visible_message(span_notice("[user] adds [F] to \the [src]."), span_notice("You add [F] to \the [src]."))
		fertlevel = clamp(fertlevel+F.fertilizer, 0, fertmax)
	else
		return ..()

/obj/structure/farm_plot/attack_hand(mob/user)
	. = ..()
	if(.)
		return
	if(myplant)
		if(myplant.dead)
			to_chat(user, span_notice("You remove the dead plant from [src]."))
			QDEL_NULL(myplant)
			update_appearance()
			TRAY_NAME_UPDATE
	else
		if(user)
			user.examinate(src)

#undef FARM_PLOT_DIRT

// Millstone: a great quern that a gear train turns. It grinds whatever lies in its hopper by itself, one thing after the
// other, until the trough under it is full. Its stones are set fine, for flour, or coarse, for the grain that beer is made of.
//
// Whoever wants to use it fills the hopper and scoops the trough empty with a sack, as at a quern (cooking/quern.dm). It
// can keep a standing order as a pump does: dwarves nobody plays keep the hopper filled and the trough empty (millstone_ai.dm).

GLOBAL_LIST_EMPTY(millstones)

/// Between two things ground.
#define MILLSTONE_ROUND (2 SECONDS)
/// The most things in the hopper.
#define MILLSTONE_HOPPER 10

/obj/structure/quern/millstone
	name = "millstone"
	desc = "A great pair of stones under a hopper. It grinds by itself while a windmill or a water wheel turns it. Put grain in the hopper and scoop out what it has ground with a sack."
	icon = 'dwarfs/icons/structures/millstone.dmi'
	icon_state = "millstone"
	layer = ABOVE_MOB_LAYER
	max_integrity = 300
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_STONE=/datum/material/stone, PART_INGOT=/datum/material/iron)
	max_volume = 300
	open = TRUE
	carries_power = TRUE
	/// TRUE grinds grain on to flour, FALSE leaves it for beer.
	var/fine = TRUE
	/// TRUE while dwarves nobody plays keep it fed.
	var/keep_fed = FALSE
	var/tmp/rounds = 0

/obj/structure/quern/millstone/Initialize(mapload)
	. = ..()
	RegisterSignal(reagents, list(COMSIG_REAGENTS_NEW_REAGENT, COMSIG_REAGENTS_ADD_REAGENT, COMSIG_REAGENTS_REM_REAGENT, COMSIG_REAGENTS_DEL_REAGENT), PROC_REF(trough_changed))
	GLOB.millstones += src
	join_power()

/obj/structure/quern/millstone/Destroy()
	GLOB.millstones -= src
	leave_power()
	return ..()

/obj/structure/quern/millstone/world_save_loaded()
	. = ..()
	update_appearance()
	power_refit()

/obj/structure/quern/millstone/build_material_icon(_file, state)
	return apply_palettes(icon(_file, state), list(materials[PART_PLANKS], materials[PART_INGOT] || /datum/material/iron, null, materials[PART_STONE]))

/obj/structure/quern/millstone/update_icon_state()
	. = ..()
	icon_state = turning ? "millstone_turning" : "millstone"

/obj/structure/quern/millstone/update_overlays()
	. = ..()
	. += shaft_overlays()
	if(length(contents))
		var/obj/item/first = contents[1]
		. += mutable_appearance(initial(icon), "hopper_[meal_look(millstone_makes(first.type))]")
	var/datum/reagent/meal = reagents?.get_master_reagent()
	if(meal)
		. += mutable_appearance(initial(icon), "trough_[meal_look(meal.type)]")

/// Which picture shows reagent_type in it.
/obj/structure/quern/millstone/proc/meal_look(reagent_type)
	if(ispath(reagent_type, /datum/reagent/dye))
		var/datum/reagent/dye/D = reagent_type
		return "dye_[initial(D.dye)]"
	return ispath(reagent_type, /datum/reagent/flour) ? "flour" : "grain"

/// What a thing of item_type is ground to first, or null for what drops out of it as a thing again, such as flux.
/proc/millstone_makes(item_type)
	var/static/list/makes = list(
		/obj/item/growable/cave_wheat = /datum/reagent/grain/cave_wheat,
		/obj/item/growable/barley = /datum/reagent/grain/barley,
		/obj/item/growable/dimple_cup = /datum/reagent/dye/blue,
		/obj/item/growable/hide_root = /datum/reagent/dye/red,
		/obj/item/growable/blade_weed = /datum/reagent/dye/green,
		/obj/item/growable/sliver_barb = /datum/reagent/dye/black)
	for(var/made_of in makes)
		if(ispath(item_type, made_of))
			return makes[made_of]

/// The kind of thing reagent_type is. Two kinds may not mix in it: every dye is its own, and grain and flour are one.
/proc/millstone_kind(reagent_type)
	return ispath(reagent_type, /datum/reagent/dye) ? reagent_type : /datum/reagent/grain

/// Why I can't go into the hopper, or null when it can.
/obj/structure/quern/millstone/proc/refuses(obj/item/I)
	if(length(contents) >= MILLSTONE_HOPPER)
		return "The hopper is full."
	var/makes = millstone_makes(I.type)
	if(!makes)
		return null
	for(var/obj/item/other as anything in contents)
		var/other_makes = millstone_makes(other.type)
		if(other_makes && millstone_kind(other_makes) != millstone_kind(makes))
			return "There is something else in the hopper."
	for(var/datum/reagent/R as anything in reagents.reagent_list)
		if(millstone_kind(R.type) != millstone_kind(makes))
			return "Scoop out the [R.name] first."

/obj/structure/quern/millstone/attackby(obj/item/I, mob/user, params)
	if(!SEND_SIGNAL(I, COMSIG_CAN_GRIND))
		return ..()
	var/why = refuses(I)
	if(why)
		to_chat(user, span_warning(why))
		return TRUE
	if(I.loc == user ? user.transferItemToLoc(I, src) : I.forceMove(src))
		to_chat(user, span_notice("You put [I] into the hopper."))
	return TRUE

/obj/structure/quern/millstone/Entered(atom/movable/arrived, atom/old_loc, list/atom/old_locs)
	. = ..()
	update_appearance()
	power_wake()

/obj/structure/quern/millstone/Exited(atom/movable/gone, direction)
	. = ..()
	if(!QDELETED(src))
		update_appearance()

/obj/structure/quern/millstone/proc/trough_changed()
	SIGNAL_HANDLER
	if(QDELETED(src))
		return
	update_appearance()
	power_wake()

/obj/structure/quern/millstone/power_taken()
	return POWER_MACHINE

/// TRUE when there is something to grind and room for it, or else a line that says why not.
/obj/structure/quern/millstone/proc/can_grind()
	if(fine && reagents.has_reagent_subtype(/datum/reagent/grain))
		return TRUE
	if(!length(contents))
		return "The hopper is empty."
	var/obj/item/first = contents[1]
	if(millstone_makes(first.type) && reagents.maximum_volume - reagents.total_volume < 10)
		return "The trough is full."
	return TRUE

/obj/structure/quern/millstone/power_work()
	if(can_grind() != TRUE)
		return 0
	grind_once(grain_first = fine)
	if(!(rounds++ % 4))
		playsound(src, 'dwarfs/sounds/tools/quern/quern_mill_long.ogg', 25, TRUE)
	update_appearance()
	return MILLSTONE_ROUND

/obj/structure/quern/millstone/examine(mob/user)
	. = ..()
	. += power_examine()
	. += span_notice("Its stones are set [fine ? "fine, for flour" : "coarse, for beer"].")
	if(keep_fed)
		. += span_notice("Orders: keep it fed.")
	var/why = can_grind()
	if(turning && why != TRUE)
		. += span_notice(why)

/obj/structure/quern/millstone/use_hint()
	return "Ctrl-click to take out what is in the hopper."

/obj/structure/quern/millstone/AltClick(mob/user)
	return

/// Sets its stones fine or coarse.
/obj/structure/quern/millstone/proc/set_fine(new_fine)
	if(fine == new_fine)
		return
	fine = new_fine
	power_wake()

/obj/structure/quern/millstone/attack_hand(mob/user)
	var/list/choices = list()
	if(fine)
		choices += list(pick_line("coarse", "Set the stones coarse", "For beer: grain stays grain.", icon = "seedling"))
	else
		choices += list(pick_line("fine", "Set the stones fine", "For bread: grain becomes flour.", icon = "bread-slice"))
	choices += list(pick_line("order", "Order: [keep_fed ? "leave it alone" : "keep it fed"]", "For dwarves nobody plays. Now they [keep_fed ? "keep it fed" : "leave it alone"] unless a work order needs it.", icon = "flag"))
	if(length(contents))
		choices += list(pick_line("empty", "Empty the hopper", icon = "box-open"))
	var/choice = pick_one(user, capitalize(name), turning ? "It turns. What do you do?" : "It stands still. What do you do?", choices)
	if(isnull(choice) || QDELETED(src) || QDELETED(user) || !user.Adjacent(src) || !same_storey(user, src) || user.incapacitated())
		return TRUE
	switch(choice)
		if("coarse", "fine")
			set_fine(choice == "fine")
			playsound(src, 'sound/effects/stonelock.ogg', 40, TRUE)
			to_chat(user, span_notice("You set the stones [choice]."))
		if("order")
			keep_fed = !keep_fed
			to_chat(user, span_notice("Dwarves will [keep_fed ? "keep it fed" : "leave it alone"] from now on."))
		if("empty")
			CtrlClick(user)
	return TRUE

/obj/structure/blueprint/millstone
	name = "millstone"
	desc = "Grinds grain and dye plants by itself while a windmill or a water wheel turns it."
	target_structure = /obj/structure/quern/millstone
	reqs = list(/obj/item/stack/sheet/stone=8, /obj/item/stack/sheet/planks=3, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_FOOD_PROCESSING
	build_exp = 150

/obj/structure/blueprint/millstone/in_the_way()
	return ..() || power_in_the_way()

#undef MILLSTONE_ROUND
#undef MILLSTONE_HOPPER

// Dwarves nobody plays at a millstone.
//
// For a work order (flour, a dye) or for beer they take a millstone that turns before a hand quern: they fill the hopper, go about
// something else while it grinds, and scoop out what they came for. When its stones are set wrong and nothing is in it, they set
// them right. With the order to keep it fed they do so by themselves, as haulers.

/// How far a dwarf goes to a millstone that is to be kept fed.
#define MILLSTONE_REACH 30
/// They put this many things into the hopper before they leave it to grind.
#define MILLSTONE_LOAD 4
/// They come for this much while it still grinds.
#define MILLSTONE_SACKFUL 40
#define MILLSTONE_SIGHT 16

/// The quern H goes to for reagent_type: a millstone that turns, or else one worked by hand. Null when there is neither.
/proc/dwarf_ai_find_mill(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, reagent_type)
	RETURN_TYPE(/obj/structure/quern)
	var/obj/structure/quern/by_hand
	var/obj/structure/quern/millstone/by_itself
	for(var/obj/structure/quern/quern in range(MILLSTONE_SIGHT, H))
		if(!same_storey(H, quern) || controller.has_failed(quern) || (GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, get_turf(quern), storey_of(quern))))
			continue
		var/obj/structure/quern/millstone/mill = quern
		if(!istype(mill))
			if(!by_hand || get_dist(H, quern) < get_dist(H, by_hand))
				by_hand = quern
		else if(mill.serves(reagent_type) && (!by_itself || get_dist(H, mill) < get_dist(H, by_itself)))
			by_itself = mill
	return by_itself || by_hand

/// TRUE when reagent_type can be had from it: it turns, and is set for that or can be.
/obj/structure/quern/millstone/proc/serves(reagent_type)
	if(!turning && !reagents.has_reagent_subtype(reagent_type, 10))
		return FALSE
	for(var/datum/reagent/R as anything in reagents.reagent_list)
		if(millstone_kind(R.type) != millstone_kind(reagent_type))
			return FALSE
	for(var/obj/item/I as anything in contents)
		var/makes = millstone_makes(I.type)
		if(makes && millstone_kind(makes) != millstone_kind(reagent_type))
			return FALSE
	if(ispath(reagent_type, /datum/reagent/dye) || fine == ispath(reagent_type, /datum/reagent/flour))
		return TRUE
	return !keep_fed && !length(contents) && !reagents.total_volume

/// Sends H to scoop out of mill, or to feed it one of plants. FALSE while it grinds and there is nothing to do.
/proc/dwarf_ai_use_millstone(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/millstone/mill, reagent_type, list/plants)
	// Nobody comes for a handful while there is more on its way.
	var/datum/reagent/meal = mill.reagents.has_reagent_subtype(reagent_type, mill.can_grind() == TRUE ? MILLSTONE_SACKFUL : 10)
	if(meal)
		var/obj/item/sack = dwarf_ai_find_sack(H, controller, meal.type)
		if(sack)
			controller.blackboard["dwarf_mill_meal"] = meal.type
			if((sack in H.held_items) || dwarf_ai_is_stowed(H, sack))
				controller.blackboard["dwarf_bench_item"] = WEAKREF(sack)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/millstone_scoop, mill)
			else
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, sack)
			return TRUE
	if(length(mill.contents) >= MILLSTONE_LOAD)
		return FALSE
	for(var/plant_type in plants)
		var/obj/item/plant = dwarf_craft_find_part(H, controller, plant_type)
		if(!plant)
			continue
		if(mill.refuses(plant))
			return FALSE
		if((plant in H.held_items) || dwarf_ai_is_stowed(H, plant))
			controller.blackboard["dwarf_bench_item"] = WEAKREF(plant)
			controller.blackboard["dwarf_mill_fine"] = !ispath(reagent_type, /datum/reagent/grain)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_quern_load/millstone, mill)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, plant)
		return TRUE
	return FALSE

/// A sack for meal_type: with room in it, and empty or with the same in it already.
/proc/dwarf_ai_find_sack(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, meal_type)
	for(var/obj/item/reagent_containers/glass/sack/S in H.held_items + dwarf_ai_stowed_items(H))
		if(!controller.has_failed(S) && S.takes_meal(meal_type))
			return S
	var/best = INFINITY
	for(var/atom/movable/AM in oview(MILLSTONE_SIGHT, H))
		var/distance = get_dist(H, AM)
		if(distance >= best || !same_storey(H, AM))
			continue
		var/list/here = list()
		if(istype(AM, /obj/item/reagent_containers/glass/sack) && isturf(AM.loc))
			here += AM
		else if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			here += AM.contents
		for(var/obj/item/reagent_containers/glass/sack/S in here)
			if(!S.anchored && !controller.has_failed(S) && S.takes_meal(meal_type))
				best = distance
				. = S
				break

/// TRUE when there is room in it for reagent_type and nothing else is in it.
/obj/item/reagent_containers/glass/sack/proc/takes_meal(reagent_type)
	if(!reagents || reagents.maximum_volume - reagents.total_volume < 10)
		return FALSE
	for(var/datum/reagent/R as anything in reagents.reagent_list)
		if(!istype(R, reagent_type))
			return FALSE
	return TRUE

/// Has H look after a millstone that is to be kept fed. Returns TRUE when it is on its way.
/proc/dwarf_ai_feed_millstone(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/static/list/grains = list(/obj/item/growable/cave_wheat, /obj/item/growable/barley)
	for(var/obj/structure/quern/millstone/mill as anything in GLOB.millstones)
		if(!mill.keep_fed || !mill.turning || mill.z != H.z || get_dist(H, mill) > MILLSTONE_REACH || !same_storey(H, mill) || controller.has_failed(mill))
			continue
		if(!GLOB.fortress.burrow_allows_tile(H, get_turf(mill), storey_of(mill)))
			continue
		var/datum/reagent/meal = mill.reagents.get_master_reagent()
		// A dye that is left in it goes first.
		var/wanted = istype(meal, /datum/reagent/dye) ? meal.type : mill.fine ? /datum/reagent/flour : /datum/reagent/grain
		if(dwarf_ai_use_millstone(H, controller, mill, wanted, grains))
			return TRUE
	return FALSE

/datum/ai_behavior/dwarf_need/bench_quern_load/millstone/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/millstone/mill)
	var/fine = controller.blackboard["dwarf_mill_fine"]
	if(!mill.keep_fed && !length(mill.contents) && !mill.reagents.total_volume)
		mill.set_fine(fine)
	var/before = length(mill.contents)
	return ..() && length(mill.contents) > before

/datum/ai_behavior/dwarf_need/millstone_scoop/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/millstone/mill)
	return !QDELETED(mill) && same_storey(H, mill) && mill.reagents.total_volume > 0

/datum/ai_behavior/dwarf_need/millstone_scoop/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/millstone/mill)
	var/obj/item/reagent_containers/glass/sack/sack = dwarf_bench_take_bb_item(H, controller)
	var/meal_type = controller.blackboard["dwarf_mill_meal"]
	var/ready = meal_type && mill.reagents.get_reagent_amount(meal_type)
	if(!istype(sack) || !ready || !sack.takes_meal(meal_type))
		return FALSE
	H.face_atom(mill)
	H.limb_use(mill, sack)
	mill.reagents.trans_id_to(sack, meal_type, min(ready, sack.reagents.maximum_volume - sack.reagents.total_volume))
	sack.update_appearance()
	// A full sack is put down for the haulers.
	if(mill.keep_fed && !sack.takes_meal(meal_type))
		H.dropItemToGround(sack)
	return mill.reagents.get_reagent_amount(meal_type) < ready

#undef MILLSTONE_REACH
#undef MILLSTONE_LOAD
#undef MILLSTONE_SACKFUL
#undef MILLSTONE_SIGHT

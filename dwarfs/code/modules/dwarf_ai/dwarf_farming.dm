// Dwarf AI phase 3, farming: dwarves the AI runs tend the farm plots and tilled fields in sight on
// their storey, after designated digging and felling and before hauling:
// 1. harvest a ripe crop (the produce and seeds fall at their feet for haulers), unless the
//    fortress has plenty of it already;
// 2. clear a dead plant from its plot;
// 3. sow an empty plot (unless winter holds it) with seeds it may take: seeds it
//    carries, or a bag lying in sight, fetched first.

/// How far a farmer looks for plots and seeds.
#define DWARF_FARM_SIGHT 15

/// The crop growing in plot, a farm plot or a tilled field, or null.
/proc/dwarf_farm_crop(atom/plot)
	var/obj/structure/farm_plot/P = plot
	var/turf/open/floor/tilled/field = plot
	return istype(P) ? P.myplant : (istype(field) ? field.myplant : null)

/// TRUE when seeds may be sown in plot. A dry field kills what is sown in it.
/proc/dwarf_farm_seeds_fit(obj/item/growable/seeds/seeds, atom/plot)
	if(!istype(seeds) || !seeds.plant)
		return FALSE
	var/obj/structure/farm_plot/P = plot
	if(istype(P))
		return P.takes_seeds(seeds)
	var/turf/open/floor/tilled/field = plot
	return istype(field) && field.waterlevel && !istype(seeds, /obj/item/growable/seeds/tree) && initial(seeds.plant.surface) == !!SSmapping.level_trait(field.z, ZTRAIT_ABOVE_GROUND)

/// TRUE when the fortress has so much of everything crop gives that no dwarf the AI runs picks more.
/proc/dwarf_farm_plenty(obj/structure/plant/crop)
	if(!length(crop.produced))
		return FALSE
	for(var/kind in crop.produced)
		if(GLOB.growables_kept[kind] < CROP_PLENTY)
			return FALSE
	return TRUE

/// Seeds H carries that fit plot, or null.
/proc/dwarf_farm_carried_seeds(mob/living/carbon/human/H, atom/plot)
	for(var/obj/item/growable/seeds/seeds in H.held_items)
		if(dwarf_farm_seeds_fit(seeds, plot))
			return seeds
	for(var/obj/item/growable/seeds/seeds in H.GetAllContents())
		if(dwarf_farm_seeds_fit(seeds, plot))
			return seeds
	return null

/// Chooses farm work for H across H's storey and connected storeys. Returns TRUE when it queued something.
/proc/dwarf_ai_farm(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, harvest_only = FALSE)
	var/atom/empty_plot
	var/best_empty = INFINITY
	var/obj/structure/farm_plot/weed_plot
	var/best_weed = INFINITY
	var/atom/fert_plot
	var/best_fert = INFINITY
	var/list/plots = list()
	for(var/obj/structure/farm_plot/plot as anything in GLOB.farm_plots)
		if(QDELETED(plot) || !isturf(plot.loc) || plot.z != H.z)
			continue
		if(!dwarf_ai_storey_near(H, plot) || get_dist(H, plot) > DWARF_AI_PATH_RANGE)
			continue
		plots += plot
	if(abs(storey_of(H)) <= DWARF_AI_MAX_STOREY_DELTA)
		for(var/turf/open/floor/tilled/field as anything in GLOB.tilled_fields)
			if(QDELETED(field) || field.z != H.z || get_dist(H, field) > DWARF_AI_PATH_RANGE)
				continue
			plots += field
	for(var/atom/plot as anything in plots)
		var/plot_storey = istype(plot, /turf/open/floor/tilled) ? 0 : storey_of(plot)
		if(controller.has_failed(plot))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, get_turf(plot), plot_storey))
			continue
		var/score = get_dist(H, plot) + abs(storey_of(H) - plot_storey) * 8
		var/obj/structure/plant/crop = dwarf_farm_crop(plot)
		if(crop)
			if(crop.dead)
				controller.blackboard["dwarf_target_storey"] = plot_storey
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/farm_clear, plot)
				return TRUE
			if(crop.harvestable)
				if(!controller.has_failed(crop) && !dwarf_farm_plenty(crop))
					controller.queue_behavior(/datum/ai_behavior/dwarf_need/farm_harvest, crop)
					return TRUE
				continue
			if(!harvest_only && length(GLOB.world_items) < FORTRESS_ITEM_LIMIT && istype(plot, /obj/structure/farm_plot))
				var/obj/structure/farm_plot/FP = plot
				if(!FP.weeded && score < best_weed)
					best_weed = score
					weed_plot = FP
				if(FP.fertlevel < 30 && score < best_fert)
					best_fert = score
					fert_plot = FP
			continue
		var/turf/open/floor/tilled/field = plot
		if(winter_holds(plot) || (istype(field) && !field.waterlevel))
			continue
		if(score < best_empty)
			best_empty = score
			empty_plot = plot
	if(harvest_only)
		return FALSE
	if(empty_plot)
		var/empty_storey = istype(empty_plot, /turf/open/floor/tilled) ? 0 : storey_of(empty_plot)
		if(dwarf_farm_carried_seeds(H, empty_plot))
			controller.blackboard["dwarf_target_storey"] = empty_storey
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/farm_sow, empty_plot)
			return TRUE
		for(var/atom/movable/AM in oview(DWARF_FARM_SIGHT, H))
			if(!same_storey(H, AM))
				continue
			if(istype(AM, /obj/item/growable/seeds))
				if(isturf(AM.loc) && !controller.has_failed(AM) && dwarf_farm_seeds_fit(AM, empty_plot))
					controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, AM)
					return TRUE
				continue
			if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
				for(var/obj/item/growable/seeds/seeds in AM.contents)
					if(!controller.has_failed(seeds) && dwarf_farm_seeds_fit(seeds, empty_plot))
						controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, seeds)
						return TRUE
		var/obj/item/growable/seeds/best_seeds
		var/best_seed_dist = INFINITY
		for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, DWARF_FARM_SIGHT))
			var/dist = dwarf_ai_storey_dist(H, AM)
			if(dist >= best_seed_dist)
				continue
			if(istype(AM, /obj/item/growable/seeds))
				if(isturf(AM.loc) && !controller.has_failed(AM) && dwarf_farm_seeds_fit(AM, empty_plot))
					best_seed_dist = dist
					best_seeds = AM
				continue
			if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
				for(var/obj/item/growable/seeds/seeds in AM.contents)
					if(!controller.has_failed(seeds) && dwarf_farm_seeds_fit(seeds, empty_plot))
						best_seed_dist = dist
						best_seeds = seeds
						break
		if(best_seeds)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, best_seeds)
			return TRUE
	// Weed growing farm plots when a hoe is on hand or reachable.
	if(weed_plot)
		var/obj/item/hoe = dwarf_ai_tool(H, TOOL_HOE)
		if(hoe)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/farm_weed, weed_plot)
			return TRUE
		hoe = dwarf_ai_loose_tool(H, controller, TOOL_HOE)
		if(hoe)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, hoe)
			return TRUE
	// Spread fertilizer on unfertilized growing plots when compost/fertilizer exists.
	if(fert_plot)
		var/obj/item/stack/fertilizer/fert = dwarf_craft_find_part(H, controller, /obj/item/stack/fertilizer)
		if(fert)
			if((fert in H.held_items) || dwarf_ai_is_stowed(H, fert))
				controller.blackboard["dwarf_bench_item"] = WEAKREF(fert)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_load_item, fert_plot)
			else
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, fert)
			return TRUE
	return FALSE

/// Finds a ripe wild edible plant nearby on H's storey for emergency or autonomous foraging.
/proc/dwarf_ai_find_wild_food(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/best
	var/best_dist = INFINITY
	for(var/obj/structure/plant/garden/wild in range(DWARF_FARM_SIGHT, H))
		if(QDELETED(wild) || wild.dead || !wild.harvestable || !same_storey(H, wild) || controller.has_failed(wild))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, get_turf(wild), storey_of(wild)))
			continue
		var/dist = get_dist(H, wild)
		if(dist < best_dist)
			best_dist = dist
			best = wild
	return best

/// Autonomous foraging when local food reserves are low and ripe wild crops exist nearby.
/proc/dwarf_ai_forage(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(dwarf_ai_food_in_sight(H, controller, DWARF_FARM_SIGHT, 6) >= 6)
		return FALSE
	var/obj/structure/plant/wild = dwarf_ai_find_wild_food(H, controller)
	if(!wild)
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/farm_harvest, wild)
	return TRUE

/datum/ai_behavior/dwarf_need/farm_clear/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/plot)
	var/obj/structure/plant/crop = dwarf_farm_crop(plot)
	return crop?.dead

/datum/ai_behavior/dwarf_need/farm_clear/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/plot)
	H.limb_touch(plot)
	plot.attack_hand(H)
	return !dwarf_farm_crop(plot)

/datum/ai_behavior/dwarf_need/farm_harvest/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/plant/crop)
	return crop.harvestable && !crop.dead

/datum/ai_behavior/dwarf_need/farm_harvest/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/plant/crop)
	// Harvesting takes a few seconds (do_after), so it runs on its own.
	controller.blackboard["dwarf_busy_until"] = world.time + 10 SECONDS
	INVOKE_ASYNC(crop, TYPE_PROC_REF(/obj/structure/plant, harvest), H)
	return TRUE

/datum/ai_behavior/dwarf_need/farm_sow/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/plot)
	return !dwarf_farm_crop(plot) && !winter_holds(plot)

/datum/ai_behavior/dwarf_need/farm_sow/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/plot)
	var/plot_storey = istype(plot, /turf/open/floor/tilled) ? 0 : storey_of(plot)
	if(storey_of(H) != plot_storey)
		return FALSE
	var/obj/item/growable/seeds/seeds = dwarf_farm_carried_seeds(H, plot)
	if(!seeds || !dwarf_ai_wield(H, seeds))
		return FALSE
	H.limb_use(plot, seeds)
	plot.attackby(seeds, H)
	return !!dwarf_farm_crop(plot)

/datum/ai_behavior/dwarf_need/farm_weed/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/farm_plot/plot)
	return !QDELETED(plot) && plot.myplant && !plot.myplant.dead && !plot.weeded && dwarf_ai_storey_near(H, plot)

/datum/ai_behavior/dwarf_need/farm_weed/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/farm_plot/plot)
	if(!same_storey(H, plot))
		return FALSE
	var/obj/item/hoe = dwarf_ai_tool(H, TOOL_HOE)
	if(!hoe || !dwarf_ai_wield(H, hoe))
		return FALSE
	controller.blackboard["dwarf_busy_until"] = world.time + 15 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_weed), H, controller, plot, hoe)
	return TRUE

/proc/dwarf_ai_run_weed(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/farm_plot/plot, obj/item/hoe)
	if(!QDELETED(H) && !QDELETED(plot) && !QDELETED(hoe))
		H.face_atom(plot)
		H.limb_use(plot, hoe)
		plot.attackby(hoe, H)
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

#undef DWARF_FARM_SIGHT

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

/// Chooses farm work for H. Returns TRUE when it queued something.
/proc/dwarf_ai_farm(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, harvest_only = FALSE)
	var/atom/empty_plot
	var/best_empty = INFINITY
	var/list/plots = list()
	for(var/obj/structure/farm_plot/plot in range(DWARF_FARM_SIGHT, H))
		plots += plot
	if(!storey_of(H))
		for(var/turf/open/floor/tilled/field in RANGE_TURFS(DWARF_FARM_SIGHT, H))
			plots += field
	// The fortress's own farms are known to everybody, from the levels above and below too.
	for(var/datum/overseer_room/room as anything in GLOB.fortress?.overseer?.rooms)
		if(room.plan == "farm" && room.stage != OVERSEER_DIGGING)
			plots |= GLOB.fortress.overseer.farm_plots(room)
	for(var/atom/plot as anything in plots)
		if(!dwarf_ai_storey_near(H, plot) || get_dist(H, plot) > DWARF_AI_PATH_RANGE || controller.has_failed(plot))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, get_turf(plot), storey_of(plot)))
			continue
		var/obj/structure/plant/crop = dwarf_farm_crop(plot)
		if(crop)
			if(crop.dead)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/farm_clear, plot)
				return TRUE
			if(crop.harvestable && !controller.has_failed(crop) && !dwarf_farm_plenty(crop))
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/farm_harvest, crop)
				return TRUE
			continue
		var/turf/open/floor/tilled/field = plot
		if(winter_holds(plot) || (istype(field) && !field.waterlevel))
			continue
		var/dist = dwarf_ai_storey_dist(H, plot)
		if(dist < best_empty)
			best_empty = dist
			empty_plot = plot
	if(!empty_plot || harvest_only)
		return FALSE
	if(dwarf_farm_carried_seeds(H, empty_plot))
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
	var/obj/item/growable/seeds/seeds = dwarf_farm_carried_seeds(H, plot)
	if(!seeds || !dwarf_ai_wield(H, seeds))
		return FALSE
	H.limb_use(plot, seeds)
	plot.attackby(seeds, H)
	return !!dwarf_farm_crop(plot)

#undef DWARF_FARM_SIGHT

/// Plants that this many dwarves in a row could not get at are left alone for a while, by everybody.
#define PLANT_TRIES 3
#define PLANT_LEFT_ALONE (15 MINUTES)

/obj/structure/plant
	/// How many dwarves failed to get at it lately, and until when nobody tries again.
	var/tmp/tries_failed = 0
	var/tmp/unreached_until = 0

/// Another dwarf could not get at it.
/obj/structure/plant/proc/out_of_reach()
	if(++tries_failed < PLANT_TRIES)
		return
	tries_failed = 0
	unreached_until = world.time + PLANT_LEFT_ALONE

#undef PLANT_TRIES
#undef PLANT_LEFT_ALONE

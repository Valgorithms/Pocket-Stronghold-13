// Dwarf AI benches: scripted work for brewing, cooking, milling, butchering,
// weaving, tanning, smelting, and forging/anvil smithing.
//
// Each routine is called from dwarf_workshops.dm when fulfilling a workshop order
// (or a missing smithed part of a crafter order), and brewing/cooking/butchering
// also run as low-reserve upkeep when no explicit workshop order is pending.

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define DWARF_BENCH_SIGHT 18
/// Fuel a smith lights the forge with: it burns half of one a second.
#define DWARF_FORGE_FUEL 200

// ---- bench & supply lookups -----------------------------------------------------------

/// Nearest structure of type (same storey preferred, connected storeys fallback) allowed by H's burrow, or null.
/proc/dwarf_bench_find(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, type)
	var/best_same
	var/best_same_dist = INFINITY
	var/best_conn
	var/best_conn_score = INFINITY
	for(var/obj/structure/S in range(DWARF_BENCH_SIGHT, H))
		if(!istype(S, type) || !dwarf_ai_storey_near(H, S) || controller.has_failed(S))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, get_turf(S), storey_of(S)))
			continue
		var/dist = get_dist(H, S)
		if(same_storey(H, S))
			if(dist < best_same_dist)
				best_same_dist = dist
				best_same = S
		else if(!best_same)
			var/score = dwarf_ai_storey_dist(H, S)
			if(score < best_conn_score)
				best_conn_score = score
				best_conn = S
	return best_same || best_conn

/// The nearest bench of type in one of the overseer's rooms, for work that is worth walking to from another room, or null.
/// With a recipe, one that is free for it.
/proc/dwarf_bench_far(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, type, recipe)
	RETURN_TYPE(/obj/structure)
	var/datum/overseer/overseer = GLOB.fortress?.overseer
	if(!overseer?.enabled)
		return null
	var/best_dist = DWARF_AI_PATH_RANGE
	for(var/datum/overseer_room/room as anything in overseer.rooms)
		if(room.stage == OVERSEER_DIGGING)
			continue
		for(var/list/thing in overseer_plans()[room.plan]["things"])
			var/turf/T = overseer.room_spot(room, thing[2], thing[3])
			var/obj/structure/S = T && storey_locate_at(type, T, room.storey)
			if(!S || S.z != H.z || controller.has_failed(S) || !dwarf_ai_storey_near(H, S) || !GLOB.fortress.burrow_allows_tile(H, T, room.storey))
				continue
			if(recipe && !dwarf_craft_workshop_free(S, recipe))
				continue
			var/dist = dwarf_ai_storey_dist(H, S)
			if(dist < best_dist)
				best_dist = dist
				. = S

/// TRUE when I is safe, expendable fuel for a furnace/stove/brewery (coal, logs, planks). Sticks are for handles and torches.
/proc/dwarf_bench_is_fuel(obj/item/I)
	if(!isitem(I) || I.get_fuel() <= 0)
		return FALSE
	return istype(I, /obj/item/stack/ore/coal) || istype(I, /obj/item/log) || istype(I, /obj/item/stack/sheet/planks)

/// Nearest usable fuel item (held, stowed, loose, or crated) on H's storey.
/proc/dwarf_bench_find_fuel(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	for(var/obj/item/I in H.held_items)
		if(dwarf_bench_is_fuel(I) && !controller.has_failed(I))
			return I
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		if(dwarf_bench_is_fuel(I) && !controller.has_failed(I))
			return I
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(!dwarf_bench_is_fuel(I) || I.anchored || !isturf(I.loc) || controller.has_failed(I))
				continue
			var/dist = get_dist(H, I)
			if(dist < best_dist)
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			var/dist = get_dist(H, AM)
			if(dist >= best_dist)
				continue
			for(var/obj/item/inner in AM.contents)
				if(dwarf_bench_is_fuel(inner) && !inner.anchored && !controller.has_failed(inner))
					best_dist = dist
					. = inner
					break
	if(.)
		return
	best_dist = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, DWARF_BENCH_SIGHT))
		var/dist = dwarf_ai_storey_dist(H, AM)
		if(dist >= best_dist)
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(dwarf_bench_is_fuel(I) && !I.anchored && isturf(I.loc) && !controller.has_failed(I))
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
			for(var/obj/item/inner in AM.contents)
				if(dwarf_bench_is_fuel(inner) && !inner.anchored && !controller.has_failed(inner))
					best_dist = dist
					. = inner
					break

/// Nearest lit igniter item (torch, lighter, match) with get_temperature() > 0.
/proc/dwarf_bench_find_igniter(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	for(var/obj/item/I in H.held_items)
		if(I.get_temperature() > 0 && !controller.has_failed(I))
			return I
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		if(I.get_temperature() > 0 && !controller.has_failed(I))
			return I
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(I.get_temperature() <= 0 || I.anchored || !isturf(I.loc) || controller.has_failed(I))
				continue
			var/dist = get_dist(H, I)
			if(dist < best_dist)
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			var/dist = get_dist(H, AM)
			if(dist >= best_dist)
				continue
			for(var/obj/item/inner in AM.contents)
				if(inner.get_temperature() > 0 && !inner.anchored && !controller.has_failed(inner))
					best_dist = dist
					. = inner
					break
	if(.)
		return
	// One that burns elsewhere in the fortress, such as in the stores.
	best_dist = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, DWARF_BENCH_SIGHT))
		var/obj/item/I = AM
		if(!istype(I) || I.get_temperature() <= 0 || I.anchored || !isturf(I.loc) || controller.has_failed(I))
			continue
		var/dist = dwarf_ai_storey_dist(H, I)
		if(dist < best_dist)
			best_dist = dist
			. = I

/// Nearest lit wall sconce on H's storey holding a burning torch.
/proc/dwarf_bench_find_lit_sconce(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/best_dist = INFINITY
	for(var/obj/structure/sconce/S in range(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, S) || !S.torch?.on || controller.has_failed(S))
			continue
		var/dist = get_dist(H, S)
		if(dist < best_dist)
			best_dist = dist
			. = S

/// Nearest drainable container holding at least min_vol of reagent_type (subtype match).
/proc/dwarf_bench_find_reagent_item(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, reagent_type, min_vol = 5, container_type = /obj/item/reagent_containers)
	for(var/obj/item/I in H.held_items)
		if(istype(I, container_type) && !controller.has_failed(I) && I.reagents?.has_reagent_subtype(reagent_type, min_vol))
			return I
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		if(istype(I, container_type) && !controller.has_failed(I) && I.reagents?.has_reagent_subtype(reagent_type, min_vol))
			return I
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(istype(AM, container_type))
			var/obj/item/I = AM
			if(I.anchored || !isturf(I.loc) || controller.has_failed(I) || !I.reagents?.has_reagent_subtype(reagent_type, min_vol))
				continue
			var/dist = get_dist(H, I)
			if(dist < best_dist)
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			var/dist = get_dist(H, AM)
			if(dist >= best_dist)
				continue
			for(var/obj/item/inner in AM.contents)
				if(istype(inner, container_type) && !inner.anchored && !controller.has_failed(inner) && inner.reagents?.has_reagent_subtype(reagent_type, min_vol))
					best_dist = dist
					. = inner
					break
	if(.)
		return
	best_dist = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, DWARF_BENCH_SIGHT))
		var/dist = dwarf_ai_storey_dist(H, AM)
		if(dist >= best_dist)
			continue
		if(istype(AM, container_type))
			var/obj/item/I = AM
			if(!I.anchored && isturf(I.loc) && !controller.has_failed(I) && I.reagents?.has_reagent_subtype(reagent_type, min_vol))
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
			for(var/obj/item/inner in AM.contents)
				if(istype(inner, container_type) && !inner.anchored && !controller.has_failed(inner) && inner.reagents?.has_reagent_subtype(reagent_type, min_vol))
					best_dist = dist
					. = inner
					break

/// Nearest portable refillable vessel with at least min_space free volume.
/proc/dwarf_bench_find_vessel(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, min_space = 10, container_type = /obj/item/reagent_containers/glass)
	for(var/obj/item/I in H.held_items)
		if(istype(I, container_type) && !istype(I, /obj/item/reagent_containers/glass/sack) && !controller.has_failed(I) && I.reagents && (I.reagents.maximum_volume - I.reagents.total_volume >= min_space))
			return I
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		if(istype(I, container_type) && !istype(I, /obj/item/reagent_containers/glass/sack) && !controller.has_failed(I) && I.reagents && (I.reagents.maximum_volume - I.reagents.total_volume >= min_space))
			return I
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(istype(AM, container_type) && !istype(AM, /obj/item/reagent_containers/glass/sack))
			var/obj/item/I = AM
			if(I.anchored || !isturf(I.loc) || controller.has_failed(I) || !I.reagents || (I.reagents.maximum_volume - I.reagents.total_volume < min_space))
				continue
			var/dist = get_dist(H, I)
			if(dist < best_dist)
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			var/dist = get_dist(H, AM)
			if(dist >= best_dist)
				continue
			for(var/obj/item/inner in AM.contents)
				if(istype(inner, container_type) && !istype(inner, /obj/item/reagent_containers/glass/sack) && !inner.anchored && !controller.has_failed(inner) && inner.reagents && (inner.reagents.maximum_volume - inner.reagents.total_volume >= min_space))
					best_dist = dist
					. = inner
					break

/// Fuels and lights a heat-driven bench (brewery/l, stove, oven, smelter, alloy_smelter, forge).
/// Returns TRUE if a step was queued, FALSE if fuel/igniter could not be found.
/proc/dwarf_bench_fuel_and_light(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine, need_fuel, is_working)
	if(need_fuel)
		var/obj/item/fuel = dwarf_bench_find_fuel(H, controller)
		if(!fuel)
			return FALSE
		if((fuel in H.held_items) || dwarf_ai_is_stowed(H, fuel))
			controller.blackboard["dwarf_bench_item"] = WEAKREF(fuel)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_fuel, machine)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, fuel)
		return TRUE
	if(!is_working)
		var/obj/item/igniter = dwarf_bench_find_igniter(H, controller)
		if(igniter)
			if((igniter in H.held_items) || dwarf_ai_is_stowed(H, igniter))
				controller.blackboard["dwarf_bench_item"] = WEAKREF(igniter)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_light, machine)
			else
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, igniter)
			return TRUE
		var/obj/structure/sconce/sconce = dwarf_bench_find_lit_sconce(H, controller)
		if(sconce)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_take_torch, sconce)
			return TRUE
		return dwarf_bench_make_fire(H, controller, machine)
	return FALSE

/// Where nothing burns, a torch is lit for machine, bound of a stick and grain when there is none.
/// Returns TRUE if a step was queued.
/proc/dwarf_bench_make_fire(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	var/obj/item/flashlight/fueled/torch/torch = dwarf_craft_find_part(H, controller, /obj/item/flashlight/fueled/torch)
	if(torch && !torch.fuel) // burned down
		controller.note_failed(torch)
		torch = null
	if(torch)
		if((torch in H.held_items) || dwarf_ai_is_stowed(H, torch))
			controller.blackboard["dwarf_bench_item"] = WEAKREF(torch)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_light_torch, machine)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, torch)
		return TRUE
	var/obj/item/grain = dwarf_craft_find_part(H, controller, /obj/item/growable/cave_wheat) || dwarf_craft_find_part(H, controller, /obj/item/growable/barley)
	if(!grain)
		return FALSE
	var/obj/item/stick/stick = dwarf_craft_find_part(H, controller, /obj/item/stick)
	if(!stick)
		return dwarf_ai_make(H, controller, /obj/item/stick, machine)
	if(!(grain in H.held_items) && !dwarf_ai_is_stowed(H, grain))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, grain)
		return TRUE
	var/carried = (stick in H.held_items) || dwarf_ai_is_stowed(H, stick)
	controller.blackboard["dwarf_bench_item"] = WEAKREF(grain)
	controller.blackboard["dwarf_bench_dest"] = WEAKREF(stick)
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_bind_torch, carried ? machine : stick)
	return TRUE

// ---- 1. brewing (brewery, press, demijohn) --------------------------------------------

/// Runs the beer brewing pipeline: mount barrel -> grind grain if needed -> load grain + water -> fuel & light brewery.
/proc/dwarf_ai_brew_beer(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/structure/brewery/l/brew = dwarf_bench_find(H, controller, /obj/structure/brewery/l)
	if(!brew || !brew.right)
		return FALSE
	var/obj/structure/brewery/r/out = brew.right
	// Ensure output side has a barrel ready to catch brewed beer.
	if(!length(out.contents))
		var/obj/structure/barrel/target_barrel
		var/best_dist = INFINITY
		for(var/obj/structure/barrel/B in range(DWARF_BENCH_SIGHT, H))
			if(!same_storey(H, B) || !isturf(B.loc) || controller.has_failed(B))
				continue
			if(B.reagents && B.reagents.total_volume > 0 && !B.reagents.has_reagent_subtype(/datum/reagent/consumable/ethanol/beer))
				continue
			if(B.reagents && B.reagents.total_volume >= B.reagents.maximum_volume)
				continue
			var/dist = get_dist(H, B)
			if(dist < best_dist)
				best_dist = dist
				target_barrel = B
		if(target_barrel)
			controller.blackboard["dwarf_bench_dest"] = WEAKREF(out)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_mount_barrel, target_barrel)
			return TRUE

	// If wort or both water and grain are already loaded, fuel and light the brewery.
	var/has_grain = brew.reagents?.has_reagent_subtype(/datum/reagent/grain, 10)
	var/has_water = brew.reagents?.has_reagent(/datum/reagent/water, 10)
	var/has_wort = brew.reagents?.has_reagent_subtype(/datum/reagent/wort, 1)
	if(has_wort || (has_grain && has_water))
		if(!brew.working)
			return dwarf_bench_fuel_and_light(H, controller, brew, brew.fuel <= 0, brew.working)
		return FALSE

	// Load grain reagent from a grain sack (or mill grain into a sack first).
	if(!has_grain)
		var/obj/item/reagent_containers/glass/sack/sack = dwarf_bench_find_reagent_item(H, controller, /datum/reagent/grain, 10, /obj/item/reagent_containers/glass/sack)
		if(sack)
			if((sack in H.held_items) || dwarf_ai_is_stowed(H, sack))
				controller.blackboard["dwarf_bench_item"] = WEAKREF(sack)
				controller.blackboard["dwarf_bench_reagent"] = /datum/reagent/grain
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_pour_in, brew)
			else
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, sack)
			return TRUE
		if(dwarf_ai_mill_quern(H, controller, want_grain_only = TRUE))
			return TRUE
		return FALSE

	// Load water into the brewery from a water container (or scoop from a water barrel/tile).
	if(!has_water)
		var/obj/item/water_item = dwarf_bench_find_reagent_item(H, controller, /datum/reagent/water, 10)
		if(water_item)
			if((water_item in H.held_items) || dwarf_ai_is_stowed(H, water_item))
				controller.blackboard["dwarf_bench_item"] = WEAKREF(water_item)
				controller.blackboard["dwarf_bench_reagent"] = /datum/reagent/water
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_pour_in, brew)
			else
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, water_item)
			return TRUE
		return dwarf_ai_fill_water_vessel(H, controller)
	return FALSE

/// Runs the wine brewing pipeline: load pressable crops -> juice at press -> transfer juice to demijohn.
/proc/dwarf_ai_brew_wine(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, list/crops = list(/obj/item/growable/plump_helmet, /obj/item/growable/sweet_pod, /obj/item/growable/apple))
	var/obj/structure/press/press = dwarf_bench_find(H, controller, /obj/structure/press)
	var/obj/structure/demijohn/demi = dwarf_bench_find(H, controller, /obj/structure/demijohn)
	if(!press || !demi || press.busy_juicing)
		return FALSE
	// If already carrying juice, pour it into the demijohn.
	var/obj/item/juice_vessel = dwarf_bench_find_reagent_item(H, controller, /datum/reagent/consumable/juice, 10)
	if(juice_vessel && demi.reagents && (demi.reagents.maximum_volume - demi.reagents.total_volume >= 10))
		if((juice_vessel in H.held_items) || dwarf_ai_is_stowed(H, juice_vessel))
			controller.blackboard["dwarf_bench_item"] = WEAKREF(juice_vessel)
			controller.blackboard["dwarf_bench_reagent"] = /datum/reagent/consumable/juice
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_pour_in, demi)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, juice_vessel)
		return TRUE
	// If press has finished juice, scoop it with a vessel.
	if(press.reagents?.has_reagent_subtype(/datum/reagent/consumable/juice, 10))
		var/obj/item/vessel = dwarf_bench_find_vessel(H, controller, 10)
		if(!vessel)
			return FALSE
		if((vessel in H.held_items) || dwarf_ai_is_stowed(H, vessel))
			controller.blackboard["dwarf_bench_item"] = WEAKREF(vessel)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_press_scoop, press)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, vessel)
		return TRUE
	// If press has fruit/crops inside, squeeze them.
	if(press.get_pressable())
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_press_juice, press)
		return TRUE
	// Otherwise load a pressable crop.
	var/obj/item/crop
	for(var/kind in crops)
		crop = dwarf_craft_find_part(H, controller, kind)
		if(crop)
			break
	if(!crop)
		return FALSE
	if((crop in H.held_items) || dwarf_ai_is_stowed(H, crop))
		controller.blackboard["dwarf_bench_item"] = WEAKREF(crop)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_load_item, press)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, crop)
	return TRUE

/// Fills a portable empty vessel from a nearby water barrel or open water turf.
/proc/dwarf_ai_fill_water_vessel(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/item/vessel = dwarf_bench_find_vessel(H, controller, 15)
	if(!vessel)
		return FALSE
	if(!(vessel in H.held_items) && !dwarf_ai_is_stowed(H, vessel))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, vessel)
		return TRUE
	// Look for a water barrel first, then open surface water.
	var/atom/water_src
	var/best_dist = INFINITY
	for(var/obj/structure/barrel/B in range(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, B) || controller.has_failed(B) || !B.reagents?.has_reagent(/datum/reagent/water, 15))
			continue
		var/dist = get_dist(H, B)
		if(dist < best_dist)
			best_dist = dist
			water_src = B
	if(!water_src && (!GLOB.storey_pieces_count || storey_of(H) == 0))
		for(var/turf/open/water/W in view(DWARF_BENCH_SIGHT, H))
			if(W.frozen || !same_storey(H, W) || controller.has_failed(W))
				continue
			var/dist = get_dist(H, W)
			if(dist < best_dist)
				best_dist = dist
				water_src = W
	if(length(GLOB.loose_liquids))
		water_src = dwarf_ai_loose_water(H, controller, DWARF_BENCH_SIGHT, best_dist) || water_src
	if(!water_src)
		return FALSE
	controller.blackboard["dwarf_bench_item"] = WEAKREF(vessel)
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_fill_water, water_src)
	return TRUE

// ---- 2. milling (quern), cooking (stove & oven), butchering ---------------------------

/// Grinds cave wheat or barley at a quern into grain reagent (for brewing) or flour (for baking).
/// A millstone that turns does it by itself (power/millstone_ai.dm).
/proc/dwarf_ai_mill_quern(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, want_grain_only = FALSE)
	var/wanted = want_grain_only ? /datum/reagent/grain : /datum/reagent/flour
	var/obj/structure/quern/quern = dwarf_ai_find_mill(H, controller, wanted)
	if(!quern || quern.busy_operating)
		return FALSE
	if(istype(quern, /obj/structure/quern/millstone))
		return dwarf_ai_use_millstone(H, controller, quern, wanted, list(/obj/item/growable/cave_wheat, /obj/item/growable/barley))
	// If we want grain for brewing and quern already has grain reagent, scoop it into a sack!
	if(want_grain_only && quern.reagents?.has_reagent_subtype(/datum/reagent/grain, 10))
		var/obj/item/reagent_containers/glass/sack/sack = dwarf_craft_find_part(H, controller, /obj/item/reagent_containers/glass/sack)
		if(!sack)
			return FALSE
		if((sack in H.held_items) || dwarf_ai_is_stowed(H, sack))
			controller.blackboard["dwarf_bench_item"] = WEAKREF(sack)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_quern_scoop, quern)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, sack)
		return TRUE
	// If quern has grain items inside (or grain reagent when making flour), mill it!
	if(length(quern.contents) || (!want_grain_only && quern.reagents?.has_reagent_subtype(/datum/reagent/grain)))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_quern_mill, quern)
		return TRUE
	// If quern has flour ready and a sack is nearby, scoop it out.
	if(!want_grain_only && quern.reagents?.has_reagent_subtype(/datum/reagent/flour, 10))
		var/obj/item/reagent_containers/glass/sack/sack = dwarf_craft_find_part(H, controller, /obj/item/reagent_containers/glass/sack)
		if(sack)
			if((sack in H.held_items) || dwarf_ai_is_stowed(H, sack))
				controller.blackboard["dwarf_bench_item"] = WEAKREF(sack)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_quern_scoop, quern)
			else
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, sack)
			return TRUE
	// Otherwise load raw cave wheat or barley.
	var/obj/item/grain = dwarf_craft_find_part(H, controller, /obj/item/growable/cave_wheat)
	if(!grain)
		grain = dwarf_craft_find_part(H, controller, /obj/item/growable/barley)
	if(!grain)
		return FALSE
	if((grain in H.held_items) || dwarf_ai_is_stowed(H, grain))
		controller.blackboard["dwarf_bench_item"] = WEAKREF(grain)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_quern_load, quern)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, grain)
	return TRUE

/// Returns a /datum/cooking_recipe instance whose result matches path, or null.
/proc/dwarf_cooking_recipe_for(path)
	if(!ispath(path, /obj))
		return null
	for(var/recipe_type in GLOB.cooking_recipes)
		var/datum/cooking_recipe/R = GLOB.cooking_recipes[recipe_type]
		if(!R || !R.visible_in_list || !R.result)
			continue
		if(!istype(R, /datum/cooking_recipe/pot) && !istype(R, /datum/cooking_recipe/pan) && !istype(R, /datum/cooking_recipe/oven/sheet) && !istype(R, /datum/cooking_recipe/oven/cake))
			continue
		if(ispath(R.result, path))
			return R
	return null

/// Loads cookware with recipe's ingredients, places it on stove/oven, and fuels & lights the bench.
/proc/dwarf_ai_cook(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/cooking_recipe/recipe)
	if(!recipe)
		return FALSE
	var/is_oven = istype(recipe, /datum/cooking_recipe/oven)
	var/cookware_type
	if(istype(recipe, /datum/cooking_recipe/pot))
		cookware_type = /obj/item/reagent_containers/glass/cooking_pot
	else if(istype(recipe, /datum/cooking_recipe/pan))
		cookware_type = /obj/item/reagent_containers/glass/pan
	else if(istype(recipe, /datum/cooking_recipe/oven/sheet))
		cookware_type = /obj/item/reagent_containers/glass/baking_sheet
	else if(istype(recipe, /datum/cooking_recipe/oven/cake))
		cookware_type = /obj/item/reagent_containers/glass/cake_pan
	else
		return FALSE

	var/obj/structure/bench = dwarf_bench_find(H, controller, is_oven ? /obj/structure/oven : /obj/structure/stove)
	if(!bench)
		return FALSE

	// If the bench already has loaded cookware on it, fuel and light it!
	if(is_oven)
		var/obj/structure/oven/oven = bench
		if(length(oven.contents))
			if(!oven.working)
				return dwarf_bench_fuel_and_light(H, controller, oven, oven.fuel <= 0, oven.working)
			return FALSE
	else
		var/obj/structure/stove/stove = bench
		if(stove.left_item || stove.right_item)
			if(!stove.working)
				return dwarf_bench_fuel_and_light(H, controller, stove, stove.fuel <= 0, stove.working)
			return FALSE

	var/obj/item/reagent_containers/glass/cookware = dwarf_craft_find_part(H, controller, cookware_type)
	if(!cookware)
		return FALSE

	// Check missing item ingredients in cookware.
	for(var/req_type in recipe.req_items)
		var/needed = recipe.req_items[req_type]
		var/have = 0
		for(var/obj/item/inside in cookware.contents)
			if(istype(inside, req_type))
				have++
		if(have >= needed)
			continue
		var/obj/item/ing = dwarf_craft_find_part(H, controller, req_type)
		if(!ing)
			return FALSE
		if((ing in H.held_items) || dwarf_ai_is_stowed(H, ing))
			controller.blackboard["dwarf_bench_item"] = WEAKREF(ing)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_cookware_add, cookware)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, ing)
		return TRUE

	// Check missing reagent ingredients in cookware.
	for(var/req_reagent in recipe.req_reagents)
		var/needed_vol = recipe.req_reagents[req_reagent]
		if(cookware.reagents?.has_reagent(req_reagent, needed_vol))
			continue
		var/obj/item/src_item = dwarf_bench_find_reagent_item(H, controller, req_reagent, 5)
		if(src_item)
			if((src_item in H.held_items) || dwarf_ai_is_stowed(H, src_item))
				controller.blackboard["dwarf_bench_item"] = WEAKREF(src_item)
				controller.blackboard["dwarf_bench_reagent"] = req_reagent
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_pour_in, cookware)
			else
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, src_item)
			return TRUE
		if(ispath(req_reagent, /datum/reagent/water))
			return dwarf_ai_fill_water_vessel(H, controller)
		return FALSE

	// Cookware is loaded: place it on the stove or oven!
	if((cookware in H.held_items) || dwarf_ai_is_stowed(H, cookware))
		controller.blackboard["dwarf_bench_item"] = WEAKREF(cookware)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_load_item, bench)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, cookware)
	return TRUE

/// Finds a sharp butchering tool (kitchen knife, dagger, axe, sword) held, stowed, or nearby.
/proc/dwarf_bench_find_butcher_tool(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	for(var/obj/item/I in H.held_items)
		if(I.GetComponent(/datum/component/butchering) && !controller.has_failed(I))
			return I
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		if(I.GetComponent(/datum/component/butchering) && !controller.has_failed(I))
			return I
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(!I.GetComponent(/datum/component/butchering) || I.anchored || !isturf(I.loc) || controller.has_failed(I))
				continue
			var/dist = get_dist(H, I)
			if(dist < best_dist)
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			var/dist = get_dist(H, AM)
			if(dist >= best_dist)
				continue
			for(var/obj/item/inner in AM.contents)
				if(inner.GetComponent(/datum/component/butchering) && !inner.anchored && !controller.has_failed(inner))
					best_dist = dist
					. = inner
					break

/// Skins and butchers a dead animal corpse on H's storey using a sharp tool.
/proc/dwarf_ai_butcher(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/mob/living/simple_animal/corpse
	var/best_dist = INFINITY
	for(var/mob/living/simple_animal/A in oview(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, A) || A.stat != DEAD || !length(A.butcher_results) || controller.has_failed(A))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, get_turf(A), storey_of(A)))
			continue
		var/dist = get_dist(H, A)
		if(dist < best_dist)
			best_dist = dist
			corpse = A
	if(!corpse)
		return FALSE
	var/obj/item/tool = dwarf_bench_find_butcher_tool(H, controller)
	if(!tool)
		return FALSE
	if((tool in H.held_items) || dwarf_ai_is_stowed(H, tool))
		controller.blackboard["dwarf_bench_item"] = WEAKREF(tool)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_butcher, corpse)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, tool)
	return TRUE

// ---- 3. weaving (loom) & tanning (tanning rack) ---------------------------------------

/// Loads string onto a loom and weaves it into cloth.
/proc/dwarf_ai_weave_loom(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/structure/loom/loom = dwarf_bench_find(H, controller, /obj/structure/loom) || dwarf_bench_far(H, controller, /obj/structure/loom)
	if(!loom || loom.working)
		return FALSE
	if(loom.ready)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_loom_weave, loom)
		return TRUE
	var/obj/item/stack/sheet/string/str_item = dwarf_craft_find_part(H, controller, /obj/item/stack/sheet/string)
	if(!str_item || str_item.amount < 5)
		return dwarf_ai_spin(H, controller)
	if((str_item in H.held_items) || dwarf_ai_is_stowed(H, str_item))
		controller.blackboard["dwarf_bench_item"] = WEAKREF(str_item)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_load_item, loom)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, str_item)
	return TRUE

/// Hangs wet hide on a tanning rack, harvests finished dry hide, or wets hairless hide in a water barrel.
/proc/dwarf_ai_tan_rack(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/structure/tanning_rack/rack = dwarf_bench_find(H, controller, /obj/structure/tanning_rack)
	if(!rack)
		return FALSE
	if(length(rack.contents))
		if(istype(rack.contents[1], /obj/item/stack/sheet/dryhide))
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_tan_harvest, rack)
			return TRUE
		return FALSE
	var/obj/item/wethide = dwarf_craft_find_part(H, controller, /obj/item/stack/sheet/wethide)
	if(wethide)
		if((wethide in H.held_items) || dwarf_ai_is_stowed(H, wethide))
			controller.blackboard["dwarf_bench_item"] = WEAKREF(wethide)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_load_item, rack)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, wethide)
		return TRUE
	// If we have hairless hide and a water barrel, soak it to produce wet hide.
	var/obj/item/hairless = dwarf_craft_find_part(H, controller, /obj/item/stack/sheet/hairlesshide)
	if(hairless)
		var/obj/structure/barrel/water_barrel
		var/best_dist = INFINITY
		for(var/obj/structure/barrel/B in range(DWARF_BENCH_SIGHT, H))
			if(!same_storey(H, B) || controller.has_failed(B) || !B.reagents?.has_reagent(/datum/reagent/water, 10))
				continue
			var/dist = get_dist(H, B)
			if(dist < best_dist)
				best_dist = dist
				water_barrel = B
		if(water_barrel)
			if((hairless in H.held_items) || dwarf_ai_is_stowed(H, hairless))
				controller.blackboard["dwarf_bench_item"] = WEAKREF(hairless)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_load_item, water_barrel)
			else
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, hairless)
			return TRUE
	return FALSE

// ---- 4. smelting (smelter) & forging (forge + anvil + quench barrel) ------------------

/// Finds smeltable metal ore (refining into /obj/item/ingot) held, stowed, loose, or crated.
/proc/dwarf_bench_find_ore(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	for(var/obj/item/stack/ore/O in H.held_items)
		if(O.is_smeltable() && O.can_smelt() && ispath(O.get_smelted_type(), /obj/item/ingot) && !controller.has_failed(O))
			return O
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		if(istype(I, /obj/item/stack/ore))
			var/obj/item/stack/ore/O = I
			if(O.is_smeltable() && O.can_smelt() && ispath(O.get_smelted_type(), /obj/item/ingot) && !controller.has_failed(O))
				return O
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(istype(AM, /obj/item/stack/ore))
			var/obj/item/stack/ore/O = AM
			if(!O.is_smeltable() || !O.can_smelt() || !ispath(O.get_smelted_type(), /obj/item/ingot) || O.anchored || !isturf(O.loc) || controller.has_failed(O))
				continue
			var/dist = get_dist(H, O)
			if(dist < best_dist)
				best_dist = dist
				. = O
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			var/dist = get_dist(H, AM)
			if(dist >= best_dist)
				continue
			for(var/obj/item/inner in AM.contents)
				if(istype(inner, /obj/item/stack/ore))
					var/obj/item/stack/ore/O = inner
					if(O.is_smeltable() && O.can_smelt() && ispath(O.get_smelted_type(), /obj/item/ingot) && !O.anchored && !controller.has_failed(O))
						best_dist = dist
						. = O
						break
	if(.)
		return
	// None in sight: what lies in the stores.
	best_dist = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, DWARF_BENCH_SIGHT))
		var/obj/item/stack/ore/O = AM
		if(!istype(O) || !O.is_smeltable() || !O.can_smelt() || !ispath(O.get_smelted_type(), /obj/item/ingot) || O.anchored || !isturf(O.loc) || controller.has_failed(O))
			continue
		var/dist = dwarf_ai_storey_dist(H, O)
		if(dist < best_dist)
			best_dist = dist
			. = O

/// Loads ore into a smelter and fuels & lights it.
/proc/dwarf_ai_smelt(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/structure/smelter/smelter = dwarf_bench_find(H, controller, /obj/structure/smelter) || dwarf_bench_far(H, controller, /obj/structure/smelter)
	if(!smelter)
		return FALSE
	if(length(smelter.contents) && !smelter.working)
		return dwarf_bench_fuel_and_light(H, controller, smelter, smelter.fuel <= 0, smelter.working)
	if(length(smelter.contents) >= smelter.max_items)
		return FALSE
	var/obj/item/stack/ore/ore = dwarf_bench_find_ore(H, controller)
	if(!ore)
		return FALSE
	if((ore in H.held_items) || dwarf_ai_is_stowed(H, ore))
		controller.blackboard["dwarf_bench_item"] = WEAKREF(ore)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_load_item, smelter)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, ore)
	return TRUE

/// Returns a /datum/smithing_recipe instance whose result matches path, or null.
/proc/dwarf_smithing_recipe_for(path)
	if(!ispath(path, /obj) || !SSmaterials)
		return null
	for(var/recipe_type in SSmaterials.smithing_recipes_type)
		var/datum/smithing_recipe/R = SSmaterials.smithing_recipes_type[recipe_type]
		if(R?.result && ispath(R.result, path))
			return R
	return null

/// TRUE when a thing at path still wants something forged for it and H has no tongs, nor sees any.
/proc/dwarf_ai_lacks_tongs(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, path)
	if(ispath(path, /obj/item/ingot)) // out of the smelter
		return FALSE
	var/recipe = dwarf_craft_recipe_for(path)
	var/forging = !recipe && dwarf_smithing_recipe_for(path)
	if(recipe)
		for(var/type in dwarf_craft_recipe_reqs(recipe))
			if(ispath(type, /obj/item/partial) && dwarf_smithing_recipe_for(type) && !dwarf_craft_find_part(H, controller, type))
				forging = TRUE
				break
	return forging && !dwarf_ai_smith_tool(H, controller, /obj/item/tongs)

/// The tongs or smithing hammer H has or sees, else one lying anywhere about the fortress, or null.
/proc/dwarf_ai_smith_tool(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, type)
	RETURN_TYPE(/obj/item)
	. = dwarf_craft_find_part(H, controller, type)
	if(.)
		return
	var/best_dist = DWARF_AI_PATH_RANGE
	for(var/datum/weakref/ref as anything in GLOB.fortress?.overseer?.smith_tools)
		var/obj/item/tool = ref.resolve()
		if(!istype(tool, type) || !isturf(tool.loc) || tool.z != H.z || !dwarf_ai_item_accessible(H, controller, tool, TRUE))
			continue
		var/dist = dwarf_ai_storey_dist(H, tool)
		if(dist < best_dist)
			best_dist = dist
			. = tool

/// Finds an ingot compatible with smithing recipe R.
/proc/dwarf_bench_find_ingot(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/smithing_recipe/R)
	for(var/obj/item/ingot/I in H.held_items)
		if(dwarf_bench_ingot_ok(I, R) && !controller.has_failed(I))
			return I
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(istype(AM, /obj/item/ingot))
			var/obj/item/ingot/I = AM
			if(!dwarf_bench_ingot_ok(I, R) || I.anchored || !isturf(I.loc) || controller.has_failed(I))
				continue
			var/dist = get_dist(H, I) - dwarf_ai_bar_hardness(I) * 100 // the hardest metal, then the nearest
			if(dist < best_dist)
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			for(var/obj/item/ingot/inner in AM.contents)
				var/dist = get_dist(H, AM) - dwarf_ai_bar_hardness(inner) * 100
				if(dist < best_dist && dwarf_bench_ingot_ok(inner, R) && !inner.anchored && !controller.has_failed(inner))
					best_dist = dist
					. = inner
	// The stores may hold a harder one.
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, DWARF_BENCH_SIGHT))
		var/crated = istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE)
		for(var/obj/item/ingot/I in crated ? AM.contents : list(AM))
			var/dist = dwarf_ai_storey_dist(H, AM) - dwarf_ai_bar_hardness(I) * 100
			if(dist < best_dist && dwarf_bench_ingot_ok(I, R) && !I.anchored && (crated || isturf(I.loc)) && !controller.has_failed(I))
				best_dist = dist
				. = I

/proc/dwarf_bench_ingot_ok(obj/item/ingot/I, datum/smithing_recipe/R)
	if(!istype(I) || !R)
		return FALSE
	if(I.recipe && I.recipe.type != R.type)
		return FALSE
	if(!ispath(R.result, /obj/item/partial/pickaxe) && GLOB.fortress?.overseer?.keeps_ingot(I))
		return FALSE
	if(R.whitelisted_materials && !(I.materials in R.whitelisted_materials))
		return FALSE
	if(R.blacklisted_materials && (I.materials in R.blacklisted_materials))
		return FALSE
	return TRUE

/// Forges smithing recipe R using forge, anvil, tongs, smithing hammer, and a water barrel.
/proc/dwarf_ai_smith(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, datum/smithing_recipe/R)
	if(!R)
		return FALSE
	var/obj/structure/forge/forge = dwarf_bench_find(H, controller, /obj/structure/forge) || dwarf_bench_far(H, controller, /obj/structure/forge)
	var/obj/structure/anvil/anvil = dwarf_bench_find(H, controller, /obj/structure/anvil) || dwarf_bench_far(H, controller, /obj/structure/anvil)
	if(!forge || !anvil)
		return FALSE

	// Find a water barrel for quenching.
	var/obj/structure/barrel/quench_barrel
	var/best_dist = INFINITY
	for(var/obj/structure/barrel/B in range(DWARF_BENCH_SIGHT, anvil))
		if(!same_storey(anvil, B) || controller.has_failed(B) || !B.reagents?.has_reagent(/datum/reagent/water, 12))
			continue
		var/dist = get_dist(anvil, B)
		if(dist < best_dist)
			best_dist = dist
			quench_barrel = B
	if(!quench_barrel)
		return FALSE

	var/obj/item/tongs/tongs = dwarf_ai_smith_tool(H, controller, /obj/item/tongs)
	var/obj/item/hammer = dwarf_ai_tool(H, TOOL_SMITHING_HAMMER) || dwarf_ai_loose_tool(H, controller, TOOL_SMITHING_HAMMER) || dwarf_ai_smith_tool(H, controller, /obj/item/smithing_hammer)
	if(!tongs || !hammer)
		return FALSE
	// The forge is lit first: afterwards both hands are needed for the bar. It is stoked for the walk to the stores and back.
	if(!forge.working && !anvil.current_ingot && !length(tongs.contents) && dwarf_bench_find_ingot(H, controller, R))
		var/more = !forge.fuel
		if(!more && forge.fuel < DWARF_FORGE_FUEL)
			var/obj/item/fuel = dwarf_bench_find_fuel(H, controller)
			more = fuel && !istype(fuel, /obj/item/stack/sheet/planks) // those are for building
		return dwarf_bench_fuel_and_light(H, controller, forge, more, forge.working)
	if(!(tongs in H.held_items) && !dwarf_ai_is_stowed(H, tongs))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, tongs)
		return TRUE
	if(!(hammer in H.held_items) && !dwarf_ai_is_stowed(H, hammer))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, hammer)
		return TRUE

	// Step 1: If tongs hold a finished ingot, quench it in the water barrel.
	var/obj/item/ingot/held_ingot = locate() in tongs
	if(held_ingot)
		if(held_ingot.recipe && held_ingot.progress_current > held_ingot.progress_need)
			controller.blackboard["dwarf_bench_item"] = WEAKREF(tongs)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_quench, quench_barrel)
			return TRUE
		if(held_ingot.heattemp > 0 && !anvil.current_ingot)
			controller.blackboard["dwarf_bench_item"] = WEAKREF(tongs)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_load_item, anvil)
			return TRUE
		if(held_ingot.heattemp <= 0)
			if(!forge.working)
				return dwarf_bench_fuel_and_light(H, controller, forge, forge.fuel <= 0, forge.working)
			controller.blackboard["dwarf_bench_item"] = WEAKREF(tongs)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_heat_ingot, forge)
			return TRUE

	// Step 2: Work an ingot already sitting on the anvil.
	if(anvil.current_ingot)
		var/obj/item/ingot/on_anvil = anvil.current_ingot
		if(on_anvil.progress_current > on_anvil.progress_need || on_anvil.heattemp <= 0)
			// Finished or gone cold: lift it back into tongs.
			controller.blackboard["dwarf_bench_item"] = WEAKREF(tongs)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_load_item, anvil)
			return TRUE
		controller.blackboard["dwarf_bench_item"] = WEAKREF(hammer)
		controller.blackboard["dwarf_bench_smith_recipe"] = R.type
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_hammer_anvil, anvil)
		return TRUE

	// Step 3: Grab a suitable ingot with tongs (or smelt ore if none exists).
	var/obj/item/ingot/ingot = dwarf_bench_find_ingot(H, controller, R)
	if(!ingot)
		return dwarf_ai_smelt(H, controller)
	controller.blackboard["dwarf_bench_item"] = WEAKREF(tongs)
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_grab_ingot, ingot)
	return TRUE

// ---- autonomous low-reserve brewing & cooking upkeep ----------------------------------

/// Keeps basic drinks and meals flowing when no explicit workshop order is pending.
/proc/dwarf_ai_auto_kitchen_brew(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!H || !can_work_labor(H, FORTRESS_LABOR_WORKSHOP))
		return FALSE
	// 1. Brewing first: if less than 40u of alcohol is in sight, try beer or wine.
	var/booze_vol = 0
	for(var/atom/movable/AM in oview(DWARF_BENCH_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if((istype(AM, /obj/structure/barrel) || istype(AM, /obj/item/reagent_containers)) && AM.reagents)
			var/datum/reagent/alc = AM.reagents.has_reagent_subtype(/datum/reagent/consumable/ethanol)
			if(alc)
				booze_vol += alc.volume
				if(booze_vol >= 40)
					break
	if(booze_vol < 40)
		if(dwarf_ai_brew_beer(H, controller))
			return TRUE
		if(dwarf_ai_brew_wine(H, controller))
			return TRUE

	// 2. Butcher any dead animal corpse lying nearby.
	if(dwarf_ai_butcher(H, controller))
		return TRUE

	// 3. Cooking: if fewer than 3 prepared foods are in sight, cook a simple dish if ingredients exist.
	var/cooked_count = 0
	for(var/obj/item/food/F in oview(DWARF_BENCH_SIGHT, H))
		if(same_storey(H, F) && !F.rotten && !istype(F, /obj/item/food/badrecipe))
			cooked_count++
			if(cooked_count >= 3)
				break
	if(cooked_count < 3)
		var/static/list/upkeep_recipes = list(
			/datum/cooking_recipe/oven/sheet/baked_potato,
			/datum/cooking_recipe/oven/sheet/baked_fish,
			/datum/cooking_recipe/oven/sheet/bread,
			/datum/cooking_recipe/pot/veggie_stew,
			/datum/cooking_recipe/pot/carrot_soup,
			/datum/cooking_recipe/pot/potato_soup,
			/datum/cooking_recipe/pot/plump_soup,
			/datum/cooking_recipe/pot/plump_stew,
			/datum/cooking_recipe/pot/cooked_egg,
		)
		for(var/rtype in upkeep_recipes)
			var/datum/cooking_recipe/R = GLOB.cooking_recipes[rtype]
			if(R && dwarf_ai_cook(H, controller, R))
				return TRUE
	return FALSE

// ---- bench behaviors ------------------------------------------------------------------

/proc/dwarf_bench_take_bb_item(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/weakref/ref = controller.blackboard["dwarf_bench_item"]
	controller.blackboard["dwarf_bench_item"] = null
	var/obj/item/I = ref?.resolve()
	if(!I || QDELETED(I))
		return null
	if(dwarf_ai_is_stowed(H, I))
		dwarf_ai_withdraw_stowed(H, I, controller)
	if(!(I in H.held_items))
		if(!dwarf_ai_take_item(H, I, controller))
			return null
	dwarf_ai_wield(H, I)
	return I

/datum/ai_behavior/dwarf_need/bench_fuel/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	return !QDELETED(machine) && same_storey(H, machine)

/datum/ai_behavior/dwarf_need/bench_fuel/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	var/obj/item/fuel = dwarf_bench_take_bb_item(H, controller)
	if(!fuel)
		return FALSE
	// Open fuel door when the machine requires it.
	if(istype(machine, /obj/structure/brewery/l))
		var/obj/structure/brewery/l/B = machine
		if(!B.open && !B.working)
			B.open = TRUE
			B.update_appearance()
	else if(istype(machine, /obj/structure/stove))
		var/obj/structure/stove/S = machine
		if(!S.open && !S.working)
			S.open = TRUE
			S.update_appearance()
	else if(istype(machine, /obj/structure/alloy_smelter))
		var/obj/structure/alloy_smelter/alloy = machine
		if(!alloy.open)
			alloy.open = TRUE
			alloy.update_appearance()
	H.a_intent = INTENT_HELP
	H.face_atom(machine)
	H.limb_use(machine, fuel)
	machine.attackby(fuel, H)
	return TRUE

/datum/ai_behavior/dwarf_need/bench_light/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	return !QDELETED(machine) && same_storey(H, machine)

/datum/ai_behavior/dwarf_need/bench_light/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	var/obj/item/igniter = dwarf_bench_take_bb_item(H, controller)
	if(!igniter || igniter.get_temperature() <= 0)
		return FALSE
	// Close fuel door when required before lighting.
	if(istype(machine, /obj/structure/brewery/l))
		var/obj/structure/brewery/l/B = machine
		if(B.open)
			B.open = FALSE
			B.update_appearance()
	else if(istype(machine, /obj/structure/stove))
		var/obj/structure/stove/S = machine
		if(S.open)
			S.open = FALSE
			S.update_appearance()
	else if(istype(machine, /obj/structure/alloy_smelter))
		var/obj/structure/alloy_smelter/alloy = machine
		if(alloy.open)
			alloy.open = FALSE
			alloy.update_appearance()
	H.a_intent = INTENT_HELP
	H.face_atom(machine)
	H.limb_use(machine, igniter)
	machine.attackby(igniter, H)
	return TRUE

/datum/ai_behavior/dwarf_need/bench_light_torch/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	return !QDELETED(machine) && same_storey(H, machine)

/datum/ai_behavior/dwarf_need/bench_light_torch/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	var/obj/item/flashlight/fueled/torch/torch = dwarf_bench_take_bb_item(H, controller)
	if(!istype(torch))
		return FALSE
	if(!torch.on)
		torch.attack_self(H)
	return torch.on

/datum/ai_behavior/dwarf_need/bench_bind_torch/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/target)
	return !QDELETED(target) && dwarf_ai_storey_near(H, target)

/datum/ai_behavior/dwarf_need/bench_bind_torch/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/target)
	var/datum/weakref/stick_ref = controller.blackboard["dwarf_bench_dest"]
	controller.blackboard["dwarf_bench_dest"] = null
	var/obj/item/stick/stick = stick_ref?.resolve()
	var/obj/item/grain = dwarf_bench_take_bb_item(H, controller)
	if(QDELETED(stick) || !istype(stick) || !grain)
		return FALSE
	if(stick != target && !(stick in H.GetAllContents()))
		return FALSE
	H.a_intent = INTENT_HELP
	stick.attackby(grain, H)
	return QDELETED(stick)

/datum/ai_behavior/dwarf_need/bench_take_torch/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/sconce/sconce)
	return !QDELETED(sconce) && same_storey(H, sconce) && sconce.torch?.on

/datum/ai_behavior/dwarf_need/bench_take_torch/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/sconce/sconce)
	if(!dwarf_ai_free_hand(H, null, controller))
		return FALSE
	H.face_atom(sconce)
	H.limb_touch(sconce)
	sconce.attack_hand(H)
	return TRUE

/datum/ai_behavior/dwarf_need/bench_load_item/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	return !QDELETED(machine) && same_storey(H, machine)

/datum/ai_behavior/dwarf_need/bench_load_item/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	var/obj/item/I = dwarf_bench_take_bb_item(H, controller)
	if(!I)
		return FALSE
	if(istype(machine, /obj/structure/barrel))
		var/obj/structure/barrel/B = machine
		if(!B.open)
			B.open = TRUE
			B.reagents.flags = OPENCONTAINER
			B.update_appearance()
	H.a_intent = INTENT_HELP
	H.face_atom(machine)
	H.limb_use(machine, I)
	machine.attackby(I, H)
	return TRUE

/datum/ai_behavior/dwarf_need/bench_pour_in/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/dest)
	return !QDELETED(dest) && same_storey(H, dest) && dest.reagents

/datum/ai_behavior/dwarf_need/bench_pour_in/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/dest)
	var/obj/item/src_item = dwarf_bench_take_bb_item(H, controller)
	if(!src_item?.reagents || !dest.reagents)
		return FALSE
	H.face_atom(dest)
	H.limb_use(dest, src_item)
	dest.show_pouring(src_item, H)
	var/trans = src_item.reagents.trans_to(dest, min(src_item.reagents.total_volume, 40), transfered_by = H)
	src_item.update_appearance()
	dest.update_appearance()
	return trans > 0

/datum/ai_behavior/dwarf_need/bench_fill_water/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/water_src)
	return !QDELETED(water_src) && same_storey(H, water_src)

/datum/ai_behavior/dwarf_need/bench_fill_water/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/water_src)
	var/obj/item/vessel = dwarf_bench_take_bb_item(H, controller)
	if(!vessel?.reagents)
		return FALSE
	H.face_atom(water_src)
	H.limb_use(water_src, vessel)
	var/space = vessel.reagents.maximum_volume - vessel.reagents.total_volume
	if(space <= 0)
		return FALSE
	if(istype(water_src, /obj/structure/barrel))
		var/obj/structure/barrel/B = water_src
		if(!B.open)
			B.open = TRUE
			B.reagents.flags = OPENCONTAINER
			B.update_appearance()
		var/trans = B.reagents.trans_to(vessel, min(space, 40), transfered_by = H)
		B.update_appearance()
		vessel.update_appearance()
		return trans > 0
	if(istype(water_src, /turf/open/water))
		var/turf/open/water/W = water_src
		if(W.frozen)
			return FALSE
		vessel.reagents.add_reagent(/datum/reagent/water, min(space, 40))
		vessel.update_appearance()
		playsound(H, 'sound/effects/slosh.ogg', 25, TRUE)
		return TRUE
	if(istype(water_src, /obj/effect/liquid))
		var/obj/effect/liquid/L = water_src
		if(L.kind != LIQUID_WATER || L.is_frozen())
			return FALSE
		vessel.reagents.add_reagent(/datum/reagent/water, min(space, 40))
		vessel.update_appearance()
		playsound(H, 'sound/effects/slosh.ogg', 25, TRUE)
		return TRUE
	return FALSE

/datum/ai_behavior/dwarf_need/bench_mount_barrel/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/barrel/B)
	return !QDELETED(B) && isturf(B.loc) && same_storey(H, B)

/datum/ai_behavior/dwarf_need/bench_mount_barrel/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/barrel/B)
	var/datum/weakref/dest_ref = controller.blackboard["dwarf_bench_dest"]
	controller.blackboard["dwarf_bench_dest"] = null
	var/obj/structure/brewery/r/out = dest_ref?.resolve()
	if(!out || QDELETED(out) || length(out.contents) || !same_storey(H, out))
		return FALSE
	H.face_atom(B)
	H.limb_touch(B)
	B.forceMove(out)
	out.update_appearance()
	return TRUE

/datum/ai_behavior/dwarf_need/bench_press_juice/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/press/press)
	return !QDELETED(press) && same_storey(H, press) && !press.busy_juicing && press.get_pressable()

/datum/ai_behavior/dwarf_need/bench_press_juice/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/press/press)
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 30 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_press), H, controller, press)
	return TRUE

/proc/dwarf_ai_run_press(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/press/press)
	if(!QDELETED(press) && !press.busy_juicing)
		press.busy_juicing = TRUE
		press.icon_state = "press_working"
		press.update_appearance()
		while(!QDELETED(press) && !QDELETED(H) && H.stat == CONSCIOUS && press.get_pressable())
			H.face_atom(press)
			H.limb_work_as("crank")
			if(!do_after(H, press.time_to_juice, press) || QDELETED(press) || QDELETED(H))
				break
			press.squeeze()
		if(!QDELETED(press))
			press.busy_juicing = FALSE
			if(!length(press.contents))
				press.icon_state = press.reagents.total_volume ? "press_finished" : "press_open"
			else
				press.icon_state = "press_open_item"
			press.update_appearance()
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/datum/ai_behavior/dwarf_need/bench_press_scoop/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/press/press)
	return !QDELETED(press) && same_storey(H, press) && press.reagents?.total_volume > 0

/datum/ai_behavior/dwarf_need/bench_press_scoop/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/press/press)
	var/obj/item/vessel = dwarf_bench_take_bb_item(H, controller)
	if(!vessel?.reagents)
		return FALSE
	H.face_atom(press)
	H.limb_use(press, vessel)
	var/trans = press.reagents.trans_to(vessel, min(vessel.reagents.maximum_volume - vessel.reagents.total_volume, 40), transfered_by = H)
	press.update_appearance()
	vessel.update_appearance()
	return trans > 0

/datum/ai_behavior/dwarf_need/bench_quern_load/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/quern)
	return !QDELETED(quern) && same_storey(H, quern) && !quern.busy_operating

/datum/ai_behavior/dwarf_need/bench_quern_load/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/quern)
	var/obj/item/grain = dwarf_bench_take_bb_item(H, controller)
	if(!grain)
		return FALSE
	if(!quern.open)
		quern.open = TRUE
		quern.update_appearance()
	H.a_intent = INTENT_HELP
	H.face_atom(quern)
	H.limb_use(quern, grain)
	quern.attackby(grain, H)
	return TRUE

/datum/ai_behavior/dwarf_need/bench_quern_mill/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/quern)
	return !QDELETED(quern) && same_storey(H, quern) && !quern.busy_operating && (length(quern.contents) || quern.reagents?.has_reagent_subtype(/datum/reagent/grain))

/datum/ai_behavior/dwarf_need/bench_quern_mill/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/quern)
	if(quern.open)
		quern.open = FALSE
		quern.update_appearance()
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 15 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_quern), H, controller, quern)
	return TRUE

/proc/dwarf_ai_run_quern(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/quern)
	if(!QDELETED(quern) && !QDELETED(H))
		H.face_atom(quern)
		quern.attack_hand(H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/datum/ai_behavior/dwarf_need/bench_quern_scoop/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/quern)
	return !QDELETED(quern) && same_storey(H, quern) && !quern.busy_operating && quern.reagents?.total_volume > 0

/datum/ai_behavior/dwarf_need/bench_quern_scoop/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/quern/quern)
	var/obj/item/reagent_containers/glass/sack/sack = dwarf_bench_take_bb_item(H, controller)
	if(!istype(sack))
		return FALSE
	if(!quern.open)
		quern.open = TRUE
		quern.update_appearance()
	H.face_atom(quern)
	H.limb_use(quern, sack)
	var/vol = quern.reagents.trans_to(sack, min(sack.reagents.maximum_volume - sack.reagents.total_volume, 40), transfered_by = H)
	sack.update_appearance()
	quern.update_appearance()
	return vol > 0

/datum/ai_behavior/dwarf_need/bench_cookware_add/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/cookware)
	return !QDELETED(cookware) && same_storey(H, cookware)

/datum/ai_behavior/dwarf_need/bench_cookware_add/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/cookware)
	var/obj/item/ing = dwarf_bench_take_bb_item(H, controller)
	if(!ing || QDELETED(cookware))
		return FALSE
	H.a_intent = INTENT_HELP
	H.face_atom(cookware)
	H.limb_use(cookware, ing)
	if(SEND_SIGNAL(cookware, COMSIG_TRY_STORAGE_INSERT, ing, H, TRUE, FALSE))
		cookware.update_appearance()
		return TRUE
	cookware.attackby(ing, H)
	cookware.update_appearance()
	return ing.loc == cookware

/datum/ai_behavior/dwarf_need/bench_butcher/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/corpse)
	return !QDELETED(corpse) && corpse.stat == DEAD && length(corpse.butcher_results) && same_storey(H, corpse)

/datum/ai_behavior/dwarf_need/bench_butcher/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/corpse)
	var/obj/item/tool = dwarf_bench_take_bb_item(H, controller)
	if(!tool)
		return FALSE
	H.face_atom(corpse)
	H.a_intent = INTENT_HARM
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 12 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_butcher), H, controller, tool, corpse)
	return TRUE

/proc/dwarf_ai_run_butcher(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/tool, mob/living/simple_animal/corpse)
	if(!QDELETED(H) && !QDELETED(tool) && !QDELETED(corpse))
		tool.melee_attack_chain(H, corpse)
		H.a_intent = INTENT_HELP
		if(LAZYLEN(H.do_afters))
			return // skinning or butchering goes on by itself, and the planner waits
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/datum/ai_behavior/dwarf_need/bench_loom_weave/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/loom/loom)
	return !QDELETED(loom) && same_storey(H, loom) && loom.ready && !loom.working

/datum/ai_behavior/dwarf_need/bench_loom_weave/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/loom/loom)
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 20 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_loom), H, controller, loom)
	return TRUE

/proc/dwarf_ai_run_loom(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/loom/loom)
	if(!QDELETED(H) && !QDELETED(loom))
		H.face_atom(loom)
		loom.attack_hand(H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/datum/ai_behavior/dwarf_need/bench_tan_harvest/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/tanning_rack/rack)
	return !QDELETED(rack) && same_storey(H, rack) && length(rack.contents) && istype(rack.contents[1], /obj/item/stack/sheet/dryhide)

/datum/ai_behavior/dwarf_need/bench_tan_harvest/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/tanning_rack/rack)
	H.face_atom(rack)
	H.limb_touch(rack)
	rack.attack_hand(H)
	return TRUE

/datum/ai_behavior/dwarf_need/bench_grab_ingot/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/ingot/ingot)
	return !QDELETED(ingot) && same_storey(H, ingot)

/datum/ai_behavior/dwarf_need/bench_grab_ingot/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/ingot/ingot)
	var/obj/item/tongs/tongs = dwarf_bench_take_bb_item(H, controller)
	if(!istype(tongs) || length(tongs.contents))
		return FALSE
	H.a_intent = INTENT_HELP
	H.face_atom(ingot)
	H.limb_use(ingot, tongs)
	ingot.attackby(tongs, H)
	return length(tongs.contents) > 0

/datum/ai_behavior/dwarf_need/bench_heat_ingot/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/forge/forge)
	return !QDELETED(forge) && same_storey(H, forge) && forge.working

/datum/ai_behavior/dwarf_need/bench_heat_ingot/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/forge/forge)
	var/obj/item/tongs/tongs = dwarf_bench_take_bb_item(H, controller)
	if(!istype(tongs) || !length(tongs.contents))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 5 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_forge), H, controller, forge, tongs)
	return TRUE

/proc/dwarf_ai_run_forge(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/forge/forge, obj/item/tongs/tongs)
	if(!QDELETED(H) && !QDELETED(forge) && !QDELETED(tongs))
		H.a_intent = INTENT_HELP
		H.face_atom(forge)
		H.limb_use(forge, tongs)
		forge.attackby(tongs, H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/datum/ai_behavior/dwarf_need/bench_hammer_anvil/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/anvil/anvil)
	return !QDELETED(anvil) && same_storey(H, anvil) && anvil.current_ingot && anvil.current_ingot.heattemp > 0

/datum/ai_behavior/dwarf_need/bench_hammer_anvil/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/anvil/anvil)
	var/obj/item/hammer = dwarf_bench_take_bb_item(H, controller)
	var/recipe_type = controller.blackboard["dwarf_bench_smith_recipe"]
	controller.blackboard["dwarf_bench_smith_recipe"] = null
	if(!hammer || hammer.tool_behaviour != TOOL_SMITHING_HAMMER || !anvil.current_ingot)
		return FALSE
	var/datum/smithing_recipe/R = SSmaterials?.smithing_recipes_type?[recipe_type]
	if(R && !anvil.current_ingot.recipe)
		anvil.current_ingot.recipe = R
	if(!anvil.current_ingot.recipe)
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 15 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_anvil), H, controller, anvil, hammer)
	return TRUE

/proc/dwarf_ai_run_anvil(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/anvil/anvil, obj/item/hammer)
	var/obj/item/ingot/ingot = anvil?.current_ingot
	while(!QDELETED(H) && !QDELETED(anvil) && !QDELETED(hammer) && H.stat == CONSCIOUS && anvil.current_ingot == ingot && ingot.heattemp > 0 && ingot.progress_current <= ingot.progress_need)
		H.face_atom(anvil)
		anvil.hit(H, hammer)
		if(ingot.progress_current > ingot.progress_need)
			break
		if(!do_after(H, 0.5 SECONDS, anvil))
			break
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/datum/ai_behavior/dwarf_need/bench_quench/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/barrel/barrel)
	return !QDELETED(barrel) && same_storey(H, barrel) && barrel.reagents?.has_reagent(/datum/reagent/water, 12)

/datum/ai_behavior/dwarf_need/bench_quench/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/barrel/barrel)
	var/obj/item/tongs/tongs = dwarf_bench_take_bb_item(H, controller)
	if(!istype(tongs) || !length(tongs.contents))
		return FALSE
	if(!barrel.open)
		barrel.open = TRUE
		barrel.reagents.flags = OPENCONTAINER
		barrel.update_appearance()
	H.a_intent = INTENT_HELP
	H.face_atom(barrel)
	H.limb_use(barrel, tongs)
	barrel.attackby(tongs, H)
	barrel.update_appearance()
	return TRUE

#undef BB_DWARF_BUSY_UNTIL
#undef DWARF_BENCH_SIGHT
#undef DWARF_FORGE_FUEL

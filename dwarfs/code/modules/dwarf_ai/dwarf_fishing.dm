// Dwarf AI: fishing (fishing/), shearing sheep (mobs/sheep.dm) and spinning their wool (tailoring/wool.dm).
//
// - With little to eat in sight, a dwarf with a rod in reach goes to the water and sits there until something bites. It has
//   no window: it waits like a player who picks "Sit and wait", for the same fish.
// - Sheep kept in a pasture are shorn once their fleece has grown, with shears in reach.
// - Wool is spun when somebody ordered cloth and there is not enough string for the loom.
//
// Fishing is the labor FORTRESS_LABOR_FISH, shearing FORTRESS_LABOR_FARM, spinning goes with the order.

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define DWARF_FISH_SIGHT 16
/// With this much food in sight nobody goes fishing.
#define DWARF_FISH_FOOD 8

/// How much fresh food H sees on its storey, crates included, counted up to enough.
/proc/dwarf_ai_food_in_sight(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, range, enough)
	. = 0
	for(var/atom/movable/AM in range(range, H))
		if(!same_storey(H, AM))
			continue
		if(istype(AM, /obj/item/food))
			var/obj/item/food/F = AM
			if(!F.rotten)
				.++
		else if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			for(var/obj/item/food/F in AM.contents)
				if(!F.rotten)
					.++
		if(. >= enough)
			return

/// The nearest water with fish that H can go to, a turf or a dug storey piece, or null.
/proc/dwarf_ai_find_fishing(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/atom)
	var/storey = storey_of(H)
	var/best = INFINITY
	for(var/turf/T as anything in RANGE_TURFS(DWARF_FISH_SIGHT, H))
		var/distance = get_dist(H, T)
		if(distance >= best || !fishable(T, storey))
			continue
		var/atom/water = storey ? storey_piece_at(T, storey, /obj/structure/storey/dug) : T
		if(controller.has_failed(water) || !GLOB.fortress.burrow_allows_tile(H, T, storey) || !length(GLOB.fortress.fishing_spot_at(T, storey)?.seen))
			continue
		best = distance
		. = water

/// Sends H fishing when food is short. Returns TRUE when it queued something.
/proc/dwarf_ai_fish(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!GLOB.fortress || !can_work_labor(H, FORTRESS_LABOR_FISH))
		return FALSE
	var/obj/item/fishing_rod/rod = dwarf_craft_find_part(H, controller, /obj/item/fishing_rod)
	if(!rod || dwarf_ai_food_in_sight(H, controller, DWARF_FISH_SIGHT, DWARF_FISH_FOOD) >= DWARF_FISH_FOOD)
		return FALSE
	var/atom/water = dwarf_ai_find_fishing(H, controller)
	if(!water)
		return FALSE
	if((rod in H.held_items) || dwarf_ai_is_stowed(H, rod))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fish, water)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, rod)
	return TRUE

/datum/ai_behavior/dwarf_need/fish/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/water)
	return fishable(get_turf(water), storey_of(H))

/datum/ai_behavior/dwarf_need/fish/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/water)
	var/obj/item/fishing_rod/rod = locate() in H.held_items
	if(!rod)
		rod = locate() in dwarf_ai_stowed_items(H)
	if(!rod || !dwarf_ai_wield(H, rod))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_wait_for_fish), H, controller, rod, get_turf(water))
	return TRUE

/// Waits for one bite, then lets the planner go on.
/proc/dwarf_ai_wait_for_fish(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/fishing_rod/rod, turf/T)
	QDEL_NULL(rod.angling)
	rod.angling = new(H, rod, T, storey_of(H))
	H.face_atom(T)
	. = rod.angling.wait_for_bite()
	if(!QDELETED(rod))
		QDEL_NULL(rod.angling)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

// ---- shearing ----------------------------------------------------------------------------

/// Sends H to a sheep of the fortress's pastures that is ready to be shorn. Returns TRUE when it queued something.
/proc/dwarf_ai_shear(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/mob/living/simple_animal/sheep/ready
	var/best = INFINITY
	for(var/mob/living/simple_animal/sheep/S in oview(DWARF_FISH_SIGHT, H))
		var/distance = get_dist(H, S)
		if(distance >= best || !dwarf_ai_may_shear(H, S) || controller.has_failed(S))
			continue
		best = distance
		ready = S
	if(!ready)
		return FALSE
	var/obj/item/shears/shears = dwarf_craft_find_part(H, controller, /obj/item/shears)
	if(!shears)
		return FALSE
	if((shears in H.held_items) || dwarf_ai_is_stowed(H, shears))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/shear, ready)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, shears)
	return TRUE

/proc/dwarf_ai_may_shear(mob/living/carbon/human/H, mob/living/simple_animal/sheep/S)
	return S.stat != DEAD && S.pasture_name && S.is_woolly() && same_storey(H, S) && GLOB.fortress?.burrow_allows_tile(H, get_turf(S), storey_of(S))

/datum/ai_behavior/dwarf_need/shear/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/sheep/S)
	return dwarf_ai_may_shear(H, S)

/datum/ai_behavior/dwarf_need/shear/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/sheep/S)
	var/obj/item/shears/shears = locate() in H.held_items
	if(!shears)
		shears = locate() in dwarf_ai_stowed_items(H)
	if(!shears || !dwarf_ai_wield(H, shears))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 40 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_shear), H, controller, S, shears)
	return TRUE

/proc/dwarf_ai_run_shear(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/sheep/S, obj/item/shears/shears)
	S.shear(H, shears)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

// ---- spinning ----------------------------------------------------------------------------

/// Has H spin wool in reach. Returns TRUE when it queued something.
/proc/dwarf_ai_spin(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/item/stack/sheet/wool/wool = dwarf_craft_find_part(H, controller, /obj/item/stack/sheet/wool)
	if(!wool)
		return FALSE
	if((wool in H.held_items) || dwarf_ai_is_stowed(H, wool))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/spin, H)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, wool)
	return TRUE

/datum/ai_behavior/dwarf_need/spin
	behavior_flags = NONE

/datum/ai_behavior/dwarf_need/spin/perform(delta_time, datum/ai_controller/dwarf/controller, atom/target)
	var/mob/living/carbon/human/H = controller.pawn
	var/obj/item/stack/sheet/wool/wool = locate() in H.held_items
	if(!wool)
		wool = locate() in dwarf_ai_stowed_items(H)
	if(!wool || !dwarf_ai_wield(H, wool))
		finish_action(controller, FALSE)
		return
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 5 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_spin), H, controller, wool)
	finish_action(controller, TRUE)

/proc/dwarf_ai_run_spin(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/stack/sheet/wool/wool)
	wool.spin(H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

#undef BB_DWARF_BUSY_UNTIL
#undef DWARF_FISH_SIGHT
#undef DWARF_FISH_FOOD

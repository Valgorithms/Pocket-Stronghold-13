// Dwarf AI, farming: what rotted and what nobody needs goes into the compost bins of the overseer's farms, and
// the fertilizer from there goes on the plots, where a crop then grows faster and gives more.

/// A plot with less fertilizer than this gets more.
#define COMPOST_PLOT_LOW 10
/// A bin holding this much is left to itself.
#define COMPOST_BIN_FULL 70
/// Of a crop or a seed nobody has a use for, how many are kept all the same.
#define COMPOST_SPARE 8
/// How long a dwarf that found nothing to do here waits before it looks again.
#define COMPOST_LOOK (20 SECONDS)

/// The compost bins in the overseer's farms.
/datum/overseer/proc/compost_bins()
	. = list()
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.plan != "farm" || room.stage == OVERSEER_DIGGING)
			continue
		var/list/plan = overseer_plans()[room.plan]
		for(var/list/thing in plan["things"])
			var/obj/structure/composter/bin = storey_locate_at(/obj/structure/composter, room_spot(room, thing[2], thing[3]), room.storey)
			if(bin)
				. += bin

/// TRUE when nobody in the fortress has a use for I but as compost.
/proc/dwarf_ai_compost_fit(obj/item/I)
	if(!HAS_TRAIT(I, TRAIT_COMPOSTABLE) || I.for_merchants)
		return FALSE
	var/obj/item/growable/crop = I
	if(!istype(crop))
		return FALSE
	if(crop.rotten)
		return TRUE
	if(GLOB.growables_kept[crop.type] <= COMPOST_SPARE || crop.edible)
		return FALSE
	var/obj/item/growable/seeds/seeds = crop
	if(istype(seeds))
		return initial(seeds.plant.surface) && !istype(seeds, /obj/item/growable/seeds/sweet_pod)
	// Grain and fibre are kept for the kitchen and the tailor, dye plants go.
	return !dwarf_farm_used_by(crop.type)

/// Chooses compost work for H. Returns TRUE when it queued something.
/proc/dwarf_ai_compost(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/overseer/overseer = GLOB.fortress?.overseer
	if(!overseer?.enabled || world.time < controller.blackboard["dwarf_next_compost"])
		return FALSE
	controller.blackboard["dwarf_next_compost"] = world.time + COMPOST_LOOK
	var/list/bins = overseer.compost_bins()
	if(!length(bins))
		return FALSE
	// The plots first.
	var/obj/item/stack/fertilizer/carried = locate() in H.held_items
	var/obj/structure/farm_plot/hungry
	for(var/datum/overseer_room/room as anything in overseer.rooms)
		if(room.plan != "farm" || hungry)
			continue
		for(var/obj/structure/farm_plot/plot as anything in overseer.farm_plots(room))
			// It counts most when the crop ripens, and is used up in two minutes.
			if(plot.myplant && !plot.myplant.dead && plot.myplant.growthstage >= plot.myplant.growthstages - 1 && plot.fertlevel < COMPOST_PLOT_LOW && dwarf_ai_compost_near(H, controller, plot))
				hungry = plot
				break
	if(hungry)
		if(!carried)
			for(var/obj/item/stack/fertilizer/loose in dwarf_ai_supply_candidates(H))
				if(dwarf_ai_item_accessible(H, controller, loose, TRUE))
					controller.blackboard["dwarf_next_compost"] = 0
					controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, loose)
					return TRUE
		var/obj/structure/composter/ready
		for(var/obj/structure/composter/bin as anything in bins)
			if(bin.fertilizer > bin.consumed_per_item && dwarf_ai_compost_near(H, controller, bin))
				ready = bin
				break
		if(carried || ready)
			controller.blackboard["dwarf_next_compost"] = 0
			GLOB.fortress.claim_work(H, carried ? hungry : ready, 20 SECONDS)
			controller.queue_behavior(carried ? /datum/ai_behavior/dwarf_need/spread_compost : /datum/ai_behavior/dwarf_need/take_compost, carried ? hungry : ready)
			return TRUE
	var/obj/structure/composter/roomy
	for(var/obj/structure/composter/bin as anything in bins)
		if(bin.total_volume() < COMPOST_BIN_FULL && dwarf_ai_compost_near(H, controller, bin))
			roomy = bin
			break
	if(!roomy)
		return FALSE
	for(var/obj/item/I in H.held_items)
		if(dwarf_ai_compost_fit(I))
			controller.blackboard["dwarf_next_compost"] = 0
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fill_compost, roomy)
			return TRUE
	var/obj/item/best
	var/best_dist = INFINITY
	for(var/obj/item/growable/I in dwarf_ai_supply_candidates(H))
		var/dist = dwarf_ai_storey_dist(H, I)
		if(dist < best_dist && dwarf_ai_compost_fit(I) && dwarf_ai_item_accessible(H, controller, I, TRUE))
			best = I
			best_dist = dist
	if(!best)
		return FALSE
	controller.blackboard["dwarf_next_compost"] = 0
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, best)
	return TRUE

/// TRUE when H can go and work at A and nobody else is about to.
/proc/dwarf_ai_compost_near(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/A)
	return !controller.has_failed(A) && get_dist(H, A) <= DWARF_AI_PATH_RANGE && dwarf_ai_storey_near(H, A) && !GLOB.fortress.work_claimed(H, A) && GLOB.fortress.burrow_allows_tile(H, get_turf(A), storey_of(A))

/datum/ai_behavior/dwarf_need/spread_compost/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/farm_plot/plot)
	return plot.fertlevel < COMPOST_PLOT_LOW && !!(locate(/obj/item/stack/fertilizer) in H.held_items)

/datum/ai_behavior/dwarf_need/spread_compost/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/farm_plot/plot)
	var/obj/item/stack/fertilizer/carried = locate() in H.held_items
	H.face_atom(plot)
	H.limb_use(plot, carried)
	plot.attackby(carried, H)
	return plot.fertlevel >= COMPOST_PLOT_LOW

/datum/ai_behavior/dwarf_need/take_compost/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/composter/bin)
	return bin.fertilizer > bin.consumed_per_item

/datum/ai_behavior/dwarf_need/take_compost/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/composter/bin)
	if(!dwarf_ai_free_hand(H))
		return FALSE
	H.face_atom(bin)
	H.limb_touch(bin)
	bin.attack_hand(H)
	return !!(locate(/obj/item/stack/fertilizer) in H.held_items)

/datum/ai_behavior/dwarf_need/fill_compost/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/composter/bin)
	return bin.total_volume() < bin.max_volume

/datum/ai_behavior/dwarf_need/fill_compost/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/composter/bin)
	for(var/obj/item/I in H.held_items)
		if(!dwarf_ai_compost_fit(I))
			continue
		H.face_atom(bin)
		H.limb_use(bin, I)
		bin.attackby(I, H)
		return QDELETED(I)
	return FALSE

#undef COMPOST_PLOT_LOW
#undef COMPOST_BIN_FULL
#undef COMPOST_SPARE
#undef COMPOST_LOOK

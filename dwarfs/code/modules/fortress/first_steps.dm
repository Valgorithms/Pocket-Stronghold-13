// First steps checklist for a new fortress: six core goals (shelter, food, drink,
// beds, workshop, defence) that tick themselves off automatically as the fortress
// progresses, paired with links to the matching wiki guides.

#define FIRST_STEP_SHELTER "shelter"
#define FIRST_STEP_FOOD "food"
#define FIRST_STEP_DRINK "drink"
#define FIRST_STEP_BEDS "beds"
#define FIRST_STEP_WORKSHOP "workshop"
#define FIRST_STEP_DEFENCE "defence"

/datum/fortress_state
	/// Sticky completion flags for the six first-steps checklist goals (id -> TRUE).
	var/list/first_steps_done = list()

/// Ordered catalog of the six early-fortress milestones.
/datum/fortress_state/proc/first_steps_catalog()
	var/static/list/catalog = list(
		list(
			"id" = FIRST_STEP_SHELTER,
			"title" = "Shelter",
			"tip" = "Dig stairs into underground rock, enclose a room with a door, or designate a shelter burrow.",
			"wiki" = "fortress/storeys.html",
		),
		list(
			"id" = FIRST_STEP_FOOD,
			"title" = "Food",
			"tip" = "Plant an underground farm plot, mark a food stockpile, or stock up edible crops and meals.",
			"wiki" = "fortress/stockpiles.html",
		),
		list(
			"id" = FIRST_STEP_DRINK,
			"title" = "Drink",
			"tip" = "Keep a barrel of alcohol or drinks stocked, mark a drinks stockpile, or build a brewery.",
			"wiki" = "dwarf/health.html",
		),
		list(
			"id" = FIRST_STEP_BEDS,
			"title" = "Beds",
			"tip" = "Build at least one bed or hospital bed so dwarves have somewhere safe to rest and heal.",
			"wiki" = "dwarf/health.html",
		),
		list(
			"id" = FIRST_STEP_WORKSHOP,
			"title" = "Workshop",
			"tip" = "Build a workbench, carpenter's table, smelter, stove, brewery, or craft your first item.",
			"wiki" = "fortress/work-details.html",
		),
		list(
			"id" = FIRST_STEP_DEFENCE,
			"title" = "Defence",
			"tip" = "Raise a squad in Squads (IC tab), designate a shelter burrow, or build a drawbridge or cage trap.",
			"wiki" = "defence/squads.html",
		),
	)
	return catalog

/// Marks a first-steps checklist goal complete once.
/datum/fortress_state/proc/complete_first_step(id)
	if(!istext(id) || first_steps_done[id])
		return FALSE
	var/valid = FALSE
	for(var/list/entry as anything in first_steps_catalog())
		if(entry["id"] == id)
			valid = TRUE
			break
	if(!valid)
		return FALSE
	first_steps_done[id] = TRUE
	return TRUE

/// Immediately checks whether a newly built or crafted atom satisfies a first-steps goal.
/datum/fortress_state/proc/note_first_step_atom(atom/A)
	if(!A || length(first_steps_done) >= 6)
		return
	if(istype(A, /obj/structure/bed))
		complete_first_step(FIRST_STEP_BEDS)
	if(istype(A, /obj/structure/mineral_door))
		complete_first_step(FIRST_STEP_SHELTER)
	if(istype(A, /obj/structure/brewery) || istype(A, /obj/structure/press) || istype(A, /obj/structure/demijohn) || istype(A, /obj/structure/barrel))
		complete_first_step(FIRST_STEP_DRINK)
	if(istype(A, /obj/structure/crafter) || istype(A, /obj/structure/smelter) || istype(A, /obj/structure/alloy_smelter) || istype(A, /obj/structure/forge) || istype(A, /obj/structure/anvil) || istype(A, /obj/structure/stove) || istype(A, /obj/structure/oven) || istype(A, /obj/structure/quern) || istype(A, /obj/structure/loom) || istype(A, /obj/structure/tanning_rack) || istype(A, /obj/structure/brewery))
		complete_first_step(FIRST_STEP_WORKSHOP)
	if(istype(A, /obj/structure/drawbridge) || istype(A, /obj/structure/cage_trap))
		complete_first_step(FIRST_STEP_DEFENCE)
	if(istype(A, /obj/item/food))
		complete_first_step(FIRST_STEP_FOOD)

/// Lightweight periodic check (called on SSfortress tick and UI open) that ticks off
/// any first-steps milestone already achieved in the fortress.
/datum/fortress_state/proc/check_first_steps()
	if(length(first_steps_done) >= 6)
		return

	// Fast global / state checks first.
	if(!first_steps_done[FIRST_STEP_DEFENCE] && (length(squads) > 0 || length(burrows) > 0))
		complete_first_step(FIRST_STEP_DEFENCE)
	if(!first_steps_done[FIRST_STEP_SHELTER] && length(burrows) > 0)
		complete_first_step(FIRST_STEP_SHELTER)
	if(!first_steps_done[FIRST_STEP_BEDS] && length(GLOB.hospital_beds) > 0)
		complete_first_step(FIRST_STEP_BEDS)
	if(!first_steps_done[FIRST_STEP_FOOD] && length(GLOB.perishable_food) >= 4)
		complete_first_step(FIRST_STEP_FOOD)
	if(!first_steps_done[FIRST_STEP_WORKSHOP] && created_wealth > 0)
		complete_first_step(FIRST_STEP_WORKSHOP)

	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind == "food")
			complete_first_step(FIRST_STEP_FOOD)
		else if(S.kind == "drinks")
			complete_first_step(FIRST_STEP_DRINK)
		if(STOREY_IS_ROCK(S.storey))
			complete_first_step(FIRST_STEP_SHELTER)

	if(!first_steps_done[FIRST_STEP_WORKSHOP])
		for(var/oid in orders)
			var/datum/job_order/order = orders[oid]
			if(order.state == JOB_ORDER_DONE)
				complete_first_step(FIRST_STEP_WORKSHOP)
				break

	// Check around living dwarves and embark wagons (storey-safe, bounded range).
	var/list/anchors = list()
	for(var/obj/structure/embark_wagon/W as anything in GLOB.embark_wagons)
		if(!QDELETED(W) && isturf(W.loc))
			anchors += W
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H) || H.stat == DEAD || !isturf(H.loc))
			continue
		if(!first_steps_done[FIRST_STEP_SHELTER] && is_underground(H))
			complete_first_step(FIRST_STEP_SHELTER)
		if(length(anchors) < 4)
			anchors += H

	if(length(first_steps_done) >= 6)
		return

	for(var/atom/anchor as anything in anchors)
		if(length(first_steps_done) >= 6)
			break
		for(var/atom/movable/AM in range(12, anchor))
			if(!same_storey(anchor, AM))
				continue
			if(!first_steps_done[FIRST_STEP_SHELTER] && (istype(AM, /obj/structure/mineral_door) || istype(AM, /obj/structure/storey/stairs)))
				complete_first_step(FIRST_STEP_SHELTER)
			if(!first_steps_done[FIRST_STEP_FOOD] && istype(AM, /obj/structure/plant/garden))
				complete_first_step(FIRST_STEP_FOOD)
			if(!first_steps_done[FIRST_STEP_DRINK])
				if(istype(AM, /obj/structure/brewery) || istype(AM, /obj/structure/demijohn))
					complete_first_step(FIRST_STEP_DRINK)
				else if((istype(AM, /obj/structure/barrel) || istype(AM, /obj/item/reagent_containers)) && AM.reagents?.has_reagent_subtype(/datum/reagent/consumable/ethanol))
					complete_first_step(FIRST_STEP_DRINK)
			if(!first_steps_done[FIRST_STEP_BEDS] && istype(AM, /obj/structure/bed))
				complete_first_step(FIRST_STEP_BEDS)
			if(!first_steps_done[FIRST_STEP_WORKSHOP] && (istype(AM, /obj/structure/crafter) || istype(AM, /obj/structure/smelter) || istype(AM, /obj/structure/forge) || istype(AM, /obj/structure/stove) || istype(AM, /obj/structure/oven) || istype(AM, /obj/structure/brewery) || istype(AM, /obj/structure/loom) || istype(AM, /obj/structure/quern) || istype(AM, /obj/structure/tanning_rack)))
				complete_first_step(FIRST_STEP_WORKSHOP)
			if(!first_steps_done[FIRST_STEP_DEFENCE] && (istype(AM, /obj/structure/drawbridge) || istype(AM, /obj/structure/cage_trap)))
				complete_first_step(FIRST_STEP_DEFENCE)

/// Returns structured checklist data for Fortress Overview TGUI.
/datum/fortress_state/proc/first_steps_ui_data()
	check_first_steps()
	var/list/steps = list()
	var/done_count = 0
	for(var/list/entry as anything in first_steps_catalog())
		var/id = entry["id"]
		var/is_done = !!first_steps_done[id]
		if(is_done)
			done_count++
		steps += list(list(
			"id" = id,
			"title" = entry["title"],
			"tip" = entry["tip"],
			"wiki" = entry["wiki"],
			"done" = is_done,
		))
	return list(
		"steps" = steps,
		"done" = done_count,
		"total" = length(steps),
	)

/datum/fortress_state/proc/first_steps_save_record(list/record)
	var/list/saved = list()
	for(var/id in first_steps_done)
		if(first_steps_done[id])
			saved += id
	record["first_steps"] = saved

/datum/fortress_state/proc/first_steps_load_record(list/record)
	first_steps_done = list()
	if(!islist(record["first_steps"]))
		return
	for(var/id in record["first_steps"])
		if(istext(id))
			complete_first_step(id)

/mob/living/carbon/human/verb/fortress_first_steps()
	set name = "First Steps"
	set category = "IC"
	set desc = "Open the new-fortress checklist and player wiki links."
	GLOB.fortress_overview_panel.ui_interact(src)

#undef FIRST_STEP_SHELTER
#undef FIRST_STEP_FOOD
#undef FIRST_STEP_DRINK
#undef FIRST_STEP_BEDS
#undef FIRST_STEP_WORKSHOP
#undef FIRST_STEP_DEFENCE

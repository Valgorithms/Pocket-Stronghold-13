// Dwarf AI phase 4: workshops, mandates, workshop orders and strange moods.
//
// Workshop orders: the leader, the manager (anyone with no living leader) posts
// "make N things" on the Orders page of the Fortress window. Each counts what
// the fortress makes of that thing, by anyone, and is done when enough are made.
//
// A dwarf the AI runs, after its needs:
// 1. works its strange mood, when struck by one (AI dwarves may be, like players):
//    it claims a free workshop of the kind the mood wants, fetches each thing the
//    mood demands from where it lies in sight, and makes the artifact there;
// 2. works a workshop job: an open mandate first, else a workshop order (its own
//    claimed one, else an open one it claims). It picks a recipe that makes the
//    thing without a minigame, a free workshop that makes it, sets the recipe,
//    fetches the parts one at a time and assembles it.
// Jobs it can't get parts for are left alone for a while.

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define BB_DWARF_MAKE_ORDER "dwarf_make_order"

/// How far a crafter looks for workshops and parts.
#define DWARF_CRAFT_SIGHT 15

// ---- workshop orders ----------------------------------------------------------------

/// Posts a workshop order for amount of the thing at path (orderable_path()). Returns it, or null.
/datum/fortress_state/proc/post_workshop_order(mob/user, item_name, path, amount)
	amount = clamp(round(amount), 1, WORKSHOP_ORDER_MAX_AMOUNT)
	if(!orderable_path(path))
		return null
	var/datum/job_order/order = post_order(user, "Make [amount] [item_name].")
	if(!order)
		return null
	order.kind = JOB_ORDER_KIND_MAKE
	order.make_path = path
	order.amount = amount
	return order

/// Counts a newly made thing toward the workshop orders that ask for it.
/datum/fortress_state/proc/count_workshop_orders(obj/O)
	for(var/id in orders)
		var/datum/job_order/order = orders[id]
		if(order.kind != JOB_ORDER_KIND_MAKE || order.state == JOB_ORDER_DONE || !ispath(order.make_path, /obj) || !istype(O, order.make_path))
			continue
		var/count = 1
		if(isstack(O))
			var/obj/item/stack/S = O
			count = S.amount
		order.made += count
		if(order.made < order.amount)
			return
		if(!order.claimant_name)
			order.claimant_name = "the fortress"
		complete_order(order)
		return

/// Counts newly brewed or milled reagent batches (10u = 1 batch) toward reagent workshop orders.
/datum/fortress_state/proc/count_reagent_orders(reagent_path, volume = 10)
	if(!ispath(reagent_path, /datum/reagent) || volume <= 0)
		return
	var/batches = max(1, round(volume / 10))
	for(var/id in orders)
		var/datum/job_order/order = orders[id]
		if(order.kind != JOB_ORDER_KIND_MAKE || order.state == JOB_ORDER_DONE || !ispath(order.make_path, /datum/reagent) || !ispath(reagent_path, order.make_path))
			continue
		order.made += batches
		if(order.made < order.amount)
			return
		if(!order.claimant_name)
			order.claimant_name = "the fortress"
		complete_order(order)
		return

/// Everything that can be ordered on the Workshop Orders board: crafter recipes,
/// brewing, cooking, milling, butchering, weaving, tanning, smelting, and smithing.
/datum/fortress_state/proc/workshop_order_choices()
	var/list/base_choices = mandate_choices()
	var/list/choices = base_choices.Copy()
	choices["Brew: beer (brewery)"] = /datum/reagent/consumable/ethanol/beer
	choices["Brew: wine (press & demijohn)"] = /datum/reagent/consumable/ethanol/wine
	choices["Brew: mead (press & demijohn)"] = /datum/reagent/consumable/ethanol/wine/mead
	choices["Mill: flour (quern)"] = /datum/reagent/flour
	for(var/datum/reagent/dye/dye as anything in subtypesof(/datum/reagent/dye))
		choices["Mill: [initial(dye.name)] (quern)"] = dye
	for(var/datum/bench_job/work as anything in subtypesof(/datum/bench_job))
		if(initial(work.label))
			choices[initial(work.label)] = work
	choices["Dig: clay"] = /obj/item/stack/sheet/clay
	choices["Write: quire (written)"] = /obj/item/written_quire
	choices["Butcher: meat"] = /obj/item/food/meat/slab
	choices["Weave: cloth (loom)"] = /obj/item/stack/sheet/cloth
	choices["Tan: dry hide (tanning rack)"] = /obj/item/stack/sheet/dryhide
	choices["Smelt: metal ingot"] = /obj/item/ingot
	for(var/recipe_type in GLOB.cooking_recipes)
		var/datum/cooking_recipe/CR = GLOB.cooking_recipes[recipe_type]
		if(!CR || !CR.visible_in_list || !CR.result)
			continue
		if(!istype(CR, /datum/cooking_recipe/pot) && !istype(CR, /datum/cooking_recipe/pan) && !istype(CR, /datum/cooking_recipe/oven/sheet) && !istype(CR, /datum/cooking_recipe/oven/cake))
			continue
		var/obj/res = CR.result
		var/dish_name = initial(res.name)
		if(dish_name)
			var/label = "Cook: [dish_name]"
			if(!choices[label])
				choices[label] = CR.result
	if(SSmaterials)
		for(var/stype in SSmaterials.smithing_recipes_type)
			var/datum/smithing_recipe/SR = SSmaterials.smithing_recipes_type[stype]
			if(!SR?.result || !SR.name)
				continue
			var/label = "Smith: [SR.name]"
			if(!choices[label])
				choices[label] = SR.result
	sortTim(choices, GLOBAL_PROC_REF(cmp_text_asc))
	return choices

/mob/living/carbon/human/verb/fortress_workshop_orders()
	set name = "Work Orders"
	set category = "Fortress"
	set desc = "See the fortress's work orders, claim one, or post one for the workshops."
	open_fortress_window(src, "orders")

// ---- choosing work ---------------------------------------------------------------------

/// A recipe type that makes path (including carpenter/tailor recipes), preferring one workshop_type uses.
/proc/dwarf_craft_recipe_for(path, workshop_type)
	if(!ispath(path, /obj))
		return null
	var/static/list/recipe_cache = alist()
	var/cache_key = workshop_type ? "[path]|[workshop_type]" : "[path]"
	if(cache_key in recipe_cache)
		return recipe_cache[cache_key]
	var/found = null
	// One that makes the very thing comes before one that makes a kind of it.
	for(var/datum/crafter_recipe/R as anything in subtypesof(/datum/crafter_recipe))
		if(initial(R.result) == path && (!workshop_type || ispath(R, workshop_type)))
			recipe_cache[cache_key] = R
			return R
	for(var/datum/crafter_recipe/R as anything in subtypesof(/datum/crafter_recipe))
		if(!initial(R.result) || !ispath(initial(R.result), path))
			continue
		if(workshop_type && !ispath(R, workshop_type))
			continue
		found = R
		break
	recipe_cache[cache_key] = found
	return found

/// Cached reqs list for a crafter_recipe path, avoiding per-tick new/qdel churn.
/proc/dwarf_craft_recipe_reqs(recipe)
	var/static/list/reqs_cache = alist()
	var/list/cached = reqs_cache[recipe]
	if(cached)
		return cached
	var/datum/crafter_recipe/sample = new recipe
	cached = sample.reqs ? sample.reqs.Copy() : list()
	qdel(sample)
	reqs_cache[recipe] = cached
	return cached

/// TRUE when workshop can take recipe for H now.
/proc/dwarf_craft_workshop_free(obj/structure/crafter/workshop, recipe)
	if(workshop.busy || !ispath(recipe, workshop.used_recipe_type))
		return FALSE
	return !workshop.selected_recipe || workshop.selected_recipe.type == recipe

/// The nearest free workshop (same storey preferred, connected storeys fallback) that makes recipe, or null.
/proc/dwarf_craft_workshop(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, recipe)
	var/best_same
	var/best_same_dist = INFINITY
	var/best_conn
	var/best_conn_score = INFINITY
	for(var/obj/structure/crafter/workshop in range(DWARF_CRAFT_SIGHT, H))
		if(controller.has_failed(workshop) || !dwarf_craft_workshop_free(workshop, recipe) || !dwarf_ai_storey_near(H, workshop))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, get_turf(workshop), storey_of(workshop)))
			continue
		var/dist = get_dist(H, workshop)
		if(same_storey(H, workshop))
			if(dist < best_same_dist)
				best_same_dist = dist
				best_same = workshop
		else if(!best_same)
			var/score = dwarf_ai_storey_dist(H, workshop)
			if(score < best_conn_score)
				best_conn_score = score
				best_conn = workshop
	return best_same || best_conn

/// The nearest thing of type held by H, stowed in H's belt/back storage, lying in sight on H's storey, inside an accessible crate, or in a connected supply area, or null.
/proc/dwarf_craft_find_part(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, type)
	for(var/obj/item/I in H.held_items)
		if(istype(I, type) && !controller.has_failed(I))
			return I
	for(var/obj/item/I as anything in dwarf_ai_stowed_items(H))
		if(istype(I, type) && !controller.has_failed(I))
			return I
	var/best_dist = INFINITY
	for(var/atom/movable/AM in oview(DWARF_CRAFT_SIGHT, H))
		if(!same_storey(H, AM))
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(!istype(I, type) || I.anchored || !isturf(I.loc) || controller.has_failed(I))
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
				if(istype(inner, type) && !inner.anchored && !controller.has_failed(inner))
					best_dist = dist
					. = inner
					break
	if(.)
		return
	best_dist = INFINITY
	for(var/atom/movable/AM as anything in dwarf_ai_supply_candidates(H, DWARF_CRAFT_SIGHT))
		var/dist = dwarf_ai_storey_dist(H, AM)
		if(dist >= best_dist)
			continue
		if(isitem(AM))
			var/obj/item/I = AM
			if(istype(I, type) && !I.anchored && isturf(I.loc) && !controller.has_failed(I))
				best_dist = dist
				. = I
			continue
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM, TRUE))
			for(var/obj/item/inner in AM.contents)
				if(istype(inner, type) && !inner.anchored && !controller.has_failed(inner))
					best_dist = dist
					. = inner
					break

/// Chooses mood, workshop order, or autonomous brewing/cooking upkeep for H. Returns TRUE when it queued something.
/proc/dwarf_ai_craft(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(fort.mood && fort.mood.dwarf?.resolve() == H)
		return dwarf_ai_mood(H, controller)
	for(var/datum/fortress_mandate/mandate as anything in fort.mandates)
		if(!controller.has_failed(mandate) && dwarf_ai_make(H, controller, mandate.item_path, mandate))
			return TRUE
	var/datum/job_order/order = dwarf_make_order(H, controller)
	if((!order || order.standing) && dwarf_ai_mend_clothes(H, controller)) // mending comes before new clothes
		return TRUE
	if(order && dwarf_ai_make(H, controller, order.make_path, order))
		return TRUE
	if(dwarf_ai_auto_kitchen_brew(H, controller))
		return TRUE
	return FALSE

/// Autonomous survival upkeep crafting when no explicit orders exist and a basic tool is missing locally.
/// Never touches gems or artifacts; only crafts up to 1 missing pickaxe, axe, or builder hammer.
/proc/dwarf_ai_survival_craft(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!H || !can_work_labor(H, FORTRESS_LABOR_WORKSHOP))
		return FALSE
	var/static/list/basic_tools = list(
		/obj/item/pickaxe = TOOL_PICKAXE,
		/obj/item/axe = TOOL_AXE,
		/obj/item/builder_hammer = TOOL_BUILDER_HAMMER,
	)
	var/list/failed_tools = controller.blackboard["dwarf_auto_craft_failed"]
	if(!islist(failed_tools))
		failed_tools = list()
		controller.blackboard["dwarf_auto_craft_failed"] = failed_tools
	for(var/tool_path in basic_tools)
		var/fail_until = failed_tools[tool_path]
		if(fail_until && world.time < fail_until)
			continue
		var/behaviour = basic_tools[tool_path]
		if(dwarf_ai_tool(H, behaviour) || dwarf_ai_loose_tool(H, controller, behaviour))
			continue
		var/recipe = dwarf_craft_recipe_for(tool_path)
		if(!recipe)
			failed_tools[tool_path] = world.time + 1 MINUTES
			continue
		var/obj/structure/crafter/workshop = dwarf_craft_workshop(H, controller, recipe)
		if(!workshop || (workshop.selected_recipe && workshop.selected_recipe.type != recipe))
			continue
		if(workshop.selected_recipe && workshop.check_ready())
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/craft_assemble, workshop)
			return TRUE
		var/list/reqs = workshop.selected_recipe ? workshop.selected_recipe.reqs : dwarf_craft_recipe_reqs(recipe)
		var/found_step = FALSE
		var/missing_mat = FALSE
		for(var/type in reqs)
			if(ispath(type, /obj/item/stack/ore/gem) || ispath(type, /obj/item/stack/sheet/mineral/gem))
				missing_mat = TRUE
				break
			var/missing = reqs[type] - workshop.type_amount(type)
			if(missing <= 0)
				continue
			var/obj/item/part = dwarf_craft_find_part(H, controller, type)
			if(!part)
				missing_mat = TRUE
				break
			if((part in H.held_items) || dwarf_ai_is_stowed(H, part))
				controller.blackboard["dwarf_craft_recipe"] = recipe
				controller.blackboard["dwarf_craft_item"] = WEAKREF(part)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/craft_add, workshop)
			else
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, part)
			found_step = TRUE
			break
		if(found_step)
			return TRUE
		if(missing_mat)
			failed_tools[tool_path] = world.time + 1 MINUTES
	return FALSE

/// H's workshop order: the one it holds, else an open one it now claims. An order
/// whose work conditions (work_orders.dm) do not hold is left alone: the fortress
/// has what it asked for. So is one it kept failing to get parts for.
/proc/dwarf_make_order(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	var/key = fortress_member_key(H)
	var/datum/job_order/held = controller.blackboard[BB_DWARF_MAKE_ORDER]
	if(held && fort.orders[held.id] == held && held.state == JOB_ORDER_CLAIMED && held.claimant_key == key && !controller.has_failed(held) && !dwarf_ai_too_busy_for(H, held) && (!held.standing || dwarf_ai_can_tailor(H, controller, held)) && !dwarf_ai_lacks_tongs(H, controller, held.make_path))
		return held
	controller.blackboard[BB_DWARF_MAKE_ORDER] = null
	// An order held while its conditions stopped holding goes back on the board,
	// rather than staying claimed by a dwarf who will not work it.
	if(held && fort.orders[held.id] == held && held.state == JOB_ORDER_CLAIMED && held.claimant_key == key)
		fort.unclaim_order(H, held)
	var/list/ids = list()
	for(var/id in fort.orders)
		var/datum/job_order/order = fort.orders[id]
		if(!order.standing)
			ids += id
	// The fortress's own orders for clothes come last, and only to who can make them where it is.
	for(var/id in fort.orders - ids)
		if(dwarf_ai_can_tailor(H, controller, fort.orders[id]))
			ids += id
	for(var/id in ids)
		var/datum/job_order/order = fort.orders[id]
		if(order.kind != JOB_ORDER_KIND_MAKE || controller.has_failed(order) || dwarf_ai_too_busy_for(H, order) || !order_conditions_met(order))
			continue
		if((order.state == JOB_ORDER_OPEN || order.claimant_key == key) && dwarf_ai_lacks_tongs(H, controller, order.make_path))
			continue // the smith's
		if(order.state == JOB_ORDER_OPEN && !fort.claim_order(H, order))
			continue
		if(order.state != JOB_ORDER_CLAIMED || order.claimant_key != key)
			continue
		controller.blackboard[BB_DWARF_MAKE_ORDER] = order
		return order
	return null

/// One step towards making a thing at path for job (dispatches to specialized benches or crafters).
/proc/dwarf_ai_make(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, path, datum/job)
	// Specialized non-crafter benches first.
	if(dwarf_ai_is_bench_craft(path))
		if(dwarf_ai_bench_craft(H, controller, path))
			return TRUE
		controller.note_failed(job)
		return FALSE
	if(ispath(path, /datum/reagent/consumable/ethanol/beer))
		if(dwarf_ai_brew_beer(H, controller))
			return TRUE
		controller.note_failed(job)
		return FALSE
	if(ispath(path, /datum/reagent/consumable/ethanol/wine))
		if(dwarf_ai_brew_wine(H, controller))
			return TRUE
		controller.note_failed(job)
		return FALSE
	if(ispath(path, /datum/reagent/flour))
		if(dwarf_ai_mill_quern(H, controller, want_grain_only = FALSE))
			return TRUE
		controller.note_failed(job)
		return FALSE
	if(ispath(path, /obj/item/food/meat/slab))
		if(dwarf_ai_butcher(H, controller))
			return TRUE
		controller.note_failed(job)
		return FALSE
	if(ispath(path, /obj/item/stack/sheet/cloth))
		if(dwarf_ai_weave_loom(H, controller))
			return TRUE
		controller.note_failed(job)
		return FALSE
	if(ispath(path, /obj/item/stack/sheet/dryhide))
		if(dwarf_ai_tan_rack(H, controller))
			return TRUE
		controller.note_failed(job)
		return FALSE
	if(ispath(path, /obj/item/ingot))
		if(dwarf_ai_smelt(H, controller))
			return TRUE
		controller.note_failed(job)
		return FALSE

	var/datum/cooking_recipe/cook_recipe = dwarf_cooking_recipe_for(path)
	if(cook_recipe)
		if(dwarf_ai_cook(H, controller, cook_recipe))
			return TRUE
		controller.note_failed(job)
		return FALSE

	var/recipe = dwarf_craft_recipe_for(path)
	if(!recipe)
		var/datum/smithing_recipe/smith_recipe = dwarf_smithing_recipe_for(path)
		if(smith_recipe)
			if(dwarf_ai_smith(H, controller, smith_recipe))
				return TRUE
			controller.note_failed(job)
			return FALSE
		controller.note_failed(job)
		return FALSE
	recipe = dwarf_ai_scraps_recipe(H, controller, recipe)
	var/obj/structure/crafter/workshop = dwarf_craft_workshop(H, controller, recipe) || dwarf_bench_far(H, controller, /obj/structure/crafter, recipe)
	if(!workshop)
		// It may be taken up by a part of this that is still to be made there.
		var/list/parts = dwarf_craft_recipe_reqs(recipe)
		for(var/type in parts)
			if(dwarf_ai_makes_part(type) && !dwarf_craft_find_part(H, controller, type))
				return dwarf_ai_make(H, controller, type, job)
		if(dwarf_ai_go_to_workshop(H, controller))
			return TRUE
		controller.note_failed(job) // somebody nearer a workshop may do it
		return FALSE
	if(workshop.selected_recipe && workshop.check_ready())
		var/fuelled = dwarf_ai_fuel_kiln(H, controller, workshop)
		if(!isnull(fuelled))
			if(!fuelled)
				controller.note_failed(job)
			return fuelled
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/craft_assemble, workshop)
		return TRUE
	// The first part still missing (if it is a smithed part, smith it first!).
	var/list/reqs = workshop.selected_recipe ? workshop.selected_recipe.reqs : dwarf_craft_recipe_reqs(recipe)
	for(var/type in reqs)
		var/missing = reqs[type] - workshop.type_amount(type)
		if(missing <= 0)
			continue
		var/obj/item/part = dwarf_craft_find_part(H, controller, type)
		if(!part)
			var/datum/smithing_recipe/part_smith = dwarf_smithing_recipe_for(type)
			if(part_smith && dwarf_ai_smith(H, controller, part_smith))
				return TRUE
			if(ispath(type, /obj/item/stack/sheet/cloth) && dwarf_ai_weave_loom(H, controller))
				return TRUE
			if(dwarf_ai_makes_part(type) && dwarf_ai_make(H, controller, type, job))
				return TRUE
			controller.note_failed(job)
			return FALSE
		if((part in H.held_items) || dwarf_ai_is_stowed(H, part))
			controller.blackboard["dwarf_craft_recipe"] = recipe
			controller.blackboard["dwarf_craft_item"] = WEAKREF(part)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/craft_add, workshop)
		else
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, part)
		return TRUE
	return FALSE

/// The strange mood's next step for H. Returns TRUE when it queued something.
/proc/dwarf_ai_mood(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/strange_mood/mood = fort.mood
	if(mood.working)
		return TRUE
	var/obj/structure/crafter/workshop = mood.workshop?.resolve()
	if(!workshop)
		var/best_dist = INFINITY
		for(var/obj/structure/crafter/C in range(DWARF_CRAFT_SIGHT, H))
			if(!istype(C, mood.workshop_type) || C.busy || !same_storey(H, C) || controller.has_failed(C))
				continue
			var/dist = get_dist(H, C)
			if(dist < best_dist)
				best_dist = dist
				workshop = C
		if(!workshop)
			return FALSE
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/mood_work, workshop)
		return TRUE
	if(!fort.mood_demands_met())
		var/carrying = FALSE
		for(var/obj/item/I in H.held_items)
			for(var/path in mood.demands)
				if(mood.demands[path] > 0 && istype(I, path))
					carrying = TRUE
		if(!carrying)
			for(var/path in mood.demands)
				if(mood.demands[path] <= 0)
					continue
				var/obj/item/part = dwarf_craft_find_part(H, controller, path)
				if(part)
					if(dwarf_ai_is_stowed(H, part))
						dwarf_ai_withdraw_stowed(H, part, controller)
						controller.queue_behavior(/datum/ai_behavior/dwarf_need/mood_work, workshop)
					else if(part in H.held_items)
						controller.queue_behavior(/datum/ai_behavior/dwarf_need/mood_work, workshop)
					else
						controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, part)
					return TRUE
			return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/mood_work, workshop)
	return TRUE

// ---- behaviors ----------------------------------------------------------------------------

/datum/ai_behavior/dwarf_need/craft_add/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/crafter/workshop)
	return dwarf_craft_workshop_free(workshop, controller.blackboard["dwarf_craft_recipe"])

/datum/ai_behavior/dwarf_need/craft_add/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/crafter/workshop)
	var/recipe = controller.blackboard["dwarf_craft_recipe"]
	var/datum/weakref/item_ref = controller.blackboard["dwarf_craft_item"]
	controller.blackboard["dwarf_craft_item"] = null
	var/obj/item/stowed = item_ref?.resolve()
	if(stowed && dwarf_ai_is_stowed(H, stowed))
		dwarf_ai_withdraw_stowed(H, stowed, controller)
	if(!workshop.selected_recipe)
		workshop.selected_recipe = new recipe(workshop)
	var/added = FALSE
	H.a_intent = INTENT_HELP
	for(var/obj/item/I in H.held_items)
		if(!workshop.is_item_required(I))
			continue
		H.limb_use(workshop, I)
		var/went_in = FALSE
		// A stack goes in one at a time.
		for(var/i in 1 to 20)
			if(QDELETED(I) || !(I in H.held_items) || workshop.selected_recipe.reqs[I.type] - workshop.type_amount(I.type) <= 0)
				break
			var/before = workshop.type_amount(I.type)
			workshop.attackby(I, H)
			if(workshop.type_amount(I.type) <= before)
				break
			went_in = TRUE
			added = TRUE
		if(!QDELETED(I) && (I in H.held_items))
			// Refused (another material), or more than was needed: put it down here. The rest of a stack is still good.
			H.dropItemToGround(I)
			if(!went_in)
				controller.note_failed(I)
	workshop.update_appearance()
	return added

/datum/ai_behavior/dwarf_need/craft_assemble/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/crafter/workshop)
	return workshop.ready && !workshop.busy

/datum/ai_behavior/dwarf_need/craft_assemble/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/crafter/workshop)
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 4 MINUTES // a clumsy pair of hands takes three times as long, and is free again when it is done
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_assemble), H, controller, workshop)
	return TRUE

/// Assembles the workshop's recipe, the way a player's click would.
/proc/dwarf_ai_assemble(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/crafter/workshop)
	H.face_atom(workshop)
	workshop.attack_hand(H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/datum/ai_behavior/dwarf_need/mood_work/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/crafter/workshop)
	var/datum/strange_mood/mood = GLOB.fortress.mood
	return mood && mood.dwarf?.resolve() == H && !mood.working

/datum/ai_behavior/dwarf_need/mood_work/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/crafter/workshop)
	var/datum/action/strange_mood/action = locate() in H.actions
	if(!action)
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_mood_trigger), controller, action)
	return TRUE

/// Uses the Strange mood action beside the workshop: claims it, hands over what is
/// carried or lying around it, and starts the artifact once all is there.
/proc/dwarf_ai_mood_trigger(datum/ai_controller/dwarf/controller, datum/action/strange_mood/action)
	action.Trigger()
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/datum/ai_controller/dwarf/proc/release_make_order()
	var/datum/job_order/order = blackboard[BB_DWARF_MAKE_ORDER]
	blackboard[BB_DWARF_MAKE_ORDER] = null
	if(order && order.state == JOB_ORDER_CLAIMED && order.claimant_ref?.resolve() == pawn)
		order.state = JOB_ORDER_OPEN
		order.claimant_key = null
		order.claimant_name = null
		order.claimant_ref = null

#undef BB_DWARF_BUSY_UNTIL
#undef BB_DWARF_MAKE_ORDER
#undef DWARF_CRAFT_SIGHT

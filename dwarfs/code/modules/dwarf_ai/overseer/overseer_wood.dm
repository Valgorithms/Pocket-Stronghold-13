// Wood from far off, for a fortress whose own woods are felled (Fortress Mode).
//
// Dwarves look for work no further than one walk. When no tree is left that near, the overseer looks for the
// nearest one beyond, and somebody with an axe goes there for it: fells a few, splits the logs where they lie
// and carries the planks home. They eat, drink and flee on the way like anybody else.

/// How far from the stairs a dwarf goes for wood.
#define OVERSEER_FAR_WOODS 110
/// How often the nearest far tree is looked for again.
#define OVERSEER_WOODS_LOOK (4 MINUTES)
/// Planks that make a load, and the trees felled for one at most.
#define OVERSEER_WOOD_LOAD 30
#define OVERSEER_WOOD_TREES 4
/// Longer than this nobody stays out.
#define OVERSEER_WOOD_TIME (12 MINUTES)
/// How near the trees, logs and planks of a trip lie.
#define OVERSEER_WOOD_NEAR 10
/// Below this many planks, the logs counted as such, somebody goes.
#define OVERSEER_WOOD_LOW 60

/datum/overseer
	/// Those who are out for wood, as weakrefs.
	var/tmp/list/woodcutters = list()
	/// Where the nearest trees beyond the fortress's own stand, or null.
	var/tmp/turf/far_woods
	var/tmp/next_woods_look = 0

/// Looks for the nearest tree further than near tiles from the stairs, now and then.
/datum/overseer/proc/find_far_woods(near)
	if(world.time < next_woods_look)
		return
	next_woods_look = world.time + OVERSEER_WOODS_LOOK
	far_woods = null
	for(var/r in near + 1 to OVERSEER_FAR_WOODS)
		for(var/i in -r to r)
			for(var/turf/T in list(locate(x0 + i, y0 + r, z0), locate(x0 + i, y0 - r, z0), locate(x0 + r, y0 + i, z0), locate(x0 - r, y0 + i, z0)))
				if(storey_locate_at(/obj/structure/plant/tree, T, 0) && GLOB.fortress.may_plan_at(T, 0))
					far_woods = T
					return
		CHECK_TICK

/// TRUE when somebody more should go for wood.
/datum/overseer/proc/wants_far_wood()
	if(!far_woods || stocks["planks"] + stocks["logs"] * 4 >= OVERSEER_WOOD_LOW || fortress_under_attack())
		return FALSE
	var/out = 0
	for(var/datum/weakref/ref as anything in woodcutters.Copy())
		var/mob/living/carbon/human/H = ref.resolve()
		if(H && H.stat == CONSCIOUS && dwarf_ai_running(H) && H.ai_controller.blackboard["dwarf_wood_trip"])
			out++
		else
			woodcutters -= ref
	return out < 1 + round(GLOB.fortress.population() / 12)

/// The planks H holds, or null.
/proc/dwarf_ai_held_planks(mob/living/carbon/human/H)
	RETURN_TYPE(/obj/item/stack/sheet/planks)
	return locate(/obj/item/stack/sheet/planks) in H.held_items

/// Goes for wood where trees still stand, or goes on with it. Returns TRUE when it queued something.
/proc/dwarf_ai_wood_trip(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/overseer/overseer = GLOB.fortress?.overseer
	var/started = controller.blackboard["dwarf_wood_trip"]
	if(!overseer?.enabled || isnull(overseer.x0) || H.z != overseer.z0)
		controller.blackboard["dwarf_wood_trip"] = null
		return FALSE
	if(!started)
		if(!overseer.wants_far_wood() || !dwarf_ai_tool(H, TOOL_AXE) || !GLOB.fortress.burrow_allows_tile(H, overseer.far_woods, 0))
			return FALSE
		controller.blackboard["dwarf_wood_trip"] = started = world.time
		controller.blackboard["dwarf_wood_trees"] = 0
		overseer.woodcutters += WEAKREF(H)
	var/turf/stairs = locate(overseer.x0, overseer.y0, overseer.z0)
	var/obj/item/stack/sheet/planks/load = dwarf_ai_held_planks(H)
	var/late = world.time > started + OVERSEER_WOOD_TIME
	if(!late && !storey_of(H) && get_dist(H, stairs) > DWARF_AI_PATH_RANGE / 2 && load?.amount < OVERSEER_WOOD_LOAD)
		if(dwarf_ai_gather_wood(H, controller, load))
			return TRUE
		load = dwarf_ai_held_planks(H)
	if(!load && !late && !controller.blackboard["dwarf_wood_trees"] && overseer.far_woods && dwarf_ai_head_for(H, controller, overseer.far_woods, 0))
		return TRUE
	// Home with it.
	if(get_dist(H, stairs) > 6 && dwarf_ai_head_for(H, controller, stairs, 0))
		return TRUE
	controller.blackboard["dwarf_wood_trip"] = null
	overseer.woodcutters -= WEAKREF(H)
	if(load && H.dropItemToGround(load))
		load.set_storey(storey_of(H))
	return FALSE

/// Fells, splits and picks up what is near H, who is out for wood. Returns TRUE when it queued something.
/proc/dwarf_ai_gather_wood(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/stack/sheet/planks/load)
	var/obj/structure/plant/tree/tree
	var/obj/item/stack/sheet/planks/pile
	var/logs = 0
	var/tree_dist = INFINITY
	var/pile_dist = INFINITY
	for(var/atom/movable/thing as anything in range(OVERSEER_WOOD_NEAR, H)) // any storey: checked below
		if(!same_storey(H, thing) || !isturf(thing.loc))
			continue
		var/dist = get_dist(H, thing)
		if(istype(thing, /obj/item/log))
			logs++
		else if(istype(thing, /obj/structure/plant/tree))
			if(dist < tree_dist && !controller.has_failed(thing) && !GLOB.fortress.work_claimed(H, thing))
				tree = thing
				tree_dist = dist
		else if(istype(thing, /obj/item/stack/sheet/planks) && dist < pile_dist && !controller.has_failed(thing))
			pile = thing
			pile_dist = dist
	if(!load)
		if(tree && controller.blackboard["dwarf_wood_trees"] < OVERSEER_WOOD_TREES && dwarf_ai_tool(H, TOOL_AXE))
			controller.blackboard["dwarf_wood_trees"]++
			GLOB.fortress.claim_work(H, tree)
			controller.blackboard["dwarf_work_storey"] = 0
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/chop, tree)
			return TRUE
		if(logs && dwarf_ai_work_up(H, controller, /obj/item/log, TOOL_AXE))
			return TRUE
	if(!pile)
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/load_planks, pile)
	return TRUE

/// Takes a pile of planks up, or onto the ones it carries.
/datum/ai_behavior/dwarf_need/load_planks/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/pile)
	return !QDELETED(pile) && isturf(pile.loc)

/datum/ai_behavior/dwarf_need/load_planks/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/pile)
	var/obj/item/stack/sheet/planks/load = dwarf_ai_held_planks(H)
	if(!load)
		return dwarf_ai_take_item(H, pile, controller)
	var/before = load.amount
	pile.attackby(load, H)
	return load.amount > before

#undef OVERSEER_FAR_WOODS
#undef OVERSEER_WOODS_LOOK
#undef OVERSEER_WOOD_LOAD
#undef OVERSEER_WOOD_TREES
#undef OVERSEER_WOOD_TIME
#undef OVERSEER_WOOD_NEAR
#undef OVERSEER_WOOD_LOW

// Dwarf AI: dyeing, pottery, gem setting, bookmaking, beekeeping and reading (crafts/).
//
// Orders on the board and mandates lead to all but the last two: dwarf_ai_make() (dwarf_workshops.dm) comes here for the
// work that is not a recipe of a workshop, and for parts that a workshop here makes. Beekeeping is farm labor, done
// whenever a hive needs it. Dwarves read when they want to learn something.

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define DWARF_CRAFTS_SIGHT 16

// ---- finding things ------------------------------------------------------------------------

/// The nearest thing of type that H could take and that wanted(thing, extra) is TRUE for, or null: held, stowed, loose or crated.
/proc/dwarf_ai_find_wanted(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, type, wanted, extra)
	for(var/obj/item/I as anything in H.held_items + dwarf_ai_stowed_items(H))
		if(istype(I, type) && !controller.has_failed(I) && call(wanted)(I, extra))
			return I
	var/best = INFINITY
	for(var/atom/movable/AM in oview(DWARF_CRAFTS_SIGHT, H))
		var/distance = get_dist(H, AM)
		if(distance >= best || !same_storey(H, AM))
			continue
		var/list/there = list(AM)
		if(istype(AM, /obj/structure/closet/crate) && dwarf_ai_crate_usable(H, controller, AM))
			there = AM.contents
		else if(!isitem(AM) || !isturf(AM.loc))
			continue
		for(var/obj/item/I in there)
			if(istype(I, type) && !I.anchored && !controller.has_failed(I) && call(wanted)(I, extra))
				best = distance
				. = I
				break

/// Has H bring I to machine and work with it there, the way a player's click would. Returns TRUE.
/proc/dwarf_ai_bring_to(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I, obj/structure/machine)
	if((I in H.held_items) || dwarf_ai_is_stowed(H, I))
		controller.blackboard["dwarf_bench_item"] = WEAKREF(I)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/work_with, machine)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, I)
	return TRUE

/datum/ai_behavior/dwarf_need/work_with/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	return same_storey(H, machine)

/datum/ai_behavior/dwarf_need/work_with/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/machine)
	var/obj/item/I = dwarf_bench_take_bb_item(H, controller)
	if(!I)
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_work_with), H, controller, I, machine)
	return TRUE

/proc/dwarf_ai_run_work_with(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I, obj/structure/machine)
	H.a_intent = INTENT_HELP
	H.face_atom(machine)
	H.limb_use(machine, I)
	machine.attackby(I, H)
	// What is left is put down here for whoever carries it off. Both hands are needed for a log.
	if(!QDELETED(H) && !QDELETED(I) && (I in H.held_items))
		H.dropItemToGround(I)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

// ---- choosing the work ---------------------------------------------------------------------

/// TRUE for what dwarf_ai_bench_craft() can do.
/proc/dwarf_ai_is_bench_craft(path)
	return ispath(path, /datum/bench_job) || ispath(path, /datum/reagent/dye) || ispath(path, /datum/reagent/consumable/ethanol/wine/mead) || ispath(path, /obj/item/stack/sheet/clay) || ispath(path, /obj/item/written_quire)

/// TRUE for a part that a dwarf makes itself when it finds none.
/proc/dwarf_ai_makes_part(path)
	if(dwarf_ai_is_bench_craft(path) || ispath(path, /obj/item/stick) || ispath(path, /obj/item/weapon_hilt))
		return TRUE
	var/recipe = dwarf_craft_recipe_for(path)
	return ispath(recipe, /datum/crafter_recipe/kiln_recipe) || ispath(recipe, /datum/crafter_recipe/scribe_recipe)

/// One step of H's towards path. Returns TRUE when it queued something.
/proc/dwarf_ai_bench_craft(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, path)
	if(ispath(path, /datum/bench_job/dye))
		return dwarf_ai_dye(H, controller, copytext("[path]", length("/datum/bench_job/dye/") + 1))
	if(ispath(path, /datum/bench_job/set_gem))
		return dwarf_ai_set_gem(H, controller)
	if(ispath(path, /datum/reagent/dye))
		return dwarf_ai_mill_dye(H, controller, path)
	if(ispath(path, /datum/reagent/consumable/ethanol/wine/mead))
		return dwarf_ai_brew_wine(H, controller, list(/obj/item/growable/honeycomb))
	if(ispath(path, /obj/item/stack/sheet/clay))
		return dwarf_ai_dig_clay(H, controller)
	if(ispath(path, /obj/item/written_quire))
		return dwarf_ai_write(H, controller)
	return FALSE

// ---- dyeing --------------------------------------------------------------------------------

/proc/dwarf_ai_can_dye(obj/item/I, dye)
	return !!dyed_material(I.materials, dye)

/// Grinds dye_type for H at a quern: a plant goes in, is ground, and the dye is scooped into a sack.
/proc/dwarf_ai_mill_dye(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, dye_type)
	var/obj/structure/quern/quern = dwarf_ai_find_mill(H, controller, dye_type)
	if(!quern || quern.busy_operating)
		return FALSE
	var/static/list/plants = list(
		/datum/reagent/dye/blue = /obj/item/growable/dimple_cup,
		/datum/reagent/dye/red = /obj/item/growable/hide_root,
		/datum/reagent/dye/green = /obj/item/growable/blade_weed,
		/datum/reagent/dye/black = /obj/item/growable/sliver_barb)
	if(istype(quern, /obj/structure/quern/millstone))
		return dwarf_ai_use_millstone(H, controller, quern, dye_type, list(plants[dye_type]))
	if(length(quern.contents))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_quern_mill, quern)
		return TRUE
	if(quern.reagents.has_reagent_subtype(/datum/reagent/dye, 10))
		var/obj/item/sack = dwarf_craft_find_part(H, controller, /obj/item/reagent_containers/glass/sack)
		if(sack)
			if((sack in H.held_items) || dwarf_ai_is_stowed(H, sack))
				controller.blackboard["dwarf_bench_item"] = WEAKREF(sack)
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_quern_scoop, quern)
			else
				controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, sack)
			return TRUE
	var/obj/item/plant = plants[dye_type] && dwarf_craft_find_part(H, controller, plants[dye_type])
	if(!plant)
		return FALSE
	if((plant in H.held_items) || dwarf_ai_is_stowed(H, plant))
		controller.blackboard["dwarf_bench_item"] = WEAKREF(plant)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/bench_quern_load, quern)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, plant)
	return TRUE

/// Dyes cloth or string for H, making the dye first when there is none.
/proc/dwarf_ai_dye(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, dye)
	var/dye_type = text2path("/datum/reagent/dye/[dye]")
	if(!dye_type)
		return FALSE
	var/obj/structure/dye_vat/vat
	for(var/obj/structure/dye_vat/other in range(DWARF_CRAFTS_SIGHT, H))
		if(!same_storey(H, other) || other.busy || controller.has_failed(other) || !GLOB.fortress.burrow_allows_tile(H, get_turf(other), storey_of(other)))
			continue
		var/datum/reagent/dye/held = main_dye(other.reagents)
		if(held?.type == dye_type)
			vat = other
			break
		if(!held)
			vat = other
	if(!vat)
		return FALSE
	var/obj/item/cloth = dwarf_ai_find_wanted(H, controller, /obj/item/stack/sheet/cloth, GLOBAL_PROC_REF(dwarf_ai_can_dye), dye)
	if(!cloth)
		cloth = dwarf_ai_find_wanted(H, controller, /obj/item/stack/sheet/string, GLOBAL_PROC_REF(dwarf_ai_can_dye), dye)
	if(!cloth)
		return FALSE
	if(vat.reagents.has_reagent(dye_type, 2))
		return dwarf_ai_bring_to(H, controller, cloth, vat)
	var/obj/item/sack = dwarf_bench_find_reagent_item(H, controller, dye_type, 2, /obj/item/reagent_containers/glass/sack)
	if(sack)
		return dwarf_ai_bring_to(H, controller, sack, vat)
	return dwarf_ai_mill_dye(H, controller, dye_type)

// ---- clay and the kiln -----------------------------------------------------------------------

/// The nearest ground by the water that nobody has dug in, or null.
/proc/dwarf_ai_find_clay(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/turf/open/floor/dirt)
	if(storey_of(H))
		return null
	var/best = INFINITY
	for(var/turf/open/floor/dirt/T in view(DWARF_CRAFTS_SIGHT, H))
		var/distance = get_dist(H, T)
		if(distance >= best || T.digged_up || controller.has_failed(T) || T.is_blocked_turf(TRUE) || !has_clay(T) || !GLOB.fortress.burrow_allows_tile(H, T, 0))
			continue
		best = distance
		. = T

/proc/dwarf_ai_dig_clay(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/turf/T = dwarf_ai_find_clay(H, controller)
	if(!T)
		return FALSE
	if(dwarf_ai_tool(H, TOOL_SHOVEL) || dwarf_ai_tool(H, TOOL_PICKAXE))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/dig_clay, T)
		return TRUE
	var/obj/item/tool = dwarf_ai_loose_tool(H, controller, TOOL_SHOVEL) || dwarf_ai_loose_tool(H, controller, TOOL_PICKAXE)
	if(!tool)
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, tool)
	return TRUE

/datum/ai_behavior/dwarf_need/dig_clay/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/open/floor/dirt/T)
	return istype(T) && !T.digged_up && !storey_of(H)

/datum/ai_behavior/dwarf_need/dig_clay/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/open/floor/dirt/T)
	var/obj/item/tool = dwarf_ai_tool(H, TOOL_SHOVEL) || dwarf_ai_tool(H, TOOL_PICKAXE)
	if(!tool || !dwarf_ai_wield(H, tool))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_dig_clay), H, controller, T, tool)
	return TRUE

/proc/dwarf_ai_run_dig_clay(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/open/floor/dirt/T, obj/item/tool)
	H.face_atom(T)
	T.try_digdown(tool, H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/// Has H put fuel into workshop when it is a kiln without enough. Null when it needs none, else whether H found some.
/proc/dwarf_ai_fuel_kiln(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/crafter/kiln/workshop)
	if(!istype(workshop) || !workshop.needs_fuel())
		return null
	var/obj/item/fuel = dwarf_bench_find_fuel(H, controller)
	return fuel ? dwarf_ai_bring_to(H, controller, fuel, workshop) : FALSE

// ---- gem setting -----------------------------------------------------------------------------

/proc/dwarf_ai_wants_gem(obj/item/I)
	return I.takes_gem() && !I.gem_set

/// Cuts a gem if need be, lays it ready and sets it in finished goods.
/proc/dwarf_ai_set_gem(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/structure/gemcutter/cutter = dwarf_bench_find(H, controller, /obj/structure/gemcutter)
	if(!cutter || cutter.busy)
		return FALSE
	var/obj/item/goods = dwarf_ai_find_wanted(H, controller, /obj/item, GLOBAL_PROC_REF(dwarf_ai_wants_gem))
	if(!goods)
		return FALSE
	if(cutter.loaded_gem)
		return dwarf_ai_bring_to(H, controller, goods, cutter)
	var/obj/item/stone = dwarf_craft_find_part(H, controller, /obj/item/stack/sheet/mineral/gem) || dwarf_craft_find_part(H, controller, /obj/item/stack/ore/gem)
	return stone ? dwarf_ai_bring_to(H, controller, stone, cutter) : FALSE

// ---- writing and reading ------------------------------------------------------------------------

/// Has H write in a blank quire, made first when there is none.
/proc/dwarf_ai_write(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/item/quire/quire = dwarf_craft_find_part(H, controller, /obj/item/quire)
	if(!quire)
		return dwarf_ai_make(H, controller, /obj/item/quire) || dwarf_ai_make(H, controller, /obj/item/quire/parchment)
	if((quire in H.held_items) || dwarf_ai_is_stowed(H, quire))
		controller.blackboard["dwarf_bench_item"] = WEAKREF(quire)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/write, H)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, quire)
	return TRUE

/datum/ai_behavior/dwarf_need/write
	behavior_flags = NONE

/datum/ai_behavior/dwarf_need/write/perform(delta_time, datum/ai_controller/dwarf/controller, atom/target)
	var/mob/living/carbon/human/H = controller.pawn
	var/obj/item/quire/quire = dwarf_bench_take_bb_item(H, controller)
	if(!istype(quire))
		finish_action(controller, FALSE)
		return
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_write), H, controller, quire)
	finish_action(controller, TRUE)

/proc/dwarf_ai_run_write(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/quire/quire)
	var/list/subjects = writing_subjects(H)
	var/list/work = pick(subjects)
	for(var/list/subject as anything in subjects) // what was found out comes first
		if(subject["topic"] in GLOB.fortress.unwritten)
			work = subject
			break
	var/obj/item/done = quire.write(H, work)
	if(done && (done in H.held_items))
		H.dropItemToGround(done)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/// The nearest book H can read, one that teaches something before others, or null.
/proc/dwarf_ai_find_book(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/obj/item/writing)
	var/best = INFINITY
	for(var/atom/movable/AM in oview(DWARF_CRAFTS_SIGHT, H))
		if(!same_storey(H, AM) || !isturf(AM.loc) || controller.has_failed(AM))
			continue
		var/list/there = istype(AM, /obj/structure/bookcase) ? AM.contents : list(AM)
		for(var/obj/item/writing/book in there)
			var/distance = get_dist(H, AM) + (book.manual_skill && H.get_skill_level(book.manual_skill) < book.manual_level ? 0 : 100)
			if(book.title && distance < best)
				best = distance
				. = book

/// Sends H to read. Returns TRUE when it queued something.
/proc/dwarf_ai_read(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/item/writing/book = dwarf_ai_find_book(H, controller)
	if(!book)
		return FALSE
	controller.blackboard["dwarf_bench_item"] = WEAKREF(book)
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/read, isturf(book.loc) ? book : book.loc)
	return TRUE

/datum/ai_behavior/dwarf_need/read/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/movable/place)
	return isturf(place.loc) && same_storey(H, place)

/datum/ai_behavior/dwarf_need/read/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/movable/place)
	var/datum/weakref/ref = controller.blackboard["dwarf_bench_item"]
	controller.blackboard["dwarf_bench_item"] = null
	var/obj/item/writing/book = ref?.resolve()
	if(!book || (book != place && book.loc != place))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_read), H, controller, book, place)
	return TRUE

/proc/dwarf_ai_run_read(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/writing/book, atom/place)
	H.face_atom(place)
	book.read_through(H, place)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

// ---- bees ------------------------------------------------------------------------------------------

/// What the hives in sight need of H: a colony, a swarm taken off, or the honeycomb out. Returns TRUE when it queued something.
/proc/dwarf_ai_keep_bees(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/structure/hive/empty
	var/obj/structure/hive/ripe
	var/obj/structure/hive/crowded
	for(var/obj/structure/hive/hive in oview(DWARF_CRAFTS_SIGHT, H))
		if(hive.busy || !same_storey(H, hive) || !is_on_surface(hive) || controller.has_failed(hive) || !GLOB.fortress.burrow_allows_tile(H, get_turf(hive), storey_of(hive)))
			continue
		if(!hive.has_bees)
			empty = hive
			continue
		if(hive.has_honey() && !hive.keep_colony)
			ripe = hive
		if(hive.can_split())
			crowded = hive
	if(!empty && !ripe)
		return FALSE
	var/obj/item/bee_swarm/swarm = dwarf_craft_find_part(H, controller, /obj/item/bee_swarm)
	if(empty && swarm)
		return dwarf_ai_bring_to(H, controller, swarm, empty)
	// A swarm is taken off before the honeycomb goes, so that the hive is lived in again.
	if(crowded && !swarm)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/split_hive, crowded)
		return TRUE
	if(ripe)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/cut_honeycomb, ripe)
		return TRUE
	for(var/obj/structure/wild_bees/nest in oview(DWARF_CRAFTS_SIGHT, H))
		if(!nest.busy && same_storey(H, nest) && !controller.has_failed(nest) && GLOB.fortress.burrow_allows_tile(H, get_turf(nest), storey_of(nest)))
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/take_nest, nest)
			return TRUE
	return FALSE

/datum/ai_behavior/dwarf_need/split_hive/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/hive/hive)
	return same_storey(H, hive) && !hive.busy && hive.can_split()

/datum/ai_behavior/dwarf_need/split_hive/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/hive/hive)
	return dwarf_ai_bee_work(H, controller, hive, TYPE_PROC_REF(/obj/structure/hive, split))

/datum/ai_behavior/dwarf_need/cut_honeycomb/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/hive/hive)
	return same_storey(H, hive) && !hive.busy && hive.has_honey()

/datum/ai_behavior/dwarf_need/cut_honeycomb/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/hive/hive)
	return dwarf_ai_bee_work(H, controller, hive, TYPE_PROC_REF(/obj/structure/hive, cut_honeycomb))

/datum/ai_behavior/dwarf_need/take_nest/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/wild_bees/nest)
	return same_storey(H, nest) && !nest.busy

/datum/ai_behavior/dwarf_need/take_nest/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/wild_bees/nest)
	return dwarf_ai_bee_work(H, controller, nest, TYPE_PROC_REF(/obj/structure/wild_bees, take_swarm))

/proc/dwarf_ai_bee_work(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/bees, work)
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 30 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_bee_work), H, controller, bees, work)
	return TRUE

/proc/dwarf_ai_run_bee_work(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/bees, work)
	H.face_atom(bees)
	call(bees, work)(H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

#undef BB_DWARF_BUSY_UNTIL
#undef DWARF_CRAFTS_SIGHT

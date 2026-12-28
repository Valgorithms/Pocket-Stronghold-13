// Screw pump, after Dwarf Fortress's: a long screw in a pipe that somebody turns by hand, or that wind or water turns
// when it is joined to a gear train (power/gear_train.dm). It draws from the
// tile behind it, or through a hole there from the storey below, and gives out in front of it, on its own
// storey. What it gives out goes under pressure as high as the floor it stands on, magma too. It stands
// for a wall to whatever flows.
//
// It keeps a standing order: dwarves nobody plays turn it while it is told to be kept going
// and there is something to draw and room for it (FORTRESS_LABOR_HAUL).
//
// Art: tools/sprites/create_screw_pump.py.

/// Between two turns of the crank, and how deep a tile each of them empties.
#define PUMP_STROKE (1.5 SECONDS)
#define PUMP_AMOUNT 5
/// Between two strokes of a pump that power turns, and between two looks while it has nothing to lift.
#define PUMP_POWER_STROKE (1 SECONDS)
#define PUMP_POWER_REST (3 SECONDS)
/// How long a dwarf nobody plays stays at it before looking up.
#define PUMP_SHIFT 12
/// How far such a dwarf goes to a pump.
#define PUMP_REACH 30

GLOBAL_LIST_EMPTY(screw_pumps)

/obj/structure/screw_pump
	name = "screw pump"
	desc = "A long screw in a pipe, with a crank. It lifts water or magma from behind it and gives it out in front."
	icon = 'dwarfs/icons/structures/screw_pump.dmi'
	icon_state = "pump"
	anchored = TRUE
	density = TRUE
	max_integrity = 300
	resistance_flags = FIRE_PROOF | LAVA_PROOF
	materials = /datum/material/iron
	carries_power = TRUE
	shaft_through_floor = TRUE
	/// PUMP_ORDER_IDLE or PUMP_ORDER_WORK.
	var/orders = PUMP_ORDER_IDLE
	/// Who turns it.
	var/tmp/mob/living/turner
	/// world.time when it last lifted something.
	var/tmp/lifted_at = -INFINITY
	var/tmp/strokes_done = 0

/obj/structure/screw_pump/Initialize(mapload)
	. = ..()
	GLOB.screw_pumps += src
	liquid_ground_changed(loc, storey)
	join_power()

/obj/structure/screw_pump/Destroy()
	GLOB.screw_pumps -= src
	turner = null
	leave_power()
	return ..()

/obj/structure/screw_pump/world_save_loaded()
	. = ..()
	update_appearance()
	power_refit()

/obj/structure/screw_pump/power_taken()
	return POWER_MACHINE

/obj/structure/screw_pump/power_work()
	if(turner || !has_room() || !stroke())
		return PUMP_POWER_REST
	if(!(strokes_done++ % 4))
		playsound(src, 'sound/effects/slosh.ogg', 15, TRUE)
	return PUMP_POWER_STROKE

/// TRUE while somebody or something has it lift.
/obj/structure/screw_pump/proc/is_lifting()
	return world.time < lifted_at + 5 SECONDS

/obj/structure/screw_pump/holds_back_liquid()
	return TRUE

/obj/structure/screw_pump/build_material_icon(_file, state)
	return apply_palettes(..(), islist(materials) ? materials[PART_INGOT] : materials)

/obj/structure/screw_pump/update_icon_state()
	. = ..()
	icon_state = turner || turning ? "pump_working" : "pump"

/obj/structure/screw_pump/update_overlays()
	. = ..()
	. += shaft_overlays(slim = TRUE)

/obj/structure/screw_pump/examine(mob/user)
	. = ..()
	. += span_notice("It lifts from the [dir2text(turn(dir, 180))] to the [dir2text(dir)].")
	. += span_notice("Orders: [pump_order_words(orders)].")
	if(shaft_ends)
		. += power_examine()
	var/why = idle_reason()
	if(why)
		. += span_notice(why)

/proc/pump_order_words(orders)
	return orders == PUMP_ORDER_WORK ? "keep it going" : "leave it alone"

/// Where it draws from, as list(turf, storey, kind), or null when there is nothing there.
/obj/structure/screw_pump/proc/intake()
	var/turf/behind = isturf(loc) ? get_step(src, turn(dir, 180)) : null
	if(!behind)
		return null
	var/list/places = list(list(behind, storey))
	var/turf/drop = liquid_drop(behind, storey)
	if(drop)
		places += list(list(drop, liquid_storey_under(storey)))
	for(var/list/place as anything in places)
		var/turf/T = place[1]
		var/at = place[2]
		if(!liquid_open(T, at))
			continue
		var/obj/effect/liquid/L = liquid_at(T, at)
		var/kind = L ? L.kind : liquid_source_at(T, at)
		if(kind && !(kind == LIQUID_WATER && liquid_freezes(T, at)))
			return list(T, at, kind)

/// Why it can't lift anything now, or null when it can.
/obj/structure/screw_pump/proc/idle_reason()
	var/turf/ahead = isturf(loc) ? get_step(src, dir) : null
	if(!ahead || !liquid_open(ahead, storey))
		return "What it lifts has nowhere to go: the way in front of it is blocked."
	if(!intake())
		return "There is nothing behind it to lift."

/// One turn of the crank. Returns TRUE when it lifted something.
/obj/structure/screw_pump/proc/stroke()
	var/list/from = intake()
	var/turf/ahead = get_step(src, dir)
	if(!from || !liquid_open(ahead, storey))
		return FALSE
	var/kind = from[3]
	var/obj/effect/liquid/L = liquid_at(from[1], from[2])
	var/amount = L ? min(L.depth, PUMP_AMOUNT) : PUMP_AMOUNT
	var/lifted = liquid_push(kind, ahead, storey, amount, liquid_level(loc, storey), with_floors = TRUE)
	if(lifted)
		L?.take(lifted)
		lifted_at = world.time
	return !!lifted

/// Has user turn the crank until they stop, nothing more comes, or strokes turns are done. Sleeps.
/obj/structure/screw_pump/proc/work(mob/living/user, strokes = INFINITY)
	if(turner)
		to_chat(user, span_warning("[turner] is at the crank already."))
		return
	if(turning)
		to_chat(user, span_notice("[src] turns by itself."))
		return
	var/why = idle_reason()
	if(why)
		to_chat(user, span_warning(why))
		return
	user.visible_message(span_notice("[user] starts turning the crank of [src]."), span_notice("You start turning the crank of [src]."))
	turner = user
	update_appearance()
	while(strokes-- > 0)
		user.limb_work_as("crank")
		if(!do_after(user, PUMP_STROKE, src) || QDELETED(src) || QDELETED(user) || !same_storey(user, src) || turning)
			break
		if(!stroke())
			to_chat(user, span_notice(idle_reason() || "There is no more room in front of [src]."))
			break
		playsound(src, 'sound/effects/slosh.ogg', 20, TRUE)
	if(!QDELETED(src))
		turner = null
		update_appearance()

/obj/structure/screw_pump/attack_hand(mob/living/user)
	. = ..()
	if(.)
		return
	var/list/choices = list()
	if(!turning)
		choices += list(pick_line("work", "Turn the crank", "Until you walk away.", icon = "sync"))
	choices += list(pick_line("left", "Turn it left", icon = "undo"))
	choices += list(pick_line("right", "Turn it right", icon = "redo"))
	var/other = orders == PUMP_ORDER_WORK ? PUMP_ORDER_IDLE : PUMP_ORDER_WORK
	choices += list(pick_line("order", "Order: [pump_order_words(other)]", "For dwarves nobody plays. Now they [pump_order_words(orders)].", icon = "flag"))
	var/choice = pick_one(user, capitalize(name), "It lifts from the [dir2text(turn(dir, 180))] to the [dir2text(dir)]. What do you do?", choices)
	if(isnull(choice) || QDELETED(src) || QDELETED(user) || !user.Adjacent(src) || !same_storey(user, src) || user.incapacitated())
		return TRUE
	switch(choice)
		if("work")
			work(user)
		if("left", "right")
			if(turner)
				to_chat(user, span_warning("[turner] is at the crank."))
				return TRUE
			setDir(turn(dir, choice == "left" ? 90 : -90))
			playsound(src, 'sound/effects/stonelock.ogg', 40, TRUE)
			to_chat(user, span_notice("You turn [src]. It gives out to the [dir2text(dir)] now."))
		if("order")
			orders = orders == PUMP_ORDER_WORK ? PUMP_ORDER_IDLE : PUMP_ORDER_WORK
			to_chat(user, span_notice("Dwarves will [pump_order_words(orders)] from now on."))
	return TRUE

/obj/structure/blueprint/screw_pump
	name = "screw pump"
	desc = "Lifts water or magma from behind it to the front, out of a channel or up from the storey below. It gives out the way the blueprint faces. Turn it by hand, or join it to a windmill or a water wheel."
	target_structure = /obj/structure/screw_pump
	reqs = list(/obj/item/ingot=3, /obj/item/stack/sheet/stone=2)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 100

// ---- dwarves nobody plays ----------------------------------------------------------------

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"

/// Sends H to a pump that is to be kept going. Returns TRUE when it is on its way.
/proc/dwarf_ai_pump(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!length(GLOB.screw_pumps))
		return FALSE
	var/best = PUMP_REACH + 1
	var/obj/structure/screw_pump/chosen
	for(var/obj/structure/screw_pump/pump as anything in GLOB.screw_pumps)
		if(pump.orders != PUMP_ORDER_WORK || pump.turner || pump.turning || pump.z != H.z || !same_storey(H, pump) || controller.has_failed(pump))
			continue
		var/distance = get_dist(H, pump)
		if(distance >= best || pump.idle_reason() || !pump.has_room() || !GLOB.fortress.burrow_allows_tile(H, get_turf(pump), storey_of(pump)))
			continue
		best = distance
		chosen = pump
	if(!chosen)
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/pump, chosen)
	return TRUE

/// FALSE when the tile in front of it is full, so that nobody is sent to press on a full basin.
/obj/structure/screw_pump/proc/has_room()
	var/turf/ahead = get_step(src, dir)
	var/obj/effect/liquid/L = liquid_at(ahead, storey)
	return !L || L.depth < LIQUID_FULL || liquid_drop(ahead, storey)

/datum/ai_behavior/dwarf_need/pump/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/screw_pump/pump)
	return !QDELETED(pump) && same_storey(H, pump) && !pump.turner && !pump.turning && pump.orders == PUMP_ORDER_WORK

/datum/ai_behavior/dwarf_need/pump/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/screw_pump/pump)
	H.face_atom(pump)
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + PUMP_STROKE * (PUMP_SHIFT + 2)
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_turn_pump), H, controller, pump)
	return TRUE

/// Turns pump for a while, then lets the planner go on.
/proc/dwarf_ai_turn_pump(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/screw_pump/pump)
	pump.work(H, PUMP_SHIFT)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

#undef BB_DWARF_BUSY_UNTIL
#undef PUMP_STROKE
#undef PUMP_AMOUNT
#undef PUMP_POWER_STROKE
#undef PUMP_POWER_REST
#undef PUMP_SHIFT
#undef PUMP_REACH

// Water wheel: gives power while it stands in water that isn't frozen. A lake, a river or a cave pool will do, and so
// will a channel at least LIQUID_DEEP deep as long as its water runs: a lake feeds it, or a pump lifts out of it or into it.
//
// Its shaft goes through it from side to side.

GLOBAL_LIST_EMPTY(water_wheels)

/// How many tiles of water a wheel follows to find out whether it runs.
#define WHEEL_FOLLOWS 400

/obj/structure/millwork/water_wheel
	name = "water wheel"
	desc = "A tall wheel of planks with boards round its rim. It gives power while it stands in running water or in a lake."
	icon = 'dwarfs/icons/structures/water_wheel.dmi'
	icon_state = "wheel"
	layer = ABOVE_MOB_LAYER
	pixel_x = -16
	base_pixel_x = -16
	max_integrity = 300

/obj/structure/millwork/water_wheel/Initialize(mapload)
	. = ..()
	GLOB.water_wheels += src

/obj/structure/millwork/water_wheel/Destroy()
	GLOB.water_wheels -= src
	return ..()

/obj/structure/millwork/water_wheel/power_joins(way)
	return way == dir || way == REVERSE_DIR(dir)

/// Why it gives nothing, or null when it does. running holds the water that other wheels found to run.
/obj/structure/millwork/water_wheel/proc/idle_reason(list/running = list())
	if(!isturf(loc))
		return "There is no water under it."
	var/obj/effect/liquid/L = liquid_at(loc, storey)
	var/kind = L ? L.kind : liquid_source_at(loc, storey)
	if(kind != LIQUID_WATER)
		return "There is no water under it."
	if(liquid_freezes(loc, storey))
		return "The water under it is frozen."
	if(!L)
		return null
	if(L.depth < LIQUID_DEEP)
		return "The water under it is too shallow."
	if(!L.runs(running))
		return "The water under it stands still."

/obj/structure/millwork/water_wheel/power_found()
	return idle_reason() ? 0 : POWER_WATER_WHEEL

/obj/structure/millwork/water_wheel/examine(mob/user)
	. = ..()
	. += span_notice(which_way())
	. += span_notice(idle_reason() || "It gives [POWER_WATER_WHEEL] power.")

/obj/structure/millwork/water_wheel/attackby(obj/item/I, mob/living/user, params)
	if(I.tool_behaviour != TOOL_BUILDER_HAMMER || user.a_intent == INTENT_HARM)
		return ..()
	turn_round(user, I)
	return TRUE

/// Has every wheel look at its water.
/datum/controller/subsystem/millworks/proc/look_at_water()
	water_stirred = FALSE
	var/list/running = list()
	for(var/obj/structure/millwork/water_wheel/wheel as anything in GLOB.water_wheels)
		var/found = wheel.idle_reason(running) ? 0 : POWER_WATER_WHEEL
		if(found == wheel.gives)
			continue
		wheel.gives = found
		if(wheel.train)
			unsure[wheel.train] = TRUE

/// TRUE when this water hangs together with a place where water comes in or is taken out. Adds to running what does.
/obj/effect/liquid/proc/runs(list/running)
	if(running[src])
		return TRUE
	var/list/found = list()
	found[src] = TRUE
	for(var/i = 1, i <= length(found) && i <= WHEEL_FOLLOWS, i++)
		var/obj/effect/liquid/here = found[i]
		if(running[here] || here.is_moved())
			for(var/obj/effect/liquid/L as anything in found)
				running[L] = TRUE
			return TRUE
		for(var/obj/effect/liquid/next as anything in here.neighbours())
			if(next.kind == kind)
				found[next] = TRUE
	return FALSE

/// TRUE where a lake runs into this tile, or a pump at work lifts from it or into it.
/obj/effect/liquid/proc/is_moved()
	if(liquid_feed_kind(loc, storey) == kind)
		return TRUE
	var/turf/over = liquid_over(loc, storey)
	if(over && liquid_feed_kind(over, liquid_storey_over(storey)) == kind)
		return TRUE
	for(var/obj/structure/screw_pump/pump as anything in GLOB.screw_pumps)
		if(!pump.is_lifting())
			continue
		if(get_step(pump, pump.dir) == loc && pump.storey == storey)
			return TRUE
		var/list/from = pump.intake()
		if(from && from[1] == loc && from[2] == storey)
			return TRUE
	return FALSE

/obj/structure/blueprint/water_wheel
	name = "water wheel"
	desc = "Gives power in a lake, a river or a fed channel. Its shaft runs the way you face when you mark it out, and back."
	target_structure = /obj/structure/millwork/water_wheel
	reqs = list(/obj/item/stack/sheet/planks=8, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 150

/obj/structure/blueprint/water_wheel/in_the_way()
	return ..() || power_in_the_way()

/obj/structure/blueprint/water_wheel/structure_overlay()
	var/mutable_appearance/M = ..()
	M.pixel_x = -16
	return M

#undef WHEEL_FOLLOWS

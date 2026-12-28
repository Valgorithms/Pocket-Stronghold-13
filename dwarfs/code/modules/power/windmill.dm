// Windmill: gives power by the wind (wind.dm). It stands under the open sky, and what stands on the eight tiles round it takes the
// wind from it: walls, grown trees and other windmills. Two storeys up the wind blows a step fresher.
//
// Its shaft comes out on every side of its foot, and goes down through the floor.

GLOBAL_LIST_EMPTY(windmills)

/// From this storey on the wind is a step fresher.
#define WINDMILL_HIGH 2

/obj/structure/millwork/windmill
	name = "windmill"
	desc = "A timber tower with four sails of cloth. It gives power while the wind blows. It needs the open sky over it, and no wall, tree or other windmill beside it."
	icon = 'dwarfs/icons/structures/windmill.dmi'
	icon_state = "windmill"
	layer = ABOVE_MOB_LAYER
	pixel_x = -32
	base_pixel_x = -32
	max_integrity = 400
	shaft_through_floor = TRUE
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron, PART_CLOTH=/datum/material/cloth/cotton, PART_STONE=/datum/material/stone)

/obj/structure/millwork/windmill/Initialize(mapload)
	. = ..()
	GLOB.windmills += src

/obj/structure/millwork/windmill/Destroy()
	GLOB.windmills -= src
	return ..()

/obj/structure/millwork/windmill/power_joins(way)
	return way != UP

/obj/structure/millwork/windmill/update_overlays()
	. = ..()
	. += shaft_overlays(across = 32)

/// What keeps the wind off it, or null.
/obj/structure/millwork/windmill/proc/sheltered()
	if(!isturf(loc) || !falls_on(src))
		return "It has to stand under the open sky to catch the wind."
	for(var/turf/T in orange(1, loc))
		if(storey ? storey_wall_at(T, storey) : T.density)
			return "A wall beside it keeps the wind off."
		for(var/obj/structure/S in T) // any storey: checked here
			if(S.storey != storey || QDELETED(S))
				continue
			if(istype(S, /obj/structure/millwork/windmill))
				return "Another windmill beside it takes the wind from it."
			var/obj/structure/plant/tree/tree = S
			if(istype(tree) && tree.growthstage > 3)
				return "A tree beside it keeps the wind off."

/// The wind that reaches it.
/obj/structure/millwork/windmill/proc/wind_here()
	var/wind = GLOB.fortress ? GLOB.fortress.wind : WIND_LIGHT
	return min(wind + (storey >= WINDMILL_HIGH), WIND_FRESH)

/obj/structure/millwork/windmill/power_found()
	return sheltered() ? 0 : wind_here() * POWER_WINDMILL

/obj/structure/millwork/windmill/examine(mob/user)
	. = ..()
	var/why = sheltered()
	if(why)
		. += span_notice(why)
	else
		var/static/list/words = list("There is no wind.", "The wind is light: it gives [POWER_WINDMILL] power.", "The wind is fresh: it gives [2 * POWER_WINDMILL] power.")
		. += span_notice(words[wind_here() + 1])

/obj/structure/millwork/windmill/attackby(obj/item/I, mob/living/user, params)
	if(I.tool_behaviour != TOOL_BUILDER_HAMMER || user.a_intent == INTENT_HARM)
		return ..()
	turn_round(user, I)
	return TRUE

/obj/structure/millwork/windmill/which_way()
	return "Its sails face [dir2text(dir)]."

/obj/structure/blueprint/windmill
	name = "windmill"
	desc = "Gives power while the wind blows. It needs the open sky over it and no wall, tree or other windmill beside it."
	target_structure = /obj/structure/millwork/windmill
	reqs = list(/obj/item/stack/sheet/planks=10, /obj/item/stack/sheet/cloth=4, /obj/item/stack/sheet/stone=4, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 200

/obj/structure/blueprint/windmill/in_the_way()
	return ..() || power_in_the_way()

/obj/structure/blueprint/windmill/structure_overlay()
	var/mutable_appearance/M = ..()
	M.pixel_x = -32
	return M

#undef WINDMILL_HIGH

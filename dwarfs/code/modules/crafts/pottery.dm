// Pottery: clay is dug out of the ground, shaped and fired in a kiln, and glazed with ash.
//
// Unglazed jugs, cups and bowls leak, so they hold nothing until they have been in the kiln again with ash.
// Plates need no glaze.

/// Fuel one firing burns: half a log.
#define KILN_FIRING_FUEL 25
#define KILN_FUEL_MAX 200
/// How far from water every spot has clay in it.
#define CLAY_WATER_RANGE 3

/datum/material/clay
	name = "fired clay"
	value = 2
	palettes = list("clay")
	color = "#b5583c"

/datum/skill/pottery
	name = "Pottery"
	title = "Potter"
	desc = "Shape clay and fire it. A better potter works faster and makes finer ware."
	modifiers = list(
		SKILL_SPEED_MODIFIER = list(1.5, 1.4, 1.3, 1.2, 1.1, 1, 0.9, 0.8, 0.7, 0.6, 0.5)
		)

/obj/item/stack/sheet/clay
	name = "clay"
	desc = "Heavy wet earth. A kiln fires it into pots, plates and figurines."
	singular_name = "lump of clay"
	icon = 'dwarfs/icons/items/crafts.dmi'
	icon_state = "clay"
	novariants = FALSE
	max_amount = 20
	w_class = WEIGHT_CLASS_NORMAL
	merge_type = /obj/item/stack/sheet/clay
	part_name = "clay"
	materials = /datum/material/clay

/// Leaves the clay in T, dug for the first time by user, beside the dirt.
/proc/find_clay(turf/T, mob/user)
	if(!has_clay(T) && !prob(25))
		return null
	. = heap_up(new /obj/item/stack/sheet/clay(T, rand(1, 3)))
	to_chat(user, span_notice("There is clay in it."))

/// TRUE where there is sure to be clay: near water.
/proc/has_clay(turf/T)
	for(var/turf/open/water/W in range(CLAY_WATER_RANGE, T))
		return TRUE
	return FALSE

// ---- the kiln ----------------------------------------------------------------------------

/obj/structure/crafter/kiln
	name = "kiln"
	desc = "A stone oven for clay."
	icon = 'dwarfs/icons/structures/crafts.dmi'
	icon_state = "kiln"
	density = TRUE
	used_recipe_type = /datum/crafter_recipe/kiln_recipe
	craft_sound = 'dwarfs/sounds/structures/crafters/mason.ogg'
	light_color = "#ff9a50"
	/// Wood and coal waiting in it, in the units of get_fuel().
	var/fuel = 0
	var/firing = FALSE

/obj/structure/crafter/kiln/update_icon_state()
	. = ..()
	icon_state = firing ? "kiln_firing" : "kiln"

/obj/structure/crafter/kiln/examine(mob/user)
	. = ..()
	var/firings = round(fuel / KILN_FIRING_FUEL)
	. += "<br>[firings ? "It has fuel for [firings] firing[firings == 1 ? "" : "s"]." : span_notice("It needs wood or coal.")]"

/obj/structure/crafter/kiln/world_save_loaded()
	. = ..()
	busy = FALSE
	firing = FALSE

/obj/structure/crafter/kiln/attackby(obj/item/I, mob/user, params)
	if(user.a_intent != INTENT_HARM && dwarf_bench_is_fuel(I) && !(selected_recipe && is_item_required(I)))
		add_fuel(I, user)
		return TRUE
	return ..()

/// TRUE when it has too little fuel for another firing.
/obj/structure/crafter/kiln/proc/needs_fuel()
	return fuel < KILN_FIRING_FUEL

/// Puts fuel I into the kiln, one piece of a stack.
/obj/structure/crafter/kiln/proc/add_fuel(obj/item/I, mob/user)
	if(fuel >= KILN_FUEL_MAX)
		to_chat(user, span_warning("[src] has all the fuel it can take."))
		return FALSE
	if(istype(I, /obj/item/stack))
		var/obj/item/stack/S = I
		var/each = S.get_fuel() / S.amount
		var/pieces = clamp(CEILING((KILN_FIRING_FUEL) / each, 1), 1, S.amount)
		var/obj/item/stack/burned = new S.type(src, pieces, FALSE)
		if(!S.use(pieces))
			qdel(burned)
			return FALSE
		fuel += each * pieces
		leave_ash(burned)
		qdel(burned)
	else
		if(I.loc == user && !user.temporarilyRemoveItemFromInventory(I))
			return FALSE
		fuel += I.get_fuel()
		leave_ash(I)
		qdel(I)
	to_chat(user, span_notice("You put fuel into [src]."))
	return TRUE

/obj/structure/crafter/kiln/assemble(mob/user)
	if(busy || !ready || !selected_recipe)
		return
	if(needs_fuel())
		to_chat(user, span_warning("[src] needs wood or coal first."))
		return
	firing = TRUE
	set_light(2, 0.7)
	update_appearance()
	..()
	if(QDELETED(src))
		return
	firing = FALSE
	set_light(0)
	// The recipe is gone once it has been made.
	if(!selected_recipe)
		fuel -= KILN_FIRING_FUEL
	update_appearance()

/obj/structure/blueprint/kiln
	name = "kiln"
	target_structure = /obj/structure/crafter/kiln
	reqs = list(PART_STONE = 12)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 120

// ---- ware --------------------------------------------------------------------------------

/// Fired clay that still leaks.
/obj/item/unglazed
	name = "unglazed pot"
	icon = 'dwarfs/icons/items/crafts.dmi'
	w_class = WEIGHT_CLASS_SMALL
	part_name = "clay"
	materials = /datum/material/clay

/obj/item/unglazed/jug
	name = "unglazed jug"
	desc = "An earthenware jug. It leaks until it is glazed with ash in a kiln."
	icon_state = "jug"

/obj/item/unglazed/cup
	name = "unglazed cup"
	desc = "An earthenware cup. It leaks until it is glazed with ash in a kiln."
	icon_state = "cup"

/obj/item/unglazed/bowl
	name = "unglazed bowl"
	desc = "An earthenware bowl. It leaks until it is glazed with ash in a kiln."
	icon_state = "bowl"

/obj/item/reagent_containers/glass/jug
	name = "glazed jug"
	desc = "An earthenware jug with an ash glaze."
	icon = 'dwarfs/icons/items/crafts.dmi'
	icon_state = "jug_glazed"
	volume = 60
	w_class = WEIGHT_CLASS_NORMAL
	materials = /datum/material/clay
	craft_value = 4

/obj/item/reagent_containers/glass/cup/clay
	name = "glazed cup"
	desc = "An earthenware cup with an ash glaze."
	icon = 'dwarfs/icons/items/crafts.dmi'
	icon_state = "cup_glazed"
	fill_icon_thresholds = null
	materials = /datum/material/clay
	craft_value = 3

/obj/item/reagent_containers/glass/plate/bowl/clay
	name = "glazed bowl"
	desc = "An earthenware bowl with an ash glaze."
	icon = 'dwarfs/icons/items/crafts.dmi'
	icon_state = "bowl_glazed"
	fill_icon_thresholds = null
	materials = /datum/material/clay
	craft_value = 3

// It is drawn in its own colours.
/obj/item/reagent_containers/glass/plate/bowl/clay/build_material_icon(_file, state)
	return icon(_file, state)

/datum/crafter_recipe/kiln_recipe
	affecting_skill = /datum/skill/pottery
	crafting_time = 12 SECONDS

/datum/crafter_recipe/kiln_recipe/jug
	name = "unglazed jug"
	reqs = list(/obj/item/stack/sheet/clay = 2)
	result = /obj/item/unglazed/jug

/datum/crafter_recipe/kiln_recipe/cup
	name = "unglazed cups"
	reqs = list(/obj/item/stack/sheet/clay = 1)
	result = /obj/item/unglazed/cup
	result_amount = 2

/datum/crafter_recipe/kiln_recipe/bowl
	name = "unglazed bowl"
	reqs = list(/obj/item/stack/sheet/clay = 1)
	result = /obj/item/unglazed/bowl

/datum/crafter_recipe/kiln_recipe/plate
	name = "earthenware plates"
	reqs = list(/obj/item/stack/sheet/clay = 1)
	result = /obj/item/reagent_containers/glass/plate/flat
	result_amount = 2

/datum/crafter_recipe/kiln_recipe/figurine
	name = "clay figurine"
	reqs = list(/obj/item/stack/sheet/clay = 1)
	result = /obj/item/trinket/figurine/clay

/datum/crafter_recipe/kiln_recipe/glazed_jug
	name = "glazed jug"
	reqs = list(/obj/item/unglazed/jug = 1, /obj/item/stack/sheet/ash = 1)
	result = /obj/item/reagent_containers/glass/jug

/datum/crafter_recipe/kiln_recipe/glazed_cup
	name = "glazed cup"
	reqs = list(/obj/item/unglazed/cup = 1, /obj/item/stack/sheet/ash = 1)
	result = /obj/item/reagent_containers/glass/cup/clay

/datum/crafter_recipe/kiln_recipe/glazed_bowl
	name = "glazed bowl"
	reqs = list(/obj/item/unglazed/bowl = 1, /obj/item/stack/sheet/ash = 1)
	result = /obj/item/reagent_containers/glass/plate/bowl/clay

#undef KILN_FIRING_FUEL
#undef KILN_FUEL_MAX
#undef CLAY_WATER_RANGE

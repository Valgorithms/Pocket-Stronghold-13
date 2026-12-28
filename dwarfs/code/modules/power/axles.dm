// What carries power. A lying axle runs straight on over its tile, and people step over it. An upright one goes through the
// floor under it and the floor over it. A gear assembly hands on to every side, up and down, for corners and
// branches, until it is let out of line: by hand, or by a cord from a lever or a pressure plate.

/obj/structure/millwork/axle
	name = "axle"
	desc = "A shaft on low trestles, turned by whatever is joined to its ends. You can step over it."
	icon_state = "axle"
	density = FALSE
	layer = LOW_OBJ_LAYER
	max_integrity = 100
	dir = EAST

/obj/structure/millwork/axle/power_joins(way)
	return way == dir || way == REVERSE_DIR(dir)

/// In the 2.5D view what runs west and east stands at the height of the machines it goes to, and what runs north and south lies.
/obj/structure/millwork/axle/update_icon_state()
	. = ..()
	layer = dir & (EAST | WEST) ? BELOW_OBJ_LAYER : LOW_OBJ_LAYER

/obj/structure/millwork/axle/power_taken()
	return POWER_AXLE

/obj/structure/millwork/axle/attackby(obj/item/I, mob/living/user, params)
	if(I.tool_behaviour != TOOL_BUILDER_HAMMER || user.a_intent == INTENT_HARM)
		return ..()
	turn_round(user, I)
	return TRUE

/// Lies the way in which it joins something, when the way it was marked out joins nothing.
/obj/structure/millwork/axle/proc/lie_with_neighbours()
	for(var/way in list(dir, turn(dir, 90)))
		setDir(way)
		if(length(power_beside(way)) || length(power_beside(REVERSE_DIR(way))))
			return
	setDir(turn(dir, -90))

/obj/structure/millwork/upright_axle
	name = "upright axle"
	desc = "A shaft that stands on end and goes through the floor and the ceiling. It joins what stands right over it and right under it."
	icon = 'dwarfs/icons/structures/axle_upright.dmi'
	icon_state = "axle"
	layer = ABOVE_MOB_LAYER
	max_integrity = 100
	shaft_through_floor = TRUE

/obj/structure/millwork/upright_axle/power_joins(way)
	return way == UP || way == DOWN

/obj/structure/millwork/upright_axle/power_taken()
	return POWER_AXLE

/obj/structure/millwork/gears
	name = "gear assembly"
	desc = "Cogwheels in a timber frame. They hand on power to every side. A handle lets them out of line, and so does a lever or pressure plate tied to them with string."
	icon_state = "gears"
	works_by_cord = TRUE
	/// FALSE while it is let out of line and hands on nothing.
	var/engaged = TRUE
	/// Somebody is at the handle.
	var/tmp/busy = FALSE

/obj/structure/millwork/gears/power_joins(way)
	return engaged

/obj/structure/millwork/gears/power_taken()
	return engaged ? POWER_GEARS : 0

/obj/structure/millwork/gears/update_icon_state()
	. = ..()
	if(!engaged)
		icon_state = "gears_apart"

/obj/structure/millwork/gears/update_overlays()
	. = ..()
	. += shaft_overlays(tall = FALSE)

/obj/structure/millwork/gears/power_examine()
	return engaged ? ..() : list(span_notice("It is out of line and hands on nothing."))

/obj/structure/millwork/gears/proc/set_engaged(new_engaged)
	if(engaged == new_engaged)
		return FALSE
	engaged = new_engaged
	playsound(src, 'sound/effects/stonelock.ogg', 40, TRUE)
	update_appearance()
	power_refit()
	return TRUE

/// A lever thrown over lets it out of line, and thrown back puts it in again.
/obj/structure/millwork/gears/cord_pulled(state)
	return set_engaged(isnull(state) ? !engaged : !state)

/obj/structure/millwork/gears/attack_hand(mob/living/user)
	. = ..()
	if(.)
		return
	if(busy)
		return TRUE
	busy = TRUE
	user.limb_work_as("pull lever")
	var/before = engaged
	if(do_after(user, 1.5 SECONDS, src) && !QDELETED(src) && !QDELETED(user) && same_storey(user, src) && engaged == before)
		set_engaged(!engaged)
		user.visible_message(span_notice("[user] [engaged ? "puts [src] in line" : "lets [src] out of line"]."), span_notice("You [engaged ? "put [src] in line" : "let [src] out of line"]."))
	if(!QDELETED(src))
		busy = FALSE
	return TRUE

/obj/structure/blueprint/axle
	name = "axle"
	desc = "Carries power straight on over its tile. It runs the way you face when you mark it out, and back."
	target_structure = /obj/structure/millwork/axle
	reqs = list(/obj/item/stack/sheet/planks=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 20

/obj/structure/blueprint/axle/in_the_way()
	return ..() || power_in_the_way()

/obj/structure/blueprint/axle/on_built(obj/structure/millwork/axle/res)
	res.lie_with_neighbours()

/obj/structure/blueprint/upright_axle
	name = "upright axle"
	desc = "Carries power through the floor and the ceiling."
	target_structure = /obj/structure/millwork/upright_axle
	reqs = list(/obj/item/stack/sheet/planks=2)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 30

/obj/structure/blueprint/upright_axle/in_the_way()
	return ..() || power_in_the_way()

/obj/structure/blueprint/gears
	name = "gear assembly"
	desc = "Hands on power to every side. A lever can let it out of line."
	target_structure = /obj/structure/millwork/gears
	reqs = list(/obj/item/stack/sheet/planks=2, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 60

/obj/structure/blueprint/gears/in_the_way()
	return ..() || power_in_the_way()

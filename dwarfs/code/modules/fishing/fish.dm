// The fish of a fortress: what lives where, the things they become, and the dishes made of them.

/datum/fish_kind
	/// The fish as it lies on the bank. Its name is the fish's name.
	var/obj/item/food/fish/item
	/// Lives in cave water, or else in water under the sky.
	var/cave = FALSE
	/// How common it is against the others of its water.
	var/share = 1
	/// The lightest and the heaviest, in kilos.
	var/light = 0.3
	var/heavy = 1
	/// How deep it keeps, from 0 at the top to 1 on the bottom.
	var/depth = 0.5
	/// How hard it pulls, from 0 to 1.
	var/strength = 0.4
	/// How easily it is scared off, from 0 to 1.
	var/wary = 0.3

/datum/fish_kind/perch
	item = /obj/item/food/fish/perch
	share = 45
	light = 0.3
	heavy = 1.6
	depth = 0.35
	strength = 0.3
	wary = 0.15

/datum/fish_kind/trout
	item = /obj/item/food/fish/trout
	share = 38
	light = 0.6
	heavy = 5
	depth = 0.5
	strength = 0.55
	wary = 0.5

/datum/fish_kind/catfish
	item = /obj/item/food/fish/catfish
	share = 17
	light = 3
	heavy = 22
	depth = 0.92
	strength = 0.85
	wary = 0.3

/datum/fish_kind/cave_fish
	item = /obj/item/food/fish/cave_fish
	cave = TRUE
	share = 65
	light = 0.2
	heavy = 1.4
	depth = 0.45
	strength = 0.3
	wary = 0.35

/datum/fish_kind/olm
	item = /obj/item/food/fish/olm
	cave = TRUE
	share = 35
	light = 0.4
	heavy = 3.5
	depth = 0.85
	strength = 0.6
	wary = 0.55

/// Every kind of fish, by type.
/proc/fish_kinds()
	RETURN_TYPE(/list)
	var/static/list/kinds
	if(!kinds)
		kinds = list()
		for(var/path in subtypesof(/datum/fish_kind))
			kinds[path] = new path
	return kinds

/// A kind that lives in cave water or in water under the sky, common ones more often.
/proc/pick_fish_kind(cave)
	RETURN_TYPE(/datum/fish_kind)
	var/list/shares = list()
	var/list/kinds = fish_kinds()
	for(var/path in kinds)
		var/datum/fish_kind/kind = kinds[path]
		if(kind.cave == !!cave)
			shares[kind] = kind.share
	return pickweight(shares)

/// A weight for one of this kind. Most are nearer the lightest.
/datum/fish_kind/proc/new_weight()
	var/part = (rand(0, 1000) / 1000) ** 2
	return round(light + (heavy - light) * part, 0.1)

/obj/item/food/fish
	name = "fish"
	desc = "Clean it with a knife for its fillets, or bake it whole."
	icon = 'dwarfs/icons/items/fishing.dmi'
	icon_state = "perch"
	mood_event_type = /datum/mood_event/ate_raw_food/meat
	mood_gain = -5
	mood_duration = 5 MINUTES
	food_reagents = list(/datum/reagent/consumable/nutriment = 6)
	tastes = list("raw fish" = 1)
	/// What it weighs, in kilos.
	var/kilos = 1

/obj/item/food/fish/perch
	name = "perch"

/obj/item/food/fish/trout
	name = "trout"
	icon_state = "trout"

/obj/item/food/fish/catfish
	name = "catfish"
	icon_state = "catfish"
	w_class = WEIGHT_CLASS_NORMAL
	kilos = 5

/obj/item/food/fish/cave_fish
	name = "cave fish"
	icon_state = "cave_fish"

/obj/item/food/fish/olm
	name = "olm"
	icon_state = "olm"

/obj/item/food/fish/examine(mob/user)
	. = ..()
	. += span_notice("It weighs [kilos] kg, enough for [fillets()] fillet\s.")

/// How many fillets it gives.
/obj/item/food/fish/proc/fillets()
	return clamp(round(1 + kilos * 0.7), 1, 10)

/obj/item/food/fish/attackby(obj/item/I, mob/user, params)
	if(I.tool_behaviour == TOOL_KNIFE)
		clean(user, I)
		return TRUE
	return ..()

/// user cuts it into fillets. Returns how many there were.
/obj/item/food/fish/proc/clean(mob/user, obj/item/knife)
	to_chat(user, span_notice("You start cleaning [src]..."))
	user.limb_work_as("slice")
	if(!do_after(user, (2 SECONDS + kilos * 2) * user.get_skill_modifier(/datum/skill/butchering, SKILL_SPEED_MODIFIER), src) || QDELETED(src) || QDELETED(user) || QDELETED(knife) || !user.is_holding(knife) || !within_reach(user, src, 1))
		return 0
	. = fillets()
	var/turf/T = get_turf(src)
	for(var/i in 1 to .)
		var/obj/item/fillet = storey_new(/obj/item/food/slice/meat/fish, T, storey_of(src))
		GLOB.fortress?.count_workshop_orders(fillet)
	playsound(T, 'sound/weapons/slice.ogg', 40, TRUE, -1)
	user.adjust_experience(/datum/skill/butchering, 2 + .)
	to_chat(user, span_notice("You clean [src] and cut [.] fillet\s from it."))
	qdel(src)

/obj/item/food/slice/meat/fish
	name = "fish fillet"
	desc = "It can be cooked like any other slice of meat."
	icon = 'dwarfs/icons/items/fishing.dmi'
	icon_state = "fillet"
	food_reagents = list(/datum/reagent/consumable/nutriment = 3)

// ---- dishes ------------------------------------------------------------------------------

/obj/item/food/dish/fish_skewer
	name = "fish on a stick"
	desc = "A whole fish roasted over a flame."
	icon = 'dwarfs/icons/items/fishing.dmi'
	icon_state = "fish_skewer"
	plate_type = /obj/item/stick
	food_reagents = list(/datum/reagent/consumable/nutriment = 13)
	mood_event_type = /datum/mood_event/ate_meal
	materials = /datum/material/wood/pine/treated

/obj/item/food/dish/baked_fish
	name = "baked fish"
	desc = "Crisp outside and tender within."
	icon = 'dwarfs/icons/items/fishing.dmi'
	icon_state = "baked_fish"
	food_reagents = list(/datum/reagent/consumable/nutriment = 16)
	mood_event_type = /datum/mood_event/ate_meal
	mood_gain = 3

/obj/item/food/dish/fish_soup
	name = "fish soup"
	desc = "Fish and turnips in a pale broth."
	icon = 'dwarfs/icons/items/fishing.dmi'
	icon_state = "fish_soup"
	plate_type = /obj/item/reagent_containers/glass/plate/bowl
	food_reagents = list(/datum/reagent/consumable/nutriment = 28)
	mood_event_type = /datum/mood_event/ate_meal/decent

/obj/item/transfer_food/sheet/baked_fish
	name = "baked fish in baking sheet"
	icon = 'dwarfs/icons/items/fishing.dmi'
	icon_state = "sheet_fish"
	charges = 2
	food_inside = /obj/item/food/dish/baked_fish

/obj/item/transfer_food/pot/fish_soup
	name = "fish soup in pot"
	icon = 'dwarfs/icons/items/fishing.dmi'
	icon_state = "cooking_pot_fish_soup"
	charges = 3
	food_inside = /obj/item/food/dish/fish_soup
	required_container = /obj/item/reagent_containers/glass/plate/bowl

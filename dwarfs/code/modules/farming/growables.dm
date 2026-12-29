/// Type of crop or seeds = how many there are in the world that haven't rotted.
GLOBAL_LIST_INIT(growables_kept, alist())

/obj/item/growable
	name = "growable"
	desc = "Plant produce it."
	icon = 'dwarfs/icons/farming/growable.dmi'
	w_class = WEIGHT_CLASS_SMALL
	/// Whether it's edible. Will add edible component if TRUE
	var/edible = FALSE
	/// Food reagents and their amount in case it is edible
	var/list/food_reagents
	/// Food flags for edible component
	var/food_flags
	/// Food types for edible component
	var/foodtypes
	/// Volume for edible component
	var/max_volume
	/// Eat time for edible component
	var/eat_time
	/// Tastes for edible component
	var/list/tastes
	/// Bite consumption for edible component
	var/bite_consumption
	/// Mood event type when eaten
	var/mood_event_type = /datum/mood_event/ate_raw_food
	/// Mood gain when eaten
	var/mood_gain = -2
	/// Mood duration when eaten
	var/mood_duration = 2 MINUTES
	/// Amount of biomass we get from composting this
	var/biomass = 0
	/// It counts in GLOB.growables_kept.
	var/tmp/counted = FALSE

/obj/item/growable/Destroy()
	uncount()
	GLOB.crumbling_crops -= src
	return ..()

/// It is gone, or no use to anybody any more.
/obj/item/growable/proc/uncount()
	if(!counted)
		return
	counted = FALSE
	GLOB.growables_kept[type]--

/// It rotted before the save.
/obj/item/growable/world_save_loaded()
	. = ..()
	if(rotten)
		GLOB.perishable_food -= src
		uncount()
		GLOB.crumbling_crops[src] = CROP_CRUMBLES

/// A rotten crop lies there for a while and then falls to dust.
/obj/item/growable/rot()
	. = ..()
	uncount()
	GLOB.crumbling_crops[src] = CROP_CRUMBLES

/obj/item/growable/proc/MakePressable()
	return

/obj/item/growable/proc/MakeGrindable()
	return

/obj/item/growable/proc/MakeProcessable()
	return

/obj/item/growable/proc/on_consume(mob/living/eater, mob/living/feeder)
	var/datum/component/mood/M = eater.GetComponent(/datum/component/mood)
	if(!M)
		return
	if(mood_event_type)
		M.add_event(null, "food", mood_event_type, mood_gain ? mood_gain : null, mood_duration ? mood_duration : null)

/obj/item/growable/Initialize()
	. = ..()
	counted = TRUE
	GLOB.growables_kept[type]++
	if(edible)
		if(!food_reagents)
			food_reagents = list(/datum/reagent/consumable/nutriment=5)
		AddComponent(/datum/component/edible,\
				initial_reagents = food_reagents,\
				food_flags = food_flags,\
				foodtypes = foodtypes,\
				volume = max_volume,\
				eat_time = eat_time,\
				tastes = tastes,\
				bite_consumption = bite_consumption,\
				on_consume = CALLBACK(src, PROC_REF(on_consume)))
		start_spoiling()
	MakeGrindable()
	MakePressable()
	MakeProcessable()
	if(biomass)
		AddElement(/datum/element/compostable, biomass)
	pixel_x = base_pixel_x + rand(-8, 8)
	pixel_y = base_pixel_y + rand(-8, 8)


/obj/item/growable/apple
	name = "apple"
	desc = "Red?"
	icon_state = "apple"
	edible = TRUE
	foodtypes = FRUIT
	food_reagents = list(/datum/reagent/consumable/nutriment = 4)
	tastes = list("apple" = 1)
	biomass = 3

/obj/item/growable/apple/MakePressable()
	AddComponent(/datum/component/pressable, /datum/reagent/consumable/juice/apple, 10)

/obj/item/growable/cave_wheat
	name = "cave wheat"
	desc = "Grey wheat, growing in dark caves. Dwarfs favorirte beer component."
	icon_state = "cave_wheat"
	mood_gain = -3
	food_reagents = list(/datum/reagent/consumable/nutriment=2)
	food_flags = GRAIN
	biomass = 5

/obj/item/growable/cave_wheat/MakeGrindable()
	AddElement(/datum/element/grindable, /datum/reagent/grain/cave_wheat, 10)

/obj/item/growable/barley
	name = "barley"
	desc = "Grain growing on the surface, most common in the human cities."
	icon_state = "barley"
	mood_gain = -3
	food_reagents = list(/datum/reagent/consumable/nutriment=2)
	food_flags = GRAIN
	biomass = 6

/obj/item/growable/barley/MakeGrindable()
	AddElement(/datum/element/grindable, /datum/reagent/grain/barley, 10)

/obj/item/growable/turnip
	name = "turnip"
	desc = "Turnips are easy to grow and provide nutritious roots."
	icon_state = "turnip"
	edible = TRUE
	mood_gain = -1
	food_reagents = list(/datum/reagent/consumable/nutriment=4)
	tastes = list("turnip" = 1)
	biomass = 4

/obj/item/growable/carrot
	name = "carrot"
	desc = "Everybody knows what a carrot is."
	icon_state = "carrot"
	edible = TRUE
	mood_gain = -1
	food_reagents = list(/datum/reagent/consumable/nutriment=5)
	tastes = list("carrot" = 1)
	biomass = 2

/obj/item/growable/cotton
	name = "cotton"
	desc = "A produce picked from cotton plant. Used for making fabric."
	icon_state = "cotton"
	biomass = 1

/obj/item/growable/cotton/attack_self(mob/user, modifiers)
	var/obj/item/stack/sheet/string/S = new(null, 2)
	S.apply_material(/datum/material/cloth/cotton)
	qdel(src)
	user.put_in_hands(S)
	to_chat(user, span_notice("You weave [src] into a string."))

/obj/item/growable/sweet_pod
	name = "sweet pod"
	desc = "Plant bearing a sweet fruits when grown."
	icon_state = "sweet_pod"
	edible = TRUE
	mood_gain = -1
	food_reagents = list(/datum/reagent/consumable/nutriment=5)
	tastes = list("sugar" = 1)
	biomass = 3

/obj/item/growable/sweet_pod/MakePressable()
	AddComponent(/datum/component/pressable, /datum/reagent/consumable/juice/sweet_pod, 10)

/obj/item/growable/pig_tail
	name = "pig tail"
	desc = "Despite of its name, it's fully vegan. Maybe except the worms."
	icon_state = "pig_tail"
	biomass = 1

/obj/item/growable/pig_tail/attack_self(mob/user, modifiers)
	var/obj/item/stack/sheet/string/S = new()
	S.apply_material(/datum/material/cloth/pig_tail_cotton)
	qdel(src)
	user.put_in_hands(S)
	to_chat(user, span_notice("You weave [src] into a string."))

/obj/item/growable/plump_helmet
	name = "plump helmet"
	desc = "A big purple shrooms treasured by dwarves."
	icon_state = "plump_helmet"
	edible = TRUE
	mood_gain = -2
	food_reagents = list(/datum/reagent/consumable/nutriment=5)
	tastes = list("mushroom" = 1)
	biomass = 6

/obj/item/growable/plump_helmet/MakePressable()
	AddComponent(/datum/component/pressable, /datum/reagent/consumable/juice/plump, 10)

/obj/item/growable/plump_helmet/MakeProcessable()
	AddElement(/datum/element/processable, TOOL_KNIFE, /obj/item/food/slice/plump_helmet, 3, 2 SECONDS)

/obj/item/growable/potato
	name = "potato"
	desc = "A starchy vegatable belowed for its versatility."
	icon_state = "potato"
	edible = TRUE
	mood_gain = -2
	food_reagents = list(/datum/reagent/consumable/nutriment=4)
	tastes = list("potato" = 1)
	biomass = 4

/obj/item/growable/onion
	name = "onion"
	desc = "It has many layers."
	icon_state = "onion"
	edible = TRUE
	mood_gain = -3
	food_reagents = list(/datum/reagent/consumable/nutriment=3)
	tastes = list("onion" = 1)
	biomass = 5

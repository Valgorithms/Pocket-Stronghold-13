// Beekeeping, after Dwarf Fortress: a swarm is taken from a wild nest and put into a hive outdoors. A colony that has
// lived there a while can be split for another hive, and later its honeycomb can be cut out, which costs the colony.
// A press turns the honeycomb into honey, which ferments into mead, and beeswax, which makes candles.

/// Seconds outdoors, winter left out, before a colony is big enough to split, and before its honeycomb is full.
/// Dwarf Fortress takes three and six months. This is as much shorter as the crops' growing is.
#define COLONY_SPLIT_AGE 600
#define COLONY_HONEY_AGE 1200
#define HONEYCOMBS 3
/// This good at farming nobody is stung.
#define BEEKEEPER_LEVEL SKILL_LEVEL_COMPETENT

/obj/structure/wild_bees
	name = "wild bees' nest"
	desc = "A round nest hanging in the grass. Use it with an empty hand to take the swarm for a hive."
	icon = 'dwarfs/icons/structures/crafts.dmi'
	icon_state = "nest"
	anchored = TRUE
	density = FALSE
	max_integrity = 20
	var/busy = FALSE

/// Beside some of the flowers of a new map hang bees. Which ones follows from where they are, so that a map comes out
/// the same each time it is made from its seed.
/proc/bees_at_flower(turf/T)
	if((T.x * 7 + T.y * 13) % 8)
		return null
	return new /obj/structure/wild_bees(T)

/obj/structure/wild_bees/world_save_loaded()
	. = ..()
	busy = FALSE

/obj/structure/wild_bees/attack_hand(mob/user)
	if(!busy)
		take_swarm(user)

/// user takes the swarm out of the nest, which is left empty and falls apart. Returns the swarm, or null.
/obj/structure/wild_bees/proc/take_swarm(mob/user)
	busy = TRUE
	to_chat(user, span_notice("You coax the bees out of [src]..."))
	user.limb_work_as("gather")
	. = do_after(user, 6 SECONDS * user.get_skill_modifier(/datum/skill/farming, SKILL_SPEED_MODIFIER), src)
	if(QDELETED(src))
		return null
	busy = FALSE
	if(!. || QDELETED(user))
		return null
	bees_sting(user)
	var/obj/item/bee_swarm/swarm = new(get_turf(src))
	hand_over(swarm, user)
	user.adjust_experience(/datum/skill/farming, 10)
	to_chat(user, span_notice("The swarm settles on a branch in your hand. Put it into a hive."))
	qdel(src)
	return swarm

/// The bees sting whoever is not used to them.
/proc/bees_sting(mob/living/user)
	if(!istype(user) || user.get_skill_level(/datum/skill/farming) >= BEEKEEPER_LEVEL)
		return FALSE
	user.apply_damage(rand(2, 4), BRUTE, pick(BODY_ZONE_L_ARM, BODY_ZONE_R_ARM))
	to_chat(user, span_warning("The bees sting you!"))
	return TRUE

/obj/item/bee_swarm
	name = "swarm of bees"
	desc = "Bees crowded round their queen on a branch. They want a hive."
	icon = 'dwarfs/icons/items/crafts.dmi'
	icon_state = "swarm"
	w_class = WEIGHT_CLASS_NORMAL

/obj/structure/hive
	name = "beehive"
	desc = "A hollow log with a lid. Bees live in it outdoors."
	icon = 'dwarfs/icons/structures/crafts.dmi'
	icon_state = "hive"
	density = TRUE
	anchored = TRUE
	var/has_bees = FALSE
	/// Seconds since the colony moved in.
	var/colony_age = 0
	/// The age at which it can be split again.
	var/split_age = COLONY_SPLIT_AGE
	/// The keeper wants the honeycomb left alone, so that the colony can be split. Dwarves without a player heed it.
	var/keep_colony = FALSE
	var/busy = FALSE

/obj/structure/hive/Destroy()
	STOP_PROCESSING(SSobj, src)
	return ..()

/obj/structure/hive/world_save_loaded()
	. = ..()
	busy = FALSE
	if(has_bees)
		START_PROCESSING(SSobj, src)

/obj/structure/hive/process(delta_time)
	if(!has_bees)
		return PROCESS_KILL
	if(!is_on_surface(src) || winter_holds(src))
		return
	colony_age += delta_time

/obj/structure/hive/update_icon_state()
	. = ..()
	icon_state = has_bees ? "hive_bees" : "hive"

/obj/structure/hive/proc/can_split()
	return has_bees && colony_age >= split_age

/obj/structure/hive/proc/has_honey()
	return has_bees && colony_age >= COLONY_HONEY_AGE

/obj/structure/hive/examine(mob/user)
	. = ..()
	if(!has_bees)
		. += "<br>[span_notice("It is empty. Put a swarm of bees into it.")]"
	else if(!is_on_surface(src))
		. += "<br>The bees can't get outside, so they make no honey."
	else if(has_honey())
		. += "<br>It is full of honey."
	else if(winter_holds(src))
		. += "<br>The bees wait for spring."
	else
		. += "<br>The bees are busy. The honeycomb is [round(100 * colony_age / COLONY_HONEY_AGE)]% full."
	if(can_split())
		. += "<br>There are enough bees for a second hive."
	if(has_bees)
		. += "<br>[span_notice("Alt-click to [keep_colony ? "let others take the honeycomb again" : "tell others to leave the honeycomb alone"].")]"

/obj/structure/hive/AltClick(mob/user)
	if(!has_bees || !user.CanReach(src) || user.incapacitated())
		return
	keep_colony = !keep_colony
	to_chat(user, span_notice((keep_colony ? "The others will leave this honeycomb alone." : "The others may take this honeycomb.")))

/obj/structure/hive/attackby(obj/item/I, mob/user, params)
	if(!istype(I, /obj/item/bee_swarm))
		return ..()
	if(has_bees)
		to_chat(user, span_warning("Bees live in [src] already."))
		return TRUE
	settle(user)
	qdel(I)
	return TRUE

/// A new colony moves in.
/obj/structure/hive/proc/settle(mob/user)
	has_bees = TRUE
	colony_age = 0
	split_age = COLONY_SPLIT_AGE
	START_PROCESSING(SSobj, src)
	update_appearance()
	if(user)
		to_chat(user, span_notice((is_on_surface(src) ? "The bees move into [src]." : "The bees move into [src]. They will make no honey down here.")))

/obj/structure/hive/attack_hand(mob/user)
	if(!has_bees)
		return ..()
	if(busy)
		to_chat(user, span_warning("Somebody is already busy with [src]."))
		return
	var/list/lines = list()
	if(has_honey())
		lines += list(pick_line("honey", "Cut out the honeycomb", "[HONEYCOMBS] honeycombs. The colony is lost.", thing_picture(/obj/item/growable/honeycomb)))
	if(can_split())
		lines += list(pick_line("split", "Take a swarm", "Bees for another hive. This colony goes on.", thing_picture(/obj/item/bee_swarm)))
	if(!length(lines))
		to_chat(user, span_notice("There is nothing to take from [src] yet."))
		return
	var/answer = pick_one(user, "Beehive", "What will you take?", lines)
	if(!answer || QDELETED(src) || QDELETED(user) || user.incapacitated() || !user.Adjacent(src) || !same_storey(user, src))
		return
	if(answer == "honey")
		cut_honeycomb(user)
	else
		split(user)

/// The time user takes at the open hive. Returns TRUE when nothing came between.
/obj/structure/hive/proc/work_at(mob/user)
	if(busy)
		return FALSE
	busy = TRUE
	user.limb_work_as("gather")
	. = do_after(user, 6 SECONDS * user.get_skill_modifier(/datum/skill/farming, SKILL_SPEED_MODIFIER), src)
	if(QDELETED(src))
		return FALSE
	busy = FALSE
	if(. && QDELETED(user))
		return FALSE

/// Takes the honeycomb out, which ends the colony. Returns TRUE when it is done.
/obj/structure/hive/proc/cut_honeycomb(mob/user)
	if(!has_honey() || !work_at(user) || !has_honey())
		return FALSE
	bees_sting(user)
	for(var/i in 1 to HONEYCOMBS)
		var/obj/item/growable/honeycomb/comb = storey_new(/obj/item/growable/honeycomb, get_turf(src), storey_of(src))
		comb.pixel_x = rand(-8, 8)
		comb.pixel_y = rand(-8, 4)
	has_bees = FALSE
	colony_age = 0
	keep_colony = FALSE
	STOP_PROCESSING(SSobj, src)
	update_appearance()
	user.adjust_experience(/datum/skill/farming, 25)
	to_chat(user, span_notice("You cut the honeycomb out of [src]."))
	return TRUE

/// Takes a swarm for another hive. Returns it, or null.
/obj/structure/hive/proc/split(mob/user)
	if(!can_split() || !work_at(user) || !can_split())
		return null
	bees_sting(user)
	split_age = colony_age + COLONY_SPLIT_AGE
	var/obj/item/bee_swarm/swarm = new(get_turf(src))
	hand_over(swarm, user)
	user.adjust_experience(/datum/skill/farming, 15)
	to_chat(user, span_notice("You take a swarm out of [src]."))
	return swarm

/obj/structure/blueprint/hive
	name = "beehive"
	target_structure = /obj/structure/hive
	reqs = list(PART_PLANKS = 4)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 40

// ---- what they make ----------------------------------------------------------------------

/obj/item/growable/honeycomb
	name = "honeycomb"
	desc = "Wax cells full of honey. A press parts the two."
	icon = 'dwarfs/icons/items/crafts.dmi'
	icon_state = "honeycomb"
	edible = TRUE
	food_reagents = list(/datum/reagent/consumable/nutriment = 6)
	tastes = list("honey" = 1)
	mood_gain = 2
	mood_event_type = /datum/mood_event/ate_honeycomb

/datum/mood_event/ate_honeycomb
	description = span_nicegreen("I ate honey straight from the comb.\n")
	mood_change = 2
	timeout = 5 MINUTES

/obj/item/growable/honeycomb/MakePressable()
	AddComponent(/datum/component/pressable, /datum/reagent/consumable/juice/honey, 10, 10, /obj/item/stack/sheet/wax, 1)

/datum/reagent/consumable/juice/honey
	name = "honey"
	color = "#e0a32e"

/datum/reagent/consumable/juice/honey/New()
	. = ..()
	AddComponent(/datum/component/fermentable, ferment_into = /datum/reagent/consumable/ethanol/wine/mead)

/datum/reagent/consumable/ethanol/wine/mead
	name = "Mead"
	description = "Honey wine."
	color = "#d9ad4a"

/obj/item/stack/sheet/wax
	name = "beeswax"
	desc = "A cake of wax. It makes candles."
	singular_name = "cake of wax"
	icon = 'dwarfs/icons/items/crafts.dmi'
	icon_state = "wax"
	w_class = WEIGHT_CLASS_SMALL
	merge_type = /obj/item/stack/sheet/wax

/obj/item/stack/sheet/wax/get_fuel()
	return 2 * amount

/obj/item/stack/sheet/wax/get_main_recipes()
	. = ..()
	. += GLOB.tallow_recipes

#undef COLONY_SPLIT_AGE
#undef COLONY_HONEY_AGE
#undef HONEYCOMBS
#undef BEEKEEPER_LEVEL

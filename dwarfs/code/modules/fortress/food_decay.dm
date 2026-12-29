// Food decay (Fortress Mode), after Dwarf Fortress: raw food rots unless it is stored.
//
// Every perishable food keeps a freshness, in minutes of play. It runs down once a
// minute, as SSfortress fires:
//   - in a crate or other closed store, at a quarter of the speed;
//   - outdoors in winter (calendar.dm), not at all;
//   - anywhere else, at full speed.
// Raw meat, fish and eggs keep FOOD_FRESH_MEAT minutes, dough FOOD_FRESH_DOUGH, crops
// FOOD_FRESH_CROP, cooked food FOOD_FRESH_COOKED. Seeds, burned food and anything
// marked preserved never rot. Rotten food looks it, and a dwarf who eats it may throw
// up and feels sick at heart. Rotten crops fall to dust after another CROP_CRUMBLES minutes,
// or they would lie in heaps for ever.
//
// Freshness is not saved: food reloaded from a save starts fresh again.

#define FOOD_FRESH_MEAT 40
#define FOOD_FRESH_DOUGH 60
#define FOOD_FRESH_CROP 90
#define FOOD_FRESH_COOKED 150
#define FOOD_STORED_RATE 0.25
#define FOOD_ROTTEN_COLOR "#8a9a5a"

GLOBAL_LIST_EMPTY(perishable_food)
/// Rotten crop = minutes until it falls to dust.
GLOBAL_LIST_INIT(crumbling_crops, alist())

/obj/item
	/// Minutes of play before this food rots, or null when it never does.
	var/freshness
	var/rotten = FALSE

/// How many minutes food I keeps, or null if it never rots.
/proc/food_shelf_life(obj/item/I)
	if(istype(I, /obj/item/growable/seeds) || istype(I, /obj/item/food/badrecipe))
		return null
	if(istype(I, /obj/item/food))
		var/obj/item/food/F = I
		if(F.preserved_food)
			return null
		if(istype(F, /obj/item/food/meat) || istype(F, /obj/item/food/fish) || istype(F, /obj/item/food/slice/meat/fish) || istype(F, /obj/item/food/intestines) || istype(F, /obj/item/food/egg))
			return FOOD_FRESH_MEAT
		if(istype(F, /obj/item/food/dough) || istype(F, /obj/item/food/flat_dough))
			return FOOD_FRESH_DOUGH
		return FOOD_FRESH_COOKED
	if(istype(I, /obj/item/growable))
		var/obj/item/growable/G = I
		return G.edible ? FOOD_FRESH_CROP : null
	return null

/// Starts food I's freshness running, if it rots.
/obj/item/proc/start_spoiling()
	var/life = food_shelf_life(src)
	if(isnull(life))
		return
	freshness = life
	GLOB.perishable_food += src
	RegisterSignal(src, COMSIG_FOOD_EATEN, PROC_REF(on_eaten_spoiled))
	RegisterSignal(src, COMSIG_PARENT_QDELETING, PROC_REF(stop_spoiling))

/obj/item/proc/stop_spoiling()
	SIGNAL_HANDLER
	GLOB.perishable_food -= src

/// How fast this food rots where it is now: 1 is full speed.
/obj/item/proc/spoil_rate()
	if(winter_holds(src))
		return 0
	for(var/atom/A = loc, A && !isturf(A), A = A.loc)
		if(istype(A, /obj/structure/closet))
			return FOOD_STORED_RATE
	return 1

/// Lets minutes pass for this food. Returns TRUE if it rotted now.
/obj/item/proc/age_food(minutes)
	if(rotten || isnull(freshness))
		return FALSE
	freshness -= minutes * spoil_rate()
	if(freshness > 0)
		return FALSE
	rot()
	return TRUE

/obj/item/proc/rot()
	rotten = TRUE
	freshness = 0
	GLOB.perishable_food -= src
	name = "rotten [name]"
	desc = "[desc] It has gone bad."
	add_atom_colour(FOOD_ROTTEN_COLOR, FIXED_COLOUR_PRIORITY)

/obj/item/proc/on_eaten_spoiled(datum/source, mob/living/eater, mob/living/feeder, bitecount, bitesize)
	SIGNAL_HANDLER
	if(!rotten || !iscarbon(eater))
		return
	var/mob/living/carbon/C = eater
	to_chat(C, span_warning("That tasted foul!"))
	SEND_SIGNAL(C, COMSIG_ADD_MOOD_EVENT, "ate_rotten", /datum/mood_event/ate_rotten)
	if(prob(40))
		INVOKE_ASYNC(C, TYPE_PROC_REF(/mob/living/carbon, vomit), 10)

/datum/mood_event/ate_rotten
	description = span_warning("I ate rotten food.\n")
	mood_change = -5
	timeout = 10 MINUTES

/datum/fortress_state
	/// When food last aged.
	var/last_food_age = 0

/// Ages every perishable food by the minutes since last time.
/datum/fortress_state/proc/check_food_decay()
	if(!last_food_age)
		last_food_age = world.time
		return
	var/minutes = (world.time - last_food_age) / (1 MINUTES)
	if(minutes < 1)
		return
	last_food_age = world.time
	for(var/obj/item/I as anything in GLOB.perishable_food.Copy())
		if(QDELETED(I))
			GLOB.perishable_food -= I
			continue
		I.age_food(minutes)
		CHECK_TICK
	var/list/dust = list()
	for(var/obj/item/growable/crop as anything in GLOB.crumbling_crops)
		if(ismob(crop.loc))
			continue // not out of somebody's hands
		GLOB.crumbling_crops[crop] -= minutes * crop.spoil_rate()
		if(GLOB.crumbling_crops[crop] <= 0)
			dust += crop
	for(var/obj/item/growable/crop as anything in dust)
		qdel(crop)
		CHECK_TICK

#undef FOOD_FRESH_MEAT
#undef FOOD_FRESH_DOUGH
#undef FOOD_FRESH_CROP
#undef FOOD_FRESH_COOKED
#undef FOOD_STORED_RATE
#undef FOOD_ROTTEN_COLOR

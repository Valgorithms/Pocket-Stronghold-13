// People in water too deep to stand in: they swim, tire and drown.
//
// Deep is the middle of a lake or a wide river, where no ground is within SWIM_SHELF tiles, and loose
// water over a dwarf's head (liquid.dm). Everywhere else in a lake they wade. Swimming costs stamina,
// the less the better they are at it and the more the more they carry, and it comes back only on firm
// ground. Whoever has none left goes under, and so does whoever faints or lies down.
//
// It holds for dwarves, humans and goblins, played or not. Nobody who isn't played goes into deep water
// for no reason (liquid_shunned()), but they swim out of it (dwarf_ai_leave_liquid()).

/// A lake is shallow this near to its shore.
#define SWIM_SHELF 2
/// Stamina gone, out of 100, when somebody can't swim any more. Below what makes them collapse.
#define SWIM_SPENT 90
/// From here on they are told that they tire.
#define SWIM_TIRED 55
/// This much carried doubles what swimming costs.
#define SWIM_LOAD 8
/// The share of the effort it takes to stay in one place.
#define SWIM_FLOATING 0.5
/// How much slower somebody gets who is spent.
#define SWIM_FLOUNDER 2
/// Experience for two seconds of getting somewhere.
#define SWIM_EXPERIENCE 5
/// Nobody who isn't played dares to swim when two seconds of it cost them more.
#define SWIM_DARES 14

/// TRUE where T on storey has water nobody can stand in with their head out.
/proc/deep_water(turf/T, storey)
	if(liquid_source_at(T, storey) == LIQUID_WATER)
		return !liquid_freezes(T, storey) && !storey_floor_thing(T, storey) && !shore_near(T, storey) // planks or a drawbridge lie over it
	if(!length(GLOB.loose_liquids))
		return FALSE
	var/obj/effect/liquid/L = liquid_at(T, storey)
	// In a channel their head is over the ground beside it.
	return L && L.kind == LIQUID_WATER && L.depth >= LIQUID_OVERHEAD && !L.is_frozen() && !liquid_ground(T, storey) && !liquid_bridged(T, storey)

/// TRUE when there is something else than water within reach tiles of T.
/proc/shore_near(turf/T, storey, reach = SWIM_SHELF)
	for(var/turf/near as anything in RANGE_TURFS(reach, T))
		if(liquid_source_at(near, storey) != LIQUID_WATER)
			return TRUE
	return FALSE

/mob/living/carbon/human
	/// They swim after whom they follow: there is no way on foot (adventure_people.dm).
	var/tmp/may_swim = FALSE
	/// Where they were at the last look at them in deep water.
	var/tmp/turf/swam_from
	/// How they were told they are doing: 0 not at all, 1 swimming, 2 tired, 3 spent.
	var/tmp/swim_told = 0

/// TRUE while this person is where they have to swim.
/mob/living/carbon/human/proc/in_deep_water()
	return isturf(loc) && !buckled && !(movement_type & (FLYING | FLOATING)) && deep_water(loc, storey)

/// How high the shallows of a lake reach where this person stands: 1 to the knees by the shore, 2 to the belt, or 0.
/mob/living/carbon/human/proc/lake_wading()
	if(!isturf(loc) || (movement_type & (FLYING | FLOATING)) || liquid_source_at(loc, storey) != LIQUID_WATER || liquid_freezes(loc, storey) || storey_floor_thing(loc, storey))
		return 0
	return body_position == LYING_DOWN || shore_near(loc, storey, 1) ? 1 : 2

/// How much this person has on them that drags them down. Clothes weigh nothing.
/mob/living/carbon/human/proc/swim_load()
	. = 0
	for(var/obj/item/I in contents)
		. += swim_weight(I, !(I in held_items))
	if(pulling)
		. += SWIM_LOAD

/proc/swim_weight(obj/item/I, worn = FALSE)
	. = max(I.slowdown, 0) * 6
	if(I.item_flags & ITEM_SMELTABLE)
		. += 2
	else if(I.w_class >= WEIGHT_CLASS_BULKY)
		. += I.w_class - 2
	else if(!worn)
		. += I.w_class >= WEIGHT_CLASS_NORMAL ? 1 : 0.25
	for(var/obj/item/inside in I.contents)
		. += swim_weight(inside)

/// Stamina this person needs to swim for two seconds.
/mob/living/carbon/human/proc/swim_effort()
	return get_skill_modifier(/datum/skill/swimming, SKILL_AMOUNT_MAX_MODIFIER) * (1 + swim_load() / SWIM_LOAD)

/// How much slower than on land they are.
/mob/living/carbon/human/proc/swim_slowdown()
	return get_skill_modifier(/datum/skill/swimming, SKILL_SPEED_MODIFIER) + (swim_told > 2 ? SWIM_FLOUNDER : 0)

/// TRUE when this person would go into deep water for a good reason without being played.
/mob/living/carbon/human/proc/dares_to_swim()
	return get_skill_level(/datum/skill/swimming) > SKILL_LEVEL_NONE && swim_effort() <= SWIM_DARES && getStaminaLoss() < SWIM_TIRED / 2

/// Every two seconds in deep water. FALSE when their head goes under.
/mob/living/carbon/human/proc/stay_afloat()
	var/swims = loc != swam_from
	swam_from = loc
	// No rest in the water.
	stam_regen_start_time = max(stam_regen_start_time, world.time + 5 SECONDS)
	if(stat != CONSCIOUS || body_position == LYING_DOWN || IsParalyzed() || IsStun())
		return FALSE
	var/spent = getStaminaLoss()
	if(spent < SWIM_SPENT)
		var/effort = swim_effort() * (swims ? 1 : SWIM_FLOATING)
		adjustStaminaLoss(min(effort, SWIM_SPENT - spent))
		spent += effort
	if(swims)
		adjust_experience(/datum/skill/swimming, SWIM_EXPERIENCE)
	swim_tell(spent >= SWIM_SPENT ? 3 : (spent >= SWIM_TIRED ? 2 : 1))
	return spent < SWIM_SPENT

/// Tells them how they are doing when it got worse.
/mob/living/carbon/human/proc/swim_tell(doing)
	if(doing <= swim_told)
		return
	swim_told = doing
	switch(doing)
		if(1)
			if(get_skill_level(/datum/skill/swimming) <= SKILL_LEVEL_NONE)
				to_chat(src, span_userdanger("You can't feel the ground any more, and you never learned to swim!"))
			else if(swim_load() > SWIM_LOAD)
				to_chat(src, span_warning("You swim, and what you carry drags you down."))
			else
				to_chat(src, span_notice("You swim."))
		if(2)
			to_chat(src, span_warning("Your arms grow heavy. Get out of the water!"))
		if(3)
			to_chat(src, span_userdanger("You have no strength left to swim!"))
			update_turf_movespeed(loc)

/// Looks after somebody in the middle of a lake. Loose water does it by itself (/obj/effect/liquid/proc/soak()).
/mob/living/carbon/human/proc/swim_in_lake()
	if(!isturf(loc) || !liquid_source_at(loc, storey))
		if(swim_told && !in_deep_water())
			swim_told = 0
			swam_from = null
		return
	// Whoever's player is away comes to no harm.
	if(!in_deep_water() || HAS_TRAIT_FROM(src, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT))
		swim_told = 0
		return
	extinguish_mob()
	if(!HAS_TRAIT(src, TRAIT_NOBREATH) && !stay_afloat())
		go_under()

#undef SWIM_SHELF
#undef SWIM_SPENT
#undef SWIM_TIRED
#undef SWIM_LOAD
#undef SWIM_FLOATING
#undef SWIM_FLOUNDER
#undef SWIM_EXPERIENCE
#undef SWIM_DARES

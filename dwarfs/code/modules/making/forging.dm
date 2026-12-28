/*
 * The hammer work at an anvil: the second half of its window (anvil_window.dm, tgui .../common/forging).
 *
 * The hammer passes to and fro over the metal by itself, and the smith brings it down. Two spots at a time stand
 * proud and want a blow. One on the middle of a spot is a true blow and does twice the work of one on its side. A blow
 * just beside a spot glances off, and one anywhere else cracks the metal. Each spot worked down gives way to another.
 *
 * Skill and a good hammer make the spots wider, a better grade makes the hammer faster, and metal that cools gives
 * less and less room. A piece that is done can go back under the hammer for a better grade, but until that round is
 * done as well it can't be quenched.
 *
 * The window only tells where the hammer came down. What the blow did is worked out here.
 */

/// How many spots stand proud at a time.
#define FORGING_SPOTS 2
/// How far apart the middles of two spots are at least. Places along the metal go from 0 to 1.
#define FORGING_SPOT_GAP 0.22
/// How near the ends of the metal the middle of a spot may be.
#define FORGING_SPOT_MARGIN 0.1
/// The part of a spot's width that counts as its middle.
#define FORGING_TRUE_PART 0.4
/// How wide around the middle of a spot a blow still does no harm, against the spot's width.
#define FORGING_GLANCE_PART 1.7
/// The time between two blows.
#define FORGING_BLOW_TIME (0.3 SECONDS)
/// The hammer never crosses the metal faster than this. Beyond it the spots get narrower instead.
#define FORGING_FASTEST_PASS (0.7 SECONDS)
/// How much closer together than they were struck two blows may arrive from a player's window.
#define FORGING_LAG_ALLOWANCE (0.3 SECONDS)

/datum/forging
	var/obj/structure/anvil/anvil
	/// The ingot the spots belong to.
	var/datum/weakref/worked
	/// Where the metal stands proud: the middle of each spot along it, from 0 to 1.
	var/list/spots = list()
	/// Who struck last, where, and when.
	var/datum/weakref/last_smith
	var/last_place = 0
	var/last_time = 0
	/// How many blows have fallen, and what came of the last one: "true", "good", "glance" or "miss".
	var/blows = 0
	var/last_blow

/datum/forging/New(obj/structure/anvil/anvil)
	src.anvil = anvil

/datum/forging/Destroy(force, ...)
	anvil = null
	return ..()

/// The hammer work at this anvil, with spots on the metal that lies there now.
/obj/structure/anvil/proc/hammering()
	RETURN_TYPE(/datum/forging)
	if(!forging)
		forging = new(src)
	forging.look_at_metal()
	return forging

/// Gives metal that is new on the anvil its first spots.
/datum/forging/proc/look_at_metal()
	var/datum/weakref/now = anvil.current_ingot ? WEAKREF(anvil.current_ingot) : null
	if(now == worked)
		return
	worked = now
	spots = list()
	last_smith = null
	last_blow = null
	if(!now)
		return
	for(var/i in 1 to FORGING_SPOTS)
		spots += new_spot()

/// Finds a place for a spot away from the others and from where the hammer just fell.
/datum/forging/proc/new_spot(struck)
	for(var/attempt in 1 to 30)
		. = rand(FORGING_SPOT_MARGIN * 1000, (1 - FORGING_SPOT_MARGIN) * 1000) / 1000
		var/fits = isnull(struck) || abs(. - struck) >= FORGING_SPOT_GAP / 2
		for(var/other in spots)
			if(abs(. - other) < FORGING_SPOT_GAP)
				fits = FALSE
		if(fits)
			return

/// How long the hammer takes from one end of the metal to the other: the better the grade, the shorter.
/datum/forging/proc/pass_time()
	return max(5 SECONDS / (1 + anvil.current_ingot.grade), FORGING_FASTEST_PASS)

/// How wide a spot is for this smith with this hammer, as a part of the metal's length.
/datum/forging/proc/spot_width(mob/user, obj/item/hammer)
	var/obj/item/ingot/ingot = anvil.current_ingot
	. = clamp(20 + user.get_skill_modifier(/datum/skill/smithing, SKILL_SMITHING_MODIFIER) + (hammer ? hammer.grade * 3 : 0), 10, 60) / 300
	// A hammer at its fastest leaves less room instead of less time.
	. *= 5 SECONDS / (1 + ingot.grade) / pass_time()
	if(ingot.heattemp < 100)
		. *= 0.7
	else if(ingot.heattemp < 200)
		. *= 0.85

/// The hammer of user comes down on a place along the metal, from 0 to 1. Returns what came of it, or null when no blow fell.
/datum/forging/proc/strike(mob/living/carbon/human/user, place)
	var/obj/item/hammer = user.is_holding_tool(TOOL_SMITHING_HAMMER)
	var/obj/item/ingot/ingot = anvil.current_ingot
	if(!isnum(place) || !ingot?.recipe || ingot.is_forged() || anvil.why_not(user))
		return
	place = clamp(place, 0, 1)
	var/now = REALTIMEOFDAY
	if(last_smith && last_smith == WEAKREF(user))
		var/passed = now - last_time
		// Nor can the hammer have got further along the metal than it travels in that time.
		if(passed < FORGING_BLOW_TIME || abs(place - last_place) > (passed + FORGING_LAG_ALLOWANCE) / pass_time())
			return
	last_smith = WEAKREF(user)
	last_place = place
	last_time = now
	blows++

	var/nearest = 1
	for(var/i in 2 to length(spots))
		if(abs(spots[i] - place) < abs(spots[nearest] - place))
			nearest = i
	var/off = abs(spots[nearest] - place)
	var/half = spot_width(user, hammer) / 2
	if(off <= half)
		last_blow = off <= half * FORGING_TRUE_PART ? "true" : "good"
		spots[nearest] = INFINITY // the new one may lie near the old
		spots[nearest] = new_spot(place)
		anvil.hit(user, hammer, last_blow == "true" ? 2 : 1)
	else if(off <= half * FORGING_GLANCE_PART)
		last_blow = "glance"
		anvil.glance(user)
	else
		last_blow = "miss"
		anvil.miss(user, hammer)
	return last_blow

/// What the window shows of the hammer work.
/datum/forging/proc/window_data(mob/user)
	var/obj/item/ingot/ingot = anvil.current_ingot
	var/datum/smithing_recipe/recipe = ingot.recipe
	return list(
		"shape" = recipe.shape,
		"color" = get_material_color(ingot.materials),
		"shaped" = ingot.shaped,
		"work" = ingot.progress_current,
		"needed" = ingot.progress_need + 1,
		"soundness" = ingot.durability,
		"sound" = initial(ingot.durability),
		"quality" = get_grade_name(recipe.result_grade || min(ingot.grade, 5)),
		"masterwork" = recipe.result_grade ? 0 : masterwork_chance(ingot.grade),
		"can_better" = ingot.can_be_finer(),
		"better" = ingot.grade < 5 ? get_grade_name(ingot.grade + 1) : "a masterwork [masterwork_chance(ingot.grade + 1)] times in 100",
		"spots" = spots,
		"width" = spot_width(user, user.is_holding_tool(TOOL_SMITHING_HAMMER)),
		"true_part" = FORGING_TRUE_PART,
		"glance_part" = FORGING_GLANCE_PART,
		"pass_time" = pass_time() / (1 SECONDS),
		"blow" = last_blow && list("number" = blows, "result" = last_blow),
	)

/obj/structure/anvil
	/// The hammer work here, once somebody has begun.
	var/tmp/datum/forging/forging

/// Starts another round of blows on a finished piece, for a better grade.
/obj/structure/anvil/proc/work_finer(mob/user)
	if(!current_ingot?.is_forged() || !current_ingot.can_be_finer())
		return FALSE
	current_ingot.progress_current = 0
	current_ingot.grade++
	current_ingot.progress_need = round(current_ingot.progress_need * 1.1)
	show_blow(user, TRUE)
	playsound(src, 'dwarfs/sounds/tools/anvil/anvil_hit.ogg', 70, TRUE)
	return TRUE

/obj/item/ingot
	/// Worked into its shape once already, so that more hammering only makes it better.
	var/shaped = FALSE

/// TRUE when the piece is done and waits for the water.
/obj/item/ingot/proc/is_forged()
	return recipe && progress_current > progress_need

/// FALSE for things that always come out the same, and for work that is sure to be a masterwork already.
/obj/item/ingot/proc/can_be_finer()
	return !recipe.result_grade && grade < MASTERWORK_SURE_GRADE

/// The chance in percent that work of this grade comes out of the water as a masterwork.
/proc/masterwork_chance(grade)
	return clamp((grade - 5) * 10, 0, 100)

#undef FORGING_SPOTS
#undef FORGING_SPOT_GAP
#undef FORGING_SPOT_MARGIN
#undef FORGING_TRUE_PART
#undef FORGING_GLANCE_PART
#undef FORGING_BLOW_TIME
#undef FORGING_FASTEST_PASS
#undef FORGING_LAG_ALLOWANCE

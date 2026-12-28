// Sleep (Fortress Mode), after Dwarf Fortress's.
//
// A dwarf that has been awake for SLEEP_TIRED minutes of play is tired, then very tired
// and in the end exhausted. Being tired is only a bad thought, for every dwarf: it never
// puts a player's dwarf to sleep, and Dwarf Fortress's collapsing soldiers are left out.
//
// Sleep (Character tab) rests a dwarf, in a bed half again as fast as on the ground. A sleeper that
// is hurt wakes up. Where it slept gives the thought on waking: its own bedroom, by how
// rich it is (rooms.dm), somebody's bed, or the bare ground. Smoothed and laid floors are
// neither good nor bad, as in Dwarf Fortress.
//
// A dwarf the AI runs goes to bed when it is tired: its own bedroom, else a bedroom
// nobody owns, which becomes its own, else any bed outside the bedrooms. With no bed
// to be had it lies down where it is once it is very tired. Beds in a barracks are left to the
// squads. A soldier on orders stays up, unless the order is to train.
//
// Adventurers don't tire. A dwarf parked asleep until its player returns doesn't either.

/// Minutes awake from which a dwarf is tired, very tired and exhausted.
#define SLEEP_TIRED 30
#define SLEEP_VERY_TIRED 45
#define SLEEP_EXHAUSTED 60
/// No dwarf is ever more tired than this.
#define SLEEP_MAX 90
/// New dwarves have been up for anything up to this long, so they don't all tire at once.
#define SLEEP_SPREAD 15
/// Minutes of being awake that a second of sleep makes up for.
#define SLEEP_BED_RATE 0.5
#define SLEEP_GROUND_RATE 0.33
/// A shorter rest than this many minutes made up for brings no thought.
#define SLEEP_THOUGHT_MIN 10
/// How far the AI looks for a bed, in tiles and in storeys.
#define SLEEP_BED_RANGE 40
#define SLEEP_BED_STOREYS 2

/// Every bed but the hospital's.
GLOBAL_LIST_EMPTY(sleeping_beds)

/obj/structure/bed/Initialize(mapload)
	. = ..()
	if(!istype(src, /obj/structure/bed/hospital))
		GLOB.sleeping_beds += src

/obj/structure/bed/Destroy()
	GLOB.sleeping_beds -= src
	return ..()

/mob/living/carbon/human
	/// Minutes of play since this dwarf last slept. Null until it is first looked at.
	var/awake_minutes
	/// world.time this dwarf lay down to sleep of its own will, or 0.
	var/asleep_since = 0
	/// Weakrefs of what it held then, to take up again on waking.
	var/list/asleep_held

/// TRUE for a dwarf that tires.
/mob/living/carbon/human/proc/needs_sleep()
	return !GLOB.adventure && isdwarf(src) && stat != DEAD && !HAS_TRAIT(src, TRAIT_SLEEPIMMUNE) && !HAS_TRAIT_FROM(src, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)

/mob/living/carbon/human/proc/sleep_words()
	if(awake_minutes >= SLEEP_EXHAUSTED)
		return "exhausted"
	if(awake_minutes >= SLEEP_VERY_TIRED)
		return "very tired"
	if(awake_minutes >= SLEEP_TIRED)
		return "tired"
	return "rested"

/// Gives the thought that goes with how tired the dwarf is, or takes it away.
/mob/living/carbon/human/proc/update_tiredness()
	var/thought
	if(awake_minutes >= SLEEP_EXHAUSTED)
		thought = /datum/mood_event/tired/exhausted
	else if(awake_minutes >= SLEEP_VERY_TIRED)
		thought = /datum/mood_event/tired/very
	else if(awake_minutes >= SLEEP_TIRED)
		thought = /datum/mood_event/tired
	if(thought)
		SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, "tired", thought)
	else
		SEND_SIGNAL(src, COMSIG_CLEAR_MOOD_EVENT, "tired")

/// Every half minute (SSfortress): whoever is awake grows more tired.
/datum/fortress_state/proc/check_sleep()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H) || !H.needs_sleep())
			continue
		if(isnull(H.awake_minutes))
			H.awake_minutes = rand(0, SLEEP_SPREAD)
		if(H.stat != CONSCIOUS)
			continue
		var/before = H.sleep_words()
		H.awake_minutes = min(H.awake_minutes + 0.5, SLEEP_MAX)
		H.update_tiredness()
		if(H.client && H.sleep_words() != before)
			to_chat(H, span_warning("You are [H.sleep_words()]. Lie down in a bed and use Sleep (Character tab)."))

/// Goes to sleep of its own will for time.
/mob/living/proc/fall_asleep(time)
	SetSleeping(time)

/mob/living/carbon/human/fall_asleep(time)
	if(stat != CONSCIOUS || IsSleeping())
		return FALSE
	var/list/held = list()
	for(var/obj/item/I in held_items)
		held += WEAKREF(I)
	if(needs_sleep())
		GLOB.fortress.claim_bedroom_of(src, buckled)
	SetSleeping(time)
	if(!IsSleeping())
		return FALSE
	asleep_since = world.time
	asleep_held = held
	RegisterSignal(src, COMSIG_MOB_APPLY_DAMAGE, PROC_REF(on_hurt_asleep), override = TRUE)
	return TRUE

/mob/living/carbon/human/proc/on_hurt_asleep(datum/source, damage)
	SIGNAL_HANDLER
	if(damage > 0)
		SetSleeping(0)

/// Woke from a sleep it chose: it is less tired, has a thought about where it slept, and takes
/// up what it had put down.
/mob/living/carbon/human/proc/on_natural_wake()
	var/slept = world.time - asleep_since
	var/list/held = asleep_held
	asleep_since = 0
	asleep_held = null
	UnregisterSignal(src, COMSIG_MOB_APPLY_DAMAGE)
	if(QDELETED(src) || stat == DEAD || snatched)
		return
	if(needs_sleep())
		rest_from_sleep(slept, buckled)
	if(fang_marks_until > world.time && !fang_marks_felt)
		wake_from_bite()
	if(!client && istype(ai_controller, /datum/ai_controller/dwarf) && istype(buckled, /obj/structure/bed))
		buckled.unbuckle_mob(src)
	for(var/datum/weakref/ref as anything in held)
		var/obj/item/I = ref.resolve()
		if(I && isturf(I.loc) && !I.anchored && get_dist(src, I) <= 1 && same_storey(src, I))
			INVOKE_ASYNC(src, TYPE_PROC_REF(/mob, put_in_hands), I)

/// Counts a sleep of slept deciseconds in bed (null on the ground).
/mob/living/carbon/human/proc/rest_from_sleep(slept, obj/structure/bed/bed)
	if(!istype(bed))
		bed = null
	var/before = awake_minutes || 0
	awake_minutes = max(before - slept / (1 SECONDS) * (bed ? SLEEP_BED_RATE : SLEEP_GROUND_RATE), 0)
	update_tiredness()
	if(before - awake_minutes < SLEEP_THOUGHT_MIN)
		return
	if(!bed)
		if(sleeping_rough(get_turf(src), storey_of(src)))
			SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, "slept", /datum/mood_event/slept_rough)
		return
	SEND_SIGNAL(src, COMSIG_CLEAR_MOOD_EVENT, "slept")
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/stockpile/room = fort.location_at(get_turf(bed), storey_of(bed), FORTRESS_BEDROOM)
	if(room && room.belongs_to(src))
		var/rank = room.room_rank()
		SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, "slept", /datum/mood_event/slept_bedroom, list(1, 1, 2, 2, 3, 4, 5, 6)[rank], null, room.room_rank_name())
	else
		SEND_SIGNAL(src, COMSIG_ADD_MOOD_EVENT, "slept", /datum/mood_event/slept_bed)

/// TRUE for bare earth or rock: no smoothed, wooden or tiled floor on T at storey.
/proc/sleeping_rough(turf/T, storey)
	if(can_engrave(T, storey))
		return FALSE
	if(!storey)
		return !istype(T, /turf/open/floor/wooden)
	var/turf/open/floor/wooden/wooden = /turf/open/floor/wooden
	for(var/obj/structure/storey/P as anything in storey_pieces_on(T, storey))
		if(P.storey == storey && P.floor && P.icon == initial(wooden.icon) && P.icon_state == initial(wooden.icon_state))
			return FALSE
	return TRUE

/datum/mood_event/tired
	description = span_warning("I am tired.\n")
	mood_change = -1

/datum/mood_event/tired/very
	description = span_warning("I am very tired.\n")
	mood_change = -3

/datum/mood_event/tired/exhausted
	description = span_boldwarning("I am exhausted. I need to sleep.\n")
	mood_change = -5

/datum/mood_event/slept_rough
	description = span_warning("I slept on the bare ground.\n")
	mood_change = -3
	timeout = 15 MINUTES

/datum/mood_event/slept_bed
	description = span_nicegreen("I slept in a bed.\n")
	mood_change = 1
	timeout = 15 MINUTES

/datum/mood_event/slept_bedroom
	mood_change = 1
	timeout = 20 MINUTES

/datum/mood_event/slept_bedroom/add_effects(rank_name)
	description = span_nicegreen("I slept in my own [rank_name].\n")

// ---- the dwarf AI ------------------------------------------------------------------------

/// The bed H should sleep in, or null: its own bedroom's, one in a bedroom nobody owns when it
/// has none, or one outside the bedrooms. Never one in another dwarf's bedroom.
/proc/dwarf_ai_find_sleeping_bed(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/stockpile/own = fort.room_of(H, FORTRESS_BEDROOM)
	var/best_score = INFINITY
	for(var/obj/structure/bed/bed as anything in GLOB.sleeping_beds)
		if(QDELETED(bed) || !isturf(bed.loc) || bed.z != H.z || length(bed.buckled_mobs) || controller.has_failed(bed))
			continue
		var/dist = get_dist(H, bed)
		var/bed_storey = storey_of(bed)
		if(dist > SLEEP_BED_RANGE || abs(storey_of(H) - bed_storey) > SLEEP_BED_STOREYS)
			continue
		if(!fort.burrow_allows_tile(H, bed.loc, bed_storey))
			continue
		// Beds in a barracks are the soldiers'.
		if(fort.location_at(bed.loc, bed_storey, FORTRESS_BARRACKS) && !fort.squad_of(H))
			continue
		var/score = dist
		var/datum/stockpile/room = fort.location_at(bed.loc, bed_storey, FORTRESS_BEDROOM)
		if(room && room != own)
			if(own || room.owner_name)
				continue
			score += 100
		else if(!room)
			score += 200
		if(score < best_score)
			best_score = score
			. = bed

/// Sends a tired dwarf to bed. Returns TRUE when it is on its way or lies down.
/proc/dwarf_ai_sleep(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!H.needs_sleep() || H.awake_minutes < SLEEP_TIRED)
		return FALSE
	var/obj/structure/bed/bed = dwarf_ai_find_sleeping_bed(H, controller)
	if(bed)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/sleep_in_bed, bed)
		return TRUE
	if(H.awake_minutes < SLEEP_VERY_TIRED)
		return FALSE
	H.visible_message(span_notice("[H] lies down on the ground to sleep."))
	return H.fall_asleep(H.awake_minutes / SLEEP_GROUND_RATE SECONDS)

/datum/ai_behavior/dwarf_need/sleep_in_bed/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/bed/bed)
	return ..() && !length(bed.buckled_mobs)

/datum/ai_behavior/dwarf_need/sleep_in_bed/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/bed/bed)
	if(!same_storey(H, bed))
		return FALSE
	bed.buckle_mob(H, check_loc = FALSE)
	if(H.buckled != bed)
		return FALSE
	H.visible_message(span_notice("[H] goes to sleep in [bed]."))
	return H.fall_asleep(H.awake_minutes / SLEEP_BED_RATE SECONDS)

#undef SLEEP_TIRED
#undef SLEEP_VERY_TIRED
#undef SLEEP_EXHAUSTED
#undef SLEEP_MAX
#undef SLEEP_SPREAD
#undef SLEEP_BED_RATE
#undef SLEEP_GROUND_RATE
#undef SLEEP_THOUGHT_MIN
#undef SLEEP_BED_RANGE
#undef SLEEP_BED_STOREYS

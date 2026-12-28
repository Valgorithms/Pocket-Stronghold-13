// Sneaking (mostly for Adventure Mode, but anybody can do it), after Dwarf Fortress's sneaking and its
// Ambusher skill.
//
// Whoever sneaks goes bent low, slower and quieter. Every foe on their storey decides once a second
// whether it notices them (/datum/sneaking/proc/chance_for()):
// - it sees them within a distance that depends on the light they stand in, when nothing is in the way:
//   well in front of it, badly at its sides, not at all behind it or while it sleeps;
// - it hears them close by when they walk, further off in heavy armour, and further still when they talk or
//   fight, through walls too, but then only half as far.
// Skill makes both less likely. Next to them, whoever looks their way always notices.
//
// Until a foe has noticed somebody it can't pick them as its target (unnoticed_by(), asked where foes choose
// whom they fight). One that has loses them again SNEAK_MEMORY after it last saw them.
//
// The first blow or shot at a foe that hasn't noticed them never misses, can't be parried and hits harder.
// The victim knows then, and so do those near enough to see or hear it, unless it died at once.
//
// Companions sneak when the one they follow does (adventure_people.dm), and leave foes alone that noticed
// neither of them.

/// How far a sneaking person is seen in bright light, in dim light and in the dark.
#define SNEAK_BRIGHT 9
#define SNEAK_DIM 6
#define SNEAK_DARK 3
/// From this much light on it is bright, and from this much on dim.
#define SNEAK_BRIGHT_LIGHT 0.5
#define SNEAK_DIM_LIGHT 0.2
/// How far they look for foes that see them go into hiding, and for the one they follow.
#define SNEAK_REACH 14
/// The share of a foe's sight there is at its sides.
#define SNEAK_SIDE 0.4
/// The share when they hold still.
#define SNEAK_STILL 0.6
/// How far steps are heard, how much further in heavy armour and in mail, and how far talk and a fight are.
#define SNEAK_STEPS 2
#define SNEAK_PLATE 3
#define SNEAK_MAIL 1
#define SNEAK_TALK 6
#define SNEAK_FIGHT 7
/// Chance each second that a foe right beside a sound hears it.
#define SNEAK_HEARING 45
/// How long a foe that noticed them goes on knowing where they are without seeing them.
#define SNEAK_MEMORY (10 SECONDS)
/// How long after a sound or a step they count as making it.
#define SNEAK_LOUD (2 SECONDS)
/// A blow from hiding, as a multiple of a plain one, and what every level of skill adds.
#define SNEAK_BLOW 1.6
#define SNEAK_BLOW_SKILL 0.1
#define SNEAK_EXPERIENCE 4
#define SNEAK_BLOW_EXPERIENCE 25
/// Somebody who sneaks after another sneaks nearly as well as they do.
#define SNEAK_LED 2
/// A chance to be noticed this high makes the eye open halfway.
#define SNEAK_RISK 8

/mob/living
	/// What a blow struck from hiding is multiplied by, while it is being struck.
	var/tmp/hidden_blow = 1

/mob/living/carbon/human
	var/tmp/datum/sneaking/sneak

// ---- foes ----------------------------------------------------------------------------------

/// TRUE when this one is sneaking and foe has no idea that they are there.
/mob/living/proc/unnoticed_by(mob/living/foe)
	return FALSE

/mob/living/carbon/human/unnoticed_by(mob/living/foe)
	return sneak ? !sneak.known_to(foe) : FALSE

/// How far this one looks out for people. 0 while it sleeps.
/mob/living/proc/watch_sight()
	return INFINITY

/mob/living/simple_animal/hostile/watch_sight()
	return vision_range

/mob/living/simple_animal/hostile/undead/watch_sight()
	return waiting ? post_sight : ..()

/mob/living/simple_animal/hostile/retaliate/kobold/lair/watch_sight()
	return dozing ? 0 : ..()

/// TRUE when this one would fight H on sight.
/mob/living/proc/would_fight(mob/living/carbon/human/H)
	var/datum/ai_controller/goblin/raider = ai_controller
	return istype(raider) && (!(raider.ally_faction in H.faction) || raider.blackboard[BB_GOBLIN_ENEMIES][H])

/mob/living/simple_animal/hostile/would_fight(mob/living/carbon/human/H)
	return !tame && !faction_check_mob(H)

/mob/living/simple_animal/hostile/retaliate/would_fight(mob/living/carbon/human/H)
	return WEAKREF(H) in enemies

/mob/living/simple_animal/hostile/retaliate/kobold/lair/would_fight(mob/living/carbon/human/H)
	return !faction_check_mob(H)

// ---- somebody sneaking -----------------------------------------------------------------------

/datum/sneaking
	var/mob/living/carbon/human/owner
	/// Whom they follow, for a companion.
	var/mob/living/carbon/human/leader
	/// WEAKREF of a foe that noticed them = when it loses them.
	var/list/noticed = list()
	/// Until when they are heard this far.
	var/loud_until = 0
	var/loudness = 0
	var/turf/last_loc
	var/moved_at = 0
	/// What the eye shows: "hidden", "watched" or "noticed".
	var/shown

/datum/sneaking/New(mob/living/carbon/human/H, mob/living/carbon/human/_leader)
	owner = H
	leader = _leader
	last_loc = owner.loc
	owner.sneak = src
	RegisterSignal(owner, COMSIG_MOB_SAY, PROC_REF(on_say))
	RegisterSignal(owner, list(COMSIG_LIVING_DEATH, COMSIG_PARENT_QDELETING), PROC_REF(on_end))
	RegisterSignal(owner, COMSIG_MOVABLE_MOVED, PROC_REF(on_moved))
	RegisterSignal(owner, COMSIG_MOB_FIRED_GUN, PROC_REF(on_shot))
	if(leader)
		RegisterSignal(leader, COMSIG_PARENT_QDELETING, PROC_REF(on_leader_gone))
	owner.add_or_update_variable_movespeed_modifier(/datum/movespeed_modifier/sneaking, multiplicative_slowdown = owner.get_skill_modifier(/datum/skill/ambush, SKILL_SPEED_MODIFIER))
	// Whoever looks at them now has seen where they went.
	var/list/clear = list()
	for(var/mob/living/foe in range(SNEAK_REACH, owner))
		if(watches(foe) && foe.watch_sight() >= get_dist(foe, owner) && storey_line_clear(foe.loc, owner.loc, owner.storey, clear))
			noticed[WEAKREF(foe)] = world.time + SNEAK_MEMORY
	show_eye(length(noticed) ? "noticed" : "hidden")
	START_PROCESSING(SSprocessing, src)

/datum/sneaking/Destroy()
	STOP_PROCESSING(SSprocessing, src)
	if(owner)
		if(owner.sneak == src)
			owner.sneak = null
		if(!QDELETED(owner))
			owner.remove_movespeed_modifier(/datum/movespeed_modifier/sneaking)
			owner.clear_alert("sneaking")
	owner = null
	leader = null
	last_loc = null
	noticed = null
	return ..()

/datum/movespeed_modifier/sneaking
	variable = TRUE

/datum/sneaking/proc/on_end(datum/source)
	SIGNAL_HANDLER
	qdel(src)

/datum/sneaking/proc/on_leader_gone(datum/source)
	SIGNAL_HANDLER
	leader = null

/datum/sneaking/proc/on_moved(datum/source)
	SIGNAL_HANDLER
	if(owner.loc == last_loc)
		return
	last_loc = owner.loc
	moved_at = world.time

/datum/sneaking/proc/on_say(datum/source)
	SIGNAL_HANDLER
	make_noise(SNEAK_TALK)

/datum/sneaking/proc/on_shot(datum/source)
	SIGNAL_HANDLER
	make_noise(SNEAK_STEPS + 1)

/datum/sneaking/proc/make_noise(reach)
	if(world.time > loud_until || reach > loudness)
		loudness = reach
	loud_until = world.time + SNEAK_LOUD

/// TRUE when foe could notice them at all: awake or asleep, on their storey, and against them.
/datum/sneaking/proc/watches(mob/living/foe)
	return foe != owner && foe.stat != DEAD && isturf(foe.loc) && same_storey(foe, owner) && foe.would_fight(owner)

/datum/sneaking/proc/known_to(mob/living/foe)
	return noticed[WEAKREF(foe)] > world.time

/// How well they sneak. A companion goes where their leader goes.
/datum/sneaking/proc/skill()
	. = owner.get_skill_level(/datum/skill/ambush)
	if(leader)
		. = max(., leader.get_skill_level(/datum/skill/ambush) - SNEAK_LED)

/// How far their steps are heard, or 0 when they hold still.
/datum/sneaking/proc/footsteps()
	if(world.time > moved_at + SNEAK_LOUD)
		return 0
	. = SNEAK_STEPS
	if(owner.wear_suit && owner.wear_suit.slowdown > 0)
		. += SNEAK_PLATE
	if(istype(owner.w_uniform, /obj/item/clothing/under/chainmail))
		. += SNEAK_MAIL

/// How far they are seen where they stand.
/datum/sneaking/proc/seen_from()
	var/light = light_on_them()
	return light >= SNEAK_BRIGHT_LIGHT ? SNEAK_BRIGHT : (light >= SNEAK_DIM_LIGHT ? SNEAK_DIM : SNEAK_DARK)

/// The light where they stand, from 0 to 1. Only what is under the sky has daylight and moonlight.
/datum/sneaking/proc/light_on_them()
	var/turf/T = get_turf(owner)
	if(owner.storey)
		. = 0
		for(var/list/light as anything in storey_lights_near(T, owner.storey, 1))
			var/list/shares = storey_light_map(light[1], owner.storey, light[2])[T]
			. = max(., light[3] * shares?[5])
	else
		. = T.lighting_object ? T.get_lumcount() : T.dynamic_lumcount
	var/area/A = T.loc
	if(STOREY_IS_ROCK(owner.storey) || !A.base_lighting_alpha)
		return
	var/list/parts = rgb2num(A.base_lighting_color)
	return max(., A.base_lighting_alpha / 255 * (parts[1] + parts[2] + parts[3]) / 765)

/// The share of its sight foe has where they are: 1 in front, SNEAK_SIDE at its sides, 0 behind it.
/datum/sneaking/proc/looks_at(mob/living/foe)
	var/dx = owner.x - foe.x
	var/dy = owner.y - foe.y
	if(!dx && !dy)
		return 1
	var/ahead_x = (foe.dir & EAST ? 1 : 0) - (foe.dir & WEST ? 1 : 0)
	var/ahead_y = (foe.dir & NORTH ? 1 : 0) - (foe.dir & SOUTH ? 1 : 0)
	var/cosine = (dx * ahead_x + dy * ahead_y) / sqrt((dx * dx + dy * dy) * max(ahead_x * ahead_x + ahead_y * ahead_y, 1))
	return cosine > 0.6 ? 1 : (cosine > -0.1 ? SNEAK_SIDE : 0)

/// Chance in percent that foe notices them this second. clear: as in storey_line_clear().
/datum/sneaking/proc/chance_for(mob/living/foe, list/clear)
	var/distance = get_dist(foe, owner)
	var/skilled = skill_share(skill())
	var/open = storey_line_clear(foe.loc, owner.loc, owner.storey, clear)
	. = 0
	var/sight = min(seen_from(), foe.watch_sight())
	var/awake = foe.stat == CONSCIOUS && foe.watch_sight() > 0
	if(open && awake && distance <= sight && !foe.is_blind())
		var/ahead = looks_at(foe)
		if(ahead && distance <= 1)
			return 100
		. = 100 * (1 - distance / (sight + 1)) ** 2 * ahead * skilled
		if(world.time > moved_at + SNEAK_LOUD)
			. *= SNEAK_STILL
	var/share = awake ? 1 : 0.5
	var/reach = footsteps()
	if(!open)
		share *= 0.5
	if(distance <= reach)
		. += SNEAK_HEARING * (1 - distance / (reach + 1)) * skilled * share
	if(world.time < loud_until && distance <= loudness * share)
		. += 100 * (1 - distance / (loudness + 1))
	return min(., 100)

/// The share of the chance to be noticed that is left at a level of the skill.
/datum/sneaking/proc/skill_share(level)
	var/datum/skill/S = owner.get_skill(/datum/skill/ambush)
	return S.get_skill_modifier(SKILL_PROBS_MODIFIER, level)

/// foe has noticed them.
/datum/sneaking/proc/notice(mob/living/foe)
	var/datum/weakref/ref = WEAKREF(foe)
	var/fresh = !(noticed[ref] > world.time)
	noticed[ref] = world.time + SNEAK_MEMORY
	if(!fresh || foe.lurking) // whoever lies in wait gives nothing away
		return
	owner.balloon_alert(owner, "noticed")
	to_chat(owner, span_warning("[foe] has noticed you!"))
	if(leader && leader.sneak)
		to_chat(leader, span_warning("[foe] has noticed [owner]!"))

/datum/sneaking/process(delta_time)
	if(QDELETED(owner) || owner.stat != CONSCIOUS || !isturf(owner.loc))
		if(!QDELETED(owner) && owner.stat == CONSCIOUS)
			return
		qdel(src)
		return
	var/list/clear = list()
	var/risk = 0
	var/passed = FALSE
	for(var/mob/living/foe in range(SNEAK_BRIGHT, owner)) // any storey: checked in watches()
		if(!watches(foe))
			continue
		var/datum/weakref/ref = WEAKREF(foe)
		if(noticed[ref] > world.time)
			if(foe.stat == CONSCIOUS && storey_line_clear(foe.loc, owner.loc, owner.storey, clear))
				noticed[ref] = world.time + SNEAK_MEMORY
			continue
		var/chance = chance_for(foe, clear)
		if(!chance)
			continue
		if(prob(chance))
			notice(foe)
			continue
		if(foe.lurking)
			continue
		risk = max(risk, chance)
		passed = TRUE
	if(passed)
		owner.adjust_experience(/datum/skill/ambush, SNEAK_EXPERIENCE)
	var/known = FALSE
	for(var/datum/weakref/ref as anything in noticed)
		var/mob/living/foe = ref.resolve()
		if(noticed[ref] <= world.time || !foe || foe.stat == DEAD)
			noticed -= ref
		else if(!foe.lurking)
			known = TRUE
	if(!known && shown == "noticed")
		to_chat(owner, span_notice("They have lost sight of you."))
	show_eye(known ? "noticed" : (risk >= SNEAK_RISK ? "watched" : "hidden"))

/// The eye among the alerts.
/datum/sneaking/proc/show_eye(state)
	if(state == shown)
		return
	shown = state
	var/atom/movable/screen/alert/sneaking/eye = owner.throw_alert("sneaking", /atom/movable/screen/alert/sneaking)
	eye?.show_as(state)

/atom/movable/screen/alert/sneaking
	name = "Hidden"
	desc = "Nobody knows that you are here."
	icon = 'dwarfs/icons/ui/sneaking.dmi'
	icon_state = "hidden"

/atom/movable/screen/alert/sneaking/proc/show_as(state)
	icon_state = state
	switch(state)
		if("noticed")
			name = "Noticed"
			desc = "Somebody has noticed you. Get out of their sight for a while and they lose you."
		if("watched")
			name = "Nearly seen"
			desc = "Somebody near may notice you any moment. Stay out of the light and behind their backs."
		else
			name = initial(name)
			desc = initial(desc)

/// Everybody who sees or hears a fight here within reach notices them.
/datum/sneaking/proc/stir(reach)
	make_noise(reach)
	var/list/clear = list()
	for(var/mob/living/foe in range(reach, owner)) // any storey: checked in watches()
		if(watches(foe) && foe.stat == CONSCIOUS && foe.watch_sight() && (looks_at(foe) || get_dist(foe, owner) <= 2) && storey_line_clear(foe.loc, owner.loc, owner.storey, clear))
			notice(foe)

// ---- beginning and ending -----------------------------------------------------------------------

/// Starts sneaking, behind leader if there is one. Returns TRUE when they do.
/mob/living/carbon/human/proc/start_sneaking(mob/living/carbon/human/leader)
	if(sneak)
		return TRUE
	if(stat != CONSCIOUS || buckled || body_position == LYING_DOWN || !isturf(loc))
		return FALSE
	new /datum/sneaking(src, leader)
	return TRUE

/mob/living/carbon/human/proc/stop_sneaking()
	QDEL_NULL(sneak)

/mob/living/carbon/human/verb/toggle_sneaking()
	set name = "Sneak"
	set category = "IC"
	if(sneak)
		stop_sneaking()
		to_chat(src, span_notice("You stand up straight and stop sneaking."))
	else if(!start_sneaking())
		to_chat(src, span_warning("You have to be on your feet to sneak."))
	else if(sneak.shown == "noticed")
		to_chat(src, span_warning("You start sneaking, but somebody is looking at you."))
	else
		to_chat(src, span_notice("You start sneaking."))

/datum/keybinding/living/sneak
	hotkey_keys = list("N")
	name = "sneak"
	full_name = "Sneak"
	description = "Go slowly and quietly, so that foes may not notice you. Press it again to stop."
	keybind_signal = COMSIG_KB_LIVING_SNEAK_DOWN

/datum/keybinding/living/sneak/down(client/user)
	. = ..()
	if(.)
		return
	var/mob/living/carbon/human/H = user.mob
	if(istype(H))
		H.toggle_sneaking()
	return TRUE

// ---- the first blow -------------------------------------------------------------------------------

/// Called as this one strikes victim. TRUE when it comes from hiding: hidden_blow says how much harder
/// it is, until end_hidden_blow().
/mob/living/proc/begin_hidden_blow(mob/living/victim)
	hidden_blow = 1
	return FALSE

/mob/living/carbon/human/begin_hidden_blow(mob/living/victim)
	hidden_blow = 1
	if(!sneak || victim == src || !sneak.watches(victim) || sneak.known_to(victim))
		return FALSE
	hidden_blow = SNEAK_BLOW + (sneak.skill() - 1) * SNEAK_BLOW_SKILL
	sneak.noticed[WEAKREF(victim)] = world.time + SNEAK_MEMORY // it feels it, and fights back
	visible_message(span_danger("[src] strikes [victim] from hiding!"), span_danger("You strike [victim] from hiding!"), null, COMBAT_MESSAGE_RANGE)
	adjust_experience(/datum/skill/ambush, SNEAK_BLOW_EXPERIENCE)
	return TRUE

/// The blow has landed on victim.
/mob/living/proc/end_hidden_blow(mob/living/victim)
	if(hidden_blow == 1)
		return
	hidden_blow = 1
	var/mob/living/carbon/human/H = src
	if(istype(H) && H.sneak)
		H.sneak.stir(QDELETED(victim) || victim.stat == DEAD ? SNEAK_STEPS + 1 : SNEAK_FIGHT)

// ---- together ---------------------------------------------------------------------------------------

/// H, who follows boss, sneaks as long as they do.
/proc/sneak_along(mob/living/carbon/human/H, mob/living/carbon/human/boss)
	var/along = boss?.sneak && get_dist(H, boss) <= SNEAK_REACH
	if(H.sneak && (!along || H.sneak.leader != boss))
		H.stop_sneaking()
	if(along && !H.sneak)
		H.buckled?.unbuckle_mob(H)
		H.start_sneaking(boss)

/// TRUE when H, sneaking behind somebody, leaves foe alone because it noticed neither of them.
/proc/sneak_holds_back(mob/living/carbon/human/H, mob/living/foe)
	var/datum/sneaking/sneak = H.sneak
	if(!sneak?.leader || sneak.known_to(foe))
		return FALSE
	return sneak.leader.unnoticed_by(foe)

#undef SNEAK_BRIGHT
#undef SNEAK_DIM
#undef SNEAK_DARK
#undef SNEAK_BRIGHT_LIGHT
#undef SNEAK_DIM_LIGHT
#undef SNEAK_REACH
#undef SNEAK_SIDE
#undef SNEAK_STILL
#undef SNEAK_STEPS
#undef SNEAK_PLATE
#undef SNEAK_MAIL
#undef SNEAK_TALK
#undef SNEAK_FIGHT
#undef SNEAK_HEARING
#undef SNEAK_MEMORY
#undef SNEAK_LOUD
#undef SNEAK_BLOW
#undef SNEAK_BLOW_SKILL
#undef SNEAK_EXPERIENCE
#undef SNEAK_BLOW_EXPERIENCE
#undef SNEAK_LED
#undef SNEAK_RISK

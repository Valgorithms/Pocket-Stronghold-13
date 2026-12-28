// Werebeasts (Fortress Mode), after Dwarf Fortress's.
//
// The moon is full once a season, for MOON_LENGTH minutes of play. A stranger under the curse
// may come to the fortress then: a werebear, which kills whatever it sees and breaks down
// doors. When the moon wanes it is a naked stranger again, who runs for the map edge.
//
// Its bite passes the curse on to a dwarf. A cursed dwarf turns at every full moon from then
// on, and turning heals it of everything, both ways. A dwarf nobody plays rages like any
// werebeast. A player stays in charge of theirs and moves the beast as they like. There is no
// cure. Chains and walls hold a werebeast; doors don't.
//
// Most metals do it half the harm. One metal, not the same for every curse, does it far
// more, and whoever strikes with that one sees it.

/// Minutes into a season the moon is full, and for how long.
#define MOON_RISES FORTRESS_NIGHTFALL
#define MOON_LENGTH (FORTRESS_DAY - FORTRESS_NIGHTFALL)
/// Minutes ahead that a cursed player is warned.
#define MOON_WARNING 2
#define WEREBEAST_LEAST_AGE (45 MINUTES)
#define WEREBEAST_CHANCE 40
/// Minutes of play between two werebeasts from outside.
#define WEREBEAST_REST 150
/// Places on the map edge it picks the nearest of.
#define WEREBEAST_ARRIVALS 5
/// How likely a bite that draws blood passes on the curse.
#define WEREBEAST_CURSE_CHANCE 20
#define WEREBEAST_METAL 0.5
#define WEREBEAST_WEAKNESS 4

GLOBAL_LIST_EMPTY(werebeasts)

/datum/fortress_state
	/// caravan_minutes before which no werebeast comes from outside.
	var/next_werebeast = 0
	var/moon_is_full = FALSE
	var/moon_warned = FALSE

/mob/living/carbon/human
	/// The metal that harms the beast this dwarf turns into, or null for one that isn't cursed.
	var/werebeast
	/// caravan_minutes when it was bitten.
	var/werebeast_since = 0
	/// The beast it is right now. The dwarf is inside until the moon wanes.
	var/mob/living/simple_animal/hostile/werebeast/beast_form

/// Minutes into the current season.
/datum/fortress_state/proc/season_minute()
	return caravan_minutes % (CARAVAN_YEAR_MINUTES / 4)

/datum/fortress_state/proc/full_moon()
	var/minute = season_minute()
	return minute >= MOON_RISES && minute < MOON_RISES + MOON_LENGTH

/// Every half minute: the moon. Play time stands still while nobody plays, so it isn't full then either:
/// a beast would rage for as long as everybody is away.
/datum/fortress_state/proc/check_werebeasts(playing = anyone_playing())
	var/full = playing && full_moon()
	if(full)
		if(!moon_is_full)
			moon_is_full = TRUE
			moon_warned = FALSE
			tell_dwarves(span_notice("The moon is full tonight."))
			maybe_send_werebeast()
		for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
			// A fresh bite waits for the next full moon.
			if(H.werebeast && !H.beast_form && !H.marching && H.stat != DEAD && H.werebeast_since < caravan_minutes - MOON_LENGTH)
				INVOKE_ASYNC(H, TYPE_PROC_REF(/mob/living/carbon/human, turn_into_beast))
		return
	if(moon_is_full || length(GLOB.werebeasts))
		moon_is_full = FALSE
		for(var/mob/living/simple_animal/hostile/werebeast/B as anything in GLOB.werebeasts)
			if(B.stat != DEAD)
				INVOKE_ASYNC(B, TYPE_PROC_REF(/mob/living/simple_animal/hostile/werebeast, turn_back))
	var/minute = season_minute()
	if(playing && !moon_warned && minute >= MOON_RISES - MOON_WARNING && minute < MOON_RISES)
		moon_warned = TRUE
		for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
			if(H.werebeast && H.stat != DEAD)
				to_chat(H, span_userdanger("Your blood stirs. The moon will be full in [MOON_WARNING] minutes, and you will turn into a beast. Go where you can harm nobody."))

/datum/fortress_state/proc/maybe_send_werebeast()
	if(GLOB.adventure || title < FORTRESS_TITLE_HAMLET || fortress_age() < WEREBEAST_LEAST_AGE || caravan_minutes < next_werebeast || siege || !prob(WEREBEAST_CHANCE))
		return
	var/turf/arrival = werebeast_arrival()
	if(!arrival)
		return
	next_werebeast = caravan_minutes + WEREBEAST_REST
	send_werebeast(arrival)

/// Of a few places on the map edge the one nearest to a dwarf, since the moon doesn't last, or null.
/proc/werebeast_arrival()
	var/best = INFINITY
	for(var/n in 1 to WEREBEAST_ARRIVALS)
		var/turf/T = hidden_arrival()
		var/mob/living/prey = T && siege_march_prey(T)
		if(!T || (. && !prey))
			continue
		var/distance = prey ? get_dist(T, prey) : 1000
		if(distance < best)
			best = distance
			. = T

/// A cursed stranger comes from arrival, turned already. Returns the beast.
/datum/fortress_state/proc/send_werebeast(turf/arrival)
	var/mob/living/carbon/human/stranger = adventure_make_person(pick(fortress_arrival_spots(arrival)), "human", null, null, /datum/outfit/werebeast_stranger, null)
	stranger.werebeast = pick(werebeast_weaknesses())
	var/mob/living/simple_animal/hostile/werebeast/B = stranger.turn_into_beast()
	B.home = arrival
	var/text = "A werebear has come! [stranger.real_name], a stranger, turned under the full moon."
	add_chronicle(text)
	tell_dwarves(span_userdanger(text))
	ps13_notify_fortress_members("megabeast", text)
	return B

/datum/outfit/werebeast_stranger
	name = "Cursed Stranger"
	uniform = /obj/item/clothing/under/loincloth

// ---- turning --------------------------------------------------------------------------------

/// Hands whoever plays body over to new_body, with a client or from Discord.
/proc/move_player(mob/living/body, mob/living/new_body)
	var/datum/discord_watch/watch = ps13_discord_watch_for_mob(body)
	if(!body.key && !watch)
		return FALSE
	if(body.mind)
		body.mind.transfer_to(new_body)
	else if(body.key)
		new_body.key = body.key
	watch?.set_target(new_body)
	return TRUE

/// The curse takes hold: this dwarf is a beast until the moon wanes. Returns the beast.
/mob/living/carbon/human/proc/turn_into_beast()
	RETURN_TYPE(/mob/living/simple_animal/hostile/werebeast)
	var/turf/T = get_turf(src)
	if(beast_form || stat == DEAD || !T)
		return beast_form
	var/where = storey_of(src)
	var/obj/structure/restraint/chain = buckled
	buckled?.unbuckle_mob(src, TRUE)
	if(!istype(chain))
		chain = null
	drop_all_held_items()
	QDEL_NULL(ai_controller)
	var/mob/living/simple_animal/hostile/werebeast/B = new(T)
	beast_form = B
	B.person = src
	B.home = T
	B.weakness = werebeast
	B.desc = "It was [real_name] before the moon rose. It kills whatever it sees."
	if(where)
		B.set_storey(where)
	visible_message(span_userdanger("[src] twists and grows, and is a werebear!"), span_userdanger("Your bones crack and your skin splits. You are a werebear."))
	playsound(T, 'sound/effects/wounds/crack2.ogg', 60, TRUE)
	fully_heal()
	regenerate_limbs()
	forceMove(B)
	notransform = TRUE
	status_flags |= GODMODE
	if(chain)
		chain.buckle_mob(B, TRUE, FALSE)
	if(!move_player(src, B))
		B.AddComponent(/datum/component/siege_march)
	else
		to_chat(B, span_boldnotice("You are still yourself, and move as you like. Your bite passes on the curse. You turn back when the moon wanes."))
	if(src in GLOB.dwarf_list)
		var/text = "[real_name] has turned into a werebear!"
		GLOB.fortress.add_chronicle(text)
		tell_dwarves(span_userdanger(text))
	return B

/// Under the curse from now on.
/mob/living/carbon/human/proc/curse_of_the_beast(metal)
	if(werebeast || stat == DEAD)
		return FALSE
	werebeast = metal
	werebeast_since = GLOB.fortress.caravan_minutes
	to_chat(src, span_userdanger("The bite burns and will not close. When the moon is next full you will turn into a beast."))
	log_game("[key_name(src)] was bitten by a werebeast and is cursed.")
	return TRUE

// ---- the beast ------------------------------------------------------------------------------

/proc/werebeast_weaknesses()
	return list(/datum/material/silver, /datum/material/copper, /datum/material/bronze, /datum/material/iron)

/mob/living/simple_animal/hostile/werebeast
	name = "werebear"
	desc = "A huge bear that walks like a person. It kills whatever it sees."
	icon = 'dwarfs/icons/mob/werebeast.dmi'
	icon_state = "werebear"
	icon_living = "werebear"
	icon_dead = "werebear_dead"
	pixel_x = -16
	base_pixel_x = -16
	limb_masks = 'dwarfs/icons/effects/limb_masks_bear.dmi'
	limb_joints_type = /datum/limb_joints/bear
	limb_manner = "lumber"
	limb_blows = list("slash", "bite", "slash")
	speak_chance = 0
	speed = 1
	move_to_delay = 3
	maxHealth = 300
	health = 300
	faction = list("werebeast")
	melee_damage_lower = 12
	melee_damage_upper = 20
	attack_vis_effect = ATTACK_EFFECT_CLAW
	attack_verb_simple = "maul"
	attack_verb_continuous = "mauls"
	attack_sound = 'sound/weapons/slice.ogg'
	deathsound = 'dwarfs/sounds/mobs/bear/death.ogg'
	atck_type = SHARP
	a_intent = INTENT_HARM
	stat_attack = HARD_CRIT
	environment_smash = ENVIRONMENT_SMASH_STRUCTURES
	robust_searching = 1
	vision_range = 8
	aggro_vision_range = 10
	/// Whoever it is when the moon wanes.
	var/mob/living/carbon/human/person
	/// Where it came from.
	var/turf/home
	/// The metal that harms it most.
	var/weakness = /datum/material/silver

/mob/living/simple_animal/hostile/werebeast/Initialize()
	. = ..()
	GLOB.werebeasts += src

/mob/living/simple_animal/hostile/werebeast/Destroy()
	GLOB.werebeasts -= src
	person_steps_out()
	home = null
	return ..()

/mob/living/simple_animal/hostile/werebeast/AttackingTarget(atom/attacked_target)
	var/mob/living/carbon/human/H = target
	if(!istype(H))
		return ..()
	var/hurt = H.getBruteLoss()
	. = ..()
	if(QDELETED(H) || !(H in GLOB.dwarf_list) || H.getBruteLoss() <= hurt)
		return
	if(prob(WEREBEAST_CURSE_CHANCE) && H.curse_of_the_beast(weakness))
		visible_message(span_danger("[src] sinks its teeth deep into [H]!"))

/// The metal of a weapon's head, or null for wood, stone and bare hands.
/proc/weapon_metal(obj/item/I)
	var/path = islist(I.materials) ? I.materials[PART_HEAD] : I.materials
	if(!ispath(path) || ispath(path, /datum/material/wood) || ispath(path, /datum/material/stone) || ispath(path, /datum/material/cloth) || ispath(path, /datum/material/leather))
		return null
	return path

/mob/living/simple_animal/hostile/werebeast/attacked_by(obj/item/I, mob/living/user)
	var/metal = weapon_metal(I)
	if(!metal)
		return ..()
	var/weak = metal == weakness
	var/force = I.force
	I.force = force * (weak ? WEREBEAST_WEAKNESS : WEREBEAST_METAL)
	. = ..()
	if(!QDELETED(I))
		I.force = force
	if(. && user)
		var/datum/material/struck_with = get_material(metal)
		if(weak)
			visible_message(span_danger("[src] howls: the [lowertext(struck_with.name)] burns it!"))
		else
			to_chat(user, span_warning("The wound closes round the [lowertext(struck_with.name)] almost at once."))

/// Lets the person out where the beast stands. Returns them.
/mob/living/simple_animal/hostile/werebeast/proc/person_steps_out()
	RETURN_TYPE(/mob/living/carbon/human)
	var/mob/living/carbon/human/H = person
	person = null
	if(QDELETED(H))
		return null
	H.beast_form = null
	H.notransform = FALSE
	H.status_flags &= ~GODMODE
	H.forceMove(get_turf(src))
	H.set_storey(storey_of(src))
	move_player(src, H)
	return H

/mob/living/simple_animal/hostile/werebeast/death(gibbed)
	. = ..()
	var/mob/living/carbon/human/H = person_steps_out()
	if(!H)
		return
	H.visible_message(span_danger("The dead werebear shrinks. It is [H]."))
	H.lastattacker = null // Killing a werebeast is no murder.
	H.death()
	if(!(H in GLOB.dwarf_list))
		GLOB.fortress.add_chronicle("The werebear [H.real_name] was slain.")
		tell_dwarves(span_boldnotice("The werebear [H.real_name] is dead."))
	QDEL_IN(src, 1)

/// The moon wanes: the beast is a person again, healed of everything.
/mob/living/simple_animal/hostile/werebeast/proc/turn_back()
	var/obj/structure/restraint/chain = buckled
	buckled?.unbuckle_mob(src, TRUE)
	var/turf/edge = home
	var/mob/living/carbon/human/H = person_steps_out()
	if(H)
		H.fully_heal()
		H.regenerate_limbs()
		H.visible_message(span_notice("The werebear shrinks. It is [H]."), span_boldnotice("The moon wanes, and you are yourself again."))
		if(istype(chain))
			chain.buckle_mob(H, TRUE, FALSE)
		if(!(H in GLOB.dwarf_list) && !H.client)
			H.AddComponent(/datum/component/runaway, edge)
	qdel(src)

// ---- the stranger runs ------------------------------------------------------------------------

/// Makes for the map edge and is gone there.
/datum/component/runaway
	var/turf/home
	var/since

/datum/component/runaway/Initialize(turf/edge)
	if(!isliving(parent) || !edge)
		return COMPONENT_INCOMPATIBLE
	home = edge
	since = world.time
	parent.AddComponent(/datum/component/siege_march, edge)
	START_PROCESSING(SSprocessing, src)

/datum/component/runaway/Destroy(force, silent)
	STOP_PROCESSING(SSprocessing, src)
	home = null
	return ..()

/datum/component/runaway/process(delta_time)
	var/mob/living/M = parent
	if(M.stat == DEAD)
		qdel(src)
		return
	if(M.buckled || !isturf(M.loc))
		return
	if(get_dist(M, home) <= 2 || (world.time > since + 6 MINUTES && !length(dwarf_witnesses(M.loc, storey_of(M), null, 14))))
		qdel(M)

#undef MOON_RISES
#undef MOON_LENGTH
#undef MOON_WARNING
#undef WEREBEAST_LEAST_AGE
#undef WEREBEAST_CHANCE
#undef WEREBEAST_REST
#undef WEREBEAST_ARRIVALS
#undef WEREBEAST_CURSE_CHANCE
#undef WEREBEAST_METAL
#undef WEREBEAST_WEAKNESS

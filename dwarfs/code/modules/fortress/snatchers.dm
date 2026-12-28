// Snatchers (Fortress Mode), after Dwarf Fortress's goblin child snatchers.
//
// A goblin with a sack comes for a child, awake or not. Where there is none it takes a grown
// dwarf that is asleep, but only one nobody plays or has played: being carried off for good
// would take a player's character away. It creeps in hidden (hidden_threats.dm), waits for
// somebody it can take, puts them in the sack and makes for the map edge. The sack opens when the goblin
// drops it. Whoever is carried off is kept with the fortress as a captive and may escape and
// walk home one day.

/// The fortress has to have this many dwarves.
#define SNATCHER_LEAST_DWARVES 8
#define SNATCHER_GRAB_TIME (4 SECONDS)
/// How long it waits for somebody to sleep.
#define SNATCHER_PATIENCE (15 MINUTES)
/// How near it stays while nobody sleeps, so that it need not stand among them.
#define SNATCHER_KEEP_OFF 12
#define SNATCHER_LOOK_ROUND (15 SECONDS)
/// Minutes of play a captive is held at least, and the chance each half minute to escape after that.
#define CAPTIVE_LEAST_MINUTES 60
#define CAPTIVE_ESCAPE_CHANCE 2

/datum/fortress_state
	/// Dwarves held by enemies: list(list("name", "since" = caravan_minutes, "record" = save_dwarf(),
	/// and "site" where a squad's soldiers were taken)). A squad can free them (missions.dm).
	var/list/captives = list()

/mob/living/carbon/human
	/// The sack this dwarf is in.
	var/obj/item/snatch_sack/snatched

/datum/outfit/goblin_snatcher
	name = "Goblin Snatcher"
	skills = list(/datum/skill/melee/martial=2, /datum/skill/melee/dagger=3)
	uniform = /obj/item/clothing/under/loincloth
	r_hand = /obj/item/dagger
	r_hand_grade = 2
	r_hand_materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/copper)

// ---- the sack ----------------------------------------------------------------------------

/obj/item/snatch_sack
	name = "large sack"
	desc = "A sack big enough for a dwarf."
	icon = 'dwarfs/icons/items/snatch_sack.dmi'
	icon_state = "sack"
	inhand_icon_state = "sack"
	lefthand_file = 'dwarfs/icons/mob/inhand/snatch_sack_left.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/snatch_sack_right.dmi'
	w_class = WEIGHT_CLASS_BULKY
	var/mob/living/carbon/human/captive

/obj/item/snatch_sack/Destroy()
	let_out()
	return ..()

/obj/item/snatch_sack/examine(mob/user)
	. = ..()
	if(captive)
		. += span_warning("Somebody is in it.")

/obj/item/snatch_sack/update_icon_state()
	. = ..()
	icon_state = captive ? "sack_full" : "sack"
	inhand_icon_state = icon_state

/// Puts H in the sack.
/obj/item/snatch_sack/proc/put_in(mob/living/carbon/human/H)
	if(captive || !H)
		return FALSE
	H.buckled?.unbuckle_mob(H, TRUE)
	ADD_TRAIT(H, TRAIT_KNOCKEDOUT, SNATCHED_TRAIT)
	captive = H
	H.snatched = src
	H.forceMove(src)
	update_appearance()
	var/mob/holder = loc
	if(ismob(holder))
		holder.update_inv_hands()
	return TRUE

/// Lets whoever is in the sack out where it lies.
/obj/item/snatch_sack/proc/let_out()
	var/mob/living/carbon/human/H = captive
	captive = null
	if(!H)
		return
	H.snatched = null
	if(QDELETED(H))
		return
	var/turf/T = get_turf(src)
	H.forceMove(T)
	H.set_storey(storey_of(src))
	REMOVE_TRAIT(H, TRAIT_KNOCKEDOUT, SNATCHED_TRAIT)
	H.SetSleeping(0)
	if(!QDELETED(src))
		update_appearance()
	return H

/obj/item/snatch_sack/Exited(atom/movable/gone, direction)
	. = ..()
	if(gone == captive)
		captive.snatched = null
		captive = null

/obj/item/snatch_sack/dropped(mob/user, silent)
	. = ..()
	if(captive)
		INVOKE_ASYNC(src, PROC_REF(fall_open))

/obj/item/snatch_sack/proc/fall_open()
	var/mob/living/carbon/human/H = let_out()
	if(!H)
		return
	H.visible_message(span_boldnotice("[H] tumbles out of [src]!"))
	var/text = "[H.real_name] was saved from a goblin snatcher."
	GLOB.fortress.add_chronicle(text)
	tell_dwarves(span_boldnotice(text))

// ---- who is taken ------------------------------------------------------------------------

/// TRUE for a child, and for a dwarf that sleeps when no player has it or ever had it.
/proc/snatcher_wants(mob/living/M, mob/living/carbon/human/H)
	if(!QDELETED(H) && H.is_child())
		return isturf(H.loc) && H.z == M.z && H.stat != DEAD
	return !QDELETED(H) && isturf(H.loc) && H.z == M.z && H.stat == UNCONSCIOUS && H.asleep_since && !H.key && !H.fortress_owner && !H.vampire && !ps13_discord_mob_played(H)

/// The nearest dwarf M could carry off, children first, or null.
/proc/snatcher_choose(mob/living/M, list/passed_over)
	var/best = INFINITY
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if((H in passed_over) || !snatcher_wants(M, H))
			continue
		var/distance = get_dist(M, H) + (H.is_child() ? 0 : world.maxx + world.maxy)
		if(distance < best)
			best = distance
			. = H

// ---- the snatcher ------------------------------------------------------------------------

/datum/component/skulking/snatcher
	var/mob/living/carbon/human/victim
	var/obj/item/snatch_sack/sack
	var/list/passed_over = list()
	COOLDOWN_DECLARE(look_round)

/datum/component/skulking/snatcher/Initialize(turf/came_from, stay, obj/item/snatch_sack/_sack)
	. = ..()
	sack = _sack

/datum/component/skulking/snatcher/Destroy(force, silent)
	victim = null
	sack = null
	passed_over = null
	return ..()

/datum/component/skulking/snatcher/RegisterWithParent()
	. = ..()
	RegisterSignal(parent, COMSIG_MOB_APPLY_DAMAGE, PROC_REF(on_hurt))

/datum/component/skulking/snatcher/UnregisterFromParent()
	. = ..()
	UnregisterSignal(parent, COMSIG_MOB_APPLY_DAMAGE)

/datum/component/skulking/snatcher/act()
	var/mob/living/M = parent
	if(QDELETED(sack) || sack.loc != M)
		leave()
		return
	if(victim && (!snatcher_wants(M, victim) || no_way()))
		passed_over |= victim
		victim = null
	victim ||= snatcher_choose(M, passed_over)
	if(!victim)
		passed_over.Cut()
		if(!COOLDOWN_FINISHED(src, look_round))
			return
		COOLDOWN_START(src, look_round, SNATCHER_LOOK_ROUND)
		var/mob/living/near = siege_march_prey(M)
		if(near && get_dist(M, near) > SNATCHER_KEEP_OFF)
			go_to(get_turf(near), storey_of(near))
		else
			go_to(get_turf(M), storey_of(M))
		return
	go_to(get_turf(victim), storey_of(victim))
	if(!victim.Adjacent(M) || !same_storey(victim, M))
		return
	sleep(SNATCHER_GRAB_TIME)
	if(QDELETED(src) || leaving || M.stat || QDELETED(sack) || sack.loc != M || !victim || !snatcher_wants(M, victim) || !victim.Adjacent(M) || !same_storey(victim, M))
		return
	sack.put_in(victim)
	log_game("A goblin snatcher put [key_name(victim)] in its sack.")
	leave()

/datum/component/skulking/snatcher/on_death(datum/source)
	if(sack?.captive)
		INVOKE_ASYNC(sack, TYPE_PROC_REF(/obj/item/snatch_sack, fall_open))
	return ..()

/datum/component/skulking/snatcher/spotted(mob/living/seer)
	tell_dwarves(span_userdanger("Snatcher! [seer] has spotted a goblin with a sack[sack?.captive ? ", and [sack.captive] in it" : ""]!"))
	if(!seer.client && ishuman(seer))
		INVOKE_ASYNC(seer, TYPE_PROC_REF(/atom/movable, say), "Snatcher!")
	return ..()

/// Struck, with nobody in the sack, it turns and fights.
/datum/component/skulking/snatcher/proc/on_hurt(datum/source, damage)
	SIGNAL_HANDLER
	var/mob/living/carbon/human/M = parent
	if(damage <= 0 || sack?.captive || M.stat || M.client)
		return
	INVOKE_ASYNC(src, PROC_REF(turn_and_fight))

/datum/component/skulking/snatcher/proc/turn_and_fight()
	var/mob/living/carbon/human/M = parent
	qdel(M.GetComponent(/datum/component/siege_march))
	M.a_intent = INTENT_HARM
	if(!M.ai_controller)
		M.ai_controller = new /datum/ai_controller/goblin(M)
	qdel(src)

/datum/component/skulking/snatcher/gone()
	var/mob/living/carbon/human/H = sack?.captive
	if(H)
		GLOB.fortress.take_captive(H)
	var/mob/living/carbon/human/M = parent
	for(var/obj/item/I in M.get_equipped_items(TRUE) + M.held_items)
		qdel(I)
	return ..()

// ---- captives ----------------------------------------------------------------------------

/// Goblins have got away with H.
/datum/fortress_state/proc/take_captive(mob/living/carbon/human/H)
	var/list/dwarf = SSworld_save.save_dwarf(H)
	captives += list(list("name" = H.real_name, "since" = caravan_minutes, "record" = dwarf))
	var/text = "[H.real_name] was carried off by a goblin snatcher."
	add_chronicle(text)
	tell_dwarves(span_userdanger(text))
	log_game(text)
	for(var/obj/item/I in H.get_equipped_items(TRUE) + H.held_items)
		qdel(I)
	qdel(H)

/// Every half minute: a captive may get away.
/datum/fortress_state/proc/check_captives()
	if(!anyone_playing())
		return
	for(var/list/entry as anything in captives)
		if(caravan_minutes - entry["since"] >= CAPTIVE_LEAST_MINUTES && prob(CAPTIVE_ESCAPE_CHANCE))
			captive_returns(entry)
			return

/// The captive in entry walks in from the map edge. Returns it.
/datum/fortress_state/proc/captive_returns(list/entry)
	var/turf/arrival = hidden_arrival()
	if(!arrival)
		return null
	captives -= list(entry)
	var/mob/living/carbon/human/H = bring_home(entry["record"], arrival, FALSE) // What it held stayed behind.
	if(!H)
		return null
	H.set_nutrition(NUTRITION_LEVEL_HUNGRY - 50)
	var/text = "[H.real_name] escaped from [entry["site"] || "the goblins"] and has come home."
	add_chronicle(text)
	tell_dwarves(span_boldnotice(text))
	return H

// ---- the event ---------------------------------------------------------------------------

/datum/round_event_control/snatcher
	name = "Goblin Snatcher"
	typepath = /datum/round_event/snatcher
	weight = 5
	max_occurrences = INFINITY
	earliest_start = 30 MINUTES
	delay = 40 MINUTES
	min_players = 1
	alert_observers = FALSE

/datum/round_event_control/snatcher/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	if(GLOB.adventure || GLOB.fortress.siege || GLOB.fortress.population() < SNATCHER_LEAST_DWARVES)
		return FALSE
	return !fortress_neighbours() || !!fortress_nearest_neighbour("goblin")

/datum/round_event/snatcher
	announceChance = 0

/datum/round_event/snatcher/start()
	var/turf/arrival = hidden_arrival()
	if(!arrival)
		came_to_nothing()
		return
	send_snatcher(arrival)

/// Sends a goblin with a sack in from arrival. Returns it.
/proc/send_snatcher(turf/arrival)
	var/mob/living/carbon/human/species/goblin/M = new(pick(fortress_arrival_spots(arrival)))
	M.equipOutfit(/datum/outfit/goblin_snatcher)
	M.picks_locks = TRUE
	var/obj/item/snatch_sack/sack = new(M.loc)
	M.put_in_l_hand(sack)
	M.AddComponent(/datum/component/skulking/snatcher, arrival, SNATCHER_PATIENCE, sack)
	log_game("A goblin snatcher came.")
	return M

#undef SNATCHER_LEAST_DWARVES
#undef SNATCHER_GRAB_TIME
#undef SNATCHER_PATIENCE
#undef SNATCHER_KEEP_OFF
#undef SNATCHER_LOOK_ROUND
#undef CAPTIVE_LEAST_MINUTES
#undef CAPTIVE_ESCAPE_CHANCE

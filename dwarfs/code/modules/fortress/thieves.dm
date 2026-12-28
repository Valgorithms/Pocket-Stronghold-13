// Kobold thieves (Fortress Mode), after Dwarf Fortress's.
//
// One to three kobolds slip in from the map edge, make for something of worth that lies about
// the fortress or is on show (crafts/displays.dm), and carry it off. Shut doors don't stop them and a lock only holds them up. A thief
// that is spotted runs for the edge with what it has; killed, it drops it. When kobolds have
// got away with THEFTS_FOR_AMBUSH things they come in force now and then (ambushes.dm).
//
// In Fortress Mode they only come where kobolds live within raid range.

/// The fortress has to have made this much before anybody finds it worth robbing.
#define THIEF_LEAST_WEALTH 300
/// Nothing worth less than this is stolen.
#define THIEF_LEAST_VALUE 4
/// How near a living dwarf a thing has to lie to belong to the fortress.
#define THIEF_FORTRESS_RANGE 25
/// It picks among this many of the best.
#define THIEF_CHOICE 8
/// Most of a pile one thief carries.
#define THIEF_ARMFUL 5
#define THIEF_GRAB_TIME (2 SECONDS)
/// Things it finds no way to before it gives up.
#define THIEF_TRIES 4
/// How likely a thief that is struck strikes back, and for how long.
#define THIEF_FIGHT_CHANCE 35
#define THIEF_FIGHT_TIME (6 SECONDS)

/datum/fortress_state
	/// Things kobold thieves got away with.
	var/kobold_thefts = 0

/mob/living/simple_animal/hostile/retaliate/kobold/thief
	name = "kobold thief"
	faction = list("kobold")
	melee_damage_lower = 3
	melee_damage_upper = 7
	move_to_delay = 5
	picks_locks = TRUE
	/// Until then it fights back.
	var/fights_until = 0
	/// Part of an ambush: it goes for every dwarf it sees.
	var/fierce = FALSE

/mob/living/simple_animal/hostile/retaliate/kobold/thief/ListTargets()
	if(!fierce)
		return world.time < fights_until ? ..() : list()
	for(var/mob/living/carbon/human/H in view(vision_range, src))
		if(H.stat != DEAD && same_storey(src, H) && !faction_check_mob(H))
			enemies |= WEAKREF(H)
	return ..()

/mob/living/simple_animal/hostile/retaliate/kobold/thief/adjustHealth(amount, updating_health = TRUE, forced = FALSE)
	if(amount > 0 && !fierce && world.time >= fights_until && prob(THIEF_FIGHT_CHANCE))
		fights_until = world.time + THIEF_FIGHT_TIME
	return ..()

// ---- what is worth taking ------------------------------------------------------------------

/// TRUE when thing lies loose or on show in the fortress of K's level and is worth stealing.
/proc/thief_wants(mob/living/K, obj/item/thing)
	var/turf/there = isturf(thing?.loc) || istype(thing?.loc, /obj/structure/showpiece/display) ? get_turf(thing) : null
	if(QDELETED(thing) || !there || there.z != K.z || thing.anchored || thing.w_class >= WEIGHT_CLASS_HUGE)
		return FALSE
	if(fortress_item_value(thing) < THIEF_LEAST_VALUE)
		return FALSE
	if(GLOB.fortress.stockpile_at(there, storey_of(thing)))
		return TRUE
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && H.z == there.z && get_dist(H, there) <= THIEF_FORTRESS_RANGE)
			return TRUE
	return FALSE

/// What K goes for, but for what it has passed over: one of the best things, the dearer the likelier.
/proc/thief_choose(mob/living/K, list/passed_over)
	var/list/best = list()
	for(var/obj/item/thing as anything in GLOB.world_items)
		CHECK_TICK
		if(QDELETED(K))
			return null
		if((thing in passed_over) || !thief_wants(K, thing))
			continue
		best[thing] = fortress_item_value(thing)
		if(length(best) > THIEF_CHOICE)
			var/obj/item/least
			for(var/obj/item/other as anything in best)
				if(!least || best[other] < best[least])
					least = other
			best -= least
	return pickweight(best)

// ---- the thief -------------------------------------------------------------------------------

/datum/component/skulking/thief
	/// What it goes for.
	var/obj/item/prize
	var/list/passed_over = list()

/datum/component/skulking/thief/Initialize(turf/came_from, stay)
	if(!istype(parent, /mob/living/simple_animal/hostile/retaliate/kobold))
		return COMPONENT_INCOMPATIBLE
	return ..()

/datum/component/skulking/thief/Destroy(force, silent)
	prize = null
	passed_over = null
	return ..()

/datum/component/skulking/thief/act()
	var/mob/living/simple_animal/hostile/retaliate/kobold/K = parent
	if(prize && (!thief_wants(K, prize) || no_way()))
		passed_over += prize
		prize = null
	if(!prize)
		if(length(passed_over) < THIEF_TRIES)
			prize = thief_choose(K, passed_over)
		if(QDELETED(src))
			return
		if(!prize)
			leave()
			return
	go_to(get_turf(prize), storey_of(prize))
	var/atom/movable/holder = isturf(prize.loc) ? prize : prize.loc
	if(!holder.Adjacent(K) || !same_storey(holder, K))
		return
	var/obj/structure/showpiece/display/case/shut = holder
	if(istype(shut) && !shut.be_picked(K)) // it sleeps while the thief works on the lock
		return
	sleep(THIEF_GRAB_TIME)
	if(QDELETED(src) || leaving || K.stat || !prize || !thief_wants(K, prize) || QDELETED(holder) || (istype(shut) && shut.is_locked()) || !holder.Adjacent(K) || !same_storey(holder, K))
		return
	var/obj/item/stack/pile = prize
	if(istype(pile) && pile.amount > THIEF_ARMFUL)
		prize = pile.split_stack(null, THIEF_ARMFUL)
	K.take_load(prize)
	leave()

/datum/component/skulking/thief/spotted(mob/living/seer)
	var/mob/living/simple_animal/hostile/retaliate/kobold/K = parent
	K.move_to_delay = 2
	playsound(K, 'sound/effects/screech.ogg', 40, TRUE, frequency = 1.8)
	tell_dwarves(span_userdanger("Thief! [seer] has spotted a kobold[K.load ? " making off with [K.load]" : ""]!"))
	if(ismob(seer) && !seer.client && ishuman(seer))
		INVOKE_ASYNC(seer, TYPE_PROC_REF(/atom/movable, say), "Thief!")
	return ..()

/datum/component/skulking/thief/gone()
	var/mob/living/simple_animal/hostile/retaliate/kobold/K = parent
	var/obj/item/loot = K.load
	if(loot)
		GLOB.fortress.kobold_thefts++
		GLOB.fortress.remember_theft(loot)
		var/text = "A kobold thief got away with [loot]."
		GLOB.fortress.add_chronicle(text)
		tell_dwarves(span_boldwarning(text))
		log_game("[text] ([loot.type])")
		qdel(loot)
	return ..()

// ---- the event -------------------------------------------------------------------------------

/datum/round_event_control/kobold_thieves
	name = "Kobold Thieves"
	typepath = /datum/round_event/kobold_thieves
	weight = 8
	max_occurrences = INFINITY
	earliest_start = 15 MINUTES
	delay = 25 MINUTES
	min_players = 1
	alert_observers = FALSE

/datum/round_event_control/kobold_thieves/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	if(GLOB.adventure || GLOB.fortress.siege || GLOB.fortress.created_wealth < THIEF_LEAST_WEALTH)
		return FALSE
	return !fortress_neighbours() || !!fortress_nearest_neighbour("kobold")

/datum/round_event/kobold_thieves
	announceChance = 0

/datum/round_event/kobold_thieves/start()
	var/turf/arrival = hidden_arrival()
	if(!arrival)
		came_to_nothing()
		return
	if(GLOB.fortress.kobold_thefts >= THEFTS_FOR_AMBUSH && prob(40))
		send_ambush("kobold", arrival)
		return
	send_thieves(arrival, 1 + prob(50) + (GLOB.fortress.title >= FORTRESS_TITLE_VILLAGE))

/// Sends count kobold thieves in from arrival. Returns them.
/proc/send_thieves(turf/arrival, count)
	. = list()
	var/list/spots = fortress_arrival_spots(arrival)
	for(var/n in 1 to count)
		var/mob/living/simple_animal/hostile/retaliate/kobold/thief/K = new(pick(spots))
		K.AddComponent(/datum/component/skulking/thief, arrival)
		. += K
	log_game("[count] kobold thieves came.")

#undef THIEF_LEAST_WEALTH
#undef THIEF_LEAST_VALUE
#undef THIEF_FORTRESS_RANGE
#undef THIEF_CHOICE
#undef THIEF_ARMFUL
#undef THIEF_GRAB_TIME
#undef THIEF_TRIES
#undef THIEF_FIGHT_CHANCE
#undef THIEF_FIGHT_TIME

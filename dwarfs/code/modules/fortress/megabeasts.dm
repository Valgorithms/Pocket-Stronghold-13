// Megabeasts (Fortress Mode), after Dwarf Fortress's dragons, hydras, rocs,
// bronze colossi and titans. Each one is a named beast with a lair on the world map
// (megabeast_lairs.dm); a fortress with a lair in raid range gets it in its
// "neighbours" list. Once the fortress is a village, the nearest living beast comes
// for it, once a round at most, sooner when its lair is near.
//
// - Dragon: breathes fire on whatever it bites.
// - Hydra: seven heads strike at once, and its wounds close while it lives.
// - Roc: fast, and its blows throw dwarves to the ground.
// - Bronze colossus: slow and very hard to bring down.
// - Titan: flings whoever its long arms hit.
//
// At home in its lair (an adventure's, adventure_lair.dm) a beast sleeps on its hoard until
// somebody comes in. See "at home" below.
//
// A beast that is killed stays dead: the fortress saves it, the chronicle names who
// killed it, every dwarf takes heart, and relations.json tells the lobby, which marks
// the lair slain on the world map for every fortress.

#define MEGABEAST_TITLE FORTRESS_TITLE_VILLAGE

// A beast at home.
#define BEAST_UP 0
#define BEAST_WATCHING 1
#define BEAST_ASLEEP 2
/// How far it sees a light, hears steps, and lets somebody come.
#define BEAST_SIGHT 15
#define BEAST_HEARING 7
#define BEAST_REACH 5
/// How long it watches somebody, or waits for them to come back.
#define BEAST_PATIENCE (15 SECONDS)
/// How low it is when it starts to get up, of its height.
#define BEAST_CROUCH 0.72
/// How many tiles a titan flings whoever it hits.
#define TITAN_FLING 2

/datum/fortress_state
	/// Beast name to the name of who killed it.
	var/list/slain_beasts = list()

/// The nearest living megabeast in range, as its neighbours entry, or null.
/proc/fortress_megabeast()
	for(var/list/entry in fortress_neighbours())
		if(entry["race"] == "megabeast" && istext(entry["beast"]) && !GLOB.fortress.slain_beasts[entry["beast"]])
			return entry
	return null

/// The mob type for a kind of megabeast.
/proc/megabeast_path(kind)
	switch(kind)
		if("hydra")
			return /mob/living/simple_animal/hostile/cave_dragon/megabeast/hydra
		if("roc")
			return /mob/living/simple_animal/hostile/cave_dragon/megabeast/roc
		if("bronze colossus")
			return /mob/living/simple_animal/hostile/cave_dragon/megabeast/colossus
		if("titan")
			return /mob/living/simple_animal/hostile/cave_dragon/megabeast/titan
	return /mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon

/// Records a beast's death, once.
/datum/fortress_state/proc/beast_slain(beast, killer)
	if(!istext(beast) || slain_beasts[beast])
		return FALSE
	slain_beasts[beast] = killer || "the fortress"
	add_chronicle("[beast] was slain[killer ? " by [killer]" : ""].")
	if(src == GLOB.fortress)
		GLOB.adventure?.beast_died(beast)
	for(var/mob/living/carbon/human/H in GLOB.dwarf_list)
		if(H.stat == DEAD)
			continue
		to_chat(H, span_boldnotice("[beast] is dead[killer ? ", slain by [killer]" : ""]!"))
		SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "megabeast_slain", /datum/mood_event/megabeast_slain, null, null, beast)
	return TRUE

/datum/fortress_state/proc/megabeast_save_record(list/record)
	record["slain_beasts"] = slain_beasts.Copy()

/datum/fortress_state/proc/megabeast_load_record(list/record)
	slain_beasts = list()
	var/list/slain = record["slain_beasts"]
	if(!islist(slain))
		return
	for(var/beast in slain)
		if(istext(beast))
			slain_beasts[beast] = istext(slain[beast]) ? slain[beast] : "the fortress"

/datum/mood_event/megabeast_slain
	mood_change = 5
	timeout = 30 MINUTES

/datum/mood_event/megabeast_slain/add_effects(beast)
	description = span_nicegreen("[beast] is dead. The fortress stands!\n")

// ---- the beasts ---------------------------------------------------------------

/mob/living/simple_animal/hostile/cave_dragon/megabeast
	see_in_dark = 8
	robust_searching = TRUE
	stat_attack = HARD_CRIT
	environment_smash = ENVIRONMENT_SMASH_STRUCTURES
	minbodytemp = 0
	maxbodytemp = INFINITY
	/// The beast's own name from the world map, "Urthog".
	var/beast_name
	var/kind = "dragon"
	/// The name of whoever last hurt it.
	var/slayer

/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/set_beast(name_given)
	beast_name = name_given
	name = "[beast_name] the [kind]"
	real_name = name

/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/note_attacker(mob/M)
	if(ismob(M) && M != src)
		slayer = M.real_name || M.name

/mob/living/simple_animal/hostile/cave_dragon/megabeast/attacked_by(obj/item/I, mob/living/user)
	note_attacker(user)
	return ..()

/mob/living/simple_animal/hostile/cave_dragon/megabeast/attack_hand(mob/living/carbon/human/M)
	note_attacker(M)
	return ..()

/mob/living/simple_animal/hostile/cave_dragon/megabeast/bullet_act(obj/projectile/P, def_zone, piercing_hit = FALSE)
	note_attacker(P?.firer)
	return ..()

/mob/living/simple_animal/hostile/cave_dragon/megabeast/hitby(atom/movable/AM, skipcatch, hitpush = TRUE, blocked = FALSE, datum/thrownthing/throwingdatum)
	note_attacker(throwingdatum?.thrower)
	return ..()

/mob/living/simple_animal/hostile/cave_dragon/megabeast/death(gibbed)
	if(rest != BEAST_UP)
		rest = BEAST_UP
		animate(src, transform = matrix(), time = 0)
	. = ..()
	GLOB.fortress.beast_slain(beast_name || name, slayer)
	GLOB.fortress.note_kill(beast_name || name, kind, slayer) // statue_subjects.dm

/// What a bite does besides its damage.
/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/strike_effect(mob/living/victim)
	return

/mob/living/simple_animal/hostile/cave_dragon/megabeast/AttackingTarget(atom/attacked_target)
	. = ..()
	if(. && isliving(target) && target != src)
		strike_effect(target)

// Art: tools/sprites/create_megabeasts.py draws them all. The dragon looks like the cave dragon.

/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon
	desc = "A long green wyrm without wings. Smoke curls from its jaws."
	kind = "dragon"
	health = 3000
	maxHealth = 3000
	melee_damage_lower = 35
	melee_damage_upper = 65

/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon/strike_effect(mob/living/victim)
	// One sized to a small party (adventure_places.dm) breathes fire less often.
	var/share = melee_damage_upper / initial(melee_damage_upper)
	if(!prob(share * 100))
		return
	victim.adjust_fire_stacks(max(round(3 * share), 1))
	victim.IgniteMob()
	breathe_fire(victim)

/mob/living/simple_animal/hostile/cave_dragon/megabeast/hydra
	desc = "A scaled beast with seven heads. Cut one and the wound already closes."
	kind = "hydra"
	icon = 'dwarfs/icons/mob/hydra.dmi'
	icon_state = "hydra"
	icon_living = "hydra"
	icon_dead = "hydra_dead"
	base_pixel_x = -96
	pixel_x = -96
	health = 2500
	maxHealth = 2500
	melee_damage_lower = 15
	melee_damage_upper = 30
	rapid_melee = 3

/mob/living/simple_animal/hostile/cave_dragon/megabeast/hydra/Life(delta_time, times_fired)
	. = ..()
	if(stat != DEAD && health < maxHealth)
		adjustBruteLoss(-5 * delta_time)

/mob/living/simple_animal/hostile/cave_dragon/megabeast/roc
	desc = "A bird the size of a house, with talons like ploughs."
	kind = "roc"
	icon = 'dwarfs/icons/mob/roc.dmi'
	icon_state = "roc"
	icon_living = "roc"
	icon_dead = "roc_dead"
	base_pixel_x = -104
	pixel_x = -104
	health = 1800
	maxHealth = 1800
	melee_damage_lower = 25
	melee_damage_upper = 45
	move_to_delay = 2

/mob/living/simple_animal/hostile/cave_dragon/megabeast/roc/strike_effect(mob/living/victim)
	victim.Knockdown(2 SECONDS)

/mob/living/simple_animal/hostile/cave_dragon/megabeast/colossus
	desc = "A giant of living bronze, green with age. The ground shakes as it walks."
	kind = "bronze colossus"
	lies_down = FALSE
	icon = 'dwarfs/icons/mob/megabeasts.dmi'
	icon_state = "colossus"
	icon_living = "colossus"
	icon_dead = "colossus_dead"
	base_pixel_x = -56
	pixel_x = -56
	health = 5000
	maxHealth = 5000
	melee_damage_lower = 40
	melee_damage_upper = 60
	move_to_delay = 5
	attack_verb_simple = "smash"
	attack_verb_continuous = "smashes"
	attack_sound = 'sound/weapons/genhit3.ogg'

/mob/living/simple_animal/hostile/cave_dragon/megabeast/titan
	desc = "A hunched black giant with arms longer than its legs. Its great head has teeth and no eyes, and its back is covered in warts."
	kind = "titan"
	icon = 'dwarfs/icons/mob/titan.dmi'
	icon_state = "titan"
	icon_living = "titan"
	icon_dead = "titan_dead"
	base_pixel_x = -84
	pixel_x = -84
	health = 4000
	maxHealth = 4000
	melee_damage_lower = 30
	melee_damage_upper = 55
	attack_verb_simple = "claw"
	attack_verb_continuous = "claws"

/mob/living/simple_animal/hostile/cave_dragon/megabeast/titan/strike_effect(mob/living/victim)
	victim.safe_throw_at(get_edge_target_turf(victim, get_dir(src, victim) || dir), TITAN_FLING, 1, src)

// ---- at home ---------------------------------------------------------------------
//
// Asleep on its hoard, a beast lifts its head when it notices somebody: from afar if they
// carry a light, from much nearer if they come in the dark. It watches them, and rises when
// they come close, stay too long or hurt it. With nobody left to chase it goes back to its
// hoard and lies down again.

/mob/living/simple_animal/hostile/cave_dragon/megabeast
	/// Where it sleeps at home, or null for one on the march.
	var/turf/hoard
	/// FALSE for one that sleeps on its feet.
	var/lies_down = TRUE
	var/rest = BEAST_UP
	/// When it began to watch whoever came in, and when it last saw them.
	var/watching_since = 0
	var/seen_at = 0

/// Makes there its home, and lays it to sleep.
/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/settle_in(turf/there)
	hoard = there
	wander = FALSE
	lie_down()

/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/lie_down()
	stop_walking()
	rest = BEAST_ASLEEP
	show_rest()

/// Shows it asleep, or getting up from there.
/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/show_rest()
	if(rest == BEAST_ASLEEP)
		icon_state = "[initial(icon_state)]_asleep"
		return
	if(icon_state == initial(icon_state))
		return
	icon_state = initial(icon_state)
	if(!lies_down)
		return
	var/icon/picture = icon(icon, icon_state)
	var/matrix/low = matrix()
	low.Scale(1, BEAST_CROUCH)
	low.Translate(0, -(1 - BEAST_CROUCH) * (picture.Height() / 2 - 4)) // its feet stay on the ground
	transform = low
	animate(src, transform = matrix(), time = 0.8 SECONDS, easing = SINE_EASING)

/mob/living/simple_animal/hostile/cave_dragon/megabeast/watch_sight()
	return rest == BEAST_ASLEEP ? 0 : BEAST_SIGHT

/// Whoever it notices first in its lair: a light is seen from afar.
/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/notice()
	var/least = INFINITY
	for(var/mob/living/carbon/human/H in dview(BEAST_SIGHT, get_turf(src)))
		if(H.stat == DEAD || faction_check_mob(H) || !same_storey(src, H) || H.unnoticed_by(src))
			continue
		var/turf/T = get_turf(H)
		var/distance = get_dist(src, H)
		if(distance < least && (distance <= BEAST_HEARING || T.get_lumcount() > 0.2))
			least = distance
			. = H

/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/raise_head(mob/living/intruder)
	rest = BEAST_WATCHING
	watching_since = world.time
	seen_at = world.time
	show_rest()
	face_atom(intruder)
	visible_message(span_danger("[src] lifts its head and looks at [intruder]."), null, null, BEAST_SIGHT)
	playsound(src, 'dwarfs/sounds/mobs/troll/troll_grunt.ogg', 80, TRUE, frequency = 0.6)

/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/rise(mob/living/intruder)
	if(rest == BEAST_UP)
		return
	rest = BEAST_UP
	show_rest()
	visible_message(span_userdanger("[src] rises from its hoard!"), null, null, BEAST_SIGHT)
	playsound(src, 'dwarfs/sounds/mobs/troll/troll_grunt.ogg', 100, TRUE, frequency = 0.45)
	toggle_ai(AI_ON)
	if(intruder && CanAttack(intruder))
		GiveTarget(intruder)
	else
		FindTarget()

/mob/living/simple_animal/hostile/cave_dragon/megabeast/handle_automated_action()
	if(!hoard || stat || AIStatus == AI_OFF)
		return ..()
	if(rest == BEAST_UP)
		. = ..()
		if(!target && !QDELETED(src))
			go_home()
		return
	var/mob/living/intruder = notice()
	if(!intruder)
		if(rest == BEAST_WATCHING && world.time > seen_at + BEAST_PATIENCE)
			lie_down()
		return TRUE
	seen_at = world.time
	if(rest == BEAST_ASLEEP)
		raise_head(intruder)
		return TRUE
	face_atom(intruder)
	if(get_dist(src, intruder) <= BEAST_REACH || world.time > watching_since + BEAST_PATIENCE)
		rise(intruder)
	return TRUE

/// Nobody is left to chase: back to the hoard, and to sleep.
/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/go_home()
	if(AIStatus != AI_ON)
		toggle_ai(AI_ON) // or it would never get there
	if(loc != hoard)
		set_off_to(hoard, 0, move_to_delay)
	else if(!notice())
		lie_down()

/mob/living/simple_animal/hostile/cave_dragon/megabeast/consider_wakeup()
	. = ..()
	if(hoard && AIStatus == AI_IDLE && notice())
		toggle_ai(AI_ON)

/mob/living/simple_animal/hostile/cave_dragon/megabeast/adjustHealth(amount, updating_health = TRUE, forced = FALSE)
	. = ..()
	if(. > 0 && rest != BEAST_UP && stat != DEAD)
		rise()

/mob/living/simple_animal/hostile/cave_dragon/megabeast/examine(mob/user)
	. = ..()
	if(stat != DEAD && rest != BEAST_UP)
		. += span_warning((rest == BEAST_ASLEEP ? "It is asleep." : "It is watching you."))

// ---- the attack -----------------------------------------------------------------

/datum/round_event_control/megabeast_attack
	name = "Megabeast Attack"
	typepath = /datum/round_event/megabeast_attack
	weight = 6
	max_occurrences = 1
	earliest_start = 50 MINUTES
	delay = CARAVAN_YEAR_MINUTES MINUTES
	min_players = 1

/datum/round_event_control/megabeast_attack/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	var/list/beast = fortress_megabeast()
	if(!beast || GLOB.fortress.title < MEGABEAST_TITLE)
		return FALSE
	// A far lair takes longer to reach.
	return GLOB.fortress.fortress_age() >= earliest_start + beast["distance"] * 2 MINUTES

/datum/round_event/megabeast_attack
	announceWhen = 1
	var/list/lair
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast

/datum/round_event/megabeast_attack/setup()
	lair = fortress_megabeast()

/datum/round_event/megabeast_attack/start()
	if(!lair)
		came_to_nothing()
		return
	var/obj/landmark = length(GLOB.start_landmarks_map_edge) ? pick(GLOB.start_landmarks_map_edge) : null
	var/turf/arrival = get_turf(landmark)
	if(!arrival)
		came_to_nothing()
		return
	beast = megabeast_arrive(lair, arrival)
	beast.AddComponent(/datum/component/siege_march)
	announce_to_ghosts(beast)

/datum/round_event/megabeast_attack/announce(fake)
	if(!beast)
		return
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD)
			to_chat(H, span_userdanger("[beast.name] has come from [lair["name"]]!"))

/// Makes a lair's beast at a place. Returns the beast.
/proc/megabeast_arrive(list/lair, turf/arrival)
	var/path = megabeast_path(lair["kind"])
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast = new path(arrival)
	beast.set_beast(lair["beast"])
	GLOB.fortress.add_chronicle("[beast.name] came from [lair["name"]].")
	ps13_notify_fortress_members("megabeast", "[beast.name] arrived from [lair["name"]]!")
	log_game("Megabeast [beast.name] arrived from [lair["name"]].")
	return beast

#undef MEGABEAST_TITLE
#undef BEAST_UP
#undef BEAST_WATCHING
#undef BEAST_ASLEEP
#undef BEAST_SIGHT
#undef BEAST_HEARING
#undef BEAST_REACH
#undef BEAST_PATIENCE
#undef BEAST_CROUCH
#undef TITAN_FLING

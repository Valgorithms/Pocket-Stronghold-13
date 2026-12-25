// Megabeasts (Fortress Mode), after Dwarf Fortress's dragons, hydras, rocs and
// bronze colossi. Each one is a named beast with a lair on the world map
// (megabeast_lairs.dm); a fortress with a lair in raid range gets it in its
// "neighbours" list. Once the fortress is a village, the nearest living beast comes
// for it, once a round at most, sooner when its lair is near.
//
// - Dragon: breathes fire on whatever it bites.
// - Hydra: seven heads strike at once, and its wounds close while it lives.
// - Roc: fast, and its blows throw dwarves to the ground.
// - Bronze colossus: slow and very hard to bring down.
//
// A beast that is killed stays dead: the fortress saves it, the chronicle names who
// killed it, every dwarf takes heart, and relations.json tells the lobby, which marks
// the lair slain on the world map for every fortress.

#define MEGABEAST_TITLE FORTRESS_TITLE_VILLAGE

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
	. = ..()
	GLOB.fortress.beast_slain(beast_name || name, slayer)

/// What a bite does besides its damage.
/mob/living/simple_animal/hostile/cave_dragon/megabeast/proc/strike_effect(mob/living/victim)
	return

/mob/living/simple_animal/hostile/cave_dragon/megabeast/AttackingTarget(atom/attacked_target)
	. = ..()
	if(. && isliving(target) && target != src)
		strike_effect(target)

// Art: the dragon is the cave dragon, tinted. tools/sprites/create_megabeasts.py draws the rest.

/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon
	desc = "A great scaled wyrm. Smoke curls from its jaws."
	kind = "dragon"
	color = "#ff8060"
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
	icon = 'dwarfs/icons/mob/megabeasts.dmi'
	icon_state = "hydra"
	icon_living = "hydra"
	icon_dead = "hydra_dead"
	base_pixel_x = -56
	pixel_x = -56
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
	icon = 'dwarfs/icons/mob/megabeasts.dmi'
	icon_state = "roc"
	icon_living = "roc"
	icon_dead = "roc_dead"
	base_pixel_x = -56
	pixel_x = -56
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

// ---- the attack -----------------------------------------------------------------

/datum/round_event_control/megabeast_attack
	name = "Megabeast Attack"
	typepath = /datum/round_event/megabeast_attack
	weight = 6
	max_occurrences = 1
	earliest_start = 50 MINUTES
	min_players = 1

/datum/round_event_control/megabeast_attack/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	var/list/beast = fortress_megabeast()
	if(!beast || GLOB.fortress.title < MEGABEAST_TITLE)
		return FALSE
	// A far lair takes longer to reach.
	return world.time >= earliest_start + beast["distance"] * 2 MINUTES

/datum/round_event/megabeast_attack
	announceWhen = 1
	var/list/lair
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast

/datum/round_event/megabeast_attack/setup()
	lair = fortress_megabeast()

/datum/round_event/megabeast_attack/start()
	if(!lair)
		return
	var/obj/landmark = length(GLOB.start_landmarks_map_edge) ? pick(GLOB.start_landmarks_map_edge) : null
	var/turf/arrival = get_turf(landmark)
	if(!arrival)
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

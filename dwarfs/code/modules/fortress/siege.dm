// Sieges (Fortress Mode), after Dwarf Fortress.
//
// Every attack on the fortress (goblin raids and sieges, war sieges) is tracked on
// GLOB.fortress.siege while it lasts:
//
// - No caravan arrives while the fortress is under attack; it comes once the attack is over.
// - Once half the attackers have fallen, or after SIEGE_RETREAT_TIME, the rest retreat
//   to the map edge and leave. The chronicle records how it ended and every dwarf is
//   relieved.
// - Goblin sieges (town and up) bring siege trolls that break through walls.
// - A trade partner the fortress is at war with (foreign_trade.dm) marches on it once a
//   year once it is a village: humans in iron, elves in wood.
// - Armies bring crews with planks, battering rams and catapults along for a fortress that is shut
//   (siege_train.dm). What they leave behind is the fortress's.

#define SIEGE_RETREAT_TIME (20 MINUTES)
#define SIEGE_LEAVE_TIME (2 MINUTES)

/datum/fortress_siege
	var/civ
	var/race
	/// Weak references to the attackers.
	var/list/attackers = list()
	var/start_count = 0
	var/started = 0
	var/retreat_at = 0
	var/siege = FALSE

/// The attackers still alive and here.
/datum/fortress_siege/proc/living()
	. = list()
	for(var/datum/weakref/ref as anything in attackers)
		var/mob/living/L = ref.resolve()
		if(L && !QDELETED(L) && L.stat != DEAD)
			. += L

/datum/fortress_state
	var/datum/fortress_siege/siege

/// An attack on the fortress begins. Siege is TRUE for a siege rather than a raid.
/datum/fortress_state/proc/start_siege(civ, race, list/mobs, is_siege = FALSE)
	var/was_active = !isnull(siege)
	if(!siege)
		siege = new
		siege.civ = civ
		siege.race = race
		siege.started = world.time
	siege.siege = siege.siege || is_siege
	for(var/mob/living/L as anything in mobs)
		siege.attackers += WEAKREF(L)
		L.in_siege = siege
	siege.start_count += length(mobs)
	if(!was_active)
		var/what = siege.siege ? "siege" : "raid"
		ps13_notify_fortress_members("siege", "A [race] [what][civ ? " from [civ]" : ""] has arrived!")
	return siege

/// Every half minute: retreats and ends the current attack.
/datum/fortress_state/proc/check_siege()
	if(!siege)
		return
	var/list/alive = siege.living()
	if(!length(alive))
		end_siege("broken")
		return
	if(siege.retreat_at)
		if(world.time >= siege.retreat_at + SIEGE_LEAVE_TIME)
			for(var/mob/living/L as anything in alive)
				if(L.client)
					to_chat(L, span_notice("You leave the fortress behind."))
				qdel(L)
			end_siege("retreated")
		return
	if((length(alive) * 2 <= siege.start_count && length(alive) < siege.start_count) || world.time >= siege.started + SIEGE_RETREAT_TIME)
		siege_retreat(alive)

/datum/fortress_state/proc/siege_retreat(list/alive)
	siege.retreat_at = world.time
	siege.disband_crews()
	tell_dwarves(span_boldnotice("The [siege.race] attackers[siege.civ ? " of [siege.civ]" : ""] are retreating!"))
	var/obj/landmark = length(GLOB.start_landmarks_map_edge) ? pick(GLOB.start_landmarks_map_edge) : null
	for(var/mob/living/L as anything in alive)
		if(L.client)
			to_chat(L, span_userdanger("Your side has lost. Fall back to the edge of the map."))
			continue
		QDEL_NULL(L.ai_controller)
		if(istype(L, /mob/living/simple_animal/hostile))
			var/mob/living/simple_animal/hostile/beast = L
			beast.LoseTarget()
		qdel(L.GetComponent(/datum/component/siege_march))
		if(landmark)
			L.AddComponent(/datum/component/siege_march, get_turf(landmark))

/datum/fortress_state/proc/end_siege(how)
	var/what = siege.siege ? "siege" : "raid"
	var/text = how == "broken" ? "The [siege.race] [what] was broken." : "The [siege.race] [what] was driven off."
	add_chronicle(text)
	tell_dwarves(span_boldnotice(text))
	give_fortress_relief("siege_over", /datum/mood_event/siege_over)
	var/list/left = siege.engines_left()
	if(length(left))
		text = "They left [english_list(left)] behind."
		add_chronicle(text)
		tell_dwarves(span_notice(text))
	QDEL_NULL(siege)

/datum/mood_event/siege_over
	description = span_nicegreen("We drove off the attackers!\n")
	mood_change = 4
	timeout = 15 MINUTES

// ---- siege trolls ----------------------------------------------------------------

/mob/living/simple_animal/hostile/troll/siege
	name = "siege troll"
	desc = "A troll in goblin war paint, driven ahead of the siege to break down walls."
	faction = list("goblin")
	environment_smash = ENVIRONMENT_SMASH_STRUCTURES | ENVIRONMENT_SMASH_WALLS

// ---- war sieges -------------------------------------------------------------------

/// The nearest trade partner the fortress is at war with, or null.
/proc/fortress_war_enemy()
	for(var/list/trader in fortress_traders())
		if(trader["civ"] in GLOB.fortress.civ_wars)
			return trader
	return null

/datum/round_event_control/war_siege
	name = "War Siege"
	typepath = /datum/round_event/war_siege
	weight = 6
	max_occurrences = INFINITY
	earliest_start = 30 MINUTES
	delay = CARAVAN_YEAR_MINUTES MINUTES
	min_players = 1

/datum/round_event_control/war_siege/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	return fortress_war_enemy() && fort.title >= FORTRESS_TITLE_VILLAGE && !fort.siege && !fort.is_winter()

/datum/round_event/war_siege
	announceWhen = 1
	var/list/enemy
	var/count = 0

/datum/round_event/war_siege/setup()
	enemy = fortress_war_enemy()
	count = 4 + GLOB.fortress.title * 2 + fortress_neighbour_bonus(enemy)

/datum/round_event/war_siege/announce(fake)
	if(enemy)
		tell_dwarves(span_userdanger("An army of [enemy["civ"]] is marching on the fortress!"))

/datum/round_event/war_siege/start()
	if(!enemy)
		return
	var/list/soldiers = spawn_war_siege(enemy, count)
	if(length(soldiers))
		announce_to_ghosts(soldiers[1])

/// Spawns an army of civ trader at the map edge. Returns the soldiers.
/proc/spawn_war_siege(list/trader, count)
	. = list()
	var/obj/landmark = length(GLOB.start_landmarks_map_edge) ? pick(GLOB.start_landmarks_map_edge) : null
	var/turf/arrival = get_turf(landmark)
	if(!arrival)
		return
	var/list/spots = list()
	for(var/turf/T in range(5, arrival))
		if(!isclosedturf(T) && !T.is_blocked_turf())
			spots += T
	if(!length(spots))
		spots += arrival
	var/race_label = trader["race"] == "elf" ? "elven" : (trader["race"] == "dwarf" ? "dwarven" : "human")
	for(var/n in 1 to count)
		. += make_war_soldier(trader, n == 1, pick(spots))
	var/datum/fortress_siege/siege = GLOB.fortress.start_siege(trader["civ"], race_label, ., TRUE)
	. += siege.bring_train(siege_train(GLOB.fortress.title, GLOB.fortress.calendar_season(), race_label), spots, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(make_war_soldier), trader, FALSE))
	for(var/mob/living/soldier as anything in .)
		var/datum/ai_controller/goblin/controller = soldier.ai_controller
		for(var/mob/living/other as anything in . - soldier)
			controller.add_teammate(other)
	GLOB.fortress.add_chronicle("An army of [length(.)] came from [trader["civ"]].")
	log_game("War siege of [length(.)] from [trader["civ"]].")

/// One soldier of trader's army, or its captain, on T.
/proc/make_war_soldier(list/trader, captain, turf/T)
	var/elf = trader["race"] == "elf"
	var/dwarf = trader["race"] == "dwarf"
	var/mob/living/carbon/human/soldier = new(T)
	soldier.set_species(elf ? /datum/species/elf : (dwarf ? /datum/species/dwarf : /datum/species/human))
	if(elf)
		soldier.dna.species.suit_looks(soldier)
		soldier.real_name = soldier.dna.species.random_name(soldier.gender, TRUE)
	if(captain)
		soldier.equipOutfit(elf ? /datum/outfit/war_captain/elf : /datum/outfit/war_captain)
	else
		soldier.equipOutfit(elf ? /datum/outfit/war_soldier/elf : /datum/outfit/war_soldier)
	if(elf || dwarf)
		soldier.real_name = "[elf ? "elven" : "dwarven"] [captain ? "captain" : "warrior"] [soldier.real_name]"
		soldier.name = soldier.real_name
	var/faction_name = "war_[trader["civ"]]"
	soldier.faction |= faction_name
	soldier.a_intent = INTENT_HARM
	var/datum/ai_controller/goblin/controller = new(soldier)
	controller.ally_faction = faction_name
	soldier.ai_controller = controller
	return soldier

/datum/outfit/war_soldier
	name = "War Soldier"
	skills = list(/datum/skill/melee/martial=3, /datum/skill/melee/spear=4)
	uniform = /obj/item/clothing/under/tunic/random
	r_hand = /obj/item/spear
	r_hand_grade = 2
	r_hand_materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/iron)
	head = /obj/item/clothing/head/leather_helmet
	head_grade = 2
	shoes = /obj/item/clothing/shoes/leather_boots
	shoes_grade = 2

/datum/outfit/war_soldier/elf
	name = "Elven Warrior"
	r_hand_materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/wood/towercap/treated)
	r_hand_grade = 3

/datum/outfit/war_captain
	name = "War Captain"
	skills = list(/datum/skill/melee/martial=5, /datum/skill/melee/sword=5)
	uniform = /obj/item/clothing/under/chainmail
	uniform_grade = 3
	uniform_materials = /datum/material/iron
	r_hand = /obj/item/sword
	r_hand_grade = 3
	r_hand_materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/iron)
	head = /obj/item/clothing/head/leather_helmet
	head_grade = 3
	shoes = /obj/item/clothing/shoes/leather_boots
	shoes_grade = 3

/datum/outfit/war_captain/elf
	name = "Elven Captain"
	uniform = /obj/item/clothing/under/loincloth
	uniform_materials = null
	r_hand = /obj/item/spear
	r_hand_grade = 4
	skills = list(/datum/skill/melee/martial=5, /datum/skill/melee/spear=5)
	r_hand_materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/wood/towercap/treated)

#undef SIEGE_RETREAT_TIME
#undef SIEGE_LEAVE_TIME

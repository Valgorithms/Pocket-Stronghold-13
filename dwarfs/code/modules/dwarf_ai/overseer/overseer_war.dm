// War, while no player commands (Fortress Mode): the overseer has the commander raise squads, sees that
// they get arms and armour, has them train in the barracks, and calls them to arms when raiders or a great
// beast come. Squads that a player raised are left alone.

/// Dwarves for every soldier.
#define OVERSEER_SOLDIER_SHARE 3
/// A squad trains this long out of every so long.
#define OVERSEER_TRAIN_TIME (8 MINUTES)
#define OVERSEER_TRAIN_EVERY (24 MINUTES)
/// Too few with weapons in hand do not go out to meet anybody: they guard the stairs.
#define OVERSEER_FEWEST 3

/datum/overseer
	/// The ids of the squads it had raised.
	var/list/own_squads = list()

/// The unplayed dwarf who commands the squads, or null when a player does.
/datum/overseer/proc/commander()
	RETURN_TYPE(/mob/living/carbon/human)
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/holder = fort.position_holder(FORTRESS_POSITION_COMMANDER)
	if(holder && !fortress_position_is_npc(holder))
		return null
	if(istype(holder) && holder.stat == CONSCIOUS && dwarf_ai_running(holder))
		return holder
	return leader()

/// What soldiers wear, and what they fight with: path = name.
/proc/overseer_armour()
	var/static/list/armour = list(
		/obj/item/clothing/suit/light_plate = "chest plate",
		/obj/item/clothing/head/light_plate = "plate helmet",
		/obj/item/clothing/gloves/plate_gloves = "pair of plate gloves",
		/obj/item/clothing/shoes/plate_boots = "pair of plate boots")
	return armour

/datum/overseer/proc/soldiers()
	. = list()
	for(var/id in own_squads)
		var/datum/squad/S = GLOB.fortress.squads[id]
		for(var/key in S?.members)
			var/mob/living/carbon/human/H = GLOB.fortress.dwarf_by_key(key)
			if(H && H.stat != DEAD)
				. += H

/// Arms and armour for every soldier: path = list(name, how many).
/datum/overseer/proc/arms_wanted()
	. = list()
	var/count = length(soldiers())
	if(!count)
		return
	.[/obj/item/battleaxe] = list("battle axe", count)
	var/list/armour = overseer_armour()
	for(var/path in armour)
		.[path] = list(armour[path], count)

/// What attacks the fortress and is here, nearest the stairs, or null.
/datum/overseer/proc/enemy_here()
	RETURN_TYPE(/mob/living)
	var/list/enemies = list()
	if(fortress_under_attack())
		enemies += GLOB.fortress.siege.living()
	for(var/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast in GLOB.mob_living_list)
		if(beast.stat != DEAD && beast.z == z0)
			enemies += beast
	var/turf/centre = locate(x0, y0, z0)
	var/best = INFINITY
	for(var/mob/living/L as anything in enemies)
		if(L.z == z0 && get_dist(L, centre) < best)
			best = get_dist(L, centre)
			. = L

/// Every round: raises and fills the squads, and gives them their orders.
/datum/overseer/proc/muster()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/commander = commander()
	if(!commander)
		return
	var/hands = 0
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && !H.is_child() && dwarf_ai_running(H))
			hands++
	for(var/id in own_squads.Copy())
		if(!fort.squads[id])
			own_squads -= id
	if(!count_rooms("barracks") && !length(own_squads))
		return
	var/short = round(hands / OVERSEER_SOLDIER_SHARE) - length(soldiers())
	while(short > 0)
		var/datum/squad/S = squad_with_room(commander)
		if(!S)
			break
		var/mob/living/carbon/human/recruit = best_recruit()
		if(!recruit || !fort.add_squad_member(commander, S, recruit))
			break
		if(!S.captain_key)
			fort.set_squad_captain(commander, S, fortress_member_key(recruit))
		short--
	give_orders(commander)

/// One of its squads with a free place, or a new one, or null.
/datum/overseer/proc/squad_with_room(mob/living/carbon/human/commander)
	RETURN_TYPE(/datum/squad)
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/id in own_squads)
		var/datum/squad/S = fort.squads[id]
		if(length(S.members) < SQUAD_MAX_MEMBERS)
			return S
	if(length(fort.squads) >= fort.max_squads())
		return null
	var/static/list/names = list("The Stone Guard", "The Iron Beards", "The Deep Watch", "The Gate Wardens", "The Hammer Hands")
	var/datum/squad/S = fort.create_squad(commander, names[length(own_squads) % length(names) + 1])
	if(!S)
		return null
	for(var/path in overseer_armour())
		S.uniform += path
	own_squads += S.id
	return S

/// The unplayed dwarf best with a weapon who is in no squad, or null. Farmers and smiths are spared.
/datum/overseer/proc/best_recruit()
	RETURN_TYPE(/mob/living/carbon/human)
	var/datum/fortress_state/fort = GLOB.fortress
	var/best = -INFINITY
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != CONSCIOUS || H.is_child() || !dwarf_ai_running(H) || fort.squad_of(H) || H.health < H.maxHealth * 0.8)
			continue
		var/fit = H.get_skill_level(/datum/skill/melee) * 2
		if(H.fortress_profession in list("Farmer", "Blacksmith", "Cook"))
			fit -= 3
		if(fit > best)
			best = fit
			. = H

/datum/overseer/proc/give_orders(mob/living/carbon/human/commander)
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/enemy = enemy_here()
	var/armed = 0
	for(var/mob/living/carbon/human/H as anything in soldiers())
		if(H.stat == CONSCIOUS && dwarf_ai_weapon(H))
			armed++
	var/number = 0
	for(var/id in own_squads)
		var/datum/squad/S = fort.squads[id]
		number++
		if(S.order == SQUAD_ORDER_MISSION)
			continue
		if(enemy)
			var/meet = armed >= OVERSEER_FEWEST && get_dist(enemy, locate(x0, y0, z0)) <= DWARF_AI_PATH_RANGE
			if(S.order != SQUAD_ORDER_ARMS)
				fort.order_squad(commander, S, SQUAD_ORDER_ARMS)
			if(S.order == SQUAD_ORDER_ARMS)
				S.order_spot = meet ? list(enemy.x, enemy.y, enemy.z) : list(x0, y0, z0)
				S.order_storey = meet ? storey_of(enemy) : -1
				for(var/key in S.members)
					var/mob/living/M = fort.dwarf_by_key(key)
					if(M)
						fort.update_order_alert(M, S)
			continue
		// The squads take turns, so that the work goes on.
		var/drill = count_done("barracks") && (world.time + number * OVERSEER_TRAIN_TIME) % OVERSEER_TRAIN_EVERY < OVERSEER_TRAIN_TIME && stocks["food"] >= fort.population() * 2
		if(drill && S.order != SQUAD_ORDER_TRAIN)
			fort.order_squad(commander, S, SQUAD_ORDER_TRAIN)
		else if(!drill && S.order != SQUAD_ORDER_NONE)
			fort.order_squad(commander, S, SQUAD_ORDER_NONE)

#undef OVERSEER_SOLDIER_SHARE
#undef OVERSEER_TRAIN_TIME
#undef OVERSEER_TRAIN_EVERY
#undef OVERSEER_FEWEST

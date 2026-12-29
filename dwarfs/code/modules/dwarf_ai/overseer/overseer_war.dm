// War, while no player commands (Fortress Mode): the overseer has the commander raise squads, sees that
// they get arms and armour, has them train in the barracks, and calls them to arms when raiders or a great
// beast come. Squads that a player raised are left alone.

/// Dwarves for every soldier. Between fights and drills they work like the others.
#define OVERSEER_SOLDIER_SHARE 2
/// The share of them all who fight when a great beast is here.
#define OVERSEER_LEVY 0.75
/// A squad trains this long out of every so long.
#define OVERSEER_TRAIN_TIME (8 MINUTES)
#define OVERSEER_TRAIN_EVERY (24 MINUTES)
/// Too few with weapons in hand do not go out to meet anybody: they guard the stairs.
#define OVERSEER_FEWEST 3
/// They go out together once this share of those who can fight stands at the stairs, so near.
#define OVERSEER_GATHERED 0.7
#define OVERSEER_GATHER_RANGE 8
/// They let an enemy come this near the stairs before they all go for it at once, but wait no longer than this. One by
/// one they would be no match for a great beast.
#define OVERSEER_STRIKE 11
/// While they are at it, they stay at it as long as it is no further off than this.
#define OVERSEER_REACH 25
/// With so many traps ready they wait below, behind them.
#define OVERSEER_TRAPS_HOLD 2
/// Below this share of health they leave a fight they are in.
#define OVERSEER_SPENT 0.2
#define OVERSEER_PATIENCE (4 MINUTES)
/// With an enemy this near the stairs, who doesn't fight goes below and stays there.
#define OVERSEER_ALARM_RANGE 70
/// How often it looks at a fight.
#define OVERSEER_WAR_TICK (4 SECONDS)
/// How long the squads stay under arms when a player asks for them.
#define OVERSEER_RALLY_TIME (6 MINUTES)

/datum/overseer
	/// The ids of the squads it had raised.
	var/list/own_squads = list()
	/// Until when a player wants the squads under arms, and where: list(x, y, z, storey).
	var/tmp/rally_until = 0
	var/tmp/list/rally_at
	/// Weak reference to that player.
	var/tmp/datum/weakref/rally_by
	/// TRUE while the squads are out to meet an enemy.
	var/tmp/striking = FALSE
	/// Since when an enemy is here, or 0.
	var/tmp/enemy_since = 0
	/// TRUE while an enemy is so near that who doesn't fight stays below.
	var/tmp/alarm = FALSE
	/// TRUE while the next look at a fight is due.
	var/tmp/war_ticking = FALSE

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
	.[/obj/item/battleaxe] = list("battle axe", count + trap_weapons_wanted())
	var/list/armour = overseer_armour()
	for(var/path in armour)
		.[path] = list(armour[path], count)

/// What attacks the fortress and is here, nearest the stairs, or null.
/datum/overseer/proc/enemy_here()
	RETURN_TYPE(/mob/living)
	var/list/enemies = list()
	var/turf/centre = locate(x0, y0, z0)
	if(fortress_under_attack())
		enemies += GLOB.fortress.siege.living()
	for(var/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast in GLOB.mob_living_list)
		// One that roams the far side of the land is left alone until it comes near.
		if(!QDELETED(beast) && beast.stat != DEAD && beast.z == z0 && get_dist(beast, centre) <= OVERSEER_ALARM_RANGE)
			enemies += beast
	// A beast of the caves that got into the rooms.
	for(var/mob/living/simple_animal/hostile/beast in GLOB.mob_living_list)
		if(beast.stat == CONSCIOUS && beast.z == z0 && storey_of(beast) < 0 && !beast.lurking && !("neutral" in beast.faction) && storey_dug(beast.loc, storey_of(beast)) && in_rooms(beast))
			enemies |= beast
	var/best = INFINITY
	for(var/mob/living/L as anything in enemies)
		if(L.z == z0 && get_dist(L, centre) < best)
			best = get_dist(L, centre)
			. = L

/// TRUE for a beast of the caves, other than the great ones: picks and hammers do against it.
/datum/overseer/proc/is_cave_beast(mob/living/enemy)
	return istype(enemy, /mob/living/simple_animal/hostile) && storey_of(enemy) < 0 && !istype(enemy, /mob/living/simple_animal/hostile/cave_dragon/megabeast)

/// The room of the overseer's that A is in, or null.
/datum/overseer/proc/room_at(atom/A)
	RETURN_TYPE(/datum/overseer_room)
	var/along = (A.x - x0) * way
	var/up = A.y - y0
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.storey != storey_of(A))
			continue
		var/list/box = slot_box(room.slot)
		if(along >= box[1] && along <= box[2] && up >= box[3] && up <= box[4])
			return room
	return null

/// TRUE when A is in a room of the overseer's or in a corridor between them.
/datum/overseer/proc/in_rooms(atom/A)
	var/along = (A.x - x0) * way
	var/up = A.y - y0
	for(var/datum/overseer_room/room as anything in rooms)
		if(room.storey != storey_of(A))
			continue
		var/list/box = slot_box(room.slot)
		if(up >= -1 && up <= 1 ? along >= min(0, box[1]) && along <= max(0, box[2]) : along >= box[1] && along <= box[2] && up >= box[3] && up <= box[4])
			return TRUE
	return FALSE

/// Who gives the squads the orders speaker asks for: a commander gives their own, and while no player leads or commands, the unplayed commander listens to anybody of the fortress. Null when speaker has no say.
/datum/overseer/proc/orders_for(mob/living/carbon/human/speaker)
	RETURN_TYPE(/mob/living/carbon/human)
	if(GLOB.fortress.is_commander(speaker))
		return speaker
	return GLOB.fortress.leader_alive() ? null : commander()

/// A player calls the squads to where they stand, through Ada. Returns what Ada says.
/datum/overseer/proc/rally(mob/living/carbon/human/speaker)
	var/mob/living/carbon/human/orders = orders_for(speaker)
	if(!orders)
		return "The squads listen to the commander alone."
	var/turf/here = get_turf(speaker)
	rally_until = world.time + OVERSEER_RALLY_TIME
	rally_by = WEAKREF(orders)
	rally_at = list(here.x, here.y, here.z, storey_of(speaker))
	muster(orders)
	var/count = length(soldiers())
	return count ? "To arms! [count] [count == 1 ? "comes" : "come"] to you." : "We have nobody who could fight."

/datum/overseer/proc/stand_down(mob/living/carbon/human/speaker)
	var/mob/living/carbon/human/orders = orders_for(speaker)
	if(!orders)
		return "The squads listen to the commander alone."
	rally_until = 0
	stand_all_down(orders)
	return "The squads go back to their work."

/datum/overseer/proc/stand_all_down(mob/living/carbon/human/speaker)
	rally_by = null
	for(var/id in own_squads)
		var/datum/squad/S = GLOB.fortress.squads[id]
		if(S && S.order != SQUAD_ORDER_NONE)
			GLOB.fortress.order_squad(speaker, S, SQUAD_ORDER_NONE)

/// Every round: raises and fills the squads, and gives them their orders.
/datum/overseer/proc/muster(mob/living/carbon/human/commander = commander())
	var/datum/fortress_state/fort = GLOB.fortress
	if(rally_by && world.time >= rally_until)
		stand_all_down(rally_by.resolve() || commander)
	look_out(commander)
	if(!commander)
		return
	var/hands = 0
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD && !H.is_child() && dwarf_ai_running(H))
			hands++
	for(var/id in own_squads.Copy())
		if(!fort.squads[id])
			own_squads -= id
	var/mob/living/enemy = enemy_here()
	// A troll among the rooms is everybody's business, with a barracks or without: people would flee from it until they starve.
	var/den = is_cave_beast(enemy)
	if(!count_rooms("barracks") && !length(own_squads) && world.time >= rally_until && !den)
		return
	var/great = den || istype(enemy, /mob/living/simple_animal/hostile/cave_dragon/megabeast)
	var/short = round(great ? hands * OVERSEER_LEVY : hands / OVERSEER_SOLDIER_SHARE) - length(soldiers())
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
		if(dwarf_ai_club(H))
			fit += 2
		if(fit > best)
			best = fit
			. = H

/// Looks at the fight again every few seconds while there is one.
/datum/overseer/proc/watch_fight()
	war_ticking = FALSE
	if(GLOB.fortress?.overseer != src)
		return
	var/mob/living/carbon/human/commander = commander()
	if(enabled && commander && length(own_squads))
		give_orders(commander)
	else
		look_out(commander)

/// Raises the alarm while an enemy is near, and ends it. A player who commands decides that for themselves.
/datum/overseer/proc/look_out(mob/living/carbon/human/commander, mob/living/enemy = enemy_here())
	// A cave beast in the tunnels is for whoever is there. The others would only run into it.
	if(enemy && storey_of(enemy) < 0 && !fortress_under_attack() && !istype(enemy, /mob/living/simple_animal/hostile/cave_dragon/megabeast))
		alarm = FALSE
		return
	alarm = enabled && commander && enemy && get_dist(enemy, locate(x0, y0, z0)) <= OVERSEER_ALARM_RANGE

/// Whether the squads go out to enemy now: together or not at all.
/datum/overseer/proc/goes_out(mob/living/enemy)
	var/turf/stairs = locate(x0, y0, z0)
	var/fit = 0
	var/gathered = 0
	var/least = striking ? (enemy.health <= SQUAD_LAST_BLOWS ? SQUAD_LAST_HEALTH : OVERSEER_SPENT) : 0.6
	var/den = is_cave_beast(enemy)
	var/strength = 0
	for(var/mob/living/carbon/human/H as anything in soldiers())
		if(H.stat != CONSCIOUS || H.health < H.maxHealth * least || (!striking && !den && !dwarf_ai_weapon(H)))
			continue
		fit++
		strength += dwarf_ai_strength(H)
		if((storey_of(H) in list(0, -1)) && get_dist(H, stairs) <= OVERSEER_GATHER_RANGE)
			gathered++
	// Few are left, but so is little of the beast: running now would lose it all.
	if(fit < (striking && enemy.health <= SQUAD_LAST_BLOWS ? 1 : OVERSEER_FEWEST))
		return FALSE
	// It is in among them, or they are all here and it is near.
	var/distance = get_dist(enemy, stairs)
	// Behind their traps they wait for it to come down, where the grass can't burn under them.
	if(!striking && holds_below() && !storey_of(enemy) && world.time <= enemy_since + OVERSEER_PATIENCE)
		return FALSE
	var/together = gathered >= max(fit * OVERSEER_GATHERED, OVERSEER_FEWEST)
	// It sits in a room, however far along the corridor. Nobody waits for it to come, only for each other to fetch a pick.
	if(den)
		return striking || (together && (strength >= enemy.health || world.time > enemy_since + OVERSEER_PATIENCE))
	if(world.time > enemy_since + OVERSEER_PATIENCE)
		return striking || together
	return distance <= (striking ? OVERSEER_REACH : together ? OVERSEER_STRIKE : OVERSEER_GATHER_RANGE)

/// Whether they have traps enough at the foot of the stairs to wait behind them.
/datum/overseer/proc/holds_below()
	return traps_ready() >= OVERSEER_TRAPS_HOLD

/// Whether enough of them can fight to wait for an enemy above, where all of them can get at it.
/datum/overseer/proc/holds_above()
	var/fit = 0
	for(var/mob/living/carbon/human/H as anything in soldiers())
		if(H.stat == CONSCIOUS && H.health >= H.maxHealth * 0.6 && dwarf_ai_weapon(H))
			fit++
	return fit >= OVERSEER_FEWEST

/datum/overseer/proc/give_orders(mob/living/carbon/human/commander)
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/enemy = enemy_here()
	enemy_since = enemy ? (enemy_since || world.time) : 0
	look_out(commander, enemy)
	striking = enemy && goes_out(enemy)
	if(enemy && !war_ticking)
		war_ticking = TRUE
		addtimer(CALLBACK(src, PROC_REF(watch_fight)), OVERSEER_WAR_TICK)
	var/number = 0
	for(var/id in own_squads)
		var/datum/squad/S = fort.squads[id]
		number++
		if(!S || S.order == SQUAD_ORDER_MISSION)
			continue
		var/list/spot
		if(world.time < rally_until)
			spot = rally_at
		else if(striking)
			if(S.order == SQUAD_ORDER_KILL && S.kill_target?.resolve() == enemy)
				continue
			// Whoever leads them points at it as soon as they see it.
			var/mob/living/carbon/human/captain = fort.dwarf_by_key(S.captain_key)
			var/pointed = FALSE
			for(var/mob/living/carbon/human/H in list(commander, captain))
				if(!pointed && (enemy in fort.squad_targets(H)))
					pointed = fort.order_squad(H, S, SQUAD_ORDER_KILL, enemy)
			if(pointed)
				drop_work(S)
				continue
			spot = list(enemy.x, enemy.y, enemy.z, storey_of(enemy))
		else if(enemy)
			if(is_cave_beast(enemy)) // it is down there: they gather above
				spot = list(x0 + 3 * way, y0 + 1, z0, 0)
			else if(holds_below())
				spot = list(x0 + 4 * way, y0, z0, -1)
			else
				spot = holds_above() ? list(x0 + 3 * way, y0 + 1, z0, 0) : list(x0, y0, z0, -1)
		if(spot)
			send_squad(commander, S, spot)
			continue
		// The squads take turns, so that the work goes on.
		var/drill = count_done("barracks") && (world.time + number * OVERSEER_TRAIN_TIME) % OVERSEER_TRAIN_EVERY < OVERSEER_TRAIN_TIME && stocks["food"] >= fort.population() * 2
		if(drill && S.order != SQUAD_ORDER_TRAIN)
			fort.order_squad(commander, S, SQUAD_ORDER_TRAIN)
		else if(!drill && S.order != SQUAD_ORDER_NONE)
			fort.order_squad(commander, S, SQUAD_ORDER_NONE)

/// Calls S to arms at spot, or moves it there when it is under arms.
/datum/overseer/proc/send_squad(mob/living/carbon/human/commander, datum/squad/S, list/spot)
	var/datum/fortress_state/fort = GLOB.fortress
	if(S.order != SQUAD_ORDER_ARMS)
		if(!fort.order_squad(commander, S, SQUAD_ORDER_ARMS))
			return
		drop_work(S)
	S.order_spot = spot.Copy(1, 4)
	S.order_storey = spot[4]
	for(var/key in S.members)
		var/mob/living/M = fort.dwarf_by_key(key)
		if(M)
			fort.update_order_alert(M, S)

/// Takes the soldiers of S off long work: a step breaks it off.
/datum/overseer/proc/drop_work(datum/squad/S)
	for(var/key in S.members)
		var/mob/living/carbon/human/H = GLOB.fortress.dwarf_by_key(key)
		if(H?.ai_controller && dwarf_ai_running(H) && !H.buckled)
			H.ai_controller.blackboard["dwarf_busy_until"] = 0
			// Who already goes for the enemy goes on.
			if(!(locate(/datum/ai_behavior/dwarf_fight) in H.ai_controller.current_behaviors))
				H.ai_controller.CancelActions()

#undef OVERSEER_SOLDIER_SHARE
#undef OVERSEER_LEVY
#undef OVERSEER_TRAIN_TIME
#undef OVERSEER_TRAIN_EVERY
#undef OVERSEER_FEWEST
#undef OVERSEER_REACH
#undef OVERSEER_STRIKE
#undef OVERSEER_ALARM_RANGE
#undef OVERSEER_PATIENCE
#undef OVERSEER_SPENT
#undef OVERSEER_TRAPS_HOLD
#undef OVERSEER_GATHERED
#undef OVERSEER_GATHER_RANGE
#undef OVERSEER_WAR_TICK
#undef OVERSEER_RALLY_TIME

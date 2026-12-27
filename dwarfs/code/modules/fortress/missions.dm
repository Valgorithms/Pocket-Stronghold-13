// Squad missions (Fortress Mode), after Dwarf Fortress's missions from the world map.
//
// The militia commander sends a squad to a site on the world map, from the Squads window. The
// soldiers gather at the map edge and leave together. From then on they are away: they are kept
// as records (save_dwarf()), do no work and guard nothing until they walk back in, and some may not.
//
// Only soldiers nobody plays or has played go, and nobody who holds a position. A player's dwarf
// is never sent away.
//
// What a squad can be sent for (mission_kinds()):
// - Raid: they creep in and carry off goods. Seen, they fight the watch.
// - Attack: they fight the garrison in the open. A beaten site sends nobody against the fortress
//   until its garrison has recovered.
// - Rescue: they creep in for the dwarves held there.
// - Recover: they creep in for what was stolen from the fortress, or for the site's treasure.
// - Demand tribute: they stand before the gates. Goblins give goods once and keep the peace for
//   a year; a civilization at peace pays every year (tribute.dm).
//
// The way takes MISSION_MINUTES_PER_REGION minutes of play a region each way. Fights are worked
// out blow by blow from each soldier's weapon, skill, armour and wounds, by the same rule for
// both sides (mission_fight()). Whoever falls may die or be taken captive; the wounded come
// home wounded, and the dead come home only if their side won.
//
// Everything here is saved with the fortress, but for a squad still gathering, which stays home.

#define MISSION_GATHERING "gathering"
#define MISSION_OUTBOUND "outbound"
#define MISSION_INBOUND "inbound"

#define MISSION_MINUTES_PER_REGION 1
#define MISSION_LEAST_MINUTES 3
/// Minutes at the site.
#define MISSION_STAY 2
/// How near the gathering spot counts as there.
#define MISSION_GATHER_REACH 3
/// How long the first there wait for the others, and how long a squad tries to get there.
#define MISSION_GATHER_WAIT (45 SECONDS)
#define MISSION_GATHER_GIVE_UP (4 MINUTES)
/// Reports kept for the Squads window.
#define MISSION_REPORTS 5
/// Stolen things the fortress remembers.
#define MISSION_STOLEN_MOST 12
/// Wounds at which a soldier falls.
#define MISSION_FALLS_AT 85
/// Chance that whoever falls is dead.
#define MISSION_DEATH_CHANCE 35
/// Chance that comrades who flee carry a fallen soldier with them.
#define MISSION_CARRY_CHANCE 40
/// Average wounds at which a band breaks off.
#define MISSION_FLEES_AT 60
/// Minutes in which a garrison gets one guard back.
#define MISSION_GUARD_MINUTES 6
/// Below this share of its garrison a site attacks nobody.
#define MISSION_BROKEN 0.34
/// Chance to stay unseen with no skill, and what a level of it and every further soldier change.
#define MISSION_SNEAK_BASE 35
#define MISSION_SNEAK_LEVEL 6
#define MISSION_SNEAK_CROWD 4
#define MISSION_RAID_LOOT 2
#define MISSION_ATTACK_LOOT 4
/// Relations a raid costs that a civilization at peace noticed.
#define MISSION_SEEN_COST 30

/datum/fortress_mission
	var/id
	var/squad_id
	var/squad_name
	var/kind
	/// The site, as mission_sites() gives it.
	var/list/site
	var/state = MISSION_GATHERING
	/// caravan_minutes at which they get where they are going.
	var/due = 0
	/// world.time at which they began to gather, and the first was there (0: nobody yet).
	var/since = 0
	var/reached = 0
	/// Where they left the map: list(x, y, z). They come back there.
	var/list/edge
	/// The soldiers away, each as mission_soldier_record() makes it.
	var/list/party = list()
	/// Captives on their way home with them, as in /datum/fortress_state/var/captives.
	var/list/freed = list()
	/// What they carry: supply id = count, and saved items.
	var/list/supplies = list()
	var/list/goods = list()
	/// A treasure of the site: list("name", "path").
	var/list/treasure
	/// What they will have to tell, and the names of those left dead behind them.
	var/list/report = list()
	var/list/lost = list()

/datum/fortress_state
	/// Mission id to /datum/fortress_mission.
	var/list/missions = list()
	var/next_mission_id = 1
	/// What the last squads told: list(list("title", "lines")), newest first.
	var/list/mission_reports = list()
	/// Site name to what the fortress did to it: list("lost" = guards, "at" = caravan_minutes,
	/// "peace" = caravan_minutes until which it keeps still, "robbed" = its treasure is gone).
	var/list/mission_marks = list()
	/// Things thieves took: list(list("name", "value", "item" = save_atom())).
	var/list/stolen_goods = list()

/// Mission kind = what the window says of it.
/proc/mission_kinds()
	var/static/list/kinds = list(
		"raid" = "Creep in and carry off goods. If they are seen, they fight the watch.",
		"attack" = "Fight the garrison in the open. A beaten site leaves the fortress alone until it has recovered.",
		"rescue" = "Creep in and free the dwarves held there.",
		"recover" = "Creep in for what was stolen from the fortress, or for the site's treasure.",
		"tribute" = "Stand before the gates and demand goods. They give in only to a strong fortress.")
	return kinds

// ---- the sites -----------------------------------------------------------------------------

/// Every site a squad can go to, nearest first within its sort: hostile ones, then peaceful ones.
/datum/fortress_state/proc/mission_sites()
	RETURN_TYPE(/list)
	. = list()
	for(var/list/entry in fortress_neighbours())
		if(entry["race"] in list("goblin", "kobold", "necromancer"))
			. += list(list("name" = entry["name"], "type" = entry["type"], "race" = entry["race"], "civ" = entry["civ"], "distance" = entry["distance"], "hostile" = TRUE))
	for(var/list/entry in fortress_traders())
		. += list(list("name" = entry["nearest"] || entry["civ"], "type" = "settlement", "race" = entry["race"], "civ" = entry["civ"], "distance" = entry["distance"], "population" = entry["population"], "hostile" = FALSE))

/datum/fortress_state/proc/mission_site(name)
	RETURN_TYPE(/list)
	for(var/list/site in mission_sites())
		if(site["name"] == name)
			return site
	return null

/// Guards site has when nothing has happened to it.
/datum/fortress_state/proc/mission_garrison(list/site)
	switch(site["race"])
		if("goblin")
			return 10 + 3 * title
		if("kobold")
			return 6 + title
		if("necromancer")
			return 12 + 2 * title
	return clamp(round((isnum(site["population"]) ? site["population"] : 200) / 12), 6, 30)

/// Guards site has now.
/datum/fortress_state/proc/mission_guards(list/site)
	. = mission_garrison(site)
	var/list/mark = mission_marks[site["name"]]
	if(mark && isnum(mark["lost"]))
		. = clamp(. - max(mark["lost"] - round((caravan_minutes - mark["at"]) / MISSION_GUARD_MINUTES), 0), 0, .)

/// TRUE while the site called name is too weak to attack, or has promised not to.
/datum/fortress_state/proc/mission_site_quiet(list/site)
	var/list/mark = mission_marks[site["name"]]
	if(!mark)
		return FALSE
	if(isnum(mark["peace"]) && caravan_minutes < mark["peace"])
		return TRUE
	return mission_guards(site) < mission_garrison(site) * MISSION_BROKEN

/datum/fortress_state/proc/mission_mark(list/site)
	RETURN_TYPE(/list)
	var/list/mark = mission_marks[site["name"]]
	if(!mark)
		mark = list()
		mission_marks[site["name"]] = mark
	return mark

/// Takes lost guards from site.
/datum/fortress_state/proc/mission_guards_fell(list/site, lost)
	var/now = mission_garrison(site) - mission_guards(site)
	var/list/mark = mission_mark(site)
	mark["lost"] = now + lost
	mark["at"] = caravan_minutes

/// The captives held at site.
/datum/fortress_state/proc/mission_captives(list/site)
	. = list()
	for(var/list/entry as anything in captives)
		if(entry["site"] ? entry["site"] == site["name"] : (site["race"] == "goblin" && site["name"] == mission_first_site("goblin")))
			. += list(entry)

/// The name of the nearest hostile site of race, however quiet it is.
/proc/mission_first_site(race)
	for(var/list/entry in fortress_neighbours())
		if(entry["race"] == race)
			return entry["name"]
	return null

/// The site's own treasure, list("name", "path"), or null once it is taken. The same one every time.
/datum/fortress_state/proc/mission_treasure(list/site)
	RETURN_TYPE(/list)
	if(!(site["race"] in list("goblin", "necromancer")))
		return null
	var/list/mark = mission_marks[site["name"]]
	if(mark && mark["robbed"])
		return null
	var/static/list/things = list(/obj/item/sword, /obj/item/spear, /obj/item/battleaxe, /obj/item/warhammer, /obj/item/clothing/suit/light_plate, /obj/item/clothing/head/light_plate)
	var/static/list/first = list("Dread", "Oath", "Grave", "Storm", "Ember", "Raven", "Winter", "Thorn")
	var/static/list/second = list("bringer", "song", "mark", "keeper", "bane", "light", "whisper", "crown")
	var/hash = hex2num(copytext(md5("[site["name"]]"), 1, 6))
	return list("name" = "[first[hash % length(first) + 1]][second[round(hash / 8) % length(second) + 1]]", "path" = things[round(hash / 64) % length(things) + 1])

/// The stolen things site holds: kobolds steal.
/datum/fortress_state/proc/mission_stolen(list/site)
	return (site["race"] == "kobold" && site["name"] == mission_first_site("kobold")) ? stolen_goods : list()

/// Remembers thing, which a thief got away with. The least worth is forgotten first.
/datum/fortress_state/proc/remember_theft(obj/item/thing)
	if(!SSworld_save.saveable(thing))
		return
	stolen_goods += list(list("name" = "[thing.name]", "value" = fortress_item_value(thing), "item" = SSworld_save.save_atom(thing)))
	if(length(stolen_goods) <= MISSION_STOLEN_MOST)
		return
	var/list/least
	for(var/list/entry as anything in stolen_goods)
		if(!least || entry["value"] < least["value"])
			least = entry
	stolen_goods -= list(least)

/// The kinds of mission that make sense at site.
/datum/fortress_state/proc/mission_kinds_for(list/site)
	. = list("raid", "attack")
	if(length(mission_captives(site)))
		. += "rescue"
	if(length(mission_stolen(site)) || mission_treasure(site))
		. += "recover"
	if(!(site["race"] in list("kobold", "necromancer")))
		. += "tribute"

/// Why a mission of kind can't go to site now, or null.
/datum/fortress_state/proc/mission_refusal(list/site, kind)
	if(!site || !(kind in mission_kinds_for(site)))
		return "There is nothing of the kind to do there."
	if(kind != "tribute")
		return null
	if(!site["hostile"])
		var/refusal = tribute_refusal(fortress_trader(site["civ"]))
		return refusal ? "[site["civ"]] [refusal]." : null
	var/list/mark = mission_marks[site["name"]]
	if(mark && isnum(mark["peace"]) && caravan_minutes < mark["peace"])
		return "[site["name"]] already paid this year."
	return null

/// Minutes of play to site, one way.
/proc/mission_minutes(list/site)
	return max(round(site["distance"] * MISSION_MINUTES_PER_REGION), MISSION_LEAST_MINUTES)

// ---- the soldiers --------------------------------------------------------------------------

/// Why H can't be sent on a mission, or null.
/datum/fortress_state/proc/mission_stays_home(mob/living/carbon/human/H)
	if(!ishuman(H) || H.stat != CONSCIOUS)
		return "not fit to go"
	if(H.key || H.fortress_owner || ps13_discord_mob_played(H))
		return "a player's dwarf"
	if(H.beast_form || H.snatched || H.buckled || !isturf(H.loc))
		return "not free to go"
	if(H.health < H.maxHealth * 0.6)
		return "wounded"
	for(var/id in positions)
		if(holds_position(H, id))
			return "the fortress's [id]"
	return null

/// The members of S that would go.
/datum/fortress_state/proc/mission_soldiers(datum/squad/S)
	. = list()
	for(var/key in S.members)
		var/mob/living/carbon/human/H = dwarf_by_key(key)
		if(H && !mission_stays_home(H))
			. += H

/// How H fights away from home, as a fighter of mission_fight().
/proc/mission_fighter(mob/living/carbon/human/H)
	var/obj/item/weapon = dwarf_ai_weapon(H)
	var/skill = fighting_skill(weapon)
	var/obj/item/gun/bow = dwarf_ai_ranged_weapon(H)
	if(bow && dwarf_ai_ammo_for(H, bow) && ispath(bow.ranged_skill))
		weapon = bow
		skill = bow.ranged_skill
	skill ||= /datum/skill/melee/martial
	var/armour = 0
	for(var/obj/item/bodypart/BP as anything in H.bodyparts)
		armour += H.checkarmor(BP, SHARP)
	return list(
		"name" = H.real_name,
		"skill" = skill,
		"hit" = 45 + 4 * H.get_skill_level(skill),
		"damage" = weapon == bow && bow ? 20 : (weapon ? 6 + weapon.force * 0.7 : 7),
		"armour" = clamp(round(armour / max(length(H.bodyparts), 1)), 0, 70),
		"hurt" = H.getBruteLoss() + H.getFireLoss(),
		"falls_at" = MISSION_FALLS_AT,
		"blows" = 0)

/// H as the party keeps it: a fighter with its saved dwarf.
/datum/fortress_state/proc/mission_soldier_record(mob/living/carbon/human/H)
	. = mission_fighter(H)
	.["key"] = fortress_member_key(H)
	.["armed"] = dwarf_is_armed(H)
	.["ambush"] = H.get_skill_level(/datum/skill/ambush)
	.["record"] = SSworld_save.save_dwarf(H)

/// How many of the fortress's dwarves are away.
/datum/fortress_state/proc/dwarves_away()
	. = 0
	for(var/id in missions)
		var/datum/fortress_mission/M = missions[id]
		. += length(M.party)

/// TRUE while the dwarf with key is on its way with a squad.
/datum/fortress_state/proc/is_away(key)
	for(var/id in missions)
		var/datum/fortress_mission/M = missions[id]
		for(var/list/soldier as anything in M.party)
			if(soldier["key"] == key)
				return TRUE
	return FALSE

/datum/fortress_state/proc/mission_of(datum/squad/S)
	RETURN_TYPE(/datum/fortress_mission)
	for(var/id in missions)
		var/datum/fortress_mission/M = missions[id]
		if(M.squad_id == S?.id)
			return M
	return null

// ---- setting out ---------------------------------------------------------------------------

/// The commander sends squad S to the site called name. Returns the mission, or null.
/datum/fortress_state/proc/send_mission(mob/user, datum/squad/S, name, kind)
	RETURN_TYPE(/datum/fortress_mission)
	if(!S || !is_commander(user))
		return null
	var/list/site = mission_site(name)
	var/refusal = mission_refusal(site, kind)
	if(!refusal && mission_of(S))
		refusal = "[S.name] is on a mission already."
	if(!refusal && !length(mission_soldiers(S)))
		refusal = "Nobody in [S.name] can go. Players' dwarves, the wounded and holders of a position stay home."
	var/turf/spot = refusal ? null : mission_edge(user)
	if(!refusal && !spot)
		refusal = "There is no way out of here."
	if(refusal)
		to_chat(user, span_warning(refusal))
		return null
	var/datum/fortress_mission/M = new
	M.id = "[next_mission_id++]"
	M.squad_id = S.id
	M.squad_name = S.name
	M.kind = kind
	M.site = site
	M.since = world.time
	missions[M.id] = M
	S.order = SQUAD_ORDER_MISSION
	S.order_spot = list(spot.x, spot.y, spot.z)
	M.edge = S.order_spot.Copy()
	S.order_storey = 0
	S.kill_target = null
	refresh_order_alerts(S)
	watch_order(S)
	for(var/key in S.members)
		var/mob/living/member = dwarf_by_key(key)
		if(member)
			to_chat(member, span_boldnotice("[user.real_name] sends [S.name] to [name]. The dwarves nobody plays go; you stay with the fortress."))
	log_game("[key_name(user)] sends [S.name] to [name] ([kind]).")
	return M

/// The way out nearest to user.
/proc/mission_edge(mob/user)
	RETURN_TYPE(/turf)
	var/best = INFINITY
	for(var/obj/landmark as anything in GLOB.start_landmarks_map_edge)
		var/turf/T = get_turf(landmark)
		if(!T || T.z != user.z)
			continue
		var/distance = get_dist(user, T)
		if(distance < best)
			best = distance
			. = T
	. ||= hidden_arrival()
	var/list/spots = . ? fortress_arrival_spots(., 1) : null
	if(length(spots) && !(. in spots))
		. = pick(spots)

/// The squad gathers (squads.dm calls this while the order stands). Leaves once all who can go
/// are there, or the first have waited long enough.
/datum/fortress_state/proc/tick_gathering(datum/squad/S)
	var/datum/fortress_mission/M = mission_of(S)
	var/turf/spot = S.order_turf()
	if(!M || M.state != MISSION_GATHERING || !spot)
		end_squad_order(S, "[S.name] stays home.")
		return
	var/list/going = mission_soldiers(S)
	var/list/there = list()
	for(var/mob/living/H as anything in going)
		if(H.z == spot.z && !storey_of(H) && get_dist(H, spot) <= MISSION_GATHER_REACH)
			there += H
	if(length(there) && !M.reached)
		M.reached = world.time
	if(!length(there) && world.time >= M.since + MISSION_GATHER_GIVE_UP)
		missions -= M.id
		end_squad_order(S, "[S.name] could not set out for [M.site["name"]].")
		var/mob/living/commander = position_holder(FORTRESS_POSITION_COMMANDER)
		if(commander && !(fortress_member_key(commander) in S.members))
			to_chat(commander, span_warning("[S.name] could not set out for [M.site["name"]]."))
		return
	if(length(there) && (length(there) >= length(going) || world.time >= M.reached + MISSION_GATHER_WAIT))
		depart(M, S, there)

/// Soldiers leave for the site.
/datum/fortress_state/proc/depart(datum/fortress_mission/M, datum/squad/S, list/soldiers)
	var/list/names = list()
	for(var/mob/living/carbon/human/H as anything in soldiers)
		H.stop_sparring()
		names += H.real_name
		M.party += list(mission_soldier_record(H))
	for(var/mob/living/carbon/human/H as anything in soldiers)
		H.visible_message(span_notice("[H] sets out."))
		for(var/obj/item/I in H.get_equipped_items(TRUE) + H.held_items)
			qdel(I)
		qdel(H)
	M.state = MISSION_OUTBOUND
	M.due = caravan_minutes + mission_minutes(M.site) + MISSION_STAY
	if(S)
		end_squad_order(S, "[S.name] has set out for [M.site["name"]].")
	var/text = "[english_list(names)] of [M.squad_name] set out for [M.site["name"]] [mission_purpose(M.kind)]."
	add_chronicle(text)
	tell_dwarves(span_boldnotice(text))

/proc/mission_purpose(kind)
	switch(kind)
		if("attack")
			return "to attack it"
		if("rescue")
			return "to free those held there"
		if("recover")
			return "to bring back its treasures"
		if("tribute")
			return "to demand tribute"
	return "to raid it"

/// Every half minute: squads arrive and come home.
/datum/fortress_state/proc/check_missions()
	for(var/id in missions.Copy())
		var/datum/fortress_mission/M = missions[id]
		if(M.state == MISSION_GATHERING)
			var/datum/squad/S = squads[M.squad_id]
			if(S?.order != SQUAD_ORDER_MISSION)
				missions -= id // Stood down or disbanded before they left.
			continue
		if(caravan_minutes < M.due)
			continue
		if(M.state == MISSION_OUTBOUND)
			resolve_mission(M)
			M.state = MISSION_INBOUND
			M.due = caravan_minutes + mission_minutes(M.site)
		else if(mission_returns(M))
			missions -= id

// ---- at the site ---------------------------------------------------------------------------

/// How the guards of a race fight.
/datum/fortress_state/proc/mission_foes(race, count)
	. = list()
	for(var/n in 1 to count)
		var/list/foe
		switch(race)
			if("kobold")
				foe = list("hit" = 35, "damage" = 9, "armour" = 0, "falls_at" = 30)
			if("necromancer")
				foe = list("hit" = 38, "damage" = 13 + title, "armour" = 0, "falls_at" = 60)
			if("goblin")
				foe = list("hit" = 40, "damage" = 13 + title, "armour" = 0, "falls_at" = 50)
			else
				foe = list("hit" = 45, "damage" = 16, "armour" = 15, "falls_at" = 60)
		foe["hurt"] = 0
		foe["blows"] = 0
		. += list(foe)

/// One round of blows of attackers against defenders. Each strikes one of those still up;
/// no more than two attackers get at one defender.
/proc/mission_round(list/attackers, list/defenders)
	var/room = 2 * length(defenders)
	for(var/list/A as anything in attackers)
		if(!length(defenders) || room-- <= 0)
			return
		A["blows"]++
		if(!prob(A["hit"]))
			continue
		var/list/D = pick(defenders)
		D["hurt"] += A["damage"] * rand(70, 130) / 100 * (1 - D["armour"] / 100)
		if(D["hurt"] >= D["falls_at"])
			D["hurt"] = D["falls_at"]
			D["fallen"] = TRUE
			defenders -= list(D)

/// Fights party against foes until one side is beaten. Whoever falls is marked "fallen".
/// Returns TRUE when the party wins; foes keeps those still standing.
/proc/mission_fight(list/party, list/foes)
	var/list/up = party.Copy()
	for(var/round_number in 1 to 40)
		if(!length(foes))
			return TRUE
		var/wounds = 0
		for(var/list/soldier as anything in up)
			wounds += soldier["hurt"]
		if(length(up) * 2 < length(party) || !length(up) || wounds / length(up) > MISSION_FLEES_AT)
			return FALSE
		mission_round(up, foes)
		mission_round(foes, up)
	return !length(foes)

/// How strong a side is, for a guess at who would win.
/proc/mission_might(list/side)
	var/blows = 0
	var/lasts = 0
	for(var/list/fighter as anything in side)
		blows += fighter["hit"] * fighter["damage"]
		lasts += max(fighter["falls_at"] - fighter["hurt"], 1) / (1 - fighter["armour"] / 100)
	return blows * lasts

/// What the window says of count guards of race against a squad of this might.
/// "Weaker" loses about one fight in ten, a match about half of them.
/datum/fortress_state/proc/mission_odds(might, race, count)
	var/ratio = might / max(mission_might(mission_foes(race, count)), 1)
	if(ratio >= 2.5)
		return "far weaker than the squad"
	if(ratio >= 1.6)
		return "weaker than the squad"
	if(ratio >= 0.9)
		return "a match for the squad"
	if(ratio >= 0.4)
		return "stronger than the squad"
	return "far stronger than the squad"

/// The guards a squad that is seen has to fight.
/datum/fortress_state/proc/mission_watch(list/site)
	return CEILING(mission_guards(site) / 4, 1)

/// The guards who come out to meet an attack.
/datum/fortress_state/proc/mission_defenders(list/site)
	return CEILING(mission_guards(site) * 0.6, 1)

/// The chance, in percent, that party creeps in unseen.
/proc/mission_sneak_chance(list/party)
	var/levels = 0
	for(var/list/soldier as anything in party)
		levels += soldier["ambush"] - 1
	return clamp(MISSION_SNEAK_BASE + MISSION_SNEAK_LEVEL * levels / max(length(party), 1) - MISSION_SNEAK_CROWD * (length(party) - 1), 5, 90)

/// The squad does what it came for.
/datum/fortress_state/proc/resolve_mission(datum/fortress_mission/M)
	if(M.kind == "tribute")
		mission_tribute(M)
		return
	var/name = M.site["name"]
	var/at_peace = !M.site["hostile"] && !(M.site["civ"] in civ_wars)
	if(M.kind == "attack")
		if(at_peace)
			declare_war(M.site["civ"])
		if(!mission_battle(M, mission_defenders(M.site)))
			return
		M.report += "They beat the garrison of [name] and took what they could carry."
		mission_free(M)
		mission_recover(M)
		mission_loot(M, MISSION_ATTACK_LOOT)
		return
	var/unseen = prob(mission_sneak_chance(M.party))
	mission_learn(M, /datum/skill/ambush, unseen ? 60 : 35)
	if(unseen)
		M.report += "They crept into [name] and nobody saw them."
	else
		M.report += "The watch of [name] saw them."
		if(at_peace)
			change_civ_relations(M.site["civ"], -MISSION_SEEN_COST)
		if(!mission_battle(M, mission_watch(M.site)))
			return
		M.report += "They beat the watch."
	switch(M.kind)
		if("rescue")
			if(!mission_free(M))
				M.report += "They found nobody to free."
		if("recover")
			if(!mission_recover(M))
				M.report += "They found nothing of worth."
		else
			mission_loot(M, MISSION_RAID_LOOT)

/// The party fights count guards. Returns TRUE when it wins.
/datum/fortress_state/proc/mission_battle(datum/fortress_mission/M, count)
	var/list/foes = mission_foes(M.site["race"], count)
	var/won = count <= 0 || mission_fight(M.party, foes)
	mission_guards_fell(M.site, count - length(foes))
	var/list/dead = list()
	var/list/taken = list()
	var/list/standing = list()
	for(var/list/soldier as anything in M.party)
		if(soldier["blows"])
			mission_learn_one(soldier, soldier["skill"], 8 * soldier["blows"])
			soldier["blows"] = 0
		if(!soldier["fallen"])
			standing += list(soldier)
	for(var/list/soldier as anything in M.party.Copy())
		if(!soldier["fallen"])
			continue
		soldier -= "fallen"
		if(prob(MISSION_DEATH_CHANCE))
			soldier["dead"] = TRUE
			dead += soldier["name"]
			if(!won)
				mission_lost(M, soldier)
			continue
		if(won || (length(standing) && prob(MISSION_CARRY_CHANCE)))
			continue
		// Left behind. Kobolds and the dead take no captives.
		if(M.site["race"] in list("kobold", "necromancer"))
			dead += soldier["name"]
			mission_lost(M, soldier)
			continue
		taken += soldier["name"]
		M.party -= list(soldier)
		captives += list(list("name" = soldier["name"], "since" = caravan_minutes, "record" = mission_dwarf(soldier), "site" = M.site["name"], "race" = M.site["race"]))
	if(!won)
		M.report += "They were beaten and fled."
	if(length(dead))
		M.report += "[english_list(dead)] died[won ? ", and they are bringing the [length(dead) > 1 ? "bodies" : "body"] home" : ""]."
	if(length(taken))
		M.report += "[english_list(taken)] [length(taken) > 1 ? "were" : "was"] taken captive."
	return won

/// A soldier died where nobody can bring the body back from.
/datum/fortress_state/proc/mission_lost(datum/fortress_mission/M, list/soldier)
	M.party -= list(soldier)
	M.lost += soldier["name"]

/// Soldiers who can carry something.
/datum/fortress_mission/proc/carriers()
	. = 0
	for(var/list/soldier as anything in party)
		if(!soldier["dead"] && soldier["hurt"] < MISSION_FALLS_AT)
			.++

/// They take goods, each soldier each of them.
/datum/fortress_state/proc/mission_loot(datum/fortress_mission/M, each)
	var/list/can_take = list()
	switch(M.site["race"])
		if("elf", "human", "dwarf")
			can_take = race_goods(M.site["race"])
		if("goblin")
			can_take = list("copper", "iron", "axe", "knife", "log", "sausage", "bandages")
		if("kobold")
			can_take = list("copper", "knife", "plump_helmet", "log", "bandages")
		if("necromancer")
			can_take = list("copper", "iron", "bandages", "bricks")
	var/count = 0
	for(var/n in 1 to M.carriers() * each)
		var/id = pick(can_take)
		M.supplies[id]++
		count++
	if(count)
		M.report += "They carry [count] goods home."
		if(!M.site["hostile"])
			civ_losses[M.site["civ"]] += count * 10

/// They free the captives at the site. Returns how many.
/datum/fortress_state/proc/mission_free(datum/fortress_mission/M)
	. = 0
	var/list/names = list()
	for(var/list/entry as anything in mission_captives(M.site))
		captives -= list(entry)
		M.freed += list(entry)
		names += entry["name"]
		.++
	if(.)
		M.report += "They freed [english_list(names)]."

/// They take back what was stolen, the dearest first, and the site's treasure. Returns how many things.
/datum/fortress_state/proc/mission_recover(datum/fortress_mission/M)
	. = 0
	var/most = M.carriers()
	var/list/names = list()
	var/list/there = mission_stolen(M.site)
	while(. < most && length(there))
		var/list/best
		for(var/list/entry as anything in there)
			if(!best || entry["value"] > best["value"])
				best = entry
		there -= list(best)
		M.goods += list(best["item"])
		names += best["name"]
		.++
	if(length(names))
		M.report += "They took back [english_list(names)]."
	var/list/found = . < most ? mission_treasure(M.site) : null
	if(found)
		var/list/mark = mission_mark(M.site)
		mark["robbed"] = TRUE
		M.treasure = found
		M.report += "They carry off [found["name"]], the treasure of [M.site["name"]]."
		.++

/// They demand tribute before the gates.
/datum/fortress_state/proc/mission_tribute(datum/fortress_mission/M)
	var/strength = fortress_strength()
	for(var/list/soldier as anything in M.party)
		if(soldier["armed"])
			strength += 20
	if(!M.site["hostile"])
		var/list/trader = fortress_trader(M.site["civ"])
		if(!trader || tribute_refusal(trader))
			M.report += "[M.site["civ"]] would not hear them."
			return
		M.report += answer_tribute(trader, M.squad_name, strength) ? "[M.site["civ"]] gave in and will send tribute every year." : "[M.site["civ"]] refused."
		return
	if(strength >= 40 + 3 * mission_guards(M.site))
		var/list/mark = mission_mark(M.site)
		mark["peace"] = caravan_minutes + CARAVAN_YEAR_MINUTES
		M.report += "[M.site["name"]] gave in. It will leave the fortress alone for a year."
		mission_loot(M, MISSION_ATTACK_LOOT)
		return
	M.report += "[M.site["name"]] laughed at them and set the watch on them."
	if(mission_battle(M, mission_watch(M.site)))
		M.report += "They beat the watch and came away."

/datum/fortress_state/proc/mission_learn(datum/fortress_mission/M, skill, amount)
	for(var/list/soldier as anything in M.party)
		mission_learn_one(soldier, skill, amount)

/// A soldier away from home gains experience in skill.
/proc/mission_learn_one(list/soldier, skill, amount)
	var/list/record = soldier["record"]
	if(!islist(record["skills"]))
		record["skills"] = list()
	var/list/skills = record["skills"]
	var/list/known = skills["[skill]"]
	if(!islist(known))
		known = list("experience" = 0)
		skills["[skill]"] = known
	known["experience"] += amount
	known["unused"] = 0

/// The saved dwarf of a soldier, with the wounds the mission gave it.
/proc/mission_dwarf(list/soldier)
	RETURN_TYPE(/list)
	var/list/record = soldier["record"]
	record["brute"] = max(record["brute"], round(soldier["hurt"] - record["burn"], 0.1))
	record["dead"] = !!soldier["dead"]
	return record

// ---- coming home ---------------------------------------------------------------------------

/// Whoever is left walks in from the map edge. Returns FALSE when they can't come in yet.
/datum/fortress_state/proc/mission_returns(datum/fortress_mission/M)
	var/turf/arrival = locate(M.edge[1], M.edge[2], M.edge[3]) || hidden_arrival()
	if(!arrival)
		return FALSE
	var/title_text = "[M.squad_name], sent to [M.site["name"]] [mission_purpose(M.kind)]"
	var/list/spots = fortress_arrival_spots(arrival)
	var/list/home = list()
	var/hungry = 2 * mission_minutes(M.site) * 3
	for(var/list/soldier as anything in M.party)
		var/mob/living/carbon/human/H = bring_home(mission_dwarf(soldier), pick(spots))
		if(!H)
			continue
		if(H.stat != DEAD)
			H.set_nutrition(max(H.nutrition - hungry, min(H.nutrition, NUTRITION_LEVEL_HUNGRY)))
			home += H.real_name
	for(var/list/entry as anything in M.freed)
		var/mob/living/carbon/human/H = bring_home(entry["record"], pick(spots), FALSE)
		H?.set_nutrition(NUTRITION_LEVEL_HUNGRY - 50)
	for(var/id in M.supplies)
		for(var/n in 1 to M.supplies[id])
			var/obj/item/good = embark_make_supply(id, pick(spots))
			if(good && !M.site["hostile"])
				good.foreign_goods = M.site["civ"]
	for(var/list/item as anything in M.goods)
		SSworld_save.load_atom(item, pick(spots))
	if(M.treasure)
		make_treasure(M, pick(spots))
	for(var/name in M.lost)
		grieve_for(name)
	var/list/lines = M.report.Copy()
	var/text
	if(length(home))
		text = "[english_list(home)] of [M.squad_name] came home from [M.site["name"]]. [jointext(lines, " ")]"
	else
		text = "Word comes from [M.site["name"]]: nobody of [M.squad_name] is left to come home. [jointext(lines, " ")]"
		lines += "Nobody came home."
	add_chronicle(text)
	tell_dwarves(span_boldnotice(text))
	mission_reports.Insert(1, list(list("title" = title_text, "lines" = lines)))
	if(length(mission_reports) > MISSION_REPORTS)
		mission_reports.Cut(MISSION_REPORTS + 1)
	log_game("Mission of [M.squad_name] to [M.site["name"]] over: [length(home)] home.")
	return TRUE

/// The treasure of the site, made at T.
/datum/fortress_state/proc/make_treasure(datum/fortress_mission/M, turf/T)
	var/path = M.treasure["path"]
	var/obj/item/thing = new path(T)
	if(!islist(thing.materials))
		thing.apply_material(/datum/material/steel)
	thing.update_stats(6)
	var/kind_name = initial(thing.name)
	thing.name = "[M.treasure["name"]], [kind_name]"
	thing.desc = "[thing.desc] [M.squad_name] took it from [M.site["name"]]."
	artifacts += "[M.treasure["name"]], [kind_name], taken from [M.site["name"]]"
	return thing

/// Puts the saved dwarf in at T, without what it held if keeps_held is FALSE. Returns it.
/proc/bring_home(list/dwarf, turf/T, keeps_held = TRUE)
	RETURN_TYPE(/mob/living/carbon/human)
	dwarf["x"] = T.x
	dwarf["y"] = T.y
	dwarf["z"] = T.z
	dwarf["storey"] = 0
	if(!keeps_held)
		var/list/kept = list()
		for(var/list/item in dwarf["items"])
			if(!item["hand"])
				kept += list(item)
		dwarf["items"] = kept
	. = SSworld_save.load_dwarf(dwarf)
	if(. && !dwarf["dead"] && dwarf_ai_allowed(.))
		dwarf_ai_take(.) // Else asleep until the next look round for dwarves to run.

// ---- saving --------------------------------------------------------------------------------

/datum/fortress_state/proc/missions_save_record(list/record)
	var/list/away = list()
	for(var/id in missions)
		var/datum/fortress_mission/M = missions[id]
		if(M.state == MISSION_GATHERING)
			continue
		away += list(list("id" = M.id, "squad_id" = M.squad_id, "squad_name" = M.squad_name, "kind" = M.kind, "site" = M.site, "edge" = M.edge, "state" = M.state, "due" = M.due, "party" = M.party, "freed" = M.freed, "supplies" = M.supplies, "goods" = M.goods, "treasure" = M.treasure, "report" = M.report, "lost" = M.lost))
	record["missions"] = list("away" = away, "next_id" = next_mission_id, "reports" = mission_reports, "marks" = mission_marks, "stolen" = stolen_goods)
	return record

/datum/fortress_state/proc/missions_load_record(list/record)
	missions = list()
	mission_reports = list()
	mission_marks = list()
	stolen_goods = list()
	var/list/saved = record["missions"]
	if(!islist(saved))
		return
	next_mission_id = isnum(saved["next_id"]) ? max(saved["next_id"], 1) : 1
	for(var/list/entry in saved["reports"])
		if(istext(entry["title"]) && islist(entry["lines"]))
			mission_reports += list(entry)
	var/list/marks = saved["marks"]
	for(var/name in marks)
		if(islist(marks[name]))
			mission_marks[name] = marks[name]
	for(var/list/entry in saved["stolen"])
		if(istext(entry["name"]) && isnum(entry["value"]) && islist(entry["item"]))
			stolen_goods += list(entry)
	for(var/list/entry in saved["away"])
		if(!istext(entry["id"]) || !islist(entry["site"]) || !isnum(entry["due"]) || length(entry["edge"]) != 3 || !(entry["state"] in list(MISSION_OUTBOUND, MISSION_INBOUND)))
			continue
		var/datum/fortress_mission/M = new
		M.id = entry["id"]
		M.squad_id = entry["squad_id"]
		M.squad_name = entry["squad_name"]
		M.kind = entry["kind"]
		M.site = entry["site"]
		M.edge = entry["edge"]
		M.state = entry["state"]
		M.due = entry["due"]
		for(var/list/soldier in entry["party"])
			if(islist(soldier["record"]))
				soldier["skill"] = text2path("[soldier["skill"]]") || /datum/skill/melee/martial
				M.party += list(soldier)
		for(var/list/freed in entry["freed"])
			if(islist(freed["record"]))
				M.freed += list(freed)
		if(islist(entry["supplies"]))
			M.supplies = entry["supplies"]
		if(islist(entry["goods"]))
			M.goods = entry["goods"]
		var/list/treasure = entry["treasure"]
		if(islist(treasure) && ispath(text2path("[treasure["path"]]"), /obj/item))
			M.treasure = list("name" = "[treasure["name"]]", "path" = text2path("[treasure["path"]]"))
		if(islist(entry["report"]))
			M.report = entry["report"]
		if(islist(entry["lost"]))
			M.lost = entry["lost"]
		missions[M.id] = M

// ---- the window ----------------------------------------------------------------------------

/// What the Squads window shows of missions.
/datum/fortress_state/proc/missions_data(mob/user)
	. = list()
	var/list/away = list()
	for(var/id in missions)
		var/datum/fortress_mission/M = missions[id]
		var/list/names = list()
		for(var/list/soldier as anything in M.party)
			names += soldier["name"]
		away += list(list("squad" = M.squad_name, "site" = M.site["name"], "kind" = M.kind, "state" = M.state, "names" = names, "minutes" = M.state == MISSION_GATHERING ? null : max(CEILING(M.due - caravan_minutes + (M.state == MISSION_OUTBOUND ? mission_minutes(M.site) : 0), 1), 1)))
	.["missions"] = away
	.["mission_reports"] = mission_reports
	var/list/kinds = mission_kinds()
	var/list/site_data = list()
	if(is_commander(user))
		for(var/list/site in mission_sites())
			var/list/can_do = list()
			for(var/kind in mission_kinds_for(site))
				can_do += list(list("kind" = kind, "about" = kinds[kind], "refusal" = mission_refusal(site, kind)))
			var/list/held = list()
			for(var/list/entry as anything in mission_captives(site))
				held += entry["name"]
			var/list/there = list()
			for(var/list/entry as anything in mission_stolen(site))
				there += entry["name"]
			var/list/treasure = mission_treasure(site)
			if(treasure)
				there += treasure["name"]
			site_data += list(list("name" = site["name"], "about" = "[site["type"]] of [site["civ"] || "the [site["race"]]"]", "race" = site["race"], "minutes" = mission_minutes(site), "guards" = mission_guards(site), "hostile" = site["hostile"] || (site["civ"] in civ_wars), "quiet" = !!mission_site_quiet(site), "kinds" = can_do, "captives" = held, "goods" = there))
	.["mission_sites"] = site_data

/// What each squad's row shows: who would go, and how they would fare at every site.
/datum/fortress_state/proc/squad_mission_data(datum/squad/S)
	. = list("on_mission" = !!mission_of(S), "going" = 0, "watch_odds" = list(), "garrison_odds" = list())
	var/list/soldiers = mission_soldiers(S)
	.["going"] = length(soldiers)
	if(!length(soldiers))
		return
	var/list/party = list()
	for(var/mob/living/carbon/human/H as anything in soldiers)
		party += list(mission_fighter(H))
	var/might = mission_might(party)
	var/list/watch = .["watch_odds"]
	var/list/garrison = .["garrison_odds"]
	for(var/list/site in mission_sites())
		watch[site["name"]] = mission_odds(might, site["race"], mission_watch(site))
		garrison[site["name"]] = mission_odds(might, site["race"], mission_defenders(site))

#undef MISSION_GATHERING
#undef MISSION_OUTBOUND
#undef MISSION_INBOUND
#undef MISSION_MINUTES_PER_REGION
#undef MISSION_LEAST_MINUTES
#undef MISSION_STAY
#undef MISSION_GATHER_REACH
#undef MISSION_GATHER_WAIT
#undef MISSION_GATHER_GIVE_UP
#undef MISSION_REPORTS
#undef MISSION_STOLEN_MOST
#undef MISSION_FALLS_AT
#undef MISSION_DEATH_CHANCE
#undef MISSION_CARRY_CHANCE
#undef MISSION_FLEES_AT
#undef MISSION_GUARD_MINUTES
#undef MISSION_BROKEN
#undef MISSION_SNEAK_BASE
#undef MISSION_SNEAK_LEVEL
#undef MISSION_SNEAK_CROWD
#undef MISSION_RAID_LOOT
#undef MISSION_ATTACK_LOOT
#undef MISSION_SEEN_COST

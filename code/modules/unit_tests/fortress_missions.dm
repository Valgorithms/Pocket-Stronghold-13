/// Squad missions: who may go, setting out, the fight, what they bring, the way home and the save.
/datum/unit_test/fortress_missions
	var/list/saved_vars = list()
	var/list/old_neighbours
	var/list/old_traders
	var/old_from_file
	var/mob/living/carbon/human/commander
	var/datum/squad/squad

/datum/unit_test/fortress_missions/proc/set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	SSfortress.can_fire = FALSE
	for(var/name in list("squads", "next_squad_id", "title", "missions", "next_mission_id", "mission_reports", "mission_marks", "stolen_goods", "captives", "caravan_minutes", "civ_wars", "civ_relations", "civ_tribute", "tribute_demands", "civ_losses", "artifacts", "chronicle", "holdings"))
		var/value = fort.vars[name]
		saved_vars[name] = value
		if(islist(value))
			fort.vars[name] = list()
	fort.title = FORTRESS_TITLE_OUTPOST
	fort.caravan_minutes = 100
	var/datum/embark_site/site = embark_site()
	old_neighbours = site.neighbours
	old_traders = site.traders
	old_from_file = site.from_file
	site.from_file = TRUE
	site.neighbours = list(
		list("name" = "Gorehold", "type" = "dark fortress", "race" = "goblin", "civ" = "The Vile Hordes", "distance" = 5),
		list("name" = "Dimhole", "type" = "cave", "race" = "kobold", "civ" = "The Dim", "distance" = 1),
		list("name" = "The Ash Cave", "type" = "lair", "race" = "megabeast", "beast" = "Urthog", "kind" = "hydra", "distance" = 3))
	site.traders = list(list("civ" = "The Silver Groves", "race" = "elf", "nearest" = "Leafhome", "distance" = 7, "population" = 120))
	commander = dwarf(run_loc_floor_bottom_left)
	fort.set_position(FORTRESS_POSITION_COMMANDER, commander, TRUE)
	squad = fort.create_squad(commander, "Axe Guard")

/datum/unit_test/fortress_missions/Destroy()
	var/datum/fortress_state/fort = GLOB.fortress
	if(length(saved_vars))
		fort.set_position(FORTRESS_POSITION_COMMANDER, null, TRUE)
		for(var/name in saved_vars)
			fort.vars[name] = saved_vars[name]
		var/datum/embark_site/site = embark_site()
		site.neighbours = old_neighbours
		site.traders = old_traders
		site.from_file = old_from_file
		SSfortress.can_fire = TRUE
	commander = null
	squad = null
	return ..()

/datum/unit_test/fortress_missions/proc/dwarf(turf/T)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, T)
	H.set_species(/datum/species/dwarf)
	H.real_name = "Urist [H.fortress_uid || fortress_identity_key(H)]"
	H.name = H.real_name
	return H

/// A soldier of the squad with a sword and skill in it.
/datum/unit_test/fortress_missions/proc/soldier(level = SKILL_EXP_EXPERT)
	var/mob/living/carbon/human/H = dwarf(run_loc_floor_bottom_left)
	H.put_in_hands(allocate(/obj/item/sword))
	H.set_experience(/datum/skill/melee/sword, level, TRUE)
	GLOB.fortress.add_squad_member(commander, squad, H)
	return H

/// Sends the squad off at once, past the gathering.
/datum/unit_test/fortress_missions/proc/off(name, kind)
	RETURN_TYPE(/datum/fortress_mission)
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/fortress_mission/M = fort.send_mission(commander, squad, name, kind)
	if(M)
		fort.depart(M, squad, fort.mission_soldiers(squad))
	return M

/// Brings them to the site, or home.
/datum/unit_test/fortress_missions/proc/pass_time()
	GLOB.fortress.caravan_minutes += 60
	GLOB.fortress.check_missions()

/datum/unit_test/fortress_missions/proc/find(name)
	RETURN_TYPE(/mob/living/carbon/human)
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.real_name == name)
			allocated |= H
			return H
	return null

/datum/unit_test/fortress_missions/Run()
	set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	TEST_ASSERT_EQUAL(length(fort.mission_sites()), 3, "goblins, kobolds and elves can be visited, a beast's lair cannot")
	var/mob/living/carbon/human/H = soldier()
	var/name = H.real_name
	var/key = fortress_member_key(H)
	TEST_ASSERT(isnull(fort.send_mission(H, squad, "Gorehold", "raid")), "only the commander sends squads")
	TEST_ASSERT(isnull(fort.send_mission(commander, squad, "The Ash Cave", "attack")), "nor to a lair")
	TEST_ASSERT(isnull(fort.send_mission(commander, squad, "Gorehold", "rescue")), "nobody is held there")
	TEST_ASSERT(isnull(fort.send_mission(commander, squad, "Dimhole", "tribute")), "kobolds make no agreements")

	H.fortress_owner = "somebody"
	fort.rekey_squad_member(key, "somebody")
	TEST_ASSERT(!length(fort.mission_soldiers(squad)), "a player's dwarf never goes")
	TEST_ASSERT(isnull(fort.send_mission(commander, squad, "Gorehold", "raid")), "so nobody is left to send")
	H.fortress_owner = null
	fort.rekey_squad_member("somebody", key)
	fort.set_position(FORTRESS_POSITION_MANAGER, H, TRUE)
	TEST_ASSERT(!length(fort.mission_soldiers(squad)), "nor somebody who holds a position")
	fort.set_position(FORTRESS_POSITION_MANAGER, null, TRUE)
	TEST_ASSERT_EQUAL(length(fort.mission_soldiers(squad)), 1, "others do")

	// Gathering.
	var/datum/fortress_mission/M = fort.send_mission(commander, squad, "Gorehold", "raid")
	TEST_ASSERT(M, "the squad is sent")
	TEST_ASSERT_EQUAL(squad.order, "mission", "it has its order")
	TEST_ASSERT(isnull(fort.send_mission(commander, squad, "Dimhole", "raid")), "one mission at a time")
	fort.order_squad(commander, squad, "none")
	fort.check_missions()
	TEST_ASSERT(!length(fort.missions), "stood down in time, it stays home")
	M = fort.send_mission(commander, squad, "Gorehold", "raid")
	var/turf/spot = squad.order_turf()
	TEST_ASSERT(spot, "there is a way out")
	H.forceMove(spot)
	var/people = fort.population()
	fort.tick_gathering(squad)
	TEST_ASSERT_EQUAL(M.state, "outbound", "they leave once all are there")
	TEST_ASSERT(QDELETED(H), "and are gone from the fortress")
	TEST_ASSERT_EQUAL(fort.population(), people, "but still belong to it")
	TEST_ASSERT(fort.is_away(key), "their rooms are kept")
	TEST_ASSERT(key in squad.members, "and their place in the squad")
	TEST_ASSERT_EQUAL(squad.order, "none", "the order is done")

	// The save, and the way home.
	fort.check_missions()
	TEST_ASSERT_EQUAL(M.state, "outbound", "the way takes time")
	var/list/record = json_decode(json_encode(fort.missions_save_record(list())))
	fort.missions_load_record(record)
	M = fort.missions[M.id]
	TEST_ASSERT(M && length(M.party) == 1, "a squad away survives a save")
	// Who loses the fight may not come home, and chance would decide it.
	M.party[1]["hit"] = 100
	M.party[1]["damage"] = 1000
	M.party[1]["armour"] = 100
	fort.resolve_mission(M)
	TEST_ASSERT_EQUAL(length(M.party), 1, "whoever wins comes along home")
	M.party[1]["hurt"] = 40
	M.party[1] -= "fallen"
	M.state = "inbound"
	M.supplies = list("iron" = 2)
	pass_time()
	H = find(name)
	TEST_ASSERT(H, "the soldier comes home")
	TEST_ASSERT(H.getBruteLoss() > 30, "wounded: [H.getBruteLoss()]")
	TEST_ASSERT(istype(H.get_active_held_item() || H.get_inactive_held_item(), /obj/item/sword), "with their sword")
	TEST_ASSERT(H.get_skill_level(/datum/skill/ambush) >= SKILL_LEVEL_NONE && H.mind == null, "and as themselves")
	TEST_ASSERT(fort.squad_of(H) == squad, "still in the squad")
	TEST_ASSERT_EQUAL(length(fort.mission_reports), 1, "they tell what happened")
	var/ingots = 0
	for(var/obj/item/ingot/I in range(8, H))
		allocated |= I
		ingots++
	TEST_ASSERT(ingots >= 2, "and bring what they took")

/// The fight: strong bands beat weak ones, the beaten lose people, and the site keeps still.
/datum/unit_test/fortress_missions/fight/Run()
	set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	var/won = 0
	for(var/n in 1 to 40)
		var/list/party = list()
		for(var/k in 1 to 5)
			party += list(list("hit" = 65, "damage" = 25, "armour" = 30, "hurt" = 0, "falls_at" = 85, "blows" = 0))
		won += mission_fight(party, fort.mission_foes("goblin", 4))
	TEST_ASSERT(won >= 36, "five good soldiers beat the watch: [won] of 40")
	won = 0
	for(var/n in 1 to 40)
		var/list/party = list(list("hit" = 49, "damage" = 7, "armour" = 0, "hurt" = 0, "falls_at" = 85, "blows" = 0))
		won += mission_fight(party, fort.mission_foes("goblin", 8))
	TEST_ASSERT(won <= 2, "one with bare hands does not beat a garrison: [won] of 40")

	var/list/site = fort.mission_site("Gorehold")
	TEST_ASSERT_EQUAL(fortress_nearest_neighbour("goblin")?["name"], "Gorehold", "goblins raid from there")
	fort.mission_guards_fell(site, 11)
	TEST_ASSERT_EQUAL(fort.mission_guards(site), fort.mission_garrison(site) - 11, "guards who fell are gone")
	TEST_ASSERT(isnull(fortress_nearest_neighbour("goblin")), "a beaten site raids nobody")
	fort.caravan_minutes += 90
	TEST_ASSERT_EQUAL(fort.mission_guards(site), fort.mission_garrison(site), "until it has recovered")
	TEST_ASSERT(fortress_nearest_neighbour("goblin"), "then it does again")

	// Beaten: everybody is dead, taken or carried home, and nobody is lost track of.
	var/lost = 0
	for(var/n in 1 to 12)
		fort.captives = list()
		var/datum/fortress_mission/M = new
		M.site = site
		M.squad_name = "Axe Guard"
		for(var/k in 1 to 4)
			M.party += list(list("name" = "Urist [k]", "skill" = /datum/skill/melee/martial, "hit" = 49, "damage" = 7, "armour" = 0, "hurt" = 0, "falls_at" = 85, "blows" = 0, "record" = list("brute" = 0, "burn" = 0)))
		TEST_ASSERT(!fort.mission_battle(M, 20), "four with bare hands are beaten by twenty")
		TEST_ASSERT_EQUAL(length(M.party) + length(M.lost) + length(fort.captives), 4, "all four are accounted for")
		lost += 4 - length(M.party)
		for(var/list/entry as anything in fort.captives)
			TEST_ASSERT_EQUAL(entry["site"], "Gorehold", "captives are held where they fell")
			TEST_ASSERT(entry["record"]["brute"] > 0, "wounded")
	TEST_ASSERT(lost > 0, "defeat costs people")

/// What they come for: captives, stolen things, treasure and tribute.
/datum/unit_test/fortress_missions/goals/Run()
	set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/H = soldier()

	// Somebody held by the goblins, as a snatcher leaves them: with no site named.
	var/mob/living/carbon/human/captive = dwarf(run_loc_floor_bottom_left)
	var/captive_name = captive.real_name
	fort.take_captive(captive)
	TEST_ASSERT("rescue" in fort.mission_kinds_for(fort.mission_site("Gorehold")), "there is somebody to free")
	TEST_ASSERT(!("rescue" in fort.mission_kinds_for(fort.mission_site("Dimhole"))), "but not at the kobolds'")
	var/datum/fortress_mission/M = off("Gorehold", "rescue")
	TEST_ASSERT(M, "they go for the captive")
	TEST_ASSERT_EQUAL(fort.mission_free(M), 1, "and free them")
	TEST_ASSERT(!length(fort.captives), "nobody is held any more")
	TEST_ASSERT_EQUAL(fort.mission_recover(M), 1, "they carry the treasure of the site off")
	TEST_ASSERT(isnull(fort.mission_treasure(M.site)), "once")
	M.state = "inbound"
	var/name = H.real_name
	pass_time()
	TEST_ASSERT(find(captive_name), "the captive comes home")
	H = find(name)
	TEST_ASSERT(H, "with the soldier")
	TEST_ASSERT_EQUAL(length(fort.artifacts), 1, "the treasure is the fortress's")
	var/obj/item/treasure
	for(var/obj/item/I in range(8, H))
		if(I.grade == 6)
			treasure = I
			allocated |= I
	TEST_ASSERT(treasure, "and lies where they came in")
	dwarf_ai_take(H)
	H.ai_controller.set_ai_status(AI_STATUS_OFF)

	// Things thieves took.
	var/obj/item/sword/blade = allocate(/obj/item/sword)
	blade.name = "Oddomstukos, sword"
	fort.remember_theft(blade)
	for(var/n in 1 to 15)
		fort.remember_theft(allocate(/obj/item/club))
	TEST_ASSERT_EQUAL(length(fort.stolen_goods), 12, "the fortress remembers the dearest")
	M = off("Dimhole", "recover")
	TEST_ASSERT(M, "they go to the kobolds")
	fort.mission_recover(M)
	var/list/item = M.goods[1]
	var/obj/item/back = SSworld_save.load_atom(item, run_loc_floor_bottom_left)
	allocated |= back
	TEST_ASSERT_EQUAL(back?.name, "Oddomstukos, sword", "and take the best back first")
	M.goods = list()
	M.state = "inbound"
	pass_time()
	H = find(name)
	dwarf_ai_take(H)
	H.ai_controller.set_ai_status(AI_STATUS_OFF)

	// Tribute.
	fort.title = FORTRESS_TITLE_METROPOLIS
	M = off("Gorehold", "tribute")
	M.party[1]["armed"] = TRUE
	fort.mission_guards_fell(M.site, 28)
	fort.resolve_mission(M)
	TEST_ASSERT(length(M.supplies), "the weak give goods")
	fort.caravan_minutes += 100
	TEST_ASSERT(isnull(fortress_nearest_neighbour("goblin")), "and keep the peace, with their garrison back")
	TEST_ASSERT(fort.mission_refusal(M.site, "tribute"), "they pay once a year")
	M.kind = "tribute"
	M.site = fort.mission_site("Leafhome")
	fort.resolve_mission(M)
	TEST_ASSERT("The Silver Groves" in fort.tribute_demands, "a civilization at peace is asked as from the depot")
	M.kind = "attack"
	fort.resolve_mission(M)
	TEST_ASSERT("The Silver Groves" in fort.civ_wars, "an attack on it means war")

/// The window's data, and an AI soldier that follows the order.
/datum/unit_test/fortress_missions/window/Run()
	set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/H = soldier()
	var/list/data = GLOB.squads_panel.ui_data(commander)
	TEST_ASSERT_EQUAL(length(data["mission_sites"]), 3, "the commander sees every site")
	TEST_ASSERT_EQUAL(data["squads"][1]["mission"]["going"], 1, "and who would go")
	TEST_ASSERT(data["squads"][1]["mission"]["blows"] > 0 && data["mission_sites"][1]["everybody"] > data["mission_sites"][1]["watch"], "and how strong both sides are")
	data = GLOB.squads_panel.ui_data(H)
	TEST_ASSERT(!length(data["mission_sites"]), "others only see who is away")
	fort.send_mission(commander, squad, "Gorehold", "raid")
	data = GLOB.squads_panel.ui_data(H)
	TEST_ASSERT_EQUAL(data["missions"][1]["state"], "gathering", "such as those gathering")
	TEST_ASSERT(dwarf_ai_on_duty(H) == squad, "an AI soldier goes")
	fort.add_squad_member(commander, squad, commander)
	TEST_ASSERT(isnull(dwarf_ai_on_duty(commander)), "one who stays home does not")

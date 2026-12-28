/// Sites that change hands: burned down, conquered, held, lost, given up, and on the world map.
/// Whoever is given strength like this cannot lose, so that chance decides nothing.
/datum/unit_test/fortress_missions/conquest
	/// The dwarves there were before the test.
	var/list/others

/datum/unit_test/fortress_missions/conquest/set_up()
	others = GLOB.dwarf_list.Copy()
	return ..()

/datum/unit_test/fortress_missions/conquest/Destroy()
	// Whoever came home did so at the map edge, which the test room's cleaning does not reach.
	if(others)
		for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list - others)
			qdel(H)
	others = null
	return ..()

/datum/unit_test/fortress_missions/conquest/proc/make_strong(list/party)
	for(var/list/soldier as anything in party)
		soldier["hit"] = 100
		soldier["damage"] = 1000
		soldier["armour"] = 100
		soldier["hurt"] = 0

/datum/unit_test/fortress_missions/conquest/proc/make_weak(list/party)
	for(var/list/soldier as anything in party)
		soldier["hit"] = 0
		soldier["armour"] = 0
		soldier["hurt"] = 60

/datum/unit_test/fortress_missions/conquest/Run()
	set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/n in 1 to 4)
		soldier()
	TEST_ASSERT(("raze" in fort.mission_kinds_for(fort.mission_site("Gorehold"))) && ("conquer" in fort.mission_kinds_for(fort.mission_site("Leafhome"))), "every site can be taken or burned")

	// Burned down.
	var/datum/fortress_mission/M = off("Dimhole", "raze")
	TEST_ASSERT(M, "they go to burn it")
	make_strong(M.party)
	TEST_ASSERT(fort.resolve_mission(M), "with nobody to ask it is done at once")
	TEST_ASSERT_EQUAL(M.state, "inbound", "and they go home")
	TEST_ASSERT(fort.site_gone("Dimhole"), "the caves are burned")
	TEST_ASSERT(isnull(fort.mission_site("Dimhole")), "nobody can be sent there")
	TEST_ASSERT(isnull(fortress_nearest_neighbour("kobold")), "and nobody comes from there")
	fort.caravan_minutes += 500
	TEST_ASSERT(isnull(fortress_nearest_neighbour("kobold")), "ever")
	TEST_ASSERT(length(M.supplies), "they carry goods home")
	pass_time()

	// Conquered.
	M = off("Gorehold", "conquer")
	TEST_ASSERT_EQUAL(length(M.party), 4, "all four go")
	make_strong(M.party)
	M.stay = 3
	fort.resolve_mission(M)
	var/list/holding = fort.holdings["Gorehold"]
	TEST_ASSERT(holding, "the fortress holds it")
	TEST_ASSERT_EQUAL(length(holding["garrison"]), 3, "three stayed")
	TEST_ASSERT_EQUAL(length(M.party), 1, "one goes home")
	TEST_ASSERT_EQUAL(length(squad.members), 1, "those who stayed left the squad")
	TEST_ASSERT(isnull(fortress_nearest_neighbour("goblin")), "no goblins come from there")
	TEST_ASSERT(isnull(mission_first_site("goblin")), "nor keep captives there")
	TEST_ASSERT(fort.is_held_or_away(holding["garrison"][1]["name"]), "their families know where they are")
	TEST_ASSERT_EQUAL(fort.relations_record()["sites"]["Gorehold"], "held", "the world hears of it")
	TEST_ASSERT_EQUAL(fort.relations_record()["sites"]["Dimhole"], "razed", "and of what was burned")
	pass_time()

	// Saved.
	var/list/record = json_decode(json_encode(fort.missions_save_record(list())))
	fort.missions_load_record(record)
	holding = fort.holdings["Gorehold"]
	TEST_ASSERT_EQUAL(length(holding?["garrison"]), 3, "a holding survives a save")
	TEST_ASSERT(ispath(holding["garrison"][1]["skill"]), "and its garrison can still fight")
	TEST_ASSERT(fort.site_gone("Dimhole"), "what is burned stays burned")

	// Joined by more.
	fort.caravan_minutes = 1000
	holding["next_season"] = 5000
	holding["next_levy"] = 5000
	TEST_ASSERT_EQUAL(jointext(fort.mission_kinds_for(fort.mission_site("Gorehold")), ","), "garrison", "its own site can only be joined")
	M = off("Gorehold", "garrison")
	TEST_ASSERT(M, "the last one goes there too")
	fort.resolve_mission(M)
	TEST_ASSERT_EQUAL(length(holding["garrison"]), 4, "and stays")
	fort.missions = list()

	// Called home, by the commander only.
	var/key = holding["garrison"][1]["key"]
	var/name = holding["garrison"][1]["name"]
	var/mob/living/carbon/human/nobody = dwarf(run_loc_floor_bottom_left)
	TEST_ASSERT(!fort.call_home(nobody, "Gorehold", key), "only the commander calls people home")
	TEST_ASSERT(fort.call_home(commander, "Gorehold", key), "who can")
	TEST_ASSERT_EQUAL(length(holding["garrison"]), 3, "one leaves")
	pass_time()
	TEST_ASSERT(find(name), "and comes home")

	// Given up.
	name = holding["garrison"][2]["name"]
	TEST_ASSERT(fort.give_up_holding(commander, "Gorehold"), "the fortress gives it up")
	TEST_ASSERT(!length(fort.holdings), "it holds nothing")
	TEST_ASSERT(fort.mission_site("Gorehold")?["hostile"], "the goblins have it again")
	TEST_ASSERT(fort.mission_guards(fort.mission_site("Gorehold")) < fort.mission_garrison(fort.mission_site("Gorehold")), "with fewer guards")
	pass_time()
	TEST_ASSERT(find(name), "everybody comes home")

/// What a holding does by itself: goods, workers, unrest, revolts and those who want it back.
/datum/unit_test/fortress_missions/conquest/holding/Run()
	set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/garrison = list()
	for(var/n in 1 to 3)
		garrison += list(list("name" = "Urist [n]", "key" = "g[n]", "skill" = /datum/skill/melee/martial, "falls_at" = 85, "blows" = 0, "record" = list("brute" = 0, "burn" = 0)))
	make_strong(garrison)
	var/list/holding = fort.found_holding(fort.mission_site("Gorehold"), garrison)

	// The levy.
	TEST_ASSERT(!fort.set_levy(dwarf(run_loc_floor_bottom_left), "Gorehold", "nothing"), "only the commander says what it sends")
	var/before = 0
	for(var/obj/item/I in world)
		before++
	var/sent = fort.holding_sends("Gorehold")
	var/after = 0
	for(var/obj/item/I in world)
		after++
	TEST_ASSERT(sent >= 4 && after >= before + sent, "it sends goods: [sent]")
	TEST_ASSERT(fort.set_levy(commander, "Gorehold", "workers"), "it can send workers")
	var/list/there = GLOB.dwarf_list.Copy()
	sent = fort.holding_sends("Gorehold")
	var/list/came = GLOB.dwarf_list - there
	allocated |= came
	TEST_ASSERT(sent >= 1 && length(came) == sent, "they come to live here: [length(came)] of [sent]")
	var/angry = fort.holding_unrest_change(holding)
	fort.set_levy(commander, "Gorehold", "nothing")
	TEST_ASSERT(fort.holding_unrest_change(holding) < angry, "a levy makes them angry")
	var/calm = fort.holding_unrest_change(holding)
	holding["garrison"] = garrison.Copy(1, 2)
	TEST_ASSERT(fort.holding_unrest_change(holding) > calm, "and so does a small garrison")
	holding["garrison"] = garrison.Copy()

	// People from elsewhere work as citizens.
	holding["site"]["race"] = "human"
	fort.set_levy(commander, "Gorehold", "workers")
	there = GLOB.dwarf_list.Copy()
	fort.holding_sends("Gorehold")
	came = GLOB.dwarf_list - there
	allocated |= came
	var/mob/living/carbon/human/worker = length(came) ? came[1] : null
	TEST_ASSERT(worker?.fortress_citizen, "humans become citizens")
	holding["site"]["race"] = "goblin"

	// A revolt, won and lost.
	holding["unrest"] = 100
	TEST_ASSERT(fort.holding_revolt("Gorehold"), "a strong garrison beats a revolt")
	TEST_ASSERT(holding["unrest"] < 100, "which calms them")
	fort.holding_threatened("Gorehold", 5)
	TEST_ASSERT_EQUAL(fort.holdings_data(commander)[1]["threat"]["count"], 5, "word comes before those who want it back")
	fort.check_holdings()
	TEST_ASSERT(holding["threat"], "they take a while")
	fort.caravan_minutes += 26
	fort.check_holdings()
	TEST_ASSERT(!holding["threat"] && fort.holdings["Gorehold"], "and are beaten off")
	make_weak(garrison)
	TEST_ASSERT(!fort.holding_revolt("Gorehold"), "a weak one is driven out")
	TEST_ASSERT(!fort.holdings["Gorehold"], "and the site is lost")
	TEST_ASSERT(fort.mission_site("Gorehold")?["hostile"], "to the goblins")
	var/away = 0
	for(var/id in fort.missions)
		var/datum/fortress_mission/M = fort.missions[id]
		away += length(M.party)
		TEST_ASSERT_EQUAL(M.state, "inbound", "whoever got away walks home")
	TEST_ASSERT(away + length(fort.captives) <= 3, "nobody is counted twice")
	fort.missions = list()

/// Two squads go together, and one that is stood down stays home.
/datum/unit_test/fortress_missions/conquest/together/Run()
	set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	fort.title = FORTRESS_TITLE_METROPOLIS
	soldier()
	var/datum/squad/first = squad
	squad = fort.create_squad(commander, "The Picks")
	soldier()
	var/datum/squad/second = squad
	squad = first
	var/datum/fortress_mission/M = fort.send_mission(commander, first, "Gorehold", "attack", list(second))
	TEST_ASSERT(M, "both are sent")
	TEST_ASSERT(fort.mission_of(second) == M && second.order == "mission", "on one mission")
	TEST_ASSERT(isnull(fort.send_mission(commander, second, "Dimhole", "raid")), "so neither can go elsewhere")
	fort.order_squad(commander, first, "none")
	fort.check_missions()
	TEST_ASSERT(fort.missions[M.id] == M && !fort.mission_of(first), "one can be stood down")
	fort.order_squad(commander, second, "none")
	fort.check_missions()
	TEST_ASSERT(!length(fort.missions), "and with the last the mission is off")
	M = fort.send_mission(commander, first, "Gorehold", "attack", list(second))
	for(var/mob/living/carbon/human/H as anything in fort.mission_soldiers(first) + fort.mission_soldiers(second))
		H.forceMove(first.order_turf())
	fort.tick_gathering(second)
	TEST_ASSERT_EQUAL(M.state, "gathering", "the first squad looks after the rest")
	fort.tick_gathering(first)
	TEST_ASSERT_EQUAL(M.state, "outbound", "they leave together")
	TEST_ASSERT_EQUAL(length(M.party), 2, "all of them")
	TEST_ASSERT(first.order == "none" && second.order == "none", "both orders are done")
	var/list/record = json_decode(json_encode(fort.missions_save_record(list())))
	record["missions"]["away"][1] -= "squad_ids"
	record["missions"]["away"][1]["squad_id"] = first.id
	fort.missions_load_record(record)
	TEST_ASSERT(fort.mission_of(first), "a mission saved by an older version still knows its squad")
	fort.missions = list()

/// A player's dwarf goes only when they say so, decides what it does, and always gets back.
/datum/unit_test/fortress_missions/conquest/marching
	var/list/datum/discord_watch/watches = list()

/datum/unit_test/fortress_missions/conquest/marching/Destroy()
	var/datum/discord_activity/ps13/DA = discord_activity()
	for(var/name in watches)
		DA.watches -= name
		qdel(watches[name])
	watches = null
	return ..()

/// Somebody plays H from Discord.
/datum/unit_test/fortress_missions/conquest/marching/proc/play(mob/living/carbon/human/H, key)
	var/datum/discord_activity/ps13/DA = discord_activity()
	if(!islist(DA.watches))
		DA.watches = list()
	var/datum/discord_watch/ps13/watch = watches[key] || new
	watch.playing = TRUE
	watch.target_ref = REF(H)
	watches[key] = watch
	DA.watches[key] = watch
	H.fortress_owner = key

/datum/unit_test/fortress_missions/conquest/marching/proc/leave(key)
	var/datum/discord_activity/ps13/DA = discord_activity()
	DA.watches -= key

/// A player with a sword in the squad.
/datum/unit_test/fortress_missions/conquest/marching/proc/player(key)
	var/mob/living/carbon/human/H = soldier()
	var/old = fortress_member_key(H)
	play(H, key)
	GLOB.fortress.rekey_fortress_member(old, key)
	return H

/// Sends the squad off with everybody at the spot.
/datum/unit_test/fortress_missions/conquest/marching/proc/gather(datum/fortress_mission/M)
	var/datum/fortress_state/fort = GLOB.fortress
	for(var/key in squad.members)
		var/mob/living/carbon/human/H = fort.dwarf_by_key(key)
		H?.forceMove(squad.order_turf())
	fort.tick_gathering(squad)

/datum/unit_test/fortress_missions/conquest/marching/Run()
	set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/H = player("marcher")
	soldier()
	TEST_ASSERT_EQUAL(length(fort.mission_soldiers(squad)), 1, "nobody sends the player")

	// Consent.
	var/datum/fortress_mission/M = fort.send_mission(commander, squad, "Gorehold", "conquer")
	TEST_ASSERT_EQUAL(M.willing["marcher"], "asked", "the player is asked")
	TEST_ASSERT_EQUAL(fort.march_answer_of(M, H), "asked", "and sees it on the page")
	gather(M)
	TEST_ASSERT_EQUAL(M.state, "gathering", "the squad waits for the answer")
	TEST_ASSERT(fort.march_decide(M, H, FALSE), "they may stay")
	gather(M)
	TEST_ASSERT_EQUAL(M.state, "outbound", "and the others go")
	TEST_ASSERT(!H.marching && isturf(H.loc), "without them")
	fort.missions = list()
	soldier()
	M = fort.send_mission(commander, squad, "Gorehold", "conquer")
	TEST_ASSERT(fort.march_decide(M, H, TRUE), "or come along")
	TEST_ASSERT(squad.order == "mission" && fort.march_is_coming(H), "and are shown the way")
	var/people = fort.population()
	gather(M)
	TEST_ASSERT_EQUAL(M.state, "outbound", "they leave")
	TEST_ASSERT(!QDELETED(H) && H.marching && H.loc == H.marching, "the player is on the march as themselves")
	TEST_ASSERT_EQUAL(length(M.party), 2, "a soldier like the other")
	TEST_ASSERT_EQUAL(fort.population(), people, "nobody is counted twice")
	TEST_ASSERT(!SSworld_save.keep_dwarf(H), "nor saved twice")
	TEST_ASSERT(!dwarf_ai_take(H), "and no AI takes them")
	TEST_ASSERT_EQUAL(GLOB.march_panel.ui_data(H)["state"], "outbound", "the window shows the way")

	// Something on the road.
	fort.march_meets(M, "traveller")
	TEST_ASSERT(M.ask, "they are asked what to do")
	TEST_ASSERT(!fort.mission_answer(M, M.party[1], "fly"), "only what they were offered counts")
	var/list/mine = fort.march_of(H)[2]
	var/datum/skill/healing = H.get_skill(/datum/skill/medicine)
	var/medicine = healing.experience
	TEST_ASSERT(fort.mission_answer(M, mine, "help"), "they answer")
	TEST_ASSERT(!M.ask, "and all go on")
	TEST_ASSERT(healing.experience > medicine, "they learn themselves")

	// The site, step by step.
	make_strong(M.party)
	TEST_ASSERT(!fort.resolve_mission(M), "at the site they are asked again")
	TEST_ASSERT_EQUAL(M.state, "there", "and wait")
	fort.check_missions()
	TEST_ASSERT_EQUAL(M.stage, "muster", "for the answer")
	TEST_ASSERT(fort.mission_answer(M, mine, "front"), "they stand in front")
	var/steps = 0
	while(M.state == "there" && steps++ < 30)
		TEST_ASSERT(M.ask, "every stop is a question")
		var/list/choices = M.ask["choices"]
		TEST_ASSERT(fort.mission_answer(M, mine, choices[1]["id"]), "they can always answer")
	TEST_ASSERT_EQUAL(M.state, "inbound", "the site is taken")
	TEST_ASSERT(fort.holdings["Gorehold"], "and held")
	TEST_ASSERT_EQUAL(length(M.party), 1, "the player never stays there")
	TEST_ASSERT(length(M.story) > 3, "they were told what happened")
	mine["hurt"] = 30
	M.due = 0
	fort.check_missions()
	TEST_ASSERT(!H.marching && isturf(H.loc) && !H.notransform, "they are home")
	TEST_ASSERT(H.getBruteLoss() >= 29, "with their wounds: [H.getBruteLoss()]")
	fort.holdings = list()

/// Whoever leaves the game, a save, turning back, death and captivity on the march.
/datum/unit_test/fortress_missions/conquest/marching/stuck/Run()
	set_up()
	var/datum/fortress_state/fort = GLOB.fortress
	var/mob/living/carbon/human/H = player("marcher")
	H.set_experience(/datum/skill/ambush, SKILL_EXP_LIST[3], TRUE)
	var/name = H.real_name
	var/datum/fortress_mission/M = fort.send_mission(commander, squad, "Gorehold", "raze")
	TEST_ASSERT(M, "a squad of players can be sent when they are here")
	fort.march_decide(M, H, TRUE)
	gather(M)
	TEST_ASSERT(H.marching, "they march")

	// Turning back.
	TEST_ASSERT(fort.march_turn_back(H), "on the way there they may turn back")
	TEST_ASSERT(!fort.missions[M.id], "with nobody left the mission is over")
	pass_time()
	TEST_ASSERT(!H.marching && isturf(H.loc), "and they come home")

	// Gone in the middle of it.
	H.adjustBruteLoss(-200)
	H.updatehealth()
	M = fort.send_mission(commander, squad, "Gorehold", "attack")
	fort.march_decide(M, H, TRUE)
	gather(M)
	make_strong(M.party)
	fort.resolve_mission(M)
	TEST_ASSERT(M.ask, "they are asked")
	leave("marcher")
	fort.mission_ask_over(M, M.ask["number"])
	TEST_ASSERT_EQUAL(M.state, "inbound", "with the player gone nobody waits any longer")
	fort.check_dwarf_ai()
	TEST_ASSERT(!H.ai_controller, "no AI takes a dwarf on the march")

	// A restart: only the record is left.
	var/list/record = json_decode(json_encode(fort.missions_save_record(list())))
	qdel(H)
	fort.missions_load_record(record)
	M = fort.missions[fort.missions[1]]
	TEST_ASSERT_EQUAL(length(M.party), 1, "the save kept them")
	H = fortress_waiting_dwarf("marcher")
	allocated |= H
	TEST_ASSERT(H?.real_name == name && H.marching?.mission == M, "whoever comes back is on the march again")
	fortress_wake_dwarf(H)
	TEST_ASSERT(H.get_active_held_item() || H.get_inactive_held_item(), "with what they carried")
	TEST_ASSERT_EQUAL(fortress_waiting_dwarf("marcher"), H, "once")
	play(H, "marcher")

	// Captive.
	var/list/mine = fort.march_of(H)[2]
	M.party -= list(mine)
	fort.take_soldier_captive(mine, M.site)
	var/list/entry = H.marching.captive
	TEST_ASSERT(entry && length(fort.captives) == 1, "they are a captive")
	TEST_ASSERT_EQUAL(GLOB.march_panel.ui_data(H)["captive"]["wait"], 3, "who has to wait for a chance")
	TEST_ASSERT(!fort.march_slip(H), "and can't try at once")
	fort.missions = list()
	var/tries = 0
	while(H.marching && tries++ < 60)
		fort.caravan_minutes += 4
		TEST_ASSERT(fort.march_slip(H), "every few minutes they may")
	TEST_ASSERT(!H.marching && isturf(H.loc) && !length(fort.captives), "and get away: [tries] tries")
	TEST_ASSERT(H.stat == CONSCIOUS, "alive")

	// Freed by the others, or given up.
	H.adjustBruteLoss(-200)
	H.updatehealth()
	M = fort.send_mission(commander, squad, "Gorehold", "raid")
	fort.march_decide(M, H, TRUE)
	gather(M)
	mine = fort.march_of(H)[2]
	M.party -= list(mine)
	fort.take_soldier_captive(mine, M.site)
	TEST_ASSERT_EQUAL(fort.mission_free(M), 1, "a squad frees them")
	TEST_ASSERT(H.marching.mission == M && !H.marching.captive, "and brings them along")
	M.freed = list()
	fort.take_soldier_captive(mine, M.site)
	TEST_ASSERT(fort.march_give_up(H), "they may give the dwarf up")
	TEST_ASSERT(QDELETED(H), "and are free of it")
	TEST_ASSERT_EQUAL(length(fort.captives), 1, "while the dwarf is still held")
	TEST_ASSERT(isnull(fortress_waiting_dwarf("marcher")), "and nobody's")
	fort.captives = list()
	fort.missions = list()

	// Dead.
	H = player("other")
	M = fort.send_mission(commander, squad, "Gorehold", "raid")
	fort.march_decide(M, H, TRUE)
	gather(M)
	mine = fort.march_of(H)[2]
	mine["dead"] = TRUE
	fort.march_dies(mine)
	TEST_ASSERT_EQUAL(H.stat, DEAD, "whoever dies is dead")
	M.state = "inbound"
	pass_time()
	TEST_ASSERT(!H.marching && isturf(H.loc), "and the others bring them home")

/// The map of the world knows who has what.
/datum/unit_test/fortress_world_sites/Run()
	var/datum/fortress_world/W = new
	W.width = 10
	W.height = 10
	W.history_years = 100
	W.civs = list(
		list("id" = 1, "name" = "The Vile Hordes", "race" = "goblin", "at_war" = TRUE, "population" = 100),
		list("id" = 2, "name" = "The Silver Groves", "race" = "elf", "at_war" = FALSE, "population" = 100))
	W.sites = list(
		list("name" = "Gorehold", "type" = "dark fortress", "civ" = 1, "tile" = 15),
		list("name" = "Leafhome", "type" = "forest retreat", "civ" = 2, "tile" = 35),
		list("name" = "Mossend", "type" = "forest retreat", "civ" = 2, "tile" = 88))
	for(var/n in 1 to 3)
		W.site_at["[W.sites[n]["tile"]]"] = n
	var/list/gorehold = W.sites[1]
	var/list/did = list("sites" = list("Gorehold" = "held", "Leafhome" = "razed"))
	TEST_ASSERT_EQUAL(length(W.hostile_neighbours(5, 3)), 1, "goblins live nearby")
	TEST_ASSERT_EQUAL(W.absorb_fortress_sites("aaaaaaaa", did, "Boatmurder"), 2, "the world takes in what a fortress did")
	TEST_ASSERT_EQUAL(W.absorb_fortress_sites("aaaaaaaa", did, "Boatmurder"), 0, "once")
	TEST_ASSERT_EQUAL(gorehold["holder"], "Boatmurder", "it holds one")
	TEST_ASSERT(!W.is_enemy_site(gorehold) && W.is_peaceful_settlement(gorehold), "which is no enemy any more")
	TEST_ASSERT(!length(W.hostile_neighbours(5, 3)), "for any fortress")
	TEST_ASSERT_EQUAL(W.sites[2]["type"], "ruin", "the other is a ruin")
	TEST_ASSERT_EQUAL(length(W.history), 2, "history tells of both")
	TEST_ASSERT_EQUAL(W.absorb_fortress_sites("bbbbbbbb", list("sites" = list("Gorehold" = "held")), "Oakhall"), 0, "whoever came first has it")
	TEST_ASSERT_EQUAL(W.absorb_fortress_sites("bbbbbbbb", list(), "Oakhall"), 0, "and others change nothing")
	var/list/traders = W.traders_left(5, 3, list(list("civ" = "The Silver Groves", "race" = "elf", "nearest" = "Leafhome", "distance" = 1)))
	TEST_ASSERT_EQUAL(traders[1]["nearest"], "Mossend", "its traders come from their next town")
	TEST_ASSERT_EQUAL(W.absorb_fortress_sites("aaaaaaaa", list("sites" = list("Leafhome" = "razed")), "Boatmurder"), 1, "a holding can be lost")
	TEST_ASSERT(gorehold["civ"] == 1 && !gorehold["held_by"] && W.is_enemy_site(gorehold), "to those who had it")
	TEST_ASSERT_EQUAL(W.sites[2]["type"], "ruin", "a ruin stays one")
	qdel(W)

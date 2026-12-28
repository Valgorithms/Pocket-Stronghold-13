/// Adventurers: a sheet is checked and paid for, and makes a body of the right people,
/// skills and pack, asleep until its player comes.
/datum/unit_test/adventurer

/datum/unit_test/adventurer/Run()
	var/list/sheet = adventurer_default_sheet()
	TEST_ASSERT(islist(adventurer_check_sheet(sheet)), "the default adventurer may set out")
	var/list/human = list("name" = "Ada Reeve", "race" = "human", "gender" = "female", "background" = "peasant", "profession" = "Swordsdwarf", "skills" = list("sword" = SKILL_LEVEL_COMPETENT))
	var/list/clean = adventurer_check_sheet(human)
	TEST_ASSERT(islist(clean), "a peasant can afford one good skill")
	TEST_ASSERT_EQUAL(adventurer_points_left(clean), 15, "skills are paid from the background's points")
	human["skills"]["axe"] = SKILL_LEVEL_COMPETENT
	TEST_ASSERT(istext(adventurer_check_sheet(human)), "a peasant can't afford two")
	human["skills"] = list()
	human["race"] = "kobold"
	TEST_ASSERT(istext(adventurer_check_sheet(human)), "only peoples that can be played are taken")
	human["race"] = "human"
	human["name"] = "<b>x</b>"
	TEST_ASSERT(istext(adventurer_check_sheet(human)), "markup is not a name")

	var/mob/living/carbon/human/H = adventurer_make_body(clean, "adventurekey", run_loc_floor_bottom_left)
	allocated += H
	TEST_ASSERT(!isdwarf(H), "a human adventurer is human")
	TEST_ASSERT_EQUAL(H.real_name, "Ada Reeve", "the body has the sheet's name")
	TEST_ASSERT_EQUAL(H.get_skill_level(/datum/skill/melee/sword), SKILL_LEVEL_COMPETENT, "the body has the sheet's skills")
	TEST_ASSERT(H.stat != CONSCIOUS, "it sleeps until its player comes")
	H.update_blindness()
	fortress_wake_dwarf(H)
	TEST_ASSERT(!length(H.client_colours), "waking up brings back all colour")
	TEST_ASSERT(locate(/obj/item/stack/bandage) in H.GetAllContents(), "it carries a pack")
	TEST_ASSERT_EQUAL(H.fortress_profession, "Swordsman", "a human's trade reads as a human's")

	var/list/record = SSworld_save.save_dwarf(H)
	var/mob/living/carbon/human/again = SSworld_save.load_dwarf(json_decode(json_encode(record)))
	allocated += again
	TEST_ASSERT(!isdwarf(again), "a saved human comes back human")
	TEST_ASSERT_EQUAL(again.real_name, "Ada Reeve", "with their name")

/// A goblin adventurer: raised in a town, an enemy to other goblins, understood by the party, never
/// hungry, and still a goblin after a save.
/datum/unit_test/adventurer_goblin

/datum/unit_test/adventurer_goblin/proc/check(mob/living/carbon/human/H, when)
	TEST_ASSERT(isgoblin(H), "[when]: a goblin")
	TEST_ASSERT_EQUAL(H.real_name, "Snagub Reeve", "[when]: with their name")
	TEST_ASSERT(!("goblin" in H.faction), "[when]: not on the goblins' side")
	for(var/language in list(/datum/language/common, /datum/language/dwarven))
		TEST_ASSERT(H.can_speak_language(language), "[when]: speaks [language]")
	TEST_ASSERT(!H.can_speak_language(/datum/language/goblin), "[when]: grew up without Goblin")
	TEST_ASSERT_EQUAL(H.get_skill_level(/datum/skill/melee/sword), SKILL_LEVEL_COMPETENT, "[when]: with their skills")

/datum/unit_test/adventurer_goblin/Run()
	var/list/sheet = adventurer_check_sheet(list("name" = "Snagub Reeve", "race" = "goblin", "gender" = "female", "background" = "hero", "profession" = "Swordsdwarf", "skills" = list("sword" = SKILL_LEVEL_COMPETENT)))
	TEST_ASSERT(islist(sheet), "a goblin may set out")
	var/mob/living/carbon/human/H = adventurer_make_body(sheet, "goblinkey", run_loc_floor_bottom_left)
	allocated += H
	check(H, "new")
	var/mob/living/carbon/human/again = SSworld_save.load_dwarf(json_decode(json_encode(SSworld_save.save_dwarf(H))))
	allocated += again
	again.adventurer = TRUE
	check(again, "loaded")
	fortress_wake_dwarf(again)

	// Whom an enemy goblin goes for, and whom the townspeople do not.
	var/turf/near = get_step(run_loc_floor_bottom_left, EAST)
	var/mob/living/carbon/human/species/goblin/raider = allocate(/mob/living/carbon/human/species/goblin, near)
	raider.ai_controller = new /datum/ai_controller/goblin/home(raider)
	raider.ai_controller.set_ai_status(AI_STATUS_OFF)
	TEST_ASSERT("goblin" in raider.faction, "a raider is on the goblins' side")
	var/datum/ai_controller/goblin/home/controller = raider.ai_controller
	TEST_ASSERT(again in controller.seen(), "a raider goes for a goblin adventurer")
	var/mob/living/simple_animal/hostile/troll/troll = allocate(/mob/living/simple_animal/hostile/troll, near)
	troll.toggle_ai(AI_OFF)
	troll.faction = list("goblin")
	TEST_ASSERT(troll.CanAttack(again), "so does the goblins' troll")
	TEST_ASSERT(troll.faction_check_mob(raider), "which leaves the raider alone")
	var/mob/living/carbon/human/guard = adventure_make_person(near, "dwarf", MALE, "Guard", /datum/outfit/dwarf/speardwarf)
	allocated += guard
	var/list/threats = dwarf_ai_threats(guard)
	TEST_ASSERT(raider in threats, "a guard fights the raider")
	TEST_ASSERT(!(again in threats), "and not the goblin adventurer")
	TEST_ASSERT(raider in dwarf_ai_threats(again), "a goblin adventurer nobody plays fights the raider")

	// No need of food or drink, and blood comes back.
	again.set_nutrition(0)
	again.set_hydration(0)
	again.blood_volume = BLOOD_VOLUME_NORMAL - 50
	again.dna.species.handle_digestion(again, 2, 1)
	TEST_ASSERT(again.nutrition > NUTRITION_LEVEL_HUNGRY, "a goblin is never hungry")
	TEST_ASSERT(again.hydration > HYDRATION_LEVEL_THIRSTY, "nor thirsty")
	var/blood = again.blood_volume
	again.handle_blood(2, 1)
	TEST_ASSERT(again.blood_volume > blood, "their blood comes back")

	TEST_ASSERT_EQUAL(adventure_race_of(again), "goblin", "who settles down stays a goblin")
	TEST_ASSERT(length(adventure_random_name("goblin", again)), "goblins have names of their own")

	// A world made without goblins.
	var/datum/fortress_world/old_world = GLOB.fortress_world
	var/datum/fortress_world/made = new
	made.params_used = list("values" = list("race_goblin" = 0))
	GLOB.fortress_world = made
	var/list/without = adventurer_races_here()
	made.params_used["values"]["race_goblin"] = 1
	var/list/with_goblins = adventurer_races_here()
	GLOB.fortress_world = old_world
	TEST_ASSERT(!("goblin" in without), "a world without goblins has no goblin adventurers")
	TEST_ASSERT("goblin" in with_goblins, "a world with goblins has them")

/// The lobby's side: an adventure begins in a peaceful settlement, takes in what the
/// slot saved, travels, keeps the places behind it and ends when nobody is left.
/datum/unit_test/adventure_store
	var/root = "data/test_adventures/"
	var/datum/fortress_world/old_world

/datum/unit_test/adventure_store/proc/write_save(datum/fortress_store/store, datum/fortress_record/record, list/changes)
	var/list/adventure = record.adventure
	var/list/saved = list("visit" = adventure["visit"], "stamp" = "[rand(1, 999999)]", "party" = adventure["party"], "companions" = list(), "quests" = adventure["quests"],
		"coin" = 55, "renown" = 3, "minutes" = 20, "leaving" = TRUE, "over" = FALSE, "lost" = list(), "deeds" = list(), "cleared" = FALSE)
	for(var/key in changes)
		saved[key] = changes[key]
	rustg_file_write(json_encode(saved), "[root][record.id]/save/adventure.json")
	rustg_file_write("done", "[root][record.id]/save/complete.txt")

/datum/unit_test/adventure_store/Run()
	fdel(root)
	old_world = GLOB.fortress_world
	var/datum/world_params/params = new
	params.set_size(33)
	var/datum/fortress_world/made
	var/start = 0
	var/target = 0
	for(var/seed in 4242 to 4260)
		var/datum/fortress_world/candidate = new
		if(candidate.generate(params, seed))
			continue
		start = 0
		target = 0
		for(var/list/site in candidate.sites)
			if(!candidate.is_peaceful_settlement(site))
				continue
			var/list/roads = candidate.road_distances(site["tile"])
			for(var/list/other in candidate.sites)
				if(roads[other["tile"]] && (other["type"] in list("tower", "cave")))
					start = site["tile"]
					target = other["tile"]
					break
			if(start)
				break
		if(start)
			made = candidate
			break
	TEST_ASSERT(made, "a small world has a peaceful settlement with a tower or a cave by road")
	made.stamp = "adventuretest"
	GLOB.fortress_world = made

	var/datum/fortress_store/store = new
	store.root = root
	store.load()
	var/start_x = made.tile_x(start)
	var/start_y = made.tile_y(start)
	TEST_ASSERT(istext(store.create_adventure("Lost Band", "leadkey", list(), made, made.tile_x(target), made.tile_y(target))), "an adventure does not begin among foes")
	var/datum/fortress_record/record = store.create_adventure("Lost Band", "leadkey", list("friendkey"), made, start_x, start_y)
	TEST_ASSERT(istype(record), "an adventure begins in a settlement")
	TEST_ASSERT(istext(store.create_adventure("Second Band", "leadkey", list(), made, start_x, start_y)), "one adventure per leader")
	TEST_ASSERT(!store.at_lead_limit("leadkey"), "an adventure leaves room to lead a fortress")
	TEST_ASSERT(!length(store.occupied(made)), "a party takes no land")
	TEST_ASSERT(!record.admits("strangerkey"), "strangers ask to join")
	TEST_ASSERT_EQUAL(length(record.adventure["party"]), 2, "every member brings an adventurer")
	TEST_ASSERT(length(record.adventure["offers"]), "people have work for the party")
	var/datum/embark_site/check = new
	var/error = check.load(record.slot_config())
	TEST_ASSERT(isnull(error), "the slot's config is a valid site: [error]")
	TEST_ASSERT_EQUAL(check.adventure["place"]["kind"], "settlement", "the slot knows the place")

	// A park without setting out changes nothing but what was saved.
	record.state = FORTRESS_STATE_PARKED
	write_save(store, record, list("leaving" = FALSE))
	TEST_ASSERT(store.adventure_absorb(record), "the lobby takes in the save")
	TEST_ASSERT(!store.adventure_absorb(record), "once")
	TEST_ASSERT_EQUAL(record.adventure["coin"], 55, "the purse is kept")
	TEST_ASSERT(istext(store.adventure_travel(record, made.tile_x(target), made.tile_y(target))), "a party that did not set out can't travel")

	// Set out with one dead, one alive.
	var/list/party = list("leadkey" = list("brute" = 40, "burn" = 0, "nutrition" = 400, "hydration" = 400))
	write_save(store, record, list("party" = party, "deeds" = list("A deed was done."), "lost" = list(list("key" = "friendkey", "name" = "Old Friend", "race" = "human", "gender" = "male", "how" = "retired"))))
	TEST_ASSERT(store.adventure_absorb(record), "the lobby takes in the next save")
	TEST_ASSERT(record.on_the_road(), "the party waits for its leader")
	TEST_ASSERT_EQUAL(length(made.retired), 1, "who settled down lives on in the world")
	var/list/last_event = made.history[length(made.history)]
	TEST_ASSERT_EQUAL(last_event["text"], "A deed was done.", "the world remembers deeds")
	TEST_ASSERT(isnull(store.adventure_travel(record, made.tile_x(target), made.tile_y(target))), "the party travels")
	TEST_ASSERT_EQUAL(record.adventure["visit"], 2, "a new visit begins")
	TEST_ASSERT_EQUAL(record.state, FORTRESS_STATE_QUEUED, "and waits for a slot")
	TEST_ASSERT(record.adventure["party"]["leadkey"]["brute"] < 40, "wounds heal on the road")
	TEST_ASSERT(islist(record.adventure["party"]["friendkey"]["sheet"]), "who lost an adventurer brings a new one")
	TEST_ASSERT(fexists("[root][record.id]/places/[start_x]-[start_y]/complete.txt"), "the place behind is kept")
	TEST_ASSERT(!fexists("[root][record.id]/save/complete.txt"), "a new place starts fresh")

	// Clear it and go home: the settlement comes back as it was left.
	record.state = FORTRESS_STATE_PARKED
	write_save(store, record, list("cleared" = TRUE))
	store.adventure_absorb(record)
	var/list/cleared = made.site_on(target)
	TEST_ASSERT_EQUAL(cleared["type"], "ruin", "a cleared place stands empty")
	var/list/emptied = made.adventure_place(made.tile_x(target), made.tile_y(target))
	TEST_ASSERT(emptied["emptied"] && (emptied["kind"] in list("tower", "cave")), "and keeps its shape, not a village's")
	for(var/list/quest in made.quest_offers(start, made.road_distances(start), list()))
		TEST_ASSERT(quest["kind"] != "recover" || quest["place"] != cleared["name"], "nobody lost a keepsake there")
	TEST_ASSERT(isnull(store.adventure_travel(record, start_x, start_y)), "the party goes back")
	TEST_ASSERT(fexists("[root][record.id]/save/complete.txt"), "to the place it left")
	TEST_ASSERT_EQUAL(length(record.adventure["place"]["residents"]), 1, "where a friend settled down")

	var/datum/fortress_store/reloaded = new
	reloaded.root = root
	reloaded.load()
	var/datum/fortress_record/again = reloaded.get(record.id)
	TEST_ASSERT(again?.adventure, "an adventure loads again")
	TEST_ASSERT_EQUAL(again.adventure["visit"], 3, "where it was")

	write_save(store, record, list("over" = TRUE, "party" = list(), "leaving" = FALSE))
	TEST_ASSERT(isnull(store.slot_report(record.id, FORTRESS_STATE_PARKED, null)), "the host parks the last visit")
	TEST_ASSERT(!store.records[record.id], "an adventure with nobody left is over")

/datum/unit_test/adventure_store/Destroy()
	GLOB.fortress_world = old_world
	fdel(root)
	return ..()

/// The slot's side: quests are taken, done and paid, companions hired, members lost.
/datum/unit_test/adventure_state

/datum/unit_test/adventure_state/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/adventure_state/A = new
	GLOB.adventure = A
	var/list/offer = list("id" = "slay-5-1", "kind" = "slay", "text" = "Slay Urthog.", "x" = 9, "y" = 9, "place" = "Ash Cave", "target" = "Urthog",
		"home_x" = 1, "home_y" = 1, "home" = "Craggford", "coin" = 100, "renown" = 8)
	var/list/block = list("visit" = 1, "place" = list("kind" = "settlement", "name" = "Craggford", "race" = "human", "peaceful" = TRUE, "x" = 1, "y" = 1, "text" = "Craggford"),
		"party" = list("onekey" = list("sheet" = adventurer_default_sheet()), "twokey" = list("sheet" = adventurer_default_sheet())),
		"companions" = list(), "quests" = list(), "offers" = list(offer), "rumours" = list(), "coin" = 80, "renown" = 0)
	TEST_ASSERT(isnull(adventure_check(block)), "the block is valid")
	A.load(block, "onekey", null)
	A.centre = run_loc_floor_bottom_left
	A.arrival = run_loc_floor_bottom_left
	fort.adventure_place = list("built" = TRUE, "met" = TRUE, "foes" = list(), "residents" = list())
	for(var/key in A.party)
		allocated += A.place_member(key)
	TEST_ASSERT_EQUAL(length(A.living_members()), 2, "the party stands in the world")
	TEST_ASSERT(isnull(A.join_refusal("onekey")), "a member goes in")
	TEST_ASSERT(A.join_refusal("otherkey"), "a stranger does not")
	TEST_ASSERT_EQUAL(fortress_waiting_dwarf("onekey"), A.bodies["onekey"], "and wakes in their adventurer")

	TEST_ASSERT(A.accept_quest("slay-5-1"), "an offered quest is taken")
	TEST_ASSERT(!A.accept_quest("slay-5-1"), "once")
	var/list/quest = A.quest_by_id("slay-5-1")
	TEST_ASSERT(!A.pay_quest(quest), "nobody pays for a quest not done")
	A.beast_died("Urthog")
	TEST_ASSERT_EQUAL(quest["state"], "done", "slaying the beast does it")
	TEST_ASSERT(A.pay_quest(quest), "the giver pays")
	TEST_ASSERT_EQUAL(A.coin, 180, "into the party's purse")

	var/list/resident = list("name" = "", "race" = "human", "gender" = "male", "role" = "wanderer")
	fort.adventure_place["residents"] += list(resident)
	var/mob/living/carbon/human/wanderer = A.spawn_resident(resident, run_loc_floor_bottom_left)
	allocated += wanderer
	TEST_ASSERT(resident["name"], "people get a name that is kept")
	TEST_ASSERT(isnull(A.hire(wanderer)), "a wanderer joins for coins")
	TEST_ASSERT(wanderer in A.companions, "and follows the party")
	TEST_ASSERT(!length(fort.adventure_place["residents"]), "and no longer lives here")
	TEST_ASSERT(A.coin < 180, "for a price")

	var/mob/living/simple_animal/hostile/undead/foe = A.spawn_foe("skeleton", run_loc_floor_bottom_left)
	allocated += foe
	fort.adventure_place["foes"] = list("skeleton" = 1)
	TEST_ASSERT(!SSworld_save.keep_animal(foe), "a foe is counted, not saved as an animal")
	var/list/clearing = list("id" = "clear-1-1", "kind" = "clear", "text" = "Clear it.", "x" = 1, "y" = 1, "place" = "Craggford", "home_x" = 5, "home_y" = 5, "home" = "Elsewhere", "coin" = 10, "renown" = 1, "state" = "open")
	A.quests += list(clearing)
	TEST_ASSERT(!A.check_cleared(), "a place with foes is not cleared")
	foe.death()
	TEST_ASSERT(A.check_cleared(), "it is once they are dead")
	TEST_ASSERT_EQUAL(clearing["state"], "done", "and that does the quest to clear it")

	// What is bought and sold is seen going from hand to hand.
	var/list/keeper = list("name" = "", "race" = "human", "gender" = "female", "role" = "trader")
	fort.adventure_place["residents"] += list(keeper)
	var/mob/living/carbon/human/trader = A.spawn_resident(keeper, get_step(run_loc_floor_bottom_left, EAST))
	allocated += trader
	var/mob/living/carbon/human/buyer = allocate(/mob/living/carbon/human, run_loc_floor_bottom_left)
	var/datum/adventure_talk/talk = new(buyer, trader)
	var/datum/tgui/window = new(buyer, talk, "_AdventureTalk")
	window.status = UI_INTERACTIVE
	var/good = adventure_goods()[1]
	A.coin = 500
	TEST_ASSERT(talk.ui_act("buy", list("id" = good), window), "a ware is bought")
	TEST_ASSERT_EQUAL(A.coin, 500 - adventure_good_price(good), "for its price")
	var/obj/item/bought = buyer.get_active_held_item() || buyer.get_inactive_held_item()
	TEST_ASSERT(istype(bought, adventure_goods()[good][3]), "and is in the buyer's hand")
	TEST_ASSERT_EQUAL(passing(buyer.loc), 1, "the purse goes over")
	TEST_ASSERT_EQUAL(passing(trader.loc), 1, "and the ware comes back")
	if(buyer.get_active_held_item() != bought)
		buyer.swap_hand()
	TEST_ASSERT(talk.ui_act("sell", list(), window) && QDELETED(bought), "it can be sold again")
	TEST_ASSERT_EQUAL(passing(buyer.loc) + passing(trader.loc), 4, "which is seen as well")
	qdel(window)
	qdel(talk)
	fort.adventure_place["residents"] = list()

	A.place["beast"] = "Urthog"
	A.place["beast_kind"] = "dragon"
	var/mob/living/simple_animal/hostile/cave_dragon/megabeast/beast = A.spawn_foe("beast", run_loc_floor_bottom_left)
	allocated += beast
	var/full_health = beast.maxHealth
	A.size_beast()
	TEST_ASSERT(beast.maxHealth < full_health && beast.health == beast.maxHealth, "a beast in its lair matches the party")

	var/mob/living/carbon/human/one = A.bodies["onekey"]
	one.death()
	TEST_ASSERT(A.join_refusal("onekey"), "a dead adventurer is dead")
	TEST_ASSERT(A.may_lead(null) == FALSE && !A.party["onekey"], "and out of the party")
	var/list/saved = A.save_data()
	TEST_ASSERT_EQUAL(length(saved["lost"]), 1, "the lobby hears who was lost")
	TEST_ASSERT_EQUAL(length(saved["companions"]), 1, "companions travel along")

	var/datum/adventure_state/later = new
	var/list/companions = later.load(json_decode(json_encode(block)), "onekey", json_decode(json_encode(saved)))
	TEST_ASSERT_EQUAL(length(companions), 1, "a saved visit brings the companions back")
	TEST_ASSERT(!later.party["onekey"], "and leaves the dead out")
	TEST_ASSERT_EQUAL(later.coin, A.coin, "with the purse as it was")

/// How many pictures of things on their way set off from T.
/datum/unit_test/adventure_state/proc/passing(turf/T)
	. = 0
	for(var/obj/effect/temp_visual/carried_off/picture in T)
		.++

/datum/unit_test/adventure_state/Destroy()
	GLOB.adventure = null
	GLOB.fortress.adventure_place = null
	return ..()

/// Every ware a trader sells can be made and costs more than it sells for.
/datum/unit_test/adventure_goods

/datum/unit_test/adventure_goods/Run()
	for(var/id in adventure_goods())
		var/obj/item/I = adventure_make_good(id, run_loc_floor_bottom_left)
		allocated += I
		TEST_ASSERT(istype(I), "[id] can be made")
		TEST_ASSERT(adventure_good_price(id) > adventure_sell_price(I), "[id] is no way to make money")

/// Walking AIs find a way to a target (the pathfinder's mover).
/datum/unit_test/pathfinder_mover

/datum/unit_test/pathfinder_mover/Run()
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	var/turf/goal = get_step(get_step(run_loc_floor_bottom_left, EAST), NORTHEAST)
	H.forceMove(run_loc_floor_bottom_left)
	TEST_ASSERT(length(get_path_to(H, goal, 30)), "a path across open floor")

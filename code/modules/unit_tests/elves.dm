/// Elves have a body, ears and clothes of their own, and it shows on everybody who is one.
/datum/unit_test/elves

/// The metal in thing or in what it holds, or null.
/datum/unit_test/elves/proc/metal_in(obj/thing)
	var/static/list/metals = list(/datum/material/iron, /datum/material/pig_iron, /datum/material/steel, /datum/material/silver, /datum/material/lead, /datum/material/platinum,
		/datum/material/tin, /datum/material/aluminum, /datum/material/adamantine, /datum/material/bronze, /datum/material/copper, /datum/material/gold)
	var/list/made_of = islist(thing.materials) ? thing.materials : list("all" = thing.materials)
	for(var/part in made_of)
		if(made_of[part] in metals)
			return made_of[part]
	for(var/obj/inside in thing.contents)
		. = metal_in(inside)
		if(.)
			return

/// TRUE when H's ears are drawn, on hair or without.
/datum/unit_test/elves/proc/ears_seen(mob/living/carbon/human/H)
	var/list/hair = H.overlays_standing[HAIR_LAYER]
	if(!islist(hair))
		hair = list(hair)
	for(var/mutable_appearance/look as anything in hair)
		if(look?.icon_state == "elf_ears")
			return TRUE
	return FALSE

/datum/unit_test/elves/Run()
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human/species/elf)
	TEST_ASSERT(iself(H) && !isdwarf(H) && !ishumanbasic(H), "an elf is an elf")

	// The body, for both sexes.
	for(var/part in list("chest_m", "chest_f", "head_m", "head_f", "l_arm", "r_arm", "l_hand", "r_hand", "l_leg", "r_leg"))
		TEST_ASSERT(icon_exists('icons/mob/human_parts_greyscale.dmi', "elf_[part]"), "elf_[part] is drawn")
	for(var/build in list(MALE, FEMALE))
		H.gender = build
		H.body_type = build
		H.dna.species.suit_looks(H)
		TEST_ASSERT(H.hairstyle in elf_hairstyles(build), "a [build] elf has an elf's hair")
		TEST_ASSERT_EQUAL(H.facial_hairstyle, "Shaved", "and no beard")
		H.update_body_parts()
		var/seen = FALSE
		for(var/image/part as anything in H.overlays_standing[BODYPARTS_LAYER])
			seen ||= part.icon_state == "elf_chest_[build == FEMALE ? "f" : "m"]"
		TEST_ASSERT(seen, "a [build] elf's own chest is shown")
	for(var/style in elf_hairstyles(FEMALE))
		TEST_ASSERT(GLOB.hairstyles_list[style], "[style] is a hairstyle")

	// The ears show with every hair style, and hats hide them.
	for(var/style in GLOB.hairstyles_list)
		H.hairstyle = style
		H.update_hair()
		TEST_ASSERT(ears_seen(H), "ears show with [style]")
	for(var/hat_type in list(/obj/item/clothing/head/leather_helmet, /obj/item/clothing/head/light_plate, /obj/item/clothing/head/heavy_plate, /obj/item/reagent_containers/glass/bucket, /obj/item/clothing/head/crown))
		var/obj/item/hat = allocate(hat_type)
		H.equip_to_slot_or_del(hat, ITEM_SLOT_HEAD)
		TEST_ASSERT_EQUAL(H.head, hat, "[hat_type] is put on")
		TEST_ASSERT_EQUAL(ears_seen(H), hat_type == /obj/item/clothing/head/crown, "ears under [hat_type]")
		H.dropItemToGround(hat, TRUE)
		TEST_ASSERT(ears_seen(H), "the ears are back without [hat_type]")
	H.set_species(/datum/species/human)
	TEST_ASSERT(!ears_seen(H), "a human has none of them")
	H.set_species(/datum/species/elf)

	// Everything an elf may wear is drawn for their build.
	var/list/outfits = list(/datum/outfit/war_soldier/elf, /datum/outfit/war_captain/elf, /datum/outfit/captive)
	for(var/trade in embark_professions())
		outfits += embark_professions()[trade]
	for(var/role in list("leader", "trader", "bowyer", "guard", "wanderer", "gardener", "woodcutter", "herder", "performer"))
		outfits |= elf_outfit(role)
	for(var/outfit in outfits)
		var/mob/living/carbon/human/wearer = allocate(/mob/living/carbon/human/species/elf)
		wearer.equipOutfit(outfit)
		var/list/layers = list("[ITEM_SLOT_ICLOTHING]" = UNIFORM_LAYER, "[ITEM_SLOT_OCLOTHING]" = SUIT_LAYER, "[ITEM_SLOT_FEET]" = SHOES_LAYER, "[ITEM_SLOT_GLOVES]" = GLOVES_LAYER)
		for(var/slot in layers)
			var/obj/item/I = wearer.get_item_by_slot(text2num(slot))
			if(!I)
				continue
			var/mutable_appearance/worn = wearer.overlays_standing[layers[slot]]
			TEST_ASSERT(worn && findtext(worn.icon_state, "_elf"), "[I] of [outfit] is cut for an elf, not [worn?.icon_state]")
			TEST_ASSERT(icon_exists(worn.icon, worn.icon_state), "[worn.icon_state] is drawn")
		if(ispath(outfit, /datum/outfit/elf) || ispath(outfit, /datum/outfit/war_soldier/elf) || ispath(outfit, /datum/outfit/war_captain/elf))
			for(var/obj/item/I in wearer.held_items + wearer.get_equipped_items())
				TEST_ASSERT(!metal_in(I), "[I] of [outfit] has no [metal_in(I)]")

	// A head that comes off is an elf's too.
	var/obj/item/bodypart/head/head = H.get_bodypart(BODY_ZONE_HEAD)
	head.drop_limb()
	allocated += head
	var/ears = FALSE
	for(var/image/look as anything in head.get_limb_icon(TRUE))
		ears ||= look.icon_state == "elf_ears"
	TEST_ASSERT(ears, "the ears go with the head")

/// What an elf holds goes with the hand: it is drawn as high as their hands are, and turns with them.
/datum/unit_test/fortress_limbs/elves/Run()
	var/mob/living/carbon/human/H = seen_person(locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z), /datum/species/elf)
	var/obj/item/tool = allocate(/obj/item/smithing_hammer)
	H.put_in_active_hand(tool)
	var/mutable_appearance/standing = H.overlays_standing[HANDS_LAYER][1]
	var/higher = H.dna.species.offset_features[OFFSET_HANDS][2]
	TEST_ASSERT_EQUAL(standing.pixel_z, higher, "a tool is held in an elf's hand, not a dwarf's")
	for(var/way in GLOB.cardinals)
		H.setDir(way)
		TEST_ASSERT(H.limb_work_for("hammer", 2 SECONDS), "an elf works on moving limbs")
		var/obj/effect/limb_rig/person/rig = H.limb_rig
		var/s = H.limb_left() ? "l" : "r"
		var/obj/effect/limb_piece/piece = rig.pieces["[s]_held"]
		var/mutable_appearance/shown = new(piece.overlays[1])
		TEST_ASSERT_EQUAL(shown.transform.f, higher, "the transform lifts the tool, so that it turns with the hand")
		TEST_ASSERT(!shown.pixel_y && !shown.pixel_z, "and no offset does as well")
		TEST_ASSERT(rig.holds[s] && abs(rig.holds[s][2] - rig.joints.fist_y) <= 3, "it is taken by the handle, where the fist is")
		qdel(rig)

/// Elf adventurers and citizens come back from a save as elves, and those saved as humans before
/// there were elves stay as they were.
/datum/unit_test/elves/saved/Run()
	var/list/sheet = adventurer_check_sheet(list("name" = "Cacame Reeve", "race" = "elf", "gender" = "female", "background" = "hero", "profession" = "Speardwarf", "skills" = list("bow" = SKILL_LEVEL_COMPETENT)))
	TEST_ASSERT(islist(sheet), "an elf may set out")
	var/mob/living/carbon/human/H = adventurer_make_body(sheet, "elfkey", run_loc_floor_bottom_left)
	allocated += H
	TEST_ASSERT(iself(H), "and is one")
	TEST_ASSERT_EQUAL(H.fortress_profession, "Spearman", "their trade reads as a human's does")
	TEST_ASSERT_EQUAL(H.get_skill_level(/datum/skill/ranged/bow), SKILL_LEVEL_COMPETENT, "with their skills")
	var/list/record = json_decode(json_encode(SSworld_save.save_dwarf(H)))
	var/mob/living/carbon/human/again = SSworld_save.load_dwarf(record)
	allocated += again
	TEST_ASSERT(iself(again), "a saved elf comes back an elf")
	TEST_ASSERT_EQUAL(again.hairstyle, H.hairstyle, "with their hair")
	TEST_ASSERT(ears_seen(again), "and their ears")
	TEST_ASSERT_EQUAL(adventure_race_of(again), "elf", "who settles down stays an elf")
	TEST_ASSERT(length(adventure_random_name("elf", again)), "elves have names of their own")

	record["species"] = "human"
	var/mob/living/carbon/human/old = SSworld_save.load_dwarf(record)
	allocated += old
	TEST_ASSERT(ishumanbasic(old), "a body saved as a human stays human")
	TEST_ASSERT_EQUAL(old.real_name, "Cacame Reeve", "under their name")

	// A world made without elves.
	var/datum/fortress_world/old_world = GLOB.fortress_world
	var/datum/fortress_world/made = new
	made.params_used = list("values" = list("race_elf" = 0))
	GLOB.fortress_world = made
	var/list/without = adventurer_races_here()
	made.params_used["values"]["race_elf"] = 1
	var/list/with_elves = adventurer_races_here()
	GLOB.fortress_world = old_world
	TEST_ASSERT(!("elf" in without), "a world without elves has no elf adventurers")
	TEST_ASSERT("goblin" in without, "but its goblins")
	TEST_ASSERT("elf" in with_elves, "a world with elves has them")

/// A town of elves: a bowyer and a weaver at their work, no metal in the shops, and an older town's
/// people turned into elves.
/datum/unit_test/adventure_town_life/elves

/datum/unit_test/adventure_town_life/elves/build_corner()
	A = adventure_level("settlement")
	A.place["race"] = "elf"
	A.place["peaceful"] = TRUE
	A.coin = 500
	var/datum/place_plan/town/plan = new(new /datum/adventure_dice(7), 16)
	plan.lay_square()
	plan.lay_roads()
	plan.lay_stalls(2)
	TEST_ASSERT(plan.place("smithy", 8, 6, 2, -8, 8, 3, GLOB.cardinals - NORTH), "room for a bowyer")
	TEST_ASSERT(plan.place("house", 7, 6, 3, 8, 8, 3), "room for a house")
	TEST_ASSERT(plan.place("house", 6, 5, 2, 0, -9, 4), "room for another")
	TEST_ASSERT(plan.place("yard", 7, 5, 3, 9, -9, 7), "room for the wood yard")
	var/datum/adventure_town/town = new(A, plan)
	town.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()

/datum/unit_test/adventure_town_life/elves/Run()
	var/datum/unit_test/elves/judge = new
	build_corner()
	var/list/residents = list()
	for(var/role in list("bowyer", "weaver", "trader", "woodcutter", "guard"))
		residents += list(list("name" = "", "race" = "elf", "gender" = pick("male", "female"), "role" = role))
	// Somebody from before elves had a look, and somebody who settled down here.
	residents += list(list("name" = "Old Tom", "race" = "human", "gender" = "male", "role" = "smith", "look" = list("skin" = "albino")))
	residents += list(list("name" = "Ann Rover", "race" = "human", "gender" = "female", "role" = "retired adventurer"))
	A.make_elves_of(residents)
	TEST_ASSERT_EQUAL(residents[6]["race"], "elf", "a human saved in an elven town is an elf")
	TEST_ASSERT(!residents[6]["look"] && residents[6]["role"] != "smith", "with a new look, away from the forge")
	TEST_ASSERT_EQUAL(residents[7]["race"], "human", "whoever settled here stays as they are")
	GLOB.fortress.adventure_place["residents"] = residents
	TEST_ASSERT(("bowyer" in A.settlement_roles()) && !("smith" in A.settlement_roles()), "elves have a bowyer and no smith")
	TEST_ASSERT(!(locate(/obj/structure/forge) in range(20, A.centre)), "and no forge")
	TEST_ASSERT(locate(/obj/structure/loom) in range(20, A.centre), "there is a loom in a house")
	A.town = new(A, GLOB.fortress.adventure_place["plan"])
	var/datum/town_life/town = A.town
	town.always_watched = TRUE
	town.settle(residents)
	town.stock_stalls(residents)
	for(var/list/resident as anything in residents)
		A.spawn_resident(resident)
	for(var/role in list("bowyer", "weaver", "trader", "woodcutter", "guard", "villager"))
		var/mob/living/carbon/human/one = person(role)
		TEST_ASSERT(iself(one), "the [role] is an elf")
		for(var/obj/item/I in one.held_items + one.get_equipped_items())
			TEST_ASSERT(!judge.metal_in(I), "the [role]'s [I] is not of metal")
	var/mob/living/carbon/human/guard = person("guard")
	TEST_ASSERT(dwarf_ai_ranged_weapon(guard) && dwarf_ai_ammo_for(guard, dwarf_ai_ranged_weapon(guard)), "a guard has a bow and arrows")
	TEST_ASSERT(istype(dwarf_ai_weapon(guard), /obj/item/spear), "and a spear for whoever comes close")
	TEST_ASSERT(dwarf_ai_tool(person("woodcutter"), TOOL_AXE), "the wood gatherer has an axe")
	// Nobody shoots through their own people.
	var/datum/ai_behavior/dwarf_fight/adventurer/fight = new
	var/mob/living/carbon/human/friend = person("villager")
	var/turf/post = get_turf(guard)
	var/turf/home = get_turf(friend)
	guard.forceMove(locate(5, 5, adventure_z))
	friend.forceMove(locate(7, 5, adventure_z))
	var/mob/living/carbon/human/foe = allocate(/mob/living/carbon/human, locate(9, 5, adventure_z))
	TEST_ASSERT(!fight.may_shoot(guard, foe), "a guard holds their arrows while a villager is in the way")
	friend.forceMove(home)
	TEST_ASSERT(fight.may_shoot(guard, foe), "and shoots when the way is clear")
	qdel(foe)
	guard.forceMove(post)

	// Wares.
	for(var/id in elf_goods())
		var/list/entry = adventure_goods()[id]
		TEST_ASSERT(entry, "[id] is something that can be sold")
		if(entry[2] == "Food and drink")
			continue
		var/obj/item/good = adventure_make_good(id, run_loc_floor_bottom_left)
		allocated += good
		TEST_ASSERT(!judge.metal_in(good), "[id] has no [judge.metal_in(good)] in it")
	for(var/role in list("trader", "grocer", "outfitter"))
		for(var/id in town.stall_goods(role))
			TEST_ASSERT(id in elf_goods(), "[id] lies on an elven [role]'s stall")
	for(var/id in town.workshop_goods())
		TEST_ASSERT(id in elf_goods(), "[id] lies at the bowyer's")
	var/mob/living/carbon/human/trader = person("trader")
	var/mob/living/carbon/human/buyer = allocate(/mob/living/carbon/human)
	buyer.forceMove(get_step(trader, SOUTH))
	var/datum/adventure_talk/talk = new(buyer, trader)
	var/datum/tgui/window = new(buyer, talk, "_AdventureTalk")
	window.status = UI_INTERACTIVE
	for(var/list/shown as anything in talk.ui_static_data(buyer)["goods"])
		TEST_ASSERT(shown["id"] in elf_goods(), "[shown["name"]] is offered by an elf")
	TEST_ASSERT(!talk.ui_act("buy", list("id" = "iron_sword"), window), "no iron is sold, whatever the window asks for")
	TEST_ASSERT_EQUAL(A.coin, 500, "nor paid for")
	TEST_ASSERT(talk.ui_act("buy", list("id" = "bow"), window), "a bow is")
	TEST_ASSERT(locate(/obj/item/gun/bow) in buyer.held_items, "and handed over")
	qdel(window)
	qdel(talk)
	buyer.forceMove(run_loc_floor_bottom_left)

	// Work.
	var/list/carved = town.goods_on("smith table")
	var/list/laid_out = town.goods_on("stall [residents[3]["stall"]]")
	var/new_bow = 0
	var/obj/item/stack/sheet/cloth/woven
	var/until = world.time + 180 SECONDS
	while(world.time < until && !(new_bow && woven))
		sleep(1 SECONDS)
		new_bow = length(town.goods_on("smith table") - carved)
		woven ||= locate() in (town.goods_on("stall [residents[3]["stall"]]") - laid_out)
	TEST_ASSERT(new_bow, "the bowyer laid something newly made on the table")
	TEST_ASSERT(woven, "the weaver took cloth to the trader")
	for(var/obj/item/I as anything in town.goods_on("smith table"))
		TEST_ASSERT(!judge.metal_in(I), "nothing forged is among it")

/// Regression tests for core PS13 gameplay audit fixes:
/// cooking/crafting/leatherworking/altar/blueprints, multi-storey isolation,
/// mobs/AI/minigames, and TGUI DM handler input safety.
/datum/unit_test/gameplay_audit_crafting

/datum/unit_test/gameplay_audit_crafting/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, base)
	dwarf.set_species(/datum/species/dwarf)

	// 1. find_recipe: empty container returns null; 2x of one ingredient cannot substitute for a missing one.
	TEST_ASSERT(isnull(find_recipe(subtypesof(/datum/cooking_recipe/bowl), list(), list())), "empty bowl must not match a recipe")
	var/obj/item/reagent_containers/glass/pan/pan = allocate(/obj/item/reagent_containers/glass/pan, base)
	new /obj/item/food/egg(pan)
	new /obj/item/food/egg(pan)
	new /obj/item/food/egg(pan)
	var/datum/cooking_recipe/pan_res = find_recipe(subtypesof(/datum/cooking_recipe/pan), pan.contents, pan.reagents.reagent_list)
	TEST_ASSERT_NOTEQUAL(pan_res?.type, /datum/cooking_recipe/pan/egg_steak, "extra eggs must not substitute for missing meat in egg_steak")

	// 2. Oven allows retrieving an uncooked pan via attack_hand when unlit.
	var/obj/structure/oven/oven = allocate(/obj/structure/oven, base)
	var/obj/item/reagent_containers/glass/cake_pan/cake_pan = allocate(/obj/item/reagent_containers/glass/cake_pan, base)
	oven.working = FALSE
	dwarf.put_in_hands(cake_pan)
	oven.attackby(cake_pan, dwarf)
	TEST_ASSERT_EQUAL(cake_pan.loc, oven, "cake pan enters unlit oven")
	oven.attack_hand(dwarf)
	TEST_ASSERT_NOTEQUAL(cake_pan.loc, oven, "attack_hand retrieves uncooked pan from oven")

	// 3. Loom preserves string material onto cloth_material.
	var/obj/structure/loom/loom = allocate(/obj/structure/loom, base)
	var/obj/item/stack/sheet/string/silk = allocate(/obj/item/stack/sheet/string, base, 5)
	silk.apply_material(/datum/material/cloth/silk)
	loom.attackby(silk, dwarf)
	TEST_ASSERT(loom.ready, "loom becomes ready after loading 5 silk strings")
	TEST_ASSERT_EQUAL(loom.cloth_material, /datum/material/cloth/silk, "loom records string material for woven cloth")

	// 4. Tannin grants skinning/logging XP and refuses sub-threshold (<4u) plank treatment.
	var/obj/item/reagent_containers/glass/cup/wooden/cup = allocate(/obj/item/reagent_containers/glass/cup/wooden, base)
	cup.reagents.add_reagent(/datum/reagent/tannin, 2)
	var/obj/item/stack/sheet/planks/planks = allocate(/obj/item/stack/sheet/planks, base, 3)
	planks.apply_material(/datum/material/wood/pine)
	dwarf.put_in_hands(planks)
	var/datum/reagent/tannin/low_tannin = cup.reagents.has_reagent(/datum/reagent/tannin)
	low_tannin.expose_obj(planks, 2)
	TEST_ASSERT(!QDELETED(planks) && planks.amount == 3, "tannin under 4u must not consume planks")
	cup.reagents.add_reagent(/datum/reagent/tannin, 10)
	var/log_xp_before = dwarf.get_skill_exp(/datum/skill/logging)
	var/datum/reagent/tannin/tannin = cup.reagents.has_reagent(/datum/reagent/tannin)
	tannin.expose_obj(planks, 12)
	TEST_ASSERT(dwarf.get_skill_exp(/datum/skill/logging) > log_xp_before, "tannin plank treatment awards logging XP to holder")

	var/obj/item/stack/sheet/dryhide/dry = allocate(/obj/item/stack/sheet/dryhide, base)
	dry.leather_amount = 2
	dwarf.put_in_hands(dry)
	cup.reagents.add_reagent(/datum/reagent/tannin, 15)
	var/skin_xp_before = dwarf.get_skill_exp(/datum/skill/skinning)
	tannin = cup.reagents.has_reagent(/datum/reagent/tannin)
	tannin.expose_obj(dry, 15)
	TEST_ASSERT(QDELETED(dry), "tannin consumes dry hide")
	TEST_ASSERT(dwarf.get_skill_exp(/datum/skill/skinning) > skin_xp_before, "tannin dryhide treatment awards skinning XP to holder")

	// 5. Dwarf altar consumes 1 gem per sacrifice from a gem stack instead of deleting the whole stack.
	var/obj/structure/dwarf_altar/altar = allocate(/obj/structure/dwarf_altar, base)
	var/obj/item/stack/sheet/mineral/gem/diamond/gems = allocate(/obj/item/stack/sheet/mineral/gem/diamond, base, 1)
	gems.max_amount = 5
	gems.amount = 5
	dwarf.put_in_hands(gems)
	altar.attackby(gems, dwarf)
	TEST_ASSERT(!QDELETED(gems) && gems.amount == 4, "altar consumes exactly 1 gem from stack")
	TEST_ASSERT_EQUAL(altar.resources, 50, "altar grants favor for 1 diamond")

	// 6. Floor/wall blueprints do not insert null keys into req_materials and stop accepting once full.
	var/obj/structure/blueprint/floor/tiles/floor_bp = allocate(/obj/structure/blueprint/floor/tiles, base)
	var/obj/item/stack/sheet/stone/stone = allocate(/obj/item/stack/sheet/stone, base, 5)
	floor_bp.add_material(dwarf, stone)
	TEST_ASSERT(!(null in floor_bp.req_materials), "floor blueprint must not insert null key in req_materials")
	TEST_ASSERT_EQUAL(stone.amount, 4, "floor blueprint consumes 1 stone")
	floor_bp.add_material(dwarf, stone)
	TEST_ASSERT_EQUAL(stone.amount, 4, "full floor blueprint refuses additional stone")


/datum/unit_test/gameplay_audit_storeys

/datum/unit_test/gameplay_audit_storeys/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	TEST_ASSERT(A && B && C, "test floor too small")

	var/old_B_type = B.type
	var/old_C_type = C.type
	var/before_pieces = GLOB.storey_pieces_count

	// 1. Surface water Entered() does not soak a dwarf on rock storey -1 beneath it,
	//    and limb_gait() checks underground dug water instead of the surface turf.
	B.ChangeTurf(/turf/open/water)
	var/obj/structure/storey/dug/dug_a = allocate(/obj/structure/storey/dug, A, -1)
	var/obj/structure/storey/dug/dug_b = allocate(/obj/structure/storey/dug, B, -1)
	var/mob/living/carbon/human/miner = allocate(/mob/living/carbon/human, A)
	miner.set_species(/datum/species/dwarf)
	miner.set_storey(-1)
	miner.reagents.clear_reagents()
	TEST_ASSERT(miner.Move(B, EAST), "miner walks under surface water on storey -1")
	TEST_ASSERT(!miner.reagents.has_reagent(/datum/reagent/water), "surface water must not soak a mob on storey -1")
	TEST_ASSERT_EQUAL(miner.limb_gait(2), "walk", "limb_gait must not wade under surface water when on dry storey -1")
	dug_b.fluid = "water"
	TEST_ASSERT_EQUAL(miner.limb_gait(2), "wade", "limb_gait wades in underground dug water on storey -1")
	dug_b.fluid = null

	// 2. Ladder blocked helper rejects surface wall and undug rock, allows dug rock.
	C.ChangeTurf(/turf/closed/wall)
	TEST_ASSERT(storey_ladder_blocked(C, 0), "ladder blocked by dense surface wall")
	TEST_ASSERT(storey_ladder_blocked(C, -1), "ladder blocked by undug rock on storey -1")
	TEST_ASSERT(!storey_ladder_blocked(A, -1), "ladder open to dug rock on storey -1")

	// 3. Anvil within_reach works underground on storey -1 even if surrounded by surface walls.
	var/obj/structure/anvil/anvil = allocate(/obj/structure/anvil, A)
	anvil.set_storey(-1)
	miner.forceMove(B)
	TEST_ASSERT(within_reach(miner, anvil, 1), "within_reach works for adjacent underground anvil")
	var/mob/living/carbon/human/surface_mob = allocate(/mob/living/carbon/human, A)
	TEST_ASSERT(!within_reach(surface_mob, anvil, 1), "surface mob cannot reach underground anvil")

	// 4. Item limb_touch_act only detects tables on the same storey.
	var/obj/structure/table/wood/tbl = allocate(/obj/structure/table/wood, A)
	var/obj/item/stack/ore/stone/rock = allocate(/obj/item/stack/ore/stone, A)
	rock.set_storey(-1)
	TEST_ASSERT_EQUAL(rock.limb_touch_act(), "pick up", "underground item ignores surface table")
	tbl.set_storey(-1)
	TEST_ASSERT_EQUAL(rock.limb_touch_act(), "reach", "underground item detects same-storey table")

	// 5. Lightning bolt respects storey isolation.
	var/surface_burn_before = surface_mob.getFireLoss()
	var/miner_burn_before = miner.getFireLoss()
	miner.forceMove(A)
	var/obj/effect/temp_visual/lighting_bolt/bolt = new(A, -1)
	TEST_ASSERT_EQUAL(surface_mob.getFireLoss(), surface_burn_before, "underground lightning bolt must not burn surface mob")
	TEST_ASSERT(miner.getFireLoss() > miner_burn_before, "underground lightning bolt damages same-storey mob")
	if(!QDELETED(bolt))
		qdel(bolt)

	// 6. storey_dig_stairs_down rejects digging down into underground lava.
	var/obj/structure/storey/dug/lava_below = allocate(/obj/structure/storey/dug, A, -2)
	lava_below.fluid = "lava"
	TEST_ASSERT(isnull(storey_dig_stairs_down(A, -1, miner)), "cannot dig stairs down into lava")
	qdel(lava_below)

	// 7. Gate Destroy cleans up lower_gate cleanly.
	var/obj/structure/gate/wooden/gate = new(A)
	var/obj/lower = gate.lower_gate
	TEST_ASSERT(!QDELETED(lower), "gate initializes lower_gate")
	qdel(gate)
	TEST_ASSERT(QDELETED(lower), "gate Destroy qdels lower_gate")

	qdel(dug_a)
	qdel(dug_b)
	TEST_ASSERT_EQUAL(GLOB.storey_pieces_count, before_pieces, "storey piece count restored cleanly")
	B.ChangeTurf(old_B_type)
	C.ChangeTurf(old_C_type)


/datum/unit_test/gameplay_audit_mobs_ai_ui

/datum/unit_test/gameplay_audit_mobs_ai_ui/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/east = get_step(base, EAST)
	TEST_ASSERT(base && east, "test floor too small")

	// 1. Dead baby chicken and baby goat do not resurrect in grow_up().
	var/mob/living/simple_animal/chicken/baby/chick = allocate(/mob/living/simple_animal/chicken/baby, base)
	chick.death()
	chick.grow_up()
	TEST_ASSERT(!QDELETED(chick), "dead chick must not grow up into a living chicken")

	var/mob/living/simple_animal/goat/baby/kid = allocate(/mob/living/simple_animal/goat/baby, base)
	kid.death()
	kid.grow_up()
	TEST_ASSERT(!QDELETED(kid), "dead baby goat must not grow up into a living goat")

	// 2. Goat bag=TRUE with missing bag does not runtime on death or attack_hand.
	var/mob/living/simple_animal/goat/goat = allocate(/mob/living/simple_animal/goat, base)
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, base)
	dwarf.set_species(/datum/species/dwarf)
	goat.bag = TRUE
	goat.attack_hand(dwarf)
	goat.death()
	TEST_ASSERT(!goat.bag, "goat death clears bag flag safely even without bag in contents")

	// 3. Spider web sense/unsense respects storeys and unregisters cleanly on Destroy.
	var/mob/living/simple_animal/hostile/giant_spider/no_nest/spider = allocate(/mob/living/simple_animal/hostile/giant_spider/no_nest, east)
	var/obj/structure/spider/stickyweb/web = allocate(/obj/structure/spider/stickyweb, base)
	web.register_spider(CALLBACK(spider, TYPE_PROC_REF(/mob/living/simple_animal/hostile/giant_spider, on_sense)), CALLBACK(spider, TYPE_PROC_REF(/mob/living/simple_animal/hostile/giant_spider, on_unsense)))
	web.on_entered(base, dwarf, null, null)
	TEST_ASSERT(dwarf in spider.sensed_targets, "spider senses same-storey human entering web")
	web.on_exited(base, dwarf, EAST)
	TEST_ASSERT(!(dwarf in spider.sensed_targets), "spider unsenses human leaving web onto web-free tile")
	qdel(web)
	TEST_ASSERT(QDELETED(web), "stickyweb destroys cleanly without runtime")

	// 4. Dwarf AI rest behavior returns TRUE when buckling onto a hospital bed.
	var/obj/structure/bed/hospital/bed = allocate(/obj/structure/bed/hospital, east)
	var/datum/ai_behavior/dwarf_need/rest/rest_beh = new
	var/rest_ok = rest_beh.use(dwarf, null, bed)
	TEST_ASSERT(rest_ok, "dwarf_need/rest/use returns TRUE when buckling succeeds")
	TEST_ASSERT_EQUAL(dwarf.buckled, bed, "dwarf is buckled to hospital bed")
	bed.unbuckle_mob(dwarf, TRUE)
	qdel(rest_beh)

	// 5. Carpenter and tailor minigame grade calculators handle empty inputs without dividing by zero.
	var/atom/movable/screen/woodgame/line/wood_line = new
	TEST_ASSERT_EQUAL(wood_line.calculate_res_grade(dwarf, list()), 1, "carpenter minigame handles empty inputs cleanly")
	qdel(wood_line)
	var/atom/movable/screen/tailorgame/cloth/tailor_cloth = new
	TEST_ASSERT_EQUAL(tailor_cloth.calculate_res_grade(dwarf), 1, "tailor minigame handles empty points cleanly")
	qdel(tailor_cloth)

	// 6. TGUI DM input safety: skill_pref, skill_panel, emote_button, sign.
	var/old_usr = usr
	var/datum/preferences/prefs = new(null)
	prefs.skills = list()
	prefs.skill_points = 3
	prefs.skill_points_per_skill = 2
	var/datum/skill_pref/sp = new(prefs, dwarf)
	var/datum/tgui/sp_ui = new(dwarf, sp, "_SkillPrefs")
	sp_ui.process_status()
	usr = dwarf
	TEST_ASSERT(!sp.ui_act("add", list("path" = "/obj/item/pickaxe"), sp_ui, sp.ui_state(dwarf)), "skill_pref rejects non-skill path")
	TEST_ASSERT(!sp.ui_act("add", list("path" = "/datum/skill/melee"), sp_ui, sp.ui_state(dwarf)), "skill_pref rejects base melee category")
	TEST_ASSERT(!sp.ui_act("add", list("path" = null), sp_ui, sp.ui_state(dwarf)), "skill_pref rejects null path")
	TEST_ASSERT(sp.ui_act("add", list("path" = "/datum/skill/mining"), sp_ui, sp.ui_state(dwarf)), "skill_pref accepts obtainable mining skill")
	TEST_ASSERT_EQUAL(prefs.skills[/datum/skill/mining], 1, "mining skill incremented")
	TEST_ASSERT_EQUAL(prefs.skill_points, 2, "skill points decremented")
	var/mob/living/carbon/human/stranger = allocate(/mob/living/carbon/human, base)
	usr = stranger
	TEST_ASSERT(!sp.ui_act("add", list("path" = "/datum/skill/mining"), sp_ui, sp.ui_state(stranger)), "skill_pref rejects actions from another mob")
	qdel(sp_ui)
	qdel(sp)
	qdel(prefs)

	// skill_panel exposes top-level playername and removes skill by type key cleanly.
	dwarf.adjust_experience(/datum/skill/mining, 10)
	var/datum/skill_panel/panel = new(dwarf, dwarf)
	var/datum/tgui/panel_ui = new(dwarf, panel, "_SkillPanel")
	panel_ui.status = UI_INTERACTIVE
	var/list/panel_data = panel.ui_data(dwarf)
	TEST_ASSERT_EQUAL(panel_data["playername"], "[dwarf.name]", "skill_panel ui_data exposes top-level playername")
	usr = dwarf
	TEST_ASSERT(!panel.ui_act("remove_skill", list("skill" = "/obj/item/pickaxe"), panel_ui, GLOB.always_state), "skill_panel rejects non-skill path")
	TEST_ASSERT(panel.ui_act("remove_skill", list("skill" = "/datum/skill/mining"), panel_ui, GLOB.always_state), "skill_panel removes valid skill")
	TEST_ASSERT(!(/datum/skill/mining in dwarf.known_skills), "skill_panel removes skill type key from known_skills")
	qdel(panel_ui)
	qdel(panel)

	// emote_button emits key & name and rejects bogus emote actions.
	var/atom/movable/screen/emote_button/emote_btn = new
	var/datum/tgui/emote_ui = new(dwarf, emote_btn, "_EmoteMenu")
	emote_ui.status = UI_INTERACTIVE
	var/list/emote_data = emote_btn.ui_data(dwarf)
	var/list/emotes = emote_data["emotes"]
	if(length(emotes))
		TEST_ASSERT(istext(emotes[1]["key"]) && istext(emotes[1]["name"]), "emote_button emits both key and name")
	usr = dwarf
	TEST_ASSERT(!emote_btn.ui_act("emote", list("key" = "not_a_real_emote_12345"), emote_ui, GLOB.always_state), "emote_button rejects unallowlisted emote key")
	qdel(emote_ui)
	qdel(emote_btn)

	// sign sanitizes bad colors and strips HTML.
	var/obj/structure/sign/sign = allocate(/obj/structure/sign, base)
	sign.write("<b>Forge</b>", "anvil", "bogus_decal", "javascript:alert(1)")
	TEST_ASSERT(!findtext(sign.sign_text, "<") && !findtext(sign.sign_text, ">"), "sign strips HTML angle brackets")
	TEST_ASSERT_EQUAL(sign.add_decal_1, "anvil", "sign keeps valid decal")
	TEST_ASSERT_EQUAL(sign.add_decal_2, "none", "sign rejects invalid decal")
	TEST_ASSERT_EQUAL(sign.text_color, initial(sign.text_color), "sign rejects invalid color")

	usr = old_usr

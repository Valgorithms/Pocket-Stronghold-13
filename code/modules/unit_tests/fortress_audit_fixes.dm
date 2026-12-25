/// Regression tests for the fortress audit bugfix sweep.
/datum/unit_test/fortress_audit_fixes
	var/saved_wealth

/datum/unit_test/fortress_audit_fixes/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/datum/fortress_state/glob_fort = GLOB.fortress
	saved_wealth = glob_fort.created_wealth

	// 1. artifact_makers reloads as an associative map (key -> TRUE).
	var/datum/fortress_state/fort = new
	fort.artifact_makers["urist_key"] = TRUE
	var/list/saved = json_decode(json_encode(fort.save_record()))
	var/datum/fortress_state/reloaded = new
	reloaded.load_record(saved)
	TEST_ASSERT_EQUAL(reloaded.artifact_makers["urist_key"], TRUE, "artifact_makers must reload as an associative map")
	qdel(fort)
	qdel(reloaded)

	// 2. fortress_day() uses 336 days/year (28 days/month), distinct from fortress_month().
	var/datum/fortress_state/cal = new
	cal.caravan_minutes = 0
	TEST_ASSERT_EQUAL(cal.fortress_day(), 0, "minute 0 is day 0")
	TEST_ASSERT_EQUAL(cal.fortress_month(), 1, "minute 0 is month 1")
	cal.caravan_minutes = 2
	TEST_ASSERT(cal.fortress_day() > 0, "day advances within the first month")
	TEST_ASSERT_EQUAL(cal.fortress_month(), 1, "2 minutes is still month 1")
	cal.caravan_minutes = 10
	TEST_ASSERT_EQUAL(cal.fortress_day(), 28, "10 minutes is day 28")
	TEST_ASSERT_EQUAL(cal.fortress_month(), 2, "10 minutes is month 2")
	cal.caravan_minutes = CARAVAN_YEAR_MINUTES
	TEST_ASSERT_EQUAL(cal.fortress_day(), SKILL_RUST_DAYS_PER_YEAR, "one year is 336 days")
	qdel(cal)

	// 3. need_weight() maps HIGH facets (61..90) to NEED_WEIGHT_5.
	var/mob/living/carbon/human/dwarf = allocate(/mob/living/carbon/human, base)
	dwarf.set_species(/datum/species/dwarf)
	var/datum/personality_profile/profile = dwarf.ensure_personality()
	profile.facets[FACET_GREGARIOUSNESS] = 39
	TEST_ASSERT_EQUAL(dwarf.need_weight(NEED_SOCIAL), NEED_WEIGHT_1, "facet 39 maps to weight 1")
	profile.facets[FACET_GREGARIOUSNESS] = 60
	TEST_ASSERT_EQUAL(dwarf.need_weight(NEED_SOCIAL), NEED_WEIGHT_2, "facet 60 maps to weight 2")
	profile.facets[FACET_GREGARIOUSNESS] = 61
	TEST_ASSERT_EQUAL(dwarf.need_weight(NEED_SOCIAL), NEED_WEIGHT_5, "facet 61 maps to weight 5")
	profile.facets[FACET_GREGARIOUSNESS] = 74
	TEST_ASSERT_EQUAL(dwarf.need_weight(NEED_SOCIAL), NEED_WEIGHT_5, "facet 74 maps to weight 5")
	profile.facets[FACET_GREGARIOUSNESS] = 75
	TEST_ASSERT_EQUAL(dwarf.need_weight(NEED_SOCIAL), NEED_WEIGHT_5, "facet 75 maps to weight 5")
	profile.facets[FACET_GREGARIOUSNESS] = 90
	TEST_ASSERT_EQUAL(dwarf.need_weight(NEED_SOCIAL), NEED_WEIGHT_5, "facet 90 maps to weight 5")
	profile.facets[FACET_GREGARIOUSNESS] = 91
	TEST_ASSERT_EQUAL(dwarf.need_weight(NEED_SOCIAL), NEED_WEIGHT_10, "facet 91 maps to weight 10")

	// 4. Loom checks ready before consuming strings.
	var/obj/structure/loom/loom = allocate(/obj/structure/loom, base)
	var/obj/item/stack/sheet/string/strings = allocate(/obj/item/stack/sheet/string, base, 10)
	loom.ready = TRUE
	loom.attackby(strings, dwarf, null)
	TEST_ASSERT_EQUAL(strings.amount, 10, "an already-ready loom must not consume strings")
	loom.ready = FALSE
	loom.attackby(strings, dwarf, null)
	TEST_ASSERT_EQUAL(strings.amount, 5, "an unready loom consumes 5 strings to set up")
	TEST_ASSERT(loom.ready, "the loom is ready after consuming 5 strings")

	// 5. Tanning rack grants skinning XP only for dryhide and guards empty dry().
	var/obj/structure/tanning_rack/rack = allocate(/obj/structure/tanning_rack, base)
	rack.dry()
	var/obj/item/stack/sheet/wethide/hide = allocate(/obj/item/stack/sheet/wethide, base)
	rack.attackby(hide, dwarf, null)
	var/xp_before = dwarf.get_skill_exp(/datum/skill/skinning)
	rack.attack_hand(dwarf)
	TEST_ASSERT_EQUAL(dwarf.get_skill_exp(/datum/skill/skinning), xp_before, "removing wet hide must not grant skinning XP")
	TEST_ASSERT(isnull(rack.timerid), "removing wet hide clears the drying timer id")
	rack.attackby(hide, dwarf, null)
	var/wealth_before = glob_fort.created_wealth
	rack.dry()
	TEST_ASSERT(glob_fort.created_wealth > wealth_before, "drying hide records created wealth")
	TEST_ASSERT(length(rack.contents) == 1 && istype(rack.contents[1], /obj/item/stack/sheet/dryhide), "dry() converts wet hide into dry hide")
	rack.attack_hand(dwarf)
	TEST_ASSERT(dwarf.get_skill_exp(/datum/skill/skinning) > xp_before, "removing finished dry hide grants skinning XP")

	// 6. Brewery spawner respects rock storeys and links halves on that storey.
	var/turf/brew_a = locate(base.x + 2, base.y + 4, base.z)
	var/turf/brew_b = locate(base.x + 3, base.y + 4, base.z)
	var/obj/structure/storey/dug/dug_a = new(brew_a, -1)
	var/obj/structure/storey/dug/dug_b = new(brew_b, -1)
	var/obj/structure/brewery/spawner/spawner = new(brew_a, -1)
	var/obj/structure/brewery/l/brew_l = storey_locate_at(/obj/structure/brewery/l, brew_a, -1)
	var/obj/structure/brewery/r/brew_r = storey_locate_at(/obj/structure/brewery/r, brew_b, -1)
	TEST_ASSERT(brew_l && brew_r, "brewery spawner must spawn both halves on rock storey -1")
	TEST_ASSERT_EQUAL(storey_of(brew_l), -1, "brewery left half inherits storey -1")
	TEST_ASSERT_EQUAL(storey_of(brew_r), -1, "brewery right half inherits storey -1")
	TEST_ASSERT_EQUAL(brew_l.right, brew_r, "brewery left half links to right half")
	qdel(brew_l)
	if(!QDELETED(spawner))
		qdel(spawner)
	qdel(dug_a)
	qdel(dug_b)

	// 7. on_mandate_broken opens a disobeying a noble justice case.
	var/datum/fortress_state/noble_fort = new
	var/mob/living/carbon/human/mayor = allocate(/mob/living/carbon/human, base)
	mayor.real_name = "Mayor Urist"
	noble_fort.set_position(FORTRESS_POSITION_MAYOR, mayor, quiet = TRUE)
	var/datum/fortress_mandate/late = noble_fort.issue_mandate(mayor, "stone", /obj/item/stack/sheet/stone, 2)
	late.deadline = world.time - 1
	noble_fort.check_mandates()
	var/found_case = FALSE
	for(var/id in noble_fort.justice_cases)
		var/datum/justice_case/C = noble_fort.justice_cases[id]
		if(C.crime == "disobeying a noble")
			found_case = TRUE
			break
	TEST_ASSERT(found_case, "a broken mandate must open a disobeying a noble justice case")
	noble_fort.set_position(FORTRESS_POSITION_MAYOR, null)
	qdel(noble_fort)

	// 8. trade_categories includes new categories with specific subtype precedence.
	var/list/cats = trade_categories()
	for(var/needed in list("ranged weapons and ammo", "medical", "gems", "cloth and leather", "stone and wood"))
		TEST_ASSERT(needed in cats, "trade_categories must include [needed]")
	var/obj/item/stack/ore/stone/stone_ore = allocate(/obj/item/stack/ore/stone/stone, base)
	var/obj/item/stack/ore/gem/ruby/ruby_ore = allocate(/obj/item/stack/ore/gem/ruby, base)
	var/obj/item/stack/sheet/mineral/gem/diamond/cut_diamond = allocate(/obj/item/stack/sheet/mineral/gem/diamond, base)
	var/obj/item/stack/sheet/cloth/cloth = allocate(/obj/item/stack/sheet/cloth, base)
	var/obj/item/stack/sheet/leather/leather = allocate(/obj/item/stack/sheet/leather, base)
	var/obj/item/stack/bandage/bandage = allocate(/obj/item/stack/bandage, base)
	var/obj/item/gun/bow/bow = allocate(/obj/item/gun/bow, base)
	var/obj/item/storage/quiver/quiver = allocate(/obj/item/storage/quiver, base)
	TEST_ASSERT_EQUAL(trade_category(stone_ore), "stone and wood", "stone ore maps to stone and wood")
	TEST_ASSERT_EQUAL(trade_category(ruby_ore), "gems", "raw gem maps to gems")
	TEST_ASSERT_EQUAL(trade_category(cut_diamond), "gems", "cut gem maps to gems")
	TEST_ASSERT_EQUAL(trade_category(cloth), "cloth and leather", "cloth maps to cloth and leather")
	TEST_ASSERT_EQUAL(trade_category(leather), "cloth and leather", "leather maps to cloth and leather")
	TEST_ASSERT_EQUAL(trade_category(bandage), "medical", "bandage maps to medical")
	TEST_ASSERT_EQUAL(trade_category(bow), "ranged weapons and ammo", "bow maps to ranged weapons and ammo")
	TEST_ASSERT_EQUAL(trade_category(quiver), "ranged weapons and ammo", "quiver maps to ranged weapons and ammo")

	// 9. storey_dig_stairs_up refuses to dig out rock when non-rock landing above is blocked.
	var/turf/rock_tile = locate(base.x + 5, base.y + 4, base.z)
	var/turf/blocked_landing = locate(base.x + 5, base.y + 5, base.z)
	var/old_type = blocked_landing.type
	blocked_landing.ChangeTurf(/turf/closed/wall)
	dwarf.dir = NORTH
	dwarf.forceMove(locate(base.x + 5, base.y + 3, base.z))
	dwarf.set_storey(-1)
	var/obj/structure/storey/stairs/failed_stairs = storey_dig_stairs_up(rock_tile, -1, dwarf)
	TEST_ASSERT(isnull(failed_stairs), "stairs up must fail when non-rock landing above is blocked")
	TEST_ASSERT(!storey_dug(rock_tile, -1), "rock tile must not be dug when stairs up fail")
	blocked_landing.ChangeTurf(old_type)
	dwarf.set_storey(0)

	// 10. dwarf_haul_spot reuses its per-scan cache.
	var/datum/stockpile/pile = new
	pile.name = "Cache test"
	pile.kind = "food"
	pile.x1 = base.x + 1
	pile.y1 = base.y + 1
	pile.x2 = base.x + 2
	pile.y2 = base.y + 2
	pile.z = base.z
	var/list/spot_cache = list()
	var/turf/first_spot = dwarf_haul_spot(dwarf, pile, spot_cache)
	TEST_ASSERT(pile in spot_cache, "dwarf_haul_spot stores its result in spot_cache")
	TEST_ASSERT_EQUAL(dwarf_haul_spot(dwarf, pile, spot_cache), first_spot, "dwarf_haul_spot returns cached spot")
	qdel(pile)

/datum/unit_test/fortress_audit_fixes/Destroy()
	if(!isnull(saved_wealth) && GLOB.fortress)
		GLOB.fortress.created_wealth = saved_wealth
	return ..()

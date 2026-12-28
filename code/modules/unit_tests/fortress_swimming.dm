/// People in deep water (dwarfs/code/modules/liquids/swimming.dm): who swims, who tires and who drowns.
/datum/unit_test/fortress_swimming

/// The tile dx, dy from the middle of the lake.
/datum/unit_test/fortress_swimming/proc/at(dx, dy)
	RETURN_TYPE(/turf)
	return GLOB.adventure.at(dx, dy)

/datum/unit_test/fortress_swimming/proc/person(level, dx = 0, dy = 0)
	var/mob/living/carbon/human/H = adventure_make_person(at(dx, dy), "dwarf", MALE, "Urist", /datum/outfit/captive)
	allocated += H
	H.set_experience(/datum/skill/swimming, SKILL_EXP_LIST[level], TRUE)
	return H

/// Moves H back and forth in the water for so many looks. Returns after how many their head went under.
/datum/unit_test/fortress_swimming/proc/swim(mob/living/carbon/human/H, looks, dx = 0)
	for(var/i in 1 to looks)
		H.forceMove(at(dx, i % 2))
		H.swim_in_lake()
		if(H.under_water)
			return i
	return 0

/datum/unit_test/fortress_swimming/Run()
	adventure_level("ruin")
	for(var/dx in -6 to 6)
		for(var/dy in -6 to 6)
			var/turf/T = at(dx, dy)
			T.ChangeTurf(/turf/open/water)
	TEST_ASSERT(!deep_water(at(-6, 0), 0) && !deep_water(at(-5, 0), 0), "a lake is shallow by its shore")
	TEST_ASSERT(deep_water(at(-4, 0), 0) && deep_water(at(0, 0), 0), "and deep in the middle")
	TEST_ASSERT(!deep_water(at(-9, 0), 0), "grass is not")
	var/obj/structure/plank_bridge/planks = new(at(0, 0))
	TEST_ASSERT(!deep_water(at(0, 0), 0), "nobody swims on planks laid over it")
	qdel(planks)

	var/mob/living/carbon/human/clumsy = person(SKILL_LEVEL_NONE)
	TEST_ASSERT(clumsy.in_deep_water(), "somebody is in it")
	clumsy.update_turf_movespeed(clumsy.loc)
	TEST_ASSERT_EQUAL(clumsy.wading, 4, "up to the neck")
	TEST_ASSERT_EQUAL(clumsy.limb_gait(1), "swim", "and swims")
	var/slow = clumsy.swim_slowdown()
	var/poor = swim(clumsy, 30)
	TEST_ASSERT(poor && poor <= 6, "without the skill they go under soon ([poor])")
	TEST_ASSERT(clumsy.stat == CONSCIOUS && clumsy.body_position == STANDING_UP, "but they can still move")
	TEST_ASSERT(!clumsy.getOxyLoss(), "holding their breath")
	for(var/i in 1 to 8)
		clumsy.swim_in_lake()
	TEST_ASSERT(clumsy.getOxyLoss() > 0, "and then they drown")
	TEST_ASSERT(clumsy.get_skill_exp(/datum/skill/swimming) > 0, "having learned a little")
	var/oxygen = clumsy.getOxyLoss()
	clumsy.forceMove(at(-6, 0))
	clumsy.swim_in_lake()
	TEST_ASSERT_EQUAL(clumsy.getOxyLoss(), oxygen, "in the shallows they are safe")
	TEST_ASSERT(clumsy.wading == 1 && !clumsy.swim_told, "and wade up to the knees")

	var/mob/living/carbon/human/able = person(SKILL_LEVEL_COMPETENT, 1)
	TEST_ASSERT(able.swim_slowdown() < slow, "a swimmer is faster")
	var/good = swim(able, 40, 1)
	TEST_ASSERT(!good || good > poor * 2, "a swimmer lasts far longer ([good])")
	var/mob/living/carbon/human/laden = person(SKILL_LEVEL_COMPETENT, 2)
	TEST_ASSERT(laden.dares_to_swim(), "a fair swimmer dares to")
	var/light = laden.swim_effort()
	laden.equip_to_slot_or_del(new /obj/item/clothing/suit/heavy_plate(laden), ITEM_SLOT_OCLOTHING)
	laden.equip_to_slot_or_del(new /obj/item/clothing/head/heavy_plate(laden), ITEM_SLOT_HEAD)
	TEST_ASSERT(laden.swim_effort() > light * 1.8, "plate armor drags them down")
	TEST_ASSERT(!laden.dares_to_swim(), "so they don't")
	var/heavy = swim(laden, 40, 2)
	TEST_ASSERT(heavy && (!good || heavy < good), "and they go under sooner ([heavy])")

	var/mob/living/carbon/human/master = person(SKILL_LEVEL_LEGEND, 3)
	TEST_ASSERT(!swim(master, 60, 3), "a legendary swimmer never tires")
	master.Unconscious(10 SECONDS)
	master.swim_in_lake()
	TEST_ASSERT(master.under_water, "but nobody swims in a faint")
	var/mob/living/carbon/human/away = person(SKILL_LEVEL_NONE, -3)
	ADD_TRAIT(away, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	away.swim_in_lake()
	TEST_ASSERT(!away.under_water, "whoever's player is away comes to no harm")

	// Whoever isn't played stays out of it, and gets out of it.
	var/mob/living/carbon/human/walker = person(SKILL_LEVEL_COMPETENT, -5)
	TEST_ASSERT(!dwarf_ai_can_step(walker, at(-5, 0), at(-4, 0), 0, 0), "nobody walks into deep water")
	TEST_ASSERT(at(-5, 0).LinkBlockedWithAccess(at(-4, 0), walker), "goblins neither")
	walker.may_swim = TRUE
	TEST_ASSERT(dwarf_ai_can_step(walker, at(-5, 0), at(-4, 0), 0, 0), "unless they follow somebody across")
	walker.may_swim = FALSE
	walker.forceMove(at(0, 0))
	adventure_ai_take(walker, /datum/ai_controller/dwarf/companion)
	var/datum/ai_controller/dwarf/mind = walker.ai_controller
	mind.set_ai_status(AI_STATUS_OFF)
	TEST_ASSERT(dwarf_ai_leave_liquid(walker, mind), "in it, they make for the shore")
	var/turf/goal = mind.current_movement_target
	TEST_ASSERT(goal && !liquid_source_at(goal, 0), "which is dry")
	mind.CancelActions()
	// Who can't reach the one they follow on foot swims after them, until they tire.
	var/datum/ai_behavior/adventure_follow/follow = new
	follow.finish_action(mind, FALSE)
	TEST_ASSERT(walker.may_swim, "a follower swims when there is no other way")
	TEST_ASSERT(!dwarf_ai_leave_liquid(walker, mind), "and doesn't turn back")
	walker.adjustStaminaLoss(60)
	walker.swim_in_lake()
	TEST_ASSERT(dwarf_ai_leave_liquid(walker, mind) && !walker.may_swim, "but makes for the shore once tired")
	mind.CancelActions()
	QDEL_NULL(walker.ai_controller)

/datum/unit_test/fortress_swimming/Destroy()
	adventure_level_done()
	return ..()

/// Loose water over somebody's head: they swim in it as long as they can.
/datum/unit_test/fortress_liquids/swimming/Run()
	wall_in()
	var/turf/T = spot(2, 2)
	for(var/dir in GLOB.cardinals)
		get_step(T, dir).ChangeTurf(/turf/closed/wall)
	var/mob/living/carbon/human/urist = allocate(/mob/living/carbon/human, T)
	urist.set_experience(/datum/skill/swimming, SKILL_EXP_LIST[SKILL_LEVEL_LEGEND], TRUE)
	liquid_give(T, 0, LIQUID_WATER, 7)
	var/obj/effect/liquid/L = liquid_at(T, 0)
	for(var/i in 1 to 12)
		L.touch_things()
	TEST_ASSERT(!urist.getOxyLoss() && !urist.under_water, "a good swimmer keeps their head out of a flood")
	urist.set_resting(TRUE, TRUE)
	for(var/i in 1 to 8)
		L.touch_things()
	TEST_ASSERT(urist.getOxyLoss() > 0, "unless they lie down")

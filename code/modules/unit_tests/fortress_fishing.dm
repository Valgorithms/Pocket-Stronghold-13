/// Fishing: how many fish a pond holds, the fight on the server's side, waiting for a bite, cleaning, cooking, the save and
/// a dwarf without a player at the water.
/datum/unit_test/fortress_fishing
	var/turf/pond
	var/old_type
	var/list/old_spots
	var/old_season
	var/old_biggest

/datum/unit_test/fortress_fishing/Destroy()
	pond?.ChangeTurf(old_type)
	GLOB.fortress.fishing_spots = old_spots
	GLOB.fortress.fishing_season = old_season
	GLOB.fortress.biggest_fish = old_biggest
	SSfortress.can_fire = TRUE
	return ..()

/datum/unit_test/fortress_fishing/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	SSfortress.can_fire = FALSE
	old_spots = fort.fishing_spots
	old_season = fort.fishing_season
	old_biggest = fort.biggest_fish
	fort.fishing_spots = list()
	fort.biggest_fish = null
	var/turf/stand = run_loc_floor_bottom_left
	pond = locate(stand.x + 1, stand.y, stand.z)
	old_type = pond.type
	TEST_ASSERT(!fishable(pond, 0), "there is nothing to fish on dry ground")
	pond = pond.ChangeTurf(/turf/open/water)
	TEST_ASSERT(fishable(pond, 0), "there is in open water")
	var/turf/open/water/W = pond
	W.frozen = TRUE
	TEST_ASSERT(!fishable(pond, 0), "but not under ice")
	W.frozen = FALSE

	// Few fish live in a puddle, and none come back before the season is over.
	var/datum/fishing_spot/spot = fort.fishing_spot_at(pond, 0)
	TEST_ASSERT_EQUAL(spot.left, 1, "a puddle holds one fish")
	spot.left = 7
	spot.fill()
	TEST_ASSERT_EQUAL(length(spot.seen), 5, "five are seen at a time")
	for(var/i in 1 to 7)
		TEST_ASSERT(spot.take(spot.seen[1]), "fish [i] is there")
	TEST_ASSERT(!spot.left && !length(spot.seen), "then the water is empty")
	TEST_ASSERT_EQUAL(fort.fishing_spot_at(pond, 0), spot, "and stays so for the season")
	fort.fishing_season--
	TEST_ASSERT(fort.fishing_spot_at(pond, 0).left, "the next one brings new fish")
	for(var/path in fish_kinds())
		var/datum/fish_kind/kind = fish_kinds()[path]
		var/kilos = kind.new_weight()
		TEST_ASSERT(kilos >= kind.light && kilos <= kind.heavy, "[path] weighs what it should")
		TEST_ASSERT(pick_fish_kind(kind.cave).cave == kind.cave, "caves and ponds keep to their own")

	// With the window: nothing is landed that was not on the hook, or sooner than it could be.
	var/mob/living/carbon/human/fisher = allocate(/mob/living/carbon/human, stand)
	fisher.set_species(/datum/species/dwarf)
	fisher.real_name = "Urist Angler"
	GLOB.dwarf_list -= fisher
	var/obj/item/fishing_rod/rod = allocate(/obj/item/fishing_rod, stand)
	fisher.put_in_hands(rod)
	spot = fort.fishing_spot_at(pond, 0)
	spot.left = 3
	spot.seen = list()
	spot.sunken = TRUE
	spot.fill()
	TEST_ASSERT(rod.fish(fisher, pond, 0), "the rod goes over the water")
	QDEL_NULL(rod.angling)
	var/datum/angling/angling = new(fisher, rod, pond, 0)
	rod.angling = angling
	TEST_ASSERT(angling.goes_on(fisher), "the fisher stands at the water")
	var/list/data = angling.ui_data(fisher)
	TEST_ASSERT_EQUAL(length(data["fish"]), 3, "the window shows the fish")
	var/number = spot.seen[1]
	TEST_ASSERT(!angling.hook(number), "nothing bites without a line in the water")
	TEST_ASSERT(angling.cast_line(), "the line goes out")
	TEST_ASSERT(!angling.hook(number), "a hook needs time to sink")
	angling.line_out -= 5 SECONDS
	TEST_ASSERT(!angling.hook("no such fish"), "a fish that isn't there can't be hooked")
	TEST_ASSERT(angling.hook(number), "one that is can")
	TEST_ASSERT(!angling.land(), "it can't be landed at once")
	TEST_ASSERT(!angling.raise_sunken(), "nor anything else with a fish on the hook")
	angling.hooked_at -= 5 SECONDS
	spot.seen[number]["kilos"] = 4
	var/obj/item/food/fish/caught = angling.land()
	TEST_ASSERT(istype(caught) && caught.loc == stand, "the fish lies on the bank")
	TEST_ASSERT_EQUAL(caught.kilos, 4, "with the weight it had in the water")
	TEST_ASSERT_EQUAL(spot.left, 2, "and is gone from the water")
	TEST_ASSERT(!angling.line_out && !angling.hooked && !angling.land(), "one hook lands one fish")
	TEST_ASSERT_EQUAL(fort.biggest_fish?["kilos"], 4, "the biggest catch is remembered")
	TEST_ASSERT(!angling.raise_sunken(), "the bottom is out of reach of a line that is in")
	angling.cast_line()
	angling.line_out -= 5 SECONDS
	var/obj/item/find = angling.raise_sunken()
	TEST_ASSERT(find && !spot.sunken, "what lay on the bottom comes up once")
	qdel(find)

	// Sitting and waiting, as dwarves without a player do.
	fisher.set_experience(/datum/skill/fishing, SKILL_EXP_MASTER, TRUE)
	var/obj/item/food/fish/bitten
	for(var/i in 1 to 8)
		bitten = angling.wait_for_bite()
		if(bitten)
			break
	TEST_ASSERT(bitten, "somebody who waits gets a fish as well")
	TEST_ASSERT_EQUAL(spot.left, 1, "from the same water")
	fisher.dropItemToGround(rod)
	TEST_ASSERT(QDELETED(angling) && !rod.angling, "without the rod it is over")

	// The save keeps how many are left, and the biggest.
	var/list/record = json_decode(json_encode(fort.fishing_save_record(list())))
	var/season = fort.fishing_season
	var/biggest = max(4, bitten.kilos)
	fort.fishing_spots = list()
	fort.biggest_fish = null
	fort.fishing_load_record(record)
	TEST_ASSERT_EQUAL(fort.fishing_season, season, "the season comes back")
	TEST_ASSERT_EQUAL(fort.fishing_spot_at(pond, 0).left, 1, "with the fish that are left")
	TEST_ASSERT(abs(fort.biggest_fish?["kilos"] - biggest) < 0.05, "and the biggest catch") // JSON keeps fewer digits of 5.2 than DM
	fort.fishing_load_record(list())
	TEST_ASSERT(!length(fort.fishing_spots) && !fort.biggest_fish, "an older save has none")

	// From the fish to the plate.
	var/obj/item/kitchen/knife/knife = allocate(/obj/item/kitchen/knife, stand)
	fisher.put_in_hands(knife)
	TEST_ASSERT_EQUAL(caught.freshness, 40, "raw fish rots like meat")
	TEST_ASSERT_EQUAL(caught.clean(fisher, knife), 3, "a fish of 4 kg gives three fillets")
	TEST_ASSERT(QDELETED(caught), "and is used up")
	var/list/fillets = list()
	for(var/obj/item/food/slice/meat/fish/fillet in stand)
		fillets += fillet
	TEST_ASSERT_EQUAL(length(fillets), 3, "the fillets lie there")
	var/datum/cooking_recipe/R = find_recipe(subtypesof(/datum/cooking_recipe/stick), fillets.Copy(1, 3))
	TEST_ASSERT(istype(R, /datum/cooking_recipe/stick/fish_skewer), "two fillets go on a stick, got [R?.type]")
	var/list/whole = list(allocate(/obj/item/food/fish/trout, stand), allocate(/obj/item/food/fish/perch, stand))
	R = find_recipe(subtypesof(/datum/cooking_recipe/oven/sheet), whole)
	TEST_ASSERT(istype(R, /datum/cooking_recipe/oven/sheet/baked_fish), "any two fish can be baked, got [R?.type]")
	for(var/obj/item/food/F in stand)
		qdel(F)

/// A dwarf without a player goes fishing when food is short.
/datum/unit_test/fortress_fishing/dwarf

/datum/unit_test/fortress_fishing/dwarf/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	SSfortress.can_fire = FALSE
	old_spots = fort.fishing_spots
	old_season = fort.fishing_season
	old_biggest = fort.biggest_fish
	fort.fishing_spots = list()
	var/turf/base = run_loc_floor_bottom_left
	pond = locate(base.x + 2, base.y, base.z)
	old_type = pond.type
	pond = pond.ChangeTurf(/turf/open/water)
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Hook", "profession" = "Farmer"), base)
	GLOB.dwarf_list -= dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	TEST_ASSERT(istype(controller), "the dwarf is run by the AI")
	for(var/obj/item/food/F in range(7, base))
		qdel(F)
	TEST_ASSERT(!dwarf_ai_fish(dwarf, controller), "nobody fishes without a rod")
	var/obj/item/fishing_rod/rod = allocate(/obj/item/fishing_rod, locate(base.x, base.y + 1, base.z))
	TEST_ASSERT(dwarf_ai_fish(dwarf, controller), "with one in reach and no food it does")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fetch_tool) in controller.current_behaviors, "first it fetches the rod")
	var/datum/ai_behavior/dwarf_need/fetch_tool/fetch = GET_AI_BEHAVIOR(/datum/ai_behavior/dwarf_need/fetch_tool)
	TEST_ASSERT(fetch.use(dwarf, controller, rod), "it picks the rod up")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list() // the work this test cut short
	TEST_ASSERT(dwarf_ai_fish(dwarf, controller), "then it goes to the water")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/fish) in controller.current_behaviors, "to fish")
	controller.CancelActions()
	controller.blackboard["dwarf_failed"] = list()
	dwarf.forceMove(locate(base.x + 1, base.y, base.z))
	dwarf_ai_wield(dwarf, rod)
	dwarf.set_experience(/datum/skill/fishing, SKILL_EXP_MASTER, TRUE)
	var/obj/item/food/fish/bitten
	for(var/i in 1 to 8)
		controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES
		bitten = dwarf_ai_wait_for_fish(dwarf, controller, rod, pond)
		if(bitten)
			break
	TEST_ASSERT(bitten, "it sits there until something bites")
	TEST_ASSERT(!rod.angling, "and is done")
	controller.CancelActions()
	for(var/i in 1 to 8)
		allocate(/obj/item/food/fish/perch, base)
	TEST_ASSERT(!dwarf_ai_fish(dwarf, controller), "with enough food about it does other work")
	dwarf.unequip_everything()
	qdel(dwarf)

/// Sheep: shearing, the fleece that grows again, lambs, wool to string, and a dwarf without a player who does it.
/datum/unit_test/fortress_wool

/datum/unit_test/fortress_wool/Run()
	SSfortress.can_fire = FALSE
	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Shear", "profession" = "Farmer"), base)
	GLOB.dwarf_list -= dwarf
	dwarf_ai_take(dwarf)
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	dwarf.set_experience(/datum/skill/tailoring, SKILL_EXP_MASTER, TRUE)
	dwarf.set_experience(/datum/skill/farming, SKILL_EXP_MASTER, TRUE)
	var/mob/living/simple_animal/sheep/f/ewe = allocate(/mob/living/simple_animal/sheep/f, locate(base.x + 1, base.y, base.z))
	ewe.toggle_ai(AI_OFF)
	TEST_ASSERT(ewe.is_woolly() && ewe.icon_state == "sheep_f", "a sheep comes in its fleece")
	TEST_ASSERT(!dwarf_ai_shear(dwarf, controller), "a sheep outside the pastures is left alone")
	ewe.pasture_name = "Test"
	TEST_ASSERT(!dwarf_ai_shear(dwarf, controller), "and nobody shears without shears")
	var/obj/item/shears/shears = allocate(/obj/item/shears, base)
	dwarf.put_in_hands(shears)
	TEST_ASSERT(dwarf_ai_shear(dwarf, controller), "with both the dwarf goes to work")
	TEST_ASSERT(locate(/datum/ai_behavior/dwarf_need/shear) in controller.current_behaviors, "to shear it")
	controller.CancelActions()
	// The planner keeps its hands off while the work goes on.
	controller.blackboard["dwarf_busy_until"] = world.time + 5 MINUTES
	var/obj/item/stack/sheet/wool/wool = ewe.shear(dwarf, shears)
	TEST_ASSERT(istype(wool) && wool.amount >= 3, "it gives wool")
	TEST_ASSERT(!ewe.is_woolly() && ewe.icon_state == "sheep_f_shorn", "and stands there without its fleece")
	TEST_ASSERT(!ewe.shear(dwarf, shears), "it can't be shorn again")
	TEST_ASSERT(!dwarf_ai_may_shear(dwarf, ewe), "and nobody tries")
	ewe.wool_age = 60 MINUTES - 1
	ewe.Life(2, 1)
	TEST_ASSERT(ewe.is_woolly() && ewe.icon_state == "sheep_f", "in time the fleece is back")
	qdel(shears)

	// The spinner makes string that the loom takes.
	var/fleeces = wool.amount
	dwarf.put_in_hands(wool)
	TEST_ASSERT(dwarf_ai_spin(dwarf, controller), "wool in reach is spun")
	controller.CancelActions()
	TEST_ASSERT_EQUAL(wool.spin(dwarf), fleeces, "all of it")
	var/strings = 0
	for(var/obj/item/stack/sheet/string/ball in base)
		TEST_ASSERT(ball.materials == /datum/material/cloth/wool, "the string is of wool")
		strings += ball.amount
	TEST_ASSERT_EQUAL(strings, fleeces * 2, "two strings from each fleece")
	for(var/obj/item/stack/sheet/string/ball in base)
		qdel(ball)

	// A lamb grows up in the pasture of its mother.
	var/mob/living/simple_animal/sheep/lamb/lamb = allocate(/mob/living/simple_animal/sheep/lamb, base)
	TEST_ASSERT(!lamb.is_woolly() && lamb.icon_state == "sheep_lamb", "a lamb has no fleece to cut")
	lamb.pasture_name = "Test"
	lamb.grow_up()
	var/mob/living/simple_animal/sheep/grown = locate() in base
	TEST_ASSERT(QDELETED(lamb) && grown && grown.pasture_name == "Test", "it grows up in its pasture")
	TEST_ASSERT(grown && !grown.is_woolly(), "and has to grow its fleece first")
	qdel(grown)

	// A dead one gives its wool with the meat.
	ewe.death()
	TEST_ASSERT(ewe.butcher_results[/obj/item/stack/sheet/wool], "a dead sheep's wool comes off with the meat")
	TEST_ASSERT_EQUAL(ewe.icon_state, "sheep_f_dead", "and it lies there")
	dwarf.unequip_everything()
	qdel(dwarf)

/datum/unit_test/fortress_wool/Destroy()
	SSfortress.can_fire = TRUE
	return ..()

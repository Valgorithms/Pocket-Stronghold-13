/// Embark preparation: the balanced plan fits the embark points, bad plans are
/// refused, a plan survives the fortress record and the slot's site file, the
/// wagon carries what was paid for, and the first wagon's dwarves sleep with
/// their profession and skills until a player claims one.
/datum/unit_test/embark_plan
	var/list/made = list()

/datum/unit_test/embark_plan/Run()
	var/datum/embark_plan/plan = new
	plan.play_now()
	TEST_ASSERT_EQUAL(length(plan.dwarves), EMBARK_DWARVES, "Play Now brings seven dwarves")
	TEST_ASSERT(plan.points_left() >= 0, "Play Now fits the embark points")
	TEST_ASSERT(isnull(plan.from_list(plan.to_list())), "Play Now is a valid plan")

	var/datum/embark_plan/checker = new
	var/list/short = plan.to_list()
	var/list/six = short["dwarves"]
	short["dwarves"] = six.Copy(1, 7)
	TEST_ASSERT(checker.from_list(short), "six dwarves are refused")
	var/list/greedy = plan.to_list()
	greedy["supplies"]["iron"] = 99
	TEST_ASSERT(checker.from_list(greedy), "a plan over budget is refused")
	var/list/odd = plan.to_list()
	odd["dwarves"][1]["skills"] = list("juggling" = 3)
	TEST_ASSERT(checker.from_list(odd), "an unknown skill is refused")
	var/list/too_skilled = plan.to_list()
	too_skilled["dwarves"][1]["skills"] = list("mining" = EMBARK_MAX_SKILL + 1)
	TEST_ASSERT(checker.from_list(too_skilled), "a skill above the embark cap is refused")

	var/datum/fortress_record/record = new
	record.id = "0badc0de"
	record.name = "Test Hold"
	record.owner = "ownerkey"
	record.site = list("seed" = 5150)
	record.state = FORTRESS_STATE_QUEUED
	record.embark = plan.to_list()
	var/datum/fortress_record/copy = new
	TEST_ASSERT(isnull(copy.from_list(json_decode(json_encode(record.to_list())))), "a record with a plan loads")
	TEST_ASSERT_EQUAL(length(copy.embark["dwarves"]), EMBARK_DWARVES, "the plan is kept in the record")
	var/datum/embark_site/site = new
	TEST_ASSERT(isnull(site.load(json_decode(json_encode(record.slot_config())))), "the slot's site file takes the plan")
	TEST_ASSERT(islist(site.embark), "the slot reads the plan")
	site.from_file = TRUE
	var/datum/embark_plan/sent = fortress_arrival_plan(site, TRUE)
	TEST_ASSERT_EQUAL(sent.supply_count(), plan.supply_count(), "the wagon that comes is the one that was packed")
	site.embark = null
	TEST_ASSERT(!fortress_arrival_plan(site, FALSE), "a site of its own without a plan gets no wagon")
	var/datum/embark_plan/instead = fortress_arrival_plan(site, TRUE)
	TEST_ASSERT_EQUAL(length(instead?.dwarves), EMBARK_DWARVES, "a lobby's fortress whose plan got lost still gets seven dwarves")
	site.embark = list("dwarves" = list())
	instead = fortress_arrival_plan(site, TRUE)
	TEST_ASSERT_EQUAL(length(instead?.dwarves), EMBARK_DWARVES, "so does one whose plan can't be read")

	// The real arrival gives the party the tiles round the arrival point.
	var/list/spots = list()
	for(var/turf/spot in range(3, run_loc_floor_bottom_left))
		if(!isclosedturf(spot) && !spot.is_blocked_turf())
			spots += spot
	if(!length(spots))
		spots += run_loc_floor_bottom_left
	var/obj/structure/embark_wagon/wagon = embark_unload_wagon(plan, run_loc_floor_bottom_left, spots)
	TEST_ASSERT(wagon, "the wagon the dwarves rode in is left behind them")
	TEST_ASSERT(!embark_place_wagon(run_loc_floor_bottom_left), "a second wagon is never put down")
	TEST_ASSERT(wagon.anchored && wagon.density, "the wagon is a fixed structure, not a vehicle")
	// Every crate has a tile to itself, away from the wagon's, whatever tile the wagon took.
	var/list/crate_tiles = list()
	for(var/obj/structure/closet/crate/wooden/crate in range(3, run_loc_floor_bottom_left))
		TEST_ASSERT(crate.loc != get_turf(wagon), "no crate is packed into the wagon's own tile")
		TEST_ASSERT(!(crate.loc in crate_tiles), "no two crates share a tile")
		TEST_ASSERT(!(crate.loc in spots), "no dwarf is put on a crate")
		crate_tiles += crate.loc
	var/items = 0
	for(var/obj/structure/closet/crate/wooden/crate in range(3, run_loc_floor_bottom_left))
		made += crate
		items += length(crate.contents)
	TEST_ASSERT(items >= plan.supply_count(), "the wagon carries every supply paid for (large stacks may split): [items] of [plan.supply_count()]")

	var/mob/living/carbon/human/dwarf = embark_make_dwarf(list("name" = "Urist Test", "profession" = "Mason", "skills" = list("masonry" = SKILL_LEVEL_COMPETENT)), run_loc_floor_bottom_left)
	made += dwarf
	TEST_ASSERT_EQUAL(dwarf.real_name, "Urist Test", "the dwarf keeps the chosen name")
	TEST_ASSERT(HAS_TRAIT(dwarf, TRAIT_KNOCKEDOUT), "an embark dwarf sleeps until claimed")
	TEST_ASSERT(dwarf.get_skill_level(/datum/skill/masonry) >= SKILL_LEVEL_COMPETENT, "the dwarf has the skill paid for")
	TEST_ASSERT(locate(/obj/item/chisel) in dwarf.GetAllContents(), "the dwarf arrives with the profession's tools")
	TEST_ASSERT_EQUAL(fortress_unclaimed_dwarf("Mason"), dwarf, "an unclaimed dwarf is found for a mason")
	var/list/everybody = GLOB.dwarf_list
	GLOB.dwarf_list = list(dwarf)
	var/told = fortress_companions_text(null)
	dwarf.fortress_owner = "somekey"
	var/told_later = fortress_companions_text(null)
	dwarf.fortress_owner = null
	GLOB.dwarf_list = everybody
	TEST_ASSERT(findtext(told, "a mason"), "a player who joins hears of the dwarves nobody plays")
	dwarf.fortress_owner = "somekey"
	TEST_ASSERT(isnull(told_later), "a claimed dwarf is no longer among them")
	TEST_ASSERT(fortress_unclaimed_dwarf("Mason") != dwarf, "a claimed dwarf is not offered again")

/datum/unit_test/embark_plan/Destroy()
	for(var/atom/movable/A as anything in made)
		if(!QDELETED(A))
			qdel(A)
	return ..()

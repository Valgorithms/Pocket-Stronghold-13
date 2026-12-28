/// Dyeing, pottery, carving, gem setting, beekeeping and bookmaking, by hand.
/datum/unit_test/fortress_crafts
	var/turf/base
	var/mob/living/carbon/human/dwarf

/datum/unit_test/fortress_crafts/Destroy()
	SSfortress.can_fire = TRUE
	if(dwarf)
		dwarf.unequip_everything()
		QDEL_NULL(dwarf)
	return ..()

/// A dwarf without the AI who is a master of every craft here.
/datum/unit_test/fortress_crafts/proc/make_dwarf()
	SSfortress.can_fire = FALSE
	base = run_loc_floor_bottom_left
	dwarf = embark_make_dwarf(list("name" = "Urist Maker", "profession" = "Miner"), base)
	GLOB.dwarf_list -= dwarf
	fortress_wake_dwarf(dwarf)
	dwarf.cached_multiplicative_actions_slowdown = 0.05 // so the test needn't wait long
	for(var/path in list(/datum/skill/tailoring, /datum/skill/pottery, /datum/skill/bone_carving, /datum/skill/gem_setting, /datum/skill/writing, /datum/skill/farming))
		dwarf.set_experience(path, SKILL_EXP_MASTER, TRUE)
	dwarf.drop_all_held_items()

/// Saves thing and loads it again beside base.
/datum/unit_test/fortress_crafts/proc/save_and_load(atom/movable/thing)
	. = SSworld_save.load_atom(json_decode(json_encode(SSworld_save.save_atom(thing))), base)
	allocated += .

/// Makes recipe at workshop out of parts. Returns the first new thing of type result on its tile.
/datum/unit_test/fortress_crafts/proc/make_at(obj/structure/crafter/workshop, recipe, list/parts, result)
	TEST_ASSERT(workshop.set_recipe(recipe), "[recipe] can be chosen")
	for(var/obj/item/part in parts)
		dwarf.put_in_hands(part)
		var/amount = 1
		if(isstack(part))
			var/obj/item/stack/heap = part
			amount = heap.amount
		for(var/i in 1 to amount)
			workshop.attackby(part, dwarf)
	workshop.assemble(dwarf)
	return locate(result) in workshop.loc

/datum/unit_test/fortress_crafts/Run()
	make_dwarf()
	test_dye()
	test_carving_and_gems()
	test_pottery()

/datum/unit_test/fortress_crafts/proc/test_dye()
	for(var/base_cloth in list(/datum/material/cloth, /datum/material/cloth/silk, /datum/material/cloth/cotton, /datum/material/cloth/wool, /datum/material/cloth/pig_tail_cotton))
		for(var/dye in dye_colours())
			var/dyed = dyed_material(base_cloth, dye)
			TEST_ASSERT(ispath(dyed, base_cloth) && dye_of(dyed) == dye, "[base_cloth] can be dyed [dye]")
			TEST_ASSERT(!dyed_material(dyed, "red"), "but only once")
	var/obj/structure/quern/quern = allocate(/obj/structure/quern, base)
	var/obj/item/growable/hide_root/root = allocate(/obj/item/growable/hide_root, base)
	quern.open = TRUE
	dwarf.put_in_hands(root)
	quern.attackby(root, dwarf)
	TEST_ASSERT(root.loc == quern, "a quern takes hide root")
	var/obj/structure/dye_vat/vat = allocate(/obj/structure/dye_vat, base)
	var/obj/item/reagent_containers/glass/sack/sack = allocate(/obj/item/reagent_containers/glass/sack, base)
	sack.reagents.add_reagent(/datum/reagent/dye/red, 10)
	sack.update_appearance()
	TEST_ASSERT(vat.pour_dye(sack, dwarf), "dye goes into the vat")
	TEST_ASSERT(!sack.reagents.total_volume && main_dye(vat.reagents)?.volume == 10, "all of it")
	sack.reagents.add_reagent(/datum/reagent/dye/blue, 10)
	TEST_ASSERT(!vat.pour_dye(sack, dwarf), "a second colour does not")
	var/obj/item/stack/sheet/cloth/cloth = allocate(/obj/item/stack/sheet/cloth, base, 8)
	cloth.apply_material(/datum/material/cloth/wool)
	dwarf.put_in_hands(cloth)
	var/obj/item/stack/done = vat.dye_stack(cloth, dwarf)
	TEST_ASSERT(done && done.materials == /datum/material/cloth/wool/red && done.amount == 5, "ten units dye five pieces, got [done?.amount] of [done?.materials]")
	TEST_ASSERT(done && done != cloth && cloth.amount == 3 && cloth.materials == /datum/material/cloth/wool, "the rest stays as it was")
	TEST_ASSERT(!cloth.can_merge(done), "the two don't mix")
	TEST_ASSERT(!vat.reagents.total_volume && !vat.dye_stack(cloth, dwarf), "then the vat is empty")
	var/obj/item/clothing/under/tunic/tunic = allocate(/obj/item/clothing/under/tunic, base)
	tunic.apply_material(done.materials)
	var/icon_was = tunic.icon_state
	tunic.apply_material(/datum/material/cloth/wool/blue)
	TEST_ASSERT(tunic.icon_state != icon_was, "a tunic shows its dye")
	var/obj/item/stack/back = save_and_load(done)
	TEST_ASSERT(back?.materials == /datum/material/cloth/wool/red && back.color == done.color, "dyed cloth stays dyed in a save")

/datum/unit_test/fortress_crafts/proc/test_carving_and_gems()
	var/obj/structure/crafter/stonecutter_table/table = allocate(/obj/structure/crafter/stonecutter_table, base)
	var/obj/item/trinket/ring = make_at(table, /datum/crafter_recipe/craft_recipe/bone_ring, list(allocate(/obj/item/stack/sheet/bone, base, 1)), /obj/item/trinket/ring)
	TEST_ASSERT(ring?.materials == /datum/material/bone, "a ring is carved out of bone")
	var/obj/item/trinket/figurine/figurine = make_at(table, /datum/crafter_recipe/craft_recipe/stone_figurine, list(allocate(/obj/item/stack/sheet/stone, base, 2)), /obj/item/trinket/figurine)
	TEST_ASSERT(figurine?.body_material() == /datum/material/stone && figurine.subject, "a stone figurine shows something")
	if(!ring)
		return
	var/plain = fortress_item_value(ring)
	var/obj/structure/gemcutter/cutter = allocate(/obj/structure/gemcutter, base)
	dwarf.drop_all_held_items()
	dwarf.put_in_hands(ring)
	TEST_ASSERT(!cutter.set_gem(ring, dwarf), "no gem lies ready yet")
	var/obj/item/stack/sheet/mineral/gem/ruby/ruby = allocate(/obj/item/stack/sheet/mineral/gem/ruby, base)
	TEST_ASSERT(cutter.load_gem(ruby, dwarf) && QDELETED(ruby), "a cut gem is laid ready")
	TEST_ASSERT(!cutter.load_gem(allocate(/obj/item/stack/sheet/mineral/gem/diamond, base), dwarf), "and no second")
	TEST_ASSERT(cutter.set_gem(ring, dwarf), "it is set in the ring")
	TEST_ASSERT(ring.gem_set == /obj/item/stack/sheet/mineral/gem/ruby && ring.gem_grade >= 1 && !cutter.loaded_gem, "and stays there")
	TEST_ASSERT(fortress_item_value(ring) >= plain + 20, "which makes it worth more: [plain], then [fortress_item_value(ring)]")
	TEST_ASSERT(length(ring.craft_notes()), "and can be seen")
	var/obj/item/trinket/back = save_and_load(ring)
	TEST_ASSERT(back?.gem_set == ring.gem_set && back.gem_grade == ring.gem_grade, "the gem is still in it after a save")
	var/obj/item/pickaxe/pick = allocate(/obj/item/pickaxe, base)
	TEST_ASSERT(!pick.takes_gem(), "tools take no gem")
	dwarf.drop_all_held_items()

/datum/unit_test/fortress_crafts/proc/test_pottery()
	var/obj/structure/crafter/kiln/kiln = allocate(/obj/structure/crafter/kiln, base)
	var/obj/item/clay = allocate(/obj/item/stack/sheet/clay, base, 1)
	TEST_ASSERT(!make_at(kiln, /datum/crafter_recipe/kiln_recipe/cup, list(clay), /obj/item/unglazed/cup), "a cold kiln fires nothing")
	TEST_ASSERT(kiln.ready, "though the clay is in it")
	var/obj/item/log = allocate(/obj/item/log, base)
	TEST_ASSERT(kiln.add_fuel(log, dwarf) && !kiln.needs_fuel(), "a log heats it")
	var/fuel = kiln.fuel
	kiln.assemble(dwarf)
	var/obj/item/unglazed/cup/cup = locate() in base
	TEST_ASSERT(cup && kiln.fuel < fuel && !kiln.firing, "then it makes cups")
	if(!cup)
		return
	kiln.fuel = max(kiln.fuel, 100)
	for(var/obj/item/stack/sheet/ash/left in base)
		qdel(left) // of the log
	var/obj/item/reagent_containers/glass/cup/clay/glazed = make_at(kiln, /datum/crafter_recipe/kiln_recipe/glazed_cup, list(cup, allocate(/obj/item/stack/sheet/ash, base, 1)), /obj/item/reagent_containers/glass/cup/clay)
	TEST_ASSERT(glazed?.reagents, "with ash it becomes a cup that holds drink")

/// Bees and books.
/datum/unit_test/fortress_crafts/bees_and_books

/datum/unit_test/fortress_crafts/bees_and_books/Run()
	make_dwarf()
	var/obj/structure/wild_bees/nest = allocate(/obj/structure/wild_bees, base)
	var/obj/item/bee_swarm/swarm = nest.take_swarm(dwarf)
	TEST_ASSERT(swarm && QDELETED(nest), "a swarm comes out of a wild nest once")
	var/obj/structure/hive/hive = allocate(/obj/structure/hive, base)
	hive.attackby(swarm, dwarf)
	TEST_ASSERT(hive.has_bees && QDELETED(swarm), "it moves into the hive")
	TEST_ASSERT(!hive.can_split() && !hive.has_honey() && !hive.cut_honeycomb(dwarf), "which has nothing to give yet")
	hive.colony_age = 1200
	var/obj/structure/hive/kept = save_and_load(hive)
	TEST_ASSERT(kept?.has_bees && kept.colony_age == 1200, "a colony is still there after a save")
	qdel(kept)
	var/obj/item/second = hive.split(dwarf)
	TEST_ASSERT(istype(second, /obj/item/bee_swarm) && hive.has_bees && !hive.can_split(), "a big colony can be split")
	qdel(second)
	TEST_ASSERT(hive.cut_honeycomb(dwarf) && !hive.has_bees, "the honeycomb costs the colony")
	var/list/combs = list()
	for(var/obj/item/growable/honeycomb/comb in base)
		combs += comb
	TEST_ASSERT_EQUAL(length(combs), 3, "and gives three combs")
	for(var/obj/item/comb as anything in combs)
		qdel(comb)

	var/obj/structure/crafter/scribe_desk/desk = allocate(/obj/structure/crafter/scribe_desk, base)
	var/obj/item/quire/quire = make_at(desk, /datum/crafter_recipe/scribe_recipe/paper_quire, list(allocate(/obj/item/stack/sheet/string, base, 3)), /obj/item/quire)
	TEST_ASSERT(quire && !quire.title, "string becomes a blank quire")
	dwarf.drop_all_held_items()
	dwarf.put_in_hands(quire)
	var/list/manual
	for(var/list/work as anything in writing_subjects(dwarf))
		if(work["skill"] == /datum/skill/pottery)
			manual = work
	TEST_ASSERT(manual, "a master potter can write about pottery")
	var/obj/item/written_quire/written = quire.write(dwarf, manual)
	TEST_ASSERT(written?.title && written.author == dwarf.real_name && QDELETED(quire), "and does")
	var/obj/item/codex/codex = make_at(desk, /datum/crafter_recipe/scribe_recipe/codex, list(written, allocate(/obj/item/stack/sheet/leather, base, 1), allocate(/obj/item/stack/sheet/string, base, 1)), /obj/item/codex)
	TEST_ASSERT(codex?.title && codex.manual_skill == /datum/skill/pottery, "bound, it keeps its words")
	if(!codex)
		return
	TEST_ASSERT(!codex.teach(dwarf), "its writer learns nothing from it")
	var/mob/living/carbon/human/reader = embark_make_dwarf(list("name" = "Urist Reader", "profession" = "Miner"), base)
	GLOB.dwarf_list -= reader
	fortress_wake_dwarf(reader)
	reader.cached_multiplicative_actions_slowdown = 0.05
	allocated += reader
	var/datum/skill/before = reader.get_skill(/datum/skill/pottery)
	var/known = before?.experience || 0
	TEST_ASSERT(codex.read_through(reader), "somebody else reads it")
	var/datum/skill/after = reader.get_skill(/datum/skill/pottery)
	TEST_ASSERT(after?.experience > known, "and knows more of pottery")
	TEST_ASSERT(!codex.teach(reader), "but learns from it only once")
	var/obj/item/quire/blank = allocate(/obj/item/quire, base)
	reader.drop_all_held_items()
	reader.put_in_hands(blank)
	var/obj/item/writing/copy = blank.write(reader, null, codex)
	TEST_ASSERT(copy?.title == codex.title && copy.author == dwarf.real_name, "a copy names its first writer")
	var/obj/structure/bookcase/bookcase = allocate(/obj/structure/bookcase, base)
	TEST_ASSERT(bookcase.shelve(codex, dwarf) && codex.loc == bookcase && bookcase.icon_state == "bookcase_1", "books stand in a bookcase")
	var/obj/structure/bookcase/later = save_and_load(bookcase)
	var/obj/item/codex/still = locate() in later
	TEST_ASSERT(still?.title == codex.title && still.learned_by == codex.learned_by, "and are there after a save")

/// Workshop orders carried out by a dwarf without a player, from the first step to the last.
/datum/unit_test/fortress_crafts/orders
	var/list/old_orders

/datum/unit_test/fortress_crafts/orders/Destroy()
	if(old_orders)
		GLOB.fortress.orders = old_orders
	return ..()

/// Posts an order for path and waits until the dwarf has done it.
/datum/unit_test/fortress_crafts/orders/proc/carry_out(path, amount = 1, patience = 90 SECONDS)
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/job_order/order = fort.post_workshop_order(dwarf, "[path]", path, amount)
	TEST_ASSERT(order, "[path] can be ordered")
	var/until = world.time + patience
	UNTIL(order.state == JOB_ORDER_DONE || world.time > until)
	TEST_ASSERT(order.state == JOB_ORDER_DONE, "a dwarf makes [path], got [order.made] of [amount]")
	fort.orders -= order.id

/datum/unit_test/fortress_crafts/orders/Run()
	make_dwarf()
	old_orders = GLOB.fortress.orders
	GLOB.fortress.orders = list()
	var/turf/far = locate(base.x + 3, base.y + 3, base.z)
	allocate(/obj/structure/quern, locate(base.x + 1, base.y + 4, base.z))
	allocate(/obj/structure/dye_vat, locate(base.x + 2, base.y + 4, base.z))
	allocate(/obj/structure/crafter/kiln, locate(base.x + 3, base.y + 4, base.z))
	allocate(/obj/structure/gemcutter, locate(base.x + 4, base.y + 4, base.z))
	allocate(/obj/structure/crafter/scribe_desk, locate(base.x + 4, base.y + 2, base.z))
	allocate(/obj/item/growable/hide_root, far)
	allocate(/obj/item/reagent_containers/glass/sack, far)
	allocate(/obj/item/stack/sheet/cloth, far, 2)
	allocate(/obj/item/stack/sheet/clay, far, 2)
	allocate(/obj/item/stack/sheet/ash, far, 2)
	allocate(/obj/item/log, far)
	allocate(/obj/item/trinket/ring, far)
	allocate(/obj/item/stack/sheet/mineral/gem/ruby, far)
	allocate(/obj/item/stack/sheet/string, far, 4)
	allocate(/obj/item/stack/sheet/leather, far, 1)
	dwarf.set_light(6, 1) // nobody works in the dark
	dwarf_ai_take(dwarf)
	carry_out(/datum/bench_job/dye/red, 2)
	carry_out(/obj/item/reagent_containers/glass/cup/clay)
	carry_out(/datum/bench_job/set_gem)
	carry_out(/obj/item/codex)

	// Bees and reading are done without an order.
	var/datum/ai_controller/dwarf/controller = dwarf.ai_controller
	var/obj/structure/hive/hive = allocate(/obj/structure/hive, locate(base.x + 2, base.y, base.z))
	allocate(/obj/structure/wild_bees, locate(base.x + 4, base.y, base.z))
	TEST_ASSERT(dwarf_ai_keep_bees(dwarf, controller), "an empty hive and a wild nest give work")
	var/until = world.time + 60 SECONDS
	UNTIL(hive.has_bees || world.time > until)
	TEST_ASSERT(hive.has_bees, "a dwarf brings the bees home")
	TEST_ASSERT(dwarf_ai_find_book(dwarf, controller), "the book that was made can be found to read")

/// The animals that come with the first wagon.
/datum/unit_test/embark_animals

/datum/unit_test/embark_animals/Run()
	for(var/id in embark_animals())
		TEST_ASSERT(!embark_supplies()[id], "[id] is no trade good")
		var/list/entry = embark_animals()[id]
		var/mob/living/simple_animal/animal = embark_make_animal(id, run_loc_floor_bottom_left)
		allocated += animal
		TEST_ASSERT(istype(animal, entry[4]) && animal.tame, "[id] comes tame")
		TEST_ASSERT(entry[3] > 0 && entry[2] == "Animals", "[id] costs points")
	var/datum/embark_plan/plan = new
	plan.play_now()
	var/list/saved = plan.to_list()
	var/cost = plan.supply_points()
	saved["supplies"]["hen"] = 2
	var/error = plan.from_list(saved, EMBARK_POINTS * 2)
	TEST_ASSERT(isnull(error), "a plan can take hens along: [error]")
	TEST_ASSERT_EQUAL(plan.supply_points(), cost + 20, "for their price")
	var/turf/arrival = run_loc_floor_bottom_left
	embark_unload_wagon(plan, arrival, fortress_arrival_spots(arrival))
	var/hens = 0
	for(var/mob/living/simple_animal/chicken/hen/hen in range(6, arrival))
		hens++
	TEST_ASSERT(hens >= 2, "and they stand by the wagon")

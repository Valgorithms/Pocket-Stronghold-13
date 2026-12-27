/// Fires, signs, a smith's work, compost and wine come back from a save as they were.
/datum/unit_test/world_save_fires

/datum/unit_test/world_save_fires/proc/reload(atom/movable/thing)
	var/turf/T = thing.loc
	var/list/record = json_decode(json_encode(SSworld_save.save_atom(thing)))
	qdel(thing)
	return SSworld_save.load_atom(record, T)

/datum/unit_test/world_save_fires/Run()
	var/turf/T = run_loc_floor_bottom_left
	var/obj/structure/sconce/sconce = reload(new /obj/structure/sconce/lit(T, NORTH))
	allocated += sconce
	TEST_ASSERT(sconce.torch?.on, "a torch on the wall still burns")
	TEST_ASSERT_EQUAL(sconce.icon_state, "sconce_on", "and looks it")
	var/obj/structure/anvil/anvil = new(T)
	anvil.current_ingot = new /obj/item/ingot(anvil)
	anvil = reload(anvil)
	allocated += anvil
	TEST_ASSERT(anvil.current_ingot, "an ingot left on the anvil can be taken up")
	var/obj/structure/forge/forge = new(T)
	forge.fuel = 50
	forge.working = TRUE
	forge = reload(forge)
	allocated += forge
	TEST_ASSERT(forge.working && forge.light_on, "a forge that burned gives light")
	var/obj/structure/sign/sign = new(T)
	sign.write("Bread", null, null, sign.text_color)
	sign = reload(sign)
	allocated += sign
	TEST_ASSERT_EQUAL(sign.sign_text, "Bread", "a sign keeps its words")
	TEST_ASSERT(sign.scribbels, "and shows them")
	// What works by itself shows it, and goes on after a restart.
	var/obj/structure/composter/bin = new(T)
	bin.biomass = 1
	bin.start_composting()
	TEST_ASSERT(bin.particles?.spawning > 0, "compost at work steams")
	bin = reload(bin)
	allocated += bin
	TEST_ASSERT(bin.is_composting && (bin.datum_flags & DF_ISPROCESSING), "a compost bin goes on composting")
	TEST_ASSERT(bin.particles?.spawning > 0, "and steams again")
	bin.process(20)
	TEST_ASSERT_EQUAL(bin.fertilizer, 1, "leaves turn into fertilizer")
	TEST_ASSERT_EQUAL(bin.process(20), PROCESS_KILL, "which lies still until it is mixed")
	TEST_ASSERT_EQUAL(bin.particles.spawning, 0, "and doesn't steam")
	bin.is_mixed = TRUE
	bin.start_composting()
	bin.process(20)
	TEST_ASSERT_EQUAL(bin.soil, 1, "mixed, it turns into soil")
	var/obj/structure/demijohn/demijohn = new(T)
	demijohn.reagents.add_reagent(/datum/reagent/consumable/juice/plump, 20)
	demijohn.start_fermentation()
	TEST_ASSERT_EQUAL(demijohn.icon_state, "demijohn_fermenting", "juice at work bubbles")
	demijohn = reload(demijohn)
	allocated += demijohn
	TEST_ASSERT_EQUAL(demijohn.icon_state, "demijohn", "it rests after a restart")
	TEST_ASSERT(demijohn.active_timers, "and will go on")
	demijohn.start_fermentation()
	demijohn.stop_fermentation()
	TEST_ASSERT_EQUAL(demijohn.icon_state, "demijohn", "what is stopped doesn't bubble")

/// An ingot hammered into shape is quenched in a barrel with the tongs that hold it.
/datum/unit_test/tongs_quench

/datum/unit_test/tongs_quench/Run()
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human)
	var/obj/structure/barrel/barrel = allocate(/obj/structure/barrel)
	barrel.reagents.add_reagent(/datum/reagent/water, 100)
	var/obj/item/tongs/tongs = allocate(/obj/item/tongs)
	var/obj/item/ingot/ingot = new(tongs)
	ingot.recipe = new /datum/smithing_recipe/dagger
	ingot.progress_current = ingot.progress_need + 1
	H.put_in_active_hand(tongs)
	barrel.attackby(tongs, H)
	TEST_ASSERT(!length(tongs.contents), "the tongs are empty")
	TEST_ASSERT(locate(/obj/item/partial/dagger) in barrel.loc, "and what was forged lies there")

/// Moving limbs: people of every kind walk on them and get their whole body back, and work and blows look like the
/// tool or the weapon in hand.
/datum/unit_test/fortress_limbs/Run()
	var/turf/base = locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z)
	for(var/species in list(/datum/species/dwarf, /datum/species/goblin, /datum/species/human))
		var/mob/living/carbon/human/walker = seen_person(base, species)
		TEST_ASSERT(walker.dna.species.limb_masks, "[species] has masks to cut its limbs with")
		TEST_ASSERT(walker.Move(get_step(walker, EAST), EAST), "[species] can take a step")
		var/obj/effect/limb_rig/person/rig = walker.limb_rig
		TEST_ASSERT(istype(rig) && rig.mode == LIMBS_GAIT, "[species] walks on moving legs")
		for(var/part in rig.pieces)
			var/obj/effect/limb_piece/piece = rig.pieces[part]
			TEST_ASSERT(istype(piece), "[species] has a piece for [part]")
		TEST_ASSERT(!walker.alpha && !(walker.appearance_flags & KEEP_TOGETHER), "Only the limbs of [species] are drawn as it walks")
		qdel(rig)
		TEST_ASSERT(walker.alpha == 255 && (walker.appearance_flags & KEEP_TOGETHER), "[species] is whole again without its limbs")
		TEST_ASSERT(isnull(walker.limb_rig), "[species] lets go of its limbs")
		qdel(walker)

	var/mob/living/carbon/human/worker = seen_person(base, /datum/species/dwarf)
	var/obj/structure/thing = allocate(/obj/structure/anvil, get_step(base, NORTH))
	var/list/jobs = list(
		/obj/item/pickaxe = "mine",
		/obj/item/shovel = "dig",
		/obj/item/axe = "chop",
		/obj/item/smithing_hammer = "hammer",
		/obj/item/chisel = "chisel",
		/obj/item/hoe = "till",
	)
	for(var/path in jobs)
		TEST_ASSERT_EQUAL(worker.limb_work_kind(thing, allocate(path)), jobs[path], "[path] is worked with as itself")
	TEST_ASSERT_EQUAL(worker.limb_work_kind(thing, null), "tinker", "Bare hands tinker with a thing")
	worker.limb_work_as("weave")
	TEST_ASSERT_EQUAL(worker.limb_work_kind(thing, null), "weave", "A job that names its work gets it")
	TEST_ASSERT_EQUAL(worker.limb_work_kind(thing, null), "tinker", "And only once")
	for(var/kind in list("mine", "dig", "chop", "hammer", "chisel", "till", "weave", "tinker", "gather", "treat", "haul", "grind"))
		TEST_ASSERT(length(limb_kept_strokes(kind, SOUTH)), "The core knows how to [kind]")

	var/list/blows = list(
		/obj/item/sword = "slash",
		/obj/item/spear = "thrust",
		/obj/item/shield = "shield bash",
		/obj/item/dagger = "stab",
	)
	for(var/path in blows)
		var/obj/item/weapon = allocate(path)
		var/blow = weapon.limb_blow()
		TEST_ASSERT(findtext(blow, blows[path]) == 1, "[path] strikes a [blows[path]], not a [blow]")
		TEST_ASSERT(length(limb_act_moves(blow, EAST, FALSE)), "The core knows the blow [blow]")
	TEST_ASSERT(worker.limb_blow_at(thing), "A bare fist strikes")
	TEST_ASSERT_EQUAL(worker.dir, NORTH, "Whoever strikes looks at what they strike")
	qdel(worker.limb_rig)

	// A timed job shows its work and ends it.
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(do_after), worker, 2 SECONDS, thing)
	var/obj/effect/limb_rig/person/rig = worker.limb_rig
	TEST_ASSERT(istype(rig) && rig.mode == LIMBS_WORKING, "A timed job moves the arms")
	var/deadline = world.time + 6 SECONDS
	while(worker.limb_rig?.mode == LIMBS_WORKING && world.time < deadline)
		stoplag(1)
	TEST_ASSERT(worker.limb_rig?.mode != LIMBS_WORKING, "The arms come down when the job is done")
	qdel(worker.limb_rig)
	TEST_ASSERT_EQUAL(worker.alpha, 255, "The worker is whole again")

/// Somebody of a species whom the game takes to be watched by a player.
/datum/unit_test/fortress_limbs/proc/seen_person(turf/T, species)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, T)
	H.set_species(species)
	H.limbs_watched = TRUE
	H.limbs_watched_at = world.time + 1 HOURS
	return H

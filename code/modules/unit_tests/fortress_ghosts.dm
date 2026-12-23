/// Ghosts: an unburied dead dwarf rises as a ghost, frightens onlookers, turns angry,
/// and fades once its body is in a closed sarcophagus or a memorial bears its name.
/datum/unit_test/fortress_ghosts/Run()
	var/datum/fortress_state/fort = GLOB.fortress
	var/list/saved_vars = list()
	for(var/name in list("memorials", "unburied_since", "fortress_ghosts"))
		saved_vars[name] = fort.vars[name]
	var/chronicle_len = length(fort.chronicle)
	fort.memorials = list()
	fort.unburied_since = list()
	fort.fortress_ghosts = list()

	var/turf/base = run_loc_floor_bottom_left
	var/mob/living/carbon/human/body = allocate(/mob/living/carbon/human, locate(base.x + 2, base.y + 2, base.z))
	body.set_species(/datum/species/dwarf)
	body.real_name = "Test Restless"
	var/mob/living/carbon/human/onlooker = allocate(/mob/living/carbon/human, locate(base.x + 3, base.y + 2, base.z))
	onlooker.set_species(/datum/species/dwarf)
	body.death()
	TEST_ASSERT(!fort.laid_to_rest(body), "An unburied body is not at rest")

	fort.check_ghosts()
	var/ref = REF(body)
	TEST_ASSERT(!isnull(fort.unburied_since[ref]), "An unburied body should be noticed")
	TEST_ASSERT(isnull(fort.fortress_ghosts[ref]), "The ghost should not rise at once")
	fort.unburied_since[ref] = world.time - 10 MINUTES
	fort.check_ghosts()
	var/obj/effect/fortress_ghost/ghost = fort.fortress_ghosts[ref]
	TEST_ASSERT(ghost, "A body left unburied should raise a ghost")
	TEST_ASSERT(!ghost.angry, "A new ghost is not angry yet")
	TEST_ASSERT("Test Restless" in fort.restless_dead(), "The dead dwarf waits for a memorial")
	fort.unburied_since[ref] = world.time - 31 MINUTES
	fort.check_ghosts()
	TEST_ASSERT(ghost.angry, "A ghost left alone should turn angry")

	var/obj/structure/memorial_slab/slab = allocate(/obj/structure/memorial_slab, locate(base.x + 1, base.y + 1, base.z))
	onlooker.forceMove(locate(base.x + 1, base.y + 2, base.z))
	INVOKE_ASYNC(slab, TYPE_PROC_REF(/obj/structure/memorial_slab, carve), "Test Restless", onlooker)
	TEST_ASSERT(swinging(onlooker), "A dwarf carving a memorial swings at it")
	onlooker.forceMove(locate(base.x + 3, base.y + 2, base.z))
	var/deadline = world.time + 5 SECONDS
	while((LAZYACCESS(onlooker.do_afters, slab) || swinging(onlooker)) && world.time < deadline)
		stoplag(1)
	TEST_ASSERT(!slab.engraved_name, "Walking off breaks off the carving")
	TEST_ASSERT(!swinging(onlooker), "And ends the swings")
	slab.engrave("Test Restless", onlooker)
	TEST_ASSERT("Test Restless" in fort.memorials, "Engraving a slab should remember the name")
	TEST_ASSERT(fort.laid_to_rest(body), "A memorial lays the dwarf to rest")
	TEST_ASSERT(QDELETED(ghost), "The ghost should fade once laid to rest")
	TEST_ASSERT(!("Test Restless" in fort.restless_dead()), "A remembered dwarf needs no memorial")

	fort.memorials = list()
	var/obj/structure/closet/crate/sarcophagus/tomb = allocate(/obj/structure/closet/crate/sarcophagus, get_turf(body))
	body.forceMove(tomb)
	tomb.close()
	TEST_ASSERT(fort.laid_to_rest(body), "A body in a closed sarcophagus is at rest")

	var/list/record = fort.ghosts_save_record(list())
	fort.memorials = list()
	fort.ghosts_load_record(json_decode(json_encode(list("memorials" = list("Someone")))))
	TEST_ASSERT("Someone" in fort.memorials, "Memorials should survive a save")
	TEST_ASSERT(islist(record["memorials"]), "Memorials should be saved")

	for(var/name in saved_vars)
		fort.vars[name] = saved_vars[name]
	fort.chronicle.Cut(chronicle_len + 1)

/// Whether another swing at some work is due for this worker.
/datum/unit_test/fortress_ghosts/proc/swinging(mob/worker)
	for(var/datum/timedevent/timer as anything in worker.active_timers)
		if(timer.callBack?.delegate == TYPE_PROC_REF(/mob, keep_swinging))
			return TRUE
	return FALSE

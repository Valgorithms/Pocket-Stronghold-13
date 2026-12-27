/// Tests chunked lazy storey materialization, deferred rock-storey planning, and world_save integration.
/datum/unit_test/storey_lazy_compaction
	var/list/saved_gens
	var/datum/map_generator/sky_gen
	var/datum/map_generator/rock_gen
	var/datum/map_generator/unplanned_rock
	var/list/created_atoms = list()

/datum/unit_test/storey_lazy_compaction/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	var/turf/far = locate(min(world.maxx, A.x + STOREY_CHUNK_SIZE + 2), A.y, A.z)
	TEST_ASSERT(A && B && C && far, "test floor too small for chunk test")
	TEST_ASSERT(((A.x - 1) >> STOREY_CHUNK_SHIFT) != ((far.x - 1) >> STOREY_CHUNK_SHIFT), "far tile must sit in a different chunk")

	saved_gens = SSmapping.storey_generators.Copy()
	var/pieces_before = GLOB.storey_pieces_count
	var/pending_before = GLOB.storey_lazy_pending

	// Build a planned lazy sky storey (+1) with wall on A, rock floor on B, grass on C, grass on far.
	sky_gen = new /datum/map_generator/surface/sky(A.z)
	sky_gen.storey = 1
	sky_gen.lazy_storey = TRUE
	var/cells = world.maxx * world.maxy
	var/list/sky_buf = new /list(cells)
	for(var/i in 1 to cells)
		sky_buf[i] = " "
	sky_buf[MAPGEN_INDEX_OF(A.x, A.y)] = "W"
	sky_buf[MAPGEN_INDEX_OF(B.x, B.y)] = "R"
	sky_buf[MAPGEN_INDEX_OF(C.x, C.y)] = "G"
	sky_buf[MAPGEN_INDEX_OF(far.x, far.y)] = "G"
	sky_gen.storey_lazy_finish_plan(sky_buf)
	SSmapping.storey_generators[STOREY_KEY(1)] = sky_gen

	// Build a planned lazy rock storey (-1) with stone dug on A, lava on B, water on C, dirt on far.
	rock_gen = new /datum/map_generator/caves/upper(A.z)
	rock_gen.storey = -1
	rock_gen.lazy_storey = TRUE
	var/list/rock_buf = new /list(cells)
	for(var/i in 1 to cells)
		rock_buf[i] = " "
	rock_buf[MAPGEN_INDEX_OF(A.x, A.y)] = "."
	rock_buf[MAPGEN_INDEX_OF(B.x, B.y)] = "!"
	rock_buf[MAPGEN_INDEX_OF(C.x, C.y)] = "~"
	rock_buf[MAPGEN_INDEX_OF(far.x, far.y)] = "d"
	rock_gen.storey_lazy_finish_plan(rock_buf)
	SSmapping.storey_generators[STOREY_KEY(-1)] = rock_gen

	// Register an unplanned deferred rock storey (-2) to verify world_save skips it via bitmask.
	unplanned_rock = new /datum/map_generator/caves/middle_upper(A.z)
	unplanned_rock.storey = -2
	unplanned_rock.lazy_storey = TRUE
	unplanned_rock.lazy_planned = FALSE
	unplanned_rock.storey_lazy_register()
	SSmapping.storey_generators[STOREY_KEY(-2)] = unplanned_rock

	TEST_ASSERT_EQUAL(GLOB.storey_lazy_pending, pending_before + 3, "all three lazy generators registered")
	TEST_ASSERT(GLOB.storey_pieces_count >= pieces_before + 3, "storey_pieces_count stays positive while lazy")
	TEST_ASSERT(!storey_pieces_on(A, 1) && !storey_pieces_on(A, -1), "pieces are not spawned before access")

	// Prepare-save on far tile materializes ONLY far (not its neighbors) and records unplanned -2 in bitmask.
	var/was_tracking = GLOB.world_save_tracking
	GLOB.world_save_tracking = TRUE
	var/had_dirty_a = GLOB.world_save_dirty[A]
	var/had_dirty_far = GLOB.world_save_dirty[far]
	var/skipped = storey_lazy_prepare_save(far)
	TEST_ASSERT(skipped & storey_lazy_bit(-2), "unplanned storey -2 recorded in skipped bitmask")
	TEST_ASSERT(!unplanned_rock.lazy_planned, "saving did not force unplanned storey -2 to plan")
	TEST_ASSERT(storey_pieces_on(far, 1) && storey_pieces_on(far, -1), "single-tile prepare_save materialized far")
	TEST_ASSERT(!storey_pieces_on(A, 1), "chunk containing A remained unmaterialized")
	if(!had_dirty_far)
		TEST_ASSERT(!GLOB.world_save_dirty[far], "lazy materialization suppressed world_save_dirty")

	// Accessing A materializes A's chunk on sky (+1) and rock (-1) without dirtying world_save_dirty.
	TEST_ASSERT(!storey_walkable(A, 1) && storey_wall_at(A, 1), "sky W spawned natural wall")
	TEST_ASSERT(storey_walkable(B, 1) && !storey_wall_at(B, 1), "sky R spawned walkable rock floor")
	TEST_ASSERT(storey_sky_grass(C, 1), "sky G spawned grass hilltop")
	TEST_ASSERT(storey_dug(A, -1) && storey_walkable(A, -1), "rock . spawned walkable dug cell")
	TEST_ASSERT(storey_dug(B, -1) && !storey_walkable(B, -1), "rock ! spawned unwalkable lava cell")
	var/obj/structure/storey/dug/water_cell = storey_piece_at(C, -1, /obj/structure/storey/dug)
	TEST_ASSERT(water_cell?.fluid == "water", "rock ~ spawned water dug cell")
	if(!had_dirty_a)
		TEST_ASSERT(!GLOB.world_save_dirty[A], "chunk materialization suppressed world_save_dirty")

	// Later materializing far's chunk must NOT duplicate pieces already materialized by prepare_save.
	var/far_count_before = length(storey_pieces_on(far, -1))
	TEST_ASSERT(storey_dug(far, -1), "accessing far triggers its chunk")
	TEST_ASSERT_EQUAL(length(storey_pieces_on(far, -1)), far_count_before, "no duplicate pieces on pre-materialized tile")

	GLOB.world_save_tracking = was_tracking
	for(var/turf/T as anything in list(A, B, C, far))
		for(var/obj/structure/storey/P in T)
			if(P.storey == 1 || P.storey == -1)
				created_atoms += P

/datum/unit_test/storey_lazy_compaction/Destroy()
	QDEL_NULL(sky_gen)
	QDEL_NULL(rock_gen)
	QDEL_NULL(unplanned_rock)
	if(saved_gens)
		SSmapping.storey_generators = saved_gens
		saved_gens = null
	for(var/atom/A as anything in created_atoms)
		if(!QDELETED(A))
			qdel(A)
	created_atoms.Cut()
	return ..()

/// Tests lazy lighting_object skipping on sunlit areas, dynamic-light materialization, and area transitions.
/datum/unit_test/lazy_surface_lighting
	var/area/surface/test_sun_area
	var/area/fortress/den/test_dark_area
	var/area/orig_area
	var/turf/test_turf

/datum/unit_test/lazy_surface_lighting/Run()
	test_turf = run_loc_floor_bottom_left
	TEST_ASSERT(test_turf, "missing test turf")
	orig_area = test_turf.loc

	test_sun_area = new /area/surface
	test_sun_area.base_lighting_alpha = 255
	test_sun_area.static_lighting = TRUE
	test_turf.lighting_clear_overlay()
	test_turf.change_area(orig_area, test_sun_area)
	test_sun_area.contents += test_turf

	TEST_ASSERT(test_turf.lighting_skip_at_boot(), "sunlit area skips lighting_object at boot")
	test_turf.lighting_ensure_object()
	TEST_ASSERT(!test_turf.lighting_object, "non-forced lighting_ensure_object stays lazy on sunlit area")
	TEST_ASSERT_EQUAL(test_turf.get_lumcount(), 1, "sunlit turf without lighting_object reports full daylight")
	TEST_ASSERT(!test_turf.is_softly_lit(), "sunlit turf without lighting_object is not softly lit")

	// Forced ensure (as triggered by lighting_corner when a dynamic light hits) creates lighting_object.
	test_turf.lighting_ensure_object(TRUE)
	TEST_ASSERT(test_turf.lighting_object, "forced lighting_ensure_object creates lighting_object on demand")

	// Transitioning from sunlit (lazy, no lighting_object) to dark (/area/fortress/den) builds lighting_object.
	test_turf.lighting_clear_overlay()
	TEST_ASSERT(!test_turf.lighting_object, "cleared lighting_object before area transition")
	test_dark_area = new /area/fortress/den
	test_turf.change_area(test_sun_area, test_dark_area)
	test_dark_area.contents += test_turf
	TEST_ASSERT(test_turf.lighting_object, "moving into dark area builds lighting_object")
	TEST_ASSERT(test_turf.get_lumcount() <= 0.2, "dark area turf reports darkness")

/datum/unit_test/lazy_surface_lighting/Destroy()
	if(test_turf && orig_area)
		test_turf.change_area(test_turf.loc, orig_area)
		orig_area.contents += test_turf
		if(orig_area.static_lighting && !orig_area.base_lighting_alpha)
			test_turf.lighting_ensure_object()
	QDEL_NULL(test_sun_area)
	QDEL_NULL(test_dark_area)
	return ..()

/// Tests liquid_border_materials canonicalization and single-state border icon caching.
/datum/unit_test/liquid_border_cache

/datum/unit_test/liquid_border_cache/Run()
	var/turf/T = run_loc_floor_bottom_left
	TEST_ASSERT(T, "missing test turf")

	// Shape 0 (no water neighbors): 4 cardinals drawn, 4 diagonals canonicalized to 0.
	var/list/m0 = liquid_border_materials(T, 0)
	TEST_ASSERT_EQUAL(length(m0), 8, "always 8 entries matching GLOB.alldirs")
	TEST_ASSERT(m0[1] && m0[2] && m0[3] && m0[4], "all 4 cardinal borders populated for shape 0")
	TEST_ASSERT(!m0[5] && !m0[6] && !m0[7] && !m0[8], "all 4 diagonal borders canonicalized to 0 for shape 0")

	// Shape 15 (all 4 cardinals water, no diagonal water): 4 cardinals 0, 4 diagonals drawn.
	var/list/m15 = liquid_border_materials(T, 15)
	TEST_ASSERT(!m15[1] && !m15[2] && !m15[3] && !m15[4], "all 4 cardinal borders canonicalized to 0 for shape 15")
	TEST_ASSERT(m15[5] && m15[6] && m15[7] && m15[8], "all 4 diagonal borders populated for shape 15")

	// Single-state border icon caches cleanly and only holds 1 state (not all 47).
	var/icon/I = create_material_icon(null, 'dwarfs/icons/turf/water_borders.dmi', "water-0", m0)
	TEST_ASSERT(istype(I), "single-state water border icon generated")
	TEST_ASSERT(length(I.IconStates()) <= 1, "cached water border holds only a single state instead of all 47")

/// Tests CPU, pathfinding, storey counter/cache, work order, and GC optimizations.
/datum/unit_test/perf_runtime_optimizations

/datum/unit_test/perf_runtime_optimizations/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	TEST_ASSERT(A && B && C, "test floor too small")

	// 1. storey_joined_state cache updates on wall build and invalidates on neighbor removal.
	var/obj/structure/storey/wall/w1 = allocate(/obj/structure/storey/wall, A, -1)
	w1.icon_state = "rockwall-0"
	var/state_alone = storey_joined_state(w1)
	TEST_ASSERT_EQUAL(w1.joined_state_cache, state_alone, "wall joined state cached")
	var/obj/structure/storey/wall/w2 = allocate(/obj/structure/storey/wall, B, -1)
	w2.icon_state = "rockwall-0"
	TEST_ASSERT(isnull(w1.joined_state_cache), "adding adjacent wall invalidated cache")
	var/state_joined = storey_joined_state(w1)
	TEST_ASSERT_NOTEQUAL(state_joined, state_alone, "joined state reflects adjacent wall")
	qdel(w2)
	TEST_ASSERT(isnull(w1.joined_state_cache), "removing adjacent wall invalidated cache")
	TEST_ASSERT_EQUAL(storey_joined_state(w1), state_alone, "recomputed state matches original")
	qdel(w1)

	// 2. GLOB.storey_opaque_turfs & GLOB.storey_floor_turfs O(1) counters stay exact.
	var/obj/structure/mineral_door/door = allocate(/obj/structure/mineral_door, B)
	TEST_ASSERT(!GLOB.storey_opaque_turfs[B], "surface door does not enter storey_opaque_turfs")
	door.set_storey(-1)
	TEST_ASSERT(GLOB.storey_opaque_turfs[B] >= 1, "off-surface closed door enters storey_opaque_turfs")
	door.set_opacity(FALSE)
	TEST_ASSERT(!GLOB.storey_opaque_turfs[B], "opening door removes it from storey_opaque_turfs")
	door.set_opacity(TRUE)
	TEST_ASSERT(GLOB.storey_opaque_turfs[B] >= 1, "closing door re-adds to storey_opaque_turfs")
	qdel(door)
	TEST_ASSERT(!GLOB.storey_opaque_turfs[B], "qdel door cleans up storey_opaque_turfs")

	var/obj/structure/drawbridge/bridge = allocate(/obj/structure/drawbridge, B)
	TEST_ASSERT(GLOB.storey_floor_turfs[B] >= 1, "lowered drawbridge enters storey_floor_turfs")
	bridge.set_raised(TRUE)
	TEST_ASSERT(!GLOB.storey_floor_turfs[B], "raised drawbridge leaves storey_floor_turfs")
	bridge.set_raised(FALSE)
	TEST_ASSERT(GLOB.storey_floor_turfs[B] >= 1, "lowered drawbridge re-enters storey_floor_turfs")
	qdel(bridge)
	TEST_ASSERT(!GLOB.storey_floor_turfs[B], "qdel drawbridge cleans up storey_floor_turfs")

	// 3. dwarf_ai_ladder_blocked blocks undug rock and dense surface walls, allows dug rock.
	TEST_ASSERT(dwarf_ai_ladder_blocked(A, -1), "ladder blocked into undug rock")
	var/obj/structure/storey/dug/dA = allocate(/obj/structure/storey/dug, A, -1)
	TEST_ASSERT(!dwarf_ai_ladder_blocked(A, -1), "ladder allowed into dug rock")
	qdel(dA)

	// 4. siege_find_way finds a valid path in forward order with alist() + Swap() reversal.
	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human, A)
	var/turf/D = get_step(C, EAST)
	var/list/way = siege_find_way(walker, D, 0)
	TEST_ASSERT(islist(way) && length(way) >= 2, "siege_find_way returns a path")
	TEST_ASSERT_EQUAL(way[1][1], B, "siege_find_way path begins with step adjacent to start")

	// 5. GLOB.world_items tracks item creation and Destroy, and trade_category cache returns exact category.
	var/obj/item/pickaxe/pick = allocate(/obj/item/pickaxe, A)
	TEST_ASSERT(GLOB.world_items[pick], "initialized item tracked in GLOB.world_items")
	TEST_ASSERT_EQUAL(trade_category(pick), "tools", "trade_category identifies pickaxe as tools")
	TEST_ASSERT_EQUAL(trade_category(pick), "tools", "cached trade_category matches")
	qdel(pick)
	TEST_ASSERT(!GLOB.world_items[pick], "qdel item removed from GLOB.world_items")

	// 6. work_goods_counts(need_loose = FALSE) skips loose scan until requested.
	var/datum/fortress_state/fort = new
	var/list/stock_only = fort.work_goods_counts(FALSE)
	TEST_ASSERT(islist(stock_only[WORK_COUNTS_STOCKPILE]) && isnull(stock_only[WORK_COUNTS_LOOSE]), "stockpile-only query skips loose scan")
	var/list/with_loose = fort.work_goods_counts(TRUE)
	TEST_ASSERT(islist(with_loose[WORK_COUNTS_LOOSE]), "loose query populates WORK_COUNTS_LOOSE on demand")
	qdel(fort)

	// 7. compass/Destroy() cleans up core and tracking_user refs.
	var/obj/item/compass/comp = allocate(/obj/item/compass, A)
	comp.tracking_user = walker
	comp.tracking = TRUE
	qdel(comp)
	TEST_ASSERT(!comp.tracking && isnull(comp.tracking_user) && isnull(comp.core), "compass Destroy clears tracking state")

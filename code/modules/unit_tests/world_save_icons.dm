/// Things coloured by their materials still have a picture after a save: their icon is made
/// while running, has no name, and must be made again on load.
/datum/unit_test/world_save_icons

/datum/unit_test/world_save_icons/Run()
	var/turf/T = run_loc_floor_bottom_left
	var/checked = 0
	for(var/obj/path as anything in typesof(/obj/structure/closet/crate/wooden, /obj/structure/memorial_slab, /obj/structure/anvil, \
		/obj/structure/chair/wood, /obj/structure/table/wood, /obj/item/pickaxe, /obj/item/ingot, /obj/item/chisel, /obj/item/builder_hammer, \
		/obj/item/reagent_containers/glass/flask, /obj/item/stack/sheet/planks))
		var/obj/original = allocate(path, T)
		if(QDELETED(original))
			continue
		var/list/record = json_decode(json_encode(SSworld_save.save_atom(original)))
		var/atom/movable/copy = SSworld_save.load_atom(record, T)
		TEST_ASSERT(copy, "[path] loads")
		TEST_ASSERT(copy.icon, "[path] has a picture after a load")
		TEST_ASSERT_EQUAL("[copy.icon]", "[original.icon]", "[path] looks the same after a load")
		// Saves written before the fix hold a nameless icon.
		record["v"] = (record["v"] || list()) + list("icon" = "icon:")
		var/atom/movable/old_copy = SSworld_save.load_atom(record, T)
		TEST_ASSERT(old_copy.icon, "[path] has a picture after loading an older save")
		checked++
		qdel(copy)
		qdel(old_copy)
		qdel(original)
	TEST_ASSERT(checked > 5, "things were checked")

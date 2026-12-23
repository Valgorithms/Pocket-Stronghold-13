/// Things that open and close come back from a save as they stood. Saves keep whether a door
/// stood open, a drawbridge was raised or a wall has an arrow slit, but not opacity (it is set
/// through set_opacity(), never from a saved value) or pictures kept in vis_contents, and they do
/// keep that a door was in the middle of moving. world_save_loaded() puts each of these right.
/datum/unit_test/world_save_openings

/// Fails the test and goes on, so one run names everything that came back wrong.
#define EXPECT(assertion, reason) if(!(assertion)) { Fail("Assertion failed: [reason]") }

/// What comes back when thing is saved and loaded at T, the way a save file holds it.
/datum/unit_test/world_save_openings/proc/reload(atom/movable/thing, turf/T)
	var/list/record = json_decode(json_encode(SSworld_save.save_atom(thing)))
	qdel(thing)
	return SSworld_save.load_atom(record, T)

/// Leaves door as Open() does, without its wait.
/datum/unit_test/world_save_openings/proc/open_door(obj/structure/mineral_door/door)
	door.set_opacity(FALSE)
	door.set_density(FALSE)
	door.door_opened = TRUE
	door.layer = OPEN_DOOR_LAYER
	door.update_icon()

/datum/unit_test/world_save_openings/Run()
	var/turf/A = run_loc_floor_bottom_left
	var/turf/B = get_step(A, EAST)
	var/turf/C = get_step(B, EAST)
	TEST_ASSERT(A && B && C, "test floor too small")

	// Doors on the surface.
	var/obj/structure/mineral_door/door = reload(new /obj/structure/mineral_door(A), A)
	EXPECT(!door.door_opened && door.density && door.opacity, "a door saved closed comes back closed and blocks sight")
	open_door(door)
	door = reload(door, A)
	EXPECT(door.door_opened && !door.density, "a door saved open comes back open")
	EXPECT(!door.opacity, "a door that comes back open does not block sight")
	// One saved in the second it takes to open or close would refuse every hand afterwards.
	door.isSwitchingStates = TRUE
	door = reload(door, A)
	EXPECT(!door.isSwitchingStates, "a door saved while it closed can be used after a load")
	EXPECT(door.door_opened && !door.density && !door.opacity, "a door saved while it closed comes back open")
	qdel(door)
	door = new /obj/structure/mineral_door(A)
	door.isSwitchingStates = TRUE
	door.set_opacity(FALSE) // Open() lets the sight through before the door has swung
	door = reload(door, A)
	EXPECT(!door.isSwitchingStates, "a door saved while it opened can be used after a load")
	EXPECT(!door.door_opened && door.density && door.opacity, "a door saved while it opened comes back closed")
	qdel(door)

	// Doors on a storey: what they block is their storey's (storey_opaque), never the surface tile's.
	var/obj/structure/storey/dug/cell = allocate(/obj/structure/storey/dug, B, -1)
	door = new /obj/structure/mineral_door(B)
	door.set_storey(-1)
	door = reload(door, B)
	EXPECT(door.storey == -1, "a door comes back on its storey")
	EXPECT(!door.opacity && door.storey_opaque, "a closed door on a storey comes back blocking its storey only")
	open_door(door)
	door = reload(door, B)
	EXPECT(door.door_opened && !door.opacity && !door.storey_opaque, "an open door on a storey comes back blocking nothing")
	EXPECT(storey_see_through(B, -1), "sight on its storey passes the open door after a load")
	qdel(door)
	qdel(cell)

	// Drawbridges, on the surface and on a storey.
	var/obj/structure/drawbridge/bridge = reload(new /obj/structure/drawbridge(A), A)
	EXPECT(!bridge.raised && !bridge.density && !bridge.opacity && bridge.storey_floor, "a lowered drawbridge comes back lowered")
	bridge.set_raised(TRUE)
	bridge = reload(bridge, A)
	EXPECT(bridge.raised && bridge.density && !bridge.storey_floor, "a raised drawbridge comes back raised")
	EXPECT(bridge.opacity, "a drawbridge that comes back raised blocks sight")
	bridge.set_storey(1)
	bridge = reload(bridge, A)
	EXPECT(bridge.raised && !bridge.opacity && bridge.storey_opaque, "a raised drawbridge on a storey comes back blocking its storey only")
	bridge.set_raised(FALSE)
	bridge = reload(bridge, A)
	EXPECT(!bridge.raised && !bridge.opacity && !bridge.storey_opaque && bridge.storey_floor, "a lowered drawbridge on a storey comes back as a floor that blocks nothing")
	qdel(bridge)

	// A fence gate: its lower half is drawn apart from the gate while it stands open.
	var/obj/structure/gate/wooden/gate = new(A)
	TEST_ASSERT(gate.toggle_open() && gate.open, "the gate opens")
	gate = reload(gate, A)
	EXPECT(gate.open, "a gate saved open comes back open")
	EXPECT(gate.lower_gate in gate.vis_contents, "a gate that comes back open has its lower half drawn")
	EXPECT(gate.toggle_open() && !gate.open && !(gate.lower_gate in gate.vis_contents), "a gate that came back open closes again")
	gate = reload(gate, A)
	EXPECT(!gate.open && !(gate.lower_gate in gate.vis_contents), "a gate saved closed comes back closed")
	qdel(gate)

	// An arrow slit carved through a stone wall is seen through.
	var/old_type = C.type
	var/turf/closed/wall/stone/wall = C.ChangeTurf(/turf/closed/wall/stone)
	wall.set_fortified(NORTH)
	TEST_ASSERT(!wall.opacity, "an arrow slit is seen through")
	var/list/cell_record = json_decode(json_encode(list("turf" = SSworld_save.save_atom_turf(wall), "contents" = list())))
	wall.ChangeTurf(old_type)
	wall = SSworld_save.load_cell(C, cell_record)
	TEST_ASSERT(istype(wall) && wall.fortified_dir == NORTH, "a wall with an arrow slit comes back with it")
	EXPECT(!wall.opacity, "an arrow slit that comes back is seen through")
	wall.set_fortified(0)
	cell_record = json_decode(json_encode(list("turf" = SSworld_save.save_atom_turf(wall), "contents" = list())))
	wall.ChangeTurf(old_type)
	wall = SSworld_save.load_cell(C, cell_record)
	EXPECT(istype(wall) && wall.opacity, "a whole stone wall comes back blocking sight")
	wall.ChangeTurf(old_type)

#undef EXPECT

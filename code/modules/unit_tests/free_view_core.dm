/// Shared-core 2.5D free_view adapter contract for Pocket Stronghold 13:
/// verifies core_hooks plane/icon/client bindings, TG rendering-plate plane master,
/// map_turn, creature_depth, storey-aware tile_parts, lighting, solid furniture
/// classification, climb flights, SSfree_view tick, and clean qdel teardown.
/datum/unit_test/free_view_core

/datum/unit_test/free_view_core/Run()
	var/datum/core_hooks/H = core_hooks()
	TEST_ASSERT(istype(H, /datum/core_hooks/ps13), "core_hooks() uses PS13 subtype")
	TEST_ASSERT_EQUAL(H.free_view_tiles_icon(), 'core/core/icons/free_view_tiles.dmi', "free_view_tiles_icon points at core submodule icon")
	TEST_ASSERT_EQUAL(H.free_view_game_plane(), GAME_PLANE, "free_view_game_plane matches TG GAME_PLANE")
	TEST_ASSERT_EQUAL(H.free_view_hud_plane(), HUD_PLANE, "free_view_hud_plane matches TG HUD_PLANE")
	TEST_ASSERT_EQUAL(H.free_view_tilt_plane(), FREE_VIEW_TILT_PLANE, "free_view_tilt_plane matches FREE_VIEW_TILT_PLANE")
	TEST_ASSERT(isnull(H.free_view_chat_plane()), "free_view_chat_plane stays null on non-turned RENDER_PLANE_NON_GAME")
	TEST_ASSERT_EQUAL(H.free_view_clients(), GLOB.clients, "free_view_clients returns GLOB.clients")

	var/atom/movable/screen/plane_master/free_view_tilt/PM = new
	TEST_ASSERT_EQUAL(PM.plane, FREE_VIEW_TILT_PLANE, "tilt plane master uses FREE_VIEW_TILT_PLANE")
	TEST_ASSERT_EQUAL(PM.render_relay_plane, RENDER_PLANE_MASTER, "tilt plane master relays independently to RENDER_PLANE_MASTER")

	var/datum/map_turn/free_view/ps13/MT = new(null)
	TEST_ASSERT_EQUAL(MT.map_control_id(), "mapwindow.map", "map_control_id targets TG mapwindow.map")
	TEST_ASSERT(!MT.skip_plane_master(PM), "TG rendering-plate adapter does not skip relay plane masters")
	qdel(PM)
	var/list/planes = MT.turned_planes()
	TEST_ASSERT(RENDER_PLANE_GAME in planes, "turned_planes includes RENDER_PLANE_GAME")
	TEST_ASSERT(FREE_VIEW_TILT_PLANE in planes, "turned_planes includes FREE_VIEW_TILT_PLANE")
	TEST_ASSERT_EQUAL(map_turn_fold(270), -90, "map_turn_fold folds 270 to -90")
	TEST_ASSERT_EQUAL(map_turn_quarter(46), 90, "map_turn_quarter snaps 46 to 90")
	TEST_ASSERT_EQUAL(map_turn_grown_view("40x30", null, TILT_SQUASH, MAP_TURN_SPARE, MAP_TURN_VIEW_MAX, MAP_TURN_VIEW_TILT_MAX, TRUE), "58x58", "map_turn_grown_view clamp_max preserves parity up to tilted cap")
	TEST_ASSERT_EQUAL(free_view_move_dir_for(NORTH, 0, 0), NORTH, "move dir unchanged at 0 deg")
	TEST_ASSERT_EQUAL(free_view_move_dir_for(NORTH, 45, 0), NORTHEAST, "move dir rotates +45 deg between quarters")
	TEST_ASSERT_EQUAL(free_view_move_dir_for(EAST, 90, 90), EAST, "move dir unchanged at exact 90 deg quarter")
	TEST_ASSERT_EQUAL(free_view_move_dir_for(EAST, 135, 90), SOUTHEAST, "move dir rotates +45 deg past 90 deg quarter")
	TEST_ASSERT_EQUAL(free_view_move_dir_for(NORTH, 315, 0), NORTHWEST, "move dir rotates -45 deg at 315 deg")
	qdel(MT)

	var/datum/free_view/ps13/V = H.free_view_new_view(null)
	TEST_ASSERT(istype(V), "free_view_new_view constructs /datum/free_view/ps13")
	TEST_ASSERT_EQUAL(V.tilt_plane, FREE_VIEW_TILT_PLANE, "free_view caches FREE_VIEW_TILT_PLANE")
	TEST_ASSERT_EQUAL(V.fv_tiles_ic, 'core/core/icons/free_view_tiles.dmi', "free_view caches core tiles icon")

	var/turf/T = run_loc_floor_bottom_left
	TEST_ASSERT(isturf(T), "test turf available")
	var/list/parts = V.fv_tile_parts(T)
	TEST_ASSERT_EQUAL(length(parts), 6, "fv_tile_parts returns 6-element tuple")
	TEST_ASSERT(istext(V.fv_tile_light(T)), "fv_tile_light returns hex color text")

	// Daylight counts where a tile has lamps of its own as well: whoever stands by a lantern at noon isn't dark.
	var/area/ground = T.loc
	var/old_light = ground.base_lighting_alpha
	var/had_object = T.lighting_object
	ground.base_lighting_alpha = 255
	T.lighting_ensure_object(TRUE)
	TEST_ASSERT(T.lighting_object, "The test tile has a light of its own")
	TEST_ASSERT_EQUAL(V.fv_tile_light(T), "#ffffff", "Whoever stands in full daylight is bright")
	ground.base_lighting_alpha = old_light
	if(!had_object)
		qdel(T.lighting_object, TRUE)

	// What blocks a glow is a black copy of the thing on a plane of its own. It is never drawn over the thing.
	var/obj/effect/fortress_fire/fire = allocate(/obj/effect/fortress_fire, T)
	COMPILE_OVERLAYS(fire)
	var/blockers = 0
	for(var/mutable_appearance/piece as anything in V.standing_overlays(fire.overlays))
		if(piece.plane == EMISSIVE_PLANE)
			blockers++
	TEST_ASSERT_EQUAL(blockers, 1, "A fire's picture keeps what blocks a glow on its own plane")
	var/obj/structure/chair/wood/seat = allocate(/obj/structure/chair/wood, T)
	var/mutable_appearance/blocker = emissive_blocker(seat.icon, seat.icon_state)
	seat.add_overlay(blocker)
	COMPILE_OVERLAYS(seat)
	TEST_ASSERT(H.free_view_piece_unseen(blocker), "Nobody sees what blocks a glow")
	TEST_ASSERT(!H.free_view_piece_unseen(mutable_appearance(seat.icon, seat.icon_state)), "An overlay of the thing itself is seen")
	var/icon/drawn = tilt_drawn(seat, SOUTH)
	var/coloured = FALSE
	for(var/x in 1 to drawn.Width())
		for(var/y in 1 to drawn.Height())
			var/pixel = drawn.GetPixel(x, y)
			if(pixel && pixel != "#000000")
				coloured = TRUE
	TEST_ASSERT(coloured, "A chair in the tilted view is no black shape")

	// Under the surface a lamp's light ends in the middle of a tile. What lies there is as bright as the ground, not black.
	var/datum/storey_view/seen = new(null)
	seen.storey = -1
	seen.open = alist()
	seen.tiles = alist()
	seen.tiles[T] = list("-1:", 255, null, -1, list(255, 155, 255, 155))
	TEST_ASSERT_EQUAL(V.under_light(T, seen), rgb(50, 50, 50), "What stands where a lamp's light fades out is lit as the ground is")
	seen.tiles[T] = list("-1:", 0, null, -1, list(60, 60, 60, 60))
	TEST_ASSERT_EQUAL(V.under_light(T, seen), "#ffffff", "Whatever shines on its own tile is bright")
	qdel(seen)

	// Multi-storey wall detection and upper-storey fv_wall_beside (opacity == FALSE, storey_opaque == TRUE)
	var/obj/structure/storey/wall/SW = allocate(/obj/structure/storey/wall, T, 1)
	TEST_ASSERT_EQUAL(V.fv_storey_of(SW), 1, "fv_storey_of delegates to storey_of()")
	var/list/storey_parts = V.fv_tile_parts(T)
	TEST_ASSERT_EQUAL(storey_parts[1]["1"], SW, "fv_tile_parts detects upper-storey /obj/structure/storey/wall")
	TEST_ASSERT_EQUAL(storey_parts[4], 1, "fv_tile_parts reports top storey 1")
	var/turf/T_east = get_step(T, EAST)
	TEST_ASSERT(isturf(T_east), "adjacent east turf available")
	TEST_ASSERT_EQUAL(V.fv_wall_beside(T_east, 1), SW, "fv_wall_beside detects upper-storey wall despite opacity == FALSE")

	// Closed vs open door in fv_is_opening and fv_tile_parts
	var/obj/structure/mineral_door/md = allocate(/obj/structure/mineral_door, T_east)
	md.density = TRUE
	TEST_ASSERT(V.fv_is_opening(md), "closed mineral_door is an opening")
	var/list/door_closed_parts = V.fv_tile_parts(T_east)
	TEST_ASSERT_EQUAL(door_closed_parts[2]["0"], md, "closed mineral_door populates openings[0]")
	md.density = FALSE
	TEST_ASSERT(!V.fv_is_opening(md), "open mineral_door is not a closed opening")
	var/list/door_open_parts = V.fv_tile_parts(T_east)
	TEST_ASSERT(isnull(door_open_parts[2]["0"]), "open mineral_door is excluded from openings[0] so ajar lintels render")

	// Solid furniture classification and 3D piece building
	var/obj/structure/table/tbl = allocate(/obj/structure/table, T)
	var/obj/structure/chair/stone/chr = allocate(/obj/structure/chair/stone, T)
	var/obj/structure/closet/cls = allocate(/obj/structure/closet, T)
	var/obj/structure/stairs/str = allocate(/obj/structure/stairs, T)
	var/obj/structure/ladder/lad = allocate(/obj/structure/ladder, T)
	TEST_ASSERT_EQUAL(V.fv_solid_shape(tbl), TILT_SHAPE_TABLE, "table classifies as TILT_SHAPE_TABLE")
	TEST_ASSERT_EQUAL(V.fv_solid_shape(chr), TILT_SHAPE_CHAIR, "chair classifies as TILT_SHAPE_CHAIR")
	TEST_ASSERT_EQUAL(V.fv_solid_shape(allocate(/obj/structure/chair/log, T)), 0, "a loose log is no chair with a back")
	TEST_ASSERT(V.fv_atom_stands(allocate(/obj/item/pickaxe, T)), "items stand, so that tables and upper floors lift them")
	TEST_ASSERT_EQUAL(V.fv_solid_shape(cls), TILT_SHAPE_BOX, "closet classifies as TILT_SHAPE_BOX")
	TEST_ASSERT_EQUAL(V.fv_solid_shape(str), TILT_SHAPE_CLIMB, "stairs classify as TILT_SHAPE_CLIMB")
	TEST_ASSERT_EQUAL(V.fv_solid_shape(lad), TILT_SHAPE_CLIMB, "ladder classifies as TILT_SHAPE_CLIMB")
	var/list/tbl_pieces = V.solid_pieces(tbl, TILT_SHAPE_TABLE, SOUTH)
	TEST_ASSERT(length(tbl_pieces) > 0, "solid_pieces builds 3D table geometry")
	var/list/lad_climb = V.fv_tilt_climb(lad)
	TEST_ASSERT(islist(lad_climb) && lad_climb[CLIMB_KIND] == CLIMB_LADDER, "fv_tilt_climb returns CLIMB_LADDER for ladder")

	// What is on a table or a chair is as high as that, and whoever is in a bed lies along it.
	var/obj/item/pickaxe/on_table = allocate(/obj/item/pickaxe, T)
	TEST_ASSERT(V.fv_solid_on_table(on_table) > 0, "a thing on a table is lifted")
	TEST_ASSERT_EQUAL(V.fv_solid_on_table(allocate(/obj/item/pickaxe, T_east)), 0, "a thing on the ground is not")
	var/obj/structure/bed/bed = allocate(/obj/structure/bed, T_east)
	var/list/bed_pieces = V.solid_pieces(bed, V.fv_solid_shape(bed), SOUTH|EAST)
	TEST_ASSERT(length(bed_pieces) >= 6, "a bed has a mattress, a side and two ends")
	TEST_ASSERT_EQUAL(V.fv_solid_shape(allocate(/obj/structure/bed/bedding, T_east)), 0, "bedding on the ground has no legs")
	var/mob/living/carbon/human/sleeper = allocate(/mob/living/carbon/human, T_east)
	TEST_ASSERT_EQUAL(V.fv_solid_on_seat(sleeper), 0, "whoever stands by a bed is not lifted")
	bed.buckle_mob(sleeper, TRUE)
	TEST_ASSERT_EQUAL(V.bed_of(sleeper), bed, "the view knows whose bed it is")
	TEST_ASSERT(V.fv_solid_on_seat(sleeper) > 0, "whoever is in a bed is on its mattress")
	bed.unbuckle_mob(sleeper, TRUE)

	// Something poured is seen on the tile it falls on, from every side.
	var/obj/effect/temp_visual/pouring/stream = allocate(/obj/effect/temp_visual/pouring, T_east)
	var/datum/storey_test_client/looker = new
	V.owner = looker
	var/list/poured = V.standing_picture(stream)
	V.owner = null
	var/image/poured_picture = poured[1]
	TEST_ASSERT(!poured[5] && poured_picture.pixel_y == -stream.pixel_y, "a stream stands about the middle of its tile")

	// The ground is turned with the map where it shows which way it lies, and its new picture takes the old one's place.
	var/turf/open/edge = T_east
	var/old_junction = edge.smoothing_junction
	edge.smoothing_junction = NORTH
	TEST_ASSERT(V.fv_turf_shows(edge), "ground that ends at one side shows which way it lies")
	edge.smoothing_junction = old_junction
	var/image/free_view_picture/sent = new
	sent.dir = SOUTH
	var/image/free_view_picture/turned = new
	turned.dir = EAST
	var/list/pic = list(turned)
	V.fv_repaint_picture(sent, pic)
	TEST_ASSERT(sent.dir == EAST && pic[1] == sent, "a flat picture the client has is painted anew after another quarter turn")

	// A wall is drawn with what it is built of.
	var/list/wall_states = icon_states(H.free_view_walls_icon())
	SW.icon = 'dwarfs/icons/turf/walls_wooden.dmi'
	TEST_ASSERT_EQUAL(V.fv_wall_texture(SW), "planks", "a wooden wall is made of planks")
	SW.icon = 'dwarfs/icons/turf/walls_stone.dmi'
	TEST_ASSERT_EQUAL(V.fv_wall_texture(SW), "stone", "a stone wall is made of stones")
	for(var/texture in list("planks", "stone", "rock"))
		TEST_ASSERT(texture in wall_states, "there is a picture of [texture]")

	// Upper floors are drawn in the colours of their material, not as the template they are made from.
	var/obj/structure/storey/floor/upper = allocate(/obj/structure/storey/floor, T_east, 1)
	var/mutable_appearance/floor_look = V.fv_floor_look(upper)
	TEST_ASSERT(floor_look?.icon && floor_look.icon != initial(upper.icon), "an upper floor has the colours of its material")

	// Creature depth layer math, non-aliasing creature pruning, and subsystem tick sanity
	var/mob/living/carbon/human/M = allocate(/mob/living/carbon/human, T)
	var/mob/living/carbon/human/M2 = allocate(/mob/living/carbon/human, T_east)
	var/image/img1 = image(null, M)
	var/image/img2 = image(null, M2)
	V.creatures[M] = img1
	V.creatures[M2] = img2
	var/list/want = list()
	want[M] = img1
	V.prune_creatures(want)
	TEST_ASSERT(V.creatures != want, "prune_creatures does not alias creatures to want/creature_depth_shown")
	TEST_ASSERT_EQUAL(V.creatures[M], img1, "prune_creatures keeps tracked mob in want")
	TEST_ASSERT(isnull(V.creatures[M2]), "prune_creatures drops mob absent from want")
	TEST_ASSERT(V.fv_atom_stands(M), "human mobs stand upright in 2.5D")
	var/depth_n = creature_depth_layer(M, NORTH)
	TEST_ASSERT(isnum(depth_n), "creature_depth_layer computes numeric depth layer")
	TEST_ASSERT(istype(SSfree_view), "SSfree_view subsystem exists")
	SSfree_view.fire()

	qdel(V)
	TEST_ASSERT(QDELETED(V), "free_view tears down cleanly via qdel")

/// People are named pictures already (for what blocks the glow behind them): turned views take them over all the same,
/// walking or not, and give them back as they were.
/datum/unit_test/free_view_people

/datum/unit_test/free_view_people/Run()
	var/turf/T = run_loc_floor_bottom_left
	var/mob/living/carbon/human/M = allocate(/mob/living/carbon/human, T)
	M.set_species(/datum/species/dwarf)
	var/own = M.render_target
	TEST_ASSERT_EQUAL(own, ref(M), "a person's picture has a name of its own")
	TEST_ASSERT(core_hooks().creature_depth_fits(M), "a turned view takes a person over")
	M.creature_depth_hide()
	TEST_ASSERT(M.creature_depth_hidden, "the person is drawn by the view")
	M.creature_depth_show()
	TEST_ASSERT(!M.creature_depth_hidden, "the person is drawn as they are again")
	TEST_ASSERT_EQUAL(M.render_target, own, "and their picture has its old name")
	var/mob/living/simple_animal/hostile/cave_dragon/forgotten/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/forgotten, T)
	TEST_ASSERT(isnull(core_hooks().limb_joints(beast)), "a beast has no joints, and may be asked")

/// A view turned halfway between two sides shows a creature from there, if its icon has such pictures: it stands, walks and
/// strikes there as its own picture does, and nothing stays behind when nobody looks any more.
/datum/unit_test/creature_slants

/datum/unit_test/creature_slants/Run()
	var/turf/T = run_loc_floor_bottom_left
	var/mob/living/simple_animal/hostile/cave_dragon/forgotten/beast = allocate(/mob/living/simple_animal/hostile/cave_dragon/forgotten, T)
	beast.toggle_ai(AI_OFF)
	beast.set_body_plan("brute")
	beast.setDir(SOUTH)
	for(var/ending in list("", "_walk", "_attack", "_breath", "_idle", "_look"))
		TEST_ASSERT(limb_has_state('dwarfs/icons/mob/dragon.dmi', "dragon_slant[ending]"), "The dragon has a picture from between its sides for \"[ending]\"")
	for(var/ending in list("", "_walk", "_attack", "_idle"))
		TEST_ASSERT(limb_has_state('dwarfs/icons/mob/hydra.dmi', "hydra_slant[ending]"), "The hydra has a picture from between its sides for \"[ending]\"")
		TEST_ASSERT(limb_has_state('dwarfs/icons/mob/roc.dmi', "roc_slant[ending]"), "The roc has a picture from between its sides for \"[ending]\"")
		TEST_ASSERT(limb_has_state('dwarfs/icons/mob/titan.dmi', "titan_slant[ending]"), "The titan has a picture from between its sides for \"[ending]\"")
		TEST_ASSERT(limb_has_state(beast.icon, "forgotten_brute_slant[ending]"), "The brute has a picture from between its sides for \"[ending]\"")
	TEST_ASSERT(isnull(beast.slant_for(0)), "From its side it is shown as it is")
	TEST_ASSERT(isnull(beast.slant_for(-20)), "and from near its side too")
	TEST_ASSERT(!length(beast.slants), "without a second picture")

	var/obj/effect/creature_slant/past = beast.slant_for(45)
	var/obj/effect/creature_slant/before = beast.slant_for(-45)
	TEST_ASSERT(istype(past) && istype(before) && past != before, "It has a picture for either way")
	TEST_ASSERT_EQUAL(beast.slant_for(30), past, "and keeps it")
	TEST_ASSERT((past in beast.vis_contents) && findtext(past.render_target, "*") == 1, "The picture is hidden but for those who are shown it")
	TEST_ASSERT_EQUAL(past.icon_state, "forgotten_brute_slant", "It stands")
	TEST_ASSERT_EQUAL(past.dir, SOUTH, "It faces the way the creature does")
	TEST_ASSERT_EQUAL(before.dir, WEST, "From 45 degrees before the quarter it is seen as from 45 past the one before")
	beast.setDir(EAST)
	TEST_ASSERT_EQUAL(past.dir, EAST, "It turns with the creature")
	TEST_ASSERT_EQUAL(before.dir, SOUTH, "from either way")

	var/turf/next = get_step(T, EAST)
	TEST_ASSERT(beast.Move(next, EAST), "The creature takes a step")
	beast.slant_for(45)
	TEST_ASSERT_EQUAL(past.icon_state, "forgotten_brute_slant_walk", "It walks")
	beast.stepped_at = 0
	beast.slant_for(45)
	TEST_ASSERT_EQUAL(past.icon_state, "forgotten_brute_slant", "and stands again")
	TEST_ASSERT(beast.creature_plays("attack"), "It strikes")

	beast.set_body_plan("blob")
	TEST_ASSERT(isnull(beast.slant_for(45)), "A creature without such pictures shows its nearest side")
	past.looked = -INFINITY
	past.check_looked()
	TEST_ASSERT(QDELETED(past) && beast.slants["-45"] == before && length(beast.slants) == 1, "The picture goes when nobody looks")
	qdel(beast)
	TEST_ASSERT(QDELETED(before), "and with the creature")

// Shared-core 2.5D / arbitrary-angle view adapter for Pocket Stronghold 13.
//
// Wires core/core/modules/free_view/ into PS13's /tg/station rendering plates
// (RENDER_PLANE_GAME + FREE_VIEW_TILT_PLANE relayed onto RENDER_PLANE_MASTER),
// /datum/view_data viewport wrapper, storey_index multi-storey fortresses,
// dynamic lighting corners, and core moving limbs (CORE_HAS_LIMBS).

/// This game's own shapes: a drawbridge on end or on its way (drawbridge.dm), a bed (beds_tables.dm), and a fence or its gate (fences.dm).
#define TILT_SHAPE_BRIDGE 101
#define TILT_SHAPE_BED 102
#define TILT_SHAPE_FENCE 103

/// Plane master for 2.5D raised walls, furniture, and upright pictures.
/// Relays independently onto RENDER_PLANE_MASTER above RENDER_PLANE_GAME / RENDER_PLANE_ABOVE_GAME
/// and below RENDER_PLANE_NON_GAME / HUD_PLANE so straight-plane mode never double-rotates.
/atom/movable/screen/plane_master/free_view_tilt
	name = "free view tilt plane master"
	plane = FREE_VIEW_TILT_PLANE
	appearance_flags = PLANE_MASTER
	blend_mode = BLEND_OVERLAY
	render_relay_plane = RENDER_PLANE_MASTER

// ---- Core hooks ----

/datum/core_hooks/ps13/free_view_tiles_icon()
	return 'core/core/icons/free_view_tiles.dmi'

/datum/core_hooks/ps13/free_view_walls_icon()
	return 'dwarfs/icons/effects/tilt_walls.dmi'

/datum/core_hooks/ps13/free_view_clients()
	return GLOB.clients

/datum/core_hooks/ps13/free_view_game_plane()
	return GAME_PLANE

/datum/core_hooks/ps13/free_view_hud_plane()
	return HUD_PLANE

/datum/core_hooks/ps13/free_view_tilt_plane()
	return FREE_VIEW_TILT_PLANE

/datum/core_hooks/ps13/free_view_chat_plane()
	return null

// Nothing on that plane shows by itself: it says what glows, and what stands before a glow. Nearly every thing carries such a black copy of itself.
/datum/core_hooks/ps13/free_view_piece_unseen(mutable_appearance/P)
	return P.plane == EMISSIVE_PLANE

/datum/core_hooks/ps13/free_view_new_view(client/C)
	return new /datum/free_view/ps13(C)

/datum/core_hooks/ps13/map_turn_on_zoom_released(client/C)
	if(C?.view_size)
		C.view_size.safeApplyFormat()

/datum/core_hooks/ps13/limb_active_quarters()
	var/mask = 0
	for(var/client/C as anything in GLOB.clients)
		if(C.free_view && !C.free_view.fv_flat() && (C.free_view.person_bearing() % 90))
			continue // shown from between two quarters
		mask |= C.free_view ? map_turn_angle2dir(C.free_view.quarter) : C.dir
	if(ps13_discord_limbs_watched())
		mask |= NORTH // the browser page follows the first rig
	return mask || (length(GLOB.clients) ? LIMB_QUARTERS_NONE : NORTH)

// A person's own picture is named for what blocks the glow behind them (EMISSIVE_BLOCK_UNIQUE). A turned view takes
// them over all the same: the core knows any picture with a name for one that something else draws already.
/datum/core_hooks/ps13/creature_depth_fits(mob/M)
	if(QDELETED(M) || M.creature_depth_hidden || M.render_target != ref(M))
		return ..()
	if(!isturf(M.loc) || M.plane != GAME_PLANE || !M.icon)
		return FALSE
	return abs(M.layer - creature_depth_band(M.layer)) <= CREATURE_DEPTH_BAND

/datum/core_hooks/ps13/creature_depth_on_hid(mob/M, is_hidden)
	if(!is_hidden && M.em_block)
		M.render_target = ref(M)
	M.limbs_to_picture()

/datum/core_hooks/ps13/creature_depth_turned(client/C)
	return C && (C.dir != NORTH || C.free_view_turned())

/datum/core_hooks/ps13/creature_depth_top(client/C)
	return C ? (C.free_view ? map_turn_angle2dir(C.free_view.quarter) : C.dir) : NORTH

/datum/core_hooks/ps13/creature_depth_source(mob/M, d = NORTH)
	if(!M)
		return null
	if(M.limb_rig)
		var/obj/effect/limb_rig/V = M.limb_rig.seen_from(map_turn_dir2angle(d))
		if(V?.render_target)
			return V.render_target
	return M.render_target

/datum/core_hooks/ps13/creature_depth_blanked(client/C)
	var/datum/storey_view/SV = C ? SSstorey_views.views[C] : null
	return SV?.blanks

/datum/core_hooks/ps13/creature_depth_resolve_mob(client/C, mob/M, d, list/blanked)
	if(blanked && blanked[M] && !C.free_view?.creature_leaves(M))
		return null
	if(C.free_view)
		return C.free_view.creature_picture(M)
	return M.creature_depth_image(d)

/datum/core_hooks/ps13/creature_depth_on_retarget(client/C, mob/M, image/I)
	if(C.free_view && C.free_view.creatures[M] == I)
		C.free_view.aim_person(M, I)
		return TRUE
	return FALSE

/datum/core_hooks/ps13/creature_depth_on_refresh_done(client/C, list/want)
	var/datum/free_view/ps13/V = C?.free_view
	if(istype(V))
		V.prune_creatures(want)

// ---- TG rendering-plate map turner ----

/datum/map_turn/free_view/ps13

/datum/map_turn/free_view/ps13/map_control_id()
	return "mapwindow.map"

/datum/map_turn/free_view/ps13/turned_planes()
	. = list(RENDER_PLANE_GAME, RENDER_PLANE_ABOVE_GAME)
	if(!owner || owner.view_squash != 1)
		. += FREE_VIEW_TILT_PLANE

/datum/map_turn/free_view/ps13/existing_plane_master(mob/M, plane_num)
	return M?.hud_used?.plane_masters["[plane_num]"]

/datum/map_turn/free_view/ps13/skip_plane_master(atom/movable/P)
	return FALSE

/datum/map_turn/free_view/ps13/shown_view_string()
	if(!owner)
		return null
	if(owner.view_shown)
		return owner.view_shown
	return owner.view_size ? owner.view_size.getView() : owner.view

/datum/map_turn/free_view/ps13/apply_view_string(view_str, is_grown = FALSE)
	if(!owner)
		return
	if(is_grown)
		owner.view = view_str
		owner.apply_clickcatcher()
		owner.mob?.reload_fullscreen()
		return
	if(owner.view_size)
		owner.view_size.apply()
	else
		owner.change_view(view_str, forced = TRUE)

// ---- PS13 2.5D view adapter ----

/datum/free_view/ps13

/datum/free_view/ps13/fv_make_turner()
	if(!turner && owner)
		turner = new /datum/map_turn/free_view/ps13(owner)
	if(owner && turner)
		owner.map_turn = turner
	return turner

/datum/free_view/ps13/fv_on_cross(next)
	if(owner)
		var/d = map_turn_angle2dir(next)
		if(owner.dir != d)
			owner.dir = d

/datum/free_view/ps13/fv_on_leg_drawn()
	if(owner)
		var/d = map_turn_angle2dir(quarter)
		if(owner.dir != d)
			owner.dir = d

/datum/free_view/ps13/fv_on_destroy(client/C)
	if(C && C.dir != NORTH)
		C.dir = NORTH

/// Prunes mobs no longer in creature_depth's want map without aliasing creatures to creature_depth_shown.
/datum/free_view/ps13/proc/prune_creatures(list/want)
	if(!creatures)
		return
	for(var/mob/M in creatures)
		if(!want || !want[M])
			creatures -= M

/datum/free_view/ps13/fv_is_inside_area(area/A)
	return istype(A) && !istype(A, /area/surface) && !istype(A, /area/fortress/surface)

/datum/free_view/ps13/fv_is_wall_turf(turf/T)
	return istype(T, /turf/closed)

/datum/free_view/ps13/fv_is_floor_turf(turf/T)
	return istype(T, /turf/open) && !isopenspace(T)

/// TRUE where the picture of T shows which way it lies, so that it is turned with the map: walls, planks, tiles and furrows, and
/// grass and water at their edges. Open grass, water, earth and sand look the same from every side.
/datum/free_view/ps13/fv_turf_shows(turf/T)
	if(istype(T, /turf/closed) || istype(T, /turf/open/floor/wooden) || istype(T, /turf/open/floor/tiles) || istype(T, /turf/open/floor/bigtiles) || istype(T, /turf/open/floor/tilled))
		return TRUE
	return istype(T, /turf/open) && !isopenspace(T) && !isnull(T.smoothing_junction) && T.smoothing_junction != 255

/datum/free_view/ps13/fv_is_opening(atom/A)
	return istype(A, /obj/structure/mineral_door) && A.density

/datum/free_view/ps13/fv_is_door_atom(atom/A)
	return istype(A, /obj/structure/mineral_door)

/datum/free_view/ps13/fv_door_closed_state(atom/A)
	return initial(A.icon_state)

/datum/free_view/ps13/fv_is_item(atom/A)
	return isitem(A)

/datum/free_view/ps13/fv_atom_stands(atom/A)
	if(ismob(A))
		return TRUE
	if(!isobj(A))
		return FALSE
	// Items stand as in Civ13: a thing that lies in the ground's picture is lifted onto no table and no upper floor.
	if(istype(A, /obj/effect/decal) || istype(A, /obj/structure/storey))
		return FALSE
	var/atom/movable/AM = A
	if(AM.layer <= LOW_OBJ_LAYER || AM.bound_width > 32 || AM.bound_height > 32)
		return FALSE
	return TRUE

/datum/free_view/ps13/fv_wall_beside(turf/T, s)
	if(!T)
		return null
	var/datum/storey_view/SV = under_ground()
	if(SV)
		s += SV.base
	for(var/way in free_view_cardinals())
		var/turf/N = get_step(T, way)
		if(!N)
			continue
		if(!s)
			if(istype(N, /turf/closed))
				return N
			continue
		var/obj/structure/storey/wall/W = storey_wall_at(N, s)
		if(W)
			return W
		if(SV && !storey_dug(N, s))
			return storey_rock_wall()
	return null

/datum/free_view/ps13/fv_tile_parts(turf/T)
	var/datum/storey_view/SV = T && under_ground()
	if(SV)
		return under_parts(T, SV) // storey_tilt.dm
	if(GLOB.storey_lazy_pending && T)
		storey_lazy_ensure_sky(T)
	var/list/walls = list()
	var/list/openings = list()
	var/list/floors = list()
	var/top = 0
	var/atom/ground = T
	if(istype(T, /turf/closed))
		walls["0"] = T
	if(T.storey_pieces)
		for(var/key in T.storey_pieces)
			var/s = text2num(key)
			if(s > top)
				top = s
			for(var/obj/structure/storey/P as anything in T.storey_pieces[key])
				if(QDELETED(P))
					continue
				if(istype(P, /obj/structure/storey/wall))
					walls[key] = P
				else if(P.floor && (istype(P, /obj/structure/storey/floor) || istype(P, /obj/structure/storey/dug)))
					floors[key] = P
	for(var/obj/structure/mineral_door/D in T) // any storey
		if(D.loc != T || !D.density)
			continue
		var/s = storey_of(D)
		if(s > top)
			top = s
		openings["[s]"] = D
	for(var/s in openings)
		if(!walls[s])
			walls[s] = fv_wall_beside(T, text2num(s))
	return list(walls, openings, floors, top, null, ground)

/// The light of the hour (daylight.dm). When it changes, everything in view is lit again.
/datum/free_view/ps13/fv_light_sky_key()
	return GLOB.outdoors.light_key

/datum/free_view/ps13/fv_tile_light(turf/T)
	if(!T)
		return "#ffffff"
	var/datum/storey_view/SV = under_ground()
	return SV ? under_light(T, SV) : surface_light(T)

/// The light on T at the surface, as a colour: the hour's and that of the lamps.
/datum/free_view/ps13/proc/surface_light(turf/T)
	var/area/our_area = T.loc
	if(!T.lighting_object)
		if(our_area?.static_lighting && our_area.base_lighting_alpha < 255)
			return BlendRGB("#000000", our_area.base_lighting_color || "#ffffff", our_area.base_lighting_alpha / 255)
		return "#ffffff"
	var/r = 0
	var/g = 0
	var/b = 0
	var/datum/lighting_corner/L = T.lighting_corner_NE
	if(L)
		r += L.lum_r
		g += L.lum_g
		b += L.lum_b
	L = T.lighting_corner_SE
	if(L)
		r += L.lum_r
		g += L.lum_g
		b += L.lum_b
	L = T.lighting_corner_SW
	if(L)
		r += L.lum_r
		g += L.lum_g
		b += L.lum_b
	L = T.lighting_corner_NW
	if(L)
		r += L.lum_r
		g += L.lum_g
		b += L.lum_b
	var/dyn = T.dynamic_lumcount
	// Lamps shine on top of the daylight.
	var/day = our_area?.base_lighting_alpha / 255
	var/list/sky = rgb2num(day && our_area.base_lighting_color || "#ffffff")
	r = clamp(r * 0.25 + dyn + day * sky[1] / 255, 0, 1)
	g = clamp(g * 0.25 + dyn + day * sky[2] / 255, 0, 1)
	b = clamp(b * 0.25 + dyn + day * sky[3] / 255, 0, 1)
	return rgb(round(r * 255), round(g * 255), round(b * 255))

/datum/free_view/ps13/fv_tile_has_lighting(turf/T)
	if(!T)
		return FALSE
	if(T.lighting_object || under_ground())
		return TRUE
	var/area/our_area = T.loc
	return !!(our_area?.static_lighting && our_area.base_lighting_alpha < 255)

/datum/free_view/ps13/fv_solid_shape(atom/A)
	if(istype(A, /obj/structure/table))
		return TILT_SHAPE_TABLE
	if(istype(A, /obj/structure/chair/log))
		return 0 // a log on its side, which has no seat and back
	if(istype(A, /obj/structure/chair))
		return TILT_SHAPE_CHAIR
	if(istype(A, /obj/structure/bed))
		return istype(A, /obj/structure/bed/bedding) ? 0 : TILT_SHAPE_BED
	if(istype(A, /obj/structure/closet))
		return TILT_SHAPE_BOX
	if(istype(A, /obj/structure/mineral_door))
		return TILT_SHAPE_DOOR
	if(istype(A, /obj/structure/stairs) || istype(A, /obj/structure/ladder) || istype(A, /obj/structure/storey/stairs) || istype(A, /obj/structure/storey/ladder))
		return TILT_SHAPE_CLIMB
	if(istype(A, /obj/structure/drawbridge))
		var/obj/structure/drawbridge/bridge = A
		return bridge.density || !isnull(bridge.swing_angle) ? TILT_SHAPE_BRIDGE : 0 // lying, it is part of the ground
	if(istype(A, /obj/structure/fence) || istype(A, /obj/structure/gate))
		return TILT_SHAPE_FENCE
	return 0

/datum/free_view/ps13/fv_solid_extra_key(atom/A, shape)
	if(shape == TILT_SHAPE_CLIMB && leads_down(A))
		return shaft_key(A.loc) // storey_ways_down.dm
	if(shape == TILT_SHAPE_FENCE)
		var/obj/structure/fence/fence = A
		return istype(fence) && (fence.smoothing_junction & (NORTH|SOUTH)) ? ",[fence.fence_beyond(NORTH)][fence.fence_beyond(SOUTH)]" : ""
	if(shape != TILT_SHAPE_BRIDGE)
		return ..()
	var/obj/structure/drawbridge/bridge = A
	return ",[bridge.swing_angle],[!!bridge.beside(turn(bridge.dir, 90))],[!!bridge.beside(turn(bridge.dir, -90))]"

/datum/free_view/ps13/fv_solid_extra_pieces(atom/A, shape, seen, lift, storey)
	if(shape == TILT_SHAPE_BRIDGE)
		return bridge_pieces(A, seen, lift, storey) // drawbridge.dm
	if(shape == TILT_SHAPE_FENCE)
		return istype(A, /obj/structure/gate) ? gate_pieces(A, seen, lift, storey) : fence_pieces(A, seen, lift, storey) // fences.dm
	return shape == TILT_SHAPE_BED ? bed_pieces(A, seen, lift, storey) : ..() // beds_tables.dm

/datum/free_view/ps13/fv_solid_is_table(atom/A)
	return istype(A, /obj/structure/table)

/datum/free_view/ps13/fv_tilt_climb(atom/A)
	if(istype(A, /obj/structure/stairs) || istype(A, /obj/structure/storey/stairs))
		return tilt_flight(A, CLIMB_STEPS)
	if(istype(A, /obj/structure/ladder) || istype(A, /obj/structure/storey/ladder))
		return list(CLIMB_LADDER, 0, TILT_STOREY, tilt_way(A.dir), TRUE)
	return null

/datum/free_view/ps13/fv_climb_leads_up(atom/A, turf/beyond)
	if(istype(A, /obj/structure/storey/stairs))
		return TRUE
	if(beyond && isopenspace(beyond))
		return TRUE
	return FALSE

// ---- Subsystem, cleanup, and player verbs ----

/// Advances active 2.5D straight-plane views and per-screen creature depth ordering.
SUBSYSTEM_DEF(free_view)
	name = "Free View"
	wait = 1
	flags = SS_NO_INIT | SS_TICKER
	priority = FIRE_PRIORITY_VIS
	runlevels = RUNLEVEL_LOBBY | RUNLEVEL_SETUP | RUNLEVEL_GAME | RUNLEVEL_POSTGAME

/datum/controller/subsystem/free_view/fire(resumed)
	if(free_view_straights)
		for(var/datum/free_view/ps13/V in free_view_straights.Copy())
			V.storey_look()
		free_view_straight_tick()
	creature_depth_update()

/// Releases any active free_view, film camera, map turner, and creature depth images on client teardown.
/client/proc/free_view_cleanup()
	QDEL_NULL(film_camera)
	QDEL_NULL(free_view)
	QDEL_NULL(map_turn_made)
	creature_depth_clear()

/// Takes down what draws a turned view and the storeys, before this client's screen and images are emptied for another
/// body. Returns how the view was turned, for free_view_take_up(), or null for a plain one.
/client/proc/free_view_put_down()
	if(free_view)
		. = list(view_squash != 1, free_view.goal)
	free_view_cleanup()
	view_squash = 1
	var/datum/storey_view/SV = SSstorey_views.views[src]
	if(SV)
		SSstorey_views.views -= src
		qdel(SV)

/// Turns the view in the new body the way it was in the last one, and draws the storey it is on.
/client/proc/free_view_take_up(list/turned)
	storey_view_update(src)
	if(!turned)
		return
	if(turned[1])
		free_view_tilt(TRUE)
	var/datum/free_view/V = turned[2] ? free_view_get() : null
	V?.turn_to(turned[2])

/// Returns the world movement direction for BYOND-quarter-rotated direct on a view at bearing with quarter client.dir.
/proc/free_view_move_dir_for(direct, bearing, quarter)
	if(!direct)
		return direct
	var/off = round(map_turn_fold(bearing - quarter), 45)
	return off ? angle2dir(map_turn_angle_norm(dir2angle(direct) + off)) : direct

/// Remaps movement direction direct for this client's turned view between quarters.
/client/proc/free_view_move_dir(direct)
	if(!free_view || !direct)
		return direct
	return free_view_move_dir_for(direct, free_view.bearing_now(), free_view.quarter)

/client/verb/toggle_tilted_view()
	set name = "Toggle 2.5D Tilted View"
	set category = "View"
	free_view_tilt(view_squash == 1)

/client/verb/turn_view_left()
	set name = "Turn View Left"
	set category = "View"
	var/datum/free_view/V = free_view_get()
	if(V)
		V.turn_by(-45)

/client/verb/turn_view_right()
	set name = "Turn View Right"
	set category = "View"
	var/datum/free_view/V = free_view_get()
	if(V)
		V.turn_by(45)

/client/verb/square_view()
	set name = "Reset View North"
	set category = "View"
	free_view_square()

#undef TILT_SHAPE_BRIDGE
#undef TILT_SHAPE_BED
#undef TILT_SHAPE_FENCE

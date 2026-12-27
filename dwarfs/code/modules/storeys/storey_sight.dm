/*
 * Storey sight: who sees what on a storey map.
 *
 * Every storey shares the surface tile, so BYOND alone would show a miner the grass and the
 * people over their head, light the surface with their torch, and hide their tunnel behind
 * the mountain's opaque turfs. Instead:
 *
 * - Things off the surface carry STOREY_INVISIBILITY. People on the surface (SEE_INVISIBLE_LIVING)
 *   never see them; anyone off the surface sees at least that level.
 * - Lights off the surface leave the surface lighting alone (lighting_source.dm) and are kept
 *   in GLOB.storey_lights instead. Carried lights (torches, lanterns) are in GLOB.carried_lights.
 * - Each client off the surface gets a /datum/storey_view: per tile, an override image with
 *   the storey's own ground (dug floor, rock face, wall, stairs) in place of the surface turf,
 *   blank override images on things of other storeys, and a darkness image whose alpha comes
 *   from the storey's own lights. Sight runs through the storey (dug rock, no walls), not
 *   through the surface turfs, which a viewer off the surface sees past (SEE_TURFS etc.).
 *
 * Storeys are meant to look as z-levels did:
 * - Which tiles are in sight follows BYOND's own rule (storey_view_rule.dm), on the storey's rock and walls.
 * - Where the viewer's storey has nothing on a tile (open air beside a hilltop, a shaft in the
 *   rock), the first storey under it with ground shows through, dimmed, with what stands on
 *   it; over the bare surface the surface itself shows, as the level below did through open space.
 * - A lowered drawbridge is ground of its storey: whoever stands on it shows as on a floor, and
 *   what is under it does not show on top of it.
 * - What blocked sight on a z-level blocks it on its own storey and on no other: a closed door
 *   or a raised drawbridge off the surface keeps that in storey_opaque, because BYOND's opacity
 *   is the whole tile's and would block sight and light on the surface over it as well.
 * - What stands on a tile out of sight is not drawn at all.
 */

/// Darkness of a storey tile with no light at all.
#define STOREY_DARK_ALPHA 255
/// Darkness cap on the viewer's own tile and the tiles beside it, so they can find their feet.
#define STOREY_NEAR_ALPHA 215
/// Darkness laid over open air on a storey over the surface (the surface below shows through).
#define STOREY_OPEN_ALPHA 110
/// Layer of the darkness images on ABOVE_GAME_PLANE.
#define STOREY_DARK_LAYER 100
/// Sight flags of a mob off the surface: past the surface turfs it stands in, and always itself.
#define STOREY_SIGHT_FLAGS (SEE_TURFS|SEE_MOBS|SEE_OBJS|SEE_SELF)

/// Light sources off the surface (/datum/light_source); they light their storey only.
GLOBAL_LIST_EMPTY(storey_lights)
/// Every lit torch, lantern, candle and the like (/datum/component/overlay_lighting), on any storey.
GLOBAL_LIST_EMPTY(carried_lights)

/// Invisibility this thing had before it left the surface; null while it is on the surface.
/// /atom/movable/var/tmp/storey_opaque is declared in core/core/modules/storeys/storey_index.dm.
/atom/movable/var/tmp/storey_base_invisibility

/// Hides this thing from the surface while it is off it, and shows it again when it is back.
/// What it blocks of the sight goes with it: its storey's while off the surface, the tile's on it.
/atom/movable/proc/storey_visibility_update()
	if(storey)
		if(isnull(storey_base_invisibility) && invisibility < STOREY_INVISIBILITY)
			storey_base_invisibility = invisibility
			invisibility = STOREY_INVISIBILITY
		if(opacity)
			set_opacity(TRUE) // off the surface this lands in storey_opaque
		storey_opaque_sync()
		return
	if(storey_opaque)
		storey_opaque = FALSE
		storey_opaque_sync()
		set_opacity(TRUE)
	if(isnull(storey_base_invisibility))
		return
	if(invisibility == STOREY_INVISIBILITY)
		invisibility = storey_base_invisibility
	storey_base_invisibility = null

/mob/storey_visibility_update()
	. = ..()
	if(client)
		update_sight()
		storey_view_update(client)
		return
	// No client to run update_sight: keep what the mob can see (and target) on its storey,
	// past the surface turfs over it.
	if(storey_of(src))
		see_invisible = max(see_invisible, STOREY_INVISIBILITY)
		sight |= STOREY_SIGHT_FLAGS
	else
		if(see_invisible == STOREY_INVISIBILITY)
			see_invisible = initial(see_invisible)
		sight = initial(sight)

/// Called from Moved: a thing put in a holder leaves its storey; a thing taken out onto a turf joins the holder's.
/atom/movable/proc/storey_after_move(atom/old_loc)
	if(!isturf(loc))
		if(storey && ismovable(loc))
			set_storey(0)
		return
	if(ismovable(old_loc))
		set_storey(storey_of(old_loc))
	if(storey)
		storey_fall_check(src)

/mob/storey_after_move(atom/old_loc)
	. = ..()
	if(client)
		storey_view_update(client)

/// Sight of a mob off the surface: sees its storey's things and past the surface turfs. Called from update_sight.
/mob/proc/storey_sight_apply()
	if(!GLOB.storey_pieces_count)
		return
	var/s = storey_of(src)
	if(!s)
		return
	see_invisible = max(see_invisible, STOREY_INVISIBILITY)
	// The surface turfs' opacity is not this storey's; the storey view draws what is really there.
	sight |= STOREY_SIGHT_FLAGS
	// A rock storey takes no light from the surface; its darkness comes from the storey view.
	if(STOREY_IS_ROCK(s))
		lighting_alpha = LIGHTING_PLANE_ALPHA_INVISIBLE

/// TRUE when sight passes through T on storey s: dug rock under the surface, anything but a wall
/// over it, and nothing on that storey that blocks sight (a closed door, a raised drawbridge).
/proc/storey_see_through(turf/T, s)
	if(!T)
		return FALSE
	if(!s)
		return !T.opacity
	STOREY_ENSURE(T, s)
	var/rock = STOREY_IS_ROCK(s)
	var/is_dug = !rock
	for(var/obj/structure/storey/P as anything in storey_pieces_on(T, s))
		if(QDELETED(P))
			continue
		if(istype(P, /obj/structure/storey/wall))
			return FALSE
		if(rock && istype(P, /obj/structure/storey/dug))
			is_dug = TRUE
	if(!is_dug)
		return FALSE
	if(!GLOB.storey_opaque_turfs[T])
		return TRUE
	for(var/atom/movable/AM as anything in T)
		if(AM.storey_opaque && AM.storey == s)
			return FALSE
	return TRUE

/// TRUE when thing is hidden from a viewer on storey s: it is on another storey and no way spans s.
/// shown is the storey that shows through on thing's tile (the viewer's own, or the one under
/// open air there, whose things show too); in_sight is FALSE for a tile the viewer cannot see,
/// where nothing is drawn.
/proc/storey_hidden_from(atom/movable/thing, s, shown = s, in_sight = TRUE)
	if(thing.invisibility > STOREY_INVISIBILITY || thing.plane == LIGHTING_PLANE)
		return FALSE
	if(!in_sight)
		return TRUE
	if(storey_shares(thing, s))
		return FALSE
	return shown == s || !storey_shares(thing, shown)

/// The storey that shows on T to someone on storey s when s has nothing there: the first one
/// under s with a floor, a wall, undug rock or a thing walked on as a floor (a lowered
/// drawbridge); 0 for the surface. Null when there is none.
/// With ground_only, things walked on as a floor are looked past: the storey whose ground is
/// drawn under them.
/proc/storey_look_down(turf/T, s, ground_only = FALSE)
	for(var/t = s - 1, t >= STOREY_BOTTOM, t--)
		if(!ground_only && storey_floor_thing(T, t))
			return t
		if(!t)
			return 0
		if(STOREY_IS_ROCK(t) && !storey_dug(T, t))
			return t
		if(length(storey_drawn_pieces(T, t)))
			return t
	return null

/// The pieces of T on storey that a storey view draws: all of them but open cells in the rock.
/proc/storey_drawn_pieces(turf/T, storey)
	STOREY_ENSURE(T, storey)
	. = list()
	for(var/obj/structure/storey/P as anything in storey_pieces_on(T, storey))
		if(QDELETED(P))
			continue
		var/obj/structure/storey/dug/D = P
		if(istype(D) && D.open)
			continue
		. += P

/// Puts or refreshes the storey view of client C, or drops it when C's eye is on the surface.
/proc/storey_view_update(client/C)
	if(!C)
		return
	var/datum/storey_view/V = SSstorey_views.views[C]
	var/atom/eye = C.eye || C.mob
	var/s = GLOB.storey_pieces_count && !isobserver(C.mob) ? storey_of(eye) : 0
	if(!s)
		if(V)
			SSstorey_views.views -= C
			qdel(V)
		return
	if(!V)
		V = new /datum/storey_view(C)
		SSstorey_views.views[C] = V
	V.refresh()

/// What one client off the surface sees on its storey.
/datum/storey_view
	var/client/owner
	/// Ground override images: turf -> image.
	var/list/ground = alist()
	/// What each ground image shows now: turf -> key.
	var/list/ground_keys = alist()
	/// Darkness images: turf -> image.
	var/list/dark = alist()
	/// Blank override images on things of other storeys: movable -> image.
	var/list/blanks = alist()

/datum/storey_view/New(client/C)
	owner = C

/datum/storey_view/Destroy()
	if(owner)
		for(var/turf/T as anything in ground)
			owner.images -= ground[T]
		for(var/turf/T as anything in dark)
			owner.images -= dark[T]
		for(var/atom/movable/AM as anything in blanks)
			owner.images -= blanks[AM]
	ground = null
	ground_keys = null
	dark = null
	blanks = null
	owner = null
	return ..()

/// Lights of storey s near center within reach tiles: list of list(turf, range, power).
/proc/storey_lights_near(turf/center, s, reach)
	. = list()
	for(var/datum/light_source/L as anything in GLOB.storey_lights)
		if(QDELETED(L) || !L.top_atom || !L.light_range || L.light_power <= 0)
			continue
		var/turf/T = get_turf(L.top_atom)
		if(!T || T.z != center.z || get_dist(T, center) > reach + L.light_range)
			continue
		if(storey_of(L.top_atom) != s)
			continue
		. += list(list(T, L.light_range, L.light_power))
	for(var/datum/component/overlay_lighting/L as anything in GLOB.carried_lights)
		if(QDELETED(L) || !L.current_holder)
			continue
		var/turf/T = get_turf(L.current_holder)
		if(!T || T.z != center.z || get_dist(T, center) > reach + L.range || storey_of(L.current_holder) != s)
			continue
		var/atom/lamp = L.parent
		if(lamp.light_power > 0)
			. += list(list(T, L.range, lamp.light_power))

/// The tiles within rx, ry of center that someone on storey s standing there sees, by BYOND's own
/// rule on the storey's rock and walls: turf -> TRUE. clear, when given, is filled with
/// turf -> storey_see_through for every tile looked at.
/proc/storey_seen_turfs(turf/center, s, rx, ry, list/clear)
	. = alist()
	var/x0 = max(1, center.x - rx)
	var/y0 = max(1, center.y - ry)
	var/x1 = min(world.maxx, center.x + rx)
	var/y1 = min(world.maxy, center.y + ry)
	var/w = x1 - x0 + 1
	var/h = y1 - y0 + 1
	if(GLOB.storey_lazy_pending && s)
		storey_lazy_ensure_rect(x0, y0, x1, y1, center.z, s)
	var/list/turfs = new /list(w * h)
	var/list/opaque = new /list(w * h)
	for(var/x in 1 to w)
		var/tx = x0 + x - 1
		var/col = (x - 1) * h
		for(var/y in 1 to h)
			var/turf/T = locate(tx, y0 + y - 1, center.z)
			var/ok = storey_see_through(T, s)
			if(clear)
				clear[T] = ok
			var/i = col + y
			turfs[i] = T
			opaque[i] = !ok
	var/list/seen = storey_view_rule(opaque, w, h, center.x - x0 + 1, center.y - y0 + 1)
	for(var/i in 1 to w * h)
		if(seen[i])
			.[turfs[i]] = TRUE

/// How the tiles around center look from storey s: turf -> list(key, darkness alpha, ground pieces, shown storey).
/// key is "h" for a tile out of sight, "r" for undug rock in sight, "o" where the surface itself
/// shows (open air with no storey under it), "v" for a void with nothing under it at all, and
/// otherwise names the storey and the pieces drawn there.
/// shown storey is the storey whose things show on the tile: s itself, the storey under open air
/// at s, or null for a tile out of sight. Its ground is drawn there too, except under a lowered
/// drawbridge, which has none of its own: there the ground under the bridge is drawn.
/proc/storey_view_tiles(turf/center, s, rx, ry, list/lights)
	. = alist()
	var/x0 = max(1, center.x - rx)
	var/y0 = max(1, center.y - ry)
	var/x1 = min(world.maxx, center.x + rx)
	var/y1 = min(world.maxy, center.y + ry)
	var/turf/low = locate(x0, y0, center.z)
	var/turf/high = locate(x1, y1, center.z)
	var/list/clear = alist() // turf -> TRUE/FALSE, storey_see_through cached
	var/list/seen = storey_seen_turfs(center, s, rx, ry, clear)
	var/rock = STOREY_IS_ROCK(s)
	var/has_lights = rock && length(lights)
	for(var/turf/T as anything in block(low, high))
		if(!seen[T])
			.[T] = list("h", STOREY_DARK_ALPHA, null, null)
			continue
		var/list/pieces
		var/key
		var/shown = s
		if(!storey_dug(T, s))
			key = "r"
		else
			pieces = storey_drawn_pieces(T, s)
			var/drawn = s
			if(!length(pieces))
				// Nothing of this storey here: what is under it shows through, down to the first
				// floor, which may be a lowered drawbridge (here, or on a storey under this one).
				if(!storey_floor_thing(T, s))
					shown = storey_look_down(T, s)
				drawn = storey_look_down(T, s, TRUE)
				if(isnull(drawn))
					key = "v"
				else if(!drawn)
					key = "o"
				else if(!storey_dug(T, drawn))
					key = "r"
				else
					pieces = storey_drawn_pieces(T, drawn)
			if(!key)
				key = "[drawn]:"
				for(var/obj/structure/storey/P as anything in pieces)
					key += "[REF(P)][storey_joined_state(P)][P.name][P.engraved][islist(P.materials) ? REF(P.materials) : P.materials];" // a floor laid on it is the same piece with a new look
		var/alpha = 0
		if(rock)
			var/lum = 0
			if(has_lights)
				for(var/list/light as anything in lights)
					var/turf/LT = light[1]
					var/range = light[2]
					var/dx = LT.x - T.x
					var/dy = LT.y - T.y
					var/d2 = dx * dx + dy * dy
					if(d2 > range * range)
						continue
					if(d2 && !storey_line_clear(LT, T, s, clear))
						continue
					var/d = d2 ? sqrt(d2) : 0
					lum = max(lum, light[3] * (1 - d / (range + 1)))
			alpha = round(STOREY_DARK_ALPHA * (1 - clamp(lum, 0, 1)))
			if(get_dist(center, T) <= 1)
				alpha = min(alpha, STOREY_NEAR_ALPHA)
		if(shown != s)
			alpha = max(alpha, STOREY_OPEN_ALPHA)
		.[T] = list(key, alpha, pieces, shown)

/// TRUE when nothing on storey s blocks the line from A to B (the ends themselves may be solid).
/proc/storey_line_clear(turf/A, turf/B, s, list/clear)
	for(var/turf/T as anything in get_line(A, B))
		if(T == A || T == B)
			continue
		var/ok = clear[T]
		if(isnull(ok))
			ok = storey_see_through(T, s)
			clear[T] = ok
		if(!ok)
			return FALSE
	return TRUE

/// Redraws this view around its client's eye.
/datum/storey_view/proc/refresh()
	var/atom/eye = owner.eye || owner.mob
	var/turf/center = get_turf(eye)
	if(!center)
		return
	var/s = storey_of(eye)
	// Whatever else set the viewer's sight since (a new body, a remote view) left out the storey.
	var/mob/viewer = owner.mob
	if(viewer && viewer == eye && (viewer.see_invisible < STOREY_INVISIBILITY || (viewer.sight & STOREY_SIGHT_FLAGS) != STOREY_SIGHT_FLAGS))
		viewer.storey_sight_apply()
		viewer.sync_lighting_plane_alpha()
	var/list/size = getviewsize(owner.view)
	var/rx = round(size[1] / 2) + 1
	var/ry = round(size[2] / 2) + 1
	var/list/tiles = storey_view_tiles(center, s, rx, ry, storey_lights_near(center, s, max(rx, ry)))

	var/list/add = list()
	var/list/remove = list()
	for(var/turf/T as anything in ground)
		if(!tiles[T])
			remove += ground[T]
			remove += dark[T]
			ground -= T
			ground_keys -= T
			dark -= T
	for(var/turf/T as anything in tiles)
		var/list/info = tiles[T]
		var/image/G = ground[T]
		var/image/D = dark[T]
		var/surface = (info[1] == "o")
		if(G && (ground_keys[T] == "o") != surface)
			// The tile changed between showing the surface itself and being drawn over it:
			// a new image, so no client is left with the old kind.
			remove += G
			G = null
			ground_keys -= T
		if(!G)
			G = storey_ground_image(T, surface)
			ground[T] = G
			add += G
		if(!D)
			D = image('icons/effects/alphacolors.dmi', T, "white")
			D.color = "#000000"
			D.plane = ABOVE_GAME_PLANE
			D.layer = STOREY_DARK_LAYER
			D.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
			D.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
			dark[T] = D
			add += D
		if(ground_keys[T] != info[1])
			ground_keys[T] = info[1]
			storey_draw_ground(G, T, info[1], info[3])
		if(D.alpha != info[2])
			D.alpha = info[2]

	// Blank what stands on the tiles in view but belongs to another storey, or is out of sight.
	var/list/hide = alist()
	var/see = owner.mob ? owner.mob.see_invisible : SEE_INVISIBLE_LIVING
	for(var/turf/T as anything in tiles)
		var/list/info = tiles[T]
		var/shown = info[4]
		var/in_sight = !isnull(shown) || info[1] != "h"
		for(var/atom/movable/AM as anything in T)
			if(AM == eye || AM.invisibility > see)
				continue
			if(storey_hidden_from(AM, s, isnull(shown) ? s : shown, in_sight))
				hide[AM] = TRUE
				if(length(AM.vis_contents))
					storey_hide_hung(AM, hide)
	for(var/atom/movable/AM as anything in blanks)
		if(!hide[AM] || QDELETED(AM))
			remove += blanks[AM]
			blanks -= AM
	for(var/atom/movable/AM as anything in hide)
		if(!blanks[AM])
			add += blank(AM)

	if(length(remove))
		owner.images -= remove
	if(length(add))
		owner.images += add

/// Adds to hide what hangs on thing, which a blank image on thing itself leaves showing: the limbs of people who move.
/proc/storey_hide_hung(atom/movable/thing, list/hide)
	for(var/atom/movable/hung in thing.vis_contents)
		if(hide[hung])
			continue
		hide[hung] = TRUE
		if(length(hung.vis_contents))
			storey_hide_hung(hung, hide)

/// Something new hangs on thing: hides it at once from everybody thing is hidden from.
/proc/storey_hung_changed(atom/movable/thing)
	for(var/client/C as anything in SSstorey_views.views)
		var/datum/storey_view/V = SSstorey_views.views[C]
		if(!C || !V.blanks[thing])
			continue
		var/list/hide = list()
		storey_hide_hung(thing, hide)
		for(var/atom/movable/hung as anything in hide)
			if(!V.blanks[hung])
				C.images += V.blank(hung)

/// Makes the image that shows this client nothing in the place of thing.
/datum/storey_view/proc/blank(atom/movable/thing)
	var/image/B = image(null, thing)
	B.override = TRUE
	B.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	blanks[thing] = B
	return B

/// A ground image for tile T. It takes the place of the surface turf, except where surface is
/// TRUE: open air with only the surface under it, where the surface turf itself shows as it is,
/// with everything on it (dimmed by the darkness image).
/proc/storey_ground_image(turf/T, surface)
	var/image/G = image(null, T)
	G.override = !surface
	// Always under what stands on the tile, whatever plane the surface turf is on (the rock
	// of a hill is on the game plane, with the people).
	G.plane = FLOOR_PLANE
	G.layer = TURF_LAYER
	return G

/// The picture of piece P in the colours of its materials, stone when it has none (natural rock).
/// Rock, tiles, planks and walls are drawn as a red template, like the turfs they stand for.
/proc/storey_piece_icon(obj/structure/storey/P, state_override)
	var/static/list/coloured = alist()
	var/file = "[P.icon]"
	var/obj/structure/storey/dug/D = P
	// One made while running (stairs) is coloured already, and water and magma have no material.
	if(!file || (istype(D) && D.fluid) || !length(SSmaterials.materials))
		return P.icon
	var/turf/open/floor/dirt/grass/grass = /turf/open/floor/dirt/grass
	if(P.icon == initial(grass.icon))
		return P.icon // never a template
	var/state = isnull(state_override) ? storey_joined_state(P) : state_override
	var/list/of = P.materials || /datum/material/stone
	var/key = "[file]|[state]|[islist(of) ? list2params(of) : of]"
	if(!coloured[key])
		coloured[key] = apply_palettes(icon(P.icon, state), of)
	return coloured[key]

/// The state of storey_piece_icon(P): it holds the one state only, without a name.
/proc/storey_piece_state(obj/structure/storey/P, picture, state_override)
	if(picture != P.icon)
		return ""
	return isnull(state_override) ? storey_joined_state(P) : state_override

/// The state of piece P, joined to what is beside it on its storey as a turf's is: grass to
/// grass and walls to walls. Any other piece keeps its own.
/proc/storey_joined_state(obj/structure/storey/P)
	if(P.joined_state_base == P.icon_state && !isnull(P.joined_state_cache))
		return P.joined_state_cache
	var/length = length(P.icon_state)
	if(length < 3 || copytext(P.icon_state, length - 1) != "-0")
		P.joined_state_base = P.icon_state
		P.joined_state_cache = P.icon_state
		return P.icon_state
	// As in icon_smoothing.dm: the sides are their own directions, then the corners.
	var/static/list/corners = alist(NORTHEAST = (1<<4), SOUTHEAST = (1<<5), SOUTHWEST = (1<<6), NORTHWEST = (1<<7))
	var/wall = istype(P, /obj/structure/storey/wall)
	var/joined = NONE
	for(var/dir in GLOB.alldirs)
		// A corner joins only between two joined sides; GLOB.alldirs has the sides first.
		var/bit = corners[dir] || dir
		if(bit != dir && (joined & dir) != dir)
			continue
		var/turf/beside = get_step(P, dir)
		if(!beside)
			joined |= bit
			continue
		var/obj/structure/storey/other = storey_piece_at(beside, P.storey, wall ? /obj/structure/storey/wall : /obj/structure/storey/floor)
		if(other && (wall || other.icon_state == P.icon_state))
			joined |= bit
	var/result = "[copytext(P.icon_state, 1, length)][joined]"
	if(wall)
		P.joined_state_base = P.icon_state
		P.joined_state_cache = result
	return result

/// Sets ground image G to what tile T shows: key from storey_view_tiles, pieces drawn bottom up.
/proc/storey_draw_ground(image/G, turf/T, key, list/pieces)
	G.overlays.Cut()
	G.icon = null
	G.icon_state = null
	G.dir = SOUTH
	G.color = null
	switch(key)
		if("h", "o", "v")
			return
		if("r")
			var/turf/closed/rock_dormant/R = /turf/closed/rock_dormant
			G.icon = initial(R.icon)
			G.icon_state = initial(R.icon_state)
			return
	var/base_done = FALSE
	for(var/obj/structure/storey/P as anything in pieces)
		if(istype(P, /obj/structure/storey/dug) || istype(P, /obj/structure/storey/floor))
			var/state = storey_joined_state(P)
			G.icon = storey_piece_icon(P, state)
			G.icon_state = storey_piece_state(P, G.icon, state)
			G.dir = P.dir
			G.color = P.color
			base_done = TRUE
			if(P.engraved)
				G.overlays += engraving_mark(P.engraved, P.loc)
	for(var/obj/structure/storey/P as anything in pieces)
		if(istype(P, /obj/structure/storey/dug) || istype(P, /obj/structure/storey/floor))
			continue
		var/state = storey_joined_state(P)
		var/picture = storey_piece_icon(P, state)
		var/image/top = image(picture, null, storey_piece_state(P, picture, state), dir = P.dir)
		top.color = P.color
		top.appearance_flags = RESET_COLOR
		if(!base_done)
			G.icon = top.icon
			G.icon_state = top.icon_state
			G.dir = top.dir
			G.color = top.color
			base_done = TRUE
		else
			G.overlays += top
		if(P.engraved)
			G.overlays += engraving_mark(P.engraved, P.loc)

/// Keeps the storey views of every client off the surface up to date as lights and people move.
SUBSYSTEM_DEF(storey_views)
	name = "Storey views"
	wait = 1 SECONDS
	flags = SS_BACKGROUND | SS_NO_INIT
	priority = FIRE_PRIORITY_IDLE_NPC
	runlevels = RUNLEVEL_LOBBY | RUNLEVEL_SETUP | RUNLEVEL_GAME | RUNLEVEL_POSTGAME

	/// client -> /datum/storey_view
	var/list/views = list()
	var/list/currentrun = list()

/datum/controller/subsystem/storey_views/fire(resumed)
	if(!resumed)
		for(var/client/C as anything in views)
			if(!C)
				var/datum/storey_view/V = views[C]
				views -= C
				qdel(V)
		if(!GLOB.storey_pieces_count)
			return
		currentrun = GLOB.clients.Copy()
	var/list/current = currentrun
	while(length(current))
		var/client/C = current[length(current)]
		current.len--
		if(C)
			storey_view_update(C)
		if(MC_TICK_CHECK)
			return

#undef STOREY_DARK_ALPHA
#undef STOREY_NEAR_ALPHA
#undef STOREY_OPEN_ALPHA
#undef STOREY_DARK_LAYER
#undef STOREY_SIGHT_FLAGS

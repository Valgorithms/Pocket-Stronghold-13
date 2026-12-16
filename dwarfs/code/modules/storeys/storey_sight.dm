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
 *   in GLOB.storey_lights instead.
 * - Each client off the surface gets a /datum/storey_view: per tile, an override image with
 *   the storey's own ground (dug floor, rock face, wall, stairs) in place of the surface turf,
 *   blank override images on things of other storeys, and a darkness image whose alpha comes
 *   from the storey's own lights. Sight runs through the storey (dug rock, no walls), not
 *   through the surface turfs, which a viewer off the surface sees past (SEE_TURFS etc.).
 */

/// Darkness of a storey tile with no light at all.
#define STOREY_DARK_ALPHA 255
/// Darkness cap on the viewer's own tile and the tiles beside it, so they can find their feet.
#define STOREY_NEAR_ALPHA 215
/// Darkness laid over open air on a storey over the surface (the surface below shows through).
#define STOREY_OPEN_ALPHA 110
/// Layer of the darkness images on ABOVE_GAME_PLANE.
#define STOREY_DARK_LAYER 100

/// Light sources off the surface (/datum/light_source); they light their storey only.
GLOBAL_LIST_EMPTY(storey_lights)

/// Invisibility this thing had before it left the surface; null while it is on the surface.
/atom/movable/var/tmp/storey_base_invisibility

/// Hides this thing from the surface while it is off it, and shows it again when it is back.
/atom/movable/proc/storey_visibility_update()
	if(storey)
		if(isnull(storey_base_invisibility) && invisibility < STOREY_INVISIBILITY)
			storey_base_invisibility = invisibility
			invisibility = STOREY_INVISIBILITY
		return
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
		sight |= (SEE_TURFS|SEE_MOBS|SEE_OBJS)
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
	sight |= (SEE_TURFS|SEE_MOBS|SEE_OBJS)
	// A rock storey takes no light from the surface; its darkness comes from the storey view.
	if(STOREY_IS_ROCK(s))
		lighting_alpha = LIGHTING_PLANE_ALPHA_INVISIBLE

/// TRUE when sight passes through T on storey s: dug rock under the surface, anything but a wall over it.
/proc/storey_see_through(turf/T, s)
	if(!T)
		return FALSE
	if(!s)
		return !T.opacity
	if(storey_wall_at(T, s))
		return FALSE
	return storey_dug(T, s)

/// TRUE when thing is hidden from a viewer on storey s (it is on another storey and no way spans s).
/proc/storey_hidden_from(atom/movable/thing, s)
	if(thing.invisibility > STOREY_INVISIBILITY || thing.plane == LIGHTING_PLANE)
		return FALSE
	return !storey_shares(thing, s)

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
	var/list/ground = list()
	/// What each ground image shows now: turf -> key.
	var/list/ground_keys = list()
	/// Darkness images: turf -> image.
	var/list/dark = list()
	/// Blank override images on things of other storeys: movable -> image.
	var/list/blanks = list()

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

/// How the tiles around center look from storey s: turf -> list(key, darkness alpha, ground pieces).
/// key is "h" for a tile out of sight, "r" for undug rock in sight, "o" for open air over the
/// surface (no floor) and otherwise the refs of the pieces drawn there.
/proc/storey_view_tiles(turf/center, s, rx, ry, list/lights)
	. = list()
	var/turf/low = locate(max(1, center.x - rx), max(1, center.y - ry), center.z)
	var/turf/high = locate(min(world.maxx, center.x + rx), min(world.maxy, center.y + ry), center.z)
	var/list/clear = list() // turf -> TRUE/FALSE, storey_see_through cached
	var/rock = STOREY_IS_ROCK(s)
	for(var/turf/T as anything in block(low, high))
		var/seen = (T == center) || storey_line_clear(center, T, s, clear)
		if(!seen)
			.[T] = list("h", STOREY_DARK_ALPHA, null)
			continue
		var/list/pieces = list()
		var/key
		var/dug = storey_dug(T, s)
		if(!dug)
			key = "r"
		else
			for(var/obj/structure/storey/P as anything in storey_pieces_on(T, s))
				if(!QDELETED(P))
					pieces += P
			if(!length(pieces) && !rock)
				key = "o"
			else
				key = ""
				for(var/obj/structure/storey/P as anything in pieces)
					key += "[REF(P)];"
		var/alpha = 0
		if(rock)
			var/lum = 0
			for(var/list/light as anything in lights)
				var/turf/LT = light[1]
				var/range = light[2]
				var/d = sqrt((LT.x - T.x) ** 2 + (LT.y - T.y) ** 2)
				if(d > range)
					continue
				if(LT != T && !storey_line_clear(LT, T, s, clear))
					continue
				lum = max(lum, light[3] * (1 - d / (range + 1)))
			alpha = round(STOREY_DARK_ALPHA * (1 - clamp(lum, 0, 1)))
			if(get_dist(center, T) <= 1)
				alpha = min(alpha, STOREY_NEAR_ALPHA)
		else if(key == "o")
			alpha = STOREY_OPEN_ALPHA
		.[T] = list(key, alpha, pieces)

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
		if(!G)
			G = image(null, T)
			G.override = TRUE
			ground[T] = G
			add += G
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

	// Blank what stands on the tiles in view but belongs to another storey.
	var/list/hide = list()
	var/see = owner.mob ? owner.mob.see_invisible : SEE_INVISIBLE_LIVING
	for(var/turf/T as anything in tiles)
		for(var/atom/movable/AM as anything in T)
			if(AM == eye || AM.invisibility > see)
				continue
			if(storey_hidden_from(AM, s))
				hide[AM] = TRUE
	for(var/atom/movable/AM as anything in blanks)
		if(!hide[AM] || QDELETED(AM))
			remove += blanks[AM]
			blanks -= AM
	for(var/atom/movable/AM as anything in hide)
		if(blanks[AM])
			continue
		var/image/B = image(null, AM)
		B.override = TRUE
		B.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
		blanks[AM] = B
		add += B

	if(length(remove))
		owner.images -= remove
	if(length(add))
		owner.images += add

/// Sets ground image G to what tile T shows: key from storey_view_tiles, pieces drawn bottom up.
/proc/storey_draw_ground(image/G, turf/T, key, list/pieces)
	G.overlays.Cut()
	G.icon = null
	G.icon_state = null
	G.dir = SOUTH
	G.color = null
	switch(key)
		if("h")
			return
		if("r")
			var/turf/closed/rock_dormant/R = /turf/closed/rock_dormant
			G.icon = initial(R.icon)
			G.icon_state = initial(R.icon_state)
			return
		if("o")
			// Open air over the surface: show the surface turf (dimmed by the darkness image).
			G.icon = T.icon
			G.icon_state = T.icon_state
			G.dir = T.dir
			return
	var/base_done = FALSE
	for(var/obj/structure/storey/P as anything in pieces)
		if(istype(P, /obj/structure/storey/dug) || istype(P, /obj/structure/storey/floor))
			var/obj/structure/storey/dug/D = P
			if(istype(D) && D.open)
				continue // open air in the rock: nothing to stand on, drawn as the dark void
			G.icon = P.icon
			G.icon_state = P.icon_state
			G.dir = P.dir
			G.color = P.color
			base_done = TRUE
	for(var/obj/structure/storey/P as anything in pieces)
		if(istype(P, /obj/structure/storey/dug) || istype(P, /obj/structure/storey/floor))
			continue
		var/image/top = image(P.icon, null, P.icon_state, dir = P.dir)
		top.color = P.color
		top.appearance_flags = RESET_COLOR
		if(!base_done)
			G.icon = top.icon
			G.icon_state = top.icon_state
			G.dir = top.dir
			G.color = top.color
			base_done = TRUE
			continue
		G.overlays += top

/// Keeps the storey views of every client off the surface up to date as lights and people move.
SUBSYSTEM_DEF(storey_views)
	name = "Storey views"
	wait = 1 SECONDS
	flags = SS_BACKGROUND | SS_NO_INIT
	priority = FIRE_PRIORITY_IDLE_NPC
	runlevels = RUNLEVEL_LOBBY | RUNLEVEL_SETUP | RUNLEVEL_GAME | RUNLEVEL_POSTGAME

	/// client -> /datum/storey_view
	var/list/views = list()

/datum/controller/subsystem/storey_views/fire(resumed)
	for(var/client/C as anything in views)
		if(!C)
			var/datum/storey_view/V = views[C]
			views -= C
			qdel(V)
	if(!GLOB.storey_pieces_count)
		return
	for(var/client/C as anything in GLOB.clients)
		storey_view_update(C)
		if(MC_TICK_CHECK)
			return

#undef STOREY_DARK_ALPHA
#undef STOREY_NEAR_ALPHA
#undef STOREY_OPEN_ALPHA
#undef STOREY_DARK_LAYER

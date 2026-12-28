/*
 * Storeys in the tilted (2.5D) view.
 *
 * Looking straight down, a storey under an opening is drawn on the same tile as the opening. A tilted view has
 * heights: a storey is TILT_STOREY pixels over the one under it, and its floor is a piece of its own, raised over
 * the ground of the map. So while a client's view is tilted:
 *
 * - The map's own ground stands for the base storey: the surface, or for somebody under it the lowest storey that
 *   shows through an opening in view (their own when none does). The view counts its storeys from there.
 * - Ground images (storey_view.ground) lie on the map, so they show the base storey, and only where the line of sight
 *   passes an opening of the viewer's storey. Everything else there is black: the viewer's own floors are raised over it.
 * - What stands on a storey under the viewer's shows by the same line, not by its tile.
 * - Undug rock beside a dug cell is a wall. The rock and walls between the viewer and the cell are cut to a stub.
 */

/// How much of the light on the viewer's storey falls through an opening on the storeys under it.
#define STOREY_LIGHT_THROUGH 0.6
/// Degrees the view turns before what shows through openings is worked out again.
#define STOREY_TILT_STEP 15
/// Tiles worked out past the edges of a tilted screen, for steps and small turns.
#define STOREY_FRAME_MARGIN 2.5
/// How many rows under the screen a tree or a beast stands whose top still reaches into it.
#define STOREY_FRAME_TALL 4

/// Only what is a storey high shows there through an opening, such as the wall of the room under it.
#define STOREY_SHOWS_WALLS 1
/// People and things that stand there show as well.
#define STOREY_SHOWS_THINGS 2
/// So does the ground.
#define STOREY_SHOWS_GROUND 3
/// How many rows of the map a thing that stands on it hides behind it, at most.
#define STOREY_THING_ROWS 2.2
/// Deciseconds between two looks for stairs that lead up out of sight, and until the same stairs are looked at again.
#define STOREY_AHEAD_EVERY (2 SECONDS)
#define STOREY_AHEAD_AGAIN (1 MINUTES)
/// How far round their top the floors are that the client is sent ahead of time.
#define STOREY_AHEAD_REACH 8
/// How far the viewer gets in a climb, in tiles. From further away it is another place, which shows at once.
#define STOREY_CLIMB_REACH 2

/datum/storey_view
	/// TRUE while this client's view is tilted.
	var/tilted = FALSE
	/// The storey that lies on the map's own ground in a tilted view.
	var/base = 0
	/// What lies on that ground where it is not the viewer's storey: turf -> list, as in tiles. Null when it is.
	var/list/flat
	/// What shows of the storeys under the viewer's: "storey" -> (turf -> STOREY_SHOWS_WALLS and up). Null when nothing can.
	var/list/below
	/// The tiles where the viewer's storey is open, stairwells included: turf -> the storey that shows there.
	var/list/open
	/// The way the last refresh looked (looks()).
	var/tilt_way = "flat"
	/// Turns ground images so that they lie as the map does on a turned screen.
	var/matrix/ground_turn
	/// What each tile was made of in the tilted view: turf -> key.
	var/list/site_keys = alist()
	/// When the light on a tile last changed: turf -> world.time.
	var/list/light_changed = alist()
	/// The light that was on it then: turf -> text.
	var/list/light_was = alist()
	/// When this client may next be sent the floors at the top of stairs, and when again those at the top of each: REF() of stairs or a ladder -> world.time.
	var/ahead_at = 0
	var/list/ahead_from = alist()
	/// The storey the viewer climbed from, where it was in view (turf -> TRUE), and until when it stays there. left is null at other times.
	var/left_storey = 0
	var/list/left
	var/left_until = 0
	/// Where its ground goes out of sight, as the last refresh found, and where it is fading out: turf -> TRUE.
	var/list/leaving = alist()
	var/list/fading = alist()

/// Stands for undug rock in a tilted view. It is nowhere, which tells the view that it hides nothing.
/obj/effect/storey_rock
	name = "rock"

/proc/storey_rock_wall()
	var/static/obj/effect/storey_rock/rock
	if(!rock)
		rock = new(null)
	return rock

/// TRUE when a cell beside T is dug out on storey.
/proc/storey_beside_dug(turf/T, storey)
	for(var/way in GLOB.alldirs)
		var/turf/beside = get_step(T, way)
		if(beside && storey_dug(beside, storey))
			return TRUE
	return FALSE

/// The way this client looks at the map, as far as storeys go.
/datum/storey_view/proc/looks()
	var/datum/free_view/V = owner?.free_view
	if(!V)
		return "flat"
	if(owner.view_squash == 1)
		return "flat [V.quarter]"
	return "[owner.view_squash] [V.quarter] [round(V.bearing_now(), STOREY_TILT_STEP)] [V.leg_running()]"

/// The part of the map on a tilted screen: list(east, north, tiles across, rows up, rows down) from its middle, or null
/// for all that the client gets. Ground a storey under the viewer lies lower on the screen, so more rows of it show at the
/// top. The client gets far more than the screen (the view grows so that its corners are filled while it turns).
/datum/storey_view/proc/tilt_frame()
	var/datum/free_view/V = owner?.free_view
	if(!V || owner.view_squash == 1 || V.leg_running())
		return null
	var/bearing = V.bearing_now()
	var/list/size = getviewsize(V.fv_shown_view())
	var/rows = size[2] / 2 / owner.view_squash + STOREY_FRAME_MARGIN
	return list(sin(bearing), cos(bearing), size[1] / 2 + STOREY_FRAME_MARGIN, rows + TILT_STOREY / (world.icon_size * owner.view_squash), rows + STOREY_FRAME_TALL)

/// TRUE when the tile dx, dy from the middle is in frame (tilt_frame()).
/proc/storey_in_frame(dx, dy, list/frame)
	var/up = dx * frame[1] + dy * frame[2]
	return up <= frame[4] && up >= -frame[5] && abs(dx * frame[2] - dy * frame[1]) <= frame[3]

/// Draws this view again when its client turned or tilted theirs.
/datum/storey_view/proc/look_sync()
	if(tilt_way != looks())
		refresh()

/// Before new_tiles are drawn as seen from storey s: when the viewer climbed to it, the storey they come from stays for a moment.
/datum/storey_view/proc/note_climb(list/new_tiles, s)
	if(s < storey || world.time >= left_until)
		left = null
	var/turf/from = owner?.free_view?.centre
	var/turf/center = get_turf(eye)
	if(s <= storey || !from || owner.view_squash == 1 || from.z != center.z || get_dist(from, center) > STOREY_CLIMB_REACH)
		return
	left = alist()
	left_storey = storey
	left_until = world.time + STOREY_CLIMB_FADE
	for(var/turf/T as anything in new_tiles)
		if(!storey || (tiles?[T] && tiles[T][1] != "h"))
			left[T] = TRUE
	addtimer(CALLBACK(src, PROC_REF(climb_over)), STOREY_CLIMB_FADE)

/// Works out the base storey, what shows of the storeys between it and the viewer's, and what lies on the ground.
/datum/storey_view/proc/tilt_sort()
	var/datum/free_view/V = owner?.free_view
	tilt_way = looks()
	ground_turn = null
	if(V?.quarter)
		ground_turn = matrix()
		ground_turn.Turn(-V.quarter)
	flat = null
	below = null
	leaving = alist()
	open = alist()
	base = min(storey, 0)
	tilted = V && owner.view_squash != 1
	if(!tilted)
		return
	for(var/turf/T as anything in tiles)
		if(tiles[T][1] == "h" || !storey_dug(T, storey) || storey_floor_at(T, storey) || storey_wall_at(T, storey))
			continue
		var/under = storey_look_down(T, storey)
		if(isnull(under))
			continue
		open[T] = under
		base = min(base, under)
	if(left)
		base = min(base, left_storey)
	if(base == storey)
		return
	below = alist()
	var/bearing = V.bearing_now()
	var/east = sin(bearing)
	var/north = cos(bearing)
	for(var/k in base to storey - 1)
		var/list/seen = alist()
		below["[k]"] = seen
		var/rows = (storey - k) * TILT_STOREY / (world.icon_size * owner.view_squash) // to the ground right behind an opening
		for(var/turf/T, shown in open)
			if(shown > k)
				continue // another storey is in the way
			for(var/r = 0, r < rows + 1.2, r += 0.5)
				var/far = min(r, rows + 0.7)
				var/what = far > rows - 0.7 ? STOREY_SHOWS_GROUND : (far > rows - STOREY_THING_ROWS ? STOREY_SHOWS_THINGS : STOREY_SHOWS_WALLS)
				var/x = T.x + east * far
				var/y = T.y + north * far
				// The opening is seen on up to four tiles of a storey under it.
				for(var/turf/there as anything in block(locate(max(1, FLOOR(x + 0.1, 1)), max(1, FLOOR(y + 0.1, 1)), T.z), locate(min(world.maxx, CEILING(x - 0.1, 1)), min(world.maxy, CEILING(y - 0.1, 1)), T.z)))
					if(seen[there] < what)
						seen[there] = what
	if(left)
		var/list/stays = below["[left_storey]"]
		for(var/turf/T as anything in left)
			if(stays[T] == STOREY_SHOWS_GROUND)
				continue // seen from up here as well
			stays[T] = STOREY_SHOWS_GROUND
			if(base == left_storey)
				leaving[T] = TRUE
	flat = alist()
	var/turf/center = get_turf(eye)
	var/list/lit = tilt_lit(center)
	var/list/unseen = list("h", STOREY_DARK_ALPHA, null, null, list(STOREY_DARK_ALPHA, STOREY_DARK_ALPHA, STOREY_DARK_ALPHA, STOREY_DARK_ALPHA))
	var/list/surface = list("o", 0, null, 0, list(0, 0, 0, 0))
	var/list/ground_seen = below["[base]"]
	for(var/turf/T as anything in tiles)
		var/shows = ground_seen[T]
		if(!shows)
			flat[T] = unseen // shared: tilt_relight() leaves it alone
			continue
		if(!base)
			flat[T] = shows == STOREY_SHOWS_GROUND ? surface : unseen
			continue
		var/key = "h" // black, but what stands here is lit
		var/list/pieces
		if(shows == STOREY_SHOWS_GROUND && storey_dug(T, base))
			pieces = storey_drawn_pieces(T, base)
			key = length(pieces) ? storey_ground_key(base, pieces) : "v"
		flat[T] = list(key, storey_middle_darkness(T, center, storey, storey, lit), pieces, base, storey_darkness(T, center, storey, storey, lit))

/// The light on the base storey, that which falls through the openings included (storey_lit_turfs()). Null over the surface.
/datum/storey_view/proc/tilt_lit(turf/center, list/own)
	if(!base || !center)
		return null
	var/list/size = getviewsize(owner ? owner.view : world.view)
	var/reach = round(max(size[1], size[2]) / 2) + 1
	. = storey_lit_turfs(storey_lights_near(center, base, reach), base)
	if(!own)
		own = storey_lit_turfs(storey_lights_near(center, storey, reach), storey)
	for(var/turf/T, shares in own)
		if(isnull(open[T]))
			continue
		var/list/light = shares
		var/list/there = .[T]
		var/list/sum = list()
		for(var/i in 1 to 5)
			sum += max(there ? there[i] : 0, light[i] * STOREY_LIGHT_THROUGH)
		.[T] = sum

/// Darkens the ground of the base storey anew. own is the light on the viewer's storey.
/datum/storey_view/proc/tilt_relight(turf/center, list/own)
	var/list/lit = tilt_lit(center, own)
	for(var/turf/T as anything in flat)
		var/list/info = flat[T]
		if(!info[4])
			continue // out of sight, or the surface
		info[2] = storey_middle_darkness(T, center, storey, storey, lit)
		info[5] = storey_darkness(T, center, storey, storey, lit)
		draw_dark(T, dark[T], info[5])

/// TRUE when AM, on a storey under the viewer's, shows through an opening. A beast or a tree does from wherever its picture may reach one.
/datum/storey_view/proc/tilt_shows(atom/movable/AM)
	var/list/seen = below["[AM.storey]"]
	if(!seen)
		return FALSE
	if(seen[AM.loc] >= STOREY_SHOWS_THINGS)
		return TRUE
	if(!storey_outgrows_tile(AM))
		return FALSE
	var/list/size = storey_icon_size(AM.icon)
	for(var/turf/T as anything in RANGE_TURFS(CEILING((size[1] / world.icon_size - 1) / 2, 1), AM.loc))
		if(seen[T] >= STOREY_SHOWS_WALLS)
			return TRUE
	return FALSE

/// What this view knows of T on storey: a list as in tiles, or null when it is out of sight there.
/datum/storey_view/proc/tilt_info(turf/T, on_storey)
	if(on_storey >= storey || !flat)
		. = tiles?[T]
		if(. && (.[1] == "h" || !isnull(open[T])))
			return null
		return
	. = flat[T]
	if(. && isnull(.[4]))
		return null

/// Notes on which tiles the light is another than before, for the raised pieces that stand in it.
/datum/storey_view/proc/tilt_note_light()
	for(var/turf/T as anything in tiles)
		var/list/now = tiles[T][5]
		var/list/under = flat?[T]
		if(under && !isnull(under[4]))
			now = now + under[5]
		var/list/was = light_was[T]
		if(was == now || was ~= now)
			continue
		light_was[T] = now
		light_changed[T] = world.time

/// Tells the tilted view which tiles changed.
/datum/storey_view/proc/tilt_tell()
	var/datum/free_view/V = owner?.free_view
	if(!V || !tilted)
		if(length(site_keys))
			site_keys = alist()
			light_was = alist()
			light_changed = alist()
		return
	// Tiles off the screen are asked for as well, and are dark then: they count as changed when they come back.
	for(var/turf/T as anything in light_was)
		if(!tiles[T])
			light_was -= T
			light_changed -= T
	tilt_note_light()
	var/list/known = alist()
	for(var/turf/T as anything in tiles)
		var/key = tiles[T][1]
		for(var/k, shows in below)
			var/list/seen = shows
			if(!seen[T])
				continue
			key += "|[seen[T]]"
			var/on_storey = text2num(k)
			if(on_storey)
				key += "|[k]" + (storey_dug(T, on_storey) ? storey_ground_key(on_storey, storey_drawn_pieces(T, on_storey)) : (storey_beside_dug(T, on_storey) ? "r" : ""))
		known[T] = key
		if(site_keys[T] != key)
			V.tile_changed(T)
	site_keys = known
	if(world.time >= ahead_at)
		ahead_at = world.time + STOREY_AHEAD_EVERY
		if(V.floors_ahead()) // the client has room for them
			V.floors_ahead(floors_above())

/// One floor of each look at the top of the stairs and ladders in view, where the viewer may go next.
/datum/storey_view/proc/floors_above()
	var/list/looks = alist()
	for(var/turf/T as anything in tiles)
		if(tiles[T][1] == "h")
			continue
		for(var/obj/structure/storey/P as anything in storey_pieces_on(T, storey))
			var/foot
			if(istype(P, /obj/structure/storey/stairs))
				var/obj/structure/storey/stairs/S = P
				foot = S.from_storey
			else if(istype(P, /obj/structure/storey/ladder))
				var/obj/structure/storey/ladder/L = P
				foot = L.from_storey
			if(foot != storey || P.storey <= storey || world.time < ahead_from[REF(P)])
				continue
			ahead_from[REF(P)] = world.time + STOREY_AHEAD_AGAIN
			for(var/turf/there as anything in RANGE_TURFS(STOREY_AHEAD_REACH, T))
				if(!storey_dug(there, P.storey))
					continue
				for(var/obj/structure/storey/F as anything in storey_drawn_pieces(there, P.storey))
					if(F.floor)
						looks["[F.type] [F.icon_state] [storey_joined_state(F)] [F.dir] [islist(F.materials) ? REF(F.materials) : F.materials]"] = F
	. = list()
	for(var/look, F in looks)
		. += F

// ---- What the tilted view asks ----

/// The storey view of this client while it is under the surface, or null.
/datum/free_view/ps13/proc/under_ground()
	var/datum/storey_view/SV = owner ? SSstorey_views.views[owner] : null
	return SV?.tilted && SV.storey < 0 && SV.tiles ? SV : null

/// The storey this view was last drawn from the ground of.
/datum/free_view/ps13/var/base_drawn = 0

/datum/free_view/ps13/fv_storey_of(atom/A)
	. = storey_of(A)
	if(istype(A, /obj/structure/storey/stairs))
		var/obj/structure/storey/stairs/S = A
		. = S.from_storey
	else if(istype(A, /obj/structure/storey/ladder))
		var/obj/structure/storey/ladder/L = A
		. = L.from_storey
	var/datum/storey_view/SV = under_ground()
	if(SV)
		. -= SV.base

/datum/free_view/ps13/fv_on_look_start()
	var/datum/storey_view/SV = owner ? SSstorey_views.views[owner] : null
	SV?.look_sync()
	storey_looked = storey_of(owner?.eye)
	return ..()

/// The storey the viewer was on at the last look around.
/datum/free_view/ps13/var/storey_looked

/// Looks around at once when the viewer went to another storey. The ground changes in that very tick, so what stands on it can't wait for the next look.
/datum/free_view/ps13/proc/storey_look()
	if(!owner || isnull(storey_looked) || storey_of(owner.eye) == storey_looked)
		return
	var/turf/from = storey_looked ? null : centre
	look_over(TRUE)
	if(from)
		surface_leaves(from)

/// The viewer went down from the surface, from: the ground they saw there stays over them for a moment and fades, as a floor of rock does.
/datum/free_view/ps13/proc/surface_leaves(turf/from)
	var/datum/storey_view/SV = under_ground()
	var/turf/center = get_turf(owner?.eye)
	if(!SV || !center || from.z != center.z || get_dist(from, center) > STOREY_CLIMB_REACH)
		return
	var/up = -SV.base
	var/list/frame = SV.tilt_frame()
	var/list/size = getviewsize(owner.view)
	var/reach = frame ? sqrt(frame[3] * frame[3] + max(frame[4], frame[5]) ** 2) : max(size[1], size[2]) / 2
	var/list/angles = leg_angles()
	var/each = leg_each(angles)
	var/list/sets = raised_sets_for(angles)
	var/list/alike = list() // look and light -> the piece of the first such tile
	var/list/add = list()
	for(var/turf/T in dview(CEILING(reach, 1), from))
		if(!SV.tiles[T] || isopenspace(T) || storey_way_down(T) || (frame && !storey_in_frame(T.x - center.x, T.y - center.y, frame)))
			continue
		var/key = "[T.icon][T.icon_state][T.color][surface_light(T)]"
		var/list/first = alike[key]
		var/list/piece
		if(first)
			piece = first.Copy()
			var/image/free_view_picture/like = first[1]
			var/image/free_view_picture/I = new(null, T)
			I.appearance = like.appearance
			I.layer = tilt_layer(T, up, TILT_TOP)
			I.icon_dx = 0
			I.icon_dy = 0
			I.plain_pos = TRUE
			I.tilt_key = like.tilt_key
			piece[1] = I
			piece[8] = T
		else
			piece = floor_piece(T, T, up * TILT_STOREY, up)
			alike[key] = piece
		run_raised(piece, angles, each, sets)
		leaving[piece[1]] = piece
		add += piece[1]
	owner.images += add
	for(var/image/I as anything in add)
		fade_to(I, 0, TRUE)

/datum/free_view/ps13/fv_climbed()
	var/datum/storey_view/SV = SSstorey_views.views[owner]
	return !!SV?.left

// Storeys are counted from another one than before: every picture stands at another height.
/datum/free_view/ps13/fv_hill_rebase()
	. = ..()
	var/datum/storey_view/SV = under_ground()
	var/now = SV ? SV.base : 0
	if(now != base_drawn)
		base_drawn = now
		return TRUE

/datum/core_hooks/ps13/free_view_on_tilt_changed(client/C, on)
	..()
	storey_view_update(C)

/datum/free_view/ps13
	floor_edge = 12

/// TRUE when there is a hole in the floor of storey s of this view on T, or the drop beside a floor.
/datum/free_view/ps13/fv_open_air(turf/T, s)
	var/datum/storey_view/SV = under_ground()
	if(SV)
		s += SV.base
	return storey_dug(T, s) && !storey_floor_at(T, s) && !storey_wall_at(T, s)

/// A beast under the viewer's floor may be taller than its storey. It counts as further away by the rows its head reaches
/// past the floor over it, so that the floor hides all of it but what an opening shows.
/datum/free_view/ps13/fv_swung_nearer(atom/A)
	. = ..()
	var/atom/movable/AM = A
	if(!istype(AM) || !storey_outgrows_tile(AM))
		return
	var/over = storey_icon_size(AM.icon)[2] - TILT_STOREY
	var/storey = storey_of(AM)
	var/seen_from = storey_of(owner?.eye)
	if(over <= 0 || seen_from <= storey || (seen_from >= 0 && !storey_floor_at(AM.loc, storey + 1)))
		return
	. -= over / (world.icon_size * owner.view_squash) + 1

/// The parts of T under the surface: see fv_tile_parts().
/datum/free_view/ps13/proc/under_parts(turf/T, datum/storey_view/SV)
	var/list/walls = list()
	var/list/openings = list()
	var/list/floors = list()
	var/top = 0
	for(var/k in SV.base to SV.storey)
		var/own = k == SV.storey
		if(own ? (!SV.tiles[T] || SV.tiles[T][1] == "h") : !SV.below?["[k]"]?[T])
			continue
		var/key = "[k - SV.base]"
		if(!storey_dug(T, k))
			if(own || storey_beside_dug(T, k))
				walls[key] = storey_rock_wall()
				top = k - SV.base
			continue
		for(var/obj/structure/storey/P as anything in storey_drawn_pieces(T, k))
			if(istype(P, /obj/structure/storey/wall))
				walls[key] = P
			else if(P.floor && k > SV.base && (own || SV.below["[k]"][T] == STOREY_SHOWS_GROUND) && (istype(P, /obj/structure/storey/floor) || istype(P, /obj/structure/storey/dug)))
				floors[key] = P
			else
				continue
			top = k - SV.base
		for(var/obj/structure/mineral_door/D in T) // any storey
			if(D.loc == T && D.density && storey_of(D) == k)
				openings[key] = D
				top = k - SV.base
				walls[key] ||= fv_wall_beside(T, k - SV.base)
	return list(walls, openings, floors, top, null, T)

// All that is dug out is one building, whose near walls are cut away for whoever stands in it.
/datum/free_view/ps13/fv_building_id(turf/T)
	var/datum/storey_view/SV = T ? under_ground() : null
	if(!SV)
		return ..()
	var/list/info = SV.tiles[T]
	if(info && info[1] != "h")
		return SV
	for(var/k in SV.below)
		if(SV.below[k][T])
			return SV
	return null

/datum/free_view/ps13/hall_open(turf/T)
	return under_ground() ? FALSE : ..()

/// The darkness at the corners of T on a storey of this view (counted from its base), or null where none is known.
/datum/free_view/ps13/proc/under_darkness(turf/T, storey)
	var/datum/storey_view/SV = under_ground()
	if(!SV || !T)
		return null
	var/list/info = SV.tilt_info(T, storey + SV.base) || SV.tilt_info(T, SV.storey) || SV.tilt_info(T, SV.base)
	return info?[5]

/// The light in the middle of T under the surface, as a colour. It is never less than the ground there has between its lit
/// corners: a lamp doesn't reach the middle of the last tiles its light fades out over, but what lies on them is no black shape.
/datum/free_view/ps13/proc/under_light(turf/T, datum/storey_view/SV)
	var/list/info = SV.tilt_info(T, SV.storey) || SV.tilt_info(T, SV.base)
	if(!info)
		return "#000000"
	var/list/dark = info[5]
	var/light = 255 - min(info[2], round((dark[1] + dark[2] + dark[3] + dark[4]) / 4))
	return rgb(light, light, light)

// Rock and floors under the surface are lit from corner to corner, as the ground is.
/datum/free_view/ps13/fv_piece_shade(list/piece)
	var/image/I = piece[1]
	var/turf/T = isturf(I.loc) ? I.loc : get_turf(I.loc)
	var/datum/storey_view/SV = under_ground()
	if(SV && piece[6] + SV.base >= 0) // the surface, on its way out of sight, is as bright as it was
		var/list/lit = rgb2num(surface_light(T))
		return list(0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,1, lit[1] / 255, lit[2] / 255, lit[3] / 255, 0)
	var/list/dark = under_darkness(T, piece[6])
	if(!dark && piece[8] != T)
		dark = under_darkness(piece[8], piece[6])
	if(!dark)
		return ..()
	var/list/colour = rgb2num(piece[7])
	// The view counts corners clockwise from the north-east; storey_darkness() goes southwest, southeast, northwest, northeast.
	var/static/list/order = list(4, 2, 1, 3)
	var/list/light = list()
	for(var/corner in piece_corners(piece[2]))
		light += (255 - dark[order[corner]]) / 255
	var/red = colour[1] / 255
	var/green = colour[2] / 255
	var/blue = colour[3] / 255
	var/first = light[1]
	var/along = light[2] - first
	if(light.len == 2)
		return list(along * red, along * green, along * blue, 0, 0,0,0,0, 0,0,0,0, 0,0,0,1, first * red, first * green, first * blue, 0)
	var/up = light[3] - first
	var/both = first + light[4] - light[2] - light[3]
	return list(along * red, along * green, along * blue, 0, up * red, up * green, up * blue, 0,\
		both * red, both * green, both * blue, 0, 0,0,0,1, first * red, first * green, first * blue, 0)

/datum/free_view/ps13/fv_light_changed_at(turf/T)
	var/datum/storey_view/SV = under_ground()
	return SV ? (SV.light_changed[T] || 0) : ..()

// Pieces of storeys, like the turfs they stand for, are drawn as red templates that get the colours of their material.
/datum/free_view/ps13/fv_floor_look(atom/A)
	var/obj/structure/storey/P = A
	if(!istype(P))
		return ..()
	var/state = storey_joined_state(P)
	var/mutable_appearance/look = new
	look.icon = storey_piece_icon(P, state)
	look.icon_state = storey_piece_state(P, look.icon, state)
	look.dir = P.dir
	look.color = P.color
	return look

/datum/free_view/ps13/fv_wall_style(turf/T, atom/wall)
	var/mutable_appearance/look = new
	if(istype(wall, /obj/effect/storey_rock))
		// The face of the rock that the floor of a dug cell is cut from. (Its top is nearly black, as it is from above.)
		var/turf/open/floor/rock/R = /turf/open/floor/rock
		var/static/icon/face
		if(!face)
			face = apply_palettes(icon(initial(R.icon), initial(R.icon_state)), /datum/material/stone)
		look.icon = face
	else if(istype(wall, /obj/structure/storey))
		look = fv_floor_look(wall)
	else
		return ..()
	var/colour = free_view_avg_colour(look, look.icon_state)
	var/built_of = fv_wall_texture(wall)
	return list(built_of, colour, built_of, colour, colour)

/// What wall is built of, as a state of tilt_walls.dmi, or null for a plain face.
/datum/free_view/ps13/fv_wall_texture(atom/wall)
	if(istype(wall, /turf/closed/wall/wooden))
		return "planks"
	if(istype(wall, /turf/closed/wall/stone))
		return "stone"
	if(istype(wall, /turf/closed/mineral) || istype(wall, /turf/closed/rock_dormant) || istype(wall, /obj/effect/storey_rock))
		return "rock"
	if(!istype(wall, /obj/structure/storey/wall))
		return null
	switch(wall.icon)
		if('dwarfs/icons/turf/walls_wooden.dmi')
			return "planks"
		if('dwarfs/icons/turf/walls_stone.dmi')
			return "stone"
	return "rock"

#undef STOREY_LIGHT_THROUGH
#undef STOREY_TILT_STEP
#undef STOREY_FRAME_MARGIN
#undef STOREY_FRAME_TALL
#undef STOREY_SHOWS_WALLS
#undef STOREY_SHOWS_THINGS
#undef STOREY_SHOWS_GROUND
#undef STOREY_THING_ROWS
#undef STOREY_AHEAD_EVERY
#undef STOREY_AHEAD_AGAIN
#undef STOREY_AHEAD_REACH
#undef STOREY_CLIMB_REACH

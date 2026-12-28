// Drawbridges, after Dwarf Fortress.
//
// A timber span, built lowered, that a lever or pressure plate raises and lowers again (mechanisms.dm).
// Segments side by side move as one bridge, up to DRAWBRIDGE_MAX_SPAN of them, so one cord works the whole
// span. A lowered bridge can be walked on, even over open air: build a lattice there first and the bridge
// takes its place.
//
// The bridge turns on one side, its hinge. Raised, it stands on end along the hinge and blocks the way and
// the sight there. Its other tiles are free: whatever is under the bridge lies open. Coming down, it crushes
// whoever stands there. Where it crosses a gap, its end reaches one tile further onto the bank (the landing),
// and crushes there as well.
//
// The hinge is on the side the lever or the gate is on (guess_hinge()). A builder's hammer moves it.
//
// Art: tools/sprites/create_workings.py. The pieces are tipped here, by swing_to(), and by bridge_pieces() in
// the tilted view.

#define DRAWBRIDGE_MAX_SPAN 12
#define DRAWBRIDGE_FLING_RANGE 3
/// What it does to whoever it comes down on. No armour helps. Anybody of a man's size or smaller dies of it.
#define DRAWBRIDGE_CRUSH 200
#define DRAWBRIDGE_REHANG_TIME (3 SECONDS)
/// How far from a bridge its levers and plates are looked for, as far as a cord reaches.
#define DRAWBRIDGE_CORD_RANGE 7
/// Between one position of a moving bridge and the next.
#define DRAWBRIDGE_STEP 1
/// How tall it stands in the flat view, in pixels: STANDS in create_workings.py.
#define BRIDGE_STANDS 44
/// Degrees past which one looks at the underside of a bridge that falls towards the viewer.
#define BRIDGE_UNDER_ANGLE 45
/// How thick the deck is in the tilted view.
#define BRIDGE_THICK 5

/obj/structure/drawbridge
	name = "drawbridge"
	desc = "A span of heavy timber on chains. A lever or pressure plate tied to it with string raises it on end and lowers it again; segments side by side move together. It crushes whoever it comes down on."
	icon = 'dwarfs/icons/structures/drawbridge.dmi'
	icon_state = "lowered"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = LOW_OBJ_LAYER
	obj_flags = CAN_BE_HIT | BLOCK_Z_IN_UP | BLOCK_Z_OUT_DOWN
	flags_cavein = CAVEIN_IGNORE
	materials = /datum/material/wood/pine/treated
	// A lowered bridge is a floor of its storey on a storey map (dwarfs/code/modules/storeys/storey_build.dm).
	storey_floor = TRUE
	var/raised = FALSE
	/// The side it turns on, once that is settled for good: when it first rises, or by hand. 0 until then.
	var/hinge = 0
	/// How far up it is while it moves, in degrees. Null while it is still.
	var/tmp/swing_angle
	/// How many tiles lie between this one and the hinge, and how long the bridge is here, while it moves.
	var/tmp/swing_place = 0
	var/tmp/swing_length = 1

/obj/structure/drawbridge/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/drawbridge/Initialize(mapload)
	. = ..()
	storey_floor_sync()
	// The bridge takes the place of the lattice it was built on.
	for(var/obj/structure/lattice/L in loc) // any storey: checked below
		if(same_storey(src, L))
			qdel(L)
	settle_soon()

/obj/structure/drawbridge/Destroy()
	storey_floor = FALSE
	storey_floor_sync()
	for(var/dir in GLOB.cardinals)
		var/obj/structure/drawbridge/next = beside(dir)
		if(next)
			next.settle_soon()
		else
			var/obj/structure/drawbridge/landing/end = isturf(loc) && storey_locate_at(/obj/structure/drawbridge/landing, get_step(src, dir), storey)
			if(end && end.of == src)
				qdel(end)
	return ..()

/obj/structure/drawbridge/update_icon_state()
	. = ..()
	var/piece = piece_state()
	var/on_end = density && isnull(swing_angle)
	icon = get_material_icon(on_end ? 'dwarfs/icons/structures/drawbridge_raised.dmi' : initial(icon))
	if(!isnull(swing_angle))
		// It turns its underside to the viewer only when it falls towards them.
		icon_state = (dir == SOUTH && swing_angle > BRIDGE_UNDER_ANGLE) ? "[piece]_under" : piece
	else if(raised)
		icon_state = on_end ? "raised" : "folded"
	else
		icon_state = piece

/// The picture of this part of the deck.
/obj/structure/drawbridge/proc/piece_state()
	return "lowered"

/obj/structure/drawbridge/examine(mob/user)
	. = ..()
	. += span_notice("It is [raised ? "raised" : "lowered"], and hung on its [dir2text(turn(dir, 180))] side.")
	if(!raised)
		. += span_notice("Hit it with a builder's hammer to hang it on another side.")

// ---- which tiles belong to it -------------------------------------------------------

/// The segment on the next tile that moves with this one, or null.
/obj/structure/drawbridge/proc/beside(dir)
	RETURN_TYPE(/obj/structure/drawbridge)
	if(!isturf(loc))
		return null
	for(var/obj/structure/drawbridge/next in get_step(src, dir)) // any storey: checked below
		if(!QDELETED(next) && next.raised == raised && !istype(next, /obj/structure/drawbridge/landing) && same_storey(src, next))
			return next
	return null

/// Every segment of this bridge: this one and the lowered or raised segments joined to it side by side.
/obj/structure/drawbridge/proc/span()
	. = list(src)
	for(var/i = 1, i <= length(.) && length(.) < DRAWBRIDGE_MAX_SPAN, i++)
		var/obj/structure/drawbridge/here = .[i]
		for(var/dir in GLOB.cardinals)
			var/obj/structure/drawbridge/next = here.beside(dir)
			if(next && !(next in .) && length(.) < DRAWBRIDGE_MAX_SPAN)
				. += next

/// The ends of this bridge that lie on the bank.
/obj/structure/drawbridge/proc/landings(list/span)
	. = list()
	for(var/obj/structure/drawbridge/segment as anything in span)
		var/obj/structure/drawbridge/landing/end = storey_locate_at(/obj/structure/drawbridge/landing, get_step(segment, segment.dir), segment.storey)
		if(end && end.of == segment)
			. += end

/// TRUE for ground on storey of T that one can stand on without a bridge.
/proc/bridge_bank(turf/T, storey)
	if(!T || !storey_walkable(T, storey))
		return FALSE
	if(!storey)
		return !isopenspace(T) && !istype(T, /turf/open/water) && !istype(T, /turf/open/lava)
	for(var/obj/structure/storey/P as anything in storey_pieces_on(T, storey))
		if(QDELETED(P) || !P.floor || P.storey != storey)
			continue
		var/obj/structure/storey/dug/D = P
		if(istype(D) && (D.open || D.fluid))
			continue
		return TRUE
	return FALSE

/// TRUE when a wall or undug rock stands on storey of T.
/proc/bridge_walled(turf/T, storey)
	if(!T)
		return FALSE
	return storey ? (!storey_dug(T, storey) || !!storey_wall_at(T, storey)) : T.density

/// What on T would keep a bridge on storey from coming down there: a wall, or something that is built there. Null when nothing.
/proc/bridge_in_the_way(turf/T, storey)
	if(bridge_walled(T, storey))
		return storey ? (storey_wall_at(T, storey) || T) : T
	for(var/obj/O in T) // any storey: checked below
		if(O.density && O.anchored && O.storey == storey && !istype(O, /obj/structure/drawbridge))
			return O
	return null

/// The side the whole span turns on. There has to be ground beyond it. The side of the lever is the best one, then
/// that of the gate, then the one behind whoever marked it out.
/obj/structure/drawbridge/proc/guess_hinge(list/span)
	var/x1 = x
	var/x2 = x
	var/y1 = y
	var/y2 = y
	for(var/obj/structure/drawbridge/segment as anything in span)
		if(segment.hinge)
			return segment.hinge
		x1 = min(x1, segment.x)
		x2 = max(x2, segment.x)
		y1 = min(y1, segment.y)
		y2 = max(y2, segment.y)
	var/list/triggers = list()
	for(var/obj/structure/mechanism/trigger in range(DRAWBRIDGE_CORD_RANGE, src))
		if(trigger.storey != storey)
			continue
		for(var/turf/T as anything in trigger.link_turfs())
			if(storey_locate_at(/obj/structure/drawbridge, T, storey) in span)
				triggers += trigger
				break
	var/best = 0
	. = turn(dir, 180)
	for(var/side in GLOB.cardinals)
		var/across = side & (EAST|WEST)
		var/ground = 0
		var/opposite = 0
		var/walls = 0
		for(var/n in (across ? y1 : x1) - 1 to (across ? y2 : x2) + 1)
			var/in_line = n >= (across ? y1 : x1) && n <= (across ? y2 : x2)
			for(var/out in 1 to 2)
				var/turf/T = across ? locate(side == EAST ? x2 + out : x1 - out, n, z) : locate(n, side == NORTH ? y2 + out : y1 - out, z)
				if(!in_line)
					walls += bridge_walled(T, storey)
				else if(out == 1)
					var/turf/far = across ? locate(side == EAST ? x1 - 1 : x2 + 1, n, z) : locate(n, side == NORTH ? y1 - 1 : y2 + 1, z)
					ground += bridge_bank(T, storey)
					opposite += bridge_bank(far, storey)
		if(!ground)
			continue
		var/score = 1 + walls * 3 + (opposite ? 10 : 0)
		var/lever = 0
		for(var/obj/structure/mechanism/trigger as anything in triggers)
			switch(side)
				if(NORTH)
					lever = max(lever, trigger.y - y2)
				if(SOUTH)
					lever = max(lever, y1 - trigger.y)
				if(EAST)
					lever = max(lever, trigger.x - x2)
				if(WEST)
					lever = max(lever, x1 - trigger.x)
		if(lever)
			score += 20 + lever
		for(var/obj/structure/drawbridge/segment as anything in span)
			if(segment.dir == turn(side, 180))
				score += 1
		if(score > best)
			best = score
			. = side

/// Works out hinge and landings again a moment later, when everything around is in place.
/obj/structure/drawbridge/proc/settle_soon()
	addtimer(CALLBACK(src, PROC_REF(settle)), 1, TIMER_UNIQUE)

/// Fits the whole span together: which way it falls, which tiles stand when it is raised, and its ends on the bank.
/// side sets the hinge for good.
/obj/structure/drawbridge/proc/settle(side)
	if(QDELETED(src) || !isturf(loc) || !isnull(swing_angle))
		return
	var/list/span = span()
	var/falls = turn(side || guess_hinge(span), 180)
	for(var/obj/structure/drawbridge/segment as anything in span)
		if(side || segment.hinge)
			segment.hinge = turn(falls, 180)
		segment.dir = falls
	var/list/kept = list()
	for(var/obj/structure/drawbridge/segment as anything in span)
		segment.fit()
		if(segment.beside(falls) || bridge_bank(segment.loc, storey))
			continue
		var/turf/bank = get_step(segment, falls)
		if(!bridge_bank(bank, storey) || bridge_in_the_way(bank, storey) || storey_locate_at(/obj/structure/drawbridge, bank, storey) && !storey_locate_at(/obj/structure/drawbridge/landing, bank, storey))
			continue
		var/obj/structure/drawbridge/landing/end = storey_locate_at(/obj/structure/drawbridge/landing, bank, storey)
		if(!end)
			end = storey_new(/obj/structure/drawbridge/landing, bank, storey)
			end.apply_material(segment.materials)
		end.of = segment
		end.dir = falls
		end.raised = raised
		end.fit()
		kept += end
	// Ends from before it was made longer or hung another way.
	for(var/obj/structure/drawbridge/segment as anything in span)
		for(var/dir in GLOB.cardinals)
			var/obj/structure/drawbridge/landing/end = storey_locate_at(/obj/structure/drawbridge/landing, get_step(segment, dir), storey)
			if(end && !(end in kept) && (QDELETED(end.of) || (end.of in span)))
				qdel(end)

// ---- up and down --------------------------------------------------------------------

/// Raises or lowers the whole span. state TRUE lowers, FALSE raises, null turns it. Returns TRUE if it moved.
/obj/structure/drawbridge/proc/work(state)
	var/want_raised = isnull(state) ? !raised : !state
	if(want_raised == raised || !isnull(swing_angle))
		return FALSE
	var/list/span = span()
	settle(guess_hinge(span)) // from now on it stays hung that way
	var/list/parts = span + landings(span)
	if(!want_raised)
		for(var/obj/structure/drawbridge/part as anything in parts)
			var/atom/stop = part.density ? null : bridge_in_the_way(part.loc, storey)
			if(stop)
				visible_message(span_warning("[src] comes down on [stop] and swings back up."))
				playsound(src, 'sound/effects/bang.ogg', 50, TRUE)
				return FALSE
	for(var/obj/structure/drawbridge/part as anything in parts)
		part.measure()
	if(want_raised)
		for(var/obj/structure/drawbridge/part as anything in parts)
			part.set_raised(TRUE)
		for(var/obj/structure/drawbridge/part as anything in parts)
			part.fling_off()
	playsound(src, 'sound/effects/break_stone.ogg', 50, TRUE)
	visible_message(span_warning("[src] [want_raised ? "swings up with a rattle of chains" : "comes crashing down"]!"))
	swing(parts, want_raised, 1)
	return TRUE

/// Moves parts to the next position, and on until the bridge stands or lies.
/obj/structure/drawbridge/proc/swing(list/parts, up, step)
	var/static/list/rising = list(16, 36, 56, 75, 90)
	var/static/list/falling = list(74, 48, 20, 0)
	var/list/angles = up ? rising : falling
	if(step > length(angles))
		for(var/obj/structure/drawbridge/part as anything in parts)
			if(!QDELETED(part))
				part.come_to_rest(up)
		bridge_shows(parts)
		return
	for(var/obj/structure/drawbridge/part as anything in parts)
		if(!QDELETED(part))
			part.swing_to(angles[step], step == 1 && !up)
	bridge_shows(parts)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(drawbridge_swing), src, parts, up, step + 1), DRAWBRIDGE_STEP)

/// Goes on with a moving bridge, also when the segment that began it was destroyed on the way.
/proc/drawbridge_swing(obj/structure/drawbridge/lead, list/parts, up, step)
	if(QDELETED(lead))
		for(var/obj/structure/drawbridge/part as anything in parts)
			if(!QDELETED(part))
				lead = part
				break
	if(!QDELETED(lead))
		lead.swing(parts, up, step)

/// Finds this tile's place in the bridge, counted from the hinge, before it moves.
/obj/structure/drawbridge/proc/measure()
	swing_angle = raised ? 90 : 0
	swing_place = 0
	swing_length = 1
	for(var/obj/structure/drawbridge/next = beside(turn(dir, 180)), next, next = next.beside(turn(dir, 180)))
		swing_place++
	var/obj/structure/drawbridge/last = src
	for(var/obj/structure/drawbridge/next = beside(dir), next, next = next.beside(dir))
		last = next
		swing_length++
	swing_length += swing_place
	var/obj/structure/drawbridge/landing/end = storey_locate_at(/obj/structure/drawbridge/landing, get_step(last, dir), storey)
	if(end && end.of == last)
		swing_length++

/// Draws this part of the deck turned up by angle about the hinge. from_upright: it was standing until now.
/obj/structure/drawbridge/proc/swing_to(angle, from_upright)
	if(from_upright)
		transform = swing_matrix(90)
	swing_angle = angle
	fit()
	layer = ABOVE_MOB_LAYER
	animate(src, transform = swing_matrix(angle), time = DRAWBRIDGE_STEP)

/// How the flat view shows this part of the deck turned up by angle. What rises goes up the screen. However long
/// the bridge, it stands BRIDGE_STANDS tall in the end.
/obj/structure/drawbridge/proc/swing_matrix(angle)
	var/along = cos(angle)
	var/rise = sin(angle) * BRIDGE_STANDS / (world.icon_size * swing_length)
	var/middle = (swing_place + 0.5) * world.icon_size
	switch(dir)
		if(NORTH, SOUTH)
			var/way = dir == NORTH ? 1 : -1
			// One that falls south ends up at the bottom of its first tile, where it is seen from outside.
			var/down = dir == SOUTH ? world.icon_size * angle / 90 : 0
			return matrix(1, 0, 0, 0, along + way * rise, way * middle * (along - 1) + middle * rise - down)
	var/way = dir == EAST ? 1 : -1
	return matrix(along, 0, way * middle * (along - 1), way * rise, 1, middle * rise)

/// The bridge has stopped moving.
/obj/structure/drawbridge/proc/come_to_rest(up)
	swing_angle = null
	animate(src)
	transform = null
	if(up)
		fit()
		return
	var/stood = density
	set_raised(FALSE)
	if(!stood)
		crush_under()

/obj/structure/drawbridge/proc/set_raised(new_raised)
	raised = new_raised
	fit()

/// Sets what this tile does for the way the bridge stands: only the tiles at the hinge block anything when it is raised.
/obj/structure/drawbridge/proc/fit()
	var/stands = raised && stands_when_raised()
	set_density(stands)
	set_opacity(stands && isnull(swing_angle)) // one sees past it until it stands
	storey_floor = is_floor()
	storey_floor_sync()
	if(raised)
		obj_flags &= ~(BLOCK_Z_IN_UP | BLOCK_Z_OUT_DOWN)
	else
		obj_flags |= BLOCK_Z_IN_UP | BLOCK_Z_OUT_DOWN
	mouse_opacity = raised && !stands ? MOUSE_OPACITY_TRANSPARENT : initial(mouse_opacity)
	if(isnull(swing_angle))
		layer = raised ? ABOVE_MOB_LAYER : LOW_OBJ_LAYER
	update_appearance()

/// TRUE for a tile the bridge stands on once it is up.
/obj/structure/drawbridge/proc/stands_when_raised()
	return !beside(turn(dir, 180))

/// TRUE while this is walked on as a floor.
/obj/structure/drawbridge/proc/is_floor()
	return !raised

/// A save keeps whether the bridge was raised, not that a raised bridge blocks the sight.
/obj/structure/drawbridge/world_save_loaded()
	. = ..()
	fit()
	settle_soon()

/obj/structure/drawbridge/CanAllowThrough(atom/movable/mover, border_dir)
	. = ..()
	if(!raised)
		return TRUE

/// Throws whatever stood on the bridge to an open side.
/obj/structure/drawbridge/proc/fling_off()
	if(!isturf(loc))
		return
	var/turf/here = loc
	var/own_storey = storey_of(src)
	var/list/sides = list()
	var/list/fallback_sides = list()
	for(var/dir in GLOB.cardinals)
		var/turf/T = get_step(src, dir)
		if(T && storey_walkable(T, own_storey) && !T.is_blocked_turf(TRUE, storey = own_storey))
			if(!storey_locate_at(/obj/structure/drawbridge, T, own_storey))
				sides += dir
			else
				fallback_sides += dir
	var/list/escape_dirs = length(sides) ? sides : fallback_sides
	for(var/atom/movable/AM as anything in here.contents.Copy())
		if(QDELETED(AM) || AM == src || AM.anchored || (!isliving(AM) && !isitem(AM)) || !same_storey(AM, src))
			continue
		if(!length(escape_dirs))
			if(isliving(AM))
				var/mob/living/L = AM
				L.Knockdown(2 SECONDS)
				to_chat(L, span_userdanger("The bridge rears up beneath you!"))
			// Nothing holds it up any more.
			if(AM.storey)
				storey_fall_check(AM)
			else if(!density && isopenspace(here))
				here.zFall(AM)
			continue
		var/dir = pick(escape_dirs)
		var/turf/target = get_ranged_target_turf(src, dir, DRAWBRIDGE_FLING_RANGE)
		var/turf/first = get_step(src, dir)
		if(first)
			AM.forceMove(first)
		if(isliving(AM))
			var/mob/living/L = AM
			L.Knockdown(2 SECONDS)
			to_chat(L, span_userdanger("The bridge rears up and throws you off!"))
		AM.throw_at(target, DRAWBRIDGE_FLING_RANGE - 1, 2)

/// The bridge came down on this tile: whoever stands here is crushed, and so is a crate or a barrel.
/obj/structure/drawbridge/proc/crush_under()
	if(!isturf(loc))
		return
	raise_dust(loc, storey, "build_dust")
	for(var/atom/movable/AM as anything in loc.contents.Copy())
		if(QDELETED(AM) || AM == src || !same_storey(AM, src))
			continue
		if(isliving(AM))
			crush(AM)
		else if(isstructure(AM) && AM.density && !AM.anchored)
			var/obj/structure/S = AM
			S.take_damage(DRAWBRIDGE_CRUSH, BRUTE, BLUNT)

/obj/structure/drawbridge/proc/crush(mob/living/L)
	if((L.status_flags & GODMODE) || L.incorporeal_move || L.stat == DEAD)
		return
	L.visible_message(span_danger("[src] comes down on [L] and crushes [L.p_them()]!"), span_userdanger("[src] comes down on you!"))
	playsound(L, 'sound/effects/splat.ogg', 60, TRUE)
	L.add_splatter_floor(loc)
	L.Knockdown(5 SECONDS)
	if(iscarbon(L))
		L.apply_damage(DRAWBRIDGE_CRUSH * 0.6, BRUTE, BODY_ZONE_CHEST)
		L.apply_damage(DRAWBRIDGE_CRUSH * 0.4, BRUTE, BODY_ZONE_HEAD)
	else
		L.apply_damage(DRAWBRIDGE_CRUSH, BRUTE)
	if(!QDELETED(L) && L.stat != DEAD && L.mob_size <= MOB_SIZE_HUMAN)
		L.death()

// ---- hanging it another way ---------------------------------------------------------

/obj/structure/drawbridge/attackby(obj/item/I, mob/living/user, params)
	if(I.tool_behaviour != TOOL_BUILDER_HAMMER || user.a_intent == INTENT_HARM)
		return ..()
	if(raised || !isnull(swing_angle))
		to_chat(user, span_warning("Lower [src] first."))
		return TRUE
	var/side = turn(dir, 90) // the next side round from the hinge
	for(var/tries in 1 to 3)
		if(hangs_from(side))
			break
		side = turn(side, -90)
	if(side == turn(dir, 180) || !hangs_from(side))
		to_chat(user, span_warning("There is no ground on another side to hang [src] on."))
		return TRUE
	user.visible_message(span_notice("[user] starts moving the hinges of [src]."), span_notice("You start moving the hinges of [src] to its [dir2text(side)] side."))
	if(!do_after(user, DRAWBRIDGE_REHANG_TIME, src) || QDELETED(src) || QDELETED(user) || QDELETED(I) || raised || !isnull(swing_angle) || !user.is_holding(I) || !same_storey(user, src) || !hangs_from(side))
		return TRUE
	settle(side)
	to_chat(user, span_notice("[src] turns on its [dir2text(side)] side now."))
	return TRUE

/// TRUE when there is ground on that side of the bridge.
/obj/structure/drawbridge/proc/hangs_from(side)
	for(var/obj/structure/drawbridge/segment as anything in span())
		if(!segment.beside(side) && bridge_bank(get_step(segment, side), storey))
			return TRUE
	return FALSE

// ---- its end on the bank ------------------------------------------------------------

/// The end of a bridge, lying on the ground beyond the gap. It comes and goes with the segment it belongs to.
/obj/structure/drawbridge/landing
	desc = "The end of a drawbridge, shod with iron. Whoever stands here when the bridge comes down is crushed."
	icon_state = "landing"
	resistance_flags = INDESTRUCTIBLE
	storey_floor = FALSE // it lies on the ground
	var/tmp/obj/structure/drawbridge/of

/obj/structure/drawbridge/landing/Destroy()
	of = null
	return ..()

/obj/structure/drawbridge/landing/piece_state()
	return "landing"

/obj/structure/drawbridge/landing/span()
	return of ? of.span() : list()

/obj/structure/drawbridge/landing/work(state)
	return of ? of.work(state) : FALSE

/// The segment it belongs to does this for it. One that a save brought back goes when nobody has claimed it.
/obj/structure/drawbridge/landing/settle(side)
	if(QDELETED(of))
		qdel(src)
	else if(side)
		of.settle(side)

/obj/structure/drawbridge/landing/settle_soon()
	addtimer(CALLBACK(src, PROC_REF(settle)), 1 SECONDS, TIMER_UNIQUE)

/obj/structure/drawbridge/landing/measure()
	if(!of)
		return
	of.measure()
	swing_angle = of.swing_angle
	swing_length = of.swing_length
	swing_place = swing_length - 1

/obj/structure/drawbridge/landing/stands_when_raised()
	return FALSE

/obj/structure/drawbridge/landing/is_floor()
	return FALSE

/obj/structure/drawbridge/landing/hangs_from(side)
	return of ? of.hangs_from(side) : FALSE

/obj/structure/blueprint/drawbridge
	name = "drawbridge"
	desc = "A timber span that a lever raises on end. It turns on the side its lever or the gate is on. Build a lattice first to span open air."
	target_structure = /obj/structure/drawbridge
	reqs = list(/obj/item/stack/sheet/planks=4, /obj/item/ingot=1, /obj/item/stack/sheet/string=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 70

// ---- the tilted view ----------------------------------------------------------------

/// Shows parts of a bridge the way they stand now in every tilted view. By itself a view looks again only now and
/// then, which is too seldom for a bridge that moves.
/proc/bridge_shows(list/parts)
	for(var/client/C as anything in GLOB.clients)
		var/datum/free_view/ps13/view = C?.free_view
		if(istype(view) && C.view_squash != 1)
			view.bridge_show(parts)

/datum/free_view/ps13/proc/bridge_show(list/parts)
	raised_from = null // the next look takes in all the rest, and a bridge that lies again
	if(!owner || !centre || raised_for != order_key())
		return
	var/list/hidden = fv_los_hidden()
	var/list/angles = leg_angles()
	var/each = leg_each(angles)
	var/list/sets = raised_sets_for(angles)
	var/list/fresh = list()
	var/list/gone = list()
	for(var/obj/structure/drawbridge/part as anything in parts)
		if(QDELETED(part) || !isturf(part.loc) || part.z != centre.z || !scanned[part.loc])
			continue
		var/shape = fv_solid_shape(part)
		if(!shape || (hidden && fv_tile_sight(part.loc, hidden) == -1)) // -1: out of sight
			continue
		var/list/lay = shown[part]
		if(lay)
			gone += lay[FREE_PIC_IMAGE]
			shown -= part
		solid_look(part, shape, sides_seen(), solids, angles, each, sets, fresh, gone, FALSE)
	owner.images -= gone
	owner.images += fresh

/// The deck in the tilted view: a storey tall when it stands, one slope over all its tiles while it moves.
/datum/free_view/ps13/proc/bridge_pieces(obj/structure/drawbridge/bridge, seen, lift, storey)
	. = list()
	var/icon/faces = bridge.get_material_icon('dwarfs/icons/structures/drawbridge_faces.dmi')
	var/way = bridge.dir
	var/hinge = turn(way, 180)
	// fx, fy: one pixel away from the hinge. ax, ay: one pixel along it.
	var/fx = way == EAST ? 1 : way == WEST ? -1 : 0
	var/fy = way == NORTH ? 1 : way == SOUTH ? -1 : 0
	var/ax = -fy
	var/ay = fx
	var/list/along = free_view_screen_offset(ax, ay, quarter)
	var/before = seen & hinge ? 0.45 : -0.45 // it stands at that edge of its tile
	if(!isnull(bridge.swing_angle))
		var/flat = cos(bridge.swing_angle)
		var/rise = sin(bridge.swing_angle) * TILT_STOREY / (32 * bridge.swing_length)
		var/middle = (bridge.swing_place + 0.5) * 32
		var/list/at = free_view_screen_offset(fx * middle * (flat - 1), fy * middle * (flat - 1), quarter)
		var/list/far = free_view_screen_offset(fx * flat, fy * flat, quarter)
		var/under = bridge.swing_angle > BRIDGE_UNDER_ANGLE && !(seen & hinge)
		. += list(solid_piece(bridge, faces, "[bridge.piece_state()][under ? "_under" : ""]", null, list(at[1], at[2], along[1], far[1], along[2], far[2], TRUE), lift + middle * rise, 32 * rise, storey, 0, 0, TRUE))
		return
	var/ex = -fx * 15.5
	var/ey = -fy * 15.5
	var/first = TRUE
	if(seen & way)
		for(var/up in list(0, 32))
			. += list(solid_piece(bridge, faces, "lowered_under", null, upright_place(ex + fx * BRIDGE_THICK, ey + fy * BRIDGE_THICK, ax, ay), lift + up, 32, storey, 0.01, before, first))
			first = FALSE
	if(seen & hinge)
		for(var/up in list(0, 32))
			. += list(solid_piece(bridge, faces, "lowered", null, upright_place(ex, ey, -ax, -ay), lift + up, 32, storey, 0.01, before, first))
			first = FALSE
	var/thick = BRIDGE_THICK / 32
	var/mx = ex + fx * BRIDGE_THICK / 2
	var/my = ey + fy * BRIDGE_THICK / 2
	var/list/top = free_view_screen_offset(mx, my, quarter)
	var/list/deep = free_view_screen_offset(fx * thick, fy * thick, quarter)
	. += list(solid_piece(bridge, faces, "edge", null, top + list(along[1], deep[1], along[2], deep[2]), lift + TILT_STOREY, 0, storey, 0.02, before, first))
	for(var/hand in list(1, -1))
		var/side = hand == 1 ? turn(way, 90) : turn(way, -90)
		if(!(seen & side) || bridge.beside(side))
			continue
		for(var/up in list(0, 32))
			. += list(solid_piece(bridge, faces, "edge", "#c8c8c8", upright_place(mx + ax * hand * 16, my + ay * hand * 16, -fx * hand * thick, -fy * hand * thick), lift + up, 32, storey, 0.02, before))

#undef DRAWBRIDGE_MAX_SPAN
#undef DRAWBRIDGE_FLING_RANGE
#undef DRAWBRIDGE_CRUSH
#undef DRAWBRIDGE_REHANG_TIME
#undef DRAWBRIDGE_CORD_RANGE
#undef DRAWBRIDGE_STEP
#undef BRIDGE_STANDS
#undef BRIDGE_UNDER_ANGLE
#undef BRIDGE_THICK

// Water and magma that run, after Dwarf Fortress.
//
// Lakes, rivers and pools, and the magma of the caves, stay what they were: turfs (or cells of a
// rock storey) that never run dry and never rise. Their surface lies level with the ground beside
// them. What is let out of them is loose: /obj/effect/liquid (liquid.dm), 1 to 7 deep on its tile.
//
// - Loose liquid falls first: through a stairwell, a hole or open air, onto the storey below.
// - Then it evens out with the tiles beside it. A channel is a tile's height lower than the floor,
//   so it runs into channels and fills them before it stands on a floor.
// - A channel or a stairwell beside a lake is a feed (/datum/liquid_feed): the lake presses
//   into it, through everything that is full already, never higher than the lake's own surface.
//   Magma presses along and down, but never up.
// - A pump (screw_pump.dm) presses up to the floor it stands on.
// - Walls, shut doors, shut floodgates and pumps hold it back.
// - Left without a feed, it seeps away on soil, and on stone what is only a film dries up. A stone
//   basin keeps its water.
//
// Nothing runs by itself: digging, doors, gates, pumps and a load stir what is near, and what has
// come to rest costs nothing until it is stirred again.

/// How many tiles one push looks through for room.
#define LIQUID_REACH 400
/// No more tiles than this are ever wet at once.
#define LIQUID_MAX_TILES 1200
/// Turns between two looks at what stands in it, and between two rounds of seeping.
#define LIQUID_TOUCH_PACE 4
#define LIQUID_SEEP_PACE 40
/// Of a round of seeping, how often a film on stone dries, in percent.
#define LIQUID_DRY_CHANCE 60

/// turf = list of the /obj/effect/liquid on it, one a storey.
GLOBAL_LIST_INIT(loose_liquids, alist())

SUBSYSTEM_DEF(liquids)
	name = "Liquids"
	flags = SS_NO_INIT | SS_BACKGROUND
	wait = 0.5 SECONDS
	/// Every /obj/effect/liquid, as liquid = TRUE.
	var/list/liquids = alist()
	/// Every feed, as turf = list of feeds.
	var/list/feeds = alist()
	/// What still moves: liquids and feeds, as thing = TRUE.
	var/list/active = alist()
	var/list/currentrun = list()
	var/turns = 0
	/// A channel came to rest before it was full: a lake may have more for it.
	var/thirsty = FALSE

/datum/controller/subsystem/liquids/stat_entry(msg)
	msg = "L:[length(liquids)]|A:[length(active)]|F:[length(feeds)]"
	return ..()

/datum/controller/subsystem/liquids/Recover()
	liquids = SSliquids.liquids
	feeds = SSliquids.feeds
	active = SSliquids.active

/datum/controller/subsystem/liquids/fire(resumed = FALSE)
	if(!resumed)
		if(!length(liquids) && !length(active))
			return
		turns++
		currentrun = list()
		for(var/thing in active)
			currentrun += thing
	while(length(currentrun))
		var/datum/thing = currentrun[length(currentrun)]
		currentrun.len--
		if(QDELETED(thing))
			active -= thing
		else if(istype(thing, /obj/effect/liquid))
			var/obj/effect/liquid/L = thing
			L.flow(turns)
		else
			var/datum/liquid_feed/F = thing
			F.pour(turns)
		if(MC_TICK_CHECK)
			return
	if(!(turns % LIQUID_TOUCH_PACE))
		wake_feeds()
		for(var/obj/effect/liquid/L as anything in all_liquids())
			if(!QDELETED(L))
				L.touch_things()
			CHECK_TICK
	if(!(turns % LIQUID_SEEP_PACE))
		seep()

/datum/controller/subsystem/liquids/proc/all_liquids()
	. = list()
	for(var/L in liquids)
		. += L

/// Has the lakes pour again where a channel isn't full.
/datum/controller/subsystem/liquids/proc/wake_feeds()
	if(!thirsty)
		return
	thirsty = FALSE
	for(var/turf/T in feeds)
		for(var/datum/liquid_feed/F as anything in feeds[T])
			F.stir()

/// One round of seeping: what no lake feeds goes down on soil and dries up on stone. Fields beside water are watered.
/datum/controller/subsystem/liquids/proc/seep()
	var/list/fed = fed_liquids()
	for(var/obj/effect/liquid/L as anything in all_liquids())
		CHECK_TICK
		if(QDELETED(L) || L.is_frozen())
			continue
		L.water_fields()
		if(fed[L])
			continue
		if(liquid_soaks(L.loc, L.storey))
			L.take(1)
		else if(L.depth == 1 && prob(LIQUID_DRY_CHANCE))
			if(L.kind == LIQUID_MAGMA)
				liquid_leave_stone(L.loc, L.storey)
			L.take(1)

/// Every liquid that hangs together with a feed, as liquid = TRUE. Takes away the feeds that are none any more.
/datum/controller/subsystem/liquids/proc/fed_liquids()
	. = alist()
	var/list/line = list()
	for(var/turf/T in feeds)
		for(var/datum/liquid_feed/F as anything in feeds[T])
			if(!F.valid())
				qdel(F)
				continue
			var/obj/effect/liquid/L = liquid_at(F.spot, F.storey)
			if(!L)
				var/turf/under = liquid_drop(F.spot, F.storey)
				L = under && liquid_at(under, liquid_storey_under(F.storey))
			if(L?.kind == F.kind && !.[L])
				.[L] = TRUE
				line += L
	for(var/i = 1, i <= length(line), i++)
		var/obj/effect/liquid/here = line[i]
		for(var/obj/effect/liquid/next as anything in here.neighbours())
			if(next.kind == here.kind && !.[next])
				.[next] = TRUE
				line += next
		CHECK_TICK

/// The surface froze or thawed (dress_surface()).
/datum/controller/subsystem/liquids/proc/season_changed()
	SSmillworks.water_stirred = TRUE
	for(var/obj/effect/liquid/L as anything in all_liquids())
		if(QDELETED(L) || L.storey < 0)
			continue
		L.refresh()
		L.stir()
	for(var/turf/T in feeds)
		for(var/datum/liquid_feed/F as anything in feeds[T])
			F.stir()

// ---- what a tile is to a liquid -----------------------------------------------------------

/// The loose liquid on T on storey, or null.
/proc/liquid_at(turf/T, storey)
	RETURN_TYPE(/obj/effect/liquid)
	for(var/obj/effect/liquid/L as anything in GLOB.loose_liquids[T])
		if(L.storey == storey && !QDELETED(L))
			return L

/// "water" or "lava" where T on storey is a lake, a river or a pool of its own, or null.
/proc/liquid_source_at(turf/T, storey)
	if(!storey)
		if(istype(T, /turf/open/water))
			return LIQUID_WATER
		return istype(T, /turf/open/lava) ? LIQUID_MAGMA : null
	if(!STOREY_IS_ROCK(storey))
		return null
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	return D?.fluid

/// "water" or "lava" when T on storey is covered at least deep with it, loose or not, or null.
/proc/liquid_covers(turf/T, storey, deep = LIQUID_DEEP)
	. = liquid_source_at(T, storey)
	if(!.)
		var/obj/effect/liquid/L = liquid_at(T, storey)
		if(L && (L.depth >= deep || L.kind == LIQUID_MAGMA))
			return L.kind

/// TRUE where a lowered drawbridge lies over a channel of T on storey: whoever is there stands on it.
/proc/liquid_bridged(turf/T, storey)
	for(var/obj/structure/S in T) // any storey: checked here
		if(S.storey_floor && S.storey == storey)
			return !!liquid_ground(T, storey)
	return FALSE

/// TRUE for a thing on its tile that no water gets past.
/atom/movable/proc/holds_back_liquid()
	return FALSE

/obj/structure/mineral_door/holds_back_liquid()
	return density

/// Taken away or pushed aside, it lets go what stood behind it.
/obj/structure/Moved(atom/old_loc, movement_dir, forced = FALSE, list/old_locs)
	. = ..()
	if(!holds_back_liquid())
		return
	if(isturf(old_loc))
		liquid_ground_changed(old_loc, storey)
	if(isturf(loc))
		liquid_ground_changed(loc, storey)

/obj/structure/set_storey(new_storey)
	var/old_storey = storey
	. = ..()
	if(storey != old_storey && isturf(loc) && holds_back_liquid())
		liquid_ground_changed(loc, old_storey)
		liquid_ground_changed(loc, storey)

/// TRUE when a liquid can be on T on storey at all.
/proc/liquid_open(turf/T, storey)
	if(!T)
		return FALSE
	if(!storey)
		if(T.density)
			return FALSE
	else if((STOREY_IS_ROCK(storey) && !storey_dug(T, storey)) || storey_wall_at(T, storey))
		return FALSE
	for(var/obj/structure/S in T) // any storey: checked below
		if(S.storey == storey && S.holds_back_liquid())
			return FALSE
	return TRUE

/// The turf a liquid on storey of T falls to, or null where a floor holds it. Its storey there is liquid_storey_under().
/proc/liquid_drop(turf/T, storey)
	RETURN_TYPE(/turf)
	if(!storey_map())
		return isopenspace(T) ? SSmapping.get_turf_below(T) : null
	if(storey <= STOREY_BOTTOM)
		return null
	if(storey_open_below(T, storey))
		return T
	for(var/obj/structure/storey/stairs/S in storey_pieces_on(T, storey))
		if(S.storey == storey && !QDELETED(S))
			return T // the stairwell they come up through
	return null

/proc/liquid_storey_under(storey)
	return storey_map() ? storey - 1 : storey

/// The turf whose hole T on storey lies under, or null. Its storey is liquid_storey_over().
/proc/liquid_over(turf/T, storey)
	RETURN_TYPE(/turf)
	if(!storey_map())
		var/turf/above = SSmapping.get_turf_above(T)
		return above && isopenspace(above) ? above : null
	return storey < STOREY_TOP && liquid_drop(T, storey + 1) ? T : null

/proc/liquid_storey_over(storey)
	return storey_map() ? storey + 1 : storey

/// Where the ground of T on storey lies: 0 for a floor, a tile's depth lower for a channel or a hole.
/proc/liquid_ground(turf/T, storey)
	return liquid_channel(T, storey) || liquid_drop(T, storey) ? -LIQUID_FULL : 0

/// How high T on storey is, counted over all the floors of the world.
/proc/liquid_level(turf/T, storey)
	return T.z + storey

/// TRUE for ground that drinks what stands on it.
/proc/liquid_soaks(turf/T, storey)
	return !storey && (istype(T, /turf/open/floor/dirt) || istype(T, /turf/open/floor/sand) || istype(T, /turf/open/floor/tilled))

// ---- moving it -----------------------------------------------------------------------------

/// Puts up to amount of kind on T on storey. Returns how much of it is gone from where it came from.
/proc/liquid_give(turf/T, storey, kind, amount)
	var/lake = liquid_source_at(T, storey)
	if(lake)
		if(lake != kind)
			liquid_meet(T, storey, amount)
		return amount
	var/obj/effect/liquid/L = liquid_at(T, storey)
	if(L && L.kind != kind)
		. = min(amount, L.depth)
		L.take(.)
		liquid_meet(T, storey, .)
		return
	if(!L)
		if(length(SSliquids.liquids) >= LIQUID_MAX_TILES)
			SSliquids.thirsty = TRUE
			return 0
		L = new(T, kind, storey)
	. = min(amount, LIQUID_FULL - L.depth)
	L.set_depth(L.depth + .)

/// Water and magma came together on T on storey: they are gone, and some stone is left.
/proc/liquid_meet(turf/T, storey, amount)
	playsound(T, 'dwarfs/sounds/effects/extinguish.ogg', 40, TRUE)
	if(prob(amount * 15))
		liquid_leave_stone(T, storey)

/proc/liquid_leave_stone(turf/T, storey)
	storey_new(/obj/item/stack/ore/stone/stone, T, storey)

/// Presses amount of kind into T on storey: it goes to the nearest room, through everything that is full.
/// limit is the level it can't rise over, with_floors lets it stand on the floors of that level too, and
/// only what rises climbs from a storey to the one over it. Returns how much found room.
/proc/liquid_push(kind, turf/T, storey, amount, limit, with_floors = FALSE, rises = TRUE)
	. = 0
	var/list/tiles = list(T)
	var/list/storeys = list(storey)
	var/list/looked_down = list(FALSE)
	var/alist/seen = alist()
	seen[storey] = alist()
	seen[storey][T] = TRUE
	for(var/i = 1, i <= length(tiles) && i <= LIQUID_REACH, i++)
		var/turf/here = tiles[i]
		var/at = storeys[i]
		if(!looked_down[i])
			looked_down[i] = TRUE
			var/turf/drop = liquid_drop(here, at)
			var/under = liquid_storey_under(at)
			if(drop && !seen[under]?[drop] && liquid_open(drop, under))
				if(!seen[under])
					seen[under] = alist()
				seen[under][drop] = TRUE
				tiles.Insert(i, drop)
				storeys.Insert(i, under)
				looked_down.Insert(i, FALSE)
				i--
				continue
		if(liquid_source_at(here, at))
			if(with_floors) // a pump that empties into a lake
				liquid_give(here, at, kind, amount - .)
				return amount
			continue
		if(liquid_level(here, at) >= limit && !with_floors && !liquid_ground(here, at))
			continue
		var/obj/effect/liquid/L = liquid_at(here, at)
		if(!L || L.depth < LIQUID_FULL || L.kind != kind)
			. += liquid_give(here, at, kind, amount - .)
			if(. >= amount)
				return
			L = liquid_at(here, at)
			if(!L || L.depth < LIQUID_FULL || L.kind != kind)
				continue
		var/turf/over = rises && liquid_level(here, at) < limit ? liquid_over(here, at) : null
		var/over_storey = liquid_storey_over(at)
		for(var/dir in GLOB.cardinals + UP)
			var/turf/next = dir == UP ? over : get_step(here, dir)
			var/next_storey = dir == UP ? over_storey : at
			if(!next || seen[next_storey]?[next] || !liquid_open(next, next_storey))
				continue
			if(!seen[next_storey])
				seen[next_storey] = alist()
			seen[next_storey][next] = TRUE
			tiles += next
			storeys += next_storey
			looked_down += (dir == UP)

/// Something about T on storey changed that a liquid may care for: it was dug, walled up or opened.
/proc/liquid_ground_changed(turf/T, storey)
	if(!T)
		return
	var/obj/effect/liquid/L = liquid_at(T, storey)
	if(L && !liquid_open(T, storey))
		qdel(L)
	liquid_stir(T, storey)
	liquid_find_feed(T, storey)
	for(var/dir in GLOB.cardinals)
		liquid_find_feed(get_step(T, dir), storey)

/// Stirs the liquids and the feeds on T on storey, beside it, over it and under it.
/proc/liquid_stir(turf/T, storey)
	if(!length(GLOB.loose_liquids) && !length(SSliquids.feeds))
		return
	SSmillworks.water_stirred = TRUE // the water wheels look again
	liquid_stir_one(T, storey)
	for(var/dir in GLOB.cardinals)
		liquid_stir_one(get_step(T, dir), storey)
	var/turf/drop = liquid_drop(T, storey)
	if(drop)
		liquid_stir_one(drop, liquid_storey_under(storey))
	var/turf/over = liquid_over(T, storey)
	if(over)
		liquid_stir_one(over, liquid_storey_over(storey))

/proc/liquid_stir_one(turf/T, storey)
	var/obj/effect/liquid/L = liquid_at(T, storey)
	L?.stir()
	for(var/datum/liquid_feed/F as anything in SSliquids.feeds[T])
		if(F.storey == storey)
			F.stir()

/// The kind of lake that runs into T on storey, or null when none lies beside it or its ground is not lower.
/proc/liquid_feed_kind(turf/T, storey)
	if(!T || !liquid_ground(T, storey) || !liquid_open(T, storey) || liquid_source_at(T, storey))
		return null
	for(var/dir in GLOB.cardinals)
		. = liquid_source_at(get_step(T, dir), storey)
		if(.)
			return

/proc/liquid_find_feed(turf/T, storey)
	var/kind = liquid_feed_kind(T, storey)
	if(!kind)
		return
	for(var/datum/liquid_feed/F as anything in SSliquids.feeds[T])
		if(F.storey == storey)
			F.kind = kind
			F.stir()
			return
	var/datum/liquid_feed/made = new(T, storey, kind)
	made.stir()

/// A tile that a lake runs into. It rests while there is no room.
/datum/liquid_feed
	var/turf/spot
	var/storey
	var/kind

/datum/liquid_feed/New(turf/T, new_storey, new_kind)
	spot = T
	storey = new_storey
	kind = new_kind
	LAZYADD(SSliquids.feeds[T], src)

/datum/liquid_feed/Destroy()
	SSliquids.active -= src
	var/list/here = SSliquids.feeds[spot]
	here -= src
	if(!length(here))
		SSliquids.feeds -= spot
	spot = null
	return ..()

/datum/liquid_feed/proc/stir()
	SSliquids.active[src] = TRUE

/datum/liquid_feed/proc/valid()
	return liquid_feed_kind(spot, storey) == kind

/datum/liquid_feed/proc/pour(turn)
	if(kind == LIQUID_MAGMA && turn % LIQUID_MAGMA_PACE)
		return
	if(!valid())
		qdel(src)
		return
	if((kind == LIQUID_WATER && liquid_freezes(spot, storey)) || !liquid_push(kind, spot, storey, LIQUID_FULL, liquid_level(spot, storey), rises = (kind == LIQUID_WATER)))
		SSliquids.active -= src

/// Tells user who is about to dig T on storey when a lake lies beside it.
/proc/liquid_warn_digger(turf/T, storey, mob/user)
	for(var/dir in GLOB.cardinals)
		var/kind = liquid_source_at(get_step(T, dir), storey)
		if(kind)
			to_chat(user, span_warning("[kind == LIQUID_WATER ? "The water" : "The magma"] beside it will run in."))
			return

#undef LIQUID_REACH
#undef LIQUID_MAX_TILES
#undef LIQUID_TOUCH_PACE
#undef LIQUID_SEEP_PACE
#undef LIQUID_DRY_CHANCE

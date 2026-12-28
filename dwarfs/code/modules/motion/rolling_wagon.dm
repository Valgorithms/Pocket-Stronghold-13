// The caravan's wagon comes rolling up to the depot behind a pair of goats, or a pair of horses for human merchants, and
// rolls away again when the merchants leave. Trade waits for neither: the caravan is at the depot from the start.
//
// Art: tools/sprites/create_rolling.py; the animals are the fortress's own.

/// How far off the wagon comes into sight, in tiles, where there is room.
#define WAGON_ROAD 9
/// How long it takes over a tile.
#define WAGON_STEP (0.5 SECONDS)
/// How often it waits for somebody in its way before it is simply there.
#define WAGON_PATIENCE 12

/// A goat in the wagon's harness.
/obj/effect/draft_goat
	name = "draft goat"
	desc = "It pulls a merchant's wagon."
	icon = 'dwarfs/icons/mob/animals.dmi'
	icon_state = "goat_brown_m"
	density = FALSE
	anchored = TRUE
	layer = MOB_LAYER
	world_save_tracked = FALSE

/obj/effect/draft_goat/horse
	name = "draft horse"
	icon = 'dwarfs/icons/mob/big_animals.dmi'
	icon_state = "horse_dun"

/obj/structure/caravan_wagon
	var/drawn_by_horses = FALSE
	/// The goats that pull it.
	var/list/goats
	/// The tile it stands on when it has arrived.
	var/turf/place
	/// TRUE while it is on its way to the depot or off.
	var/rolling = FALSE

/obj/structure/caravan_wagon/Destroy()
	QDEL_LIST(goats)
	place = null
	return ..()

/// TRUE when the wagon can stand on T.
/obj/structure/caravan_wagon/proc/road_on(turf/T)
	var/own_storey = storey_of(src)
	return T && storey_walkable(T, own_storey) && !T.is_blocked_turf(storey = own_storey)

/// The free tiles in a row from here in direction.
/obj/structure/caravan_wagon/proc/road(turf/here, direction)
	. = list()
	var/turf/next = get_step(here, direction)
	while(length(.) < WAGON_ROAD && road_on(next))
		. += next
		next = get_step(next, direction)

/// Puts the goats in front of the wagon, which faces direction.
/obj/structure/caravan_wagon/proc/harness(direction)
	setDir(direction)
	if(!goats)
		goats = list()
		for(var/n in 1 to 2)
			goats += storey_new(drawn_by_horses ? /obj/effect/draft_goat/horse : /obj/effect/draft_goat, loc, storey_of(src))
	var/ahead = direction == EAST ? 1 : -1
	for(var/n in 1 to length(goats))
		var/obj/effect/draft_goat/goat = goats[n]
		goat.forceMove(get_step(src, direction) || loc)
		goat.setDir(direction)
		goat.pixel_x = (n == 1 ? 9 : 1) * ahead + (drawn_by_horses ? 12 * ahead - 16 : 0) // a horse is two tiles long
		goat.pixel_y = n == 1 ? 7 : -2
		goat.layer = MOB_LAYER + 0.01 * n

/// One tile on. Returns FALSE when something is in the way.
/obj/structure/caravan_wagon/proc/roll_on(direction)
	set_glide_size(DELAY_TO_GLIDE_SIZE(WAGON_STEP))
	if(!Move(get_step(src, direction), direction))
		return FALSE
	for(var/obj/effect/draft_goat/goat as anything in goats)
		goat.set_glide_size(glide_size)
		goat.Move(get_step(goat, direction), direction)
	return TRUE

/// Comes up the road to where it stands now, facing direction.
/obj/structure/caravan_wagon/proc/arrive(direction)
	place = get_turf(src)
	var/list/way = road(place, REVERSE_DIR(direction))
	if(length(way) < 2)
		harness(direction)
		return
	rolling = TRUE
	forceMove(way[length(way)])
	harness(direction)
	alpha = 0
	animate(src, alpha = 255, time = 6)
	var/patience = WAGON_PATIENCE
	while(!QDELETED(src) && rolling && loc != place && patience > 0)
		if(!roll_on(direction))
			patience--
		sleep(WAGON_STEP)
	if(QDELETED(src) || !rolling)
		return
	rolling = FALSE
	if(loc != place)
		forceMove(place)
		harness(direction)

/// Turns about, rolls away as far as the road goes and is gone.
/obj/structure/caravan_wagon/proc/leave()
	rolling = FALSE
	density = FALSE
	var/away = REVERSE_DIR(dir)
	if(!(away in list(EAST, WEST)) || !length(road(get_turf(src), away)))
		qdel(src)
		return
	place = null
	harness(away)
	for(var/n in 1 to WAGON_ROAD)
		sleep(WAGON_STEP)
		if(QDELETED(src))
			return
		if(n == WAGON_ROAD || !road_on(get_step(src, away)) || !roll_on(away))
			break
	animate(src, alpha = 0, time = 6)
	for(var/obj/effect/draft_goat/goat as anything in goats)
		animate(goat, alpha = 0, time = 6)
	QDEL_IN(src, 7)

#undef WAGON_ROAD
#undef WAGON_STEP
#undef WAGON_PATIENCE

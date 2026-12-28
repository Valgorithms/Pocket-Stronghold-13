// Tracks: a wild animal leaves some behind on soft ground every few steps. Whoever comes near can examine them, a
// player or a dwarf nobody plays (dwarf_ai/dwarf_hunting.dm), and the better they hunt, the more they read: what
// it was, how long ago, and whether it is still about. Everybody sees which way it went and whether there is blood.
//
// They fade in a few minutes, and sooner in the rain. Each animal has only so many, and so has the map.
//
// Art: dwarfs/icons/effects/animal_tracks.dmi, tools/sprites/create_animal_tracks.py.

/// How long tracks last.
#define TRACK_TIME (6 MINUTES)
/// How far apart an animal leaves them, and a hurt one.
#define TRACK_APART 3
#define TRACK_APART_HURT 2
/// The most of one animal, and on the whole map.
#define TRACKS_OF_ONE 8
#define TRACKS_MOST 300
/// The share of the tracks under the open sky that half a minute of rain takes, in percent.
#define TRACK_WASH 35
/// From how near one can read them.
#define TRACK_READ_RANGE 2

/obj/effect/animal_track
	name = "tracks"
	desc = "Marks of feet in soft ground."
	icon = 'dwarfs/icons/effects/animal_tracks.dmi'
	icon_state = "hoof"
	layer = ABOVE_NORMAL_TURF_LAYER
	anchored = TRUE
	/// What left them, as a good hunter calls it.
	var/kind = "animal"
	/// "goat", "bear" and so on (hunt_kinds()), or null.
	var/hunt_kind
	var/bloody = FALSE
	var/made_at = 0
	var/datum/weakref/maker
	/// Weak references to those who learned from them already.
	var/list/readers

/obj/effect/animal_track/Initialize(mapload)
	. = ..()
	made_at = world.time
	SSwildlife.tracks += src
	animate(src, alpha = 90, time = TRACK_TIME)
	QDEL_IN(src, TRACK_TIME)

/obj/effect/animal_track/Destroy()
	SSwildlife.tracks -= src
	var/mob/living/simple_animal/A = maker?.resolve()
	A?.wild_sense?.tracks -= src
	return ..()

/obj/effect/animal_track/attack_hand(mob/user, list/modifiers)
	. = ..()
	if(!.)
		user.examinate(src)
		return TRUE

/obj/effect/animal_track/examine(mob/user)
	. = ..()
	if(!isliving(user))
		return
	if(get_dist(user, src) > TRACK_READ_RANGE || !same_storey(user, src))
		. += span_notice("Come closer to read them.")
		return
	. += span_notice(reads_as(user.get_skill_level(/datum/skill/hunting)))
	learn(user)

/// What somebody with this level of the hunting skill reads in them.
/obj/effect/animal_track/proc/reads_as(level)
	var/what = level >= SKILL_LEVEL_NOVICE ? "[kind == "animal" ? "An" : "A"] [kind]" : "Something"
	. = "[what] went [dir2text(dir)]."
	if(bloody)
		. += " There is blood in them."
	if(level >= SKILL_LEVEL_ADEQUATE)
		var/age = world.time - made_at
		. += age < 1 MINUTES ? " They are fresh." : (age < 3 MINUTES ? " They are a few minutes old." : " They are old and crumbling.")
	if(level >= SKILL_LEVEL_PROFICIENT)
		var/mob/living/simple_animal/A = maker?.resolve()
		if(!A || A.stat == DEAD || A.z != z || !same_storey(A, src))
			. += " It is long gone."
		else
			var/distance = get_dist(A, src)
			. += distance <= 8 ? " It is very near." : (distance <= 20 ? " It can't be far to the [dir2text(get_dir(src, A))]." : " It is a long way off.")

/// Whoever reads tracks learns from them, once.
/obj/effect/animal_track/proc/learn(mob/living/reader)
	var/datum/weakref/who = WEAKREF(reader)
	if(who in readers)
		return FALSE
	LAZYADD(readers, who)
	reader.adjust_experience(/datum/skill/hunting, bloody ? 6 : 4)
	return TRUE

/datum/controller/subsystem/wildlife
	/// All tracks, oldest first.
	var/list/obj/effect/animal_track/tracks = list()

/// Rain and snow take tracks away that lie under the open sky.
/datum/controller/subsystem/wildlife/proc/wash_tracks()
	if(!length(tracks) || !GLOB.fortress?.falling())
		return
	for(var/obj/effect/animal_track/T as anything in tracks.Copy())
		if(prob(TRACK_WASH) && falls_on(T))
			qdel(T)

/// TRUE when feet leave tracks on T, on storey.
/proc/takes_tracks(turf/T, storey)
	if(!T || !storey_floor_at(T, storey) || liquid_covers(T, storey, 1))
		return FALSE
	if(storey)
		return STOREY_IS_ROCK(storey) && storey_rock_layer(T, storey) == "s"
	return istype(T, /turf/open/floor/dirt) || istype(T, /turf/open/floor/sand) || istype(T, /turf/open/floor/tilled)

/// The picture of A's feet.
/proc/track_look(mob/living/simple_animal/A)
	if(istype(A, /mob/living/simple_animal/chicken))
		return "bird"
	if(istype(A, /mob/living/simple_animal/hostile/bear))
		return "paw"
	if(istype(A, /mob/living/simple_animal/hostile/giant_spider) || istype(A, /mob/living/simple_animal/hostile/retaliate/caverncrab))
		return "claws"
	if(istype(A, /mob/living/simple_animal/hostile/troll))
		return "foot"
	return "hoof"

/// Leaves tracks where the animal stands, if it is far enough from the last ones.
/datum/component/wild_sense/proc/leave_track(direction)
	var/mob/living/simple_animal/A = parent
	var/turf/T = A.loc
	var/hurt = A.health < A.maxHealth * 0.7
	if(!istype(T) || (track_at && track_at.z == T.z && get_dist(track_at, T) < (hurt ? TRACK_APART_HURT : TRACK_APART)))
		return
	var/storey = storey_of(A)
	if(!takes_tracks(T, storey) || storey_locate_at(/obj/effect/animal_track, T, storey))
		return
	track_at = T
	var/obj/effect/animal_track/track = storey_new(/obj/effect/animal_track, T, storey)
	track.kind = istype(A, /mob/living/simple_animal/chicken) ? "chicken" : initial(A.name)
	track.hunt_kind = hunt_kind_of(A)
	track.bloody = hurt
	track.icon_state = "[track_look(A)][hurt ? "_blood" : ""]"
	track.setDir(direction)
	track.maker = WEAKREF(A)
	tracks += track
	if(length(tracks) > TRACKS_OF_ONE)
		qdel(tracks[1])
	if(length(SSwildlife.tracks) > TRACKS_MOST)
		qdel(SSwildlife.tracks[1])

#undef TRACK_TIME
#undef TRACK_APART
#undef TRACK_APART_HURT
#undef TRACKS_OF_ONE
#undef TRACKS_MOST
#undef TRACK_WASH
#undef TRACK_READ_RANGE

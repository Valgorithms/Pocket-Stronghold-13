// On-demand wildlife, adapted from Civ13's on_demand_spawning.dm.
//
// Wild animals used to be placed once at boot, about 400 of them across all
// levels, and none came back once killed. Now they exist only around living
// players. Each cycle SSwildlife:
//
// - removes the wild animals it spawned that no player is near and nobody
//   can see;
// - tops up a small share around each player, in a ring just out of sight,
//   one herd per kind at a time.
//
// It only removes animals it spawned itself. Hand-placed, bred, tamed, pulled
// or buckled animals, ones inside the fortress, and ones fighting someone are
// never removed. An animal that was tamed, pulled, buckled or taken into the
// fortress stops being wild for good.
//
// On a storey map each storey is its own place: a player on rock storey -3
// gets that storey's cave animals around them on that storey, and animals are
// counted, kept and removed by the storey they stand on. A place is
// list(turf, storey).
//
// Hunters nobody plays (dwarf_ai/dwarf_hunting.dm) count like players while they look
// for game, with a smaller share: list(turf, storey, share). All of them together keep
// no more than hunter_cap animals that no player is near.
//
// How wild animals notice people, bolt and keep together is in prey.dm, the tracks they
// leave in animal_tracks.dm.

/datum/wildlife_kind
	var/path
	var/weight = 10
	var/herd_min = 1
	var/herd_max = 1

/datum/wildlife_kind/New(path, weight = 10, herd_min = 1, herd_max = 1)
	src.path = path
	src.weight = weight
	src.herd_min = herd_min
	src.herd_max = herd_max

SUBSYSTEM_DEF(wildlife)
	name = "Wildlife"
	wait = 30 SECONDS
	flags = SS_BACKGROUND | SS_NO_INIT
	priority = FIRE_PRIORITY_IDLE_NPC
	runlevels = RUNLEVEL_GAME | RUNLEVEL_POSTGAME

	/// Every wild animal this subsystem spawned and still owns.
	var/list/mob/living/simple_animal/wild = list()
	/// Most wild animals alive at once on the whole map.
	var/cap = 150
	/// Animals counted toward a player's share...
	var/local_range = 24
	/// ...and how many each player gets around them.
	var/local_share = 6
	/// How many a hunter nobody plays gets...
	var/hunter_share = 4
	/// ...and the most there are for all such hunters together.
	var/hunter_cap = 24
	/// New animals appear this far from the player...
	var/ring_min = 13
	/// ...and no farther.
	var/ring_max = 22
	/// Farther than this from every player, a wild animal goes.
	var/keep_range = 40
	/// Never spawn or remove within this many tiles of a player.
	var/view_margin = 10
	/// Herd members scatter this far around the first.
	var/herd_range = 2
	/// Most animals placed in one cycle.
	var/budget = 12
	/// Site tries per player per cycle.
	var/attempts = 24
	/// Kinds per "z:storey", filled on first use from that place's generator.
	var/list/kinds_by_z = list()
	var/last_report = "not started"

/datum/controller/subsystem/wildlife/stat_entry(msg)
	msg = "[last_report]"
	return ..()

/datum/controller/subsystem/wildlife/fire(resumed)
	cap = embark_site().wildlife_cap(initial(cap)) // the site's savagery
	cycle()

/// The kinds of wild animal on level z, storey: a list of /datum/wildlife_kind.
/datum/controller/subsystem/wildlife/proc/kinds_for(z, storey = 0)
	var/key = "[z]:[storey]"
	if(!(key in kinds_by_z))
		kinds_by_z[key] = level_kinds(z, storey)
	return kinds_by_z[key]

/// Builds the kind table for level z (or its storey) from its map generator. Deeper caves
/// (harder rock) get more trolls, like the boot spawner's troll_amount.
/datum/controller/subsystem/wildlife/proc/level_kinds(z, storey = 0)
	var/generator_type = SSmapping.level_trait(z, ZTRAIT_GENERATOR)
	if(storey)
		var/datum/map_generator/storey_gen = storey_rock_generator(storey)
		generator_type = storey_gen?.type
	if(istext(generator_type))
		generator_type = text2path(generator_type)
	if(ispath(generator_type, /datum/map_generator/surface))
		return evil_wildlife(list(
			new /datum/wildlife_kind(/mob/living/simple_animal/chicken, 60, 1, 3),
			new /datum/wildlife_kind(/mob/living/simple_animal/goat, 40, 1, 3),
			new /datum/wildlife_kind(/mob/living/simple_animal/sheep, 30, 2, 4),
			new /datum/wildlife_kind(/mob/living/simple_animal/hostile/bear, 10)))
	if(ispath(generator_type, /datum/map_generator/caves))
		var/datum/map_generator/caves/cave = generator_type
		var/depth = initial(cave.hardness_level) // 1 upper to 5 bottom
		return list(
			new /datum/wildlife_kind(/mob/living/simple_animal/hostile/giant_spider, 20),
			new /datum/wildlife_kind(/mob/living/simple_animal/hostile/retaliate/caverncrab, 40 - depth * 4, 1, 3),
			new /datum/wildlife_kind(/mob/living/simple_animal/hostile/troll, 20 + depth * 10))
	return list()

/// Places (list(turf, storey)) of the living players and the hunters wild animals spawn around.
/datum/controller/subsystem/wildlife/proc/visitors()
	. = list()
	for(var/mob/living/player as anything in GLOB.alive_player_list)
		if(player.stat == DEAD || !player.client)
			continue
		var/turf/T = get_turf(player)
		var/s = storey_of(player)
		if(T && length(kinds_for(T.z, s)))
			. += list(list(T, s))
	for(var/mob/living/carbon/human/hunter as anything in GLOB.fortress?.hunters_out())
		var/turf/T = get_turf(hunter)
		var/s = storey_of(hunter)
		if(T && hunter.hunting_trip.seeking() && !hunter.client && length(kinds_for(T.z, s)))
			. += list(list(T, s, hunter_share))

/// TRUE when a living player is within range tiles of T on its level and storey.
/datum/controller/subsystem/wildlife/proc/player_near(turf/T, range, list/visitors, storey = 0)
	for(var/list/place as anything in visitors)
		var/turf/V = place[1]
		if(V.z == T.z && place[2] == storey && get_dist(V, T) <= range)
			return TRUE
	return FALSE

/// TRUE once animal A must stop being wild: it is tamed, pulled, buckled,
/// inside the fortress, kept in a pasture, has a player in it, or is a spider that nested.
/datum/controller/subsystem/wildlife/proc/claimed(mob/living/simple_animal/A)
	if(A.client || A.tame || A.pasture_name || A.follow_key || A.pulledby || A.buckled || length(A.buckled_mobs))
		return TRUE
	var/turf/T = get_turf(A)
	if(!T || istype(T.loc, /area/fortress))
		return TRUE
	if(istype(A, /mob/living/simple_animal/hostile/giant_spider))
		var/mob/living/simple_animal/hostile/giant_spider/spider = A
		if(spider.nested)
			return TRUE
	return FALSE

/// TRUE to keep an unwatched wild animal this cycle anyway: it is fighting.
/datum/controller/subsystem/wildlife/proc/busy(mob/living/simple_animal/A)
	if(istype(A, /mob/living/simple_animal/hostile))
		var/mob/living/simple_animal/hostile/H = A
		return !isnull(H.target)
	return FALSE

/// TRUE when a wild animal may stand at T on storey.
/datum/controller/subsystem/wildlife/proc/site_ok(turf/T, storey = 0)
	if(T && liquid_covers(T, storey, 1))
		return FALSE
	if(storey)
		if(!T || T.is_blocked_turf(storey = storey) || !(istype(T.loc, /area/cavesgen) || istype(T.loc, /area/surface)))
			return FALSE
		var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
		if(D?.fluid)
			return FALSE
		return !storey_locate_at(/mob/living, T, storey)
	if(!isopenturf(T) || T.is_blocked_turf())
		return FALSE
	if(istype(T, /turf/open/water) || istype(T, /turf/open/lava) || istype(T, /turf/open/openspace))
		return FALSE
	if(!istype(T.loc, /area/cavesgen) && !istype(T.loc, /area/surface))
		return FALSE
	return !storey_locate_at(/mob/living, T, 0)

/// A free site in the ring around visitor turf V on storey, out of every player's
/// sight, or null.
/datum/controller/subsystem/wildlife/proc/find_site(turf/V, list/visitors, storey = 0)
	for(var/i in 1 to attempts)
		var/r = rand(ring_min, ring_max)
		var/dx = rand(-r, r)
		var/dy = rand(-r, r)
		if(prob(50))
			dx = pick(-r, r)
		else
			dy = pick(-r, r)
		var/turf/T = locate(V.x + dx, V.y + dy, V.z)
		if(!T || !site_ok(T, storey) || player_near(T, view_margin, visitors, storey))
			continue
		return T
	return null

/// Starts owning wild animal A.
/datum/controller/subsystem/wildlife/proc/adopt(mob/living/simple_animal/A)
	wild += A
	A.wild_born = TRUE
	A.AddComponent(/datum/component/wild_sense)
	RegisterSignal(A, COMSIG_PARENT_QDELETING, PROC_REF(release))

/// Stops owning A: it is no longer wild, or it is being deleted.
/datum/controller/subsystem/wildlife/proc/release(mob/living/simple_animal/A)
	SIGNAL_HANDLER
	wild -= A
	UnregisterSignal(A, COMSIG_PARENT_QDELETING)
	QDEL_NULL(A.wild_sense)
	if(A.stat != DEAD)
		A.wild_born = FALSE // the body of a wild animal is still game

/// Picks a kind by weight from kinds.
/datum/controller/subsystem/wildlife/proc/pick_kind(list/kinds)
	var/total = 0
	for(var/datum/wildlife_kind/K as anything in kinds)
		total += K.weight
	var/roll = rand(1, max(total, 1))
	for(var/datum/wildlife_kind/K as anything in kinds)
		roll -= K.weight
		if(roll <= 0)
			return K
	return null

/// One cycle: release claimed animals, remove unwatched ones, then top up
/// around each visitor. visitors defaults to visitors(). Returns the
/// animals placed.
/datum/controller/subsystem/wildlife/proc/cycle(list/visitors)
	if(isnull(visitors))
		visitors = visitors()
	startling = null
	wash_tracks()
	var/list/players = list()
	for(var/list/place as anything in visitors)
		if(length(place) < 3)
			players += list(place)
	var/apart = 0 // how many no player is near
	var/removed = 0
	for(var/mob/living/simple_animal/A as anything in wild.Copy())
		if(A.stat == DEAD || claimed(A))
			release(A)
			continue
		var/turf/T = get_turf(A)
		if(!busy(A) && !player_near(T, keep_range, visitors, storey_of(A)))
			release(A)
			qdel(A)
			removed++
		else if(!player_near(T, keep_range, players, storey_of(A)))
			apart++
	var/placed = 0
	var/left = budget
	for(var/list/place as anything in shuffle(visitors.Copy()))
		if(left <= 0 || length(wild) >= cap)
			break
		var/turf/V = place[1]
		var/s = place[2]
		var/near = 0
		for(var/mob/living/simple_animal/A as anything in wild)
			if(A.z == V.z && A.storey == s && get_dist(A, V) <= local_range)
				near++
		var/for_hunter = length(place) >= 3
		var/deficit = min((for_hunter ? place[3] : local_share) - near, cap - length(wild), left)
		if(for_hunter)
			deficit = min(deficit, hunter_cap - apart)
		if(deficit <= 0)
			continue
		var/datum/wildlife_kind/K = pick_kind(kinds_for(V.z, s))
		var/turf/site = K && find_site(V, visitors, s)
		if(!site)
			continue
		var/herd = min(deficit, rand(K.herd_min, K.herd_max))
		for(var/i in 1 to herd)
			var/turf/T = site
			if(i > 1)
				T = locate(site.x + rand(-herd_range, herd_range), site.y + rand(-herd_range, herd_range), site.z)
				if(!T || !site_ok(T, s))
					continue
			var/mob/living/simple_animal/A = new K.path(T)
			if(s)
				A.set_storey(s)
			adopt(A)
			placed++
			left--
			if(for_hunter)
				apart++
	nudge_herds()
	last_report = "[length(wild)]/[cap] around [length(players)] player\s and [length(visitors) - length(players)] hunter\s, +[placed] -[removed]"
	return placed

/// Keeps peaceful wild herd animals loosely grouped with nearby same-species herd mates
/// and steers them away from active fortress fires or embark/trade hubs.
/datum/controller/subsystem/wildlife/proc/nudge_herds()
	for(var/mob/living/simple_animal/A as anything in wild)
		if(QDELETED(A) || A.stat != CONSCIOUS || A.client || A.pulledby || A.buckled || istype(A, /mob/living/simple_animal/hostile))
			continue
		var/turf/here = get_turf(A)
		if(!here)
			continue
		var/s = storey_of(A)
		var/atom/avoid_hazard
		for(var/obj/effect/fortress_fire/F as anything in GLOB.fortress_fires)
			if(!QDELETED(F) && F.z == here.z && same_storey(A, F) && get_dist(A, F) <= 5)
				avoid_hazard = F
				break
		if(!avoid_hazard)
			for(var/obj/structure/embark_wagon/W as anything in GLOB.embark_wagons)
				if(!QDELETED(W) && W.z == here.z && same_storey(A, W) && get_dist(A, W) <= 4)
					avoid_hazard = W
					break
		var/direction = 0
		if(avoid_hazard)
			direction = get_dir(avoid_hazard, A)
		else
			for(var/mob/living/simple_animal/mate as anything in wild)
				if(mate == A || QDELETED(mate) || mate.type != A.type || mate.stat != CONSCIOUS || mate.z != here.z || !same_storey(A, mate))
					continue
				var/d = get_dist(A, mate)
				if(d >= 3 && d <= 8)
					direction = get_dir(A, mate)
					break
		if(!direction)
			continue
		var/turf/step_t = get_step(here, direction)
		if(step_t && (avoid_hazard ? step_ok(A, step_t, s) : site_ok(step_t, s)))
			A.Move(step_t, direction)

/// TRUE when an already-spawned wild animal A can step onto T on storey when nudged away from a hazard.
/datum/controller/subsystem/wildlife/proc/step_ok(mob/living/simple_animal/A, turf/T, storey = 0)
	if(!T || liquid_covers(T, storey, 1))
		return FALSE
	if(storey)
		if(T.is_blocked_turf(TRUE, A, storey = storey))
			return FALSE
		var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
		if(D?.fluid)
			return FALSE
		return storey_walkable(T, storey) && !storey_locate_at(/mob/living, T, storey)
	if(!isopenturf(T) || T.is_blocked_turf(TRUE, A))
		return FALSE
	if(istype(T, /turf/open/water) || istype(T, /turf/open/lava) || istype(T, /turf/open/openspace))
		return FALSE
	return !storey_locate_at(/mob/living, T, 0)

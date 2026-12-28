// What attackers do about a way that is shut.
//
// siege_find_way() (siege_march.dm) only knows ways that somebody can walk, open or smash as they are. When there is
// none, an army that brought the means looks for one again as if it had already used them:
//
// - a battering ram opens built walls, gates, portcullises and raised drawbridges on the storey it stands on;
// - planks lead over water, channels and holes;
// - earth fills channels.
//
// What lies in that way is /datum/fortress_siege/var/obstacles, in the order the army comes to it. The crews
// (siege_train.dm) see to the first of them that is still there. Meanwhile the others wait near by and nobody goes
// around the map.

/// What using something costs a way, in tiles walked. A long way round is better than a stone wall.
#define BREACH_PLANKS 6
#define BREACH_EARTH 5
#define BREACH_GATE 12
#define BREACH_WALL 25
/// How long the army goes by what it found before it looks again.
#define BREACH_LOOK (20 SECONDS)
/// The most tiles in a row that planks can lead over, laid from one side.
#define BREACH_SPAN 6
/// How near those who wait keep to the crews that open the way.
#define BREACH_WAIT 5

/datum/fortress_siege
	/// What stands in the way in, in order, as list(turf, storey, the tile before it, its storey). Null while the way is open.
	var/list/obstacles
	/// When the way was last looked for, and whether somebody is looking now.
	var/looked = -INFINITY
	var/looking = FALSE
	/// Where the way in leads, as far as wheels go: the last tile of it on the surface.
	var/turf/front
	/// TRUE when that is right before the fortress, not only as far as anybody looked.
	var/front_is_end = FALSE
	/// TRUE when there is no way in that the army could open.
	var/hopeless = FALSE

// ---- what one tile takes ------------------------------------------------------------------------

/// TRUE where water or a hole on the surface has something over it that can be walked on.
/proc/siege_footing(turf/T)
	if(storey_floor_thing(T, 0))
		return TRUE
	var/turf/open/water/water = T
	return istype(water) && water.frozen

/// What a tile that siege_step_cost() found shut costs an army with means, or 0. from_storey is where the step
/// began. For an engine on wheels, whether it can roll there.
/proc/siege_means_cost(mob/living/walker, turf/T, storey, from_storey, step_cost, means)
	if(means & SIEGE_MEANS_WHEELS)
		return step_cost == 1 && storey == from_storey ? 1 : 0
	if(step_cost)
		return step_cost
	. = 0
	var/atom/standing = siege_breakable(T, storey)
	if(standing)
		if(!(means & SIEGE_MEANS_RAM) || storey)
			return 0
		. = isturf(standing) ? BREACH_WALL : BREACH_GATE
	else if((!storey && T.density) || bridge_in_the_way(T, storey))
		return 0
	// Under a raised bridge lies what it led over.
	if(!T.density && planks_wanted(T, storey) && !storey_floor_thing(T, storey) && (. ? isopenspace(T) || liquid_shunned(T, storey) || liquid_source_at(T, storey) : TRUE))
		if((means & SIEGE_MEANS_EARTH) && channel_takes_earth(T, storey))
			. += BREACH_EARTH
		else if(means & SIEGE_MEANS_PLANKS)
			. += BREACH_PLANKS
		else
			return 0

// ---- the army's plan ----------------------------------------------------------------------------------

/// What this army can still use: its ram, its planks and its earth.
/datum/fortress_siege/proc/means()
	. = 0
	for(var/datum/siege_crew/crew as anything in crews)
		. |= crew.means()

/// Looks for the way to the nearest dwarf from where scout is, unless that was done a moment ago. Sleeps.
/datum/fortress_siege/proc/look_for_way(mob/living/scout, turf/start)
	if(looking || world.time < looked + BREACH_LOOK)
		return
	looking = TRUE
	looked = world.time
	var/mob/living/prey = siege_march_prey(scout)
	var/turf/goal = get_turf(prey)
	if(goal)
		var/goal_storey = storey_of(prey)
		var/turf/leg = siege_march_leg(scout, goal, hopeless ? rand(1, 3) : 0)
		if(leg != goal)
			goal_storey = 0
		var/list/way = siege_find_way(scout, leg, goal_storey, 0, start)
		var/list/found
		var/means = way ? 0 : means()
		if(means)
			way = siege_find_way(scout, leg, goal_storey, means, start)
			found = way && siege_obstacles(scout, way, start || get_turf(scout))
			if(found && !can_do(found))
				way = null
				found = null
		if(!QDELETED(src))
			obstacles = found
			hopeless = !way
			front = way && siege_front(way, start || get_turf(scout))
			front_is_end = leg == goal
	looking = FALSE

/// Has the way looked for again at once: something in it changed.
/datum/fortress_siege/proc/look_again()
	looked = -INFINITY

/// The steps of way that scout could not take as things are.
/proc/siege_obstacles(mob/living/scout, list/way, turf/start)
	. = list()
	var/turf/from = start
	var/from_storey = storey_of(scout)
	for(var/list/step as anything in way)
		if(!siege_step_cost(scout, step[1], step[2]))
			. += list(list(step[1], step[2], from, from_storey))
		from = step[1]
		from_storey = step[2]
	if(!length(.))
		return null

/// The last tile of way before it leaves the surface.
/proc/siege_front(list/way, turf/start)
	. = start
	for(var/list/step as anything in way)
		if(step[2])
			return
		. = step[1]

/// TRUE when the army has planks enough for what it found, and none of it is too wide.
/datum/fortress_siege/proc/can_do(list/found)
	var/lengths = 0
	var/earth = 0
	for(var/datum/siege_crew/carriers/crew in crews)
		lengths += crew.lengths()
		earth += crew.fillings()
	var/row = 0
	var/turf/last
	for(var/list/obstacle as anything in found)
		var/turf/T = obstacle[OBSTACLE_TURF]
		if(!planks_wanted(T, obstacle[OBSTACLE_STOREY]))
			row = 0
			continue
		if(earth > 0 && channel_takes_earth(T, obstacle[OBSTACLE_STOREY]))
			earth--
			row = 0
			continue
		row = last && get_dist(last, T) == 1 ? row + 1 : 1
		last = T
		if(--lengths < 0 || row > BREACH_SPAN)
			return FALSE
	return TRUE

/// The first obstacle that is still in the way of scout, as list(turf, storey, the tile before it, its storey), or null.
/datum/fortress_siege/proc/obstacle(mob/living/scout)
	while(length(obstacles))
		var/list/first = obstacles[1]
		if(!siege_step_cost(scout, first[OBSTACLE_TURF], first[OBSTACLE_STOREY]))
			return first
		obstacles.Cut(1, 2)
		if(!length(obstacles))
			obstacles = null
			look_again()

/// TRUE when an obstacle is one to break, not one to cross.
/proc/siege_obstacle_stands(list/obstacle)
	return !!siege_breakable(obstacle[OBSTACLE_TURF], obstacle[OBSTACLE_STOREY])

// ---- those who wait for it --------------------------------------------------------------------------------

/// TRUE while attacker belongs to an army that is about to open the way.
/proc/siege_breaching(mob/living/attacker)
	var/datum/fortress_siege/siege = attacker.in_siege
	return siege && !siege.retreat_at && length(siege.obstacles) && length(siege.crews)

/// The way for walker, who found none to the fortress, to where the crews of its army open one. It ends some tiles off.
/// Null when they don't, or walker is near already.
/proc/siege_wait_way(mob/living/walker)
	if(!siege_breaching(walker) || walker.siege_crew)
		return null
	var/datum/fortress_siege/siege = walker.in_siege
	var/list/first = siege.obstacles[1]
	var/turf/post = first[OBSTACLE_FROM]
	if(storey_of(walker) == first[OBSTACLE_FROM_STOREY] && get_dist(walker, post) <= BREACH_WAIT)
		return null
	. = siege_find_way(walker, post, first[OBSTACLE_FROM_STOREY])
	var/list/way = .
	if(way)
		way.len = max(0, length(way) - BREACH_WAIT + 1)

/// TRUE when mover, one of an army on foot, won't wade into T to get at somebody: they come by planks.
/proc/siege_wont_wade(mob/living/mover, turf/T)
	if(!istype(mover) || !mover.in_siege || mover.client || (mover.movement_type & (FLYING|FLOATING)))
		return FALSE
	var/storey = storey_of(mover)
	if(!storey && istype(T, /turf/open/water))
		if(siege_footing(T))
			return FALSE
	else if(!liquid_shunned(T, storey))
		return FALSE
	// Whoever is in it already gets out.
	if(!storey && istype(mover.loc, /turf/open/water) && !siege_footing(mover.loc))
		return FALSE
	return !liquid_shunned(mover.loc, storey)

/// FALSE when mover could end up in the water beside a step from here to T at a slant: that is two steps, and somebody
/// may stand in the way of the second.
/proc/siege_cuts_corner(mob/living/mover, turf/T, turf/here = mover.loc)
	return !siege_wont_wade(mover, locate(T.x, here.y, here.z)) && !siege_wont_wade(mover, locate(here.x, T.y, here.z))

/// Lets a soldier who can't get at target leave them be for a while.
/datum/ai_behavior/goblin_attack_mob/finish_action(datum/ai_controller/controller, succeeded)
	var/mob/living/soldier = controller.pawn
	var/mob/living/target = controller.blackboard[BB_GOBLIN_ATTACK_TARGET]
	if(!succeeded && istype(soldier) && soldier.in_siege && !QDELETED(target) && get_dist(soldier, target) > 1)
		LAZYSET(soldier.given_up, REF(target), world.time + BREACH_LOOK)
	return ..()

/mob/living
	/// The attack on the fortress this is part of.
	var/tmp/datum/fortress_siege/in_siege
	/// Whom it could not get at, by reference = until when it leaves them be.
	var/tmp/list/given_up

/// TRUE for somebody this soldier just tried to get at in vain, who is not right beside them.
/mob/living/proc/has_given_up(mob/living/target)
	return given_up && given_up[REF(target)] > world.time && get_dist(src, target) > 1

#undef BREACH_PLANKS
#undef BREACH_EARTH
#undef BREACH_GATE
#undef BREACH_WALL
#undef BREACH_LOOK
#undef BREACH_SPAN
#undef BREACH_WAIT

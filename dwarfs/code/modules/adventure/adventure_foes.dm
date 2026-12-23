// How the foes of a place wait for the party (Adventure Mode).
//
// A foe with a post stands on it and looks the way it was told until somebody comes near
// enough. Then it fights, wakes the others round it, and goes back to its post when it has
// lost everybody. The dead of a ruin stand where they fell, goblins sit by their fire or
// lie in wait beside a road.

/// How far a fight that breaks out wakes the others.
#define POST_NOISE 9

/mob/living
	/// It hides beside a road, and those who don't look closely miss it.
	var/lurking = FALSE

/// Hides behind the tree or wagon it stands at, which then covers it, or comes out.
/mob/living/proc/lurk(hides)
	lurking = hides
	layer = hides ? BELOW_OBJ_LAYER : initial(layer)

// ---- walking there ------------------------------------------------------------------

/mob/living/simple_animal/hostile
	/// On its way somewhere by itself (walk_over()).
	var/on_the_way = FALSE

/// Walks to goal, or as near as it gets, until there is somebody to fight.
/mob/living/simple_animal/hostile/proc/walk_over(turf/goal)
	set waitfor = FALSE
	if(on_the_way || !goal)
		return
	on_the_way = TRUE
	var/list/way = siege_find_way(src, goal)
	if(islist(way))
		if(!length(way) || way[length(way)][1] != goal)
			way += list(list(goal, 0))
		var/waited = 0
		while(length(way) && !QDELETED(src) && stat != DEAD && !target && !client)
			var/turf/next = way[1][1]
			Move(next, get_dir(src, next))
			if(loc == next)
				way.Cut(1, 2)
				waited = 0
			else if(++waited > 3)
				break
			sleep(move_to_delay + (waited ? 5 : 1))
	on_the_way = FALSE

// ---- the dead -----------------------------------------------------------------------

/mob/living/simple_animal/hostile/undead
	/// Where it stands until somebody comes, and the way it looks there.
	var/turf/post
	var/post_dir = SOUTH
	/// How near they get before it moves.
	var/post_sight = 5
	/// It has noticed nobody yet.
	var/waiting = FALSE

/// It fell here, and here it stands.
/mob/living/simple_animal/hostile/undead/proc/stand_at(turf/T, direction)
	post = T
	post_dir = direction
	wander = FALSE
	waiting = TRUE
	setDir(direction)

/mob/living/simple_animal/hostile/undead/ListTargets()
	. = ..()
	if(!waiting)
		return
	for(var/atom/thing as anything in .)
		if(get_dist(src, thing) > post_sight)
			. -= thing

/mob/living/simple_animal/hostile/undead/Aggro()
	. = ..()
	if(!waiting)
		return
	waiting = FALSE
	lurk(FALSE)
	for(var/mob/living/simple_animal/hostile/undead/other in range(POST_NOISE, src))
		if(other.waiting && other.stat != DEAD)
			other.come_to(get_turf(target))

/// It heard a fight at T and goes there.
/mob/living/simple_animal/hostile/undead/proc/come_to(turf/T)
	waiting = FALSE
	lurk(FALSE)
	if(AIStatus == AI_IDLE)
		toggle_ai(AI_ON)
	walk_over(T)

/mob/living/simple_animal/hostile/undead/handle_automated_movement()
	. = ..()
	if(!post || target || on_the_way || client || !isturf(loc))
		return
	if(loc != post)
		walk_over(post)
		return
	setDir(post_dir)
	waiting = TRUE

// ---- goblins ------------------------------------------------------------------------

/// A goblin at home, or waiting beside a road.
/datum/ai_controller/goblin/home
	planning_subtrees = list(/datum/ai_planning_subtree/goblin_post, /datum/ai_planning_subtree/goblin_tree)
	var/turf/post
	var/post_dir
	/// Hidden, it lets people come this near before it jumps out. 0: it isn't.
	var/hidden = 0

/datum/ai_controller/goblin/home/proc/stand_at(turf/T, direction, _hidden = 0)
	post = T
	post_dir = direction
	hidden = _hidden
	var/mob/living/goblin = pawn
	goblin.lurk(!!hidden)
	blackboard[BB_GOBLIN_DESTINATION_REACHED] = TRUE

/// One of the band has seen somebody, or was hit: all of them come out at once.
/datum/ai_controller/goblin/home/proc/jump_out()
	if(!hidden)
		return
	hidden = 0
	var/mob/living/goblin = pawn
	goblin.lurk(FALSE)
	goblin.visible_message(span_danger("[goblin] jumps out!"))
	for(var/mob/living/carbon/human/other in range(POST_NOISE * 2, goblin))
		var/datum/ai_controller/goblin/home/controller = other.ai_controller
		if(istype(controller) && other.stat == CONSCIOUS)
			controller.jump_out()

/datum/ai_controller/goblin/home/retaliate(mob/living/L)
	jump_out()
	return ..()

/// Somebody this goblin would fight, near enough to be seen from where it is.
/datum/ai_controller/goblin/home/proc/sees_somebody()
	var/mob/living/goblin = pawn
	for(var/mob/living/other in view(hidden || 15, goblin))
		if(other != goblin && !other.stat && !(ally_faction in other.faction) && same_storey(goblin, other))
			return other

/// Keeps a goblin on its post while there is nobody to fight.
/datum/ai_planning_subtree/goblin_post/SelectBehaviors(datum/ai_controller/goblin/home/controller, delta_time)
	var/mob/living/goblin = controller.pawn
	if(!controller.post || SHOULD_RESIST(goblin) || IS_DEAD_OR_INCAP(goblin))
		return
	if(controller.sees_somebody())
		controller.jump_out()
		return // the fight is up to goblin_tree
	if(goblin.loc == controller.post)
		goblin.setDir(controller.post_dir)
	else
		controller.queue_behavior(/datum/ai_behavior/goblin_take_post, controller.post)
	return SUBTREE_RETURN_FINISH_PLANNING

/datum/ai_behavior/goblin_take_post
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM
	required_distance = 0
	action_cooldown = 0.5 SECONDS

/datum/ai_behavior/goblin_take_post/setup(datum/ai_controller/controller, turf/post)
	. = ..()
	controller.current_movement_target = post

/datum/ai_behavior/goblin_take_post/perform(delta_time, datum/ai_controller/goblin/home/controller, turf/post)
	. = ..()
	var/mob/living/goblin = controller.pawn
	if(goblin.loc == post)
		finish_action(controller, TRUE)
	else if(controller.sees_somebody())
		finish_action(controller, FALSE)

#undef POST_NOISE

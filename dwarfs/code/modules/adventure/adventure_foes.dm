// How the foes of a place wait for the party (Adventure Mode).
//
// A foe with a post stands on it and looks the way it was told until somebody comes near
// enough. Then it fights, wakes the others round it, and goes back to its post when it has
// lost everybody. The dead of a ruin stand where they fell, goblins sit by their fire or
// lie in wait beside a road. Goblins at home don't just stand there: a spot says what is
// done at it, or names the places somebody goes to in turn (keep_post()).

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
			var/wait = move_to_delay + 1
			if(get_dist(src, next) > 1)
				step_nearer(next, 0, wait) // somebody swapped places with it
			else
				Move(next, get_dir(src, next), DELAY_TO_GLIDE_SIZE(wait))
			if(loc == next)
				way.Cut(1, 2)
				waited = 0
			else if(++waited > 3)
				break
			sleep(waited ? wait + 4 : wait)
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
	GLOB.adventure?.stir_dead(get_turf(src), POST_NOISE)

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
	/// How far it looks out for people otherwise.
	var/sight = 15
	/// What it does at its post: a movement or a kind of work of the limbs (limb_jobs.dm).
	var/act
	var/next_act = 0
	/// The spots it goes to in turn, which of them it is at, and when it moves on.
	var/list/round
	var/station = 1
	var/next_station = 0

/datum/ai_controller/goblin/home/proc/stand_at(turf/T, direction, _hidden = 0)
	post = T
	post_dir = direction
	hidden = _hidden
	var/mob/living/goblin = pawn
	goblin.lurk(!!hidden)
	blackboard[BB_GOBLIN_DESTINATION_REACHED] = TRUE

/// Says what it does while it waits: an act, or "round" and what spots it goes round.
/datum/ai_controller/goblin/home/proc/keep_busy(what)
	if(findtext(what, "round ") != 1)
		act = what
		return
	round = GLOB.fortress.adventure_place["plan"]?["spots"]?[what]
	if(length(round))
		take_station(1)

/datum/ai_controller/goblin/home/proc/take_station(number)
	var/list/spot = round[number]
	station = number
	post = GLOB.adventure.at(spot[1], spot[2])
	post_dir = spot[3]
	act = length(spot) > 3 ? spot[4] : null
	// Whoever only looks round walks on sooner.
	next_station = world.time + (act ? rand(30, 50) : rand(12, 18)) SECONDS

/// Nobody is about: it does what it does here, sitting down if there is a seat, or walks back.
/datum/ai_controller/goblin/home/proc/keep_post()
	var/mob/living/carbon/human/goblin = pawn
	if(!post)
		return
	if(goblin.loc != post)
		goblin.buckled?.unbuckle_mob(goblin)
		queue_behavior(/datum/ai_behavior/goblin_take_post, post)
		return
	if(!goblin.buckled)
		var/obj/structure/chair/seat = storey_locate_at(/obj/structure/chair, post)
		seat?.buckle_mob(goblin, TRUE)
	if(goblin.dir != post_dir)
		goblin.setDir(post_dir)
	if(length(round) > 1 && world.time > next_station)
		take_station(station % length(round) + 1)
		return
	if(!act || world.time < next_act || !istype(goblin))
		return
	next_act = world.time + rand(6, 11) SECONDS
	var/static/list/work = list("hammer", "butcher", "pray", "stir", "write", "treat")
	if(act in work)
		goblin.limb_work_for(act, rand(4, 6) SECONDS)
	else
		goblin.limb_act(act == "by the fire" ? pick("eat", "eat", "talk", "laugh", "warm hands", "scratch", "drink") : act)
	if(act == "hammer")
		playsound(goblin, 'dwarfs/sounds/tools/anvil/anvil_hit.ogg', 25, TRUE)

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
	var/list/enemies = blackboard[BB_GOBLIN_ENEMIES]
	enemies[L] = 100

/// Fights whom it sees (adventure_fight.dm), and keeps to its post while there is nobody.
/datum/ai_planning_subtree/goblin_post/SelectBehaviors(datum/ai_controller/goblin/home/controller, delta_time)
	var/mob/living/goblin = controller.pawn
	if(SHOULD_RESIST(goblin) || IS_DEAD_OR_INCAP(goblin))
		return
	if(controller.fight())
		return SUBTREE_RETURN_FINISH_PLANNING
	if(!controller.post)
		return
	controller.keep_post()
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
	else if(length(controller.seen()))
		finish_action(controller, FALSE)

#undef POST_NOISE

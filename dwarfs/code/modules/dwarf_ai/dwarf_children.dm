// Dwarf AI: a child's day (fortress/children.dm).
//
// Danger, hurt, thirst, hunger and the burrow come first, as for everybody (dwarf_ai.dm). Then a
// child sleeps when it is tired, plays, runs back to its mother or father when they have
// gone far, goes along to a lesson in a guildhall, and in between carries things about, tidies up and picks ripe crops.

#define BB_CHILD_PLAY_UNTIL "dwarf_child_play_until"
#define BB_CHILD_PLAY_NEXT "dwarf_child_play_next"
#define CHILD_PLAY_TIME (12 SECONDS)
#define CHILD_PLAY_REST (2 MINUTES)
/// How far a child looks for somebody to play with.
#define CHILD_PLAY_SIGHT 14
/// How far from its parents a child strays.
#define CHILD_STRAYS 9
/// How much closer two children grow by playing.
#define CHILD_PLAY_BOND 2

/// What children play. "acts" are limb movements (core/docs/limbs.md).
/proc/child_games()
	var/static/list/games = list(
		list("text" = "plays at being a miner", "acts" = list("jump", "look down", "pick up", "show", "laugh")),
		list("text" = "plays at being a goblin", "acts" = list("howl", "hands up", "jump", "laugh")),
		list("text" = "plays at being the mayor", "acts" = list("point", "order", "bow", "laugh")),
		list("text" = "hops from stone to stone", "acts" = list("jump", "jump", "look down", "jump", "clap")),
		list("text" = "plays at slaying a dragon", "acts" = list("jump", "shout", "rally", "clap")),
	)
	return games

/// Chooses what child H does next.
/proc/dwarf_ai_child(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(world.time < controller.blackboard[BB_CHILD_PLAY_UNTIL])
		return
	if(world.time >= H.next_care && dwarf_ai_seek_care(H, controller))
		return
	if(dwarf_ai_sleep(H, controller))
		return
	if(dwarf_ai_in_hall(H, controller) || dwarf_ai_go_to_hall(H, controller))
		return
	if(world.time >= controller.blackboard[BB_CHILD_PLAY_NEXT])
		controller.blackboard[BB_CHILD_PLAY_NEXT] = world.time + CHILD_PLAY_REST
		var/mob/living/carbon/human/friend = dwarf_ai_playmate(H, controller)
		if(friend)
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/play_with, friend)
		else
			children_play(H)
		return
	var/mob/living/carbon/human/parent = dwarf_ai_child_parent(H)
	if(parent && get_dist(H, parent) > CHILD_STRAYS && !controller.has_failed(parent))
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/follow_parent, parent)
		return
	if(dwarf_ai_work(H, controller))
		return
	if(prob(40))
		dwarf_ai_wander(H)

/// The nearest child H could play with, or null.
/proc/dwarf_ai_playmate(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/mob/living/carbon/human)
	var/best = CHILD_PLAY_SIGHT + 1
	for(var/mob/living/carbon/human/other as anything in GLOB.dwarf_list)
		if(other == H || !child_may_play(other) || other.z != H.z || !same_storey(H, other) || controller.has_failed(other))
			continue
		if(GLOB.fortress && !GLOB.fortress.burrow_allows_tile(H, get_turf(other), storey_of(other)))
			continue
		var/distance = get_dist(H, other)
		if(distance < best)
			best = distance
			. = other

/// TRUE for a child that is up, whole and free to play.
/proc/child_may_play(mob/living/carbon/human/H)
	return !QDELETED(H) && H.is_child() && H.stat == CONSCIOUS && isturf(H.loc) && !H.buckled && !H.pulledby && H.body_position != LYING_DOWN && H.health >= H.maxHealth * 0.6

/// The parent of child H that is nearest on its level, or null.
/proc/dwarf_ai_child_parent(mob/living/carbon/human/H)
	RETURN_TYPE(/mob/living/carbon/human)
	for(var/name in GLOB.fortress.parents_of(H.real_name))
		var/mob/living/carbon/human/parent = GLOB.fortress.dwarf_named(name)
		if(!parent || parent.z != H.z || !isturf(parent.loc))
			continue
		// Nobody runs after a parent into a fight.
		if(GLOB.fortress.squad_of(parent) && dwarf_ai_on_duty(parent))
			continue
		if(!. || get_dist(H, parent) < get_dist(H, .))
			. = parent

/// Child H plays, with friend if there is one.
/proc/children_play(mob/living/carbon/human/H, mob/living/carbon/human/friend)
	if(!child_may_play(H) || (friend && !child_may_play(friend)))
		return FALSE
	var/list/game = pick(child_games())
	if(friend)
		H.face_atom(friend)
		friend.face_atom(H)
		H.visible_message(span_notice("[H] [game["text"]] with [friend]."))
		GLOB.fortress.add_bond(H.real_name, friend.real_name, CHILD_PLAY_BOND)
	else
		H.visible_message(span_notice("[H] [game["text"]]."))
	for(var/mob/living/carbon/human/child in list(H, friend))
		child.limbs_perform(game["acts"], CHILD_PLAY_TIME)
		var/mob/living/carbon/human/other = child == H ? friend : H
		SEND_SIGNAL(child, COMSIG_ADD_MOOD_EVENT, "child_played", /datum/mood_event/child_played, null, null, other?.real_name)
		var/datum/ai_controller/controller = child.ai_controller
		if(controller)
			controller.blackboard[BB_CHILD_PLAY_UNTIL] = world.time + CHILD_PLAY_TIME
			controller.blackboard[BB_CHILD_PLAY_NEXT] = world.time + CHILD_PLAY_TIME + CHILD_PLAY_REST
	return TRUE

/// TRUE while H is at play.
/mob/living/carbon/human/proc/child_playing()
	return is_child() && ai_controller && world.time < ai_controller.blackboard[BB_CHILD_PLAY_UNTIL]

/datum/ai_behavior/dwarf_need/play_with/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/friend)
	return child_may_play(friend) && same_storey(H, friend)

/datum/ai_behavior/dwarf_need/play_with/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/friend)
	return children_play(H, friend)

/datum/ai_behavior/dwarf_need/follow_parent/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/parent)
	return parent.stat != DEAD && isturf(parent.loc)

/datum/ai_behavior/dwarf_need/follow_parent/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/parent)
	return TRUE

#undef BB_CHILD_PLAY_UNTIL
#undef BB_CHILD_PLAY_NEXT
#undef CHILD_PLAY_TIME
#undef CHILD_PLAY_REST
#undef CHILD_PLAY_SIGHT
#undef CHILD_STRAYS
#undef CHILD_PLAY_BOND

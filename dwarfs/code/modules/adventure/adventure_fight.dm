// How a fight goes when a party meets its foes (Adventure Mode).
//
// Everybody picks somebody of their own: the nearest who isn't being fought by others
// already (pick_foe()). They go for a tile of their own beside them, the one that is the
// shortest walk away, with a gap between them when there is room (take_side()). So a fight
// spreads out, and nobody waits in a line behind somebody else's back unless the way is too
// narrow for two. Whoever has no room next to their foe takes on somebody they can reach.
//
// A companion who is badly hurt calls out and falls back behind the others, and whoever was
// after them becomes the first one the others go for.
//
// It is the same for companions, guards, goblins, kobolds, trolls and the dead. A player goes
// for whom they like; the others see who is after the player, and whether they are hurt.

/// Somebody already fought by one of us looks this many tiles further away.
#define FIGHT_CROWD 3
/// Whoever one is after already looks this much nearer.
#define FIGHT_STICKY 2
/// Whoever is after a badly hurt friend looks this much nearer.
#define FIGHT_COVER 6
/// A tile next to a friend's looks this much further.
#define FIGHT_ELBOWS 1.5
/// Below this share of health somebody is badly hurt.
#define FIGHT_HURT 0.35
/// Who fights whom is forgotten when it wasn't renewed for this long.
#define FIGHT_MEMORY (6 SECONDS)
/// How often somebody in a fight looks who suits them best.
#define FIGHT_LOOK (2 SECONDS)
/// This near to their foe they choose the tile to strike from.
#define FIGHT_NEAR 6
/// How far behind the others the hurt go.
#define FIGHT_REAR 5

/// Somebody in a fight: whom they are after, and from where.
/datum/adventure_duel
	var/datum/weakref/whom
	/// The tile they strike from, and the tiles left to walk there. No tile: still too far away.
	var/turf/side
	var/list/way
	/// There is no room for them next to whom they are after.
	var/waits = FALSE
	/// When they chose whom they are after, when they chose the tile and when they last looked.
	var/chosen = 0
	var/side_chosen = 0
	var/renewed = 0
	/// Where they stood last, and since when.
	var/turf/stood
	var/stood_since = 0

/datum/adventure_state
	/// WEAKREF of somebody fighting = their duel.
	var/list/engaged = list()

/// TRUE when these two fight on the same side here.
/datum/adventure_state/proc/same_side(mob/living/one, mob/living/other)
	if(town && (town.is_aggressor(one) != town.is_aggressor(other)))
		return FALSE
	return !one.adventure_foe == !other.adventure_foe

/proc/adventure_badly_hurt(mob/living/L)
	return L.stat != DEAD && L.health < L.maxHealth * FIGHT_HURT

/// Who fights whom now: list(somebody fighting = whom).
/datum/adventure_state/proc/duels()
	. = list()
	for(var/datum/weakref/ref as anything in engaged.Copy())
		var/datum/adventure_duel/duel = engaged[ref]
		var/mob/living/fighter = ref.resolve()
		var/mob/living/whom = duel.whom?.resolve()
		if(!fighter || !whom || fighter.stat == DEAD || whom.stat == DEAD || world.time > duel.renewed + FIGHT_MEMORY)
			engaged -= ref
			continue
		.[fighter] = whom

/// Notes that fighter is after whom, and returns their duel.
/datum/adventure_state/proc/engage(mob/living/fighter, mob/living/whom)
	RETURN_TYPE(/datum/adventure_duel)
	var/datum/weakref/ref = WEAKREF(fighter)
	var/datum/adventure_duel/duel = engaged[ref]
	if(duel?.whom != WEAKREF(whom))
		duel = new
		duel.whom = WEAKREF(whom)
		duel.chosen = world.time
		engaged[ref] = duel
	duel.renewed = world.time
	if(fighter.adventure_foe)
		note_alarm()
	return duel

/// The one of choices fighter goes for, or null.
/datum/adventure_state/proc/pick_foe(mob/living/fighter, list/choices)
	RETURN_TYPE(/mob/living)
	var/list/duels = duels()
	var/list/crowd = list()
	var/list/after_hurt = list()
	for(var/mob/living/other as anything in duels)
		var/mob/living/whom = duels[other]
		if(other == fighter)
			continue
		if(same_side(other, fighter))
			crowd[whom]++
		else if(whom != fighter && adventure_badly_hurt(whom))
			after_hurt[other] = TRUE
	var/datum/adventure_duel/own = engaged[WEAKREF(fighter)]
	var/waits = own?.waits
	var/least = INFINITY
	for(var/mob/living/choice in choices)
		var/score = get_dist(fighter, choice) + crowd[choice] * FIGHT_CROWD
		if(choice == duels[fighter])
			score += waits ? FIGHT_CROWD * 2 : -FIGHT_STICKY
		if(after_hurt[choice])
			score -= FIGHT_COVER
		if(score < least)
			least = score
			. = choice
	if(.)
		var/datum/adventure_duel/duel = engage(fighter, .)
		duel.chosen = world.time

/// TRUE when fighter should look again who suits them best.
/datum/adventure_state/proc/looks_again(mob/living/fighter)
	var/datum/adventure_duel/duel = engaged[WEAKREF(fighter)]
	return !duel || world.time > duel.chosen + FIGHT_LOOK

/// Finds the tile fighter strikes whom from: free, not taken by a friend, the shortest walk
/// away. Where they stand when they are next to them already.
/datum/adventure_state/proc/take_side(mob/living/fighter, mob/living/whom)
	RETURN_TYPE(/datum/adventure_duel)
	var/datum/adventure_duel/duel = engage(fighter, whom)
	. = duel
	if(duel.stood != fighter.loc)
		duel.stood = fighter.loc
		duel.stood_since = world.time
	var/turf/middle = get_turf(whom)
	var/list/taken = list()
	for(var/mob/living/other as anything in duels())
		if(other != fighter && same_side(other, fighter))
			var/datum/adventure_duel/theirs = engaged[WEAKREF(other)]
			if(theirs.side)
				taken += theirs.side
	if(fighter.loc != middle && !(fighter.loc in taken) && middle.Adjacent(fighter))
		duel.side = fighter.loc
		duel.way = null
		duel.waits = FALSE
		return
	if(get_dist(fighter, middle) > FIGHT_NEAR)
		duel.side = null
		duel.way = null
		duel.waits = FALSE
		return
	var/age = world.time - duel.side_chosen
	if(duel.side && !(duel.side in taken))
		var/held_up = fighter.loc != duel.side && world.time > duel.stood_since + 1 SECONDS
		if(get_dist(duel.side, middle) == 1 ? (!held_up || age < 1 SECONDS) : age < 1 SECONDS)
			return
	duel.side_chosen = world.time
	duel.side = null
	duel.way = null
	// Outwards from the fighter, until every tile left is a longer walk than the best one.
	var/list/walked = list()
	walked[fighter.loc] = 0
	var/list/came_from = list()
	var/list/queue = list(fighter.loc)
	var/list/best = list(null, null, null)
	var/list/least = list(INFINITY, INFINITY, INFINITY)
	var/index = 1
	while(index <= length(queue))
		var/turf/cur = queue[index++]
		var/steps = walked[cur]
		if(steps >= least[1])
			break
		var/ring = get_dist(cur, middle)
		if(ring >= 1 && ring <= 3 && !(cur in taken) && (ring > 1 || middle.Adjacent(cur)))
			var/score = steps
			for(var/turf/other as anything in taken)
				if(get_dist(other, cur) <= 1)
					score += FIGHT_ELBOWS
			if(score < least[ring])
				least[ring] = score
				best[ring] = cur
		for(var/direction in GLOB.cardinals)
			var/turf/next = get_step(cur, direction)
			if(!next || !isnull(walked[next]) || get_dist(next, middle) > FIGHT_NEAR)
				continue
			if(!dwarf_ai_can_step(fighter, cur, next, storey_of(fighter)) || !free_ground(next, fighter))
				continue
			walked[next] = steps + 1
			came_from[next] = cur
			queue += next
	duel.side = best[1] || best[2] || best[3] // with no room next to them, behind those who are
	duel.waits = duel.side && !best[1]
	if(!duel.side)
		return
	duel.way = list()
	for(var/turf/T = duel.side, T != fighter.loc, T = came_from[T])
		duel.way.Insert(1, T)

/// TRUE when fighter can stand on T, and nobody else does.
/datum/adventure_state/proc/free_ground(turf/T, mob/living/fighter)
	if(istype(T, /turf/open/water) || islava(T))
		return FALSE
	for(var/mob/living/other in storey_contents(T, fighter))
		if(other != fighter && other.density && same_storey(other, fighter))
			return FALSE
	return TRUE

/// Sends somebody run by an AI controller to their own side of whom they fight.
/datum/adventure_state/proc/close_in(datum/ai_controller/controller, mob/living/whom)
	if(QDELETED(whom)) // the blow just struck finished them
		return
	var/datum/adventure_duel/duel = take_side(controller.pawn, whom)
	controller.current_movement_target = duel.side || whom
	if(length(duel.way) && controller.ai_movement.moving_controllers[controller] != duel.side)
		controller.ai_movement.start_moving_towards(controller, duel.side)
		controller.movement_path = duel.way.Copy()

// ---- companions and guards ----------------------------------------------------------------

/// What threatens H and suits them best, of all they see. Those they can't get to come last.
/datum/adventure_state/proc/threat_to(mob/living/carbon/human/H, range, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/mob/living)
	var/list/threats = dwarf_ai_threats(H, range)
	if(H.adventure_role && town)
		threats |= town.aggressors_near(H, range)
	var/list/within_reach = list()
	for(var/mob/living/threat as anything in threats)
		if(!controller.has_failed(threat))
			within_reach += threat
	return pick_foe(H, length(within_reach) ? within_reach : threats)

/// Fights without a squad's orders, from a side of their own.
/datum/ai_behavior/dwarf_fight/adventurer
	required_distance = 0

/datum/ai_behavior/dwarf_fight/adventurer/may_fight(mob/living/carbon/human/H)
	return !adventure_badly_hurt(H)

/// Archers of the party and of a town don't shoot through their own people.
/datum/ai_behavior/dwarf_fight/adventurer/may_shoot(mob/living/carbon/human/H, mob/living/target)
	for(var/turf/T as anything in get_line(H, target))
		for(var/mob/living/carbon/human/other in storey_contents(T, H))
			if(other != H && other != target && other.stat != DEAD && (other.adventurer || other.adventure_role))
				return FALSE
	return TRUE

/datum/ai_behavior/dwarf_fight/adventurer/perform(delta_time, datum/ai_controller/dwarf/controller, mob/living/target)
	. = ..()
	var/datum/adventure_state/A = GLOB.adventure
	if(!A || !(src in controller.current_behaviors))
		return
	var/mob/living/carbon/human/H = controller.pawn
	if(A.looks_again(H) && A.threat_to(H, 10, controller) != target)
		finish_action(controller, TRUE)
		return
	A.close_in(controller, target)

/// The ground behind H's friends, seen from threat, that H can walk to. Null when H has
/// nobody left.
/datum/adventure_state/proc/rear_of(mob/living/carbon/human/H, mob/living/threat)
	RETURN_TYPE(/turf)
	var/x = 0
	var/y = 0
	var/friends = 0
	for(var/mob/living/carbon/human/friend as anything in living_members() | companions)
		if(friend != H && friend.stat == CONSCIOUS && friend.z == H.z && get_dist(friend, H) <= 12 && !adventure_badly_hurt(friend))
			x += friend.x
			y += friend.y
			friends++
	if(!friends)
		return null
	x /= friends
	y /= friends
	var/away = max(sqrt((x - threat.x) ** 2 + (y - threat.y) ** 2), 1)
	x += (x - threat.x) / away * FIGHT_REAR
	y += (y - threat.y) / away * FIGHT_REAR
	var/least = INFINITY
	var/list/seen = list()
	seen[H.loc] = TRUE
	var/list/queue = list(H.loc)
	var/index = 1
	while(index <= length(queue))
		var/turf/cur = queue[index++]
		var/score = (cur.x - x) ** 2 + (cur.y - y) ** 2
		if(score < least)
			least = score
			. = cur
		for(var/direction in GLOB.cardinals)
			var/turf/next = get_step(cur, direction)
			if(!next || seen[next] || get_dist(next, H) > 10)
				continue
			seen[next] = TRUE
			if(dwarf_ai_can_step(H, cur, next, storey_of(H)) && free_ground(next, H))
				queue += next

/// H is badly hurt: they say so once and get behind the others, who go for whoever is after
/// them (pick_foe()). FALSE when they are on their own, there already, or caught.
/datum/adventure_state/proc/fall_back(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/threat)
	engaged -= WEAKREF(H)
	var/turf/rear = rear_of(H, threat)
	if(!rear)
		return FALSE
	if(!controller.blackboard["adventure_hurt"])
		controller.blackboard["adventure_hurt"] = TRUE
		H.say(H.adventure_charge ? pick("They're coming! Don't let them near me!", "I'm staying behind you!", "Keep them off me!") : pick("I'm hurt. Hold them off!", "I can't take much more. Cover me!", "I'm bleeding badly. Keep them away!"))
	if(get_dist(H, rear) <= 1)
		H.face_atom(threat)
		return get_dist(H, threat) > 1
	controller.queue_behavior(/datum/ai_behavior/adventure_fall_back, rear, threat)
	return TRUE

/// Walks behind the others, and strikes back at whoever catches them on the way.
/datum/ai_behavior/adventure_fall_back
	behavior_flags = AI_BEHAVIOR_REQUIRE_MOVEMENT | AI_BEHAVIOR_MOVE_AND_PERFORM
	required_distance = 0
	action_cooldown = 0.5 SECONDS

/datum/ai_behavior/adventure_fall_back/setup(datum/ai_controller/controller, turf/rear, mob/living/threat)
	. = ..()
	controller.current_movement_target = rear

/datum/ai_behavior/adventure_fall_back/perform(delta_time, datum/ai_controller/dwarf/controller, turf/rear, mob/living/threat)
	. = ..()
	var/mob/living/carbon/human/H = controller.pawn
	if(H.loc == rear || QDELETED(threat) || threat.stat != CONSCIOUS)
		finish_action(controller, TRUE)
	else if(get_dist(H, threat) <= 1 && same_storey(H, threat))
		dwarf_ai_strike(H, threat)

/datum/ai_behavior/adventure_fall_back/finish_action(datum/ai_controller/controller, succeeded)
	var/mob/living/carbon/human/H = controller.pawn
	if(istype(H))
		H.a_intent = INTENT_HELP
	return ..()

// ---- goblins ----------------------------------------------------------------------------

/datum/ai_behavior/goblin_attack_mob/home
	required_distance = 0

/datum/ai_behavior/goblin_attack_mob/home/perform(delta_time, datum/ai_controller/goblin/home/controller, ...)
	var/datum/adventure_state/A = GLOB.adventure
	if(A?.looks_again(controller.pawn) && !controller.choose_foe())
		var/mob/living/lost = controller.blackboard[BB_GOBLIN_ATTACK_TARGET]
		if(lost?.unnoticed_by(controller.pawn))
			controller.blackboard[BB_GOBLIN_ATTACK_TARGET] = null
			finish_action(controller, FALSE)
			return
	. = ..()
	var/mob/living/target = controller.blackboard[BB_GOBLIN_ATTACK_TARGET]
	if(A && target && (src in controller.current_behaviors))
		A.close_in(controller, target)

/// Everybody this goblin would fight and can see.
/datum/ai_controller/goblin/home/proc/seen()
	. = list()
	var/mob/living/goblin = pawn
	var/list/enemies = blackboard[BB_GOBLIN_ENEMIES]
	for(var/mob/living/other in view(hidden || sight, goblin))
		if(other != goblin && !other.stat && (enemies[other] || !(ally_faction in other.faction)) && same_storey(goblin, other) && !other.unnoticed_by(goblin))
			. += other

/// Sets its mind on the one that suits it best. Returns FALSE when it sees nobody.
/datum/ai_controller/goblin/home/proc/choose_foe()
	var/list/seen = seen()
	if(!length(seen))
		return FALSE
	blackboard[BB_GOBLIN_ATTACK_TARGET] = GLOB.adventure ? GLOB.adventure.pick_foe(pawn, seen) : seen[1]
	return TRUE

/datum/ai_controller/goblin/home/proc/fight()
	if(!choose_foe())
		return FALSE
	var/mob/living/goblin = pawn
	goblin.buckled?.unbuckle_mob(goblin)
	jump_out()
	if(prob(50))
		queue_behavior(/datum/ai_behavior/battle_screech/goblin)
	queue_behavior(/datum/ai_behavior/goblin_attack_mob/home)
	return TRUE

// ---- kobolds, trolls and the dead ----------------------------------------------------------

/mob/living/simple_animal/hostile
	/// It is closing in on its target from a side of its own (come_at()).
	var/coming = FALSE

/// TRUE for a foe of a place that fights as one of a band. A megabeast doesn't.
/mob/living/simple_animal/hostile/proc/fights_in_band()
	return adventure_foe && adventure_foe != "beast" && GLOB.adventure

/// Closes in on whoever it is after, and stays with them while they move.
/mob/living/simple_animal/hostile/proc/come_at()
	set waitfor = FALSE
	if(coming)
		return
	coming = TRUE
	stop_walking()
	while(!QDELETED(src) && stat != DEAD && !client && AIStatus != AI_OFF && isturf(loc) && isliving(target) && fights_in_band())
		var/mob/living/prey = target
		if(prey.stat > stat_attack || prey.z != z || get_dist(src, prey) > aggro_vision_range + 4)
			break
		var/datum/adventure_state/A = GLOB.adventure
		if(A.looks_again(src))
			var/list/others = list()
			for(var/mob/living/other in ListTargets())
				if(CanAttack(other))
					others += other
			var/mob/living/better = A.pick_foe(src, others)
			if(better && better != prey)
				GiveTarget(better)
				continue
		var/datum/adventure_duel/duel = A.take_side(src, prey)
		var/wait = max(move_to_delay, 1)
		if(!duel.side)
			step_nearer(prey, 1, wait)
		else if(loc == duel.side)
			face_atom(prey)
		else
			var/turf/next = length(duel.way) ? duel.way[1] : null
			if(next && get_dist(src, next) == 1)
				Move(next, get_dir(src, next), DELAY_TO_GLIDE_SIZE(wait))
				if(loc == next)
					duel.way.Cut(1, 2)
			else
				step_nearer(duel.side, 0, wait)
		sleep(wait)
	coming = FALSE

#undef FIGHT_CROWD
#undef FIGHT_STICKY
#undef FIGHT_COVER
#undef FIGHT_ELBOWS
#undef FIGHT_HURT
#undef FIGHT_MEMORY
#undef FIGHT_LOOK
#undef FIGHT_NEAR
#undef FIGHT_REAR

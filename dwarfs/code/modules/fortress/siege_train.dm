// What an army brings along to open a fortress that is shut, and the soldiers who work it.
//
// How much comes depends on how great the fortress is and on the season (siege_train()). Every piece has a crew of its
// own, /datum/siege_crew:
//
// - ram: up to four push the battering ram to the walls, gates and raised bridges in the way, and swing it;
// - catapult: two roll the field catapult to where it reaches the fortress, and throw at its siege
//   engines, at what bars the way and at the defenders they see;
// - carriers: they carry planks and earth, and bridge or fill the moat in the way.
//
// What is in the way is worked out in siege_breach.dm, the engines are in mechanisms/field_engines.dm. Somebody in a
// crew leaves fighting to the others until an enemy is beside them. Soldiers near by take the place of the
// fallen. An engine without a crew stands where it is, for whoever gets to it. When there is nothing for
// a crew to do, it fights like everybody else.

/// How near an enemy has to be for a crew to leave its work.
#define CREW_FOE 2
/// How far soldiers look for a crew that lacks somebody.
#define CREW_HELP 8
/// A crew that is still at one thing after this long is taken to be stuck.
#define CREW_STUCK (2 MINUTES)
/// How far off the way in an engine stops when nothing bars it.
#define CREW_FAR_ENOUGH 6
/// How far the ram keeps from water that is being bridged, and those without a load.
#define CREW_ROOM 4
/// How far a catapult keeps from what bars the way.
#define CATAPULT_KEEPS_OFF 10
/// How far soldiers see a target for the catapult.
#define CATAPULT_SEES 12
#define CATAPULT_AIM_TIME (2 SECONDS)
/// Turns a catapult waits without anything to throw at.
#define CATAPULT_PATIENCE 40
/// How often a crew tries to get its engine to where it is wanted before it leaves it.
#define ENGINE_TRIES 4

// ---- what comes ------------------------------------------------------------------------------------------

/// What an army of race ("goblin", "human", "dwarven", "elven") brings against a fortress of title: "ram", "catapults" and
/// "carriers" = how many crews. The heavy catapults only come over the dry roads of summer and autumn. Elves bring nothing.
/proc/siege_train(title, season, race)
	. = list("ram" = 0, "catapults" = 0, "carriers" = 0)
	if(race == "elven" || title < FORTRESS_TITLE_VILLAGE)
		return
	.["carriers"] = title >= FORTRESS_TITLE_CITY ? 2 : 1
	if(title >= FORTRESS_TITLE_TOWN)
		.["ram"] = 1
	// Dwarves are the better engineers.
	var/dry = season == CALENDAR_SUMMER || season == CALENDAR_AUTUMN
	if(dry && title >= (race == "dwarven" ? FORTRESS_TITLE_TOWN : FORTRESS_TITLE_CITY))
		.["catapults"] = title >= FORTRESS_TITLE_METROPOLIS ? 2 : 1

/datum/fortress_siege
	/// The crews at work, /datum/siege_crew.
	var/list/crews = list()
	/// What the defenders have been told already.
	var/list/told = list()
	/// Weak references to the engines it brought.
	var/list/engines = list()

/datum/fortress_siege/Destroy()
	disband_crews()
	for(var/mob/living/L as anything in living())
		if(L.in_siege == src)
			L.in_siege = null
	front = null
	obstacles = null
	return ..()

/datum/fortress_siege/proc/disband_crews()
	for(var/datum/siege_crew/crew as anything in crews.Copy())
		qdel(crew)

/// Brings what train (siege_train()) says to spots, with crews that maker makes: it is given a turf and returns a soldier.
/// Returns the crews' soldiers, who count as attackers.
/datum/fortress_siege/proc/bring_train(list/train, list/spots, datum/callback/maker)
	. = list()
	var/list/words = list()
	for(var/n in 1 to train["ram"] || 0)
		var/list/soldiers = make_crew(4, spots, maker)
		var/obj/structure/battering_ram/ram = new(engine_spot(spots))
		new /datum/siege_crew/engine/ram(src, soldiers, ram)
		engines += WEAKREF(ram)
		. += soldiers
		words += "a battering ram"
	for(var/n in 1 to train["catapults"] || 0)
		var/list/soldiers = make_crew(2, spots, maker)
		var/obj/structure/siege_engine/catapult/field/catapult = new(engine_spot(spots))
		catapult.stock = 14
		for(var/mob/living/L as anything in soldiers)
			L.set_level(/datum/skill/siege_engines, 6, TRUE)
		new /datum/siege_crew/engine/catapult(src, soldiers, catapult)
		engines += WEAKREF(catapult)
		. += soldiers
		if(n == 1)
			words += train["catapults"] > 1 ? "[train["catapults"]] catapults" : "a catapult"
	for(var/n in 1 to train["carriers"] || 0)
		var/list/soldiers = make_crew(3, spots, maker)
		new /datum/siege_crew/carriers(src, soldiers)
		. += soldiers
		if(n == 1)
			words += "planks to cross water with"
	if(!length(.))
		return
	for(var/mob/living/L as anything in .)
		L.in_siege = src
		attackers += WEAKREF(L)
	start_count += length(.)
	tell_dwarves(span_userdanger("They have [english_list(words)] with them!"))

/datum/fortress_siege/proc/make_crew(count, list/spots, datum/callback/maker)
	. = list()
	for(var/n in 1 to count)
		var/mob/living/carbon/human/soldier = maker.Invoke(pick(spots))
		if(!istype(soldier))
			continue
		soldier.free_hands()
		. += soldier

/// A free place among spots for an engine.
/datum/fortress_siege/proc/engine_spot(list/spots)
	for(var/turf/T as anything in shuffle(spots))
		if(!storey_floor_thing(T, 0) && !(locate(/obj/structure) in T)) // any storey: where they arrive there is only the ground
			return T
	return pick(spots)

/// Puts the weapon this soldier holds on their back, to have both hands for the work.
/mob/living/carbon/human/proc/free_hands()
	for(var/obj/item/I in held_items)
		if(I.slot_flags & ITEM_SLOT_BACK)
			if(back)
				qdel(back)
			temporarilyRemoveItemFromInventory(I)
			equip_to_slot(I, ITEM_SLOT_BACK)
		else if(back)
			qdel(I)

/// What is still there of the engines it brought, in words.
/datum/fortress_siege/proc/engines_left()
	. = list()
	for(var/datum/weakref/ref as anything in engines)
		var/obj/structure/engine = ref.resolve()
		if(!QDELETED(engine))
			. += "a [engine.name]"

/// Tells the defenders text, once in a siege for every key.
/datum/fortress_siege/proc/tell_once(key, text)
	if(told[key])
		return
	told[key] = TRUE
	tell_dwarves(text)

// ---- crews -----------------------------------------------------------------------------------------------

/mob/living
	/// The crew it is in.
	var/tmp/datum/siege_crew/siege_crew

/datum/siege_crew
	var/datum/fortress_siege/siege
	/// Weak references to the soldiers in it.
	var/list/members = list()
	var/crew_size = 2
	/// TRUE while it has nothing to do and fights like everybody else.
	var/free = FALSE
	/// When it began what it is at. 0 when it is at nothing.
	var/busy_since = 0

/datum/siege_crew/New(datum/fortress_siege/new_siege, list/soldiers)
	siege = new_siege
	siege.crews += src
	for(var/mob/living/L as anything in soldiers)
		join(L)
	START_PROCESSING(SSprocessing, src)

/datum/siege_crew/Destroy()
	STOP_PROCESSING(SSprocessing, src)
	for(var/datum/weakref/ref as anything in members)
		var/mob/living/L = ref.resolve()
		if(L?.siege_crew == src)
			L.siege_crew = null
			qdel(L.GetComponent(/datum/component/siege_march)) // its AI marches it on
	members.Cut()
	siege?.crews -= src
	siege = null
	return ..()

/datum/siege_crew/proc/join(mob/living/L)
	members |= WEAKREF(L)
	L.siege_crew = src

/// Those of the crew who can do something.
/datum/siege_crew/proc/able()
	. = list()
	for(var/datum/weakref/ref as anything in members)
		var/mob/living/L = ref.resolve()
		if(!QDELETED(L) && L.stat == CONSCIOUS && !L.client && isturf(L.loc) && !L.buckled)
			. += L

/// What the crew can still do about a way that is shut, SIEGE_MEANS_*.
/datum/siege_crew/proc/means()
	return 0

/// Where those who are to join it have to be.
/datum/siege_crew/proc/post()
	RETURN_TYPE(/atom)
	return null

/// TRUE while member keeps to the work and leaves the fighting to others.
/datum/siege_crew/proc/holds(mob/living/member)
	return !free && !siege_foe_near(member)

/// TRUE while member pushes an engine along.
/datum/siege_crew/proc/pushes(mob/living/member)
	return FALSE

/// TRUE when somebody member would fight is right there.
/proc/siege_foe_near(mob/living/member, far = CREW_FOE)
	var/datum/ai_controller/goblin/controller = member.ai_controller
	for(var/mob/living/M in range(far, member))
		if(M == member || M.stat != CONSCIOUS || !same_storey(M, member) || M.in_siege || (istype(controller) && (controller.ally_faction in M.faction)))
			continue
		if((ishuman(M) && !spared_as_child(M)) || (istype(M, /mob/living/simple_animal/hostile) && !("neutral" in M.faction)))
			return TRUE
	return FALSE

/datum/siege_crew/process(delta_time)
	if(QDELETED(siege) || siege.retreat_at)
		qdel(src)
		return
	find_help()
	var/list/soldiers = able()
	if(!length(soldiers))
		lost()
		qdel(src)
		return
	for(var/mob/living/L as anything in soldiers)
		if(holds(L))
			var/datum/ai_controller/controller = L.ai_controller
			if(LAZYLEN(controller?.current_behaviors) && (locate(/datum/ai_behavior/goblin_attack_mob) in controller.current_behaviors))
				controller.CancelActions()
	if(!busy_since || world.time > busy_since + CREW_STUCK)
		INVOKE_ASYNC(src, PROC_REF(take_turn), soldiers)

/// One piece of work. Sleeps.
/datum/siege_crew/proc/take_turn(list/soldiers)
	busy_since = world.time
	work(soldiers)
	busy_since = 0

/datum/siege_crew/proc/work(list/soldiers)
	return

/// Nobody of the crew is left.
/datum/siege_crew/proc/lost()
	return

/// A soldier near by takes the place of somebody who fell.
/datum/siege_crew/proc/find_help()
	var/atom/post = post()
	if(free || !post || length(able()) >= crew_size)
		return
	for(var/mob/living/carbon/human/H in range(CREW_HELP, post))
		if(H.in_siege == siege && !H.siege_crew && !H.client && H.ai_controller && H.stat == CONSCIOUS && same_storey(H, post) && !siege_foe_near(H))
			H.free_hands()
			join(H)
			return

/// TRUE when the crew has to stop what it is at.
/datum/siege_crew/proc/stopped()
	return QDELETED(src) || QDELETED(siege) || siege.retreat_at

// ---- getting about ------------------------------------------------------------------------------------------

/// Has L come to storey of T by itself. Returns TRUE once it is within near tiles.
/datum/siege_crew/proc/come_to(mob/living/L, turf/T, storey, near = 2)
	near = max(near, 2) // the march ends a step or two away
	var/datum/component/siege_march/march = L.GetComponent(/datum/component/siege_march)
	if(L.storey == storey && get_dist(L, T) <= near)
		qdel(march)
		return TRUE
	if(!march)
		L.AddComponent(/datum/component/siege_march, T, storey)
	else if(!march.fixed_goal || march.fixed_storey != storey || get_dist(march.fixed_goal, T) > 2)
		march.send_to(T, storey)
	return FALSE

/// One step of L towards T, around whatever is right in front and around avoid. Returns TRUE when it is there.
/datum/siege_crew/proc/step_on(mob/living/L, turf/T, pace, turf/avoid)
	if(L.loc == T)
		return TRUE
	if(L.incapacitated() || L.body_position == LYING_DOWN)
		return FALSE
	var/heading = get_dir(L, T)
	for(var/angle in list(0, 45, -45, 90, -90))
		var/turf/next = get_step(L, turn(heading, angle))
		if(!next || next == avoid || siege_step_cost(L, next, L.storey) != 1 || !siege_cuts_corner(L, next))
			continue
		L.Move(next, get_dir(L, next), DELAY_TO_GLIDE_SIZE(pace))
		if(L.loc == next)
			return next == T
	return FALSE

/// TRUE when M, who stands about, changes places with mover, of the same army, instead of being in the way.
/proc/siege_lets_by(mob/living/M, mob/living/mover)
	if(!istype(M) || !mover.in_siege || M.in_siege != mover.in_siege || M.client || mover.client || LAZYLEN(M.do_afters))
		return FALSE
	var/datum/ai_controller/controller = M.ai_controller
	if(LAZYLEN(controller?.current_behaviors) && (locate(/datum/ai_behavior/goblin_attack_mob) in controller.current_behaviors))
		return FALSE
	var/datum/component/siege_march/march = M.GetComponent(/datum/component/siege_march)
	return !march?.walking && siege_step_cost(M, mover.loc, storey_of(M)) == 1

// ---- crews of engines ------------------------------------------------------------------------------------------

/datum/siege_crew/engine
	var/obj/structure/engine
	/// Tries left to get it somewhere.
	var/tries = ENGINE_TRIES
	/// What the defenders call it.
	var/called = "engine"
	/// The soldiers who have a place at it = how far that is turned from where the engine points, and which way that was.
	var/list/stands = list()
	var/stands_for = 0
	/// TRUE while they roll it.
	var/rolling = FALSE

/datum/siege_crew/engine/New(datum/fortress_siege/new_siege, list/soldiers, obj/structure/new_engine)
	engine = new_engine
	engine.siege_crew = src
	return ..()

/datum/siege_crew/engine/Destroy()
	if(engine?.siege_crew == src)
		engine.siege_crew = null
	leave_engine()
	stands.Cut()
	engine = null
	siege?.look_again()
	return ..()

/// The engine stays behind.
/datum/siege_crew/engine/proc/leave_engine()
	return

/datum/siege_crew/engine/post()
	return QDELETED(engine) ? null : engine

/datum/siege_crew/engine/pushes(mob/living/member)
	return rolling && !QDELETED(engine) && get_dist(member, engine) <= 1

/datum/siege_crew/engine/stopped()
	return ..() || QDELETED(engine) || !isturf(engine.loc)

/datum/siege_crew/engine/process(delta_time)
	if(QDELETED(engine))
		qdel(src)
		return
	return ..()

/datum/siege_crew/engine/lost()
	engine.visible_message(span_notice("[engine] is left standing."))
	tell_dwarves(span_boldnotice("The crew of the attackers' [called] is no more. It is there for the taking."))

/// Those who have a hand on the engine.
/datum/siege_crew/engine/proc/hands()
	. = list()
	for(var/mob/living/L as anything in able())
		if(L.storey == engine.storey && get_dist(L, engine) <= 1 && !L.incapacitated() && L.body_position != LYING_DOWN && !siege_foe_near(L))
			. += L

/// Has everybody of soldiers come to the engine, or take one step to where they push it from: behind it or along its sides.
/datum/siege_crew/engine/proc/gather(list/soldiers, pace = 4)
	if(engine.dir != stands_for)
		stands_for = engine.dir
		stands.Cut()
	for(var/mob/living/L as anything in stands)
		if(!(L in soldiers) || QDELETED(L))
			stands -= L
	for(var/mob/living/L as anything in soldiers)
		if(QDELETED(L) || L.stat != CONSCIOUS || !holds(L) || !come_to(L, engine.loc, engine.storey))
			continue
		var/turf/place = stand_of(L)
		if(!place)
			continue
		if(step_on(L, place, pace, engine.loc))
			L.setDir(engine.dir)

/// The tile from which L pushes, which it keeps for as long as the engine points the same way. Null when there is no room.
/datum/siege_crew/engine/proc/stand_of(mob/living/L)
	RETURN_TYPE(/turf)
	var/turf/place = stands[L] && get_step(engine, turn(engine.dir, stands[L]))
	if(place && siege_step_cost(L, place, engine.storey) == 1)
		return place
	stands -= L
	place = null
	var/list/taken = list()
	for(var/other in stands)
		taken += stands[other]
	for(var/angle in list(180, 135, -135, 90, -90) - taken)
		var/turf/T = get_step(engine, turn(engine.dir, angle))
		if(T && siege_step_cost(L, T, engine.storey) == 1 && (!place || get_dist(L, T) < get_dist(L, place)))
			place = T
			stands[L] = angle
	if(place)
		return place
	// No room left, as on planks: L does the work of somebody who isn't there yet.
	for(var/mob/living/other as anything in stands)
		var/turf/T = get_step(engine, turn(engine.dir, stands[other]))
		if(T && get_dist(other, engine) > 2 && siege_step_cost(L, T, engine.storey) == 1)
			stands[L] = stands[other]
			stands -= other
			return T
	return null

/// Pushes the engine onto next, beside it. Sleeps for as long as that takes. Returns FALSE when it can't be done now.
/datum/siege_crew/engine/proc/push_on(turf/next, list/soldiers)
	var/list/pushing = hands()
	if(!length(pushing) || siege_step_cost(pushing[1], next, engine.storey) != 1)
		return FALSE
	for(var/mob/living/L in next) // any storey: checked here
		if(L.storey == engine.storey && L.density && !L.in_siege)
			return FALSE
	var/heading = get_dir(engine, next)
	var/pace = 8 - min(length(pushing), 4)
	var/turf/last = engine.loc
	// Its own people step out of the way or squeeze past.
	engine.density = FALSE
	engine.Move(next, heading, DELAY_TO_GLIDE_SIZE(pace))
	engine.density = TRUE
	if(engine.loc != next)
		engine.setDir(heading)
		return FALSE
	for(var/mob/living/L in next) // any storey: checked here
		if(L.storey != engine.storey || !L.in_siege || L.stat != CONSCIOUS)
			continue
		for(var/turf/aside as anything in list(get_step(L, turn(heading, 90)), get_step(L, turn(heading, -90)), last))
			if(aside && siege_step_cost(L, aside, L.storey) == 1 && siege_cuts_corner(L, aside) && L.Move(aside, get_dir(L, aside), DELAY_TO_GLIDE_SIZE(pace)))
				break
	rolling = TRUE
	gather(soldiers, pace)
	rolling = FALSE
	sleep(pace)
	return TRUE

/// Pushes the engine up to most tiles towards goal, and stops short tiles before it. Sleeps. Returns TRUE when it got on or is there.
/datum/siege_crew/engine/proc/roll_to(turf/goal, list/soldiers, short = 0, most = 10)
	var/list/pushing = hands()
	if(!length(pushing) || !goal)
		return FALSE
	var/list/way = siege_find_way(pushing[1], goal, engine.storey, SIEGE_MEANS_WHEELS, engine.loc)
	if(stopped() || isnull(way))
		return FALSE
	var/left = min(length(way) - short, most)
	for(var/list/step as anything in way)
		if(--left < 0)
			break
		var/patience = 6
		while(!push_on(step[1], soldiers))
			if(stopped() || !--patience)
				return FALSE
			gather(soldiers)
			sleep(5)
			if(stopped())
				return FALSE
		if(stopped())
			return FALSE
	tries = ENGINE_TRIES
	return TRUE

/// The crew leaves an engine it can't get anywhere.
/datum/siege_crew/engine/proc/give_up()
	if(--tries > 0)
		return
	engine.visible_message(span_notice("The crew leaves [engine]."))
	qdel(src)

/// Goes along with the army while nothing bars the way. Sleeps.
/datum/siege_crew/engine/proc/go_along(list/soldiers)
	if(siege.hopeless)
		sleep(2 SECONDS)
		if(!stopped() && !siege.looking)
			siege.look_for_way(soldiers[1], engine.loc)
			if(!stopped() && siege.hopeless)
				tries -= 0.2
				if(tries <= 0)
					give_up()
		return
	var/turf/front = siege.front
	if(!front)
		sleep(1 SECONDS)
		return
	if(get_dist(engine, front) > CREW_FAR_ENOUGH)
		if(!roll_to(front, soldiers, CREW_FAR_ENOUGH) && !stopped())
			give_up()
		return
	if(siege.front_is_end)
		free = TRUE
	else
		siege.look_again()

/// Finds out what is in the way, or goes back to fighting. Returns the obstacle, see /datum/fortress_siege/proc/obstacle(). Sleeps.
/datum/siege_crew/proc/look_ahead(mob/living/scout, turf/start)
	siege.look_for_way(scout, start)
	if(stopped() || QDELETED(scout))
		return null
	return siege.obstacle(scout)

// ---- the ram ---------------------------------------------------------------------------------------------------

/datum/siege_crew/engine/ram
	crew_size = 4
	called = "battering ram"

/datum/siege_crew/engine/ram/means()
	return QDELETED(engine) ? 0 : SIEGE_MEANS_RAM

/datum/siege_crew/engine/ram/work(list/soldiers)
	if(free)
		var/list/found = look_ahead(soldiers[1])
		if(!found)
			return
		free = FALSE
	gather(soldiers)
	var/list/pushing = hands()
	if(!length(pushing))
		return
	var/list/first = look_ahead(pushing[1], engine.loc)
	if(stopped())
		return
	if(!first)
		go_along(soldiers)
		return
	var/turf/from = first[OBSTACLE_FROM]
	// Water first, for those with the planks.
	if(!siege_obstacle_stands(first))
		if(get_dist(engine, from) > CREW_ROOM && !roll_to(from, soldiers, CREW_ROOM) && !stopped())
			give_up()
		return
	if(engine.loc != from)
		if(!roll_to(from, soldiers) && !stopped())
			give_up()
		return
	var/turf/T = first[OBSTACLE_TURF]
	engine.setDir(get_dir(engine, T))
	var/atom/ahead = siege_breakable(T, engine.storey)
	siege.tell_once("ram [REF(T)]", span_userdanger("The attackers are ramming [ahead]!"))
	var/obj/structure/battering_ram/ram = engine
	while(siege_breakable(T, engine.storey))
		gather(soldiers)
		pushing = hands()
		if(length(pushing))
			ram.swing(pushing[1])
		sleep(1 SECONDS)
		if(stopped() || !length(able()))
			return
		if(siege.obstacles?[1] != first)
			return
	siege.tell_once("broken [REF(T)]", span_userdanger("The attackers have broken through!"))
	siege.look_again()

// ---- the catapult ------------------------------------------------------------------------------------------------

/datum/siege_crew/engine/catapult
	crew_size = 2
	called = "catapult"
	/// Turns it has stood without a target.
	var/idle = 0

/datum/siege_crew/engine/catapult/leave_engine()
	var/obj/structure/siege_engine/catapult/field/catapult = engine
	if(!QDELETED(catapult))
		catapult.tip_out()

/// Its stones break what a ram would, so an army that lost its ram still opens the wall.
/datum/siege_crew/engine/catapult/means()
	var/obj/structure/siege_engine/catapult/field/catapult = engine
	return QDELETED(catapult) || (catapult.stock <= 0 && !catapult.loaded()) ? 0 : SIEGE_MEANS_RAM

/datum/siege_crew/engine/catapult/work(list/soldiers)
	var/obj/structure/siege_engine/catapult/field/catapult = engine
	if(catapult.stock <= 0 && !catapult.loaded())
		engine.visible_message(span_notice("The crew of [engine] has thrown its last stone."))
		qdel(src)
		return
	gather(soldiers)
	var/list/pushing = hands()
	if(!length(pushing))
		return
	var/list/first = look_ahead(pushing[1], engine.loc)
	if(stopped())
		return
	var/list/aim = pick_target(first)
	if(aim)
		idle = 0
		throw_at(aim[1], aim[2], soldiers)
		return
	// Nothing to hit from here: nearer, and look again every few tiles.
	var/turf/goal = first ? first[OBSTACLE_FROM] : siege.front
	if(goal && !siege.hopeless && get_dist(engine, goal) > CATAPULT_KEEPS_OFF)
		if(!roll_to(goal, soldiers, CATAPULT_KEEPS_OFF, 4) && !stopped())
			give_up()
		return
	if(!first && !siege.front_is_end)
		siege.look_again()
	if(++idle > CATAPULT_PATIENCE)
		give_up()

/// Turns the catapult to facing, loads it and throws at T. Sleeps.
/datum/siege_crew/engine/catapult/proc/throw_at(turf/T, facing, list/soldiers)
	var/obj/structure/siege_engine/catapult/field/catapult = engine
	var/mob/living/carbon/human/gunner = hands()[1]
	if(catapult.dir != facing)
		for(var/mob/living/carbon/human/H as anything in hands())
			H.limb_work_for("haul", CATAPULT_AIM_TIME)
		sleep(CATAPULT_AIM_TIME)
		if(stopped() || !length(hands()))
			return
		catapult.setDir(facing)
	if(!catapult.loaded() && !catapult.load_from_box(gunner))
		return
	if(stopped() || QDELETED(gunner) || !(gunner in hands()) || !catapult.covers(T, facing))
		return
	siege.tell_once("catapult", span_userdanger("Stones are coming down: the attackers' catapult has the fortress in reach!"))
	catapult.loose(gunner, T)
	sleep(2 SECONDS)

/// What to throw at from here, as list(turf, the way the catapult has to face), or null.
/datum/siege_crew/engine/catapult/proc/pick_target(list/first)
	var/obj/structure/siege_engine/catapult/field/catapult = engine
	var/list/targets = list()
	for(var/obj/structure/siege_engine/other in GLOB.fortress_defences)
		if(other != catapult && !other.siege_crew && isturf(other.loc) && other.z == catapult.z)
			targets += other.loc
	targets = shuffle(targets)
	if(first && siege_obstacle_stands(first))
		targets.Insert(1, first[OBSTACLE_TURF])
	var/list/people = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H?.stat == CONSCIOUS && isturf(H.loc) && H.z == catapult.z && get_dist(H, catapult) <= catapult.reach && seen(H))
			people += H.loc
	people = shuffle(people)
	targets = prob(50) ? people + targets : targets + people
	for(var/turf/T as anything in targets)
		var/facing = catapult.facing_for(T)
		if(facing && !own_near(T))
			return list(T, facing)
	return null

/// TRUE when one of the army sees H.
/datum/siege_crew/engine/catapult/proc/seen(mob/living/H)
	for(var/mob/living/L as anything in siege.living())
		if(L.stat == CONSCIOUS && isturf(L.loc) && L.z == H.z && get_dist(L, H) <= CATAPULT_SEES && same_storey(L, H) && storey_line_clear(L.loc, H.loc, storey_of(H), list()))
			return TRUE
	return FALSE

/datum/siege_crew/engine/catapult/proc/own_near(turf/T)
	for(var/mob/living/L in range(1, T)) // any storey: the stone comes down past all of them
		if(L.in_siege == siege)
			return TRUE
	return FALSE

// ---- the carriers ---------------------------------------------------------------------------------------------------

/datum/siege_crew/carriers
	crew_size = 3
	/// Weak references to the planks and earth they brought.
	var/list/loads = list()

/datum/siege_crew/carriers/New(datum/fortress_siege/new_siege, list/soldiers)
	..()
	for(var/n in 1 to length(soldiers))
		var/mob/living/carbon/human/H = soldiers[n]
		// Every third has earth.
		var/obj/item/stack/load = n % 3 ? new /obj/item/stack/bridge_planks(H.loc, 6, FALSE) : new /obj/item/stack/dirt(H.loc, 20, FALSE)
		load.set_storey(storey_of(H))
		H.put_in_hands(load)
		loads += WEAKREF(load)

/// The loads that are still theirs, or lie where they fell.
/datum/siege_crew/carriers/proc/loads_left()
	. = list()
	for(var/datum/weakref/ref as anything in loads)
		var/obj/item/stack/load = ref.resolve()
		if(QDELETED(load) || load.amount <= 0)
			loads -= ref
			continue
		var/mob/living/L = load.loc
		if(isturf(load.loc) || (istype(L) && L.siege_crew == src))
			. += load

/// How many tiles their planks lead over.
/datum/siege_crew/carriers/proc/lengths()
	. = 0
	for(var/obj/item/stack/bridge_planks/load in loads_left())
		. += load.amount

/// How many channels their earth fills.
/datum/siege_crew/carriers/proc/fillings()
	. = 0
	for(var/obj/item/stack/dirt/load in loads_left())
		. += round(load.amount / 5)

/datum/siege_crew/carriers/means()
	return (lengths() ? SIEGE_MEANS_PLANKS : 0) | (fillings() ? SIEGE_MEANS_EARTH : 0)

/datum/siege_crew/carriers/post()
	var/list/first = LAZYACCESS(siege.obstacles, 1)
	return first?[OBSTACLE_FROM]

/// What load does about first: TRUE when it is the right thing for it.
/datum/siege_crew/carriers/proc/fits(obj/item/stack/load, list/first)
	if(istype(load, /obj/item/stack/bridge_planks))
		return TRUE
	return load.amount >= 5 && channel_takes_earth(first[OBSTACLE_TURF], first[OBSTACLE_STOREY])

/datum/siege_crew/carriers/work(list/soldiers)
	var/list/first = look_ahead(soldiers[1])
	if(stopped())
		return
	free = !first
	if(!first)
		return
	var/turf/from = first[OBSTACLE_FROM]
	var/from_storey = first[OBSTACLE_FROM_STOREY]
	// Earth where it does, to keep the planks. Then whoever is nearest.
	var/obj/item/stack/load
	var/best = INFINITY
	var/stands = siege_obstacle_stands(first)
	for(var/obj/item/stack/other in stands ? list() : loads_left())
		if(!fits(other, first))
			continue
		var/worth = get_dist(other, from) + (isturf(other.loc) ? 20 : 0) + (istype(other, /obj/item/stack/dirt) ? 0 : 40)
		if(worth < best)
			best = worth
			load = other
	var/mob/living/carbon/human/bearer
	if(load)
		bearer = load.loc
		if(isturf(load.loc)) // It lies where somebody fell.
			for(var/mob/living/L as anything in soldiers)
				if(!bearer || !istype(bearer) || get_dist(L, load) < get_dist(bearer, load))
					bearer = L
	else if(!stands)
		siege.look_again() // They have nothing for it.
	for(var/mob/living/L as anything in soldiers)
		if(L != bearer && holds(L))
			come_to(L, from, from_storey, CREW_ROOM)
	if(!istype(bearer) || QDELETED(bearer) || !(bearer in soldiers) || !holds(bearer))
		return
	if(isturf(load.loc))
		if(come_to(bearer, load.loc, storey_of(load)) && (step_on(bearer, load.loc, 4) || get_dist(bearer, load) <= 1))
			if(!bearer.put_in_hands(load))
				bearer.free_hands()
		return
	var/turf/T = first[OBSTACLE_TURF]
	if(!come_to(bearer, from, from_storey))
		return
	for(var/n in 1 to 4)
		if(step_on(bearer, from, 4) || (n > 2 && get_dist(bearer, T) <= 1))
			break
		sleep(4)
		if(stopped() || QDELETED(bearer))
			return
	if(get_dist(bearer, T) > 1 || storey_of(bearer) != from_storey || !holds(bearer))
		return
	if(!bearer.is_holding(load))
		bearer.put_in_hands(load)
	bearer.face_atom(T)
	if(istype(load, /obj/item/stack/dirt))
		siege.tell_once("earth", span_userdanger("The attackers are filling in the channel!"))
		if(first[OBSTACLE_STOREY])
			storey_fill_channel(T, first[OBSTACLE_STOREY], load, bearer)
		else
			T.attackby(load, bearer)
	else
		siege.tell_once("planks", span_userdanger("The attackers are laying planks across!"))
		var/obj/structure/plank_bridge/bridge = lay_planks(T, first[OBSTACLE_STOREY], load, bearer)
		if(bridge)
			bridge.enemy_laid = TRUE

/// TRUE for a channel that somebody can fill with earth.
/proc/channel_takes_earth(turf/T, storey)
	if(storey)
		return !!storey_channel_at(T, storey)
	return T.is_dug_up() && (istype(T, /turf/open/floor/dirt) || istype(T, /turf/open/floor/rock))

#undef CREW_FOE
#undef CREW_HELP
#undef CREW_STUCK
#undef CREW_FAR_ENOUGH
#undef CREW_ROOM
#undef CATAPULT_KEEPS_OFF
#undef CATAPULT_SEES
#undef CATAPULT_AIM_TIME
#undef CATAPULT_PATIENCE
#undef ENGINE_TRIES

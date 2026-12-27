// What kobolds do in their den, or in a ruin they moved into, while nobody disturbs them
// (Adventure Mode).
//
// There are five jobs, and they take turns at those the place has (/datum/den_life):
// - guard: stand inside the way in, and step out now and then to look round;
// - eat: fetch meat from the larder, gnaw it by the fire, and feed the fire;
// - sleep: on the hides in the side cave;
// - sort: carry what is new on the first heap to the arms or to the rest;
// - search: dig through the rubble of a ruin, one pile after the other.
//
// They work by themselves, one step at a time from their own AI, and only while a player is
// on the level. Whoever sees an intruder shrieks: the others drop what they do, wake up and
// come running, and go back to it when nobody was found.

/// How long a turn at one job lasts.
#define DEN_SHIFT (4 MINUTES)
/// How long they look for an intruder nobody sees any more.
#define DEN_ALARM (25 SECONDS)
/// How far a shriek is heard.
#define DEN_SHRIEK 30

/datum/adventure_state
	/// The den the party is in, or null anywhere else.
	var/datum/den_life/den

/datum/den_life
	var/datum/adventure_state/state
	/// name = list(list(x, y, direction)), from the plan.
	var/list/spots
	/// Everybody who lives here, in the order they take jobs.
	var/list/mob/living/simple_animal/hostile/retaliate/kobold/lair/dwellers = list()
	var/started = 0
	/// The jobs here, as den_jobs() has them.
	var/list/jobs = list()
	/// Where somebody was last seen, and how long they go on looking.
	var/turf/alarm_at
	var/alarm_until = 0
	/// Throttle on quiet den chatter while undisturbed.
	var/next_chatter = 0

/datum/den_life/New(datum/adventure_state/_state, list/plan)
	state = _state
	spots = plan["spots"]
	started = world.time
	for(var/list/job as anything in den_jobs())
		if(length(spots[job[3]]) >= job[2])
			jobs += list(job)

/datum/den_life/Destroy()
	for(var/mob/living/simple_animal/hostile/retaliate/kobold/lair/K as anything in dwellers)
		K.den = null
	dwellers = null
	state = null
	return ..()

/datum/den_life/proc/move_in(mob/living/simple_animal/hostile/retaliate/kobold/lair/K)
	dwellers += K
	K.den = src
	K.wander = FALSE

/datum/den_life/proc/turf_at(list/spot)
	return state.at(spot[1], spot[2])

/// The tile somebody on spot works at.
/datum/den_life/proc/front_of(list/spot)
	return get_step(turf_at(spot), spot[3])

/// The jobs in a den, as list(name, which of its spots, where they are): two guards, two at
/// the fire, two asleep, and one at the heaps or in the rubble.
/proc/den_jobs()
	var/static/list/jobs = list(list("guard", 1, "den guard"), list("eat", 1, "den fire"), list("sleep", 1, "den bed"), list("sort", 1, "den heap"), list("search", 1, "den rubble"), list("guard", 2, "den guard"), list("eat", 2, "den fire"), list("sleep", 2, "den bed"))
	return jobs

/// K's job now. With every shift each of them takes the next.
/datum/den_life/proc/job_of(mob/living/simple_animal/hostile/retaliate/kobold/lair/K)
	var/shift = round((world.time - started) / DEN_SHIFT)
	return jobs[(dwellers.Find(K) - 1 + shift) % length(jobs) + 1]

/// Somebody saw an intruder: all of them come.
/datum/den_life/proc/alarm(mob/living/simple_animal/hostile/retaliate/kobold/lair/K, mob/living/intruder)
	var/fresh = world.time > alarm_until
	alarm_at = get_turf(intruder)
	alarm_until = world.time + DEN_ALARM
	if(!fresh)
		return
	K.visible_message(span_danger("[K] shrieks!"), null, span_hear("You hear a shriek."), DEN_SHRIEK)
	playsound(K, 'sound/effects/screech.ogg', 50, TRUE, frequency = 1.7)
	for(var/mob/living/simple_animal/hostile/retaliate/kobold/lair/other as anything in dwellers)
		if(other.stat == DEAD)
			continue
		other.den_until = 0
		other.wake()
		other.enemies |= WEAKREF(intruder)
		if(other.AIStatus == AI_IDLE)
			other.toggle_ai(AI_ON)

/// What they carry goes down before the world is saved, because they are not saved themselves.
/datum/den_life/proc/put_down()
	for(var/mob/living/simple_animal/hostile/retaliate/kobold/lair/K as anything in dwellers)
		K.drop_load()

/// One step of whatever K has to do.
/datum/den_life/proc/live(mob/living/simple_animal/hostile/retaliate/kobold/lair/K)
	if(world.time < alarm_until)
		K.drop_load()
		var/list/lookout = spot("den lookout")
		var/list/choke = spot("den guard")
		if(lookout && choke && K.loc == turf_at(lookout))
			var/turf/inside = turf_at(choke)
			if(inside && (!alarm_at || get_dist(alarm_at, inside) >= get_dist(K, inside)))
				K.walk_over(inside)
				return
		if(alarm_at && get_dist(K, alarm_at) > 2)
			K.walk_over(alarm_at)
		return
	if(!length(jobs))
		return
	var/list/job = job_of(K)
	if(job[1] != "sleep")
		K.wake()
	if(K.load)
		var/meal = istype(K.load, /obj/item/food) || istype(K.load, /obj/item/log)
		if(!meal) // what was carried off goes where it belongs first
			sort_loot(K)
			return
		if(job[1] != "eat")
			K.drop_load()
	switch(job[1])
		if("guard")
			guard(K, job[2])
		if("eat")
			eat(K, job[2])
		if("sleep")
			sleep_on(K, job[2])
		if("sort")
			sort_loot(K)
		if("search")
			search(K)

/// The nth spot called name, or the last there is.
/datum/den_life/proc/spot(name, n = 1)
	var/list/found = spots[name]
	return length(found) ? found[min(n, length(found))] : null

/// TRUE when K stands on spot and looks the right way. Sends it there otherwise.
/datum/den_life/proc/stands_on(mob/living/simple_animal/hostile/retaliate/kobold/lair/K, list/spot)
	if(!spot)
		return FALSE
	var/turf/T = turf_at(spot)
	if(K.loc == T)
		K.setDir(spot[3])
		return TRUE
	var/mob/living/other = storey_locate_at(/mob/living, T)
	if(other && other.stat != DEAD && get_dist(K, T) <= 1)
		return FALSE // somebody is still there
	K.walk_over(T)
	return FALSE

// ---- jobs ---------------------------------------------------------------------------

/datum/den_life/proc/chatter(mob/living/simple_animal/hostile/retaliate/kobold/lair/K, text)
	if(world.time < next_chatter || world.time < alarm_until)
		return
	next_chatter = world.time + rand(20, 35) SECONDS
	K.visible_message(span_notice("[K] [text]"), vision_distance = 6)

/datum/den_life/proc/guard(mob/living/simple_animal/hostile/retaliate/kobold/lair/K, n)
	var/outside = world.time < K.den_until
	if(!stands_on(K, spot(outside ? "den lookout" : "den guard", n)))
		return
	if(outside && prob(20))
		chatter(K, "sniffs the air and peers down the track.")
	// Only one of them steps out at a time, every half minute or so.
	if(!outside && world.time > K.den_next)
		K.den_next = world.time + rand(40, 70) SECONDS
		for(var/mob/living/simple_animal/hostile/retaliate/kobold/lair/other as anything in dwellers - K)
			if(world.time < other.den_until)
				return
		K.den_until = world.time + 12 SECONDS

/// The heap thing belongs on: arms on the second, everything else on the last.
/datum/den_life/proc/heap_for(obj/item/thing)
	return (trade_category(thing) in list("weapons", "shields", "clothing and armour")) ? 2 : length(spots["den heap"])

/datum/den_life/proc/sort_loot(mob/living/simple_animal/hostile/retaliate/kobold/lair/K)
	if(!length(spots["den heap"]))
		return
	if(K.load)
		var/list/there = spot("den heap", heap_for(K.load))
		if(stands_on(K, there))
			lie_on_heap(K.drop_load(front_of(there)))
			K.den_next = world.time + 6 SECONDS
		return
	var/list/new_heap = spot("den heap")
	if(!stands_on(K, new_heap) || world.time < K.den_next)
		return
	for(var/obj/item/thing in front_of(new_heap))
		if(heap_for(thing) != 1)
			K.take_load(thing)
			return
	// All of it is sorted: it admires its best piece.
	K.den_next = world.time + 20 SECONDS
	K.visible_message(span_notice("[K] looks over the heap."), vision_distance = 5)

/// Digs where a wall came down, and moves on when there was nothing.
/datum/den_life/proc/search(mob/living/simple_animal/hostile/retaliate/kobold/lair/K)
	var/list/pile = spots["den rubble"][K.bites % length(spots["den rubble"]) + 1]
	if(!stands_on(K, pile) || world.time < K.den_next)
		return
	K.den_next = world.time + 5 SECONDS
	playsound(K, 'sound/effects/shovel_dig.ogg', 30, TRUE)
	animate(K, pixel_y = K.base_pixel_y - 3, time = 2)
	animate(pixel_y = K.base_pixel_y, time = 3)
	if(prob(25))
		K.bites++
		K.visible_message(span_notice("[K] throws a stone aside and sniffs at the next heap."), vision_distance = 5)

/datum/den_life/proc/eat(mob/living/simple_animal/hostile/retaliate/kobold/lair/K, n)
	var/list/seat = spot("den fire", n)
	var/list/larder = spot("den larder")
	if(!seat)
		return
	if(K.load)
		if(!stands_on(K, seat))
			return
		if(istype(K.load, /obj/item/log))
			var/obj/structure/campfire/fire = locate() in front_of(seat)
			var/obj/item/log/log = K.drop_load()
			fire?.attackby(log, K)
			return
		if(world.time < K.den_next)
			return
		K.den_next = world.time + rand(8, 14) SECONDS
		playsound(K, 'sound/items/eatfood.ogg', 30, TRUE)
		animate(K, pixel_y = K.base_pixel_y - 2, time = 2)
		animate(pixel_y = K.base_pixel_y, time = 3)
		if(prob(25))
			chatter(K, pick("chitters over its meat by the fire.", "hisses softly and guards its scrap."))
		if(++K.bites >= 6)
			K.bites = 0
			qdel(K.load)
		return
	var/obj/structure/campfire/fire = locate() in front_of(seat)
	var/turf/wood = spot("den wood") && turf_at(spot("den wood"))
	if(fire && fire.fuel < 15 && storey_locate_at(/obj/item/log, wood))
		if(get_dist(K, wood) <= 1)
			K.take_load(storey_locate_at(/obj/item/log, wood))
		else
			K.walk_over(wood)
		return
	if(larder && (locate(/obj/item/food) in front_of(larder)))
		if(stands_on(K, larder))
			K.take_load(locate(/obj/item/food) in front_of(larder))
		return
	stands_on(K, seat) // nothing left but the warmth

/datum/den_life/proc/sleep_on(mob/living/simple_animal/hostile/retaliate/kobold/lair/K, n)
	if(!spot("den bed"))
		return
	if(!K.dozing && stands_on(K, spot("den bed", n)))
		K.doze()

// ---- the kobolds --------------------------------------------------------------------

/// Kobolds in their own cave go for anyone who walks in.
/mob/living/simple_animal/hostile/retaliate/kobold/lair
	faction = list("kobold")
	vision_range = 6 // so a party that keeps away from the way in can plan first
	melee_damage_lower = 3
	melee_damage_upper = 8
	var/datum/den_life/den
	/// When to do the next thing, and until when to stay outside.
	var/den_next = 0
	var/den_until = 0
	var/dozing = FALSE
	/// What it carries, seen over its hands, and how much of it is eaten.
	var/obj/item/load
	var/bites = 0

/mob/living/simple_animal/hostile/retaliate/kobold/lair/Destroy()
	drop_load()
	den?.dwellers -= src
	den = null
	return ..()

/mob/living/simple_animal/hostile/retaliate/kobold/lair/death(gibbed)
	drop_load()
	wake()
	return ..()

/mob/living/simple_animal/hostile/retaliate/kobold/lair/handle_automated_movement()
	. = ..()
	if(den && !target && !on_the_way && !client && isturf(loc) && !pulledby)
		den.live(src)

/// Asleep it notices only what touches it.
/mob/living/simple_animal/hostile/retaliate/kobold/lair/ListTargets()
	for(var/mob/living/carbon/human/H in view(dozing ? 1 : vision_range, src))
		if(H.stat != DEAD && same_storey(src, H) && !faction_check_mob(H))
			enemies |= WEAKREF(H)
	return dozing ? ..() & range(1, src) : ..()

/mob/living/simple_animal/hostile/retaliate/kobold/lair/Aggro()
	. = ..()
	wake()
	drop_load()
	if(den && isliving(target))
		den.alarm(src, target)

/mob/living/simple_animal/hostile/retaliate/kobold/lair/proc/doze()
	dozing = TRUE
	animate(src, transform = turn(matrix(), 90), pixel_y = base_pixel_y - 6, time = 0.5 SECONDS)

/mob/living/simple_animal/hostile/retaliate/kobold/lair/proc/wake()
	if(!dozing)
		return
	dozing = FALSE
	animate(src, transform = matrix(), pixel_y = base_pixel_y, time = 0.3 SECONDS)

/mob/living/simple_animal/hostile/retaliate/kobold/lair/proc/take_load(obj/item/thing)
	if(!thing || load)
		return
	face_atom(thing)
	load = thing
	thing.forceMove(src)
	thing.pixel_x = thing.base_pixel_x
	thing.pixel_y = thing.base_pixel_y - 7
	thing.transform = matrix().Scale(0.5)
	vis_contents += thing

/// Puts down what it carries, here or there. Returns it.
/mob/living/simple_animal/hostile/retaliate/kobold/lair/proc/drop_load(turf/there)
	if(!load)
		return
	. = load
	vis_contents -= load
	if(!QDELETED(load))
		load.transform = null
		load.forceMove(there || drop_location())
	load = null
	bites = 0

/mob/living/simple_animal/hostile/retaliate/kobold/lair/Exited(atom/movable/gone, direction)
	. = ..()
	if(gone == load)
		vis_contents -= gone
		load = null

/mob/living/simple_animal/hostile/retaliate/kobold/lair/examine(mob/user)
	. = ..()
	if(stat != DEAD && dozing)
		. += span_notice("It is asleep.")

#undef DEN_SHIFT
#undef DEN_ALARM
#undef DEN_SHRIEK

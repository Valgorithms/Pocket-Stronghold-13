// Animals in Adventure Mode.
//
// - The herder of a town keeps horses and dogs in the pen beside the goats (stock_pen()), and sells them out of it. What
//   was sold is gone from the pen, and there are others when the party comes back another time. The outfitter sells
//   saddles and pack bags.
// - A bought animal belongs to the party. It follows whoever bought it, goes with the party from place to place, and is
//   saved with it in adventure.json, never with the place. What a horse carries comes along.
// - Animals of the places themselves stay there: nobody of the party can ride them or have them follow.
// - When there is a horse to ride for everybody in the party, a journey takes fewer days.
// - Companions, and party members nobody plays, get on the party's spare horses when the one they follow rides, and off
//   again to fight or when the other gets down.

/// The most animals a party has.
#define ADVENTURE_ANIMALS 10
/// How many of each kind stand in the pen.
#define PEN_HORSES 2
#define PEN_DOGS 1
/// How far from the gate the animals of a pen are looked for.
#define PEN_RANGE 9
/// How far a companion goes for a horse.
#define SPARE_HORSE_RANGE 10
/// How long a horse stands still for somebody on the way to it.
#define HORSE_WAIT_TIME (6 SECONDS)

/mob/living/simple_animal
	/// It belongs to the party of an adventure and travels with it.
	var/party_animal = FALSE

/datum/adventure_state
	/// Records of the party's animals, until they stand in this world.
	var/list/animal_records = list()

// ---- buying ----

/// Kind id = list(name, path, price in coins), for what a herder sells.
/proc/adventure_animals()
	var/static/list/kinds = list(
		"horse" = list("Horse", /mob/living/simple_animal/livestock/horse, 110),
		"dog" = list("Dog", /mob/living/simple_animal/hostile/dog, 30))
	return kinds

/// The town's own animals of this kind, by its pen, the one nearest to near first.
/datum/adventure_state/proc/pen_animals(path, atom/near)
	RETURN_TYPE(/list)
	var/list/found = list()
	. = found
	var/turf/pen = town?.turf_at(town.spot("pen"))
	if(!pen)
		return
	for(var/mob/living/simple_animal/A in range(PEN_RANGE, pen))
		if(!istype(A, path) || A.party_animal || !A.tame || A.young || A.stat || A.ckey || !same_storey(A, pen))
			continue
		if(near && length(found) && get_dist(A, near) < get_dist(found[1], near))
			found.Insert(1, A)
		else
			found += A

/// Sees to it that there are horses and dogs in the pen when the party comes.
/datum/adventure_state/proc/stock_pen()
	var/turf/pen = town?.turf_at(town.spot("pen"))
	if(!pen)
		return
	var/list/free = list()
	for(var/turf/T as anything in pen_ground(pen))
		if(!T.is_blocked_turf(storey = 0) && !(locate(/mob/living) in T)) // any storey: a town's pen is on the ground
			free += T
	free -= pen // room to come in
	for(var/kind in list(/mob/living/simple_animal/livestock/horse, /mob/living/simple_animal/hostile/dog))
		var/missing = (kind == /mob/living/simple_animal/livestock/horse ? PEN_HORSES : PEN_DOGS) - length(pen_animals(kind))
		for(var/n in 1 to missing)
			if(!length(free))
				return
			var/mob/living/simple_animal/A = new kind(pick_n_take(free), pick(MALE, FEMALE))
			A.tame = TRUE

/// The tiles inside the fence round start: what an animal can walk to from there without leaving by the gate.
/proc/pen_ground(turf/start)
	. = list(start)
	for(var/i = 1; i <= length(.) && length(.) < 80; i++)
		var/turf/here = .[i]
		for(var/way in GLOB.cardinals)
			var/turf/next = get_step(here, way)
			if(!next || (next in .) || !storey_walkable(next, 0) || (locate(/obj/structure/gate) in next) || (locate(/obj/structure/gate) in here)) // any storey: a town's pen is on the ground
				continue
			var/fenced = next.density
			for(var/obj/structure/S in next) // any storey: the next line asks which
				fenced ||= (S.density || istype(S, /obj/structure/fence)) && !storey_of(S) // nobody walks through a low fence either
			if(!fenced)
				. += next

/// user buys an animal of this kind from seller. Returns TRUE when they have it.
/datum/adventure_state/proc/buy_animal(mob/living/carbon/human/user, mob/living/carbon/human/seller, id)
	var/list/kind = adventure_animals()[id]
	if(!kind || !is_settlement())
		return FALSE
	var/price = kind[3]
	if(length(party_animals()) >= ADVENTURE_ANIMALS)
		to_chat(user, span_warning("The party has animals enough."))
		return FALSE
	var/list/there = pen_animals(kind[2], seller)
	if(!length(there))
		to_chat(user, span_warning("There is none left in the pen."))
		return FALSE
	if(coin < price)
		to_chat(user, span_warning("The party's purse holds only [coin] coins."))
		return FALSE
	coin -= price
	var/mob/living/simple_animal/A = there[1]
	take_animal(A, fortress_member_key(user))
	user.limb_trade(seller, handed_look("purse"))
	to_chat(user, span_notice("You buy the [A.name] for [price] coins. It follows you now."))
	return TRUE

/// A is the party's from now on, and follows the member with this key.
/datum/adventure_state/proc/take_animal(mob/living/simple_animal/A, key)
	animal_stop_following(A)
	A.party_animal = TRUE
	A.tame = TRUE
	A.pasture_name = null
	A.follow_key = key

// ---- on the road ----

/// The party's living animals.
/datum/adventure_state/proc/party_animals()
	. = list()
	for(var/mob/living/simple_animal/A in GLOB.mob_living_list)
		if(A.party_animal && A.stat != DEAD && !QDELETED(A))
			. += A

/// What adventure.json keeps of them.
/datum/adventure_state/proc/save_animals()
	. = list()
	for(var/mob/living/simple_animal/A as anything in party_animals())
		var/turf/T = get_turf(A)
		if(!T)
			continue
		var/list/record = SSworld_save.save_atom(A)
		record["x"] = T.x
		record["y"] = T.y
		record["z"] = T.z
		. += list(record)
	. += animal_records // those that found no room yet

/// Puts the party's animals in the world: where they were last seen, or beside the party in a new place.
/datum/adventure_state/proc/place_animals(keep_place)
	for(var/list/record as anything in animal_records)
		var/turf/T = keep_place ? locate(record["x"], record["y"], record["z"]) : arrival_spot()
		if(!T)
			T = arrival_spot()
		if(!keep_place)
			var/list/kept = record["v"]
			kept?.Remove("storey", "invisibility", "guard_spot")
		var/mob/living/simple_animal/A = SSworld_save.load_atom(record, T)
		if(!istype(A))
			continue
		A.party_animal = TRUE
		if(!party[A.follow_key]) // its owner is dead or has settled down
			A.follow_key = length(party) ? party[1] : null
	animal_records = list()

/// TRUE for the record of a horse somebody can ride.
/proc/adventure_rideable(list/record)
	var/path = text2path("[record["t"]]")
	if(!ispath(path, /mob/living/simple_animal/livestock/horse) || ispath(path, /mob/living/simple_animal/livestock/horse/foal))
		return FALSE
	for(var/list/inside in record["c"])
		if(ispath(text2path("[inside["t"]]"), /obj/item/storage/pack_bags))
			return FALSE
	return TRUE

/// TRUE when everybody in the party can ride.
/datum/fortress_record/proc/adventure_mounted()
	var/people = length(adventure["party"]) + length(adventure["companions"])
	var/horses = 0
	for(var/list/record in adventure["animals"])
		if(adventure_rideable(record))
			horses++
	return people && horses >= people

/// What days on the road do to the record of an animal.
/proc/adventure_animal_road(list/record, days)
	var/list/kept = record["v"]
	if(!islist(kept) || !isnum(kept["bruteloss"]))
		return
	var/healed = min(kept["bruteloss"], days * 15)
	kept["bruteloss"] -= healed
	if(isnum(kept["health"]))
		kept["health"] += healed

// ---- those who ride along ----

/// H, who follows boss, gets on a spare horse while boss rides and off again when boss is on foot. Returns TRUE when that is
/// what H does now.
/datum/adventure_state/proc/ride_along(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/boss)
	var/mob/living/simple_animal/livestock/horse/mine = H.ridden_horse()
	if(!boss.ridden_horse())
		if(mine && get_dist(H, boss) <= 4)
			mine.dismount(H)
		return FALSE
	if(mine || H.buckled)
		return FALSE
	var/mob/living/simple_animal/livestock/horse/horse = spare_horse(H, controller)
	if(!horse)
		return FALSE
	horse.waits_for = WEAKREF(H)
	horse.waits_until = world.time + HORSE_WAIT_TIME
	horse.walk_way = null
	horse.stop_walking()
	horse.stop_automated_movement = TRUE
	if(within_reach(H, horse, 1))
		controller.blackboard["dwarf_busy_until"] = world.time + 3 SECONDS
		INVOKE_ASYNC(horse, TYPE_PROC_REF(/mob/living/simple_animal/livestock/horse, mount), H)
	else
		controller.queue_behavior(/datum/ai_behavior/adventure_follow/horse, horse)
	return TRUE

/// The nearest horse of the party that nobody rides or is on the way to, or null.
/datum/adventure_state/proc/spare_horse(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/mob/living/simple_animal/livestock/horse)
	var/best = INFINITY
	for(var/mob/living/simple_animal/livestock/horse/horse in range(SPARE_HORSE_RANGE, H))
		var/distance = get_dist(H, horse)
		if(distance >= best || !horse.party_animal || horse.young || horse.stat || horse.packs || horse.has_buckled_mobs() || !same_storey(H, horse) || controller.has_failed(horse))
			continue
		if(horse.is_occupied() && horse.waits_for?.resolve() != H)
			continue
		best = distance
		. = horse

/// Walks up to a horse to mount it.
/datum/ai_behavior/adventure_follow/horse
	required_distance = 1

#undef ADVENTURE_ANIMALS
#undef PEN_HORSES
#undef PEN_DOGS
#undef PEN_RANGE
#undef SPARE_HORSE_RANGE
#undef HORSE_WAIT_TIME

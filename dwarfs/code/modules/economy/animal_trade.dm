// Animals on a caravan (caravan.dm). Merchants bring a few beside their goods: the home civilization dogs, pigs, cattle
// and now and then a horse, and human caravans horses and cattle. Elves sell none. They go by the ids of
// embark_animals(), cost what an embark costs times ANIMAL_POINT_WORTH, and take no room in the wagon, since they
// walk. A bought one is led to the depot and belongs to the fortress.
//
// The merchants buy no animals.

/// Trade value of one embark point of an animal.
#define ANIMAL_POINT_WORTH 3
/// Kinds of animals a caravan brings.
#define CARAVAN_ANIMAL_KINDS 2

/// True value of an animal a caravan sells, or 0 for anything else.
/proc/caravan_animal_value(id)
	return (embark_animals()[id]?[3] || 0) * ANIMAL_POINT_WORTH

/// Animal ids merchants of race sell.
/proc/race_animals(race)
	switch(race)
		if("human")
			return list("mare", "stallion", "cow", "bull", "dog_female", "dog_male")
		if("elf")
			return list()
	return list("dog_female", "dog_male", "war_dog", "sow", "boar", "cow", "bull", "mare")

/// The animals a new caravan of race brings: id to count.
/proc/caravan_animals(race)
	. = list()
	var/list/ids = shuffle(race_animals(race))
	for(var/n in 1 to min(CARAVAN_ANIMAL_KINDS, length(ids)))
		.[ids[n]] = rand(1, 2)

/// Leads one animal of kind id to a free tile beside depot D. Returns it, or null for no animal.
/proc/caravan_lead_animal(id, obj/structure/trade_depot/D)
	if(!embark_animals()[id])
		return null
	var/depot_storey = storey_of(D)
	var/turf/spot = get_turf(D)
	for(var/turf/T as anything in shuffle(RANGE_TURFS(2, D)))
		if(storey_walkable(T, depot_storey) && !T.is_blocked_turf(storey = depot_storey) && !(locate(/mob/living) in T)) // any storey: a free tile
			spot = T
			break
	. = embark_make_animal(id, spot)
	var/mob/living/simple_animal/animal = .
	if(depot_storey)
		animal.set_storey(depot_storey)

#undef ANIMAL_POINT_WORTH
#undef CARAVAN_ANIMAL_KINDS

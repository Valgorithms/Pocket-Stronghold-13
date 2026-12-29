// Dwarf AI: the animals kept in the pastures (fortress/husbandry.dm).
//
// - Goats and cows with milk are milked into a bucket that is empty or has milk in it. A full bucket goes into a barrel
//   that holds milk already.
// - Pigs and dogs that have not eaten get what has gone bad, and what is over when there is plenty.
// - Cats that have not eaten get the same wherever they roam: nobody pastures a cat.
// - Dogs somebody asked to have trained for war (the Animals page) are trained.
//
// All of it is the labor FORTRESS_LABOR_FARM, and only in pastures (cats: anywhere) and burrows H may go to.

#define BB_DWARF_BUSY_UNTIL "dwarf_busy_until"
#define DWARF_HERD_SIGHT 16
/// Fresh food goes to the animals only with this much of it in sight.
#define DWARF_HERD_FOOD 24
/// A bucket with this much milk in it is full enough to be emptied.
#define DWARF_MILK_ENOUGH 60

/// Has H look after the animals. Returns TRUE when it queued something.
/proc/dwarf_ai_husbandry(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/mob/living/simple_animal/to_milk
	var/mob/living/simple_animal/to_feed
	var/mob/living/simple_animal/hostile/dog/to_train
	for(var/mob/living/simple_animal/A in oview(DWARF_HERD_SIGHT, H))
		if(!dwarf_ai_may_tend(H, A) || controller.has_failed(A))
			continue
		if(!to_milk && dwarf_ai_wants_milking(A))
			to_milk = A
		if(!to_feed && dwarf_ai_wants_feeding(A))
			to_feed = A
		var/mob/living/simple_animal/hostile/dog/dog = A
		if(!to_train && istype(dog) && dog.train_asked && !dog.war_trained && !dog.young && !dog.target)
			to_train = dog
	if(to_train)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/train_dog, to_train)
		return TRUE
	if(dwarf_ai_pour_milk(H, controller, !to_milk))
		return TRUE
	if(to_milk && dwarf_ai_with_tool(H, controller, dwarf_ai_milk_bucket(H, controller), /datum/ai_behavior/dwarf_need/milk, to_milk))
		return TRUE
	return to_feed && dwarf_ai_with_tool(H, controller, dwarf_ai_find_scraps(H, controller, to_feed), /datum/ai_behavior/dwarf_need/feed_animal, to_feed)

/// Queues behavior on target when H has tool on them, or has them fetch it first. Returns FALSE without a tool.
/proc/dwarf_ai_with_tool(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/tool, behavior, atom/target)
	if(!tool)
		return FALSE
	if((tool in H.held_items) || dwarf_ai_is_stowed(H, tool))
		controller.queue_behavior(behavior, target)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, tool)
	return TRUE

/// TRUE for a living animal of the fortress that H may go to: kept in a pasture, a cat, or a dog to be trained.
/proc/dwarf_ai_may_tend(mob/living/carbon/human/H, mob/living/simple_animal/A)
	if(QDELETED(A) || A.stat != CONSCIOUS || A.ckey || !(A.tame || iscat(A)) || A.has_buckled_mobs() || !same_storey(H, A))
		return FALSE
	var/mob/living/simple_animal/hostile/dog/dog = A
	return (A.pasture_name || iscat(A) || (istype(dog) && dog.train_asked)) && GLOB.fortress?.burrow_allows_tile(H, get_turf(A), storey_of(A))

/proc/dwarf_ai_wants_milking(mob/living/simple_animal/A)
	return A.pasture_name && A.milk && A.milk_most && A.gender == FEMALE && !A.young

/// Whatever grazes finds its own.
/proc/dwarf_ai_wants_feeding(mob/living/simple_animal/A)
	if(iscat(A))
		return !A.fed && !istype(A, /mob/living/simple_animal/pet/cat/kitten) // kittens grow up without
	return A.pasture_name && !A.fed && !A.young && !A.expecting && (istype(A, /mob/living/simple_animal/livestock/pig) || istype(A, /mob/living/simple_animal/hostile/dog))

// ---- milking ----

/// TRUE for a bucket with nothing in it but milk, and room for more.
/proc/dwarf_ai_is_milk_bucket(obj/item/reagent_containers/glass/bucket/bucket)
	return istype(bucket) && bucket.reagents && bucket.reagents.total_volume < DWARF_MILK_ENOUGH && bucket.reagents.total_volume == bucket.reagents.get_reagent_amount(/datum/reagent/consumable/milk)

/// The nearest bucket H could milk into, on them or in sight, or null.
/proc/dwarf_ai_milk_bucket(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/obj/item)
	for(var/obj/item/I as anything in H.held_items + dwarf_ai_stowed_items(H))
		if(dwarf_ai_is_milk_bucket(I))
			return I
	var/best = INFINITY
	for(var/obj/item/reagent_containers/glass/bucket/bucket in oview(DWARF_HERD_SIGHT, H))
		var/distance = get_dist(H, bucket)
		if(distance >= best || !isturf(bucket.loc) || !dwarf_ai_is_milk_bucket(bucket) || !dwarf_ai_item_accessible(H, controller, bucket))
			continue
		best = distance
		. = bucket

/datum/ai_behavior/dwarf_need/milk/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/A)
	return dwarf_ai_may_tend(H, A) && dwarf_ai_wants_milking(A)

/datum/ai_behavior/dwarf_need/milk/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/A)
	var/obj/item/bucket = dwarf_ai_milk_bucket(H, controller)
	if(!bucket || !((bucket in H.held_items) || dwarf_ai_is_stowed(H, bucket)) || !dwarf_ai_wield(H, bucket))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 20 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_milk), H, controller, A, bucket)
	return TRUE

/proc/dwarf_ai_run_milk(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/A, obj/item/bucket)
	H.face_atom(A)
	H.start_pulling(A) // held by the collar, or it walks off in the middle
	A.milk_into(H, bucket)
	H.stop_pulling()
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

/// Has H empty the milk bucket they hold into a barrel of milk. even_little: when there is nothing left to milk, too.
/proc/dwarf_ai_pour_milk(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, even_little)
	var/obj/item/reagent_containers/glass/bucket/bucket = locate() in H.held_items
	var/milk = bucket?.reagents?.get_reagent_amount(/datum/reagent/consumable/milk)
	if(!milk || (milk < DWARF_MILK_ENOUGH && !even_little))
		return FALSE
	for(var/obj/structure/barrel/barrel in oview(DWARF_HERD_SIGHT, H))
		if(dwarf_ai_takes_milk(barrel) && dwarf_ai_usable(H, controller, barrel))
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/pour_milk, barrel)
			return TRUE
	return FALSE

/proc/dwarf_ai_takes_milk(obj/structure/barrel/barrel)
	return barrel.reagents?.get_reagent_amount(/datum/reagent/consumable/milk) && barrel.reagents.total_volume < barrel.reagents.maximum_volume && barrel.is_refillable()

/datum/ai_behavior/dwarf_need/pour_milk/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/barrel/barrel)
	var/obj/item/reagent_containers/glass/bucket/bucket = locate() in H.held_items
	if(!bucket || !istype(barrel) || !dwarf_ai_takes_milk(barrel) || !dwarf_ai_wield(H, bucket))
		return FALSE
	H.limb_use(barrel, bucket)
	bucket.show_pouring(bucket, H)
	. = !!bucket.reagents.trans_to(barrel, bucket.reagents.total_volume, transfered_by = H)
	bucket.update_appearance()
	barrel.update_appearance()

// ---- feeding ----

/// Something A eats that nobody will miss: gone bad, or one of plenty. On H or in sight.
/proc/dwarf_ai_find_scraps(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/A)
	RETURN_TYPE(/obj/item)
	var/plenty = dwarf_ai_food_in_sight(H, controller, DWARF_HERD_SIGHT, DWARF_HERD_FOOD) >= DWARF_HERD_FOOD
	for(var/obj/item/I as anything in H.held_items + dwarf_ai_stowed_items(H))
		if(dwarf_ai_is_scrap(I, A, plenty))
			return I
	var/best = INFINITY
	for(var/obj/item/I in oview(DWARF_HERD_SIGHT, H))
		var/distance = get_dist(H, I)
		if(distance >= best || !isturf(I.loc) || !dwarf_ai_is_scrap(I, A, plenty) || !dwarf_ai_item_accessible(H, controller, I))
			continue
		best = distance
		. = I

/// Bones and the like are worth more in the workshops.
/proc/dwarf_ai_is_scrap(obj/item/I, mob/living/simple_animal/A, plenty)
	if(!I || isstack(I) || !A.livestock_eats(I))
		return FALSE
	var/obj/item/food/food = I
	return (istype(food) && food.rotten) || (plenty && (istype(I, /obj/item/growable) || istype(I, /obj/item/food/meat) || istype(I, /obj/item/food/slice/meat)))

/datum/ai_behavior/dwarf_need/feed_animal/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/A)
	return dwarf_ai_may_tend(H, A) && dwarf_ai_wants_feeding(A)

/datum/ai_behavior/dwarf_need/feed_animal/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/A)
	var/obj/item/scrap = dwarf_ai_find_scraps(H, controller, A)
	if(!scrap || !((scrap in H.held_items) || dwarf_ai_is_stowed(H, scrap)) || !dwarf_ai_wield(H, scrap))
		return FALSE
	H.face_atom(A)
	H.limb_act_at(A, "hold out")
	return A.livestock_eat(scrap, H)

// ---- training ----

/datum/ai_behavior/dwarf_need/train_dog/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/hostile/dog/dog)
	return istype(dog) && dog.train_asked && dwarf_ai_may_tend(H, dog)

/datum/ai_behavior/dwarf_need/train_dog/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/hostile/dog/dog)
	if(dog.training_refusal(H))
		return FALSE
	controller.blackboard[BB_DWARF_BUSY_UNTIL] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_training), H, controller, dog)
	return TRUE

/proc/dwarf_ai_run_training(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/hostile/dog/dog)
	dog.train_for_war(H)
	if(!QDELETED(controller))
		controller.blackboard[BB_DWARF_BUSY_UNTIL] = 0

#undef BB_DWARF_BUSY_UNTIL
#undef DWARF_HERD_SIGHT
#undef DWARF_HERD_FOOD
#undef DWARF_MILK_ENOUGH

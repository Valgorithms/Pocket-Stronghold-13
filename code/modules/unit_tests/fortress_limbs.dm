/// Moving limbs: people of every kind walk on them and get their whole body back, and work and blows look like the
/// tool or the weapon in hand.
/datum/unit_test/fortress_limbs/Run()
	var/turf/base = locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z)
	for(var/species in list(/datum/species/dwarf, /datum/species/goblin, /datum/species/human, /datum/species/elf))
		var/mob/living/carbon/human/walker = seen_person(base, species)
		TEST_ASSERT(walker.dna.species.limb_masks, "[species] has masks to cut its limbs with")
		TEST_ASSERT(walker.Move(get_step(walker, EAST), EAST), "[species] can take a step")
		var/obj/effect/limb_rig/person/rig = walker.limb_rig
		TEST_ASSERT(istype(rig) && rig.mode == LIMBS_GAIT, "[species] walks on moving legs")
		for(var/part in rig.pieces)
			var/obj/effect/limb_piece/piece = rig.pieces[part]
			TEST_ASSERT(istype(piece), "[species] has a piece for [part]")
		TEST_ASSERT(!walker.alpha && !(walker.appearance_flags & KEEP_TOGETHER), "Only the limbs of [species] are drawn as it walks")
		qdel(rig)
		TEST_ASSERT(walker.alpha == 255 && (walker.appearance_flags & KEEP_TOGETHER), "[species] is whole again without its limbs")
		TEST_ASSERT(isnull(walker.limb_rig), "[species] lets go of its limbs")
		qdel(walker)

	var/mob/living/carbon/human/worker = seen_person(base, /datum/species/dwarf)
	var/obj/structure/thing = allocate(/obj/structure/anvil, get_step(base, NORTH))
	var/list/jobs = list(
		/obj/item/pickaxe = "mine",
		/obj/item/shovel = "dig",
		/obj/item/axe = "chop",
		/obj/item/smithing_hammer = "hammer",
		/obj/item/chisel = "chisel",
		/obj/item/hoe = "till",
	)
	for(var/path in jobs)
		TEST_ASSERT_EQUAL(worker.limb_work_kind(thing, allocate(path)), jobs[path], "[path] is worked with as itself")
	TEST_ASSERT_EQUAL(worker.limb_work_kind(thing, null), "tinker", "Bare hands tinker with a thing")
	worker.limb_work_as("weave")
	TEST_ASSERT_EQUAL(worker.limb_work_kind(thing, null), "weave", "A job that names its work gets it")
	TEST_ASSERT_EQUAL(worker.limb_work_kind(thing, null), "tinker", "And only once")
	for(var/kind in list("mine", "dig", "chop", "hammer", "chisel", "till", "weave", "tinker", "gather", "treat", "haul", "grind"))
		TEST_ASSERT(length(limb_kept_strokes(kind, SOUTH)), "The core knows how to [kind]")
	// The view turns, so every side of a worker is at the same stroke, and a pickaxe is swung with both hands on it.
	for(var/kind in list("mine", "dig", "chop"))
		for(var/way in list(NORTH, SOUTH, WEST))
			TEST_ASSERT_EQUAL(length(limb_kept_strokes(kind, way)), length(limb_kept_strokes(kind, EAST)), "To [kind] takes as many strokes from every side")
	for(var/way in list(NORTH, SOUTH))
		worker.setDir(way)
		TEST_ASSERT(worker.limb_work_for("mine", 1 SECONDS), "Somebody swings a pickaxe")
		var/obj/effect/limb_rig/person/rig = worker.limb_rig
		TEST_ASSERT_EQUAL(rig.facing, way, "The way they face")
		for(var/list/stroke in limb_kept_strokes("mine", way))
			var/list/places = rig.work_out_pose(stroke[3])
			var/list/hands = list()
			for(var/s in list("r", "l"))
				var/matrix/fore = places["[s]_fore"]
				var/x = rig.joints.hand_x(s, way)
				var/y = rig.joints.fist_y
				hands += list(list(fore.a * x + fore.b * y + fore.c, fore.d * x + fore.e * y + fore.f))
			TEST_ASSERT(abs(hands[1][1] - hands[2][1]) < 5 && abs(hands[1][2] - hands[2][2]) < 5, "Both hands stay on the handle")
		qdel(rig)

	var/list/blows = list(
		/obj/item/sword = "slash",
		/obj/item/spear = "overhand",
		/obj/item/shield = "shield bash",
		/obj/item/dagger = "stab",
		/obj/item/zwei = "great cut",
		/obj/item/battleaxe = "cleave",
		/obj/item/warhammer = "smash",
		/obj/item/halberd = "hook",
		/obj/item/flail = "flail",
		/obj/item/club = "bash",
		/obj/item/scepter = "rap",
		/obj/item/pickaxe = "spike",
		/obj/item/magicstaff/lightingpower = "staff",
	)
	for(var/path in blows)
		var/obj/item/weapon = allocate(path)
		var/blow = weapon.limb_blow()
		TEST_ASSERT(findtext(blow, blows[path]) == 1, "[path] strikes a [blows[path]], not a [blow]")
		for(var/way in list(EAST, SOUTH, NORTH))
			TEST_ASSERT(length(limb_act_moves(blow, way, FALSE)), "The core knows the blow [blow]")
			if(weapon.limb_strike)
				TEST_ASSERT(length(limb_act_moves("[weapon.limb_strike] both", way, FALSE)), "The core knows [weapon.limb_strike] with both hands")
	TEST_ASSERT(worker.limb_blow_at(thing), "A bare fist strikes")
	TEST_ASSERT_EQUAL(worker.dir, NORTH, "Whoever strikes looks at what they strike")
	qdel(worker.limb_rig)

	// A timed job shows its work and ends it.
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(do_after), worker, 2 SECONDS, thing)
	var/obj/effect/limb_rig/person/rig = worker.limb_rig
	TEST_ASSERT(istype(rig) && rig.mode == LIMBS_WORKING, "A timed job moves the arms")
	var/deadline = world.time + 6 SECONDS
	while(worker.limb_rig?.mode == LIMBS_WORKING && world.time < deadline)
		stoplag(1)
	TEST_ASSERT(worker.limb_rig?.mode != LIMBS_WORKING, "The arms come down when the job is done")
	qdel(worker.limb_rig)
	TEST_ASSERT_EQUAL(worker.alpha, 255, "The worker is whole again")

/// Moving limbs, things done in one movement: touching and using things, eating, shooting, sitting, dancing and praying.
/datum/unit_test/fortress_limbs/uses/Run()
	// Every movement a thing asks for is one the core has.
	var/list/acts = list()
	var/list/works = list()
	for(var/atom/path as anything in subtypesof(/atom))
		if(initial(path.touch_act))
			acts[initial(path.touch_act)] = path
		if(initial(path.use_act))
			acts[initial(path.use_act)] = path
		if(initial(path.limb_work))
			works[initial(path.limb_work)] = path
	for(var/act in acts)
		TEST_ASSERT(length(limb_act_moves(act, EAST, FALSE)), "The core knows how to [act], for [acts[act]]")
	for(var/kind in works)
		TEST_ASSERT(length(limb_kept_strokes(kind, EAST)), "The core knows how to [kind], for [works[kind]]")

	var/turf/base = locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z)
	var/turf/beside = get_step(base, EAST)
	var/mob/living/carbon/human/person = seen_person(base, /datum/species/dwarf)
	var/obj/structure/closet/closet = allocate(/obj/structure/closet, beside)
	TEST_ASSERT(person.limb_touch(closet), "Touching a closet moves the arms")
	TEST_ASSERT_EQUAL(person.dir, EAST, "Whoever touches a thing looks at it")
	TEST_ASSERT(isnull(closet.limb_use_act(allocate(/obj/item/pickaxe))), "A tool is not put into a closet")
	var/obj/item/reagent_containers/glass/bucket/bucket = allocate(/obj/item/reagent_containers/glass/bucket)
	TEST_ASSERT_EQUAL(closet.limb_use_act(bucket), "put", "An empty bucket is put away")
	bucket.reagents.add_reagent(/datum/reagent/water, 10)
	TEST_ASSERT_EQUAL(closet.limb_use_act(bucket), "tip in", "A full one is tipped out")

	// A friendly hand on somebody: a hug from both, a pat from one.
	var/mob/living/carbon/human/friend = seen_person(beside, /datum/species/dwarf)
	friend.setDir(WEST)
	person.zone_selected = BODY_ZONE_CHEST
	friend.help_shake_act(person)
	var/obj/effect/limb_rig/person/hugger = person.limb_rig
	var/obj/effect/limb_rig/person/hugged = friend.limb_rig
	TEST_ASSERT(istype(hugger) && hugger.acting && istype(hugged) && hugged.acting, "Two people who face each other both hug")
	qdel(hugger)
	qdel(hugged)
	person.zone_selected = BODY_ZONE_HEAD
	friend.help_shake_act(person)
	hugger = person.limb_rig
	hugged = friend.limb_rig
	TEST_ASSERT(istype(hugger) && hugger.acting && !(istype(hugged) && hugged.acting), "A pat on the head is given by one")
	qdel(hugger)
	for(var/act in list("hug", "handshake", "touch", "pick up"))
		TEST_ASSERT(length(limb_act_moves(act, EAST, FALSE)), "The core knows how to [act]")

	// Master miners are done at once and still swing.
	person.put_in_active_hand(allocate(/obj/item/pickaxe), TRUE)
	TEST_ASSERT(!person.limb_work_start(closet, 1), "Work over at once has no rounds")
	var/obj/effect/limb_rig/person/rig = person.limb_rig
	TEST_ASSERT(istype(rig) && rig.acting, "But one swing")
	person.drop_all_held_items()
	qdel(rig)

	var/obj/item/food/meal = allocate(/obj/item/food/meat/slab)
	TEST_ASSERT_EQUAL(person.limb_work_kind(person, meal), "eat", "Food goes to one's own mouth")
	TEST_ASSERT_EQUAL(person.limb_work_kind(allocate(/mob/living/carbon/human, beside), meal), "feed", "Or to another's")

	var/obj/item/gun/crossbow/crossbow = allocate(/obj/item/gun/crossbow)
	person.put_in_active_hand(crossbow, TRUE)
	TEST_ASSERT(person.limb_take_aim(crossbow), "A loaded crossbow is held ready")
	rig = person.limb_rig
	TEST_ASSERT(rig.stance_ok(), "For as long as it is in hand")
	person.drop_all_held_items()
	TEST_ASSERT(!rig.stance_ok(), "And no longer")
	qdel(rig)

	person.limb_work_as("load")
	TEST_ASSERT(!person.limb_work_start(crossbow, 5), "Loading is over in half a second for the best")
	TEST_ASSERT_EQUAL(person.limb_rig?.mode, LIMBS_WORKING, "And still shows")
	qdel(person.limb_rig)

	// Sitting, and working in the seat.
	var/obj/structure/chair/wood/chair = allocate(/obj/structure/chair/wood, base)
	chair.setDir(EAST)
	chair.buckle_mob(person)
	TEST_ASSERT_EQUAL(person.buckled, chair, "A dwarf sits down")
	rig = person.limb_rig
	TEST_ASSERT(istype(rig) && rig.mode == LIMBS_SITTING, "With bent legs")
	chair.setDir(SOUTH)
	TEST_ASSERT_EQUAL(rig.facing, SOUTH, "A turned chair takes the sitter with it")
	var/number = person.limb_work_start(person, 2 SECONDS)
	TEST_ASSERT(number && rig.mode == LIMBS_WORKING && rig.seated(), "Who works in a chair stays seated")
	person.limb_work_stop(number)
	chair.unbuckle_mob(person)
	TEST_ASSERT(person.limb_rig?.mode != LIMBS_SITTING, "Getting up straightens the legs")
	qdel(person.limb_rig)
	chair.buckle_mob(person)
	rig = person.limb_rig
	TEST_ASSERT(person.limb_work_start(person, 2 SECONDS), "Somebody works in the chair again")
	TEST_ASSERT(rig.pose["r_short"], "With bent legs")
	chair.unbuckle_mob(person)
	TEST_ASSERT(!rig.pose["r_short"], "Which straighten when they get up in the middle of it")
	qdel(person.limb_rig)
	chair.buckle_mob(person)
	TEST_ASSERT(person.limb_work_for("load", 5 SECONDS), "Work nothing waits for shows in a chair too")
	rig = person.limb_rig
	TEST_ASSERT(rig.mode == LIMBS_WORKING && rig.pose["r_short"], "Without getting up for it")
	chair.unbuckle_mob(person)
	qdel(person.limb_rig)
	// A miner who gets up between two strokes puts the legs into the next ones.
	chair.buckle_mob(person)
	TEST_ASSERT(person.limb_work_for("mine", 10 SECONDS), "Somebody swings a pickaxe in the chair")
	rig = person.limb_rig
	stoplag(5)
	TEST_ASSERT(rig.mode == LIMBS_WORKING && !rig.pose["r_knee"], "With still legs")
	chair.unbuckle_mob(person)
	var/stepped = FALSE
	var/deadline = world.time + 5 SECONDS
	while(!stepped && world.time < deadline && rig.mode == LIMBS_WORKING)
		stoplag(1)
		stepped = !!rig.pose["r_knee"]
	TEST_ASSERT(stepped, "And with legs that join in after getting up")
	qdel(person.limb_rig)

	// Performances end by themselves, and a prayer with the next step.
	TEST_ASSERT(person.limbs_perform("dance jig", 1 SECONDS), "A dwarf dances")
	TEST_ASSERT_EQUAL(person.limb_rig.mode, LIMBS_ROUTINE, "On moving legs")
	deadline = world.time + 15 SECONDS
	while(person.limb_rig?.mode == LIMBS_ROUTINE && world.time < deadline)
		stoplag(1)
	TEST_ASSERT(person.limb_rig?.mode != LIMBS_ROUTINE, "And stops when the time is up")
	TEST_ASSERT(person.limb_work_for("pray", 10 SECONDS), "A dwarf prays")
	TEST_ASSERT_EQUAL(person.limb_rig.mode, LIMBS_WORKING, "On moving limbs")
	TEST_ASSERT(!person.limb_work_for("load", 5 SECONDS), "And does nothing else in the middle of it")
	TEST_ASSERT(person.Move(get_step(person, WEST), WEST), "And can walk on")
	TEST_ASSERT_EQUAL(person.limb_rig?.mode, LIMBS_GAIT, "With legs that walk at once")
	TEST_ASSERT(person.limbs_perform("dance jig", 10 SECONDS), "A dwarf dances again")
	TEST_ASSERT(person.Move(get_step(person, EAST), EAST), "And walks off in the middle of it")
	TEST_ASSERT_EQUAL(person.limb_rig?.mode, LIMBS_GAIT, "Without gliding away dancing")

/// Resting on the ground: getting down, shifting, eating and playing there, and what makes people get up.
/datum/unit_test/fortress_limbs/ground/Run()
	var/turf/base = locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z)
	for(var/species in list(/datum/species/dwarf, /datum/species/goblin, /datum/species/human, /datum/species/elf))
		var/mob/living/carbon/human/one = seen_person(base, species)
		TEST_ASSERT(one.rest_on_ground("legs out"), "[species] can sit on the ground")
		TEST_ASSERT_EQUAL(one.limb_rig?.low, "legs out", "[species] shows it")
		TEST_ASSERT_EQUAL(one.body_position, STANDING_UP, "[species] still counts as standing")
		qdel(one)

	var/mob/living/carbon/human/person = seen_person(base, /datum/species/dwarf)
	TEST_ASSERT(!person.rest_on_ground("upside down"), "Nobody rests in a way there is none of")
	for(var/datum/emote/living/carbon/human/ground/E as anything in subtypesof(/datum/emote/living/carbon/human/ground))
		var/key = initial(E.key)
		TEST_ASSERT(person.emote(key), "The emote [key] works")
		TEST_ASSERT_EQUAL(person.ground_rest, initial(E.way), "And [key] is a way to rest")
	stoplag(12)
	var/obj/effect/limb_rig/person/rig = person.limb_rig
	TEST_ASSERT(rig.mode == LIMBS_SITTING && rig.pose == rig.seat_pose && rig.pose["spin"], "They lie on their back at last")
	person.setDir(EAST)
	TEST_ASSERT(rig.facing == EAST && rig.pose == rig.seat_pose, "And show from the side when they turn")
	for(var/way in list("on the back", "lounging", "legs out"))
		person.rest_on_ground(way)
		stoplag(12)
		for(var/act in limb_idle_moves(way))
			if(act == "scratch" || act == "roll shoulders")
				continue
			TEST_ASSERT(person.limb_act(act), "Somebody at rest [way] can [act]")
			for(var/part in list("r_arm", "r_elbow", "l_arm", "l_elbow", "lean"))
				TEST_ASSERT_EQUAL(rig.pose[part], rig.seat_pose[part], "To [act] [way] doesn't move the [part]")
			rig.act_run++
			rig.acting = FALSE
			rig.arms_free()
			stoplag(4)

	// Hair that is set aside for a high head turns with the head.
	var/mob/living/carbon/human/tall = seen_person(base, /datum/species/human)
	tall.hairstyle = "Ponytail (High)"
	tall.update_hair()
	TEST_ASSERT(tall.rest_on_ground("on the back"), "A human lies down")
	stoplag(20)
	var/obj/effect/limb_piece/hair = tall.limb_rig.pieces["gear"]
	TEST_ASSERT(length(hair.overlays), "With hair")
	TEST_ASSERT(hair.appearance_flags & KEEP_TOGETHER, "Which is drawn as one with where it sits on the head")
	qdel(tall)

	// Meals, music and handwork go on there, other work does not.
	TEST_ASSERT(person.ground_rest_chosen("Cross-legged"), "They sit up")
	stoplag(12)
	person.limb_work_as("eat")
	var/number = person.limb_work_start(person, 2 SECONDS)
	TEST_ASSERT(number && person.ground_rest, "Somebody eats on the ground")
	person.limb_work_stop(number)
	stoplag(8)
	TEST_ASSERT(rig.mode == LIMBS_SITTING && rig.pose["r_leg"] == rig.seat_pose["r_leg"], "And sits there after")
	var/obj/item/instrument = allocate(/obj/item/chisel)
	person.put_in_active_hand(instrument, TRUE)
	TEST_ASSERT(person.rest_on_ground("lounging"), "They lean back")
	TEST_ASSERT(person.limbs_play(instrument, "strings", 45, 2 SECONDS), "And play")
	TEST_ASSERT_EQUAL(person.ground_rest, "cross-legged", "Sitting up for it")
	TEST_ASSERT(rig.mode == LIMBS_ROUTINE && rig.low, "On the ground")
	var/deadline = world.time + 15 SECONDS
	while(rig.mode == LIMBS_ROUTINE && world.time < deadline)
		stoplag(1)
	TEST_ASSERT(rig.mode == LIMBS_SITTING && rig.low, "Where they stay")
	// The same with no limbs made yet, as when somebody comes near who had been away.
	stoplag(12)
	person.rise_from_ground(TRUE)
	qdel(person.limb_rig)
	person.ground_rest = "cross-legged"
	TEST_ASSERT(person.limbs_play(instrument, "strings", 45, 1 SECONDS) && person.limb_rig?.low, "Fresh limbs play on the ground too")
	person.ground_rest = null
	qdel(person.limb_rig)
	stoplag(12)
	person.drop_all_held_items()
	person.put_in_active_hand(allocate(/obj/item/pickaxe), TRUE)
	TEST_ASSERT(person.rest_on_ground(), "They sit once more")
	person.limb_work_quick(get_step(person, NORTH), 1)
	TEST_ASSERT(!person.ground_rest, "One quick swing of a pick brings them up as well")
	person.drop_all_held_items()
	person.rest_on_ground()
	var/watch = person.ground_rest_number
	person.rise_from_ground(TRUE)
	person.rest_on_ground()
	TEST_ASSERT_EQUAL(person.ground_rest_number, watch + 1, "Sitting down again ends the watch before it")
	stoplag(6)
	rig = person.limb_rig
	person.limb_work_as("mine")
	number = person.limb_work_start(get_step(person, NORTH), 2 SECONDS)
	TEST_ASSERT(number && !person.ground_rest && !rig.low, "Nobody mines sitting")
	person.limb_work_stop(number)
	person.drop_all_held_items()

	// What makes them get up.
	stoplag(6)
	TEST_ASSERT(person.rest_on_ground(), "They sit down again")
	TEST_ASSERT(person.Move(get_step(person, EAST), EAST), "And walk off")
	TEST_ASSERT(!person.ground_rest && person.limb_rig?.mode == LIMBS_GAIT, "On their feet")
	stoplag(12)
	TEST_ASSERT(person.rest_on_ground("kneeling"), "They kneel")
	person.apply_damage(5, BRUTE)
	TEST_ASSERT(!person.ground_rest, "And jump up when they are hurt")
	TEST_ASSERT(person.rest_on_ground("knees up"), "They sit")
	person.set_resting(TRUE)
	TEST_ASSERT(!person.ground_rest && !person.rest_on_ground(), "Lying down is something else")
	person.set_resting(FALSE, TRUE, TRUE)
	var/obj/structure/chair/wood/chair = allocate(/obj/structure/chair/wood, person.loc)
	TEST_ASSERT(person.rest_on_ground("knees up"), "They sit by a chair")
	chair.buckle_mob(person)
	TEST_ASSERT(!person.ground_rest && !person.limb_rig?.low, "And then in it")
	chair.unbuckle_mob(person)
	TEST_ASSERT(person.rest_on_ground("knees up"), "They sit on the ground again")
	stoplag(12)
	TEST_ASSERT(person.ground_rest_chosen("Get up"), "And get up")
	deadline = world.time + 5 SECONDS
	while(person.limb_rig && !person.limb_rig.breathing && world.time < deadline)
		stoplag(1)
	TEST_ASSERT(person.limb_rig?.breathing && !person.limb_rig.low && limbs_own_alpha(person) == 255, "To stand and breathe as before")

/// What people do by the way: talking, dressing, handling fires and lids, standing about.
/datum/unit_test/fortress_limbs/habits/Run()
	for(var/act in list("talk", "whisper", "shout", "nod", "point", "point out", "hat", "mask", "shoes", "gloves", "pull on", "draw back", "draw hip",
		"reach", "put", "put low", "give", "hold out", "pick up", "lift lid", "open door", "turn knob", "warm hands", "cup hands", "take down", "beat",
		"bow head", "breathe", "shift weight", "look round", "scratch", "roll shoulders", "laugh", "chuckle", "shrug", "shiver", "gasp", "cough"))
		TEST_ASSERT(length(limb_act_moves(act, EAST, FALSE)), "The core knows how to [act]")
	for(var/kind in list("climb", "lift", "press", "choke", "struggle", "dress", "give", "sew", "search", "pray", "crank", "treat", "sweep", "scrub", "pull on", "hat",
		"gloves", "shoes"))
		TEST_ASSERT(length(limb_kept_strokes(kind, EAST)), "The core knows how to [kind] for a while")

	var/turf/base = locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z)
	var/turf/beside = get_step(base, EAST)
	var/mob/living/carbon/human/person = seen_person(base, /datum/species/dwarf)
	var/mob/living/carbon/human/friend = seen_person(beside, /datum/species/dwarf)

	// Two people chat: they turn to each other, and both move.
	person.setDir(NORTH)
	person.limbs_chat(friend)
	TEST_ASSERT(moved(person) && moved(friend), "Both sides of a chat move")
	TEST_ASSERT(person.dir == EAST && friend.dir == WEST, "And look at each other")

	// Clothes and belts.
	var/obj/item/clothing/head/helmet = allocate(/obj/item/clothing/head/light_plate)
	TEST_ASSERT(person.equip_to_slot_if_possible(helmet, ITEM_SLOT_HEAD, FALSE, TRUE, FALSE, TRUE), "A helmet is put on")
	TEST_ASSERT(moved(person), "With the hands to the head")
	TEST_ASSERT(person.dropItemToGround(helmet), "And taken off")
	TEST_ASSERT(moved(person), "The same way")
	person.equip_to_slot(helmet, ITEM_SLOT_HEAD, TRUE)
	TEST_ASSERT(!moved(person), "An outfit people arrive in is not put on piece by piece")

	// Work is not cut short by a word.
	var/number = person.limb_work_start(friend, 5 SECONDS)
	TEST_ASSERT(number, "Work shows")
	TEST_ASSERT(!person.limb_aside("talk"), "Whoever works goes on working")
	person.limb_work_stop(number)
	qdel(person.limb_rig)

	// A campfire.
	var/obj/structure/campfire/fire = allocate(/obj/structure/campfire, beside)
	TEST_ASSERT_EQUAL(fire.limb_use_act(allocate(/obj/item/log)), "put low", "Wood is laid on a fire")
	var/obj/item/reagent_containers/glass/cooking_pot/pot = allocate(/obj/item/reagent_containers/glass/cooking_pot)
	pot.reagents.add_reagent(/datum/reagent/water, 10)
	TEST_ASSERT_EQUAL(fire.limb_use_act(pot), "put low", "A full pot is hung over it, not emptied on it")
	TEST_ASSERT(isnull(fire.limb_touch_act()), "Nobody warms their hands at a cold one")
	fire.fuel = 10
	fire.set_burning(TRUE)
	TEST_ASSERT_EQUAL(fire.limb_touch_act(), "warm hands", "But at a burning one they do")

	// Keys turn, tools don't.
	var/obj/structure/closet/closet = allocate(/obj/structure/closet, beside)
	TEST_ASSERT_EQUAL(closet.limb_use_act(allocate(/obj/item/key)), "turn knob", "A key turns in a lock")

	// Building at a workshop looks like its trade.
	TEST_ASSERT_EQUAL(person.limb_work_kind(allocate(/obj/structure/crafter/tailor_table, beside), null), "sew", "A tailor sews")
	TEST_ASSERT_EQUAL(person.limb_work_kind(allocate(/obj/structure/crafter/carpenter_table, beside), null), "saw", "A carpenter saws")

	// Standing about: not at once, and not while walking.
	person.limb_stepped_at = world.time
	for(var/i in 1 to 40)
		TEST_ASSERT(!person.limb_idle(), "Nobody fidgets who has just arrived")
	person.limb_stepped_at = world.time - 1 MINUTES
	var/fidgets = FALSE
	for(var/i in 1 to 200)
		if(person.limb_idle())
			fidgets = TRUE
			break
	TEST_ASSERT(fidgets && moved(person), "Whoever stands about moves now and then")

/// Whoever stands about breathes, until they do something, and is as solid as before to whoever asks.
/datum/unit_test/fortress_limbs/breath/Run()
	var/turf/base = locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z)
	for(var/species in list(/datum/species/dwarf, /datum/species/goblin, /datum/species/human, /datum/species/elf))
		var/mob/living/carbon/human/person = seen_person(base, species)
		TEST_ASSERT(person.limb_stands_about(), "[species] stands about")
		var/deadline
		stoplag(1)
		deadline = world.time + 5 SECONDS
		while((person.flags_1 & OVERLAY_QUEUED_1) && world.time < deadline) // their clothes and body come with the overlay subsystem, late on a busy machine
			stoplag(1)
		person.limbs_live()
		var/obj/effect/limb_rig/rig = person.limb_rig
		TEST_ASSERT(rig?.breathing && rig.mode == LIMBS_IDLE, "[species] breathes")
		TEST_ASSERT(!person.alpha && limbs_own_alpha(person) == 255 && person.can_track(), "And is no less solid for it")
		var/icon/flat = getFlatIcon(person)
		TEST_ASSERT(flat.GetPixel(16, 16), "A picture taken of them shows them")
		// A browser page that comes later is told of the breath that goes on.
		var/obj/effect/limb_rig/person/dweller/shown = rig
		var/datum/discord_activity/ps13/pages = discord_activity()
		deadline = world.time + 5 SECONDS
		while(!rig.loop_running && world.time < deadline)
			stoplag(1)
		var/watched_until = pages.limbs_watched_until
		pages.limbs_watched_until = world.time + 1 MINUTES
		shown.page_begin()
		TEST_ASSERT_EQUAL(length(shown.page_moves["torso"]), 6, "A page is told how the chest goes round")
		pages.limbs_watched_until = watched_until
		person.setDir(EAST)
		TEST_ASSERT_EQUAL(rig.facing, EAST, "They turn on the spot")
		TEST_ASSERT(person.limb_act("wave") && !rig.breathing, "A wave takes the place of the breath")
		deadline = world.time + 6 SECONDS
		while(!rig.breathing && !QDELETED(rig) && world.time < deadline)
			stoplag(1)
		TEST_ASSERT(rig.breathing && person.limb_rig == rig, "And they breathe on after it")
		person.limbs_step(1, 0)
		TEST_ASSERT(!rig.breathing && rig.mode == LIMBS_GAIT, "A step ends it as well")
		deadline = world.time + 6 SECONDS
		while(!rig.breathing && !QDELETED(rig) && world.time < deadline)
			stoplag(1)
		TEST_ASSERT(rig.breathing, "They breathe again where they stop")
		person.set_lying_angle(90)
		person.set_body_position(LYING_DOWN)
		stoplag(5)
		TEST_ASSERT(!person.limb_rig && person.alpha == 255, "Whoever lies down is one picture again")
		TEST_ASSERT(!person.limb_stands_about(), "And doesn't stand about")
		qdel(person)

/// Creatures: those on two legs walk and strike with limbs cut from their picture, the others have moving pictures.
/datum/unit_test/fortress_limbs/creatures/Run()
	var/turf/base = locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z)
	var/turf/beside = get_step(base, EAST)
	for(var/path in list(
		/mob/living/simple_animal/hostile/troll,
		/mob/living/simple_animal/hostile/retaliate/kobold,
		/mob/living/simple_animal/hostile/retaliate/plumpman,
		/mob/living/simple_animal/hostile/undead,
		/mob/living/simple_animal/hostile/undead/zombie,
		/mob/living/simple_animal/hostile/bear,
	))
		var/mob/living/simple_animal/beast = seen_beast(base, path)
		for(var/part in list("torso", "head", "r_upper", "r_fore", "l_upper", "l_fore", "r_thigh", "r_shin", "l_thigh", "l_shin", "fill", "solid", "shadow"))
			TEST_ASSERT(limb_has_state(beast.limb_masks, part), "The masks of [path] have the [part]")
		for(var/act in beast.limb_blows + beast.limb_fidgets)
			for(var/way in list(EAST, SOUTH, NORTH))
				TEST_ASSERT(length(limb_act_moves(act, way, FALSE)), "[path] knows how to [act]")
		TEST_ASSERT(beast.Move(beside, EAST), "[path] can take a step")
		var/obj/effect/limb_rig/rig = beast.limb_rig
		TEST_ASSERT(istype(rig) && rig.mode == LIMBS_GAIT && !beast.alpha, "[path] walks on moving legs")
		qdel(rig)
		TEST_ASSERT_EQUAL(beast.alpha, 255, "[path] is whole again without its limbs")
		beast.do_attack_animation(base)
		TEST_ASSERT_EQUAL(beast.dir, WEST, "[path] looks at what it strikes")
		TEST_ASSERT(moved(beast), "[path] strikes with its limbs")
		beast.limb_act(beast.limb_blows[1])
		beast.death()
		TEST_ASSERT(QDELETED(beast) || !beast.limb_rig, "A dead [path] lies there as one picture")
		beast.limb_act(beast.limb_blows[1])
		TEST_ASSERT(QDELETED(beast) || !beast.limb_rig, "And strikes no more")
		qdel(beast)

	// Those that stand about look around as well, and the big beasts do all of it.
	for(var/path in list(/mob/living/simple_animal/goat/m, /mob/living/simple_animal/goat/f, /mob/living/simple_animal/sheep/m, /mob/living/simple_animal/sheep/f, /mob/living/simple_animal/chicken, /mob/living/simple_animal/pet/cat, /mob/living/simple_animal/pet/cat/kitten))
		var/mob/living/simple_animal/beast = seen_beast(base, path)
		TEST_ASSERT(beast.creature_plays("look"), "[path] ([beast.icon_state]) looks around")
		qdel(beast)
	for(var/kind in list("dragon", "hydra", "roc", "bronze colossus", "titan"))
		var/mob/living/simple_animal/hostile/beast = seen_beast(base, megabeast_path(kind))
		for(var/act in list("attack", "idle"))
			TEST_ASSERT(beast.creature_plays(act), "[kind] ([beast.icon_state]) has a picture for [act]")
		qdel(beast)
	for(var/act in list("breath", "look"))
		TEST_ASSERT(limb_has_state('dwarfs/icons/mob/dragon.dmi', "dragon_[act]"), "The dragon has a picture for [act]")
	for(var/plan in list("spider", "blob", "brute"))
		for(var/act in list("attack", "idle"))
			TEST_ASSERT(limb_has_state('dwarfs/icons/mob/megabeasts.dmi', "forgotten_[plan]_[act]"), "The forgotten [plan] has a picture for [act]")

	// Name of the picture = whether it strikes and whether it passes the time.
	var/list/drawn = list(
		/mob/living/simple_animal/goat/m = list(TRUE, TRUE),
		/mob/living/simple_animal/goat/f = list(TRUE, TRUE),
		/mob/living/simple_animal/goat/baby = list(TRUE, TRUE),
		/mob/living/simple_animal/sheep/m = list(TRUE, TRUE),
		/mob/living/simple_animal/sheep/f = list(TRUE, TRUE),
		/mob/living/simple_animal/sheep/lamb = list(TRUE, TRUE),
		/mob/living/simple_animal/chicken = list(FALSE, TRUE),
		/mob/living/simple_animal/chicken/baby = list(FALSE, TRUE),
		/mob/living/simple_animal/pet/cat = list(FALSE, TRUE),
		/mob/living/simple_animal/pet/cat/kitten = list(FALSE, TRUE),
		/mob/living/simple_animal/hostile/giant_spider = list(TRUE, TRUE),
		/mob/living/simple_animal/hostile/retaliate/furmogus = list(TRUE, FALSE),
		/mob/living/simple_animal/hostile/cave_dragon = list(TRUE, TRUE),
	)
	for(var/path in drawn)
		var/mob/living/simple_animal/beast = seen_beast(base, path)
		TEST_ASSERT(length(icon_states(icon(beast.icon, beast.icon_state, moving = TRUE))), "[path] ([beast.icon_state]) has a picture for walking")
		TEST_ASSERT_EQUAL(beast.creature_plays("attack"), drawn[path][1], "[path] ([beast.icon_state]) strikes as it should")
		TEST_ASSERT_EQUAL(beast.creature_plays("idle"), drawn[path][2], "[path] ([beast.icon_state]) passes the time as it should")
		beast.passing_time = TRUE
		TEST_ASSERT(beast.Move(beside, EAST), "[path] can take a step")
		TEST_ASSERT(!beast.passing_time && !beast.limb_rig, "[path] stops grazing or the like to walk")
		TEST_ASSERT(beast.glide_size < 32, "[path] walks to the next tile and doesn't dart there")
		qdel(beast)

	// A look that changes in the middle of a walk shows at once, also when its pieces were cut before.
	var/mob/living/simple_animal/hostile/bear/walker = seen_beast(base, /mob/living/simple_animal/hostile/bear)
	var/obj/effect/limb_rig/rig = walker.limbs()
	var/datum/limb_outfit/plain = rig.outfit
	TEST_ASSERT(plain.icon || plain.cut(TRUE), "The look of a bear can be cut")
	plain.ready = 0
	qdel(rig)
	walker.overlays += image('icons/effects/blood.dmi', "splatter1")
	walker.Move(beside, EAST)
	rig = walker.limb_rig
	TEST_ASSERT(rig?.mode == LIMBS_GAIT && rig.outfit != plain && !rig.cut_up, "The bear sets out with blood on it")
	walker.overlays.Cut()
	walker.limbs_dress()
	TEST_ASSERT_EQUAL(rig.outfit, plain, "The limbs know that it is clean")
	TEST_ASSERT(!rig.cut_up && length(rig.source?.overlays) == 1, "A bear cleaned in the middle of a walk is clean at once")
	TEST_ASSERT(rig.cuts_due, "The cut pieces wait for the end of the walk")
	rig.settle()
	TEST_ASSERT(rig.cut_up, "And take over when it ends")

/// Whoever sets off in the middle of something walks at once instead of gliding.
/datum/unit_test/fortress_limbs/setting_off/Run()
	var/turf/base = locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y + 1, run_loc_floor_bottom_left.z)
	for(var/before in list("breathe", "wave", "slash", "fidget", "timed work"))
		var/mob/living/carbon/human/H = seen_person(base, /datum/species/dwarf)
		H.setDir(SOUTH)
		switch(before)
			if("fidget")
				H.limb_stepped_at = 1
				for(var/i in 1 to 2000)
					if(H.limb_idle())
						break
			if("timed work")
				H.limb_work_start(base, 5 SECONDS)
			else
				H.limb_act(before)
		var/obj/effect/limb_rig/person/rig = H.limb_rig
		TEST_ASSERT(istype(rig) && rig.mode != LIMBS_IDLE && rig.mode != LIMBS_GAIT, "The limbs are at it: [before]")
		TEST_ASSERT(H.Move(get_step(base, EAST), EAST), "And a step comes")
		TEST_ASSERT(rig.mode == LIMBS_GAIT && rig.facing == EAST && !rig.acting, "After [before] the body turns and the legs walk at once")
		qdel(H)

	// The arms finish what they are at when the body does not turn, but a fidget ends.
	for(var/fidget in list(FALSE, TRUE))
		var/mob/living/carbon/human/H = seen_person(base, /datum/species/dwarf)
		H.setDir(EAST)
		H.limb_act("wave")
		var/obj/effect/limb_rig/person/rig = H.limb_rig
		rig.act_idle = fidget
		H.Move(get_step(base, EAST), EAST)
		TEST_ASSERT_EQUAL(rig.mode, LIMBS_GAIT, "Somebody who waves walks off")
		TEST_ASSERT_EQUAL(!!rig.acting, !fidget, fidget ? "A movement that means nothing ends there" : "Waving on")
		qdel(H)

/// A step is drawn for as long as it takes until the next one, so nobody darts, stops or jumps on their way.
/datum/unit_test/fortress_limbs/even_steps
	/// When the one watched took each step, and how long BYOND draws it.
	var/list/steps = list()

/datum/unit_test/fortress_limbs/even_steps/proc/watch(mob/living/walker)
	steps.Cut()
	RegisterSignal(walker, COMSIG_MOVABLE_MOVED, PROC_REF(stepped), override = TRUE)

/datum/unit_test/fortress_limbs/even_steps/proc/stepped(mob/living/walker)
	SIGNAL_HANDLER
	// When the server falls behind, every step is drawn slower by this much to fit the player's clock.
	steps += list(list(world.time, world.icon_size / walker.glide_size * world.tick_lag * GLOB.glide_size_multiplier))

/// How many of the steps watched were drawn for as long as they took, give or take a tick. Returns list(those, all).
/datum/unit_test/fortress_limbs/even_steps/proc/even()
	. = list(0, max(0, length(steps) - 1))
	for(var/i in 1 to length(steps) - 1)
		if(abs(steps[i + 1][1] - steps[i][1] - steps[i][2]) <= world.tick_lag)
			.[1]++

/datum/unit_test/fortress_limbs/even_steps/Run()
	var/turf/base = run_loc_floor_bottom_left
	var/turf/goal = locate(run_loc_floor_top_right.x, base.y, base.z)

	// An animal sent somewhere, from its first step on.
	var/mob/living/simple_animal/goat/goat = allocate(/mob/living/simple_animal/goat, base)
	goat.toggle_ai(AI_OFF)
	watch(goat)
	goat.set_off_to(goal, 0, 3)
	var/until = world.time + 6 SECONDS
	UNTIL(goat.loc == goal || world.time > until)
	goat.stop_walking()
	var/list/found = even()
	TEST_ASSERT(goat.loc == goal && found[2] >= 3, "A goat goes where it is sent")
	TEST_ASSERT(found[1] >= found[2] - 1, "And walks evenly: [found[1]] of [found[2]] steps, [json_encode(steps)]")
	qdel(goat)

	// A creature that takes its steps one by one.
	var/mob/living/simple_animal/hostile/retaliate/kobold/kobold = allocate(/mob/living/simple_animal/hostile/retaliate/kobold, base)
	kobold.toggle_ai(AI_OFF)
	TEST_ASSERT(kobold.step_nearer(goal, 0, 4), "A kobold takes a step")
	TEST_ASSERT_EQUAL(kobold.glide_size, DELAY_TO_GLIDE_SIZE(4), "And is drawn on its way until the next")
	qdel(kobold)

	// Somebody the game plays.
	var/mob/living/carbon/human/walker = seen_person(base, /datum/species/dwarf)
	QDEL_NULL(walker.ai_controller)
	var/datum/ai_controller/dwarf/mind = new(walker)
	var/datum/ai_movement/legs = SSai_movement.movement_types[/datum/ai_movement/dwarf]
	mind.set_ai_status(AI_STATUS_OFF) // only its legs
	mind.current_movement_target = goal
	mind.max_target_distance = 0
	watch(walker)
	legs.start_moving_towards(mind, goal)
	until = world.time + 10 SECONDS
	UNTIL(walker.loc == goal || world.time > until)
	legs.stop_moving_towards(mind)
	found = even()
	TEST_ASSERT(walker.loc == goal && found[2] >= 3, "Somebody the game plays goes there")
	TEST_ASSERT(found[1] >= found[2] - 1, "And doesn't stop between steps: [found[1]] of [found[2]] steps, [json_encode(steps)]")

	// Somebody swaps places with them: that was their step.
	var/mob/living/carbon/human/other = seen_person(get_step(goal, WEST), /datum/species/dwarf)
	other.a_intent = INTENT_HELP
	walker.a_intent = INTENT_HELP
	mind.movement_cooldown = 0
	other.Move(goal, EAST)
	TEST_ASSERT(other.loc == goal && walker.loc == get_step(goal, WEST), "Two people swap places")
	TEST_ASSERT(!COOLDOWN_FINISHED(mind, movement_cooldown), "Whoever was moved rests before their own next step")
	var/turf/middle = walker.loc
	mind.movement_path = list(goal, middle)
	dwarf_ai_rejoin_way(mind)
	TEST_ASSERT_EQUAL(length(mind.movement_path), 2, "They go on by a way that begins beside them")
	mind.movement_path = list(middle, goal)
	dwarf_ai_rejoin_way(mind)
	TEST_ASSERT_EQUAL(mind.movement_path[1], goal, "And don't wait for the tile they are on")
	mind.movement_path = list(base)
	dwarf_ai_rejoin_way(mind)
	TEST_ASSERT(!mind.movement_path, "Nor jump to one further off")
	qdel(mind)
	qdel(other)

	// Moved again halfway through a step.
	walker.forceMove(base)
	walker.set_glide_size(DELAY_TO_GLIDE_SIZE(0.8 SECONDS))
	walker.glide_x = walker.glide_y = 0
	walker.Move(get_step(base, EAST), EAST)
	TEST_ASSERT_EQUAL(walker.glide_x, -world.icon_size, "A step is drawn from the tile before")
	stoplag(0.4 SECONDS)
	walker.Move(base, WEST)
	TEST_ASSERT(walker.glide_x > 0 && walker.glide_x < world.icon_size, "And back from where they were seen, not from [walker.glide_x]")
	stoplag(1 SECONDS)
	walker.Move(get_step(base, EAST), EAST)
	walker.Move(get_step(walker, EAST), EAST)
	TEST_ASSERT_EQUAL(walker.glide_x, 0, "Two tiles at once are too far for BYOND")
	TEST_ASSERT(!walker.pixel_w && !walker.pixel_z, "And they end up on their tile")
	stoplag(1 SECONDS)
	var/turf/aside = get_step(walker, WEST)
	walker.shoved_to(aside, 2)
	TEST_ASSERT(walker.loc == aside && walker.glide_size == DELAY_TO_GLIDE_SIZE(2) && walker.glide_x == world.icon_size, "Whoever is shoved aside slides there")

/// A tool carried head down works head first.
/datum/unit_test/fortress_limbs/tools/Run()
	for(var/tool in list(/obj/item/shovel, /obj/item/axe, /obj/item/pickaxe))
		for(var/way in list(EAST, WEST))
			var/mob/living/carbon/human/H = seen_person(run_loc_floor_bottom_left, /datum/species/dwarf)
			H.setDir(way)
			var/hand = way == EAST ? RIGHT_HANDS : LEFT_HANDS // the near one
			var/s = way == EAST ? "r" : "l"
			H.put_in_hand(allocate(tool, H.loc), hand)
			H.swap_hand(hand)
			TEST_ASSERT(H.limb_work_for("dig", 5 SECONDS, way == WEST), "Somebody with [tool] can dig")
			var/obj/effect/limb_rig/rig = H.limb_rig
			var/list/hold = rig.holds["[s]"]
			TEST_ASSERT(hold, "And has hold of it")
			// In the pictures seen from the near side the head lies ahead of the hand and below it.
			var/ahead = way == EAST ? 1 : -1
			var/matrix/M = rig.held_pointed(s, hold, list(0, 0), 0, 1, 0, 1)
			var/list/head = limb_put(M, hold[1] + 4 * ahead, hold[2] - 3)
			TEST_ASSERT(head[1] * ahead > 3, "[tool] pointed ahead has its head there, not [head[1] * ahead]")
			qdel(H)

/// A creature that only does what the test has it do, which the game takes to be watched by a player.
/datum/unit_test/fortress_limbs/proc/seen_beast(turf/T, path)
	var/mob/living/simple_animal/beast = allocate(path, T)
	beast.toggle_ai(AI_OFF)
	beast.wander = FALSE
	beast.stop_automated_movement = TRUE
	beast.limbs_watched = TRUE
	beast.limbs_watched_at = world.time + 1 HOURS
	beast.limbs_after = 0
	return beast

/// TRUE when H's limbs play a movement. Ends it.
/datum/unit_test/fortress_limbs/proc/moved(mob/living/H)
	var/obj/effect/limb_rig/person/rig = H.limb_rig
	. = istype(rig) && rig.acting
	qdel(rig)

/// Somebody of a species whom the game takes to be watched by a player.
/datum/unit_test/fortress_limbs/proc/seen_person(turf/T, species)
	var/mob/living/carbon/human/H = allocate(/mob/living/carbon/human, T)
	H.set_species(species)
	H.limbs_watched = TRUE
	H.limbs_watched_at = world.time + 1 HOURS
	H.limb_stepped_at = world.time + 1 HOURS // nor do they fidget
	GLOB.dwarf_list -= H // twice a minute the game gives dwarves nobody plays a will of their own, and they stroll off
	return H

/// Sneaking (dwarfs/code/modules/adventure/sneaking.dm): who notices whom, what foes do about somebody
/// they don't see, the first blow and companions.
/datum/unit_test/adventure_sneaking
	/// The light the level had before.
	var/was_colour
	var/was_light = 0

/datum/unit_test/adventure_sneaking/proc/person(datum/adventure_state/A, dx, dy, level = SKILL_LEVEL_NONE)
	var/mob/living/carbon/human/H = adventure_make_person(A.at(dx, dy), "dwarf", MALE, "Sneak [dx] [dy]", /datum/outfit/dwarf/swordsdwarf)
	H.set_experience(/datum/skill/ambush, SKILL_EXP_LIST[level], TRUE)
	allocated += H
	return H

/// Chance that foe notices H, who walks, when it looks in direction.
/datum/unit_test/adventure_sneaking/proc/chance(mob/living/carbon/human/H, mob/living/foe, direction)
	foe.setDir(direction)
	H.sneak.moved_at = world.time
	return H.sneak.chance_for(foe, list())

/datum/unit_test/adventure_sneaking/Run()
	var/datum/adventure_state/A = adventure_level("ruin")
	var/mob/living/carbon/human/H = person(A, 0, 0)
	var/mob/living/simple_animal/hostile/undead/foe = A.spawn_foe("skeleton", A.at(0, 5))
	foe.toggle_ai(AI_OFF)
	foe.setDir(SOUTH)
	TEST_ASSERT(foe.CanAttack(H), "somebody who walks upright is a target")
	TEST_ASSERT(H.start_sneaking(), "they sneak")
	STOP_PROCESSING(SSprocessing, H.sneak) // the test says when they look
	TEST_ASSERT(H.sneak.known_to(foe) && foe.CanAttack(H), "whoever watched them do it still knows")
	TEST_ASSERT_EQUAL(H.sneak.shown, "noticed", "and the eye is open")
	H.stop_sneaking()
	TEST_ASSERT(!H.sneak && !H.has_alert("sneaking"), "they stand up again")
	foe.setDir(NORTH)
	foe.vision_range = 3 // too far off to see it
	H.start_sneaking()
	STOP_PROCESSING(SSprocessing, H.sneak)
	foe.vision_range = 9
	TEST_ASSERT(H.unnoticed_by(foe) && !foe.CanAttack(H), "unseen, they are no target")
	TEST_ASSERT_EQUAL(H.sneak.shown, "hidden", "and the eye is shut")
	TEST_ASSERT_EQUAL(H.limb_gait(1), "sneak", "they go bent low")
	TEST_ASSERT(H.has_movespeed_modifier(/datum/movespeed_modifier/sneaking), "and slowly")

	// Facing, distance, walls, light, skill and noise.
	var/area/sky = get_area(H)
	was_colour = sky.base_lighting_color
	was_light = sky.base_lighting_alpha
	sky.set_base_lighting("#6f84bd", 145)
	var/night = H.sneak.seen_from()
	sky.set_base_lighting("#ffffff", 255)
	TEST_ASSERT(night < H.sneak.seen_from(), "they are seen from less far at night")
	H.set_storey(-1)
	var/dark = H.sneak.seen_from()
	TEST_ASSERT(dark < night, "and least in the dark under the ground")
	var/obj/item/flashlight/fueled/torch/lit/torch = new(H.loc)
	H.put_in_hands(torch)
	TEST_ASSERT(H.sneak.seen_from() > dark, "unless they carry a torch")
	qdel(torch)
	H.set_storey(0)
	H.forceMove(A.at(0, 1))
	var/near = chance(H, foe, SOUTH)
	TEST_ASSERT(near > chance(H, foe, EAST), "it sees better ahead than aside")
	TEST_ASSERT_EQUAL(chance(H, foe, NORTH), 0, "and nothing behind it")
	H.forceMove(A.at(0, 0))
	TEST_ASSERT(chance(H, foe, SOUTH) < near, "less from further off")
	var/untaught = chance(H, foe, SOUTH)
	H.set_experience(/datum/skill/ambush, SKILL_EXP_LIST[SKILL_LEVEL_MASTER], TRUE)
	TEST_ASSERT(chance(H, foe, SOUTH) < untaught / 2, "skill keeps them hidden")
	H.set_experience(/datum/skill/ambush, 0, TRUE)
	H.sneak.moved_at = -INFINITY
	TEST_ASSERT(H.sneak.chance_for(foe, list()) < untaught, "and so does holding still")
	var/turf/between = A.at(0, 3)
	between.ChangeTurf(/turf/closed/wall/stone)
	TEST_ASSERT_EQUAL(chance(H, foe, SOUTH), 0, "nobody sees through a wall")
	H.sneak.on_say()
	TEST_ASSERT_EQUAL(chance(H, foe, SOUTH), 0, "nor hears far through it")
	between.ChangeTurf(/turf/open/floor/dirt/grass)
	TEST_ASSERT(chance(H, foe, NORTH) > 0, "but it hears talk behind its back")
	H.sneak.loud_until = 0
	var/obj/structure/storey/dug/cell = new(A.at(8, 8), -1) // with a piece of it anywhere there are storeys
	H.set_storey(1)
	TEST_ASSERT(!H.sneak.watches(foe), "nobody notices who is on another storey")
	H.set_storey(0)
	qdel(cell)
	foe.waiting = TRUE
	foe.post_sight = 3
	TEST_ASSERT_EQUAL(chance(H, foe, SOUTH), 0, "one that sees no further than three steps notices nobody at five")
	foe.waiting = FALSE

	// Right in front of it.
	H.forceMove(A.at(0, 4))
	TEST_ASSERT_EQUAL(chance(H, foe, SOUTH), 100, "next to it, it always sees them")
	H.sneak.process(1)
	TEST_ASSERT(H.sneak.known_to(foe) && H.sneak.shown == "noticed", "so it does, and they are told")
	foe.setDir(NORTH)
	for(var/ref in H.sneak.noticed)
		H.sneak.noticed[ref] = world.time
	H.sneak.moved_at = -INFINITY
	H.sneak.process(1)
	TEST_ASSERT(H.unnoticed_by(foe), "it loses them after a while")
	TEST_ASSERT_EQUAL(H.sneak.shown, "hidden", "and the eye shuts")

	// Behind its back they strike hard and never miss.
	var/obj/item/sword = dwarf_ai_weapon(H)
	TEST_ASSERT(sword && dwarf_ai_wield(H, sword), "sword in hand")
	foe.maxHealth = 5000
	foe.health = 5000
	H.a_intent = INTENT_HARM
	var/most_plain = 0
	H.sneak.noticed[WEAKREF(foe)] = world.time + 1 MINUTES
	for(var/i in 1 to 12)
		var/before = foe.health
		sword.attack(foe, H)
		most_plain = max(most_plain, before - foe.health)
	TEST_ASSERT(most_plain > 0, "plain blows land")
	var/learned = H.get_skill_exp(/datum/skill/ambush)
	for(var/i in 1 to 6)
		H.sneak.noticed.Cut()
		var/before = foe.health
		sword.attack(foe, H)
		TEST_ASSERT(before - foe.health > most_plain * 1.3, "a blow from hiding always lands, and harder ([before - foe.health], plain [most_plain])")
		TEST_ASSERT(H.sneak.known_to(foe) && foe.CanAttack(H), "and then it knows")
	TEST_ASSERT_EQUAL(H.hidden_blow, 1, "the next one is plain")
	TEST_ASSERT(H.get_skill_exp(/datum/skill/ambush) > learned, "it teaches them something")

	// A goblin at home.
	foe.moveToNullspace()
	var/mob/living/carbon/human/goblin = A.spawn_foe("goblin", A.at(6, 0))
	A.give_post(goblin, EAST)
	var/datum/ai_controller/goblin/home/mind = goblin.ai_controller
	mind.set_ai_status(AI_STATUS_OFF)
	H.forceMove(A.at(2, 0))
	TEST_ASSERT(!length(mind.seen()), "a goblin overlooks them too")
	H.sneak.notice(goblin)
	TEST_ASSERT(H in mind.seen(), "until it notices")
	mind.choose_foe()
	TEST_ASSERT_EQUAL(mind.blackboard[BB_GOBLIN_ATTACK_TARGET], H, "and goes for them")

	// A companion sneaks along and leaves alone who noticed nobody.
	H.sneak.noticed.Cut()
	var/mob/living/carbon/human/friend = person(A, 1, 0)
	A.add_companion(friend)
	friend.ai_controller.set_ai_status(AI_STATUS_OFF)
	sneak_along(friend, H)
	TEST_ASSERT(friend.sneak?.leader == H, "a companion sneaks along")
	STOP_PROCESSING(SSprocessing, friend.sneak)
	friend.sneak.noticed.Cut()
	TEST_ASSERT(!(goblin in dwarf_ai_threats(friend, 10)), "and starts no fight")
	H.sneak.notice(goblin)
	TEST_ASSERT(goblin in dwarf_ai_threats(friend, 10), "until somebody was noticed")
	H.stop_sneaking()
	sneak_along(friend, H)
	TEST_ASSERT(!friend.sneak, "they stand up together")

/datum/unit_test/adventure_sneaking/Destroy()
	var/area/sky = GLOB.adventure?.centre && get_area(GLOB.adventure.centre)
	if(was_colour)
		sky?.set_base_lighting(was_colour, was_light)
	adventure_level_done()
	return ..()

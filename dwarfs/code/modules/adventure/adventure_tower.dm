// A necromancer's tower (Adventure Mode): a stone keep on bare ground among old graves, with
// burial mounds beside the road. A hall of pillars and sarcophagi lies behind its door. Two of
// the dead stand before the inner room, others lie under the lids and climb out when a fight
// begins. In the rooms behind, the necromancer who raised the tower goes from the altar to the
// slab, to the books and to the table where the bodies are cut, until somebody comes in.
//
// Its spots:
// - "foe skeleton", "foe zombie", "foe necromancer": where they wait. A spot with a
//   sarcophagus on it is inside of that.
// - "round necromancer": where the necromancer works, in turn.

#define TOWER_REACH 17
#define TOWER_LEAST 14

/datum/place_plan/stronghold/tower
	/// Half the width of the keep, and how deep its front, the wall behind the hall and its back lie.
	var/half
	var/front
	var/cross
	var/rear
	/// The side the books are on: 1 or -1.
	var/hand
	/// The burial mounds: list(deep, side, hand).
	var/list/mounds = list()

/datum/place_plan/stronghold/tower/New(datum/adventure_dice/_dice, _reach)
	. = ..()
	// The altar is high: with the way in from the north it would hide whoever stands at it.
	entry = dice.choose(GLOB.cardinals - NORTH)

/datum/place_plan/stronghold/tower/proc/lay()
	var/small = reach < TOWER_REACH
	half = small ? 7 : dice.between(7, 8)
	front = small ? -3 : -4
	cross = front + dice.between(6, small ? 6 : 7) + 1
	rear = cross + dice.between(5, small ? 5 : 6) + 1
	hand = dice.choose(list(-1, 1))
	// Nothing grows round it.
	blob(x_of(2, 0), y_of(2, 0), half + 6, SITE_GROUND, 0.2)
	var/road_side = dice.between(-3, 3)
	tunnel(x_of(-reach, road_side), y_of(-reach, road_side), x_of(front - 2, 0), y_of(front - 2, 0), SITE_GROUND, 2, 20)
	tunnel(x_of(front - 2, 0), y_of(front - 2, 0), x_of(front - 1, 0), y_of(front - 1, 0), SITE_GROUND, 3, 0)
	lay_keep()
	if(!small)
		lay_mound(front - dice.between(3, 5), -hand)
		if(dice.chance(70))
			lay_mound(front - dice.between(3, 5), hand)
	roof_over()
	note("arrival", x_of(-reach - 3, road_side), y_of(-reach - 3, road_side), turn(entry, 180))

/// TRUE for a square of the keep: a box with its corners cut off.
/datum/place_plan/stronghold/tower/proc/in_keep(deep, side)
	if(deep < front || deep > rear || abs(side) > half)
		return FALSE
	return (half - abs(side)) + min(deep - front, rear - deep) >= 2

/datum/place_plan/stronghold/tower/proc/lay_keep()
	for(var/deep in front to rear)
		for(var/side in -half to half)
			if(!in_keep(deep, side))
				continue
			var/edge = FALSE
			for(var/dy in -1 to 1)
				for(var/dx in -1 to 1)
					edge ||= !in_keep(deep + dy, side + dx)
			// The hall in front, and three rooms behind it.
			var/inner = deep == cross || (deep > cross && abs(side) == 3)
			mark(deep, side, edge || inner ? SITE_WALL : SITE_FLOOR)
			indoors["[x_of(deep, side)],[y_of(deep, side)]"] = TRUE
	draw_doorway(front, 0)
	draw_doorway(cross, 0)
	for(var/side in list(-1, 1))
		if(dice.chance(50))
			draw_doorway(cross, side * 5)
		else
			draw_doorway(cross + 2, side * 3)
	for(var/deep in list(front + 2, cross - 2))
		for(var/side in list(-3, 3))
			mark(deep, side, SITE_WALL)

/// A mound of rock over a small grave chamber, open towards the road.
/datum/place_plan/stronghold/tower/proc/lay_mound(deep, on)
	var/side = on * (reach - 5)
	blob(x_of(deep, side), y_of(deep, side), 3.7, SITE_ROCK, 0.1)
	for(var/dd in -1 to 1)
		for(var/ds in -1 to 1)
			mark(deep + dd, side + ds, SITE_FLOOR)
			indoors["[x_of(deep + dd, side + ds)],[y_of(deep + dd, side + ds)]"] = TRUE
	for(var/step in 2 to 8)
		var/there = look(deep, side - on * step)
		mark(deep, side - on * step, there == SITE_ROCK ? SITE_HELD : SITE_GROUND)
		if(there == SITE_ROCK && step < 4)
			indoors["[x_of(deep, side - on * step)],[y_of(deep, side - on * step)]"] = TRUE
		if(there == SITE_GROUND && step > 4)
			break
	mounds += list(list(deep, side, on))

// ---- building ------------------------------------------------------------------------

/datum/adventure_state/proc/build_tower()
	var/datum/place_plan/stronghold/tower/plan = new(place_dice("tower"), clamp(room_round() - 5, TOWER_LEAST, TOWER_REACH))
	plan.lay()
	var/datum/place_builder/stronghold/tower/tower = new(src, plan)
	tower.build()
	GLOB.fortress.adventure_place["plan"] = plan.kept()
	return plan.reach

/datum/place_builder/stronghold/tower
	var/datum/place_plan/stronghold/tower/tower

/datum/place_builder/stronghold/tower/New(datum/adventure_state/_state, datum/place_plan/stronghold/tower/_plan)
	. = ..()
	tower = _plan

/datum/place_builder/stronghold/tower/proc/build()
	lay_ground()
	raise_walls()
	put_hall()
	put_inner_room()
	put_study()
	put_cutting_room()
	put_mounds()
	put_graves()
	plant_ground(1.3)

/// The hall: sarcophagi along both walls, and two who stand before the inner room.
/datum/place_builder/stronghold/tower/proc/put_hall()
	var/cross = tower.cross
	for(var/on in list(-1, 1))
		hold.note_in("foe skeleton", cross - 1, on, hold.way("out"))
		put_torch(cross - 1, on * 2, hold.way("in"))
		put_torch(tower.front + 1, on * 2, hold.way("out"))
	var/list/tombs = list()
	for(var/on in list(-1, 1))
		for(var/deep in tower.front + 2 to cross - 1 step 2)
			if(hold.look(deep, on * (tower.half - 1)) == SITE_FLOOR)
				tombs += list(list(deep, on))
	var/shut = 0
	for(var/list/place in dice.mixed(tombs))
		// Two still have somebody in them. Of the others some were robbed, and some are empty for another reason.
		put_tomb(place[1], place[2] * (tower.half - 1), hold.way_to(-place[2]), ++shut <= 2 ? "skeleton" : null, dice.chance(50))
	var/list/ground = hold.squares(tower.front + 1, 1 - tower.half, cross - 1, tower.half - 1)
	for(var/n in 1 to dice.between(3, 5))
		strew(/obj/structure/old_bones, ground, dice.between(0, 359))
	for(var/n in 1 to 2)
		strew(/obj/item/flashlight/fueled/candle, ground)

/// A sarcophagus. somebody: the kind of foe that lies in it.
/datum/place_builder/stronghold/tower/proc/put_tomb(deep, side, direction, somebody, open)
	var/obj/structure/closet/crate/sarcophagus/tomb/tomb = put(/obj/structure/closet/crate/sarcophagus/tomb, deep, side)
	if(somebody)
		hold.note_in("foe [somebody]", deep, side, direction)
	if(state.place["emptied"] || (!somebody && open))
		tomb.open(null, TRUE)
	else
		var/obj/item/reagent_containers/glass/cup/metal/cup = new(tomb)
		cup.apply_material(dice.chance(30) ? /datum/material/gold : /datum/material/silver)
	return tomb

/// The inner room: the altar with candles, the slab the necromancer learned from, and what
/// the dead brought home.
/datum/place_builder/stronghold/tower/proc/put_inner_room()
	var/back = tower.rear - 1
	put(/obj/structure/adventure/dark_altar, back, 0)
	put_candle(back, -1)
	put_candle(back, 1)
	put(/obj/structure/adventure/secret_slab, tower.cross + 1, -tower.hand * 2)
	put_torch(tower.cross + 1, -tower.hand, hold.way("out"))
	for(var/list/chest in list(list(-2, 260), list(2, 180)))
		state.put_treasure(hold.x_of(back, chest[1]), hold.y_of(back, chest[1]), chest[2])
		hold.mark(back, chest[1], SITE_BLOCKED)
	hold.note_in("foe necromancer", back - 1, 0, hold.way("in"), "round necromancer")
	hold.note_in("round necromancer", back - 1, 0, hold.way("in"), "pray")
	hold.note_in("round necromancer", tower.cross + 1, -tower.hand, hold.way_to(-tower.hand), "read board")

/// Books along the back wall, and a table to write at.
/datum/place_builder/stronghold/tower/proc/put_study()
	var/hand = tower.hand
	var/deep = tower.cross + 3
	for(var/side in 4 to tower.half - 1)
		if(hold.look(tower.rear - 1, side * hand) == SITE_FLOOR && hold.look(tower.rear - 1, side * hand + hand) != null)
			put(/obj/structure/adventure/scroll_shelf, tower.rear - 1, side * hand)
	put(/obj/structure/table/stone, deep, 5 * hand)
	put(/obj/structure/table/stone, deep + 1, 5 * hand)
	put_candle(deep + 1, 5 * hand)
	put(/obj/structure/chair/stone, deep, 6 * hand, hold.way_to(-hand))
	hold.note_in("round necromancer", deep, 6 * hand, hold.way_to(-hand), "leaf through")
	put_torch(tower.cross + 1, 6 * hand, hold.way("out"))

/// Where bodies are taken apart and put together again. One is on its feet already.
/datum/place_builder/stronghold/tower/proc/put_cutting_room()
	var/hand = -tower.hand
	var/deep = tower.cross + 3
	put(/obj/structure/table/stone, deep, 5 * hand)
	put(/obj/structure/table/stone, deep + 1, 5 * hand)
	drop_in(/obj/structure/old_bones, deep + 1, 5 * hand, 0, 2)
	drop_in(/obj/item/kitchen/knife, deep, 5 * hand, 0, 6)
	var/turf/T = state.at(hold.x_of(deep, 6 * hand), hold.y_of(deep, 6 * hand))
	new /obj/effect/decal/cleanable/blood/old(T)
	hold.note_in("foe zombie", deep + 1, 4 * hand, hold.way("out"))
	hold.note_in("round necromancer", deep, 6 * hand, hold.way_to(-hand), "butcher")
	put(/obj/structure/barrel, tower.rear - 1, 5 * hand)
	put_torch(tower.cross + 1, 6 * hand, hold.way("out"))
	var/list/ground = hold.squares(tower.cross + 1, 4 * hand, tower.rear - 1, (tower.half - 1) * hand)
	for(var/path in list(/obj/structure/old_bones, /obj/structure/old_bones, /obj/item/reagent_containers/glass/bucket, /obj/item/shovel))
		strew(path, ground, ispath(path, /obj/structure) ? dice.between(0, 359) : 0)

/// A grave with somebody standing by it in each mound.
/datum/place_builder/stronghold/tower/proc/put_mounds()
	for(var/list/mound in tower.mounds)
		var/deep = mound[1]
		var/side = mound[2]
		var/on = mound[3]
		put_tomb(deep, side + on, hold.way_to(-on), null, TRUE)
		if(mound == tower.mounds[1])
			hold.note_in("foe zombie", deep, side, hold.way_to(-on))
		put_candle(deep + 1, side + on)
		drop_in(/obj/structure/old_bones, deep - 1, side + on, dice.between(0, 359), 5)

/// Graves round the keep, some of them open, in no order: they were dug one war at a time.
/datum/place_builder/stronghold/tower/proc/put_graves()
	var/list/dug = list()
	for(var/list/square as anything in dice.mixed(hold.squares(-plan.reach, -plan.reach, plan.reach, plan.reach, SITE_GROUND)))
		var/x = square[1]
		var/y = square[2]
		// Free all round, not on the way to the door, and none beside another.
		var/room = abs(plan.x_of(0, 1) ? x : y) > 3 || plan.deep_of(x, y) > tower.front
		for(var/dy in -1 to 1)
			for(var/dx in -1 to 1)
				room &&= plan.mark_at(x + dx, y + dy) == SITE_GROUND
		for(var/list/other as anything in dug)
			room &&= max(abs(x - other[1]), abs(y - other[2])) > 1
		if(!room)
			continue
		dug += list(square)
		var/open = length(dug) % 3 == 1
		var/obj/structure/adventure/grave/grave = drop(open ? /obj/structure/adventure/grave/open : /obj/structure/adventure/grave, x, y, 0, 3)
		if(!open)
			grave.icon_state = "gravestone[dice.between(1, 3)]"
			plan.set_mark(x, y, SITE_BLOCKED)
		if(length(dug) == 1)
			plan.note("foe zombie", x, y, plan.entry)
		if(length(dug) >= 11)
			return

/obj/structure/adventure/dark_altar
	name = "dark altar"
	desc = "Candles burn on black stone. The wax has run over older wax, many times."
	icon = 'dwarfs/icons/structures/32x64.dmi'
	icon_state = "altarus_on"
	layer = ABOVE_MOB_LAYER
	light_range = 3
	light_power = 0.8
	light_color = "#e0905a"

/obj/structure/adventure/secret_slab
	name = "inscribed slab"
	desc = "The secrets of life and death are cut into it. The words slide away when you try to follow them."
	icon_state = "secret_slab"
	light_range = 2
	light_power = 0.6
	light_color = "#a070d0"

/obj/structure/adventure/scroll_shelf
	name = "shelf of scrolls"
	desc = "Books and rolls in a dozen hands. Many are lists of names."
	icon_state = "scroll_shelf"

/obj/structure/adventure/grave
	name = "grave"
	desc = "The name on it has worn away."
	icon_state = "gravestone1"

/obj/structure/adventure/grave/open
	name = "open grave"
	desc = "The earth was thrown up from below."
	icon_state = "open_grave"
	density = FALSE
	layer = LOW_OBJ_LAYER

// ---- the dead under the lids -----------------------------------------------------------

/obj/structure/closet/crate/sarcophagus/tomb
	anchored = TRUE

/obj/structure/closet/crate/sarcophagus/tomb/after_open(mob/living/user, force = FALSE)
	. = ..()
	for(var/mob/living/simple_animal/hostile/undead/dead in storey_contents(loc, src))
		dead.rise_from(src)

/mob/living/simple_animal/hostile/undead
	/// The sarcophagus it lies in until somebody wakes it.
	var/obj/structure/closet/crate/sarcophagus/tomb/tomb

/// Lies down in there until the lid is opened, or a fight begins.
/mob/living/simple_animal/hostile/undead/proc/lie_in(obj/structure/closet/crate/sarcophagus/tomb/bed, direction)
	tomb = bed
	toggle_ai(AI_OFF)
	forceMove(bed)
	// Once it is out, it goes back to the foot of it.
	stand_at(get_step(bed, direction), direction)

/// The lid is off.
/mob/living/simple_animal/hostile/undead/proc/rise_from(obj/structure/closet/crate/sarcophagus/tomb/bed)
	if(tomb != bed)
		return
	tomb = null
	waiting = FALSE
	toggle_ai(AI_ON)
	show_flick("skeleton_rise", src)
	limbs_after = world.time + 1.4 SECONDS

/// It heard a fight at T: it goes there, out of its sarcophagus if it lies in one.
/mob/living/simple_animal/hostile/undead/proc/stir(turf/T)
	set waitfor = FALSE
	if(!waiting || stat == DEAD)
		return
	if(tomb)
		var/obj/structure/closet/crate/sarcophagus/tomb/bed = tomb
		waiting = FALSE
		sleep(rand(5, 40)) // one lid after the other
		if(QDELETED(src) || QDELETED(bed) || tomb != bed)
			return
		bed.visible_message(span_danger("The lid of [bed] grinds aside, and something climbs out."))
		bed.open(null, TRUE)
	come_to(T)

/// All the dead within r of T hear what goes on there.
/datum/adventure_state/proc/stir_dead(turf/T, r)
	for(var/mob/living/simple_animal/hostile/undead/dead in foes)
		if(dead.waiting && get_dist(get_turf(dead), T) <= r)
			dead.stir(T)

// ---- the necromancer --------------------------------------------------------------------

/// How far the necromancer's voice carries.
#define NECROMANCER_CALL 25

/datum/outfit/necromancer
	name = "Necromancer"
	skills = list(/datum/skill/melee/martial=3, /datum/skill/melee/dagger=4)
	uniform = /obj/item/clothing/under/tunic/black
	shoes = /obj/item/clothing/shoes/leather_boots
	shoes_grade = 2
	r_hand = /obj/item/magicstaff/necromant
	l_hand = /obj/item/dagger
	l_hand_grade = 3
	l_hand_materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/iron)

/obj/item/clothing/under/tunic/black/Initialize(mycolor=null)
	. = ..()
	select_color("black")

/// The one who raised this tower, by the name the world's history has for them.
/datum/adventure_state/proc/make_necromancer(turf/T)
	RETURN_TYPE(/mob/living/carbon/human)
	var/datum/adventure_dice/dice = place_dice("necromancer")
	var/race = place["lord_race"] || "human"
	var/mob/living/carbon/human/H = adventure_make_person(T, race, dice.choose(list(MALE, FEMALE)), place["lord"], /datum/outfit/necromancer)
	var/list/state = GLOB.fortress.adventure_place
	if(islist(state["lord_look"]))
		adventure_wear_look(H, state["lord_look"])
	else
		state["lord_look"] = adventure_look(H)
	GLOB.dwarf_list -= H
	H.faction = list("undead", "necromancer")
	H.a_intent = INTENT_HARM
	return H

/// user, who is of this place, called dead out of the ground (magicstaffs.dm).
/datum/adventure_state/proc/dead_raised(mob/living/user, mob/living/simple_animal/hostile/undead/dead)
	if(!user.adventure_foe)
		return
	dead.adventure_foe = "skeleton"
	dead.faction |= "undead"
	foes |= dead

/// With whoever holds it dead, the staff breaks, and what it raised falls apart.
/datum/adventure_state/proc/on_necromancer_death(mob/living/carbon/human/H)
	SIGNAL_HANDLER
	UnregisterSignal(H, COMSIG_LIVING_DEATH)
	story("[H.real_name], who raised the tower of [place["name"]], is dead.", TRUE)
	INVOKE_ASYNC(src, PROC_REF(break_staff), H)

/datum/adventure_state/proc/break_staff(mob/living/carbon/human/H)
	var/obj/item/magicstaff/necromant/staff = locate() in H.held_items
	if(!staff)
		for(var/obj/item/magicstaff/necromant/S in range(1, H))
			if(same_storey(H, S))
				staff = S
				break
	if(!staff)
		return
	staff.visible_message(span_danger("[staff] splits from end to end."))
	for(var/mob/living/simple_animal/hostile/undead/dead in staff.controlled.Copy())
		dead.death()
	qdel(staff)

/// Works until somebody comes. Then it calls the dead, raises more of them while others
/// keep the intruders busy, and draws a dagger on whoever gets close.
/datum/ai_controller/goblin/home/necromancer
	planning_subtrees = list(/datum/ai_planning_subtree/necromancer)
	ally_faction = "undead"
	sight = 7
	/// It has called the dead to the fight going on.
	var/called = FALSE

/datum/ai_planning_subtree/necromancer/SelectBehaviors(datum/ai_controller/goblin/home/necromancer/controller, delta_time)
	var/mob/living/carbon/human/H = controller.pawn
	if(SHOULD_RESIST(H) || IS_DEAD_OR_INCAP(H))
		return
	if(controller.choose_foe())
		controller.defend(H)
		return SUBTREE_RETURN_FINISH_PLANNING
	controller.called = FALSE
	controller.keep_post()
	return SUBTREE_RETURN_FINISH_PLANNING

/datum/ai_controller/goblin/home/necromancer/proc/defend(mob/living/carbon/human/H)
	var/mob/living/intruder = blackboard[BB_GOBLIN_ATTACK_TARGET]
	H.buckled?.unbuckle_mob(H)
	if(!called)
		called = TRUE
		CancelActions()
		H.face_atom(intruder)
		H.say(pick("Visitors. Get up, all of you!", "Up! There is somebody in my house!", "Good, fresh ones. Bring them to me!"))
		H.limb_act("signal")
		GLOB.adventure?.stir_dead(get_turf(intruder), NECROMANCER_CALL)
		return
	var/obj/item/magicstaff/necromant/staff = locate() in H.held_items
	if(staff?.conjuring)
		return
	if(get_dist(H, intruder) <= 1 || !staff)
		queue_behavior(/datum/ai_behavior/goblin_attack_mob/home)
		return
	if(length(staff.controlled) || staff.cooldown > world.time)
		CancelActions()
		H.face_atom(intruder) // keeps away while the dead do the work
		return
	CancelActions()
	H.visible_message(span_danger("[H] lifts the staff and begins to speak to the floor."))
	H.limb_work_as("pray")
	INVOKE_ASYNC(staff, TYPE_PROC_REF(/obj/item/magicstaff/necromant, risedead), H, get_turf(H))

#undef NECROMANCER_CALL
#undef TOWER_REACH
#undef TOWER_LEAST

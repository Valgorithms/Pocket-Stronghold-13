// Siege engines, after Dwarf Fortress: the ballista and the catapult.
//
// An engine stands where it was built and shoots the way it faces, at whatever lies within
// SIEGE_ARC degrees of that line. Somebody turns it, loads it and looses it by hand. It also keeps
// a standing order, which dwarves nobody plays follow (dwarf_ai/dwarf_defences.dm):
//
// - leave it alone;
// - keep it loaded;
// - fire at enemies: one dwarf stands by it during an attack, looses it at any enemy in its arc
//   and loads it again. That dwarf won't shoot with one of ours in the way.
//
// Ballista: takes a ballista bolt (carpenter's table, tipped with a spear head at the workbench). The bolt
// flies straight and goes through everybody on its line, friend or foe, until something solid
// stops it. Catapult: takes one rock. It is thrown in an arc over whatever stands between and
// bursts where it lands, which is a tile or more off in unskilled hands. It can't throw at
// what is close, nor under a roof. What stands highest where it comes down takes the blow: a roof, a wall, or
// the ground and whoever is on it. Bolts and stones are lost.
//
// Attackers bring engines of their own (field_engines.dm). An engine of the fortress shoots at their crews first.
//
// Art: tools/sprites/create_defences.py.

#define SIEGE_ARC 14
#define SIEGE_LOAD_TIME (6 SECONDS)
#define SIEGE_TURN_TIME (3 SECONDS)
#define SIEGE_XP 12
/// How long a dwarf nobody plays keeps an engine to itself without touching it.
#define SIEGE_CREW_TIME (15 SECONDS)
#define CATAPULT_DAMAGE 45
#define CATAPULT_SHARDS 14
/// How far off a dwarf still sees where the stone has to go.
#define CATAPULT_SPOTTER 12
/// Damage to what stands where the stone lands, and to a wall.
#define CATAPULT_BREAKS 90
#define CATAPULT_BREAKS_WALL 180
/// How many tiles nearer than they are the crew of an engine counts as a target.
#define SIEGE_CREW_WORTH 8

// ---- what can be shot at -----------------------------------------------------------------

/// TRUE when M is an enemy of the fortress that can be seen for one.
/proc/fortress_enemy(mob/living/M)
	if(!istype(M) || M.stat != CONSCIOUS || M.lurking || M.skulking == SKULK_HIDDEN || trap_spares(M))
		return FALSE
	if(M.skulking)
		return TRUE
	if(istype(M.ai_controller, /datum/ai_controller/goblin))
		return TRUE
	if(GLOB.fortress?.siege && (WEAKREF(M) in GLOB.fortress.siege.attackers))
		return TRUE
	return istype(M, /mob/living/simple_animal/hostile) && !("neutral" in M.faction)

/// TRUE for somebody the fortress would be sorry to hit.
/proc/fortress_friend(mob/living/M)
	return M.stat != DEAD && trap_spares(M)

// ---- both engines -----------------------------------------------------------------------

/obj/structure/siege_engine
	name = "siege engine"
	icon = 'dwarfs/icons/structures/siege.dmi'
	icon_state = "ballista"
	base_icon_state = "ballista"
	anchored = TRUE
	density = TRUE
	max_integrity = 250
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron)
	/// SIEGE_ORDER_IDLE, SIEGE_ORDER_LOADED or SIEGE_ORDER_FIRE.
	var/orders = SIEGE_ORDER_IDLE
	var/min_reach = 2
	var/reach = 20
	/// The animation of it being loosed.
	var/loose_state = "ballista_loosing"
	/// What it takes, for messages.
	var/ammo_words
	var/load_act = "load"
	/// Weakref of the AI dwarf that works it, and until when it is taken.
	var/tmp/datum/weakref/crew
	var/tmp/crew_until = 0

/obj/structure/siege_engine/Initialize(mapload)
	. = ..()
	GLOB.fortress_defences += src

/obj/structure/siege_engine/Destroy()
	GLOB.fortress_defences -= src
	var/obj/item/ammo = loaded()
	if(ammo)
		ammo.forceMove(drop_location())
		ammo.set_storey(storey_of(src))
	return ..()

/obj/structure/siege_engine/build_material_icon(_file, state)
	return apply_palettes(..(), materials[PART_PLANKS])

/obj/structure/siege_engine/update_icon_state()
	. = ..()
	icon_state = "[base_icon_state][loaded() ? "_loaded" : ""]"

/obj/structure/siege_engine/examine(mob/user)
	. = ..()
	. += span_notice("It faces [dir2text(dir)] and is [loaded() ? "loaded" : "not loaded. It takes [ammo_words]"].")
	. += span_notice("Orders: [siege_order_words(orders)].")

/proc/siege_order_words(orders)
	switch(orders)
		if(SIEGE_ORDER_LOADED)
			return "keep it loaded"
		if(SIEGE_ORDER_FIRE)
			return "fire at enemies"
	return "leave it alone"

/// What it is loaded with, or null.
/obj/structure/siege_engine/proc/loaded()
	RETURN_TYPE(/obj/item)
	return locate(/obj/item) in contents

/// TRUE when I can be shot with it.
/obj/structure/siege_engine/proc/takes(obj/item/I)
	return FALSE

/obj/structure/siege_engine/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent == INTENT_HARM || !takes(I))
		return ..()
	load(user, I)
	return TRUE

/// Loads it with I. Sleeps. Returns TRUE when it is loaded.
/obj/structure/siege_engine/proc/load(mob/living/user, obj/item/I)
	if(loaded())
		to_chat(user, span_warning("[src] is loaded already."))
		return FALSE
	user.visible_message(span_notice("[user] starts loading [src]."), span_notice("You start loading [src]."))
	user.limb_work_as(load_act)
	if(!do_after(user, SIEGE_LOAD_TIME * user.get_skill_modifier(/datum/skill/siege_engines, SKILL_SPEED_MODIFIER), src))
		return FALSE
	if(QDELETED(src) || QDELETED(user) || QDELETED(I) || loaded() || !user.is_holding(I) || !same_storey(user, src))
		return FALSE
	if(!user.transferItemToLoc(I, src))
		return FALSE
	playsound(src, 'dwarfs/sounds/tools/crossbow/reload.wav', 60, TRUE)
	user.adjust_experience(/datum/skill/siege_engines, SIEGE_XP / 2)
	update_appearance()
	to_chat(user, span_notice("You load [src]."))
	return TRUE

/obj/structure/siege_engine/attack_hand(mob/living/user)
	. = ..()
	if(.)
		return
	var/list/choices = list()
	var/obj/item/ammo = loaded()
	if(ammo)
		choices += list(pick_line("loose", "Loose it", "At the nearest enemy it can hit, or straight ahead.", icon = "bullseye"))
		choices += list(pick_line("unload", "Unload it", picture = thing_picture(ammo.type, ammo.materials)))
	choices += list(pick_line("left", "Turn it left", icon = "undo"))
	choices += list(pick_line("right", "Turn it right", icon = "redo"))
	for(var/order in list(SIEGE_ORDER_IDLE, SIEGE_ORDER_LOADED, SIEGE_ORDER_FIRE))
		if(order != orders)
			choices += list(pick_line(order, "Order: [siege_order_words(order)]", "For dwarves nobody plays. Now they [siege_order_words(orders)].", icon = "flag"))
	var/choice = pick_one(user, capitalize(name), "It is [ammo ? "loaded" : "not loaded"]. What do you do?", choices)
	if(isnull(choice) || QDELETED(src) || QDELETED(user) || !user.Adjacent(src) || !same_storey(user, src) || user.incapacitated())
		return TRUE
	switch(choice)
		if("loose")
			loose_by_hand(user)
		if("unload")
			ammo = loaded()
			if(ammo)
				ammo.forceMove(drop_location())
				ammo.set_storey(storey_of(src))
				user.put_in_hands(ammo)
				update_appearance()
		if("left")
			turn_by_hand(user, 90)
		if("right")
			turn_by_hand(user, -90)
		else
			orders = choice
			user.visible_message(span_notice("[user] sets the orders for [src]: [siege_order_words(orders)]."))
	return TRUE

/obj/structure/siege_engine/proc/turn_by_hand(mob/living/user, angle)
	user.limb_work_as("haul")
	if(!do_after(user, SIEGE_TURN_TIME, src) || QDELETED(src) || QDELETED(user) || !same_storey(user, src))
		return FALSE
	setDir(turn(dir, angle))
	return TRUE

/// Looses it at the nearest enemy in its arc, or else straight ahead.
/obj/structure/siege_engine/proc/loose_by_hand(mob/living/user)
	return loose(user, get_turf(find_target()) || get_ranged_target_turf(src, dir, reach))

/// Degrees between two directions, 0 to 180.
/proc/siege_angle_off(a, b)
	var/off = abs(a - b)
	return off > 180 ? 360 - off : off

/// TRUE when A lies where the engine can shoot, or could if it faced that way.
/obj/structure/siege_engine/proc/covers(atom/A, facing = dir)
	var/turf/T = get_turf(A)
	if(!T || T.z != z || !gets_to(T, storey_of(A)))
		return FALSE
	var/distance = get_dist(src, T)
	return distance >= min_reach && distance <= reach && siege_angle_off(dir2angle(facing), get_angle(src, T)) <= SIEGE_ARC

/// TRUE when what it shoots can get to storey of T.
/obj/structure/siege_engine/proc/gets_to(turf/T, storey)
	return storey == storey_of(src)

/// The way it has to face to cover A, or 0.
/obj/structure/siege_engine/proc/facing_for(atom/A)
	for(var/facing in GLOB.cardinals)
		if(covers(A, facing))
			return facing
	return 0

/// The nearest enemy the engine can shoot at, or null. The crew of an engine at work counts as nearer than it is. With
/// careful, none that would cost one of ours.
/obj/structure/siege_engine/proc/find_target(careful = FALSE)
	RETURN_TYPE(/mob/living)
	var/best = INFINITY
	for(var/mob/living/M as anything in GLOB.mob_living_list)
		if(M.z != z || !isturf(M.loc) || !fortress_enemy(M) || !covers(M))
			continue
		var/distance = get_dist(src, M) - (M.siege_crew && !M.siege_crew.free ? SIEGE_CREW_WORTH : 0)
		if(distance >= best || !in_sight(M) || (careful && !safe_to_loose(M.loc)))
			continue
		best = distance
		. = M

/// TRUE when nothing stands between the engine and M.
/obj/structure/siege_engine/proc/in_sight(mob/living/M)
	return storey_line_clear(loc, M.loc, storey_of(src), list())

/// TRUE when a shot at T would hit none of ours.
/obj/structure/siege_engine/proc/safe_to_loose(turf/T)
	return TRUE

/// Shoots at T. Returns TRUE when it did.
/obj/structure/siege_engine/proc/loose(mob/living/user, turf/T)
	var/obj/item/ammo = loaded()
	if(!ammo || !T || T == loc)
		return FALSE
	user.face_atom(src)
	user.limb_act("pull lever")
	user.visible_message(span_danger("[user] looses [src]!"), span_danger("You loose [src]!"))
	log_combat(user, T, "loosed a [name] at")
	shoot(user, T, ammo, user.get_skill_level(/datum/skill/siege_engines))
	user.adjust_experience(/datum/skill/siege_engines, SIEGE_XP)
	update_appearance()
	show_flick(loose_state, src)
	return TRUE

/// Sends ammo off to T and takes it out of the engine.
/obj/structure/siege_engine/proc/shoot(mob/living/user, turf/T, obj/item/ammo, level)
	return

/// TRUE when no other AI dwarf works it.
/obj/structure/siege_engine/proc/free_for(mob/living/carbon/human/H)
	return world.time >= crew_until || crew?.resolve() == H

/obj/structure/siege_engine/proc/take(mob/living/carbon/human/H)
	crew = WEAKREF(H)
	crew_until = world.time + SIEGE_CREW_TIME

// ---- the ballista --------------------------------------------------------------------------

/obj/structure/siege_engine/ballista
	name = "ballista"
	desc = "A great crossbow on a stand. Its bolt goes through one attacker after another, and through any dwarf on the way."
	ammo_words = "a ballista bolt"
	reach = 24

/obj/structure/siege_engine/ballista/takes(obj/item/I)
	return istype(I, /obj/item/ballista_bolt)

/obj/structure/siege_engine/ballista/safe_to_loose(turf/T)
	// The bolt flies on past its target.
	var/turf/far = get_ranged_target_turf_direct(src, T, reach)
	for(var/turf/on_line as anything in get_line(loc, far))
		for(var/mob/living/M in range(1, on_line))
			if(same_storey(src, M) && fortress_friend(M) && get_dist(src, M) > 1)
				return FALSE
	return TRUE

/obj/structure/siege_engine/ballista/shoot(mob/living/user, turf/T, obj/item/ballista_bolt/bolt, level)
	playsound(src, 'dwarfs/sounds/tools/crossbow/shot.wav', 100, TRUE)
	var/obj/projectile/bullet/ballista_bolt/shot = new bolt.projectile_type(loc)
	var/shot_icon = bolt.icon // In the colour of its wood.
	qdel(bolt)
	shot.icon = shot_icon
	shot.set_storey(storey_of(src))
	shot.firer = user
	shot.fired_from = src
	shot.range = reach
	shot.spread = max(0, 11 - level) * 1.2
	shot.preparePixelProjectile(T, src)
	shot.fire()

/obj/item/ballista_bolt
	name = "ballista bolt"
	desc = "As long as a dwarf and as thick as an arm. For a ballista."
	icon = 'dwarfs/icons/structures/siege.dmi'
	icon_state = "ballista_bolt"
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	inhand_icon_state = "spear"
	w_class = WEIGHT_CLASS_BULKY
	force = 6
	throwforce = 6
	materials = /datum/material/wood/pine/treated
	var/projectile_type = /obj/projectile/bullet/ballista_bolt

/obj/item/ballista_bolt/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/item/ballista_bolt/tipped
	name = "tipped ballista bolt"
	desc = "A ballista bolt with a metal head. It goes through armour that a bare one glances off."
	icon_state = "ballista_bolt_tipped"
	projectile_type = /obj/projectile/bullet/ballista_bolt/tipped

/obj/projectile/bullet/ballista_bolt
	name = "ballista bolt"
	icon = 'dwarfs/icons/structures/siege.dmi'
	icon_state = "ballista_bolt_flight"
	damage = 45
	armour_penetration = 5
	speed = 0.6
	projectile_piercing = PASSMOB
	embedding = null
	knockdown = 1 SECONDS

/obj/projectile/bullet/ballista_bolt/tipped
	name = "tipped ballista bolt"
	damage = 60
	armour_penetration = 30

/datum/crafter_recipe/carpenter_recipe/ballista_bolt
	name = "ballista bolt"
	result = /obj/item/ballista_bolt
	reqs = list(/obj/item/stack/sheet/planks=2)

/datum/crafter_recipe/workbench_recipe/ballista_bolt_tipped
	name = "tipped ballista bolt"
	result = /obj/item/ballista_bolt/tipped
	reqs = list(/obj/item/ballista_bolt=1, /obj/item/partial/spear=1)

/obj/structure/blueprint/ballista
	name = "ballista"
	desc = "Shoots great bolts straight ahead, through one attacker after another. It faces the way you do when you place it."
	target_structure = /obj/structure/siege_engine/ballista
	reqs = list(/obj/item/stack/sheet/planks=8, /obj/item/ingot=3, /obj/item/stack/sheet/string=3)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 150

// ---- the catapult --------------------------------------------------------------------------

/obj/structure/siege_engine/catapult
	name = "catapult"
	desc = "An arm wound back against twisted rope. It throws stones over walls and heads, and can't hit what is close."
	icon = 'dwarfs/icons/structures/catapult.dmi'
	icon_state = "catapult"
	base_icon_state = "catapult"
	loose_state = "catapult_loosing"
	pixel_x = -16
	base_pixel_x = -16
	ammo_words = "a rock"
	load_act = "haul"
	min_reach = 6
	reach = 22

/obj/structure/siege_engine/catapult/takes(obj/item/I)
	return istype(I, /obj/item/stack/ore/stone)

/// TRUE when there is nothing but sky over storey of T.
/obj/structure/siege_engine/catapult/proc/open_above(turf/T, storey)
	return !STOREY_IS_ROCK(storey) && storey_top_at(T) == storey

/// The highest storey of T that something of it stands or lies on, 0 for the ground.
/proc/storey_top_at(turf/T)
	if(GLOB.storey_pieces_count)
		for(var/storey in STOREY_TOP to 1 step -1)
			if(storey_floor_at(T, storey) || storey_wall_at(T, storey))
				return storey
	return 0

/// The stone goes up and comes down, so it gets to any storey under the open sky.
/obj/structure/siege_engine/catapult/gets_to(turf/T, storey)
	return open_above(T, storey) && open_above(loc, storey_of(src))

/// It throws over walls, so it is enough that one of our dwarves sees M and calls out.
/obj/structure/siege_engine/catapult/in_sight(mob/living/M)
	if(same_storey(src, M) && ..())
		return TRUE
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H?.stat == CONSCIOUS && isturf(H.loc) && H.z == M.z && get_dist(H, M) <= CATAPULT_SPOTTER && same_storey(H, M) && storey_line_clear(H.loc, M.loc, storey_of(M), list()))
			return TRUE
	return FALSE

/obj/structure/siege_engine/catapult/safe_to_loose(turf/T)
	for(var/mob/living/M in range(2, T)) // any storey: checked here
		if(fortress_friend(M) && storey_of(M) == storey_top_at(get_turf(M)))
			return FALSE
	return TRUE

/obj/structure/siege_engine/catapult/loose_by_hand(mob/living/user)
	if(!open_above(loc, storey_of(src)))
		to_chat(user, span_warning("[src] needs open sky over it."))
		return FALSE
	var/turf/T = get_turf(find_target())
	if(!T)
		var/distance = tgui_input_number(user, "No enemy in sight. Throw how many tiles ahead?", "Catapult", 12, reach, min_reach)
		if(!distance || QDELETED(src) || QDELETED(user) || !user.Adjacent(src) || !same_storey(user, src) || user.incapacitated())
			return FALSE
		T = get_ranged_target_turf(src, dir, clamp(round(distance), min_reach, reach))
	return loose(user, T)

/obj/structure/siege_engine/catapult/shoot(mob/living/user, turf/T, obj/item/ammo, level)
	playsound(src, 'sound/effects/bang.ogg', 50, TRUE)
	// The unskilled miss by up to three tiles, a master by none.
	var/off = round(max(0, 11 - level) / 3)
	var/turf/landing = locate(clamp(T.x + rand(-off, off), 1, world.maxx), clamp(T.y + rand(-off, off), 1, world.maxy), T.z)
	var/time = 4 + get_dist(src, landing) * 0.5
	var/obj/effect/temp_visual/catapult_stone/picture = storey_new(/obj/effect/temp_visual/catapult_stone, loc, storey_of(src))
	picture?.fly(ammo, landing, time)
	qdel(ammo)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(catapult_stone_lands), landing, user), time)

/obj/effect/temp_visual/catapult_stone
	name = "stone"
	randomdir = FALSE
	duration = 3 SECONDS
	layer = ABOVE_ALL_MOB_LAYER

/// Flies as ammo to T in an arc.
/obj/effect/temp_visual/catapult_stone/proc/fly(obj/item/ammo, turf/T, time)
	icon = ammo.icon
	icon_state = ammo.icon_state
	var/dx = (T.x - x) * world.icon_size
	var/dy = (T.y - y) * world.icon_size
	var/high = 40 + time * 4
	animate(src, pixel_x = dx / 2, pixel_y = dy / 2 + high, time = time / 2)
	animate(pixel_x = dx, pixel_y = dy, time = time / 2)
	QDEL_IN(src, time)

/// The stone comes down on T: on the highest thing that stands there, or down a hole as far as that goes.
/proc/catapult_stone_lands(turf/T, mob/living/user)
	var/storey = storey_top_at(T)
	while(!storey_floor_at(T, storey))
		if(storey_map() ? !storey_open_below(T, storey) : !SSmapping.get_turf_below(T))
			break
		if(storey_map())
			storey--
		else
			T = SSmapping.get_turf_below(T)
	playsound(T, 'sound/effects/break_stone.ogg', 90, TRUE)
	raise_dust(T, storey, "dig_dust")
	for(var/mob/living/L in range(1, T))
		if(L.stat == DEAD || storey_of(L) != storey)
			continue
		var/zone = trap_strike_zone()
		if(L.loc == T)
			L.visible_message(span_danger("A stone comes down on [L]!"), span_userdanger("A stone comes down on you!"))
			L.apply_damage(CATAPULT_DAMAGE, BRUTE, zone, L.run_armor_check(zone, BLUNT, silent = TRUE))
			L.Knockdown(3 SECONDS)
		else if(prob(60))
			to_chat(L, span_userdanger("Shards of stone hit you!"))
			L.apply_damage(CATAPULT_SHARDS, BRUTE, zone, L.run_armor_check(zone, SHARP, silent = TRUE), attack_type = SHARP)
		if(user && !QDELETED(L))
			log_combat(user, L, "hit with a catapult stone")
	var/turf/closed/wall/wall = T
	if(!storey && istype(wall))
		wall.batter(CATAPULT_BREAKS_WALL)
		return
	for(var/obj/structure/S in T) // any storey: checked below
		if(S.storey == storey && (!istype(S, /obj/structure/storey) || S == siege_breakable(T, storey)))
			S.take_damage(CATAPULT_BREAKS, BRUTE, BLUNT)

/obj/structure/blueprint/catapult
	name = "catapult"
	desc = "Throws stones over walls at attackers far off. It needs open sky, and faces the way you do when you place it."
	target_structure = /obj/structure/siege_engine/catapult
	reqs = list(/obj/item/stack/sheet/planks=10, /obj/item/ingot=2, /obj/item/stack/sheet/string=4)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 150

#undef SIEGE_ARC
#undef SIEGE_LOAD_TIME
#undef SIEGE_TURN_TIME
#undef SIEGE_XP
#undef SIEGE_CREW_TIME
#undef CATAPULT_DAMAGE
#undef CATAPULT_SHARDS
#undef CATAPULT_BREAKS
#undef CATAPULT_BREAKS_WALL
#undef SIEGE_CREW_WORTH
#undef CATAPULT_SPOTTER

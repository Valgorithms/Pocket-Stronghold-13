// Engines on wheels, which an army brings along (fortress/siege_train.dm): the battering ram and the field
// catapult. Whoever drives the crew off has them: they are pushed and pulled like a cart, wrecked, set alight
// with a torch, or used. They stay where they are when a siege is over, and in a save.
//
// - The ram is swung at whatever stands on the tile ahead of it. Up to RAM_HANDS people beside it swing it together, and
//   each of them makes the blow heavier.
// - The field catapult is a catapult (siege_engines.dm) that need not stay where it was built.
// - A built wall has no hit points of its own. Heavy blows and stones wear it down (batter()) until it falls. Dents show
//   how it fares, and a load of what it is made of mends it.
//
// Art: tools/sprites/create_defences.py.

/// Between two swings of the ram.
#define RAM_PAUSE (3 SECONDS)
/// Until the log is all the way forward.
#define RAM_STRIKES_AFTER 3
#define RAM_HANDS 4
/// What a swing does, and what each pair of hands adds to it.
#define RAM_BLOW 20
#define RAM_BLOW_HANDS 13
/// What it does to somebody who stands before it.
#define RAM_HURTS 30
/// Which share of a wall's strength one load of its material puts back.
#define WALL_MENDED 0.34
#define WALL_MEND_TIME (5 SECONDS)

// ---- wearing down walls -------------------------------------------------------------------------

/turf/closed/wall
	/// The blows of rams and stones it has taken.
	var/battered = 0

/// How much of that it stands.
/turf/closed/wall/proc/strength()
	return 900

/turf/closed/wall/wooden/strength()
	return 500

/// Takes a heavy blow. Returns TRUE when that brought it down.
/turf/closed/wall/proc/batter(amount)
	battered += amount
	if(battered >= strength())
		visible_message(span_danger("[src] comes down!"))
		playsound(src, 'sound/effects/meteorimpact.ogg', 100, TRUE)
		dismantle_wall(TRUE)
		return TRUE
	show_dents()
	return FALSE

/// One dent for every eighth of its strength that is gone.
/turf/closed/wall/proc/show_dents()
	for(var/n in LAZYLEN(dent_decals) + 1 to round(battered * 8 / strength()))
		add_dent(WALL_DENT_HIT)

/turf/closed/wall/world_save_loaded()
	. = ..()
	if(battered)
		dent_decals = null
		show_dents()

/turf/closed/wall/examine(mob/user)
	. = ..()
	if(battered)
		var/gone = battered / strength()
		. += span_warning("It is [gone > 0.66 ? "about to come down" : gone > 0.33 ? "badly cracked" : "cracked"]. [initial(sheet_type.name)] would mend it.")

/// Somebody mends the wall with I. Sleeps. Returns FALSE when that isn't what they are doing.
/turf/closed/wall/proc/mend(obj/item/stack/I, mob/living/user)
	if(!battered || !istype(I, sheet_type) || user.a_intent == INTENT_HARM)
		return FALSE
	to_chat(user, span_notice("You start mending [src]..."))
	user.limb_work_as("hammer")
	if(!do_after(user, WALL_MEND_TIME, src) || QDELETED(I) || QDELETED(user) || !battered || !user.is_holding(I) || storey_of(user) || !I.use(1))
		return TRUE
	battered = max(0, battered - strength() * WALL_MENDED)
	cut_overlay(dent_decals)
	dent_decals = null
	show_dents()
	user.visible_message(span_notice("[user] mends [src]."), span_notice((battered ? "You mend the worst of it." : "[src] is whole again.")))
	return TRUE

/// What somebody with a ram or a catapult can break on T on storey: the wall, or the first thing that stands in the way.
/// Null when nothing does, or when it can't be broken.
/proc/siege_breakable(turf/T, storey)
	RETURN_TYPE(/atom)
	if(!T)
		return null
	if(!storey && T.density)
		return istype(T, /turf/closed/wall) ? T : null
	for(var/obj/O in T) // any storey: checked here
		if(O.storey != storey || !(O.density || istype(O, /obj/structure/fence) || istype(O, /obj/structure/gate)))
			continue
		var/obj/structure/storey/wall/rock = O
		if(istype(O, /obj/structure/storey) && (!istype(rock) || rock.natural))
			continue
		if(isstructure(O) && !(O.resistance_flags & INDESTRUCTIBLE))
			return O

/// A heavy blow at what stands on T on storey. Returns TRUE when there was something to hit.
/proc/siege_blow(turf/T, storey, amount)
	var/atom/hit = siege_breakable(T, storey)
	if(!hit)
		return FALSE
	if(isturf(hit))
		var/turf/closed/wall/wall = hit
		wall.batter(amount)
	else
		var/obj/O = hit
		O.take_damage(amount, BRUTE, BLUNT)
	return TRUE

// ---- both ----------------------------------------------------------------------------------------------

/obj/structure
	/// The attackers who work this engine (fortress/siege_train.dm).
	var/tmp/datum/siege_crew/siege_crew

/// TRUE for one of the army that crew belongs to: they squeeze past their own engines.
/proc/siege_makes_room(datum/siege_crew/crew, mob/living/mover)
	return crew && istype(mover) && mover.in_siege && mover.in_siege == crew.siege

/// What is left of an engine that was wrecked, beside the debris. A fire leaves only the iron.
/proc/engine_wreck(obj/structure/engine, planks, ingots)
	var/turf/T = get_turf(engine)
	if(!T)
		return
	if(!(engine.resistance_flags & ON_FIRE))
		var/obj/item/stack/sheet/planks/wood = new(T, planks, FALSE)
		wood.set_storey(storey_of(engine))
		wood.apply_material(engine.materials[PART_PLANKS])
	for(var/n in 1 to ingots)
		var/obj/item/ingot/iron = storey_new(/obj/item/ingot, T, storey_of(engine))
		iron.apply_material(engine.materials[PART_INGOT])

/// How somebody walks who pushes an engine along: degrees a leg swings, pixels of ground one round covers, shortest round.
/proc/limb_engine_gaits()
	return list("roll engine" = list(26, 18, 6))

/// The numbers of those steps (limb_step_size() in the core): pushing off far behind, on bent knees.
/proc/limb_engine_steps()
	return list("roll engine" = limb_step_like("haul", list("ahead" = 0.26, "lean" = 18, "twist" = 0)))

/obj/effect/limb_rig/person/dweller/gait_pose(which, angle)
	if(which != "roll engine")
		return ..()
	var/side = facing & (EAST|WEST)
	var/ahead = facing == EAST ? 1 : -1
	var/s = sin(angle)
	var/list/steps = step_pose(which, angle)
	var/onto = limb_step_onto(steps, s)
	var/list/P = steps || limb_gait_pose("walk", angle, facing)
	// Both hands on it and the weight behind them.
	limb_arm_held(P, "r", side, 80 + 3 * s, 8)
	limb_arm_held(P, "l", side, 74 - 3 * s, 12)
	if(!side)
		limb_hands_apart(P, limb_pose(ra = 80 + 3 * s, re = 8, la = 74 - 3 * s, le = 12), 5, 5, facing == NORTH)
	P["lean"] = side ? ahead * (18 + 2 * sin(angle * 2)) : 1.5 * onto
	P["head"] = side ? ahead * -8 : -1.5 * onto
	P["nod"] = side ? 0 : 1.5
	return P

// ---- the battering ram ----------------------------------------------------------------------------------

/obj/structure/battering_ram
	name = "battering ram"
	desc = "A log shod with iron, slung on ropes under a roof of hides. It breaks gates, raised bridges and walls, and it burns."
	icon = 'dwarfs/icons/structures/ram.dmi'
	icon_state = "ram"
	density = TRUE
	anchored = FALSE
	max_integrity = 300
	drag_slowdown = 2
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron)
	var/tmp/next_swing = 0

/obj/structure/battering_ram/build_material_icon(_file, state)
	return apply_palettes(..(), materials[PART_PLANKS])

/obj/structure/battering_ram/examine(mob/user)
	. = ..()
	. += span_notice("It points [dir2text(dir)]. The more people stand beside it, the harder it strikes.")

/obj/structure/battering_ram/obj_destruction(damage_flag)
	if(!QDELETED(src))
		engine_wreck(src, 5, 1)
	return ..()

/obj/structure/battering_ram/CanAllowThrough(atom/movable/mover, border_dir)
	return ..() || siege_makes_room(siege_crew, mover)

/obj/structure/battering_ram/attackby(obj/item/I, mob/living/user, params)
	return set_alight(I, user) || ..()

/obj/structure/battering_ram/attack_hand(mob/living/user, list/modifiers)
	. = ..()
	if(.)
		return
	var/atom/ahead = siege_breakable(get_step(src, dir), storey)
	var/choice = pick_one(user, capitalize(name), "It points [dir2text(dir)][ahead ? ", at [ahead]" : ""]. What do you do?", list(
		pick_line("swing", "Swing it", "At whatever stands on the tile ahead.", icon = "gavel"),
		pick_line("left", "Turn it left", icon = "undo"),
		pick_line("right", "Turn it right", icon = "redo")))
	if(isnull(choice) || QDELETED(src) || QDELETED(user) || !user.Adjacent(src) || !same_storey(user, src) || user.incapacitated())
		return TRUE
	if(choice == "swing")
		if(!swing(user))
			to_chat(user, span_warning("[src] is still swinging back."))
		return TRUE
	user.limb_work_as("haul")
	if(do_after(user, 2 SECONDS, src) && !QDELETED(src) && !QDELETED(user) && same_storey(user, src))
		setDir(turn(dir, choice == "left" ? 90 : -90))
	return TRUE

/// Those behind it and beside it who swing it with user: whoever is on the same side of the fight as they are.
/obj/structure/battering_ram/proc/hands_with(mob/living/user)
	. = list(user)
	for(var/mob/living/carbon/human/H in range(1, src))
		if(length(.) >= RAM_HANDS)
			return
		if(H != user && !(get_dir(src, H) & dir) && same_storey(H, src) && !H.incapacitated() && !H.is_child() && H.siege_crew == user.siege_crew && fortress_enemy(H) == fortress_enemy(user))
			. += H

/// Swings it once. Returns FALSE when it is still swinging back.
/obj/structure/battering_ram/proc/swing(mob/living/user)
	if(world.time < next_swing || !isturf(loc))
		return FALSE
	next_swing = world.time + RAM_PAUSE
	var/list/hands = hands_with(user)
	for(var/mob/living/L as anything in hands)
		L.setDir(dir)
		L.limb_act("shove")
	show_flick("ram_swing", src)
	playsound(src, 'sound/effects/creak1.ogg', 40, TRUE)
	addtimer(CALLBACK(src, PROC_REF(strikes), RAM_BLOW + RAM_BLOW_HANDS * length(hands), user), RAM_STRIKES_AFTER)
	return TRUE

/obj/structure/battering_ram/proc/strikes(amount, mob/living/user)
	if(!isturf(loc))
		return
	var/turf/T = get_step(src, dir)
	for(var/mob/living/L in T) // any storey: checked here
		if(L.storey != storey || L.stat == DEAD)
			continue
		L.visible_message(span_danger("[src] strikes [L]!"), span_userdanger("[src] strikes you!"))
		L.apply_damage(RAM_HURTS, BRUTE, BODY_ZONE_CHEST, L.run_armor_check(BODY_ZONE_CHEST, BLUNT, silent = TRUE))
		L.Knockdown(2 SECONDS)
		log_combat(user, L, "struck with a battering ram")
	var/atom/ahead = siege_breakable(T, storey)
	if(!ahead)
		return
	visible_message(span_danger("[src] strikes [ahead]!"))
	playsound(T, 'sound/effects/bang.ogg', 80, TRUE)
	raise_dust(T, storey, "build_dust")
	siege_blow(T, storey, amount)

// ---- the field catapult ------------------------------------------------------------------------------------

/obj/structure/siege_engine/catapult/field
	name = "field catapult"
	desc = "A catapult on wheels. It throws stones over walls and heads from far off, and can't hit what is close."
	anchored = FALSE
	drag_slowdown = 2
	/// The stones its crew has brought along.
	var/stock = 0

/obj/structure/siege_engine/catapult/field/obj_destruction(damage_flag)
	if(!QDELETED(src))
		tip_out()
		engine_wreck(src, 6, 2)
	return ..()

/obj/structure/siege_engine/catapult/field/CanAllowThrough(atom/movable/mover, border_dir)
	return ..() || siege_makes_room(siege_crew, mover)

/obj/structure/siege_engine/catapult/field/attackby(obj/item/I, mob/living/user, params)
	return set_alight(I, user) || ..()

/// Whoever was here when the game was saved has gone.
/obj/structure/siege_engine/catapult/field/world_save_loaded()
	. = ..()
	tip_out()

/// Leaves the stones its crew brought beside it, for whoever has it now.
/obj/structure/siege_engine/catapult/field/proc/tip_out()
	if(isturf(loc))
		for(var/n in 1 to stock)
			var/obj/item/stack/ore/stone/stone/stone = new(loc, 1, FALSE)
			stone.set_storey(storey)
			stone.pixel_x = rand(-12, 12)
			stone.pixel_y = rand(-14, 4)
	stock = 0

/// One of the crew takes a stone from the box and loads it. Sleeps. Returns TRUE when it is loaded.
/obj/structure/siege_engine/catapult/field/proc/load_from_box(mob/living/user)
	if(loaded() || stock <= 0)
		return FALSE
	var/obj/item/stack/ore/stone/stone/stone = new(get_turf(user), 1, FALSE)
	stone.set_storey(storey_of(user))
	if(!user.put_in_hands(stone))
		qdel(stone)
		return FALSE
	stock--
	if(load(user, stone))
		return TRUE
	if(!QDELETED(stone) && !loaded() && !QDELETED(src))
		stock++
		qdel(stone)
	return FALSE

#undef RAM_PAUSE
#undef RAM_STRIKES_AFTER
#undef RAM_HANDS
#undef RAM_BLOW
#undef RAM_BLOW_HANDS
#undef RAM_HURTS
#undef WALL_MENDED
#undef WALL_MEND_TIME

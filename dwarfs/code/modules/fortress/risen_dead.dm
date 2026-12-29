// The dead of evil land, and what is done with bodies.
//
// In evil land (evil_lands.dm) a body that lies under the open sky gets up again after a few minutes of play,
// sooner the worse the land is. It walks as /mob/living/simple_animal/hostile/undead/risen with the body
// inside, looks as the body did, and attacks the living. When it is struck down the body falls out of it and
// lies there, and may get up again. It stays down for good once it is
// - buried: in a sarcophagus (sarcophage.dm), or in a grave dug with a shovel (below);
// - burned: with a torch or anything else that burns, or in a fire;
// - butchered, if it was a beast;
// - or as long as it lies under a roof.
// Dead beasts roam evil land as well, among the wild animals (wildlife.dm). They fall to bones.
//
// Graves and burning work everywhere, in both modes. A grave lays a dwarf to rest like a sarcophagus (ghosts.dm).

/// How long a body lies before it gets up, in the mildest and in the worst evil land.
#define RISE_LONGEST (7 MINUTES)
#define RISE_SOONEST (2 MINUTES)
/// How long somebody takes to stand up from the dead.
#define RISE_TIME (1.5 SECONDS)
/// The colour the risen have.
#define RISEN_COLOUR "#aab695"
/// How long digging a grave, opening one and setting fire to a body take.
#define GRAVE_DIG_TIME (12 SECONDS)
#define GRAVE_OPEN_TIME (20 SECONDS)
#define PYRE_LIGHT_TIME (4 SECONDS)
/// How long a body burns until nothing is left.
#define PYRE_TIME (40 SECONDS)
/// How likely rain puts a burning body out every two seconds, in percent.
#define PYRE_RAIN_CHANCE 15

/mob/living
	/// For the dead of evil land: how long it has lain under the open sky, in tenths of a second of play. Not saved.
	var/tmp/lain_outside = 0

/// Every half minute (SSfortress): what evil land does besides the weather.
/datum/fortress_state/proc/check_evil_land()
	if(!embark_site().evil_strength() || !GLOB.surface_z)
		return
	check_fog()
	if(anyone_playing())
		wake_the_dead(30 SECONDS)

/// The bodies that lie outside have lain there for passed longer. Those that have lain long enough get up.
/datum/fortress_state/proc/wake_the_dead(passed)
	var/strength = embark_site().evil_strength()
	var/rises_after = RISE_LONGEST + (RISE_SOONEST - RISE_LONGEST) * strength
	for(var/mob/living/body in GLOB.dead_mob_list)
		if(!body.can_rise())
			body.lain_outside = 0
			continue
		body.lain_outside += passed
		if(body.lain_outside >= rises_after)
			body.rise_from_death()
		CHECK_TICK

/// TRUE for a dead body that evil land would raise as it lies now.
/mob/living/proc/can_rise()
	if(stat != DEAD || QDELETED(src) || !isturf(loc) || pulledby || buckled || GetComponent(/datum/component/pyre))
		return FALSE
	return embark_site().evil_strength() && falls_on(src)

/mob/living/carbon/human/can_rise()
	return !is_child() && ..()

/mob/living/simple_animal/can_rise()
	if(("undead" in faction) || istype(src, /mob/living/simple_animal/hostile/cave_dragon) || !living_look())
		return FALSE
	return ..()

/// The state of its icon that shows it alive, or null.
/mob/living/simple_animal/proc/living_look()
	if(icon_living && icon_exists(icon, icon_living))
		return icon_living
	var/look = replacetext("[icon_dead]", "_dead", "")
	return look != icon_dead && icon_exists(icon, look) ? look : null

/// The body gets up. Returns what walks now, or null.
/mob/living/proc/rise_from_death()
	RETURN_TYPE(/mob/living/simple_animal/hostile/undead/risen)
	if(!can_rise())
		return null
	lain_outside = 0
	var/turf/T = loc
	var/on = storey_of(src)
	var/mob/living/simple_animal/hostile/undead/risen/walker = new(T, src)
	if(on)
		walker.set_storey(on)
	visible_message(span_danger("[src] gets up again!"))
	forceMove(walker)
	for(var/mob/living/carbon/human/H in viewers(7, T))
		if(H.stat == CONSCIOUS && (H in GLOB.dwarf_list) && same_storey(H, walker))
			SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "saw_risen", /datum/mood_event/saw_risen, null, null, real_name || name)
	if(src in GLOB.dwarf_list)
		var/text = "[real_name] has risen from the dead."
		GLOB.fortress.add_chronicle(text)
		tell_dwarves(span_userdanger("[text] Strike the body down, then bury or burn it."))
	return walker

/datum/mood_event/saw_risen
	mood_change = -5
	timeout = 5 MINUTES

/datum/mood_event/saw_risen/add_effects(name)
	description = span_boldwarning("I saw [name] get up from the dead.\n")

/mob/living/simple_animal/hostile/undead/risen
	name = "undead"
	desc = "A dead body on its feet. It attacks the living. Bury or burn it once it is down, or it will get up again."
	icon = 'dwarfs/icons/effects/limb_blank.dmi'
	icon_state = ""
	icon_living = ""
	icon_dead = ""
	color = RISEN_COLOUR
	loot = list()
	unique_name = FALSE
	turns_per_move = 3
	speed = 3
	move_to_delay = 5
	vision_range = 7
	aggro_vision_range = 9
	limb_manner = "shamble"
	limb_blows = list("slash", "bite", "shove")
	limb_fidgets = list("tremble", "look round")
	deathmessage = "falls down and lies still."
	deathsound = null
	attack_verb_simple = "claw"
	attack_verb_continuous = "claws"
	attack_sound = 'sound/weapons/slice.ogg'
	/// Whoever it was.
	var/mob/living/body

/mob/living/simple_animal/hostile/undead/risen/Initialize(mapload, mob/living/body)
	. = ..()
	if(!body)
		return INITIALIZE_HINT_QDEL
	src.body = body
	name = "undead [body.real_name || body.name]"
	setDir(body.dir)
	limbs_after = world.time + RISE_TIME + 2
	if(ishuman(body))
		look_like_person(body)
	else
		look_like_beast(body)
	health = maxHealth

// It wears what the body wears.
/mob/living/simple_animal/hostile/undead/risen/gear_up()
	return

/mob/living/simple_animal/hostile/undead/risen/proc/look_like_person(mob/living/carbon/human/person)
	maxHealth = 110
	melee_damage_lower = 7
	melee_damage_upper = 13
	// The higher its number, the lower a layer lies. Its hands are empty.
	for(var/layer in TOTAL_LAYERS to 1 step -1)
		if(person.overlays_standing[layer] && layer != HANDS_LAYER && layer != FIRE_LAYER)
			overlays += person.overlays_standing[layer]
	limb_masks = person.dna.species.limb_masks
	limb_joints_type = person.dna.species.limb_joints_type
	transform = person.transform
	animate(src, transform = matrix(), time = RISE_TIME, easing = SINE_EASING)

/mob/living/simple_animal/hostile/undead/risen/proc/look_like_beast(mob/living/simple_animal/beast)
	maxHealth = max(round(beast.maxHealth * 0.9), 20)
	var/mob/living/simple_animal/hostile/fierce = beast
	melee_damage_lower = istype(fierce) ? round(fierce.melee_damage_lower * 0.8) : max(round(beast.maxHealth / 12), 1)
	melee_damage_upper = istype(fierce) ? round(fierce.melee_damage_upper * 0.8) : max(round(beast.maxHealth / 7), 2)
	icon = beast.icon
	icon_living = beast.living_look()
	icon_state = icon_living
	pixel_x = beast.base_pixel_x
	base_pixel_x = beast.base_pixel_x
	limb_masks = beast.limb_masks
	limb_joints_type = beast.limb_joints_type
	attack_verb_simple = "bite"
	attack_verb_continuous = "bites"

/// Lays the body down where it stands. Returns the body.
/mob/living/simple_animal/hostile/undead/risen/proc/lay_down()
	RETURN_TYPE(/mob/living)
	var/mob/living/fallen = body
	body = null
	if(QDELETED(fallen) || fallen.loc != src)
		return null
	var/on = storey_of(src)
	fallen.forceMove(drop_location())
	fallen.set_storey(on)
	fallen.lain_outside = 0
	return fallen

/mob/living/simple_animal/hostile/undead/risen/death(gibbed)
	lay_down()
	return ..()

/mob/living/simple_animal/hostile/undead/risen/Destroy()
	lay_down()
	return ..()

/// TRUE while the body of this dwarf is up and about.
/mob/living/proc/walks_undead()
	return istype(loc, /mob/living/simple_animal/hostile/undead/risen)

// ---- dead beasts ---------------------------------------------------------------------------------

/mob/living/simple_animal/hostile/undead/beast
	name = "undead goat"
	desc = "A dead goat that walks. Its bones show through the hide."
	icon = 'dwarfs/icons/mob/animals.dmi'
	icon_state = "goat_brown_m"
	icon_living = "goat_brown_m"
	color = RISEN_COLOUR
	loot = list(/obj/item/stack/sheet/bone)
	unique_name = FALSE
	limb_masks = null
	limb_joints_type = null
	limb_blows = null
	limb_fidgets = null
	turns_per_move = 3
	speed = 3
	move_to_delay = 5
	vision_range = 6
	aggro_vision_range = 8
	melee_damage_lower = 4
	melee_damage_upper = 8
	attack_verb_simple = "butt"
	attack_verb_continuous = "butts"
	deathsound = 'dwarfs/sounds/mobs/undead/skeleton_death_01.ogg'
	deathmessage = "falls to pieces."
	/// Its health when it is unhurt.
	var/sturdy = 45

/mob/living/simple_animal/hostile/undead/beast/Initialize(mapload)
	. = ..()
	maxHealth = sturdy
	health = sturdy

/mob/living/simple_animal/hostile/undead/beast/gear_up()
	return

/mob/living/simple_animal/hostile/undead/beast/chicken
	name = "undead chicken"
	desc = "A dead chicken that walks. It has lost most of its feathers."
	icon_state = "chicken_white"
	icon_living = "chicken_white"
	melee_damage_lower = 1
	melee_damage_upper = 3
	attack_verb_simple = "peck"
	attack_verb_continuous = "pecks"
	sturdy = 15

/mob/living/simple_animal/hostile/undead/beast/bear
	name = "undead bear"
	desc = "A dead bear that walks. Its hide hangs in rags."
	icon = 'dwarfs/icons/mob/64x64.dmi'
	icon_state = "bear"
	icon_living = "bear"
	pixel_x = -16
	base_pixel_x = -16
	limb_masks = 'dwarfs/icons/effects/limb_masks_bear.dmi'
	limb_joints_type = /datum/limb_joints/bear
	limb_manner = "shamble"
	limb_blows = list("slash", "bite", "slash")
	limb_fidgets = list("tremble", "look round")
	loot = list(/obj/item/stack/sheet/bone, /obj/item/stack/sheet/bone, /obj/item/stack/sheet/bone)
	melee_damage_lower = 10
	melee_damage_upper = 18
	attack_verb_simple = "claw"
	attack_verb_continuous = "claws"
	attack_sound = 'sound/weapons/slice.ogg'
	sturdy = 220

/// The wild animals of the surface where the land is evil: fewer live ones, and dead ones among them.
/proc/evil_wildlife(list/kinds)
	var/strength = embark_site().evil_strength()
	if(!strength)
		return kinds
	return kinds + list(
		new /datum/wildlife_kind(/mob/living/simple_animal/hostile/undead/beast, 70 * strength, 1, 3),
		new /datum/wildlife_kind(/mob/living/simple_animal/hostile/undead/beast/chicken, 40 * strength, 1, 3),
		new /datum/wildlife_kind(/mob/living/simple_animal/hostile/undead/beast/bear, 10 * strength))

// ---- burning ----------------------------------------------------------------------------------------

/// What somebody does to a dead body with I: a grave with a shovel, a fire with a flame. Returns TRUE when I was for that.
/mob/living/proc/tend_body(obj/item/I, mob/living/user)
	if(stat != DEAD || !istype(user) || user.a_intent == INTENT_HARM || !isturf(loc))
		return FALSE
	if(I.tool_behaviour == TOOL_SHOVEL)
		bury_with(I, user)
		return TRUE
	if(I.get_temperature() > 500)
		burn_with(I, user)
		return TRUE
	return FALSE

/// Sets fire to a body. Sleeps. Returns TRUE when it burns.
/mob/living/proc/burn_with(obj/item/I, mob/living/user)
	if(GetComponent(/datum/component/pyre))
		to_chat(user, span_warning("[src] is burning already."))
		return FALSE
	user.visible_message(span_notice("[user] holds [I] to [src]."), span_notice("You start setting fire to [src]..."))
	user.limb_work_as("put low")
	if(!do_after(user, PYRE_LIGHT_TIME, src) || QDELETED(src) || QDELETED(I) || !user.is_holding(I) || I.get_temperature() <= 500 || stat != DEAD || !isturf(loc) || !within_reach(user, src))
		return FALSE
	log_game("[key_name(user)] set fire to the body of [key_name(src)].")
	return !!AddComponent(/datum/component/pyre)

/// A body that burns: in PYRE_TIME nothing is left of it but ash and what it had on. Rain may put it out.
/datum/component/pyre
	dupe_mode = COMPONENT_DUPE_UNIQUE
	var/left = PYRE_TIME
	var/obj/effect/pyre_flames/flames

/datum/component/pyre/Initialize()
	var/mob/living/body = parent
	if(!istype(body) || body.stat != DEAD || !isturf(body.loc))
		return COMPONENT_INCOMPATIBLE
	flames = storey_new(/obj/effect/pyre_flames, body.loc, storey_of(body))
	START_PROCESSING(SSobj, src)

/datum/component/pyre/Destroy(force, silent)
	STOP_PROCESSING(SSobj, src)
	QDEL_NULL(flames)
	return ..()

/datum/component/pyre/process(delta_time)
	burn(delta_time * (1 SECONDS))

/// Burns for time. Returns FALSE when it went out or is done.
/datum/component/pyre/proc/burn(time)
	var/mob/living/body = parent
	if(body.stat != DEAD || !isturf(body.loc) || get_turf(flames) != body.loc)
		qdel(src)
		return FALSE
	if(GLOB.fortress.falling() && falls_on(body) && prob(PYRE_RAIN_CHANCE))
		body.visible_message(span_notice("The flames on [body] go out."))
		qdel(src)
		return FALSE
	left -= time
	if(left > 0)
		return TRUE
	body.burned_away()
	return FALSE

/// Nothing is left of the body but ash and what it had on. Whoever is burned is at rest.
/mob/living/proc/burned_away()
	var/turf/T = loc
	var/on = storey_of(src)
	storey_new(/obj/effect/decal/cleanable/ash, T, on)
	if(src in GLOB.dwarf_list)
		GLOB.fortress.add_chronicle("The body of [real_name] was burned.")
	visible_message(span_notice("Nothing is left of [src] but ash."))
	for(var/obj/item/I in get_equipped_items(TRUE) + held_items)
		if(!QDELETED(I) && dropItemToGround(I, TRUE))
			I.set_storey(on)
	qdel(src)

/obj/effect/pyre_flames
	name = "flames"
	desc = "A body burns here."
	icon = 'icons/effects/fire.dmi'
	icon_state = "flame1"
	anchored = TRUE
	layer = ABOVE_MOB_LAYER
	light_range = 3
	light_power = 1
	light_color = LIGHT_COLOR_FIRE
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	world_save_tracked = FALSE

/obj/effect/pyre_flames/Initialize(mapload)
	. = ..()
	icon_state = "flame[rand(1, FIRE_FLAME_STATES)]"
	pixel_x = rand(-8, -2)
	pixel_y = rand(2, 6)
	var/mutable_appearance/flame = mutable_appearance(icon, "flame[rand(1, FIRE_FLAME_STATES)]")
	flame.pixel_x = rand(8, 12)
	flame.pixel_y = rand(-6, -2)
	add_overlay(flame)

// ---- graves -----------------------------------------------------------------------------------------

/// TRUE where a grave can be dug on storey of T: soft ground, with no grave or anything built on it.
/proc/grave_ground(turf/T, storey = 0)
	if(!T || T.is_blocked_turf(TRUE, storey = storey) || storey_locate_at(/obj/structure/grave, T, storey) || storey_locate_at(/obj/structure/plant, T, storey) || liquid_covers(T, storey, 1))
		return FALSE
	if(storey > 0)
		var/obj/structure/storey/floor/hill = storey_piece_at(T, storey, /obj/structure/storey/floor)
		return hill?.is_grassy()
	return !storey && istype(T, /turf/open/floor/dirt)

/// Buries this body where it lies. Sleeps. Returns the grave, or null.
/mob/living/proc/bury_with(obj/item/shovel, mob/living/user)
	RETURN_TYPE(/obj/structure/grave)
	var/turf/T = loc
	var/on = storey_of(src)
	if(!grave_ground(T, on))
		to_chat(user, span_warning((storey_locate_at(/obj/structure/grave, T, on) ? "There is a grave here already." : "The ground here is too hard for a grave. Move [src] to open soil or grass.")))
		return null
	user.visible_message(span_notice("[user] starts digging a grave for [src]."), span_notice("You start digging a grave for [src]..."))
	user.limb_work_as("dig")
	playsound(T, 'sound/effects/shovel_dig.ogg', 40, TRUE)
	if(!do_after(user, GRAVE_DIG_TIME * shovel.toolspeed, src) || QDELETED(src) || QDELETED(shovel) || !user.is_holding(shovel) || stat != DEAD || loc != T || storey_of(src) != on || !within_reach(user, src) || !grave_ground(T, on))
		return null
	var/obj/structure/grave/grave = storey_new(/obj/structure/grave, T, on)
	grave.take_in(src)
	user.visible_message(span_notice("[user] buries [src]."), span_notice("You bury [src]."))
	return grave

/obj/structure/grave
	name = "grave"
	desc = "A mound of fresh earth with a stone at its head."
	icon = 'dwarfs/icons/structures/grave.dmi'
	icon_state = "mound1"
	anchored = TRUE
	density = FALSE
	layer = TURF_LAYER + 0.09
	resistance_flags = FIRE_PROOF | ACID_PROOF
	/// Who lies here.
	var/buried

/obj/structure/grave/Initialize(mapload)
	. = ..()
	icon_state = "mound[rand(1, 3)]"

/// Lays body in it.
/obj/structure/grave/proc/take_in(mob/living/body)
	body.pulledby?.stop_pulling()
	qdel(body.GetComponent(/datum/component/pyre))
	body.forceMove(src)
	buried = body.real_name || body.name
	name = "grave of [buried]"
	if(body in GLOB.dwarf_list)
		GLOB.fortress.add_chronicle("[buried] was buried.")
		GLOB.fortress.check_ghosts()

/obj/structure/grave/examine(mob/user)
	. = ..()
	. += span_notice("A shovel would open it.")

/obj/structure/grave/attackby(obj/item/I, mob/living/user, params)
	if(I.tool_behaviour != TOOL_SHOVEL || !istype(user))
		return ..()
	user.visible_message(span_notice("[user] starts opening [src]."), span_notice("You start opening [src]..."))
	user.limb_work_as("dig")
	playsound(src, 'sound/effects/shovel_dig.ogg', 40, TRUE)
	if(do_after(user, GRAVE_OPEN_TIME * I.toolspeed, src) && !QDELETED(src) && !QDELETED(I) && user.is_holding(I) && within_reach(user, src))
		open_up()
	return TRUE

/// Everybody in it lies on the ground again, and it is gone.
/obj/structure/grave/proc/open_up()
	var/on = storey_of(src)
	for(var/mob/living/body in src)
		body.forceMove(loc)
		body.set_storey(on)
	qdel(src)

/obj/structure/grave/Destroy()
	for(var/mob/living/body in src)
		var/on = storey_of(src)
		body.forceMove(drop_location())
		body.set_storey(on)
	return ..()

// ---- saves ------------------------------------------------------------------------------------------

/// Notes in record where dead H rests: a grave, a sarcophagus, or on its feet.
/proc/save_resting_place(mob/living/carbon/human/H, list/record)
	if(istype(H.loc, /obj/structure/grave) || istype(H.loc, /obj/structure/closet/crate/sarcophagus))
		record["laid_in"] = TRUE
	else if(H.walks_undead())
		record["risen"] = TRUE

/// Puts dead H back where save_resting_place() found it. The graves are there already.
/proc/load_resting_place(mob/living/carbon/human/H, list/record)
	if(record["risen"])
		H.lain_outside = RISE_LONGEST // up again before long
		return
	if(!record["laid_in"])
		return
	var/on = storey_of(H)
	var/obj/structure/grave/grave = storey_locate_at(/obj/structure/grave, H.loc, on)
	if(grave)
		H.forceMove(grave)
		return
	var/obj/structure/closet/crate/sarcophagus/coffin = storey_locate_at(/obj/structure/closet/crate/sarcophagus, H.loc, on)
	if(coffin && !coffin.opened)
		H.forceMove(coffin)

#undef RISE_LONGEST
#undef RISE_SOONEST
#undef RISE_TIME
#undef RISEN_COLOUR
#undef GRAVE_DIG_TIME
#undef GRAVE_OPEN_TIME
#undef PYRE_LIGHT_TIME
#undef PYRE_TIME
#undef PYRE_RAIN_CHANCE

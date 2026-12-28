// Loose water and magma: what one tile holds, how it moves on, and what it does to whoever and
// whatever stands in it. How tiles, lakes and storeys hang together is in liquid_flow.dm.
//
// Art: dwarfs/icons/effects/liquid.dmi (puddles on a floor, tools/sprites/create_liquids.py) and the
// water and magma of the lakes, for channels and for the middle of a flood.

/// Damage for each look at somebody under water, once they are out of breath.
#define DROWN_DAMAGE 9
/// Looks at them until then, two seconds apart.
#define DROWN_BREATH 6
#define LIQUID_BURN 20
#define LIQUID_BURN_STACKS 10
/// Small things swept along from a tile in one go.
#define LIQUID_SWEEPS 3

/obj/effect/liquid
	name = "water"
	desc = "It runs where it can."
	icon = 'dwarfs/icons/turf/water.dmi'
	icon_state = "water-255"
	anchored = TRUE
	layer = LOW_OBJ_LAYER - 0.05
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	/// LIQUID_WATER or LIQUID_MAGMA.
	var/kind = LIQUID_WATER
	/// 1 to LIQUID_FULL.
	var/depth = 0

/obj/effect/liquid/Initialize(mapload, new_kind, new_storey)
	if(new_kind)
		kind = new_kind
	. = ..()
	if(!isnull(new_storey))
		set_storey(new_storey)
	SSliquids.liquids[src] = TRUE
	LAZYADD(GLOB.loose_liquids[loc], src)

/obj/effect/liquid/Destroy()
	var/turf/T = loc
	SSliquids.liquids -= src
	SSliquids.active -= src
	var/list/here = GLOB.loose_liquids[T]
	if(here)
		here -= src
		if(!length(here))
			GLOB.loose_liquids -= T
	depth = 0
	. = ..()
	if(isturf(T))
		slow_people(T)
		show_around(T)
		liquid_stir(T, storey)

/obj/effect/liquid/world_save_loaded()
	. = ..()
	depth = clamp(round(depth), 0, LIQUID_FULL)
	if(!depth)
		qdel(src)
		return
	refresh()
	// The rest of the world comes back first.
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(liquid_ground_changed), loc, storey), 2 SECONDS)

/// It stays where it was made.
/obj/effect/liquid/Move()
	return FALSE

/obj/effect/liquid/ex_act(severity, target)
	return

/obj/effect/liquid/examine(mob/user)
	. = ..()
	. += span_notice("It is [liquid_depth_words(depth)].")

/proc/liquid_depth_words(depth)
	switch(depth)
		if(1)
			return "a thin film"
		if(2 to 3)
			return "up to the knees"
		if(4 to 5)
			return "up to the chest"
	return "over a dwarf's head"

/// TRUE while winter holds water on or over the surface at T.
/proc/liquid_freezes(turf/T, storey)
	return storey >= 0 && surface_is_frozen() && T.z == GLOB.surface_z

/obj/effect/liquid/proc/is_frozen()
	return kind == LIQUID_WATER && liquid_freezes(loc, storey)

/// Has it move again.
/obj/effect/liquid/proc/stir()
	SSliquids.active[src] = TRUE

/obj/effect/liquid/proc/take(amount)
	set_depth(depth - amount)

/obj/effect/liquid/proc/set_depth(new_depth)
	new_depth = clamp(new_depth, 0, LIQUID_FULL)
	if(new_depth == depth)
		return
	if(!new_depth)
		qdel(src)
		return
	var/first = !depth
	depth = new_depth
	refresh()
	slow_people(loc)
	liquid_stir(loc, storey)
	if(!first)
		return
	show_around(loc)
	if(kind != LIQUID_WATER)
		touch_things()
		return
	put_out_fortress_fire(loc, storey)
	for(var/obj/O in loc) // any storey: checked here
		if(O.storey == storey && O != src)
			O.extinguish()
	water_fields()

/// Everything loose that it hangs together with: beside it, under it and over it.
/obj/effect/liquid/proc/neighbours()
	. = list()
	for(var/dir in GLOB.cardinals)
		var/obj/effect/liquid/L = liquid_at(get_step(src, dir), storey)
		if(L)
			. += L
	var/turf/drop = liquid_drop(loc, storey)
	var/obj/effect/liquid/below = drop && liquid_at(drop, liquid_storey_under(storey))
	if(below)
		. += below
	var/turf/over = liquid_over(loc, storey)
	var/obj/effect/liquid/above = over && liquid_at(over, liquid_storey_over(storey))
	if(above)
		. += above

// ---- running on -----------------------------------------------------------------------------

/// One turn: it falls, or evens out with the tiles beside it. It rests once nothing moved.
/obj/effect/liquid/proc/flow(turn)
	if(kind == LIQUID_MAGMA && turn % LIQUID_MAGMA_PACE)
		return
	if(!isturf(loc) || is_frozen())
		SSliquids.active -= src
		return
	var/turf/drop = liquid_drop(loc, storey)
	var/under = liquid_storey_under(storey)
	if(drop && liquid_open(drop, under))
		var/fallen = liquid_give(drop, under, kind, depth)
		if(fallen)
			if(fallen > 2)
				playsound(drop, 'sound/effects/slosh.ogg', 25, TRUE)
			take(fallen)
			return
	var/moved = FALSE
	var/ground = liquid_ground(loc, storey)
	for(var/dir in shuffle(GLOB.cardinals))
		var/turf/T = get_step(src, dir)
		if(!liquid_open(T, storey))
			continue
		var/amount = 0
		var/lake = liquid_source_at(T, storey)
		if(lake)
			if(lake != kind)
				amount = depth
			else if(ground + depth > 0)
				amount = min(depth, ground + depth)
		else
			var/obj/effect/liquid/other = liquid_at(T, storey)
			if(other && other.kind != kind)
				amount = min(depth, other.depth)
			else
				var/gap = ground + depth - liquid_ground(T, storey) - (other ? other.depth : 0)
				if(gap >= 2)
					amount = min(depth, max(1, round(gap / 2)))
		if(!amount)
			continue
		amount = liquid_give(T, storey, kind, amount)
		if(!amount)
			continue
		moved = TRUE
		if(amount >= 2 && kind == LIQUID_WATER)
			sweep(T)
		take(amount)
		if(QDELETED(src))
			return
	if(moved)
		return
	SSliquids.active -= src
	if(ground && depth < LIQUID_FULL)
		SSliquids.thirsty = TRUE

/// Carries a few small loose things along to T.
/obj/effect/liquid/proc/sweep(turf/T)
	if(T.density || !storey_floor_at(T, storey))
		return
	var/left = LIQUID_SWEEPS
	for(var/obj/item/I in loc) // any storey: checked here
		if(I.storey != storey || I.anchored || I.w_class > WEIGHT_CLASS_NORMAL || !prob(40))
			continue
		step_towards(I, T)
		if(!--left)
			return

// ---- what it does ---------------------------------------------------------------------------

/// How much slower somebody gets on in the liquid of T on storey.
/proc/liquid_slowdown(turf/T, storey)
	var/obj/effect/liquid/L = liquid_at(T, storey)
	return L && !L.is_frozen() && !liquid_bridged(T, storey) ? L.depth * 0.3 : 0

/// Shows somebody in the water up to where it reaches.
/mob/living/proc/show_wading()
	var/new_wading = 0
	if(length(GLOB.loose_liquids) && isturf(loc) && !(movement_type & (FLYING | FLOATING)))
		var/obj/effect/liquid/L = liquid_at(loc, storey)
		if(L && !L.is_frozen() && !liquid_bridged(loc, storey))
			new_wading = body_position == LYING_DOWN ? min(round(L.depth / 2), 1) : round(L.depth / 2)
	if(ishuman(src) && (!new_wading || new_wading == 3))
		var/mob/living/carbon/human/H = src
		if(H.in_deep_water())
			new_wading = 4
		else if(!new_wading && !buckled)
			new_wading = H.lake_wading()
	if(new_wading == wading)
		return
	var/static/list/fronts = list(new /obj/effect/wading, new /obj/effect/wading/belt, new /obj/effect/wading/chest, new /obj/effect/wading/swim)
	if(wading)
		vis_contents -= fronts[wading]
	wading = new_wading
	if(wading)
		vis_contents += fronts[wading]

/// The water in front of whoever stands in it. Everybody as deep in it shows the same one.
/obj/effect/wading
	icon = 'dwarfs/icons/effects/liquid.dmi'
	icon_state = "wade-1"
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	layer = ABOVE_MOB_LAYER
	vis_flags = VIS_INHERIT_PLANE
	appearance_flags = KEEP_APART | RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM | PIXEL_SCALE

/obj/effect/wading/belt
	icon_state = "wade-2"

/obj/effect/wading/chest
	icon_state = "wade-3"

/// It reaches further down, over legs that kick.
/obj/effect/wading/swim
	icon = 'dwarfs/icons/effects/swimming.dmi'
	icon_state = "swim"
	pixel_x = -8
	pixel_y = -16

/obj/effect/liquid/proc/slow_people(turf/T)
	for(var/mob/living/L in T) // any storey: checked here
		if(L.storey == storey)
			L.update_turf_movespeed(T)

/// Every two seconds, for whoever and whatever is in it.
/obj/effect/liquid/proc/touch_things()
	if(!isturf(loc) || (kind == LIQUID_WATER && (depth < 2 || is_frozen())) || liquid_bridged(loc, storey))
		return
	for(var/atom/movable/AM as anything in loc) // any storey: checked here
		if(AM.storey != storey || AM == src)
			continue
		if(isliving(AM))
			var/mob/living/L = AM
			if(L.movement_type & (FLYING | FLOATING))
				continue
			if(kind == LIQUID_MAGMA)
				burn_somebody(L)
			else
				soak(L)
		else if(kind == LIQUID_MAGMA && isobj(AM))
			burn_thing(AM)

/obj/effect/liquid/proc/soak(mob/living/L)
	L.extinguish_mob()
	if(L.stat == DEAD || HAS_TRAIT(L, TRAIT_NOBREATH))
		return
	// Somebody in a channel has their head over the ground beside it.
	var/lying = L.body_position == LYING_DOWN
	if(depth < (lying ? LIQUID_OVERHEAD_LYING : LIQUID_OVERHEAD) || (!lying && liquid_ground(loc, storey)))
		return
	if(ishuman(L))
		var/mob/living/carbon/human/H = L
		if(H.stay_afloat())
			return
	L.go_under()

/// Every two seconds that somebody's head is under water: they hold their breath, then they drown.
/mob/living/proc/go_under()
	if(world.time > last_under_water + 5 SECONDS)
		under_water = 0
		to_chat(src, span_userdanger("The water closes over your head!"))
	last_under_water = world.time
	if(++under_water <= DROWN_BREATH)
		return
	if(under_water == DROWN_BREATH + 1)
		to_chat(src, span_userdanger("You can't breathe!"))
	adjustOxyLoss(DROWN_DAMAGE)

/mob/living
	/// How many times in a row the water was found over their head, and when it last was.
	var/tmp/under_water = 0
	var/tmp/last_under_water = -INFINITY
	/// How deep in water they are shown, 0 to 3.
	var/tmp/wading = 0

/obj/effect/liquid/proc/burn_somebody(mob/living/L)
	if(WEATHER_LAVA in L.weather_immunities)
		return
	L.adjustFireLoss(LIQUID_BURN)
	if(QDELETED(L))
		return
	L.adjust_fire_stacks(LIQUID_BURN_STACKS)
	L.IgniteMob()

/// Things burn up in it, and so does furniture of wood. What is made of stone or metal stands it.
/obj/effect/liquid/proc/burn_thing(obj/O)
	if(O.resistance_flags & (LAVA_PROOF | INDESTRUCTIBLE) || O.throwing || iseffect(O) || istype(O, /obj/structure/storey))
		return
	if(isitem(O) ? istype(O, /obj/item/stack/ore) || istype(O, /obj/item/ingot) : !fortress_flammable(O))
		return
	O.resistance_flags |= FLAMMABLE
	O.fire_act(10000, 1000)

/// Fields beside it get their water.
/obj/effect/liquid/proc/water_fields()
	if(storey || kind != LIQUID_WATER || depth < 2)
		return
	for(var/turf/open/floor/tilled/field in range(1, loc))
		if(field.waterlevel < field.watermax)
			field.waterlevel = field.watermax
			field.update_appearance()

// ---- in people's hands ------------------------------------------------------------------------

/obj/effect/liquid/attack_hand(mob/living/user, list/modifiers)
	if(kind != LIQUID_WATER || !ishuman(user))
		return ..()
	if(is_frozen())
		to_chat(user, span_warning("It is frozen solid."))
		return TRUE
	to_chat(user, span_notice("You start drinking from [src]..."))
	user.limb_work_as("scoop")
	if(!do_after(user, 5 SECONDS, src) || QDELETED(src) || QDELETED(user) || !same_storey(user, src) || is_frozen())
		return TRUE
	playsound(user, 'sound/items/drink.ogg', rand(10, 50), TRUE)
	user.adjust_hydration(rand(50, 90), /datum/reagent/water)
	to_chat(user, span_notice("You drink from [src]."))
	return TRUE

/obj/effect/liquid/attackby(obj/item/I, mob/living/user, params)
	if(kind == LIQUID_WATER && I.is_refillable() && I.reagents)
		if(is_frozen())
			to_chat(user, span_warning("It is frozen solid."))
		else if(I.reagents.total_volume >= I.reagents.maximum_volume)
			to_chat(user, span_warning("[I] is full!"))
		else
			to_chat(user, span_notice("You fill [I] with water."))
			I.reagents.add_reagent(/datum/reagent/water, I.reagents.maximum_volume - I.reagents.total_volume)
		return TRUE
	// What is built in water is marked out on the ground under it.
	if(istype(I, /obj/item/builder_hammer) && isturf(loc))
		if(storey)
			storey_cell_attackby(loc, storey, I, user)
		else
			I.afterattack(loc, user, TRUE, params)
		return TRUE
	return ..()

// ---- how it looks -------------------------------------------------------------------------------

/obj/effect/liquid/proc/refresh()
	var/frozen = is_frozen()
	if(kind == LIQUID_MAGMA)
		name = "magma"
		desc = "Molten rock on the move."
	else
		name = frozen ? "ice" : "water"
		desc = frozen ? "Frozen water. It will thaw in spring." : initial(desc)
	mouse_opacity = depth >= 2 ? MOUSE_OPACITY_ICON : MOUSE_OPACITY_TRANSPARENT
	alpha = kind == LIQUID_MAGMA ? 200 + depth * 7 : 90 + depth * 22
	if(kind == LIQUID_MAGMA && !light_range)
		set_light(2, 0.7, LIGHT_COLOR_FIRE)
	update_appearance()

/// Joins what lies beside T to it, or parts it again.
/obj/effect/liquid/proc/show_around(turf/T)
	for(var/dir in GLOB.alldirs)
		var/turf/beside = get_step(T, dir)
		var/obj/effect/liquid/L = liquid_at(beside, storey)
		if(L)
			L.update_appearance()
		else if(!storey && beside && beside.smoothing_junction != null && liquid_source_at(beside, 0) == kind)
			beside.smooth_icon()

/// TRUE when the liquid of kind on T on storey lies in the ground, level with a lake.
/proc/liquid_lies_level(turf/T, storey, kind)
	if(!T)
		return FALSE
	if(liquid_source_at(T, storey) == kind)
		return TRUE
	var/obj/effect/liquid/L = liquid_at(T, storey)
	return L?.kind == kind && liquid_ground(T, storey)

/// The shape of the lake or channel of kind on T by what lies beside it, numbered as in icon_smoothing.dm.
/proc/liquid_shape(turf/T, storey, kind)
	var/static/list/corners = alist(NORTHEAST = (1<<4), SOUTHEAST = (1<<5), SOUTHWEST = (1<<6), NORTHWEST = (1<<7))
	. = NONE
	for(var/dir in GLOB.alldirs) // the sides come first
		var/corner = corners[dir]
		if((!corner || (. & dir) == dir) && liquid_lies_level(get_step(T, dir), storey, kind))
			. |= corner || dir

/obj/effect/liquid/update_icon_state()
	. = ..()
	if(!isturf(loc))
		return
	var/lake_icon = kind == LIQUID_MAGMA ? 'dwarfs/icons/turf/lava.dmi' : 'dwarfs/icons/turf/water.dmi'
	if(liquid_ground(loc, storey))
		icon = lake_icon
		icon_state = liquid_state(kind, loc, liquid_shape(loc, storey, kind))
	else
		var/joined = NONE
		for(var/dir in GLOB.cardinals)
			var/turf/T = get_step(src, dir)
			var/obj/effect/liquid/L = liquid_at(T, storey)
			if(L?.kind == kind || liquid_source_at(T, storey) == kind)
				joined |= dir
		icon = joined == 15 ? lake_icon : 'dwarfs/icons/effects/liquid.dmi'
		icon_state = joined == 15 ? liquid_state(kind, loc) : "[kind]-[joined]"
	if(is_frozen())
		icon = lake_icon
		icon_state = "ice-[x % 8]-[y % 8]"

/// The banks of a channel, in the colour of the ground beside it.
/obj/effect/liquid/update_overlays()
	. = ..()
	if(!isturf(loc) || !liquid_ground(loc, storey) || is_frozen())
		return
	var/shape = liquid_shape(loc, storey, kind)
	if(shape == 255)
		return
	var/list/banks = liquid_border_materials(loc, shape)
	if(storey)
		for(var/i in 1 to length(banks))
			banks[i] = banks[i] && /datum/material/stone
	. += image(create_material_icon(null, kind == LIQUID_MAGMA ? 'dwarfs/icons/turf/lava_borders.dmi' : 'dwarfs/icons/turf/water_borders.dmi', "[kind]-[shape]", banks))

// A lake joins a channel that is full of the same.
/turf/open/water/set_smoothed_icon_state(new_junction)
	return ..(length(GLOB.loose_liquids) ? new_junction | liquid_shape(src, 0, LIQUID_WATER) : new_junction)

/turf/open/lava/set_smoothed_icon_state(new_junction)
	return ..(length(GLOB.loose_liquids) ? new_junction | liquid_shape(src, 0, LIQUID_MAGMA) : new_junction)

#undef DROWN_DAMAGE
#undef DROWN_BREATH
#undef LIQUID_BURN
#undef LIQUID_BURN_STACKS
#undef LIQUID_SWEEPS

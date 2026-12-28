// Fire (Fortress Mode), after Dwarf Fortress.
//
// A fire is a /obj/effect/fortress_fire on a tile (and storey). Every two seconds it:
// - burns what is flammable on its tile: wood (by material), cloth, leather, plants,
//   trees, logs and planks, and anything marked FLAMMABLE;
// - sets whoever stands in it on fire;
// - burns grass down to dirt;
// - may spread to a neighbouring tile with something to burn;
// and goes out once nothing is left to burn.
//
// Fires start from the dragon's breath, from burning objects (SSfire_burning), and
// from start_fortress_fire(). Water (a splashed bucket) puts a fire out, and so does rain (weather.dm).

#define FIRE_SPREAD_CHANCE 25
#define FIRE_DAMAGE 8
/// How likely rain or snow puts out an open fire in a round of burning, in percent.
#define FIRE_RAIN_CHANCE 25

GLOBAL_LIST_EMPTY(fortress_fires)

/// TRUE when O can burn.
/proc/fortress_flammable(obj/O)
	if(QDELETED(O) || istype(O, /obj/effect) || (O.resistance_flags & (FIRE_PROOF | INDESTRUCTIBLE)))
		return FALSE
	if(O.resistance_flags & FLAMMABLE)
		return TRUE
	var/static/list/burnables = typecacheof(list(/obj/structure/plant, /obj/item/log, /obj/item/stack/sheet/planks, /obj/item/stack/sheet/cloth, /obj/item/stack/sheet/leather, /obj/item/growable))
	if(is_type_in_typecache(O, burnables))
		return TRUE
	var/list/parts = islist(O.materials) ? O.materials : (O.materials ? list(O.materials) : list())
	for(var/part in parts)
		var/material = islist(O.materials) ? O.materials[part] : part
		if(ispath(material, /datum/material/wood))
			return TRUE
	return FALSE

/// TRUE when tile T (on storey) has something to burn.
/proc/fortress_fire_fuel(turf/T, storey = 0)
	if(!T)
		return FALSE
	if(storey)
		if(!storey_walkable(T, storey))
			return FALSE
	else
		if(!isopenturf(T) || isopenspace(T))
			return FALSE
		if(istype(T, /turf/open/floor/dirt/grass))
			return TRUE
	for(var/obj/O in T)
		if(storey_of(O) == storey && fortress_flammable(O))
			return TRUE
	return FALSE

/// The fire on T (on storey), or null.
/proc/fortress_fire_at(turf/T, storey = 0)
	for(var/obj/effect/fortress_fire/F in T)
		if(F.storey == storey && !QDELETED(F))
			return F
	return null

/// Starts a fire on T (on storey) if there is something to burn. Returns the fire, or null.
/proc/start_fortress_fire(turf/T, storey = 0)
	if(!T || fortress_fire_at(T, storey) || !fortress_fire_fuel(T, storey))
		return null
	if(!length(GLOB.fortress_fires))
		tell_dwarves(span_userdanger("Fire! Something is burning in the fortress."))
		GLOB.fortress.add_chronicle("A fire broke out.")
	return storey_new(/obj/effect/fortress_fire, T, storey)

/// Puts out the fire on T (on storey). Returns TRUE if there was one.
/proc/put_out_fortress_fire(turf/T, storey = 0)
	var/obj/effect/fortress_fire/F = fortress_fire_at(T, storey)
	if(!F)
		return FALSE
	qdel(F)
	return TRUE

/obj/effect/fortress_fire
	name = "fire"
	desc = "Flames! Fetch water."
	icon = 'icons/effects/fire.dmi'
	icon_state = "flame1"
	anchored = TRUE
	layer = ABOVE_MOB_LAYER
	light_range = 3
	light_power = 1
	light_color = LIGHT_COLOR_FIRE
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT

/obj/effect/fortress_fire/Initialize(mapload)
	. = ..()
	lay_flames()
	GLOB.fortress_fires += src
	START_PROCESSING(SSobj, src)

/// Lays three to five flames about the tile. Each has its own place, size and pace, so a
/// large fire never shows rows of flames that all move together.
/obj/effect/fortress_fire/proc/lay_flames()
	var/flames = rand(3, 5)
	var/depth = 32 / flames
	var/last_x = rand(-14, 14)
	icon_state = "flame[rand(1, FIRE_FLAME_STATES)]"
	pixel_x = last_x
	pixel_y = 19 - round(rand() * depth)
	// From the back of the tile to the front, so the ones in front are drawn last.
	for(var/n in 1 to flames - 1)
		var/flame_x = rand(-14, 14)
		if(abs(flame_x - last_x) < 8)
			flame_x += flame_x > 0 ? -14 : 14
		last_x = flame_x
		var/mutable_appearance/flame = mutable_appearance(icon, "flame[rand(1, FIRE_FLAME_STATES)]")
		flame.appearance_flags = PIXEL_SCALE
		flame.pixel_x = flame_x - pixel_x
		flame.pixel_y = 19 - round((n + rand()) * depth) - pixel_y
		var/size = rand(75, 140) / 100
		flame.transform = matrix(pick(-size, size), 0, 0, 0, size, 0)
		add_overlay(flame)

/obj/effect/fortress_fire/Destroy()
	GLOB.fortress_fires -= src
	STOP_PROCESSING(SSobj, src)
	return ..()

/obj/effect/fortress_fire/process(delta_time)
	burn_tile()

/// One round of burning. Returns FALSE once the fire has gone out.
/obj/effect/fortress_fire/proc/burn_tile()
	var/turf/T = loc
	if(!isturf(T) || !fortress_fire_fuel(T, storey))
		qdel(src)
		return FALSE
	var/wet = GLOB.fortress.falling() && falls_on(src)
	if(wet && prob(FIRE_RAIN_CHANCE))
		qdel(src)
		return FALSE
	for(var/obj/O in T)
		if(storey_of(O) == storey && fortress_flammable(O))
			O.take_damage(FIRE_DAMAGE, BURN, FIRE, 0)
	for(var/mob/living/L in T)
		if(storey_of(L) == storey)
			if(L.stat == DEAD)
				L.AddComponent(/datum/component/pyre) // risen_dead.dm
				continue
			L.adjust_fire_stacks(1)
			L.IgniteMob()
	if(storey == 0 && istype(T, /turf/open/floor/dirt/grass) && prob(30))
		T.ChangeTurf(/turf/open/floor/dirt)
	for(var/direction in GLOB.cardinals)
		if(prob(wet ? FIRE_SPREAD_CHANCE / 4 : FIRE_SPREAD_CHANCE))
			start_fortress_fire(get_step(T, direction), storey)
	return TRUE

/// A dragon's breath sets fire to where its victim stands, once the flames are there.
/mob/living/simple_animal/hostile/cave_dragon/megabeast/dragon/proc/breathe_fire(mob/living/victim)
	if(creature_plays("breath"))
		var/obj/effect/temp_visual/fire_breath/flames = storey_new(/obj/effect/temp_visual/fire_breath, loc, storey_of(src))
		flames.blow_from(src)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(start_fortress_fire), get_turf(victim), storey_of(victim)), 0.6 SECONDS)

/// The flames out of a dragon's jaws. tools/sprites/create_motion_effects.py draws them, and says where in the picture
/// the jaws are.
/obj/effect/temp_visual/fire_breath
	name = "flames"
	icon = 'dwarfs/icons/effects/motion.dmi'
	icon_state = "fire_breath"
	randomdir = FALSE
	duration = 1.6 SECONDS

/// Lays the flames against the jaws of dragon.
/obj/effect/temp_visual/fire_breath/proc/blow_from(mob/living/dragon)
	var/way = limb_facing(dragon.dir)
	setDir(way)
	// Where its jaws are, from the corner of its tile.
	switch(way)
		if(EAST)
			pixel_x = 75
			pixel_y = -11
		if(WEST)
			pixel_x = -139
			pixel_y = -11
		if(SOUTH)
			pixel_x = -32
			pixel_y = -49
		else
			pixel_x = -32
			pixel_y = 63
			layer = dragon.layer - 0.01 // its head hides them where they begin

#undef FIRE_SPREAD_CHANCE
#undef FIRE_DAMAGE
#undef FIRE_RAIN_CHANCE

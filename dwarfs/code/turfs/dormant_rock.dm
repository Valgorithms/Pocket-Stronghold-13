// Dormant rock: cave rock nobody can see, costing next to nothing.
//
// About 87% of every cave level is solid rock. Rock walled in on every side
// is left as the world's default turf, which BYOND doesn't store per tile,
// instead of becoming a mineral turf with its own smoothing, hardness and
// init data. Whether it is sandstone, and any ore or troll in it, are kept in
// small tables on the level's generator. As soon as a neighbour opens (mined,
// dug, built, exploded or opened from above), it wakes into the real rock it
// stands for. The same idea as Civ13's rock storeys, where undug rock costs
// nothing until someone digs next to it.

/turf/closed/rock_dormant
	name = "rock"
	icon = 'dwarfs/icons/turf/walls_cavern.dmi'
	icon_state = "rockwall-255"
	opacity = TRUE
	density = TRUE
	smoothing_flags = NONE
	smoothing_groups = null
	canSmoothWith = null
	baseturfs = /turf/open/floor/rock
	// Born initialized, so SSatoms skips it and nothing is written per tile.
	flags_1 = RAD_PROTECT_CONTENTS_1 | RAD_NO_CONTAMINATE_1 | INITIALIZED_1

/turf/closed/rock_dormant/New(loc, ...)
	SHOULD_CALL_PARENT(FALSE)
	// Skips setup: setting anything here would make BYOND store the tile.
	return

/// The smoothing groups of mineral walls in the bitflag form Initialize
/// builds. Rock next to dormant rock smooths against these.
/proc/dormant_rock_smoothing_groups()
	var/static/list/groups
	if(!groups)
		var/list/raw = list(SMOOTH_GROUP_CLOSED_TURFS, SMOOTH_GROUP_MINERAL_WALLS)
		sortTim(raw, GLOBAL_PROC_REF(cmp_numeric_asc))
		SET_BITFLAG_LIST(raw)
		groups = raw
	return groups

/// Turns into the rock it stands for, with its ore, troll and the hardness of
/// its level. Returns the new turf.
/turf/closed/rock_dormant/proc/wake()
	var/datum/map_generator/generator = SSmapping.map_generators["[z]"]
	var/key = "[x],[y]"
	var/rock_type = /turf/closed/mineral/stone
	if(generator?.rock_mask)
		var/index = (y - 1) * world.maxx + x
		if(copytext(generator.rock_mask, index, index + 1) == "s")
			rock_type = /turf/closed/mineral/sand
	var/turf/closed/mineral/rock
	if(SSatoms.initialized == INITIALIZATION_INSSATOMS)
		rock = ChangeTurfQuick(rock_type, flags = CHANGETURF_DEFER_CHANGE)
	else
		rock = ChangeTurf(rock_type)
	if(!generator)
		return rock
	rock.set_hardness(generator.hardness_level)
	var/list/ore = LAZYACCESS(generator.buried_ore, key)
	if(ore)
		LAZYREMOVE(generator.buried_ore, key)
		rock_set_ore(rock, ore[1], ore[2])
	if(LAZYACCESS(generator.buried_trolls, key))
		LAZYREMOVE(generator.buried_trolls, key)
		if(istype(rock, /turf/closed/mineral/stone))
			var/turf/closed/mineral/stone/stone = rock
			stone.has_troll = TRUE
	return rock

/turf/closed/rock_dormant/ex_act(severity, target)
	var/turf/rock = wake()
	return rock.ex_act(severity, target)

/// Puts ore in rock turf T, dormant or not.
/proc/rock_set_ore(turf/closed/T, obj/item/stack/ore/ore, amount)
	if(istype(T, /turf/closed/mineral))
		var/turf/closed/mineral/rock = T
		rock.mineralType = ore
		rock.mineralAmt = amount
		rock.name = initial(ore.name)
		if(rock.flags_1 & INITIALIZED_1)
			rock.update_appearance(UPDATE_OVERLAYS)
		return
	if(istype(T, /turf/closed/rock_dormant))
		var/datum/map_generator/generator = SSmapping.map_generators["[T.z]"]
		if(generator)
			LAZYSET(generator.buried_ore, "[T.x],[T.y]", list(ore, amount))

/// TRUE when rock turf T holds ore, dormant or not.
/proc/rock_has_ore(turf/T)
	if(istype(T, /turf/closed/mineral))
		var/turf/closed/mineral/rock = T
		return !isnull(rock.mineralType)
	if(istype(T, /turf/closed/rock_dormant))
		var/datum/map_generator/generator = SSmapping.map_generators["[T.z]"]
		return !isnull(generator) && !isnull(LAZYACCESS(generator.buried_ore, "[T.x],[T.y]"))
	return FALSE

/// T, or the rock it wakes into when T is dormant rock. For code that is
/// about to act on a rock turf directly.
/proc/wake_if_dormant(turf/T)
	if(istype(T, /turf/closed/rock_dormant))
		var/turf/closed/rock_dormant/dormant = T
		return dormant.wake()
	return T

/// Wakes any dormant rock around T. Called when T opens up.
/turf/proc/wake_dormant_rock_around()
	for(var/turf/closed/rock_dormant/dormant in RANGE_TURFS(1, src))
		if(dormant != src)
			dormant.wake()
	if(istransparentturf(src))
		var/turf/closed/rock_dormant/below = SSmapping.get_turf_below(src)
		if(istype(below))
			below.wake()

/// After generation, wakes dormant rock that ended up next to something open
/// (rivers, lava, forests). Returns how many woke.
/proc/wake_exposed_dormant_rock(z)
	var/woken = 0
	for(var/turf/closed/rock_dormant/dormant in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		for(var/turf/nearby as anything in RANGE_TURFS(1, dormant))
			if(!nearby.opacity)
				dormant.wake()
				woken++
				break
	return woken

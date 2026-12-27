// Every lit turf used to get a lighting object at boot, about 480 bytes each.
// On the Fortress map that was 898,400 of them, most on solid rock that no one
// can see. Rock walled in on every side now gets none until a neighbour opens
// up (mined, dug or built), the same idea as Civ13's rock storeys where undug
// rock has no object at all.

/// TRUE when nobody can see this turf: it is opaque, all eight neighbours are
/// opaque, and nothing above looks down onto it.
/turf/proc/lighting_hidden()
	if(!opacity)
		return FALSE
	var/turf/above = SSmapping.get_turf_above(src)
	if(above && istransparentturf(above))
		return FALSE
	for(var/direction in GLOB.alldirs)
		var/turf/neighbour = get_step(src, direction)
		if(neighbour && !neighbour.opacity)
			return FALSE
	return TRUE

/// Boot skips lighting for hidden rock, ungenerated filler (/turf/open/genturf),
/// and sunlit areas with base_lighting_alpha > 0 (where area.lighting_effect already
/// provides base illumination and lighting_object is created lazily when dynamic lights touch T).
/turf/proc/lighting_skip_at_boot()
	if(type == /turf/open/genturf)
		return TRUE
	var/area/our_area = loc
	if(our_area?.base_lighting_alpha > 0)
		return TRUE
	return lighting_hidden()

/// Gives this turf a lighting object if its area is lit and it has none yet.
/// When force is FALSE, sunlit areas (base_lighting_alpha > 0) stay lazy until a dynamic light hits.
/turf/proc/lighting_ensure_object(force = FALSE)
	if(lighting_object || always_lit)
		return
	var/area/our_area = loc
	if(!our_area?.static_lighting)
		return
	if(!force && our_area.base_lighting_alpha > 0)
		return
	new /datum/lighting_object(src)

/// Called after a turf changes: the turf and anything it may have uncovered
/// (its neighbours, and the turf below when it now looks down) get lighting.
/turf/proc/lighting_reveal_around()
	if(opacity && !istransparentturf(src))
		lighting_ensure_object()
		return
	for(var/turf/nearby as anything in RANGE_TURFS(1, src))
		nearby.lighting_ensure_object()
	if(istransparentturf(src))
		var/turf/below = SSmapping.get_turf_below(src)
		below?.lighting_ensure_object()

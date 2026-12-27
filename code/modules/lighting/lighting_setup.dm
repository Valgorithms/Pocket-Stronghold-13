
/proc/create_all_lighting_objects()
	for(var/area/A in world)
		if(!A.static_lighting || A.base_lighting_alpha > 0)
			continue

		for(var/turf/T in A)
			if(T.always_lit || T.lighting_skip_at_boot())
				continue
			new/datum/lighting_object(T)
			CHECK_TICK
		CHECK_TICK

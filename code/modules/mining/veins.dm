/datum/vein
	var/turf/my_turf

/datum/vein/New(turf/my_turf)
	if(!my_turf)
		CRASH("Created new vein without turf.")
	src.my_turf = my_turf

/datum/vein/proc/generate(ore_type=null, ore_check=TRUE)
	if(!ore_type)
		CRASH("Tried to generate a vein withour ore type.")
	if(ore_check)
		for(var/turf/closed/M in RANGE_TURFS(12, my_turf))
			if(rock_has_ore(M))
				return FALSE
	SSblackbox.record_feedback("tally", "veins_generated", 1, ore_type)
	SSblackbox.record_feedback("tally", "veins_generated", 1, "total")
	return TRUE

/datum/vein/cluster
	var/core_radius
	var/outer_radius
	// Ore chance in core_radius
	var/core_spread_chance = 90
	// Ore chance in outer_radius
	var/outer_spread_chance = 40

/datum/vein/cluster/New(turf/my_turf)
	. = ..()
	core_radius = rand(0,2)
	outer_radius = core_radius+rand(1,3)

/datum/vein/cluster/generate(ore_type=null, ore_check=TRUE)
	if(!..())
		return
	var/list/core = circlerangeturfs(my_turf, core_radius)
	var/list/outer = circlerangeturfs(my_turf, outer_radius) - core
	for(var/turf/closed/M in core)
		if((istype(M, /turf/closed/mineral) || istype(M, /turf/closed/rock_dormant)) && prob(core_spread_chance))
			rock_set_ore(M, ore_type, rand(1, 5))
	for(var/turf/closed/M in outer)
		if((istype(M, /turf/closed/mineral) || istype(M, /turf/closed/rock_dormant)) && prob(outer_spread_chance))
			rock_set_ore(M, ore_type, rand(1, 5))

/datum/vein/line
	var/direction
	var/core_length
	var/outer_length
	var/core_width
	var/outer_width
	var/core_spread_chance = 80
	var/outer_spread_chance = 30

/datum/vein/line/New(turf/my_turf)
	. = ..()
	direction = rand(0, 1) // 0 is horizontal, 1 is vertical
	core_length = rand(3, 8)
	outer_length = core_length+rand(1, 5)
	core_width = rand(0, 1)
	outer_width = rand(2, 5)
	if(outer_length/outer_width < 2)
		outer_width = round(outer_length/2)

/datum/vein/line/generate(ore_type, ore_check)
	if(!..())
		return
	var/list/core = RECT_TURFS((direction ? core_length : core_width), (direction ? core_width : core_length), my_turf)
	var/list/outer = RECT_TURFS((direction ? outer_length : outer_width), (direction ? outer_width : outer_length), my_turf) - core
	for(var/turf/closed/M in core)
		if((istype(M, /turf/closed/mineral) || istype(M, /turf/closed/rock_dormant)) && prob(core_spread_chance))
			rock_set_ore(M, ore_type, rand(1, 5))
	for(var/turf/closed/M in outer)
		if((istype(M, /turf/closed/mineral) || istype(M, /turf/closed/rock_dormant)) && prob(outer_spread_chance))
			rock_set_ore(M, ore_type, rand(1, 5))

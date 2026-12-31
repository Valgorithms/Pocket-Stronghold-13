/turf/open/floor
	//NOTE: Floor code has been refactored, many procs were removed and refactored
	//- you should use istype() if you want to find out whether a floor has a certain type
	//- floor_tile is now a path, and not a tile obj
	name = "floor"
	desc = "This is a floor."
	icon = 'dwarfs/icons/turf/floors.dmi'
	base_icon_state = "floor"
	baseturfs = /turf/open/openspace

	footstep = FOOTSTEP_FLOOR
	barefootstep = FOOTSTEP_HARD_BAREFOOT
	clawfootstep = FOOTSTEP_HARD_CLAW
	heavyfootstep = FOOTSTEP_GENERIC_HEAVY
	flags_1 = NO_SCREENTIPS_1
	turf_flags = CAN_BE_DIRTY_1
	smoothing_flags = SMOOTH_BORDERS
	smoothing_groups = list(SMOOTH_GROUP_TURF_OPEN, SMOOTH_GROUP_OPEN_FLOOR)
	intact = TRUE
	tiled_dirt = TRUE

	/// a list of tool behaviors and respective time how long will it take to mine src with said tool
	var/list/digging_tools = null

	var/broken = FALSE
	var/burnt = FALSE

/turf/open/floor/Initialize(mapload)
	. = ..()
	if(digging_tools)
		digging_tools = string_list(digging_tools)

/turf/open/floor/proc/get_broken_states()
	return list()

/turf/open/floor/proc/get_burnt_states()
	return list()

/turf/open/floor/proc/coop_check_digged_state(expected_dug_up)
	return !QDELETED(src)

/turf/open/floor/proc/try_digdown(obj/item/I, mob/user)
	var/dig_time = digging_tools[I.tool_behaviour]
	var/site_key = coop_mining_site_key(src, 0, "floor_dig:[type]:1")
	if(coop_mining_user_busy(user, site_key))
		return
	to_chat(user, span_notice("You start digging [src]..."))
	if(I.use_coop_mining_tool(src, user, dig_time, site_key, volume = 50, used_skill = null))
		digdown(user)

/turf/open/floor/proc/digdown(mob/user)
	// On a storey map the level below is rock storey -1: dig stairs down into it (dwarfs/code/modules/storeys/storey_rock.dm).
	if(storey_map())
		if(storey_dig_stairs_down(src, 0, user))
			user.visible_message(span_notice("[user] digs stairs down into the rock."), span_notice("You dig stairs down into the rock."))
		return
	var/turf/TD = SSmapping.get_turf_below(src)
	if(TD)
		if(isclosedturf(TD))
			var/turf/closed/TC = TD
			if(TC.floor_type == type)
				TC.ScrapeAway()
			else if(islist(baseturfs) && (baseturfs.len < 2 || !(TC.floor_type in baseturfs)))
				baseturfs.Insert(2, TC.floor_type)
				baseturf_materials.Insert(2, TC.materials)
			else
				baseturfs = TC.floor_type
				baseturf_materials = TC.materials
		var/turf/newturf = ScrapeAway()
		if(isopenspace(newturf))
			user.visible_message(span_notice("[user] digs out a hole in the ground."), span_notice("You dig out a hole in the ground."))
	else
		to_chat(user, span_warning("Something very dense underneath!"))
		//TODO: make something bad happen!(clowns)

/turf/open/floor/ex_act(severity, target)
	var/shielded = is_shielded()
	..()
	if(severity != 1 && shielded && target != src)
		return
	if(target == src)
		ScrapeAway(flags = CHANGETURF_INHERIT_AIR)
		return
	if(target != null)
		severity = 3

	switch(severity)
		if(1)
			ScrapeAway(2, flags = CHANGETURF_INHERIT_AIR)
		if(2)
			switch(pick(1,2;75,3))
				if(1)
					ScrapeAway(flags = CHANGETURF_INHERIT_AIR)
				if(2)
					ScrapeAway(2, flags = CHANGETURF_INHERIT_AIR)
				if(3)
					if(prob(80))
						ScrapeAway(3, flags = CHANGETURF_INHERIT_AIR)
					else
						break_tile()
		if(3)
			if (prob(50))
				src.break_tile()

/turf/open/floor/is_shielded()
	for(var/obj/structure/A in contents)
		return 1

/turf/open/floor/attack_paw(mob/user)
	return attack_hand(user)

/turf/open/floor/proc/break_tile_to_plating()
	var/turf/open/floor/T = make_plating()
	if(!istype(T))
		return
	T.break_tile()

/turf/open/floor/proc/break_tile()
	if(broken)
		return
	if(get_broken_states())
		icon_state = pick(get_broken_states())
	broken = 1

/turf/open/floor/burn_tile()
	if(broken || burnt)
		return
	if(LAZYLEN(get_burnt_states()))
		icon_state = pick(get_burnt_states())
	else
		icon_state = pick(get_broken_states())
	burnt = 1

/turf/open/floor/proc/make_plating(force = FALSE)
	return ScrapeAway(flags = CHANGETURF_INHERIT_AIR)

///For when the floor is placed under heavy load. Calls break_tile(), but exists to be overridden by floor types that should resist crushing force.
/turf/open/floor/proc/crush()
	break_tile()

/turf/open/floor/ChangeTurf(path, list/new_baseturfs, list/new_baseturf_materials, flags, list/new_materials)
	if(!isfloorturf(src))
		return ..() //fucking turfs switch the fucking src of the fucking running procs
	if(!ispath(path, /turf/open/floor))
		return ..()
	var/old_dir = dir
	var/turf/open/floor/W = ..()
	W?.setDir(old_dir)
	W?.update_icon()
	return W

/turf/open/floor/attackby(obj/item/I, mob/user, params)
	if(!I || !user)
		return TRUE
	. = ..()
	if(.)
		return .

	if(digging_tools && (I.tool_behaviour in digging_tools))
		try_digdown(I, user)
		return
	if(user.a_intent == INTENT_HARM && istype(I, /obj/item/stack/sheet))
		var/obj/item/stack/sheet/sheets = I
		return sheets.on_attack_floor(user, params)
	else if(istype(I, /obj/item/sapling))
		var/obj/item/offhand = user.get_inactive_held_item()
		if(!offhand || offhand?.tool_behaviour != TOOL_SHOVEL)
			to_chat(user, span_warning("You need a shovel to plant [I]!"))
			return
		if(is_blocked_turf())
			to_chat(user, span_warning("\The [src] is already occupied!"))
			return
		var/obj/item/sapling/S = I
		var/obj/structure/plant/P = new S.plant_type(src)
		P.health = S.health
		P.growthstage = S.growthstage
		P.update_appearance()
		to_chat(user, span_notice("You plant [S]."))
		qdel(S)
		user.adjust_experience(/datum/skill/farming, rand(1,7))
	return FALSE

/turf/open/floor/crowbar_act(mob/living/user, obj/item/I)
	if(do_after(user, I.toolspeed * 0.5 SECONDS, src))
		if(intact && pry_tile(I, user))
			return TRUE

/turf/open/floor/proc/pry_tile(obj/item/I, mob/user, silent = FALSE)
	I.play_tool_sound(src, 80)
	return remove_tile(user, silent)

/turf/open/floor/proc/remove_tile(mob/user, silent = FALSE, force_plating)
	if(broken || burnt)
		broken = FALSE
		burnt = FALSE
		if(user && !silent)
			to_chat(user, span_notice("You remove the damaged tile."))
	else
		if(user && !silent)
			to_chat(user, span_notice("You remove the tile."))
	return make_plating(force_plating)

/turf/open/floor/acid_melt()
	ScrapeAway(flags = CHANGETURF_INHERIT_AIR)

/**********************Mineral deposits**************************/

/turf/closed/mineral //wall piece
	name = "rock"
	icon = 'dwarfs/icons/turf/walls_cavern.dmi'
	icon_state = "rockwall-0"
	smoothing_flags = SMOOTH_BITMASK | SMOOTH_BORDER | SMOOTH_BORDERS
	smoothing_groups = list(SMOOTH_GROUP_CLOSED_TURFS, SMOOTH_GROUP_MINERAL_WALLS)
	canSmoothWith = list(SMOOTH_GROUP_MINERAL_WALLS, SMOOTH_GROUP_CLOSED_TURFS)
	baseturfs = /turf/open/floor/rock
	opacity = TRUE
	density = TRUE
	base_icon_state = "rockwall"
	materials = /datum/material/stone
	debris_type = /obj/structure/debris/rock/large
	var/smooth_icon = 'dwarfs/icons/turf/walls_cavern.dmi'
	var/turf/open/floor/turf_type = /turf/open/floor/rock
	var/obj/item/stack/ore/mineralType = null
	var/mineralAmt = 3
	var/last_act = 0
	var/defer_change = 0

/turf/closed/mineral/set_smoothed_icon_state(new_junction)
	. = ..()
	if(mineralType && mineralAmt)
		update_appearance(UPDATE_OVERLAYS)

/turf/closed/mineral/update_overlays()
	. = ..()
	if(mineralType && mineralAmt)
		. += draw_ore(smoothing_junction)

/turf/closed/mineral/proc/draw_ore(new_junction)
		var/icon/ore = new(initial(mineralType.ore_icon), "[initial(mineralType.ore_basename)]-[new_junction]")
		. = ore

/turf/closed/mineral/get_smooth_underlay_icon(mutable_appearance/underlay_appearance, turf/asking_turf, adjacency_dir)
	if(turf_type)
		underlay_appearance.icon = initial(turf_type.icon)
		underlay_appearance.icon_state = initial(turf_type.icon_state)
		return TRUE
	return ..()

/turf/closed/mineral/attackby(obj/item/I, mob/user, params)
	if (!ISADVANCEDTOOLUSER(user))
		to_chat(usr, span_warning("You don't have the dexterity to do this!"))
		return

	if(I.tool_behaviour == TOOL_PICKAXE)
		var/turf/T = user.loc
		if (!isturf(T))
			return
		var/hardness_mod = hardness / max(I.hardness, 1)
		if(hardness_mod >= MAX_HARDNESS_QUOTIENT)
			playsound(src, pick('sound/effects/pickaxe_bounce1.ogg', 'sound/effects/pickaxe_bounce2.ogg'), 40, TRUE)
			to_chat(user, span_warning("\The [I] is too soft to mine [src]."))
			return
		var/time = 3 SECONDS * hardness_mod
		var/site_key = coop_mining_site_key(src, 0, "mineral_drill")
		if(coop_mining_user_busy(user, site_key))
			return
		to_chat(user, span_notice("You start picking [src]..."))

		var/datum/coop_mining_crew/crew = I.use_coop_mining_tool(src, user, time, site_key, volume = 50, used_skill = /datum/skill/mining)
		if(crew && ismineralturf(src))
			to_chat(user, span_notice("You finish cutting into the rock."))
			crew.notify_helpers(span_notice("Together you finish cutting into the rock."))
			gets_drilled(user, TRUE, crew)
			crew.record_tool_feedback("pick_used_mining")
	else if(I.tool_behaviour == TOOL_CHISEL)
		to_chat(user, span_notice("You start carving stone wall..."))
		if(I.use_tool(src, user, 5 SECONDS, volume=50, used_skill=/datum/skill/masonry))
			to_chat(user, span_notice("You finish carving stone wall."))
			user.adjust_experience(/datum/skill/masonry, rand(2,6))
			var/new_materials = materials
			var/turf/wall = ChangeTurf(/turf/closed/wall/stone, baseturfs, baseturf_materials)
			wall.apply_material(new_materials)
	else
		return attack_hand(user)

/turf/closed/mineral/attackby_secondary(obj/item/I, mob/user, params)
	if(I.tool_behaviour == TOOL_PICKAXE)
		if(!ISADVANCEDTOOLUSER(user))
			to_chat(user, span_warning("You don't have the dexterity to do this!"))
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		var/hardness_mod = hardness / max(I.hardness, 1)
		if(hardness_mod >= MAX_HARDNESS_QUOTIENT)
			playsound(src, pick('sound/effects/pickaxe_bounce1.ogg', 'sound/effects/pickaxe_bounce2.ogg'), 40, TRUE)
			to_chat(user, span_warning("\The [I] is too soft to mine [src]."))
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		var/time = 3 SECONDS * hardness_mod
		var/climb_dir = user.dir || NORTH
		var/site_key = coop_mining_site_key(src, 0, "mineral_stairs:[climb_dir]")
		if(coop_mining_user_busy(user, site_key))
			return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
		to_chat(user, span_notice("You start carving stairs out of [src]..."))
		var/datum/coop_mining_crew/crew = I.use_coop_mining_tool(src, user, time, site_key, volume = 50, used_skill = /datum/skill/mining)
		if(crew)
			if(ismineralturf(src) && storey_map())
				// Stairs up the rock to the storey over the surface (storey_build.dm).
				to_chat(user, span_notice("You finish cutting into the rock."))
				crew.notify_helpers(span_notice("Together you finish cutting into the rock."))
				var/turf/here = locate(x, y, z)
				gets_drilled(user, TRUE, crew)
				storey_build_stairs(here, 0, climb_dir)
			else if(ismineralturf(src))
				to_chat(user, span_notice("You finish cutting into the rock."))
				crew.notify_helpers(span_notice("Together you finish cutting into the rock."))
				var/obj/structure/stairs/S = new(src)
				S.dir = climb_dir
				S.apply_material(materials)
				gets_drilled(user, TRUE, crew)
		return SECONDARY_ATTACK_CANCEL_ATTACK_CHAIN
	else
		. = ..()

/turf/closed/mineral/proc/gets_drilled(mob/user, give_exp = FALSE, datum/coop_mining_crew/crew = null)
	var/to_spawn = 0
	var/mob/yield_user = crew?.best_miner || user
	if(yield_user)
		var/min_mod = yield_user.get_skill_modifier(/datum/skill/mining, SKILL_AMOUNT_MIN_MODIFIER)
		var/max_mod = yield_user.get_skill_modifier(/datum/skill/mining, SKILL_AMOUNT_MAX_MODIFIER)
		to_spawn = rand(mineralAmt + min_mod, mineralAmt + max_mod)
		if (mineralType && (mineralAmt > 0) && ispath(mineralType, /obj/item/stack))
			if(to_spawn > 1)
				new mineralType(src, mineralAmt)
				SSblackbox.record_feedback("tally", "ore_mined", mineralAmt, mineralType)
			else if(user)
				to_chat(user, span_warning("You failed to collect any ore from [src]!"))
	else// if no human caused this
		if (mineralType && (mineralAmt > 0) && ispath(mineralType, /obj/item/stack))
			new mineralType(src, mineralAmt)
	if(give_exp)
		var/exp_gain = (mineralType && (mineralAmt > 0)) ? (initial(mineralType.mine_experience) * max(to_spawn, 0)) : 0.8
		if(crew)
			crew.award_experience(/datum/skill/mining, exp_gain)
		else if(ishuman(user))
			var/mob/living/carbon/human/H = user
			H.adjust_experience(/datum/skill/mining, exp_gain)

	deep_dig_effects(user)
	raise_dust(src, 0, "dig_dust")
	var/flags = NONE
	if(defer_change) // TODO: make the defer change var a var for any changeturf flag
		flags = CHANGETURF_DEFER_CHANGE
	ScrapeAway(null, flags)
	addtimer(CALLBACK(src, PROC_REF(AfterChange)), 1, TIMER_UNIQUE)
	playsound(src, 'sound/effects/break_stone.ogg', 50, TRUE) //beautiful destruction

/turf/closed/mineral/attack_animal(mob/living/simple_animal/user)
	if((user.environment_smash & ENVIRONMENT_SMASH_WALLS) || (user.environment_smash & ENVIRONMENT_SMASH_RWALLS))
		gets_drilled(user)
	..()

/turf/closed/mineral/Bumped(atom/movable/AM)
	..()
	// Someone off the surface bumped into their own storey's rock, not this turf.
	if(GLOB.storey_pieces_count && storey_of(AM))
		if(ishuman(AM))
			var/mob/living/carbon/human/digger = AM
			var/obj/item/pick = digger.is_holding_tool(TOOL_PICKAXE)
			if(pick && !storey_dug(src, storey_of(digger)))
				storey_cell_attackby(src, storey_of(digger), pick, digger, FALSE)
		return
	if(ishuman(AM))
		var/mob/living/carbon/human/H = AM
		var/obj/item/I = H.is_holding_tool(TOOL_PICKAXE)
		if(I)
			attackby(I, H)
		return
	else
		return

/turf/closed/mineral/acid_melt()
	ScrapeAway()

/turf/closed/mineral/ex_act(severity, target)
	..()
	switch(severity)
		if(3)
			if (prob(75))
				gets_drilled(null, FALSE)
		if(2)
			if (prob(90))
				gets_drilled(null, FALSE)
		if(1)
			gets_drilled(null, FALSE)
	return

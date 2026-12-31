#define STAIR_TERMINATOR_AUTOMATIC 0
#define STAIR_TERMINATOR_NO 1
#define STAIR_TERMINATOR_YES 2

// dir determines the direction of travel to go upwards
// stairs require /turf/open/openspace as the tile above them to work, unless your stairs have 'force_open_above' set to TRUE
// multiple stair objects can be chained together; the Z level transition will happen on the final stair object in the chain

/obj/structure/stairs
	name = "stairs"
	desc = "Stairs."
	icon = 'dwarfs/icons/structures/stone_stairs.dmi'
	icon_state = "stairs"
	anchored = TRUE
	materials = /datum/material/stone

	var/force_open_above = FALSE // replaces the turf above this stair obj with /turf/open/openspace
	var/terminator_mode = STAIR_TERMINATOR_AUTOMATIC
	var/turf/listeningTo

/obj/structure/stairs/north
	dir = NORTH

/obj/structure/stairs/south
	dir = SOUTH

/obj/structure/stairs/east
	dir = EAST

/obj/structure/stairs/west
	dir = WEST

/obj/structure/stairs/Initialize(mapload)
	if(force_open_above)
		force_open_above()
		build_signal_listener()
	update_surrounding()

	var/static/list/loc_connections = list(
		COMSIG_ATOM_EXIT = PROC_REF(on_exit),
	)

	AddElement(/datum/element/connect_loc, loc_connections)
	AddElement(/datum/element/elevation, pixel_shift=10)

	return ..()

/obj/structure/stairs/Destroy()
	listeningTo = null
	return ..()

/obj/structure/stairs/attackby(obj/item/I, mob/user, params)
	if(I.tool_behaviour == TOOL_PICKAXE && user.a_intent != INTENT_HARM)
		user.visible_message(span_notice("[user] starts deconstructing [src]."), span_notice("You start deconstructing [src]."))
		if(I.use_tool(src, user, 5 SECONDS))
			var/obj/item/stack/sheet/O = new /obj/item/stack/sheet/stone(get_turf(src), 2)
			O.apply_material(materials)
			qdel(src)
			user.visible_message(span_notice("[user] deconstruct [src]."), span_notice("You deconstruct [src]."))
	else
		return ..()

/obj/structure/stairs/Move() //Look this should never happen but...
	. = ..()
	if(force_open_above)
		build_signal_listener()
	update_surrounding()

/obj/structure/stairs/proc/update_surrounding()
	update_icon()
	for(var/i in GLOB.cardinals)
		var/turf/T = get_step(get_turf(src), i)
		var/obj/structure/stairs/S = locate() in T
		if(S)
			S.update_icon()

/obj/structure/stairs/proc/CanLeave(atom/movable/mover, direction)
	if(direction in list(dir, REVERSE_DIR(dir)))
		return TRUE
	// if we are moving across from stair to stair on the same z-level
	var/turf/newloc_turf = get_step(mover, direction)
	if((locate(/obj/structure/stairs) in newloc_turf.contents) && !(direction in list(dir, REVERSE_DIR(dir))))
		return TRUE
	return FALSE

/obj/structure/stairs/proc/on_exit(datum/source, atom/movable/leaving, direction)
	SIGNAL_HANDLER

	if(leaving == src)
		return // Let's not block ourselves.
	if(!CanLeave(leaving, direction))
		return COMPONENT_ATOM_BLOCK_EXIT
	if(!isobserver(leaving) && isTerminator() && direction == dir)
		leaving.set_currently_z_moving(CURRENTLY_Z_ASCENDING)
		INVOKE_ASYNC(src, PROC_REF(stair_ascend), leaving)
		leaving.Bump(src)
		return COMPONENT_ATOM_BLOCK_EXIT

/obj/structure/stairs/Cross(atom/movable/AM)
	if(isTerminator() && (get_dir(src, AM) == dir))
		return FALSE
	return ..()

/obj/structure/stairs/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/stairs/proc/stair_ascend(atom/movable/climber)
	var/turf/checking = wake_if_dormant(get_step_multiz(get_turf(src), UP))
	if(!istype(checking))
		return
	if(!checking.zPassIn(climber, UP, get_turf(src)))
		if(ismineralturf(checking))
			if(ishuman(climber))
				var/turf/closed/mineral/M = checking
				var/mob/living/carbon/human/H = climber
				var/obj/item/tool = H.is_holding_tool(TOOL_PICKAXE)
				if(!tool)
					return
				var/hardness_mod = M.hardness / max(tool.hardness, 1)
				if(hardness_mod >= MAX_HARDNESS_QUOTIENT)
					playsound(M, pick('sound/effects/pickaxe_bounce1.ogg', 'sound/effects/pickaxe_bounce2.ogg'), 40, TRUE)
					to_chat(H, span_warning("\The [tool] is too soft to mine [M]."))
					return
				var/time = 3 SECONDS * hardness_mod
				var/site_key = coop_mining_site_key(M, 0, "mineral_drill")
				if(coop_mining_user_busy(H, site_key))
					return
				to_chat(climber, span_notice("You start mining your way up..."))
				var/datum/callback/ceil_check = CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(coop_check_turf_type), M, /turf/closed/mineral)
				var/datum/coop_mining_crew/crew = tool.use_coop_mining_tool(H, H, time, site_key, extra_checks = ceil_check, used_skill = /datum/skill/mining)
				if(crew && ismineralturf(M))
					crew.notify_helpers(span_notice("Together you finish cutting into the rock."))
					M.gets_drilled(H, TRUE, crew)
					crew.record_tool_feedback("pick_used_mining")
		else if(isfloorturf(checking))
			if(ishuman(climber))
				var/mob/living/carbon/human/H = climber
				var/obj/item/tool = H.is_holding_tool(TOOL_PICKAXE)
				if(!tool)
					return
				var/hardness_mod = checking.hardness / max(tool.hardness, 1)
				var/time = 3 SECONDS * hardness_mod
				var/site_key = coop_mining_site_key(checking, 0, "stair_open_ceiling")
				if(coop_mining_user_busy(H, site_key))
					return
				to_chat(climber, span_notice("You start mining your way up..."))
				var/datum/callback/floor_check = CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(coop_check_turf_type), checking, /turf/open/floor)
				if(tool.use_coop_mining_tool(H, H, time, site_key, extra_checks = floor_check, used_skill = /datum/skill/mining) && isfloorturf(checking))
					checking.ChangeTurf(/turf/open/openspace)
		return
	var/turf/target = wake_if_dormant(get_step_multiz(get_turf(src), (dir|UP)))
	if(istype(target) && !climber.can_z_move(DOWN, target, z_move_flags = ZMOVE_FALL_FLAGS)) //Don't throw them into a tile that will just dump them back down.
		if(isclosedturf(target))
			if(ismineralturf(target))
				var/turf/closed/mineral/M = target
				if(ishuman(climber))
					var/mob/living/carbon/human/H = climber
					var/obj/item/tool = H.is_holding_tool(TOOL_PICKAXE)
					if(!tool)
						return
					var/hardness_mod = M.hardness / max(tool.hardness, 1)
					if(hardness_mod >= MAX_HARDNESS_QUOTIENT)
						playsound(M, pick('sound/effects/pickaxe_bounce1.ogg', 'sound/effects/pickaxe_bounce2.ogg'), 40, TRUE)
						to_chat(H, span_warning("\The [tool] is too soft to mine [M]."))
						return
					var/time = 3 SECONDS * hardness_mod
					var/site_key = coop_mining_site_key(M, 0, "mineral_drill")
					if(coop_mining_user_busy(H, site_key))
						return
					to_chat(climber, span_notice("You start mining your way up..."))
					var/datum/callback/top_check = CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(coop_check_turf_type), M, /turf/closed/mineral)
					var/datum/coop_mining_crew/crew = tool.use_coop_mining_tool(H, H, time, site_key, extra_checks = top_check, used_skill = /datum/skill/mining)
					if(crew && ismineralturf(M))
						crew.notify_helpers(span_notice("Together you finish cutting into the rock."))
						M.gets_drilled(H, TRUE, crew)
						crew.record_tool_feedback("pick_used_mining")
			return
		climber.zMove(target = target, z_move_flags = ZMOVE_STAIRS_FLAGS)
		/// Moves anything that's being dragged by src or anything buckled to it to the stairs turf.
		climber.pulling?.move_from_pull(climber, loc, climber.glide_size)
		for(var/mob/living/buckled as anything in climber.buckled_mobs)
			buckled.pulling?.move_from_pull(buckled, loc, buckled.glide_size)

/obj/structure/stairs/vv_edit_var(var_name, var_value)
	. = ..()
	if(!.)
		return
	if(var_name != NAMEOF(src, force_open_above))
		return
	if(!var_value)
		if(listeningTo)
			UnregisterSignal(listeningTo, COMSIG_TURF_MULTIZ_NEW)
			listeningTo = null
	else
		build_signal_listener()
		force_open_above()

/obj/structure/stairs/proc/build_signal_listener()
	if(listeningTo)
		UnregisterSignal(listeningTo, COMSIG_TURF_MULTIZ_NEW)
	var/turf/open/openspace/T = get_step_multiz(get_turf(src), UP)
	RegisterSignal(T, COMSIG_TURF_MULTIZ_NEW, PROC_REF(on_multiz_new))
	listeningTo = T

/obj/structure/stairs/proc/force_open_above()
	var/turf/open/openspace/T = get_step_multiz(get_turf(src), UP)
	if(T && !istype(T))
		T.ChangeTurf(/turf/open/openspace, flags = CHANGETURF_INHERIT_AIR)

/obj/structure/stairs/proc/on_multiz_new(turf/source, dir)
	SIGNAL_HANDLER

	if(dir == UP)
		var/turf/open/openspace/T = get_step_multiz(get_turf(src), UP)
		if(T && !istype(T))
			T.ChangeTurf(/turf/open/openspace, flags = CHANGETURF_INHERIT_AIR)

/obj/structure/stairs/intercept_zImpact(list/falling_movables, levels = 1)
	. = ..()
	if(levels == 1 && isTerminator()) // Stairs won't save you from a steep fall.
		. |= FALL_INTERCEPTED | FALL_NO_MESSAGE | FALL_RETAIN_PULL

/obj/structure/stairs/proc/isTerminator() //If this is the last stair in a chain and should move mobs up
	if(terminator_mode != STAIR_TERMINATOR_AUTOMATIC)
		return (terminator_mode == STAIR_TERMINATOR_YES)
	var/turf/T = get_turf(src)
	if(!T)
		return FALSE
	var/turf/them = get_step(T, dir)
	if(!them)
		return FALSE
	for(var/obj/structure/stairs/S in them)
		if(S.dir == dir)
			return FALSE
	return TRUE

/obj/structure/stairs/CanAllowThrough(atom/movable/mover, border_dir)
	. = ..()
	if(!.)
		return .
	var/turf/mover_turf = get_turf(mover)
	if(dir == REVERSE_DIR(border_dir))
		return TRUE
	// if we are moving across from stair to stair on the same z-level
	if((locate(/obj/structure/stairs) in mover_turf.contents) && !(border_dir in list(dir, REVERSE_DIR(dir))))
		return TRUE
	return FALSE

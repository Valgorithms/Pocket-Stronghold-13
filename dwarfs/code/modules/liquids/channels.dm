// Channels: ground that was dug up, a tile's depth lower than the floor, which liquids run into first
// (liquid_flow.dm). On the surface any digging with a shovel or a pickaxe makes one. In the
// caves a dug cell gets one from a pickaxe, or from dwarves who find it marked on the Plan page. Filled in again
// it is a floor like any other.

/// How many stones or handfuls of dirt it takes to fill a channel.
#define CHANNEL_FILLING 3

/// TRUE for ground that was dug up and holds a liquid that is let in.
/turf/proc/is_dug_up()
	return FALSE

/// Digs the ground up without giving anything.
/turf/proc/set_dug_up()
	return

/turf/open/floor/dirt/is_dug_up()
	return digged_up

/turf/open/floor/dirt/set_dug_up()
	digged_up = TRUE
	icon_state = "soil_dug"
	liquid_ground_changed(src, 0)

/turf/open/floor/rock/is_dug_up()
	return digged_up

/turf/open/floor/rock/set_dug_up()
	digged_up = TRUE
	icon_state = "stone_dug"
	liquid_ground_changed(src, 0)

/turf/open/floor/sand/is_dug_up()
	return digged_up

/turf/open/floor/sand/set_dug_up()
	digged_up = TRUE
	icon_state = "sand_dug"
	liquid_ground_changed(src, 0)

/turf/open/floor/rock/attackby(obj/item/I, mob/user, params)
	if(digged_up && channel_filling(I))
		if(fill_channel(src, 0, I, user))
			digged_up = FALSE
			icon_state = "stone"
			liquid_ground_changed(src, 0)
		return TRUE
	return ..()

/obj/structure/storey/dug
	/// Dug a tile's depth lower, for a liquid to run in.
	var/channel = FALSE

/// TRUE when T on storey is a channel, full or dry. An open floodgate is a piece of one.
/proc/liquid_channel(turf/T, storey)
	if(!storey ? T.is_dug_up() : STOREY_IS_ROCK(storey) && storey_channel_at(T, storey))
		return TRUE
	for(var/obj/structure/floodgate/gate in T) // any storey: checked here
		if(gate.storey == storey)
			return TRUE
	return FALSE

/proc/storey_channel_at(turf/T, storey)
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	return !!D?.channel

/// TRUE when a channel can be dug on T on storey.
/proc/channel_room(turf/T, storey)
	if(!T || liquid_source_at(T, storey) || liquid_channel(T, storey) || liquid_drop(T, storey))
		return FALSE
	if(!storey)
		return istype(T, /turf/open/floor/dirt) || istype(T, /turf/open/floor/rock) || istype(T, /turf/open/floor/sand)
	if(!STOREY_IS_ROCK(storey) || !storey_floor_at(T, storey) || storey_wall_at(T, storey))
		return FALSE
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	return D && !D.open && !storey_piece_at(T, storey, /obj/structure/storey/stairs) && !storey_piece_at(T, storey, /obj/structure/storey/ladder)

/// Digs a channel into the cell of T on storey.
/proc/storey_dig_channel(turf/T, storey)
	if(!STOREY_IS_ROCK(storey) || !channel_room(T, storey))
		return FALSE
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	D.lose_engraving()
	D.set_channel(TRUE)
	liquid_ground_changed(T, storey)
	return TRUE

/obj/structure/storey/dug/proc/set_channel(new_channel)
	channel = new_channel
	var/ground = findtext(icon_state, "sand") ? "sand" : findtext(icon_state, "soil") ? "soil" : "stone"
	icon = /turf/open/floor/rock::icon
	icon_state = channel ? "[ground]_dug" : ground
	storey_sight_changed(loc, storey)

/// Somebody digs a channel into the cell of T on storey with a pickaxe. Sleeps. Returns TRUE when it is dug.
/proc/storey_channel_by_hand(turf/T, storey, obj/item/tool, mob/living/user, time)
	if(!channel_room(T, storey))
		return FALSE
	var/site_key = coop_mining_site_key(T, storey, "storey_channel")
	if(coop_mining_user_busy(user, site_key))
		return FALSE
	to_chat(user, span_notice("You start digging a channel..."))
	liquid_warn_digger(T, storey, user)
	var/datum/callback/chan_check = CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(coop_check_storey_channel), T, storey, user)
	var/datum/coop_mining_crew/crew = tool.use_coop_mining_tool(T, user, time, site_key, volume = 50, extra_checks = chan_check, used_skill = /datum/skill/mining)
	if(!crew || QDELETED(user) || user.storey != storey || !user.Adjacent(T))
		return FALSE
	if(!storey_dig_channel(T, storey))
		return FALSE
	storey_new(/obj/item/stack/ore/stone/stone, T, storey)
	raise_dust(T, storey, "dig_dust")
	playsound(T, 'sound/effects/break_stone.ogg', 50, TRUE)
	user.visible_message(span_notice("<b>[user]</b> digs a channel."), span_notice("You dig a channel."))
	return TRUE

/// TRUE for what a channel in rock is filled with.
/proc/channel_filling(obj/item/I)
	return istype(I, /obj/item/stack/ore/stone) || istype(I, /obj/item/stack/dirt)

/// Somebody fills the channel of T on storey with I. Sleeps. Returns TRUE when it is full.
/proc/fill_channel(turf/T, storey, obj/item/stack/I, mob/living/user)
	if(I.amount < CHANNEL_FILLING)
		to_chat(user, span_warning("It takes [CHANNEL_FILLING] of [I] to fill the channel."))
		return FALSE
	to_chat(user, span_notice("You start filling the channel..."))
	user.limb_work_as("dig")
	if(!do_after(user, 2 SECONDS, T) || QDELETED(I) || QDELETED(user) || storey_of(user) != storey || !liquid_channel(T, storey) || !I.use(CHANNEL_FILLING))
		return FALSE
	var/obj/effect/liquid/L = liquid_at(T, storey)
	if(L)
		qdel(L)
	user.visible_message(span_notice("<b>[user]</b> fills in the channel."), span_notice("You fill in the channel."))
	return TRUE

/proc/storey_fill_channel(turf/T, storey, obj/item/I, mob/living/user)
	if(!fill_channel(T, storey, I, user))
		return
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	D?.set_channel(FALSE)
	liquid_ground_changed(T, storey)

#undef CHANNEL_FILLING

/// A wound music box that plays a host-approved track to everyone who can hear it.
/// Playback runs through /datum/approved_music (code/modules/admin/verbs/approved_music.dm).
/obj/item/music_box
	name = "music box"
	desc = "A wooden box with an iron-bound lid. Inside, a brass cylinder plucks a steel comb when the crank turns."
	icon = 'dwarfs/icons/items/music_box.dmi'
	icon_state = "music_box"
	inhand_icon_state = "music_box"
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	w_class = WEIGHT_CLASS_SMALL
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron)

// Only the wood is drawn in the template ramp; the bands, crank and cylinder keep their colours.
/obj/item/music_box/build_material_icon(_file, state)
	return apply_palettes(..(), islist(materials) ? materials[PART_PLANKS] : materials)

/obj/item/music_box/proc/now_playing()
	return GLOB.approved_music?.boxes[src]

/obj/item/music_box/update_icon_state()
	icon_state = now_playing() ? "music_box_on" : "music_box"
	return ..()

/obj/item/music_box/examine(mob/user)
	. = ..()
	var/list/play = now_playing()
	if(play)
		. += span_notice("It is playing [play["title"]].")

/obj/item/music_box/attack_self(mob/user)
	var/datum/approved_music/music = approved_music_service()
	var/list/tunes = list()
	if(now_playing())
		tunes += list(pick_line("stop", "Stop the music box", icon = "stop"))
	for(var/id in music.box_tracks(user.ckey))
		tunes += list(pick_line(id, music.tracks[id]["title"], icon = "music"))
	if(!length(tunes))
		to_chat(user, span_warning("The cylinder has no tunes pinned on it."))
		return
	var/id = pick_one(user, capitalize(name), "Which tune?", tunes)
	if(!id || QDELETED(src) || !user.is_holding(src))
		return
	if(id == "stop")
		music.stop_box(src)
		to_chat(user, span_notice("You stop [src]."))
		return
	if(!music.start_box(src, user, id))
		to_chat(user, span_warning("[src] will not start. Too many music boxes may be playing."))
		return
	var/mob/living/carbon/human/winder = user
	if(istype(winder))
		winder.limb_work_for(winder.ground_rest ? "tinker" : "crank", 2 SECONDS)
	to_chat(user, span_notice("You wind [src], and it plays [music.tracks[id]["title"]]."))

/obj/item/music_box/Destroy()
	GLOB.approved_music?.stop_box(src)
	return ..()

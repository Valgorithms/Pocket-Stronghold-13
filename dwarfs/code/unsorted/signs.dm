/obj/structure/sign
	name = "sign"
	desc = "Informative sign."
	var/sign_text = ""
	var/text_color = "#e9c73e"
	icon = 'dwarfs/icons/structures/sign.dmi'
	icon_state = "sign"
	materials = /datum/material/stone
	var/add_decal_1 = "none"
	var/add_decal_2 = "none"
	var/picked_color
	var/mutable_appearance/decal_overlay_1
	var/mutable_appearance/decal_overlay_2
	var/mutable_appearance/scribbels
	var/static/list/sign_decals = list("pickaxe","arrow_right","arrow_left","dwarf","shovel","hammer","axe","hoe","cross","goblin","circle","sword","cauldron","bucket","cat","mug","anvil","meat","tombstone", "none")

/obj/structure/sign/proc/sanitize_sign_color(candidate)
	var/static/regex/hex_color = regex(@"^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$")
	if(istext(candidate) && hex_color.Find(candidate))
		return candidate
	return initial(text_color)

/// A save keeps the words, not the painting of them.
/obj/structure/sign/world_save_loaded()
	. = ..()
	write(sign_text, add_decal_1, add_decal_2, text_color)

/obj/structure/sign/proc/write(txt as text, decal_1, decal_2, picked_color)
	sign_text = istext(txt) ? strip_html_simple(txt, MAX_MESSAGE_LEN) : ""
	cut_overlays()
	text_color = sanitize_sign_color(picked_color)
	add_decal_1 = (decal_1 in sign_decals) ? decal_1 : "none"
	add_decal_2 = (decal_2 in sign_decals) ? decal_2 : "none"
	if(sign_text)
		scribbels = mutable_appearance(icon, "scribbels")
		scribbels.color = text_color
		add_overlay(scribbels)
	if(add_decal_1 != "none")
		decal_overlay_1 = mutable_appearance('dwarfs/icons/structures/sign_symbols.dmi', add_decal_1)
		decal_overlay_1.color = text_color
		decal_overlay_1.pixel_w = 7
		decal_overlay_1.pixel_z = 15
		add_overlay(decal_overlay_1)
	if(add_decal_2 != "none")
		decal_overlay_2 = mutable_appearance('dwarfs/icons/structures/sign_symbols.dmi', add_decal_2)
		decal_overlay_2.color = text_color
		decal_overlay_2.pixel_w = 17
		decal_overlay_2.pixel_z = 15
		add_overlay(decal_overlay_2)

/obj/structure/sign/build_material_icon(_file, state)
	return apply_palettes(..(), materials)


/obj/structure/sign/examine(mob/user)
	. = ..()
	. += "<hr><span style='color:[sanitize_sign_color(text_color)]'>[html_encode(sign_text)]</span>"

/obj/structure/sign/attackby(obj/item/I, mob/user, params)
	if(istype(I,/obj/item/chisel))
		ui_interact(user)
		return TRUE
	. = ..()

/obj/structure/sign/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_Sign", "Sign")
		ui.open()
		ui.set_autoupdate(TRUE)

/obj/structure/sign/ui_data(mob/user)
	. = ..()
	.["decals"] = sign_decals
	.["text"] = sign_text
	.["selected_decal_1"] = add_decal_1
	.["selected_decal_2"] = add_decal_2

/obj/structure/sign/ui_act(action, params, datum/tgui/ui)
	. = ..()
	if(.)
		return
	switch(action)
		if("set_decal_1")
			var/d1 = params["selected_decal_1"]
			if(!(d1 in sign_decals))
				return FALSE
			add_decal_1 = d1
			return TRUE
		if("set_decal_2")
			var/d2 = params["selected_decal_2"]
			if(!(d2 in sign_decals))
				return FALSE
			add_decal_2 = d2
			return TRUE
		if("pick_color")
			var/chosen = input(usr, "What color?") as color|null
			if(QDELETED(src) || QDELETED(usr) || !istext(chosen) || (!isAdminGhostAI(usr) && (!usr.Adjacent(src) || !same_storey(usr, src))))
				return FALSE
			picked_color = sanitize_sign_color(chosen)
			return TRUE
		if("write")
			var/raw_text = istext(params["text"]) ? params["text"] : ""
			var/color_to_use = picked_color || text_color
			if(isAdminGhostAI(usr))
				write(raw_text, add_decal_1, add_decal_2, color_to_use)
				ui?.close()
				return TRUE
			if(!usr || !same_storey(usr, src))
				return FALSE
			var/obj/item/chisel/I = usr.get_active_held_item()
			if(!istype(I))
				to_chat(usr, span_alert("You need to be holding a chisel"))
				return FALSE
			if(I.use_tool(src, usr, 5, volume=50) && !QDELETED(src) && !QDELETED(usr) && same_storey(usr, src))
				write(raw_text, add_decal_1, add_decal_2, color_to_use)
			ui?.close()
			return TRUE


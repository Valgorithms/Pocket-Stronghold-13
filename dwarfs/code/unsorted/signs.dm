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

/// A save keeps the words, not the painting of them.
/obj/structure/sign/world_save_loaded()
	. = ..()
	write(sign_text, add_decal_1, add_decal_2, text_color)

/obj/structure/sign/proc/write(txt as text, decal_1, decal_2, picked_color)
	sign_text = txt
	cut_overlays()
	text_color = picked_color
	if(sign_text)
		scribbels = mutable_appearance(icon, "scribbels")
		scribbels.color = text_color
		add_overlay(scribbels)
	if(decal_1 && decal_1 != "none")
		decal_overlay_1 = mutable_appearance('dwarfs/icons/structures/sign_symbols.dmi', decal_1)
		decal_overlay_1.color = text_color
		decal_overlay_1.pixel_w = 7
		decal_overlay_1.pixel_z = 15
		add_overlay(decal_overlay_1)
	if(decal_2 && decal_2 != "none")
		decal_overlay_2 = mutable_appearance('dwarfs/icons/structures/sign_symbols.dmi', decal_2)
		decal_overlay_2.color = text_color
		decal_overlay_2.pixel_w = 17
		decal_overlay_2.pixel_z = 15
		add_overlay(decal_overlay_2)

/obj/structure/sign/build_material_icon(_file, state)
	return apply_palettes(..(), materials)


/obj/structure/sign/examine(mob/user)
	. = ..()
	. += "<hr><span style='color:[text_color]'>[sign_text]</span>"

/obj/structure/sign/attackby(obj/item/I, mob/user, params)
	if(istype(I,/obj/item/chisel))
		ui_interact(usr)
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
	switch(action)
		if("set_decal_1")
			add_decal_1 = params["selected_decal_1"]
			ui_interact(usr, ui)
		if("set_decal_2")
			add_decal_2 = params["selected_decal_2"]
			ui_interact(usr, ui)
		if("pick_color")
			picked_color = input(usr,"What color?") as color
			ui_interact(usr, ui)
		if("write")
			if(isAdminGhostAI(usr))
				write(params["text"], add_decal_1, add_decal_2, picked_color)
				ui.close()
				return
			var/obj/item/chisel/I = usr.get_active_held_item()
			if(!istype(I))
				to_chat(usr,span_alert("You need to be holding a chisel"))
				return
			if(I.use_tool(src, usr, 5, volume=50))
				write(params["text"], add_decal_1, add_decal_2, picked_color)
			ui.close()


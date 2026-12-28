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

/// The pictures a sign can carry, as the window shows them. They are white, so that it can colour them.
/obj/structure/sign/proc/decal_pictures()
	var/static/list/pictures
	if(!pictures)
		pictures = list()
		for(var/decal in sign_decals - "none")
			pictures += list(list("id" = decal, "name" = replacetext(decal, "_", " "),
				"picture" = icon2base64(icon('dwarfs/icons/structures/sign_symbols.dmi', decal, SOUTH, 1))))
	return pictures

/obj/structure/sign/ui_static_data(mob/user)
	return list("decals" = decal_pictures(), "most" = MAX_MESSAGE_LEN)

/obj/structure/sign/ui_data(mob/user)
	return list("text" = sign_text, "left" = add_decal_1, "right" = add_decal_2, "colour" = sanitize_sign_color(text_color))

/obj/structure/sign/ui_act(action, list/params, datum/tgui/ui)
	. = ..()
	if(. || action != "write")
		return
	INVOKE_ASYNC(src, PROC_REF(carve), ui.user, istext(params["text"]) ? params["text"] : "", params["left"], params["right"], params["colour"])
	ui.close()
	return TRUE

/// Carves words and pictures into the sign, with the chisel in user's hand.
/obj/structure/sign/proc/carve(mob/user, words, left, right, colour)
	if(!isAdminGhostAI(user))
		if(!same_storey(user, src))
			return FALSE
		var/obj/item/chisel/tool = user.get_active_held_item()
		if(!istype(tool))
			to_chat(user, span_warning("Hold a chisel to carve the sign."))
			return FALSE
		if(!tool.use_tool(src, user, 5, volume=50) || QDELETED(src) || QDELETED(user) || !same_storey(user, src))
			return FALSE
	write(words, left, right, colour)
	return TRUE

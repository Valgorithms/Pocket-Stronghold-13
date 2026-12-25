/obj/item/damaz
	name = "Damaz Kron"
	desc = "A book of grudges."
	icon = 'dwarfs/icons/items/weapons.dmi'
	icon_state = "damaz"
	w_class = WEIGHT_CLASS_NORMAL
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'

/obj/item/damaz/proc/can_use(mob/user) // for altar
	var/allowed = isdwarf(user)
	if(!allowed)
		to_chat(user, span_warning("Thy are not worthy!"))
	return allowed

/obj/item/damaz/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	switch(action)
		if("add_entry")
			if(!usr || usr != GLOB.king)
				return FALSE
			var/new_entry = input(usr, "Enter new entry", "New entry") as text|null
			if(!new_entry || QDELETED(src) || QDELETED(usr) || usr != GLOB.king)
				return FALSE
			new_entry = trim(strip_html_simple(new_entry, MAX_MESSAGE_LEN))
			if(!new_entry)
				return FALSE
			GLOB.damaz_entries += list(list("content" = new_entry, "author" = usr.name, "fortress" = GLOB.station_name))
			return TRUE
		if("remove_entry")
			if(!usr?.client?.holder)
				return FALSE
			var/raw_index = text2num(params["entry"])
			if(isnull(raw_index) || raw_index != round(raw_index) || !LAZYLEN(GLOB.damaz_entries))
				return FALSE
			var/index = raw_index + 1
			if(index < 1 || index > length(GLOB.damaz_entries))
				return FALSE
			GLOB.damaz_entries.Cut(index, index + 1)
			return TRUE

/obj/item/damaz/ui_data(mob/user)
	var/list/data = list()
	var/mob/current_king
	if(GLOB.king)
		current_king = GLOB.king
	data["king"] = (user == current_king)
	data["entries"] = GLOB.damaz_entries
	data["admin"] = !!user?.client?.holder
	return data

/obj/item/damaz/ui_interact(mob/user, datum/tgui/ui)
	if(!ishuman(user))
		return
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_Damaz")
		ui.open()

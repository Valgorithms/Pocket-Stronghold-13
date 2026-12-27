/obj/structure/dwarf_spawner
	name = "odd rock"
	desc = "You feel as if a new dwarf could spring from it any second!"
	icon = 'dwarfs/icons/structures/sarcophagus.dmi'
	icon_state = "sarcophagus"
	materials = /datum/material/stone

/obj/structure/dwarf_spawner/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/dwarf_spawner/attack_ghost(mob/user)
	if(SSticker.current_state < GAME_STATE_PLAYING)
		return
	if(!isobserver(user))
		return ..()
	var/check = tgui_alert(user, "Do you wish to spawn as dwarf?", "Dwarf spawn", list("Yes","No"))
	var/mob/dead/observer/O = user
	if(check == "Yes")
		if(QDELETED(src) || QDELETED(O) || !O.client)
			return ..()
		var/mob/living/carbon/human/new_dwarf = O.create_character(TRUE)
		if(!new_dwarf)
			return ..()
		new_dwarf.equipOutfit(new_dwarf.client?.prefs?.loadout ? new_dwarf.client.prefs.loadout : /datum/outfit/dwarf/miner)// if for SOME reason the pref is null
		new_dwarf.mind?.assigned_role = "Dwarf"
		new_dwarf.forceMove(loc)
		if(storey_of(src))
			new_dwarf.set_storey(storey_of(src))
		qdel(src)
	return ..()


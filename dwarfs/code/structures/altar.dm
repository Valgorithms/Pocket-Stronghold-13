/obj/structure/dwarf_altar
	name = "Altar"
	desc = "A place to praise the gods"
	icon = 'dwarfs/icons/structures/32x64.dmi'
	icon_state = "altarus_off"
	density = TRUE
	anchored = TRUE
	layer = ABOVE_MOB_LAYER
	var/busy = FALSE
	var/active = FALSE
	var/resources = 0
	var/list/available_rituals = list(/datum/ritual/summon_tools,/datum/ritual/summon_frog,/datum/ritual/summon_dwarf,/datum/ritual/summon_seeds)
	var/list/allowed_resources = list(/obj/item/ingot=25,
									/obj/item/stack/sheet/mineral/gem/diamond=50,
									/obj/item/stack/sheet/mineral/gem/ruby=40,
									/obj/item/stack/sheet/mineral/gem/sapphire=30)
	var/list/spawnable_seeds = list(/obj/item/growable/seeds/carrot, /obj/item/growable/seeds/cave_wheat, /obj/item/growable/seeds/turnip,
		/obj/item/growable/seeds/pig_tail, /obj/item/growable/seeds/plump_helmet, /obj/item/growable/seeds/sweet_pod,
		/obj/item/growable/seeds/barley, /obj/item/growable/seeds/cotton)

/obj/structure/dwarf_altar/Initialize()
	. = ..()
	set_light(1)

/obj/structure/dwarf_altar/proc/activate()
	icon_state = "altarus_on"

/obj/structure/dwarf_altar/attack_ghost(mob/user)
	summon_dwarf(user)

/obj/structure/dwarf_altar/proc/summon_dwarf(mob/user)
	if(!active)
		return FALSE
	var/dwarf_ask = tgui_alert(user, "Become a dwarf?", "Altar", list("Yes", "No"))
	if(dwarf_ask != "Yes" || !src || QDELETED(src) || QDELETED(user) || !user.key)
		return FALSE
	if(!active)
		to_chat(user, span_warning("Already used!"))
		return FALSE
	var/mob/living/carbon/human/D = new /mob/living/carbon/human(loc)
	if(storey_of(src))
		D.set_storey(storey_of(src))
	D.set_species(/datum/species/dwarf)
	D.equipOutfit(/datum/outfit/dwarf)
	D.key = user.key
	D.mind?.assigned_role = "Dwarf"
	active = FALSE
	to_chat(D, "<span class='big bold'>I am a dwarf in god knows where.</span>")
	deactivate()

/obj/structure/dwarf_altar/proc/deactivate()
	icon_state = "altarus_off"

/obj/structure/dwarf_altar/attackby(obj/item/I, mob/living/user, params)
	if((I.type in allowed_resources))
		var/item_name = I.name
		var/favor_gain = allowed_resources[I.type]
		if(isstack(I))
			var/obj/item/stack/S = I
			if(!S.use(1))
				return
		else
			if(I.loc == user && !user.temporarilyRemoveItemFromInventory(I))
				return
			qdel(I)
		to_chat(user, span_notice("You sacrifice [item_name]."))
		resources += favor_gain
	else if(istype(I, /obj/item/damaz))
		var/obj/item/damaz/D = I
		if(!D.can_use(user))
			return
		ui_interact(user)
	else
		..()

/obj/structure/dwarf_altar/attack_hand(mob/user)
	if(ishuman(user) && !isdwarf(user))
		if(!active)
			to_chat(user, span_warning("[src] is not ready!"))
			return
		var/mob/living/carbon/human/M = user
		var/dwarf_ask = tgui_alert(M, "Become a dwarf?", "Altar", list("Yes", "No"))
		if(dwarf_ask != "Yes" || !src || QDELETED(src) || QDELETED(M) || !M.Adjacent(src) || !same_storey(M, src) || M.stat != CONSCIOUS || isdwarf(M))
			return FALSE
		if(!active)
			to_chat(M, span_warning("Already used!"))
			return FALSE
		M.set_species(/datum/species/dwarf)
		M.unequip_everything()
		M.equipOutfit(/datum/outfit/dwarf)
		active = FALSE
		deactivate()
		to_chat(M, span_notice("You become a dwarf."))

/obj/structure/dwarf_altar/proc/perform_rite(rite, mob/user, cost = null)
	if(!user || QDELETED(user))
		return FALSE
	if(istext(rite))
		rite = text2path(rite)
	if(!ispath(rite, /datum/ritual) || !(rite in available_rituals))
		return FALSE
	if(busy)
		to_chat(user, span_warning("[src] is already in use."))
		return FALSE
	var/datum/ritual/R = rite
	var/required_cost = isnull(cost) ? initial(R.cost) : cost
	if(!isnum(required_cost) || required_cost < 0)
		return FALSE
	if(required_cost > resources)
		to_chat(user, span_warning("Not enough favor!"))
		return FALSE
	busy = TRUE
	to_chat(user, span_notice("You start a ritual."))
	activate()
	user.limb_work_as("pray")
	if(!do_after(user, 3 SECONDS, target = src) || QDELETED(src) || QDELETED(user) || !user.Adjacent(src) || !same_storey(user, src))
		if(!QDELETED(src))
			busy = FALSE
			if(!active)
				deactivate()
		return FALSE
	if(required_cost > resources)
		to_chat(user, span_warning("Not enough favor!"))
		busy = FALSE
		if(!active)
			deactivate()
		return FALSE
	resources -= required_cost
	var/own_storey = storey_of(src)
	switch(initial(R.true_name))
		if("seeds")
			//spawns from 2 to 4 random seeds
			for(var/i in 1 to rand(2,4))
				var/seed = pick(spawnable_seeds)
				storey_new(seed, loc, own_storey)
		if("dwarf")
			active = TRUE
			notify_ghosts("New dwarf is ready.", source = src, action = NOTIFY_ORBIT, flashwindow = FALSE, header = "Dwarf spawn available.")
			webhook_send_respawn_notice(user.ckey, "New dwarf is ready.")
		if("frog")
			storey_new(/mob/living/simple_animal/hostile/retaliate/frog, loc, own_storey)
		if("tools")
			for(var/tool in list(/obj/item/smithing_hammer, /obj/item/tongs, /obj/item/builder_hammer, /obj/item/chisel, /obj/item/pickaxe))
				storey_new(tool, loc, own_storey)
	busy = FALSE
	to_chat(user, span_notice("You finish the ritual."))
	if(!active)
		deactivate()
	SStgui.update_uis(src)
	return TRUE

/obj/structure/dwarf_altar/proc/generate_rituals()
	var/list/rituals = list()
	for(var/rt in available_rituals)
		var/list/rite = list()
		var/datum/ritual/R = rt
		rite["name"] = initial(R.name)
		rite["cost"] = initial(R.cost)
		rite["desc"] = initial(R.desc)
		rite["path"] = "[R]"
		rite["picture"] = initial(R.shown) ? thing_picture(initial(R.shown)) : null
		rituals+=list(rite)
	return rituals

/obj/structure/dwarf_altar/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_DwarfAltar", name)
		ui.open()

/obj/structure/dwarf_altar/ui_static_data(mob/user)
	var/list/offerings = list()
	for(var/obj/item/kind as anything in allowed_resources)
		offerings += list(list("name" = initial(kind.name), "favor" = allowed_resources[kind], "picture" = thing_picture(kind)))
	return list("rituals" = generate_rituals(), "offerings" = offerings)

/obj/structure/dwarf_altar/ui_data(mob/user)
	return list("favor" = resources, "busy" = busy)

/obj/structure/dwarf_altar/ui_act(action, params, datum/tgui/ui)
	. = ..()
	if(.)
		return
	var/mob/user = ui.user
	if(!isdwarf(user) || busy || action != "perform_rite")
		return FALSE
	var/rite_path = istext(params["path"]) ? text2path(params["path"]) : null
	if(!ispath(rite_path, /datum/ritual) || !(rite_path in available_rituals))
		return FALSE
	INVOKE_ASYNC(src, PROC_REF(perform_rite), rite_path, user)
	return TRUE

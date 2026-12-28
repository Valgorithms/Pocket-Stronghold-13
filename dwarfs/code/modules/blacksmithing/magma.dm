// Magma workshops. A magma forge or magma smelter built beside lava draws its
// heat from it: it needs no fuel, stays lit while lava touches it and cannot be
// put out with water. Moved away from lava, or with the lava gone, it goes cold.

/// TRUE when lava lies on a tile next to A on its storey (not diagonally).
/proc/magma_beside(atom/A)
	var/turf/T = get_turf(A)
	if(!T)
		return FALSE
	var/storey = storey_of(A)
	for(var/dir in GLOB.cardinals)
		var/turf/side = get_step(T, dir)
		if(liquid_at(side, storey)?.kind == LIQUID_MAGMA)
			return TRUE
		if(storey)
			var/obj/structure/storey/dug/D = storey_piece_at(side, storey, /obj/structure/storey/dug)
			if(D?.fluid == "lava")
				return TRUE
		else if(islava(side))
			return TRUE
	return FALSE

/obj/structure/forge/magma
	name = "magma forge"
	desc = "A forge set beside lava. It takes its heat from the magma, so it needs no fuel and never goes out while lava touches it."

/obj/structure/forge/magma/Initialize(mapload)
	. = ..()
	START_PROCESSING(SSprocessing, src)
	magma_check()

/obj/structure/forge/magma/examine(mob/user)
	. = ..()
	. += "<br>[magma_beside(src) ? "Lava glows against its side." : "No lava touches it, so it is cold."]"

/// Lights the forge when lava is beside it and lets it go cold when there is none.
/obj/structure/forge/magma/proc/magma_check()
	if(magma_beside(src))
		fuel = 1
		if(!working)
			working = TRUE
			particles.spawning = 0.5
			set_light_on(TRUE)
			update_light()
			update_appearance()
	else
		fuel = 0

/obj/structure/forge/magma/process(delta_time)
	magma_check()
	if(working && fuel)
		if(prob(20))
			playsound(src, 'dwarfs/sounds/effects/fire_cracking_short.ogg', 100, TRUE)
		return
	if(working && !fuel)
		particles.spawning = 0
		working = FALSE
		update_appearance()
		set_light_on(FALSE)
		update_light()

/obj/structure/forge/magma/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent != INTENT_HARM)
		if(I.get_fuel() && !istype(I, /obj/item/tongs))
			to_chat(user, span_warning("[src] burns on magma and takes no fuel."))
			return
		if(I.is_drainable() && !istype(I, /obj/item/tongs))
			to_chat(user, span_warning("Water would only hiss off the magma."))
			return
		if(I.get_temperature() && !istype(I, /obj/item/tongs))
			to_chat(user, span_notice("[src] [working ? "is already burning on the magma" : "needs lava beside it to burn"]."))
			return
	return ..()

/obj/structure/smelter/magma
	name = "magma smelter"
	desc = "A smelter set beside lava. It takes its heat from the magma, so it needs no fuel and never goes out while lava touches it."

/obj/structure/smelter/magma/Initialize(mapload)
	. = ..()
	START_PROCESSING(SSprocessing, src)
	magma_check()

/obj/structure/smelter/magma/examine(mob/user)
	. = ..()
	. += "<br>[magma_beside(src) ? "Lava glows against its side." : "No lava touches it, so it is cold."]"

/// Lights the smelter when lava is beside it and lets it go cold when there is none.
/obj/structure/smelter/magma/proc/magma_check()
	if(magma_beside(src))
		fuel = 1
		if(!working)
			working = TRUE
			particles.spawning = 0.3
			set_light_on(TRUE)
			update_light()
			update_appearance()
			if(contents.len)
				start_timer()
	else
		fuel = 0

/obj/structure/smelter/magma/process(delta_time)
	magma_check()
	if(working && fuel)
		if(prob(20))
			playsound(src, 'dwarfs/sounds/effects/fire_cracking_short.ogg', 100, TRUE)
		return
	if(working && !fuel)
		working = FALSE
		set_light_on(FALSE)
		update_light()
		update_appearance()
		remove_timer()
		particles.spawning = 0

/obj/structure/smelter/magma/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent != INTENT_HARM && !I.is_smeltable())
		if(I.get_fuel())
			to_chat(user, span_warning("[src] burns on magma and takes no fuel."))
			return
		if(I.is_drainable())
			to_chat(user, span_warning("Water would only hiss off the magma."))
			return
		if(I.get_temperature())
			to_chat(user, span_notice("[src] [working ? "is already burning on the magma" : "needs lava beside it to burn"]."))
			return
	return ..()

/obj/structure/blueprint/magma_forge
	name = "magma forge blueprint"
	desc = "A forge that burns on magma. Build it on a tile next to lava."
	target_structure = /obj/structure/forge/magma
	reqs = list(/obj/item/stack/sheet/stone=20, /obj/item/ingot=2)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 220

/obj/structure/blueprint/magma_forge/can_build(mob/user)
	. = ..()
	if(. && !magma_beside(src))
		to_chat(user, span_warning("[src] must stand on a tile next to lava."))
		return FALSE

/obj/structure/blueprint/magma_smelter
	name = "magma smelter blueprint"
	desc = "A smelter that burns on magma. Build it on a tile next to lava."
	target_structure = /obj/structure/smelter/magma
	reqs = list(/obj/item/stack/sheet/stone=15, /obj/item/ingot=2)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 200

/obj/structure/blueprint/magma_smelter/can_build(mob/user)
	. = ..()
	if(. && !magma_beside(src))
		to_chat(user, span_warning("[src] must stand on a tile next to lava."))
		return FALSE

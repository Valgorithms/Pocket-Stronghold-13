// Dyeing: four plants are ground at a quern into dye, and cloth or string takes its colour in a dyer's vat.
//
// The colour is part of the cloth's material, "blue wool", so it goes on into whatever is sewn out of it.

/// Dye used up by one piece of cloth or string.
#define DYE_PER_PIECE 2
/// The most pieces that go into the vat at once.
#define DYE_BATCH 10
#define DYE_TIME (6 SECONDS)

/datum/material/cloth
	/// The colour it was dyed, one of dye_colours(), or null.
	var/dye

#define DYED_CLOTH(PATH, LABEL, VALUE) \
##PATH/blue{ \
	name = "blue " + LABEL; \
	dye = "blue"; \
	value = VALUE; \
} \
##PATH/red{ \
	name = "red " + LABEL; \
	dye = "red"; \
	value = VALUE; \
} \
##PATH/green{ \
	name = "green " + LABEL; \
	dye = "green"; \
	value = VALUE; \
} \
##PATH/black{ \
	name = "black " + LABEL; \
	dye = "black"; \
	value = VALUE; \
}

DYED_CLOTH(/datum/material/cloth, "cloth", 3)
DYED_CLOTH(/datum/material/cloth/silk, "spider silk", 4)
DYED_CLOTH(/datum/material/cloth/cotton, "cotton", 3)
DYED_CLOTH(/datum/material/cloth/wool, "wool", 3)
DYED_CLOTH(/datum/material/cloth/pig_tail_cotton, "pig tail cotton", 3)

#undef DYED_CLOTH

/// Every dye: its name = the colour it lays over pale cloth.
/proc/dye_colours()
	var/static/list/colours = list("blue" = "#7f97e6", "red" = "#e2746e", "green" = "#7fcf9a", "black" = "#77727f")
	return colours

/// The dye in materials, as an atom keeps them, or null.
/proc/dye_of(list/materials)
	if(islist(materials))
		for(var/part in materials)
			var/found = dye_of(istext(part) ? materials[part] : part)
			if(found)
				return found
		return null
	if(!ispath(materials, /datum/material/cloth))
		return null
	var/datum/material/cloth/cloth = materials
	return initial(cloth.dye)

/// The cloth material that undyed one becomes in dye, or null when it can't take it.
/proc/dyed_material(material, dye)
	if(!material)
		material = /datum/material/cloth
	if(!ispath(material, /datum/material/cloth) || dye_of(material) || !(dye in dye_colours()))
		return null
	return text2path("[material]/[dye]")

/// Shows the dye of what it is made of over its own picture.
/obj/item/proc/show_dye()
	var/dye = dye_of(materials)
	if(dye)
		color = dye_colours()[dye]

/obj/item/stack/sheet/cloth/apply_material(list/_materials)
	. = ..()
	show_dye()

/obj/item/stack/sheet/string/apply_material(list/_materials)
	. = ..()
	show_dye()

/obj/item/clothing/shoes/boots/apply_material(list/_materials)
	. = ..()
	show_dye()

/obj/item/clothing/under/tunic/apply_material(list/_materials)
	. = ..()
	if(!ispath(materials, /datum/material/cloth))
		return
	var/colour = dye_of(materials)
	if(!colour)
		switch(materials)
			if(/datum/material/cloth/wool)
				colour = "gray"
			if(/datum/material/cloth/pig_tail_cotton)
				colour = "brown"
			else
				colour = "white"
	select_color(colour)

// ---- dye ---------------------------------------------------------------------------------

/datum/reagent/dye
	name = "dye"
	/// One of dye_colours().
	var/dye

/datum/reagent/dye/blue
	name = "blue dye"
	color = "#3e5cbe"
	dye = "blue"

/datum/reagent/dye/red
	name = "red dye"
	color = "#b23034"
	dye = "red"

/datum/reagent/dye/green
	name = "green dye"
	color = "#38925c"
	dye = "green"

/datum/reagent/dye/black
	name = "black dye"
	color = "#3a3642"
	dye = "black"

/// The dye that holder has the most of, or null.
/proc/main_dye(datum/reagents/holder)
	RETURN_TYPE(/datum/reagent/dye)
	for(var/datum/reagent/dye/D in holder?.reagent_list)
		var/datum/reagent/dye/most = .
		if(!most || D.volume > most.volume)
			. = D

// ---- the plants --------------------------------------------------------------------------

/obj/structure/plant/garden/crop/dimple_cup
	name = "dimple cup"
	desc = "A blue mushroom that grows underground. Its cap is ground into blue dye."
	species = "dimple_cup"
	health = 30
	maxhealth = 30
	growthdelta = 90 SECONDS
	produce_delta = 60 SECONDS
	produced = list(/obj/item/growable/dimple_cup = 3)
	seed_type = /obj/item/growable/seeds/dimple_cup
	surface = FALSE
	water_rate = 0.7
	fertilizer_rate = 0.7

/obj/structure/plant/garden/crop/hide_root
	name = "hide root"
	desc = "A leafy plant with a red root. The root is ground into red dye."
	species = "hide_root"
	health = 40
	maxhealth = 40
	growthdelta = 90 SECONDS
	produce_delta = 60 SECONDS
	produced = list(/obj/item/growable/hide_root = 3)
	seed_type = /obj/item/growable/seeds/hide_root
	water_rate = 1
	fertilizer_rate = 1

/obj/structure/plant/garden/crop/blade_weed
	name = "blade weed"
	desc = "A clump of tall narrow leaves. They are ground into green dye."
	species = "blade_weed"
	health = 40
	maxhealth = 40
	growthdelta = 80 SECONDS
	produce_delta = 60 SECONDS
	produced = list(/obj/item/growable/blade_weed = 3)
	seed_type = /obj/item/growable/seeds/blade_weed
	water_rate = 1
	fertilizer_rate = 1

/obj/structure/plant/garden/crop/sliver_barb
	name = "sliver barb"
	desc = "A black curling thorn plant. It is ground into black dye."
	species = "sliver_barb"
	health = 50
	maxhealth = 50
	growthdelta = 90 SECONDS
	produce_delta = 60 SECONDS
	produced = list(/obj/item/growable/sliver_barb = 3)
	seed_type = /obj/item/growable/seeds/sliver_barb
	water_rate = 1
	fertilizer_rate = 1

/obj/item/growable/seeds/dimple_cup
	plant = /obj/structure/plant/garden/crop/dimple_cup

/obj/item/growable/seeds/hide_root
	plant = /obj/structure/plant/garden/crop/hide_root

/obj/item/growable/seeds/blade_weed
	plant = /obj/structure/plant/garden/crop/blade_weed

/obj/item/growable/seeds/sliver_barb
	plant = /obj/structure/plant/garden/crop/sliver_barb

/obj/item/growable/dimple_cup
	name = "dimple cup"
	desc = "The cap of a blue mushroom. Not for eating: a quern grinds it into blue dye."
	icon_state = "dimple_cup"
	biomass = 2

/obj/item/growable/dimple_cup/MakeGrindable()
	AddElement(/datum/element/grindable, /datum/reagent/dye/blue, 10)

/obj/item/growable/hide_root
	name = "hide root"
	desc = "A bitter red root. A quern grinds it into red dye."
	icon_state = "hide_root"
	biomass = 2

/obj/item/growable/hide_root/MakeGrindable()
	AddElement(/datum/element/grindable, /datum/reagent/dye/red, 10)

/obj/item/growable/blade_weed
	name = "blade weed"
	desc = "A bundle of tough narrow leaves. A quern grinds it into green dye."
	icon_state = "blade_weed"
	biomass = 2

/obj/item/growable/blade_weed/MakeGrindable()
	AddElement(/datum/element/grindable, /datum/reagent/dye/green, 10)

/obj/item/growable/sliver_barb
	name = "sliver barb"
	desc = "A curl of black thorns. A quern grinds it into black dye."
	icon_state = "sliver_barb"
	biomass = 2

/obj/item/growable/sliver_barb/MakeGrindable()
	AddElement(/datum/element/grindable, /datum/reagent/dye/black, 10)

// ---- the vat -----------------------------------------------------------------------------

/obj/structure/dye_vat
	name = "dyer's vat"
	desc = "A tub of dye for cloth and string."
	icon = 'dwarfs/icons/structures/crafts.dmi'
	icon_state = "dye_vat"
	density = TRUE
	anchored = TRUE
	var/max_volume = 100
	var/busy = FALSE

/obj/structure/dye_vat/Initialize(mapload)
	. = ..()
	create_reagents(max_volume)

/obj/structure/dye_vat/examine(mob/user)
	. = ..()
	var/datum/reagent/dye/D = main_dye(reagents)
	if(D)
		. += "<br>It holds [D.name] for [round(D.volume / DYE_PER_PIECE)] more pieces of cloth."
		. += "<br>[span_notice("Use undyed cloth or string on it. Alt-click to pour the dye away.")]"
	else
		. += "<br>[span_notice("It is empty. Pour in dye from a sack.")]"

/obj/structure/dye_vat/update_overlays()
	. = ..()
	var/datum/reagent/dye/D = main_dye(reagents)
	if(D)
		var/mutable_appearance/liquid = mutable_appearance(icon, "dye_vat_dye")
		liquid.color = D.color
		. += liquid

/obj/structure/dye_vat/world_save_loaded()
	. = ..()
	busy = FALSE

/obj/structure/dye_vat/attackby(obj/item/I, mob/user, params)
	if(user.a_intent == INTENT_HARM)
		return ..()
	if(istype(I, /obj/item/reagent_containers/glass/sack))
		pour_dye(I, user)
		return TRUE
	if(istype(I, /obj/item/stack/sheet/cloth) || istype(I, /obj/item/stack/sheet/string))
		dye_stack(I, user)
		return TRUE
	return ..()

/// Empties the dye in S into the vat. The vat holds one colour at a time.
/obj/structure/dye_vat/proc/pour_dye(obj/item/reagent_containers/glass/sack/S, mob/user)
	var/datum/reagent/dye/held = main_dye(reagents)
	var/datum/reagent/dye/poured = held ? S.reagents.has_reagent(held.type) : main_dye(S.reagents)
	if(!poured)
		to_chat(user, span_warning((held ? "[src] already holds [held.name]." : "There is no dye in [S].")))
		return FALSE
	var/amount = min(poured.volume, max_volume - reagents.total_volume)
	if(amount <= 0)
		to_chat(user, span_warning("[src] is full."))
		return FALSE
	show_pouring(S, user)
	to_chat(user, span_notice("You pour [poured.name] into [src]."))
	S.reagents.trans_id_to(src, poured.type, amount)
	S.update_appearance()
	update_appearance()
	return TRUE

/// Dyes as much of S as the vat has room and dye for. Returns the dyed stack, or null.
/obj/structure/dye_vat/proc/dye_stack(obj/item/stack/S, mob/user)
	var/datum/reagent/dye/D = main_dye(reagents)
	if(!D || D.volume < DYE_PER_PIECE)
		to_chat(user, span_warning("There is no dye in [src]."))
		return null
	if(!dyed_material(S.materials, D.dye))
		to_chat(user, span_warning("[S] is dyed already."))
		return null
	if(busy)
		to_chat(user, span_warning("Somebody is already using [src]."))
		return null
	busy = TRUE
	to_chat(user, span_notice("You lower [S] into the dye."))
	playsound(src, 'sound/effects/slosh.ogg', 25, TRUE)
	user.limb_work_as("scrub")
	. = do_after(user, DYE_TIME * user.get_skill_modifier(/datum/skill/tailoring, SKILL_SPEED_MODIFIER), src)
	if(QDELETED(src))
		return null
	busy = FALSE
	D = main_dye(reagents)
	if(!. || QDELETED(user) || QDELETED(S) || !D || !user.is_holding(S))
		return null
	. = null
	var/pieces = min(S.amount, DYE_BATCH, round(D.volume / DYE_PER_PIECE))
	var/material = dyed_material(S.materials, D.dye)
	if(pieces < 1 || !material)
		return null
	var/dye = D.dye
	var/dye_name = D.name
	reagents.remove_reagent(D.type, pieces * DYE_PER_PIECE)
	var/obj/item/stack/done = S
	if(pieces < S.amount)
		S.use(pieces)
		done = new S.type(get_turf(src), pieces, FALSE)
		if(storey_of(src))
			done.set_storey(storey_of(src))
	done.apply_material(material)
	done.update_appearance()
	user.adjust_experience(/datum/skill/tailoring, pieces)
	GLOB.fortress.add_created_wealth(pieces * 2)
	GLOB.fortress.count_bench_job(text2path("/datum/bench_job/dye/[dye]"), pieces)
	to_chat(user, span_notice("You dye [pieces] of them with [dye_name]."))
	update_appearance()
	return done == S ? done : heap_up(done)

/obj/structure/dye_vat/AltClick(mob/user)
	if(!user.CanReach(src) || user.incapacitated() || busy || !reagents.total_volume)
		return
	reagents.clear_reagents()
	playsound(src, 'sound/effects/slosh.ogg', 25, TRUE)
	to_chat(user, span_notice("You pour the dye away."))
	update_appearance()

/obj/structure/blueprint/dye_vat
	name = "dyer's vat"
	target_structure = /obj/structure/dye_vat
	reqs = list(PART_PLANKS = 6, PART_INGOT = 1)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 90

/datum/bench_job/dye/blue
	label = "Dye: blue cloth or string"

/datum/bench_job/dye/red
	label = "Dye: red cloth or string"

/datum/bench_job/dye/green
	label = "Dye: green cloth or string"

/datum/bench_job/dye/black
	label = "Dye: black cloth or string"

#undef DYE_PER_PIECE
#undef DYE_BATCH
#undef DYE_TIME

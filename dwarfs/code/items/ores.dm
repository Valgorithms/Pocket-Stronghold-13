/obj/item/stack/ore/stone
	name = "rock"
	icon = 'dwarfs/icons/items/ores_gems.dmi'
	icon_state = "rock"
	singular_name = "Rock piece"
	max_amount = 1
	/// What it grinds to, as the grindable element was last told.
	var/tmp/grinds_to

/obj/item/stack/ore/stone/apply_material(list/_materials)
	. = ..()
	if(grinds_to)
		RemoveElement(/datum/element/grindable, item_type=grinds_to)
	if(ispath(materials, /datum/material/stone))
		desc = "A rock. Can be chiseled into a brick or ground into flux."
		grinds_to = /obj/item/stack/sheet/flux
	else
		desc = "A rock. Can be chiseled into a brick or ground into sand."
		grinds_to = /obj/item/stack/ore/smeltable/sand
	AddElement(/datum/element/grindable, item_type=grinds_to)

/obj/item/stack/ore/stone/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

//double stone. base type is just a rock, no materials
/obj/item/stack/ore/stone/stone
	desc = "A rock. Can be chiseled into a brick or ground into flux."
	materials = /datum/material/stone

/obj/item/stack/ore/stone/sand
	desc = "A rock. Can be chiseled into a brick or ground into sand."
	materials = /datum/material/sandstone

/obj/item/stack/ore/stone/attackby(obj/item/I, mob/living/user, params)
	if(I.tool_behaviour == TOOL_CHISEL)
		if(I.use_tool(src, user, 1 SECONDS, volume=50, used_skill=/datum/skill/masonry))
			if(prob(user.get_skill_modifier(/datum/skill/masonry, SKILL_PROBS_MODIFIER)))
				to_chat(user, span_warning("You fail to process \the [src]."))
				return
			var/mat = materials
			if(!use(1))
				return
			var/obj/O = storey_new(/obj/item/stack/sheet/stone, get_turf(user), storey_of(user))
			O.apply_material(mat)
			user.adjust_experience(/datum/skill/masonry, rand(1,4))
			to_chat(user, span_notice("You process \the [src]."))
	else
	 . = ..()

/obj/item/stack/sheet/stone
	name = "brick"
	desc = "Used in building."
	singular_name = "Brick"
	icon = 'dwarfs/icons/items/components.dmi'
	icon_state = "stone_brick"
	inhand_icon_state = "sheet-metal"
	force = 10
	throwforce = 10
	resistance_flags = FIRE_PROOF
	w_class = WEIGHT_CLASS_TINY
	part_name = PART_STONE
	merge_type = /obj/item/stack/sheet/stone
	materials = /datum/material/stone

/obj/item/stack/sheet/stone/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

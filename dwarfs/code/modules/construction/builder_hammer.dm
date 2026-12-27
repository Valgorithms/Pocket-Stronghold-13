/obj/item/builder_hammer
	name = "builder's hammer"
	desc = "A building engineers main tool - the hammer."
	icon = 'dwarfs/icons/items/tools.dmi'
	righthand_file = 'dwarfs/icons/mob/inhand/righthand.dmi'
	lefthand_file = 'dwarfs/icons/mob/inhand/lefthand.dmi'
	icon_state = "builder_hammer"
	usesound = 'dwarfs/sounds/tools/hammer/hammer_hit.ogg'
	tool_behaviour = TOOL_BUILDER_HAMMER
	atck_type = BLUNT
	item_flags = parent_type::item_flags | ITEM_SMELTABLE
	slot_flags = ITEM_SLOT_BELT | ITEM_SLOT_POCKETS
	grade_parts = list(/obj/item/stick=1,/obj/item/partial/builder_hammer=1)
	materials = list(PART_HANDLE=/datum/material/wood/towercap/treated, PART_HEAD=/datum/material/copper)
	//What do we want to build -> selected in gui
	var/obj/structure/blueprint/selected_blueprint

/obj/item/builder_hammer/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_HANDLE], materials[PART_HEAD]))

/obj/item/builder_hammer/proc/buildable_blueprints()
	return subtypesof(/obj/structure/blueprint) - /obj/structure/blueprint/large - /obj/structure/blueprint/floor

/// Everything that can be built, as the window shows it.
/obj/item/builder_hammer/proc/blueprints_data()
	RETURN_TYPE(/list)
	var/static/list/blueprints
	if(blueprints)
		return blueprints
	blueprints = list()
	for(var/path in buildable_blueprints())
		var/obj/structure/blueprint/plan = new path
		var/atom/built = plan.display_structure
		blueprints += list(list(
			"id" = "[path]",
			"name" = initial(built.name),
			"text" = initial(built.desc),
			"group" = plan.cat,
			"picture" = thing_picture(built),
			"wide" = plan.x_size,
			"high" = plan.y_size,
			"needs" = plan.needs_data(),
		))
		qdel(plan)
	return blueprints

/obj/item/builder_hammer/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_BuilderHammer", "Building")
		ui.open()

/obj/item/builder_hammer/ui_static_data(mob/user)
	return list("blueprints" = blueprints_data())

/obj/item/builder_hammer/ui_data(mob/user)
	return list("chosen" = selected_blueprint ? "[selected_blueprint]" : null)

/obj/item/builder_hammer/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	if(action != "select_blueprint")
		return FALSE
	var/path = istext(params["path"]) ? text2path(params["path"]) : null
	if(!ispath(path, /obj/structure/blueprint) || !(path in buildable_blueprints()))
		return FALSE
	var/obj/structure/blueprint/B = path
	selected_blueprint = B
	to_chat(usr, span_notice("Click the ground with your hammer to mark out \a [initial(B.name)]."))
	ui?.close()
	return TRUE

/obj/item/builder_hammer/afterattack(atom/target, mob/user, proximity_flag, click_parameters)
	. = ..()
	if(isopenturf(target) && proximity_flag)
		var/turf/O = target
		var/own_storey = storey_of(user)
		if(isopenspace(O) && !storey_locate_at(/obj/structure/lattice, O, own_storey))
			return
		if(!selected_blueprint)
			to_chat(user, span_warning("Use your hammer in your hand first to choose what to build."))
			return
		var/x_end = O.x + initial(selected_blueprint.x_size) - 1
		var/y_end = O.y + initial(selected_blueprint.y_size) - 1
		if(x_end > world.maxx || y_end > world.maxy)
			to_chat(user, span_warning("You have to free the space required to place the blueprint first!"))
			return
		var/target_structure = initial(selected_blueprint.target_structure)
		var/list/turfs = block(O.x, O.y, O.z, x_end, y_end, O.z)
		for(var/turf/T in turfs)
			if(storey_locate_at(/obj/structure/blueprint, T, own_storey) || (!ispath(target_structure, /turf/open) && T.is_blocked_turf(storey = own_storey)))
				to_chat(user, span_warning("You have to free the space required to place the blueprint first!"))
				return
		var/obj/structure/blueprint/new_blueprint = new selected_blueprint(O)
		if(own_storey)
			new_blueprint.set_storey(own_storey)
		new_blueprint.dir = user.dir
		new_blueprint.update_appearance()

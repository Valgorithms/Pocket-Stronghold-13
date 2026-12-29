/obj/structure/blueprint
	name = "blueprint"
	desc = "A blueprint for some structure. Build it."
	max_integrity = 1
	icon = 'dwarfs/icons/structures/32x64.dmi'
	icon_state = "blueprint"
	///How long are we building
	var/build_time = 10 SECONDS
	///What are we building
	var/atom/target_structure
	///What is shown in yje UI
	var/atom/display_structure
	///What do we need to build it
	var/list/reqs = list()
	///What materials are allowed or what is the user using
	var/list/req_materials = list()
	///The size in x-direction
	var/x_size = 1
	///The size in y-direction
	var/y_size = 1
	///Blueprint category displayed in the ui
	var/cat = BLUEPRINT_CAT_MISC
	///How much exp the blueprint will award
	var/build_exp

/// Every blueprint waiting to be built.
GLOBAL_LIST_EMPTY(fortress_blueprints)

/obj/structure/blueprint/Initialize()
	. = ..()
	GLOB.fortress_blueprints += src
	if(!display_structure)
		display_structure = target_structure

/obj/structure/blueprint/spawn_debris()
	return

/obj/structure/blueprint/examine(mob/user)
	. = ..()
	. += "<br>Required materials:"
	. += req_examine()

/obj/structure/blueprint/proc/req_examine()
	. = list()
	for(var/req in reqs)
		. += "<br>[get_req_amount(req)-get_amount(req)] [get_req_name(req)]"

/obj/structure/blueprint/Destroy()
	GLOB.fortress_blueprints -= src
	var/turf/drop = get_turf(src)
	var/own_storey = storey_of(src)
	for(var/obj/item/I in contents.Copy())
		I.forceMove(drop)
		if(own_storey)
			I.set_storey(own_storey)
	. = ..()

/obj/structure/blueprint/attack_hand(mob/user)
	if(user.a_intent == INTENT_HARM && (obj_flags & CAN_BE_HIT))
		user.do_attack_animation(src)
		play_attack_sound(1)
		user.changeNext_move(CLICK_CD_MELEE)
		qdel(src)
	return ..()

/obj/structure/blueprint/attackby(obj/item/I, mob/user, params)
	if(user.a_intent == INTENT_HARM)
		return ..()
	if(I.tool_behaviour == TOOL_BUILDER_HAMMER)
		if(!can_build(user) || !room_to_build(user))
			return
		if(I.use_tool(src, user, build_time, volume=50, used_skill=/datum/skill/construction))
			if(QDELETED(src) || QDELETED(user) || !can_build(user) || !room_to_build(user))
				return
			var/turf/spawn_turf = get_turf(src)
			if(!spawn_turf)
				return
			target_structure = get_target_structure()
			var/list/_materials = list()
			for(var/obj/O in contents)
				_materials[O.part_name] = O.materials
			if(storey && ispath(target_structure, /turf/))
				// Off the surface a floor or wall is a storey piece, not a new surface turf (storey_build.dm).
				if(!storey_build_turf(spawn_turf, storey, target_structure, _materials))
					to_chat(user, span_warning("There is nothing here on this storey to build that on."))
					return
			else if(ispath(target_structure, /turf/))
				var/turf/T = spawn_turf.PlaceOnTop(target_structure)
				T.apply_material(_materials)
				QUEUE_SMOOTH_BORDERS(T)
				QUEUE_SMOOTH_BORDERS_NEIGHBORS(T)
			else
				if(!spawn_structure(spawn_turf, _materials))
					to_chat(user, span_warning("Cannot build [initial(target_structure.name)] here."))
					return
			to_chat(user, span_notice("You build [initial(target_structure.name)]."))
			for(var/turf/T as anything in covered_turfs())
				raise_dust(T, storey, "build_dust")
			user.adjust_experience(/datum/skill/construction, rand((build_exp*0.9), (build_exp*1.1)))
			for(var/obj/item/M in contents.Copy())
				qdel(M)
			qdel(src)
	else
		add_material(user, I)

/obj/structure/blueprint/proc/structure_overlay()
	var/atom/target
	if(ispath(display_structure, /turf))
		target = new display_structure(locate(world.maxx, world.maxy, world.maxz))
	else
		target = new display_structure
	var/mutable_appearance/M = mutable_appearance(target.get_material_icon(initial(display_structure.icon), initial(display_structure.icon_state)))
	if(!isturf(target))
		qdel(target)
	M.color = "#5e8bdf"
	M.alpha = 120
	return M

/obj/structure/blueprint/update_overlays()
	. = ..()
	var/mutable_appearance/M = structure_overlay()
	. += M

/obj/structure/blueprint/proc/get_amount(obj/item/O)
	. = 0
	for(var/obj/item/I in contents)
		if(isatom(O))
			if(istype(I, O.type) || (O.part_name != "part" && O.part_name == I.part_name))
				if(isstack(I))
					var/obj/item/stack/S = I
					. += S.amount
				else
					.++
		else if(ispath(O))
			if(istype(I, O))
				if(isstack(I))
					var/obj/item/stack/S = I
					. += S.amount
				else
					.++
		else
			if(islist(O))
				var/list/parts = O
				if((I.part_name in parts) || O == PART_ANY)
					if(isstack(I))
						var/obj/item/stack/S = I
						. += S.amount
					else
						.++
			else
				if(I.part_name == O || O == PART_ANY)
					if(isstack(I))
						var/obj/item/stack/S = I
						. += S.amount
					else
						.++

/obj/structure/blueprint/proc/get_req(obj/O)
	. = (O.type in reqs) ? O.type : null
	if(!. && O.part_name != "part")//check for part names
		for(var/req in reqs)
			if(ispath(req))
				continue
			if(islist(req))
				var/list/combined_req = req
				if(O.part_name in combined_req)
					return combined_req
			if(req == O.part_name || req == PART_ANY)
				return req
	if(!.)
		return null

/obj/structure/blueprint/proc/get_req_amount(obj/item/O)
	var/req = isatom(O) ? get_req(O) : O
	return req ? reqs[req] : -1

/obj/structure/blueprint/proc/get_total_req_amount()
	. = 0
	for(var/req in reqs)
		. += reqs[req]

/obj/structure/blueprint/proc/get_req_name(req)
	if(ispath(req))
		var/atom/A = req
		return initial(A.name)
	if(istext(req))
		return get_part_name(req)
	if(islist(req))
		. = ""
		var/list/lreq = req
		for(var/i in 1 to lreq.len)
			. += get_part_name(lreq[i])
			if(i != lreq.len)
				. += " or "
		return .

/obj/structure/blueprint/proc/add_material(mob/user, obj/item/I)
	if(!can_accept(user, I))
		return
	if(!additional_check(user, I)) //possibly move this to the proc itself for more detailed explanations
		return
	var/req = get_req(I)
	var/item_name = I.name
	var/item_materials = I.materials
	if(isstack(I))
		var/obj/item/stack/S = I
		var/diff = get_req_amount(S) - get_amount(S)
		var/to_use = diff <= S.amount ? diff : S.amount
		if(to_use <= 0 || !S.use(to_use))
			return
		var/added = FALSE
		for(var/obj/item/stack/O in contents)
			if(O.type == I.type)
				O.amount += to_use
				O.update_appearance()
				added = TRUE
				break
		if(!added)
			var/obj/O = new S.type(src, to_use)
			O.apply_material(item_materials)
	else
		if(I.loc == user && !user.temporarilyRemoveItemFromInventory(I))
			return
		I.forceMove(src)
	if(req && !(req in req_materials))
		req_materials[req] = item_materials
	to_chat(user, span_notice("You add [item_name] to [src]."))

/obj/structure/blueprint/proc/get_target_structure()
	return target_structure

/// Check whether obj/I can be accepted by the blueprint (primary check)
/obj/structure/blueprint/proc/can_accept(mob/user, obj/I)
	. = TRUE
	var/req = get_req(I)
	if(length(reqs) && !req)
		to_chat(user, span_warning("[src] doesn't need [I]."))
		return FALSE
	var/check_key = req || I
	var/diff = get_req_amount(check_key) - get_amount(check_key)
	if(diff < 1)
		to_chat(user, span_warning("[src] already has enough of [I]."))
		return FALSE
	if(req && (req in req_materials))
		if(I.materials != req_materials[req])
			to_chat(user, span_warning("[I] has to be made out of [get_material_name(req_materials[req])]"))
			return FALSE

/// Extra check after we figure obj/material is accepted by can_accept proc
/obj/structure/blueprint/proc/additional_check(mob/user, obj/material)
	return TRUE

/obj/structure/blueprint/proc/can_build(mob/user)
	. = TRUE
	for(var/i in reqs)
		if((get_req_amount(i)-get_amount(i)) > 0)
			to_chat(user, span_warning("[src] is missing materials to be built!"))
			return FALSE

/// The tiles the finished thing takes up.
/obj/structure/blueprint/proc/covered_turfs()
	var/turf/T = get_turf(src)
	return block(T, locate(T.x + x_size - 1, T.y + y_size - 1, T.z))

/// What has come to stand where this is to be built since it was marked out, or the tile itself when it is walled up or gone. Null when there is room.
/// People only matter to something solid, but then also when they lie down.
/obj/structure/blueprint/proc/in_the_way()
	var/atom/built = get_target_structure()
	if(ispath(built, /turf/open))
		return null
	var/solid = initial(built.density)
	for(var/turf/T as anything in covered_turfs())
		if(!storey_walkable(T, storey))
			return T
		for(var/atom/movable/AM as anything in T) // any storey: storey_shares() asks below
			if(AM == src || !storey_shares(AM, storey))
				continue
			if(isliving(AM) ? solid : AM.density)
				return AM
	return null

/// TRUE when nothing is in the way of the finished thing. Tells user what is.
/obj/structure/blueprint/proc/room_to_build(mob/user)
	var/atom/obstacle = in_the_way()
	if(!obstacle)
		return TRUE
	if(obstacle == user)
		to_chat(user, span_warning("You are standing where [src] goes. Step off it first."))
	else if(isturf(obstacle))
		to_chat(user, span_warning("There is no free ground here to build [src] on."))
	else
		to_chat(user, span_warning("[obstacle] is in the way of [src]."))
	return FALSE

/// What it takes to build, as the building hammer's window shows it.
/obj/structure/blueprint/proc/needs_data()
	. = list()
	for(var/req in reqs)
		var/kind = req
		if(islist(req))
			var/list/either = req
			kind = get_default_part(either[1])
		else if(istext(req))
			kind = get_default_part(req)
		var/metal = (req in req_materials) ? req_materials[req] : null
		. += list(list(
			"id" = "[length(.)]",
			"name" = metal ? "[get_material_name(metal)] [get_req_name(req)]" : get_req_name(req),
			"amount" = reqs[req],
			"picture" = thing_picture(kind, metal),
		))

/// Additional stuff happens here when structure has just been built
/obj/structure/blueprint/proc/on_built(obj/structure/res)
	return

/obj/structure/blueprint/proc/spawn_structure(turf/spawn_turf, list/_materials)
	var/obj/O = new target_structure(spawn_turf)
	if(storey)
		O.set_storey(storey)
	O.dir = dir
	O.apply_material(_materials)
	O.come_from(0, 5, 2, 0) // it is set down
	on_built(O)
	O.update_stats()
	record_created_wealth(O)
	return TRUE

/obj/structure/blueprint/large //2x1 size
	name = "large blueprint"
	desc = "That's some real construction going on in here."
	icon = 'dwarfs/icons/structures/64x32.dmi'
	icon_state = "blueprint"
	x_size = 2

/obj/structure/blueprint/large/brewery
	name = "brewery blueprint"
	target_structure = /obj/structure/brewery/spawner
	reqs = list(/obj/item/stack/sheet/planks=8, /obj/item/stack/sheet/stone=4 ,/obj/item/ingot=4)
	cat = BLUEPRINT_CAT_FOOD_PROCESSING
	build_exp = 175

/obj/structure/blueprint/large/brewery/spawn_structure(turf/spawn_turf, list/_materials)
	var/turf/T = locate(spawn_turf.x + 1, spawn_turf.y, spawn_turf.z)
	if(!T)
		return FALSE
	var/obj/structure/brewery/l/L = new(spawn_turf)
	var/obj/structure/brewery/r/R = new(T)
	if(storey)
		L.set_storey(storey)
		R.set_storey(storey)
	L.apply_material(_materials)
	R.apply_material(_materials)
	L.right = R
	R.left = L
	record_created_wealth(L)
	return TRUE

/obj/structure/blueprint/large/workbench
	name = "workbench blueprint"
	target_structure = /obj/structure/crafter/workbench
	reqs = list(/obj/item/stack/sheet/planks=10, /obj/item/ingot=2)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 135

/obj/structure/blueprint/large/carpenters_table
	name = "carpenter's table"
	target_structure = /obj/structure/crafter/carpenter_table
	reqs = list(/obj/item/stack/sheet/planks=8, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 100

/obj/structure/blueprint/stove
	name = "stove blueprint"
	target_structure = /obj/structure/stove
	reqs = list(/obj/item/stack/sheet/stone=10, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_FOOD_PROCESSING
	build_exp = 125

/obj/structure/blueprint/oven
	name = "oven blueprint"
	target_structure = /obj/structure/oven
	reqs = list(/obj/item/stack/sheet/stone=15, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_FOOD_PROCESSING
	build_exp = 165

/obj/structure/blueprint/smelter
	name = "smelter blueprint"
	target_structure = /obj/structure/smelter
	reqs = list(/obj/item/stack/sheet/stone=15)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 150

/obj/structure/blueprint/forge
	name = "forge blueprint"
	target_structure = /obj/structure/forge
	reqs = list(/obj/item/stack/sheet/stone=20)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 175

/obj/structure/blueprint/quern
	name = "quern blueprint"
	target_structure = /obj/structure/quern
	reqs = list(/obj/item/stack/sheet/stone=8, /obj/item/stack/sheet/planks=2)
	cat = BLUEPRINT_CAT_FOOD_PROCESSING
	build_exp = 110

/obj/structure/blueprint/well
	name = "well blueprint"
	target_structure = /obj/structure/well
	reqs = list(/obj/item/stack/sheet/stone=10, /obj/item/stack/sheet/planks=4, /obj/item/ingot=1, /obj/item/stack/sheet/string=5)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 200

/obj/structure/blueprint/anvil
	name = "anvil blueprint"
	target_structure = /obj/structure/anvil
	reqs = list(/obj/item/ingot=5)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 100

/obj/structure/blueprint/barrel
	name = "barrel blueprint"
	target_structure = /obj/structure/barrel
	reqs = list(/obj/item/ingot=1, /obj/item/stack/sheet/planks=6)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 95

/obj/structure/blueprint/gemcutter
	name = "gemstone grinder blueprint"
	target_structure = /obj/structure/gemcutter
	reqs = list(/obj/item/ingot=1, /obj/item/stack/sheet/planks=6, /obj/item/stack/glass=1)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 90

/obj/structure/blueprint/altar
	name = "altar blueprint"
	target_structure = /obj/structure/dwarf_altar
	reqs = list(/obj/item/stack/sheet/stone=25, /obj/item/flashlight/fueled/candle=6)
	req_materials = list(/obj/item/stack/sheet/stone=/datum/material/stone)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 325

/obj/structure/blueprint/loom
	name = "loom blueprint"
	target_structure = /obj/structure/loom
	reqs = list(/obj/item/stack/sheet/planks=8, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 165

/obj/structure/blueprint/press
	name = "press"
	target_structure = /obj/structure/press
	reqs = list(/obj/item/stack/sheet/planks=10, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_FOOD_PROCESSING
	build_exp = 200

/obj/structure/blueprint/dryer
	name = "tanning rack"
	target_structure = /obj/structure/tanning_rack
	reqs = list(/obj/item/stack/sheet/planks=7)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 120

/obj/structure/blueprint/throne
	name = "stone throne"
	target_structure = /obj/structure/chair/stone/throne
	reqs = list(/obj/item/ingot=2, /obj/item/stack/sheet/stone=15, /obj/item/stack/sheet/mineral/gem/diamond=3)
	req_materials = list(/obj/item/ingot=/datum/material/gold, /obj/item/stack/sheet/stone=/datum/material/stone)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 550

/obj/structure/blueprint/stone_chair
	name = "stone chair"
	target_structure = /obj/structure/chair/stone
	reqs = list(/obj/item/stack/sheet/stone=5)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 75

/obj/structure/blueprint/wood_chair
	name = "wooden chair"
	target_structure = /obj/structure/chair/wood
	reqs = list(/obj/item/stack/sheet/planks=5)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 75

/obj/structure/blueprint/wood_table
	name = "wooden table"
	target_structure = /obj/structure/table/wood
	reqs = list(/obj/item/stack/sheet/planks=6)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 90

/obj/structure/blueprint/stone_table
	name = "stone table"
	target_structure = /obj/structure/table/stone
	reqs = list(/obj/item/stack/sheet/stone=6)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 90

/obj/structure/blueprint/floor
	name = "floor"
	cat = BLUEPRINT_CAT_CONSTRUCTION
	var/material_required = 1
	var/material_type
	build_exp = 15

/obj/structure/blueprint/floor/tiles
	name = "tile floor"
	target_structure = /turf/open/floor/tiles

/obj/structure/blueprint/floor/tiles/can_accept(mob/user, obj/I)
	. = ..()
	if(!.)
		return FALSE
	var/datum/material/M = get_material(I.materials)
	if(M.mat != MATERIAL_STONE)
		to_chat(user, span_warning("You can't build [src] from [I]."))
		return FALSE

/obj/structure/blueprint/floor/bigtiles
	name = "large tile floor"
	target_structure = /turf/open/floor/bigtiles

/obj/structure/blueprint/floor/bigtiles/can_accept(mob/user, obj/I)
	. = ..()
	if(!.)
		return FALSE
	var/datum/material/M = get_material(I.materials)
	if(M.mat != MATERIAL_STONE)
		to_chat(user, span_warning("You can't build [src] from [I]."))
		return FALSE

/obj/structure/blueprint/floor/wooden
	name = "wooden floor"
	target_structure = /turf/open/floor/wooden

/obj/structure/blueprint/floor/wooden/can_accept(mob/user, obj/I)
	. = ..()
	if(!.)
		return FALSE
	var/datum/material/M = get_material(I.materials)
	if(M.mat != MATERIAL_WOOD)
		to_chat(user, span_warning("You can't build [src] from [I]."))
		return FALSE

/obj/structure/blueprint/floor/wooden/needs_data()
	return list(list("id" = "0", "name" = "any wood", "amount" = material_required, "picture" = thing_picture(/obj/item/stack/sheet/planks)))

/obj/structure/blueprint/floor/wooden/req_examine()
	. = list()
	. += "<br>[material_required-get_amount(contents.len ? contents[1].type : 0)] any wood material"

/obj/structure/blueprint/floor/can_build(mob/user)
	. = TRUE
	if(get_amount(contents.len ? contents[1].type : 0) != material_required)
		to_chat(user, span_warning("[src] is missing materials to be built!"))
		return FALSE

/obj/structure/blueprint/floor/can_accept(mob/user, obj/I)
	. = ..()
	if(!.)
		return FALSE
	if(contents.len && get_amount(contents[1].type) >= material_required)
		to_chat(user, span_warning("[src] already has enough of [I]."))
		return FALSE
	var/datum/material/M = I.materials ? get_material(I.materials) : null
	if(!M)
		to_chat(user, span_warning("You can't build [src] from [I]."))
		return FALSE

/obj/structure/blueprint/floor/additional_check(mob/user, obj/material)
	. = TRUE
	if(!material_type)
		material_type = material.materials
	if(material.materials != material_type)
		to_chat(user, span_warning("[material] has to be made out of [get_material_name(material_type)]."))
		return FALSE

/obj/structure/blueprint/floor/get_req_amount(type)
	return material_required

/obj/structure/blueprint/floor/needs_data()
	return list(list("id" = "0", "name" = "any stone", "amount" = material_required, "picture" = thing_picture(/obj/item/stack/sheet/stone)))

/obj/structure/blueprint/floor/req_examine()
	. = ..()
	. += "<br>[material_required-get_amount(contents.len ? contents[1].type : 0)] any stony material"

/obj/structure/blueprint/wall
	name = "wall"
	target_structure = /turf/closed/wall/placeholder
	cat = BLUEPRINT_CAT_CONSTRUCTION
	var/material_required = 4
	var/material_type
	build_exp = 35

/obj/structure/blueprint/wall/req_examine()
	. = ..()
	. += "<br>[material_required-get_amount(contents.len ? contents[1].type : 0)] any valid material"

/obj/structure/blueprint/wall/can_build(mob/user)
	. = TRUE
	if(get_amount(contents.len ? contents[1].type : 0) != material_required)
		to_chat(user, span_warning("[src] is missing materials to be built!"))
		return FALSE

/obj/structure/blueprint/wall/can_accept(mob/user, obj/I)
	. = ..()
	if(!.)
		return FALSE
	if(contents.len && get_amount(contents[1].type) >= material_required)
		to_chat(user, span_warning("[src] already has enough of [I]."))
		return FALSE
	var/datum/material/M = I.materials ? get_material(I.materials) : null
	if(!M)
		to_chat(user, span_warning("You can't build [src] from [I]."))
		return FALSE
	if(!M.wall_type)
		to_chat(user, span_warning("You can't build [src] from [I]."))
		return FALSE

/obj/structure/blueprint/wall/additional_check(mob/user, obj/material)
	. = TRUE
	if(!material_type)
		material_type = material.materials
	if(material.materials != material_type)
		to_chat(user, span_warning("[material] has to be made out of [get_material_name(material_type)]."))
		return FALSE

/obj/structure/blueprint/wall/get_req_amount(obj/item/O)
	return material_required

/obj/structure/blueprint/wall/needs_data()
	return list(list("id" = "0", "name" = "anything a wall can be made of", "amount" = material_required, "picture" = thing_picture(/obj/item/stack/sheet/stone)))

/obj/structure/blueprint/wall/get_target_structure()
	var/datum/material/M = get_material(material_type)
	return M?.wall_type || target_structure

/obj/structure/blueprint/door
	name = "door"
	display_structure = /obj/structure/mineral_door/placeholder
	target_structure = /obj/structure/mineral_door/material
	reqs = list(list(PART_PLANKS, PART_STONE)=3, PART_INGOT=1)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 75

/obj/structure/blueprint/stairs
	name = "stairs"
	target_structure = /obj/structure/stairs
	reqs = list(/obj/item/stack/sheet/stone=3)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 45

/obj/structure/blueprint/stairs/spawn_structure(turf/spawn_turf, list/_materials)
	// On a storey map stairs climb to the next storey (storey_build.dm) instead of the next z-level.
	if(storey_map())
		var/obj/structure/storey/stairs/S = storey_build_stairs(spawn_turf, storey, dir)
		if(!S)
			return FALSE
		S.apply_material(_materials)
		record_created_wealth(S)
		return TRUE
	return ..()

/obj/structure/blueprint/sign
	name = "sign"
	target_structure = /obj/structure/sign
	cat = BLUEPRINT_CAT_DECORATION
	reqs = list(PART_ANY=3)
	build_exp = 45

/obj/structure/blueprint/sarcophagus
	name = "sarcophagus"
	target_structure = /obj/structure/closet/crate/sarcophagus
	reqs = list(/obj/item/stack/sheet/stone=5)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 55

/obj/structure/blueprint/sapling_pot
	name = "pot"
	target_structure = /obj/structure/sapling_pot
	reqs = list(/obj/item/stack/sheet/stone=5)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 55

/obj/structure/blueprint/bed
	name = "bed"
	target_structure = /obj/structure/bed
	reqs = list(/obj/item/stack/sheet/planks=8)
	cat = BLUEPRINT_CAT_DECORATION
	build_exp = 85

/obj/structure/blueprint/crate
	name = "wooden crate"
	target_structure = /obj/structure/closet/crate/wooden
	reqs = list(/obj/item/stack/sheet/planks=8, /obj/item/ingot=1)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 100

/obj/structure/blueprint/demijohn
	name = "demijohn"
	target_structure = /obj/structure/demijohn
	reqs = list(/obj/item/stack/glass=6, /obj/item/stack/sheet/planks=2)
	cat = BLUEPRINT_CAT_FOOD_PROCESSING
	build_exp = 45

/obj/structure/blueprint/beacon
	name = "beacon"
	target_structure = /obj/structure/beacon
	reqs = list(/obj/item/partial/magnet_core=1, PART_PLANKS=5)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 350

/obj/structure/blueprint/beacon/on_built(obj/structure/res)
	var/obj/item/core = (locate(/obj/item/partial/magnet_core) in contents)
	if(!core)
		return
	res.grade = core.grade

/obj/structure/blueprint/alloy_smelter
	name = "alloy smelter"
	target_structure = /obj/structure/alloy_smelter
	reqs = list(PART_INGOT=2, /obj/item/stack/sheet/stone=20)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 240

/obj/structure/blueprint/tailor_table
	name = "tailor's table"
	target_structure = /obj/structure/crafter/tailor_table
	reqs = list(PART_PLANKS=8, PART_INGOT=1)
	cat = BLUEPRINT_CAT_CRAFTSMANSHIP
	build_exp = 100

/obj/structure/blueprint/stone_fence
	name = "stone fence"
	target_structure = /obj/structure/fence/stone
	reqs = list(PART_STONE=3)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 13

/obj/structure/blueprint/wood_fence
	name = "wooden fence"
	target_structure = /obj/structure/fence/wooden
	reqs = list(PART_PLANKS=3)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 13

/obj/structure/blueprint/wood_gate
	name = "wooden gate"
	target_structure = /obj/structure/gate/wooden
	reqs = list(PART_PLANKS=5)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 21

/obj/structure/blueprint/stone_gate
	name = "stone gate"
	target_structure = /obj/structure/gate/stone
	reqs = list(PART_STONE=5, PART_INGOT=1)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 30

/obj/structure/blueprint/composter
	name = "compost bin"
	target_structure = /obj/structure/composter
	reqs = list(PART_PLANKS=5)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 46

/*
 * Rock storeys: the cave levels under the surface, folded into storeys of the surface level.
 *
 * A level's "Rock Storeys" trait names one cave generator per storey, storey -1 first
 * (SSmapping.run_storey_generation). Each generator runs in storey mode: open ground becomes a
 * dug cell (/obj/structure/storey/dug) wearing the ground's look, undug rock is nothing at all.
 * The generator stays in SSmapping.storey_generators and keeps that storey's undug rock: its
 * stone layer per cell (rock_mask), hardness, ore (buried_ore) and trolls (buried_trolls), all
 * read only when a dwarf digs a cell out.
 *
 * Digging: someone on a rock storey with a pick works on the tile beside them (storey_cell_attackby):
 * left click digs undug rock out; right click on undug rock digs stairs up to the storey above;
 * right click on dug ground digs stairs down to the storey below, and left click a channel (liquids/channels.dm).
 */

/// Ground kinds a rock storey's dug cells can wear, from the cave generator's cell kinds.
/proc/storey_ground_type(kind, layer)
	switch(kind)
		if("~")
			return /turf/open/water
		if("!")
			return /turf/open/lava
		if("d")
			return /turf/open/floor/dirt
	return layer == "s" ? /turf/open/floor/sand : /turf/open/floor/rock

/// Lays the dug cell of storey at T for generator cell kind ("." stone, "d" dirt, "~" water, "!" lava) in stone layer.
/proc/storey_place_cell(turf/T, storey, kind = ".", layer = "e")
	var/obj/structure/storey/dug/D = new(T, storey)
	// Made before atoms initialize (generation), Initialize later runs without our arguments.
	if(!(D.flags_1 & INITIALIZED_1))
		D.storey = storey
	storey_dress_cell(D, storey_ground_type(kind, layer))
	if(kind == "~")
		D.fluid = "water"
	else if(kind == "!")
		D.fluid = "lava"
	if(D.fluid)
		D.icon_state = liquid_state(D.fluid, T)
	return D

/// Gives dug cell D the look of ground type.
/proc/storey_dress_cell(obj/structure/storey/dug/D, ground)
	var/turf/G = ground
	D.icon = initial(G.icon)
	D.icon_state = initial(G.icon_state)
	D.name = initial(G.name)

/// Returns the generator that keeps the undug rock of storey, or null.
/proc/storey_rock_generator(storey)
	return SSmapping.storey_generators[STOREY_KEY(storey)]

/// Stone layer letter of the undug rock at T on storey ("s" sandstone and so on), or null when not known.
/proc/storey_rock_layer(turf/T, storey)
	var/datum/map_generator/G = storey_rock_generator(storey)
	if(!G?.rock_mask)
		return null
	var/index = (T.y - 1) * world.maxx + T.x
	var/letter = copytext(G.rock_mask, index, index + 1)
	return letter == "-" ? null : letter

/// Hardness of the undug rock of storey.
/proc/storey_rock_hardness(storey)
	var/datum/map_generator/G = storey_rock_generator(storey)
	return G ? G.hardness_level : 1

/// A vein of ore in the undug rock of this generator's storey, centred on center: a cluster of radius (0 = one cell).
/datum/map_generator/proc/storey_rock_vein(turf/center, ore, radius, check = TRUE)
	if(check)
		for(var/key in buried_ore)
			var/list/xy = splittext(key, ",")
			if(abs(text2num(xy[1]) - center.x) <= 12 && abs(text2num(xy[2]) - center.y) <= 12)
				return
	for(var/turf/T as anything in RANGE_TURFS(radius, center))
		// Undug rock only; during generation pieces are not indexed yet, so read the rock mask.
		if(get_dist(T, center) > radius || !storey_rock_layer(T, storey))
			continue
		if(T != center && !prob(get_dist(T, center) <= 1 ? 90 : 40))
			continue
		LAZYSET(buried_ore, "[T.x],[T.y]", list(ore, rand(1, 5)))

/// Makes type at T on storey, 0 for the surface: things dug, dropped or grown off the surface start on their storey.
/// Without a storey it goes to the storey of whoever makes it (storey_made_by).
/proc/storey_new(type, turf/T, storey)
	var/atom/movable/AM = new type(T)
	if(!isnull(storey))
		AM.set_storey(storey) // also 0: made by somebody upstairs, it has joined their storey
	return AM

/// Digs the undug rock of storey at T out, dropping its stone and ore and waking its troll. Returns the dug cell.
/proc/storey_dig_rock(turf/T, storey, mob/user, datum/coop_mining_crew/crew = null)
	if(!STOREY_IS_ROCK(storey) || storey_dug(T, storey))
		return storey_piece_at(T, storey, /obj/structure/storey/dug)
	var/layer = storey_rock_layer(T, storey) || "e"
	var/obj/structure/storey/dug/D = storey_place_cell(T, storey, ".", layer)
	var/datum/map_generator/G = storey_rock_generator(storey)
	var/key = "[T.x],[T.y]"
	var/list/ore = LAZYACCESS(G?.buried_ore, key)
	var/mined = 0
	var/mob/yield_user = crew?.best_miner || user
	if(ore)
		LAZYREMOVE(G.buried_ore, key)
		var/amount = ore[2]
		if(yield_user)
			amount = rand(amount + yield_user.get_skill_modifier(/datum/skill/mining, SKILL_AMOUNT_MIN_MODIFIER), amount + yield_user.get_skill_modifier(/datum/skill/mining, SKILL_AMOUNT_MAX_MODIFIER))
		if(amount > 0)
			var/obj/item/stack/S = storey_new(ore[1], T, storey)
			S.amount = amount
			S.update_appearance()
			mined = amount
	if(prob(40))
		var/rock = layer == "s" ? /obj/item/stack/ore/stone/sand : /obj/item/stack/ore/stone/stone
		for(var/i in 1 to rand(1, 4))
			storey_new(rock, T, storey)
	if(LAZYACCESS(G?.buried_trolls, key))
		LAZYREMOVE(G.buried_trolls, key)
		if(user)
			to_chat(user, span_userdanger("THIS ROCK APPEARS TO BE ESPECIALLY SOFT!"))
		storey_new(/mob/living/simple_animal/hostile/troll, T, storey)
	var/obj/item/stack/ore/mined_type = ore?[1]
	var/exp_gain = mined ? initial(mined_type.mine_experience) * mined : 0.8
	if(crew)
		crew.award_experience(/datum/skill/mining, exp_gain)
	else if(ishuman(user))
		var/mob/living/carbon/human/H = user
		H.adjust_experience(/datum/skill/mining, exp_gain)
	// The first dig into the deepest storey wakes the deep (deep_threats.dm).
	if(user && !GLOB.deep_breach_turf && G && istype(G, /datum/map_generator/caves/bottom) && (user in GLOB.dwarf_list))
		GLOB.deep_breach_turf = T
		GLOB.deep_breach_storey = storey
	playsound(T, 'sound/effects/break_stone.ogg', 50, TRUE)
	raise_dust(T, storey, "dig_dust")
	liquid_ground_changed(T, storey)
	if(user)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(storey_check_cave_in), T, storey), 2)
	return D

/// Digs stairs at T from storey down to storey - 1: the cell below is dug out and the stairs climb towards user.
/proc/storey_dig_stairs_down(turf/T, storey, mob/user, datum/coop_mining_crew/crew = null)
	var/below = storey - 1
	if(!STOREY_VALID(below) || !STOREY_IS_ROCK(below))
		return null
	if(storey_wall_at(T, storey) || storey_piece_at(T, storey, /obj/structure/storey/stairs) || storey_wall_at(T, below) || storey_piece_at(T, below, /obj/structure/storey/stairs))
		if(user)
			to_chat(user, span_warning("You can't dig down here."))
		return null
	var/obj/structure/storey/dug/below_dug = storey_piece_at(T, below, /obj/structure/storey/dug)
	if(below_dug?.fluid)
		if(user)
			to_chat(user, span_warning("You can't dig down into [below_dug.fluid]."))
		return null
	storey_dig_rock(T, below, user, crew)
	// The cell on storey becomes the stairwell: open, so it is only entered down the stairs.
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	if(D)
		D.lose_engraving()
		D.open = TRUE
		D.channel = FALSE
		D.floor = FALSE
		D.icon = null
		D.icon_state = null
	var/obj/structure/storey/stairs/S = new(T, storey, below)
	S.setDir(get_dir(T, user) || NORTH)
	liquid_ground_changed(T, storey)
	return S

/// Digs stairs at T on storey up to storey + 1, climbing the way user faces: T and the landing beyond are dug out.
/proc/storey_dig_stairs_up(turf/T, storey, mob/user, datum/coop_mining_crew/crew = null)
	var/above = storey + 1
	if(!STOREY_VALID(above))
		return null
	var/dir = user ? get_dir(user, T) : NORTH
	if(!(dir in GLOB.cardinals))
		dir = user?.dir || NORTH
	var/turf/landing = get_step(T, dir)
	if(!landing)
		return null
	if(storey_piece_at(T, storey, /obj/structure/storey/stairs) || storey_piece_at(T, above, /obj/structure/storey/stairs))
		if(user)
			to_chat(user, span_warning("There are already stairs here."))
		return null
	if(STOREY_IS_ROCK(above))
		var/obj/structure/storey/dug/above_dug = storey_piece_at(landing, above, /obj/structure/storey/dug)
		if(storey_wall_at(landing, above) || above_dug?.fluid)
			if(user)
				to_chat(user, span_warning("You can't dig stairs up here; the landing above is blocked."))
			return null
	else if(!storey_walkable(landing, above))
		if(user)
			to_chat(user, span_warning("You can't dig stairs up here; the landing above is blocked."))
		return null
	storey_dig_rock(T, storey, user, crew)
	if(STOREY_IS_ROCK(above))
		storey_dig_rock(landing, above, user, crew)
	var/obj/structure/storey/stairs/S = new(T, above, storey)
	S.setDir(dir)
	liquid_ground_changed(T, above)
	return S

/// Drinks from a cave water cell on a rock storey.
/proc/storey_drink_water(turf/T, storey, mob/user)
	if(!ishuman(user) || !STOREY_IS_ROCK(storey))
		return FALSE
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	if(D?.fluid != "water")
		return FALSE
	to_chat(user, span_notice("You start drinking from the water..."))
	user.limb_work_as("scoop")
	if(!do_after(user, 5 SECONDS, T))
		return TRUE
	if(QDELETED(user) || user.storey != storey || get_dist(user, T) > 1 || !user.Adjacent(T))
		return TRUE
	D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	if(D?.fluid != "water")
		return TRUE
	playsound(user, 'sound/items/drink.ogg', rand(10, 50), TRUE)
	user.adjust_hydration(rand(50, 90), /datum/reagent/water)
	to_chat(user, span_notice("You drink from the water."))
	return TRUE

/// Fills a refillable container from a cave water cell on a rock storey.
/proc/storey_fill_water(turf/T, storey, obj/item/I, mob/user)
	if(!STOREY_IS_ROCK(storey) || !I?.is_refillable())
		return FALSE
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	if(D?.fluid != "water")
		return FALSE
	var/obj/item/reagent_containers/CC = I
	if(!CC.reagents)
		return FALSE
	if(CC.reagents.total_volume >= CC.volume)
		to_chat(user, span_warning("[CC] is full!"))
		return TRUE
	to_chat(user, span_notice("You fill [CC] with water."))
	CC.reagents.add_reagent(/datum/reagent/water, CC.volume - CC.reagents.total_volume)
	return TRUE

/obj/structure/storey/dug/attack_hand(mob/user)
	if(fluid == "water" && isturf(loc))
		return storey_drink_water(loc, storey, user)
	return ..()

/obj/structure/storey/dug/attackby(obj/item/I, mob/user, params)
	var/obj/item/fishing_rod/rod = I
	if(fluid == "water" && isturf(loc) && istype(rod))
		return rod.fish(user, loc, storey)
	if(fluid == "water" && isturf(loc) && I?.is_refillable())
		return storey_fill_water(loc, storey, I, user)
	return ..()

/// A pick used by someone off the surface on tile T: digs that storey's rock instead of touching the surface turf.
/// Returns TRUE when the attack was handled.
/proc/storey_cell_attackby(turf/T, storey, obj/item/I, mob/user, right_click)
	if(!storey)
		return FALSE
	if(I?.tool_behaviour == TOOL_BUILDER_HAMMER && istype(I, /obj/item/builder_hammer))
		return storey_place_blueprint(T, storey, I, user)
	if(I?.tool_behaviour == TOOL_CHISEL)
		storey_chisel(T, storey, I, user)
		return TRUE
	if(storey_channel_at(T, storey) && channel_filling(I))
		storey_fill_channel(T, storey, I, user)
		return TRUE
	if(istype(I, /obj/item/stack/dirt))
		storey_lay_plot(T, storey, I, user)
		return TRUE
	if(storey > 0 && I?.tool_behaviour == TOOL_PICKAXE)
		storey_cut_hill_rock(T, storey, I, user)
		return TRUE
	if(STOREY_IS_ROCK(storey))
		if(isnull(I) && storey_drink_water(T, storey, user))
			return TRUE
		if(I?.is_refillable() && storey_fill_water(T, storey, I, user))
			return TRUE
		var/obj/item/fishing_rod/rod = I
		if(istype(rod) && rod.fish(user, T, storey))
			return TRUE
	if(!STOREY_IS_ROCK(storey) || I?.tool_behaviour != TOOL_PICKAXE)
		return TRUE
	if(!ISADVANCEDTOOLUSER(user))
		to_chat(user, span_warning("You don't have the dexterity to do this!"))
		return TRUE
	var/dug = storey_dug(T, storey)
	var/hardness = storey_rock_hardness(dug ? storey - 1 : storey)
	var/hardness_mod = hardness / max(I.hardness, 1)
	if(hardness_mod >= MAX_HARDNESS_QUOTIENT)
		playsound(T, pick('sound/effects/pickaxe_bounce1.ogg', 'sound/effects/pickaxe_bounce2.ogg'), 40, TRUE)
		to_chat(user, span_warning("\The [I] is too soft to mine this rock."))
		return TRUE
	var/time = 3 SECONDS * hardness_mod
	if(dug)
		if(!right_click)
			storey_channel_by_hand(T, storey, I, user, 3 SECONDS * storey_rock_hardness(storey) / max(I.hardness, 1))
			return TRUE
		var/below = storey - 1
		var/obj/structure/storey/dug/below_dug = STOREY_VALID(below) ? storey_piece_at(T, below, /obj/structure/storey/dug) : null
		if(!STOREY_VALID(below) || storey_wall_at(T, storey) || storey_piece_at(T, storey, /obj/structure/storey/stairs) || !storey_floor_at(T, storey) || storey_wall_at(T, below) || storey_piece_at(T, below, /obj/structure/storey/stairs) || below_dug?.fluid)
			to_chat(user, span_warning("You can't dig down here."))
			return TRUE
		var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
		if(D?.fluid)
			to_chat(user, span_warning("You can't dig down here."))
			return TRUE
		var/down_key = coop_mining_site_key(T, storey, "storey_stairs_down")
		if(coop_mining_user_busy(user, down_key))
			return TRUE
		to_chat(user, span_notice("You start digging stairs down..."))
		liquid_warn_digger(T, storey, user)
		var/datum/callback/down_check = CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(coop_check_storey_stairs_down), T, storey, user)
		var/datum/coop_mining_crew/down_crew = I.use_coop_mining_tool(T, user, time * 2, down_key, volume = 50, extra_checks = down_check, used_skill = /datum/skill/mining)
		if(!down_crew)
			return TRUE
		below_dug = STOREY_VALID(below) ? storey_piece_at(T, below, /obj/structure/storey/dug) : null
		if(QDELETED(user) || user.storey != storey || !user.Adjacent(T) || !storey_dug(T, storey) || !STOREY_VALID(below) || storey_wall_at(T, storey) || storey_piece_at(T, storey, /obj/structure/storey/stairs) || !storey_floor_at(T, storey) || storey_wall_at(T, below) || storey_piece_at(T, below, /obj/structure/storey/stairs) || below_dug?.fluid)
			return TRUE
		D = storey_piece_at(T, storey, /obj/structure/storey/dug)
		if(D?.fluid)
			return TRUE
		if(storey_dig_stairs_down(T, storey, user, down_crew))
			to_chat(user, span_notice("You finish the stairs down."))
			down_crew.notify_helpers(span_notice("Together you finish the stairs down."))
		return TRUE
	var/up_dir = NORTH
	if(right_click)
		var/above = storey + 1
		up_dir = get_dir(user, T)
		if(!(up_dir in GLOB.cardinals))
			up_dir = user.dir || NORTH
		var/turf/landing = get_step(T, up_dir)
		var/obj/structure/storey/dug/above_dug = (landing && STOREY_IS_ROCK(above)) ? storey_piece_at(landing, above, /obj/structure/storey/dug) : null
		if(!STOREY_VALID(above) || !landing || storey_piece_at(T, storey, /obj/structure/storey/stairs) || storey_piece_at(T, above, /obj/structure/storey/stairs) || (STOREY_IS_ROCK(above) ? (storey_wall_at(landing, above) || above_dug?.fluid) : !storey_walkable(landing, above)))
			to_chat(user, span_warning("You can't dig stairs up here; the landing above is blocked."))
			return TRUE
	var/rock_key = coop_mining_site_key(T, storey, right_click ? "storey_stairs_up:[up_dir]" : "storey_rock")
	if(coop_mining_user_busy(user, rock_key))
		return TRUE
	to_chat(user, span_notice((right_click ? "You start carving stairs up out of the rock..." : "You start picking the rock...")))
	var/datum/callback/rock_check = right_click ? CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(coop_check_storey_stairs_up), T, storey, up_dir, user) : CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(coop_check_storey_undug), T, storey, user)
	var/datum/coop_mining_crew/rock_crew = I.use_coop_mining_tool(T, user, right_click ? time * 2 : time, rock_key, volume = 50, extra_checks = rock_check, used_skill = /datum/skill/mining)
	if(!rock_crew || QDELETED(user) || user.storey != storey || !user.Adjacent(T) || storey_dug(T, storey))
		return TRUE
	if(right_click)
		if(storey_dig_stairs_up(T, storey, user, rock_crew))
			to_chat(user, span_notice("You finish the stairs up."))
			rock_crew.notify_helpers(span_notice("Together you finish the stairs up."))
		return TRUE
	storey_dig_rock(T, storey, user, rock_crew)
	to_chat(user, span_notice("You finish cutting into the rock."))
	rock_crew.notify_helpers(span_notice("Together you finish cutting into the rock."))
	return TRUE

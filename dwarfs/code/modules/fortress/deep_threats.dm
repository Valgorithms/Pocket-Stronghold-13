// Threats from the deep, after Dwarf Fortress's cavern breaches and forgotten beasts.
//
// - Fortifications: a chisel carves an arrow slit through a stone wall. Shots
//   from right behind it pass out; shots from further away mostly hit stone.
// - Cave-ins: mining out a tile under solid rock with no wall or rock within
//   CAVE_IN_SPAN tiles brings the ceiling down on it.
// - Forgotten beasts: once dwarves dig on the deepest level and the fortress is
//   rich, an ancient beast wakes there and heads for the breach.

/// The deepest cave level, set by its map generator.
GLOBAL_VAR(bottom_cave_z)
/// Where dwarves first dug on the deepest level, or null.
GLOBAL_VAR(deep_breach_turf)
/// Rock storey of the breach on a storey map (0 on a z-level map).
GLOBAL_VAR_INIT(deep_breach_storey, 0)

#define CAVE_IN_SPAN 3
#define CAVE_IN_WARNING (3 SECONDS)
/// From the first stones showing under the ceiling to their landing (/obj/effect/temp_visual/rockfall).
#define CAVE_IN_FALL (0.3 SECONDS)
#define CAVE_IN_DAMAGE 30
#define FORTIFICATION_FAR_PASS 25
#define FORTIFICATION_CARVE_TIME (10 SECONDS)
#define FORGOTTEN_BEAST_MIN_WEALTH 2500

// ---- fortifications ------------------------------------------------------------

/turf/closed/wall/stone
	/// The outside face of an arrow slit carved through this wall, or 0
	var/fortified_dir = 0

/turf/closed/wall/stone/attackby(obj/item/I, mob/user, params)
	if(I.tool_behaviour == TOOL_CHISEL && user.a_intent != INTENT_HARM)
		// An unengraved wall without a slit can be engraved instead (engraving.dm).
		if(!fortified_dir && !GLOB.fortress.engravings[engraving_key(src)])
			var/choice = pick_one(user, "Chisel", "What will you carve?", list(
				pick_line("engraving", "An engraving", "A picture on the wall that people like to look at.", icon = "monument"),
				pick_line("slit", "An arrow slit", "Shoot out through it. From far away, little comes in.", icon = "bullseye")))
			if(!choice || QDELETED(user) || user.stat != CONSCIOUS || QDELETED(I) || !user.is_holding(I) || !user.Adjacent(src) || storey_of(user) != 0)
				return
			if(choice == "engraving")
				try_engrave(src, I, user)
				return
		carve_fortification(I, user)
		return
	return ..()

/// Carves an arrow slit facing away from user, or fills one in.
/turf/closed/wall/stone/proc/carve_fortification(obj/item/I, mob/user)
	if(fortified_dir)
		to_chat(user, span_notice("You start filling in the arrow slit..."))
		if(!I.use_tool(src, user, FORTIFICATION_CARVE_TIME / 2, volume=50, used_skill=/datum/skill/masonry) || QDELETED(user) || !fortified_dir || storey_of(user) != 0)
			return
		set_fortified(0)
		to_chat(user, span_notice("You fill in the arrow slit."))
		return
	var/face = get_dir(user, src)
	if(!(face in GLOB.cardinals))
		to_chat(user, span_warning("Stand straight in front of [src] to carve an arrow slit through it."))
		return
	to_chat(user, span_notice("You start carving an arrow slit through [src]..."))
	if(!I.use_tool(src, user, FORTIFICATION_CARVE_TIME, volume=50, used_skill=/datum/skill/masonry) || QDELETED(user) || fortified_dir || storey_of(user) != 0)
		return
	set_fortified(face)
	user.adjust_experience(/datum/skill/masonry, rand(4, 8))
	to_chat(user, span_notice("You carve an arrow slit through [src]. Stand right behind it to shoot out."))

/// Sets the slit's outside face; 0 fills it in.
/turf/closed/wall/stone/proc/set_fortified(new_dir)
	fortified_dir = new_dir
	set_opacity(fortified_dir ? FALSE : initial(opacity))
	update_appearance(UPDATE_OVERLAYS)

/// A save keeps the arrow slit, not that a wall with one is seen through.
/turf/closed/wall/stone/world_save_loaded()
	. = ..()
	if(fortified_dir)
		set_opacity(FALSE)

/turf/closed/wall/stone/update_overlays()
	. = ..()
	if(fortified_dir)
		var/mutable_appearance/slit = mutable_appearance('dwarfs/icons/structures/fortification.dmi', "arrow_slit")
		slit.dir = fortified_dir
		. += slit

/turf/closed/wall/stone/examine(mob/user)
	. = ..()
	if(fortified_dir)
		. += "<br>An arrow slit is carved through it, opening to the [dir2text(fortified_dir)]."

/turf/closed/wall/stone/CanAllowThrough(atom/movable/mover, border_dir)
	. = ..()
	if(. || !fortified_dir || !istype(mover, /obj/projectile))
		return
	var/obj/projectile/P = mover
	if(P.starting && get_dist(P.starting, src) <= 1)
		return TRUE // shot from right behind the slit
	return prob(FORTIFICATION_FAR_PASS)

// ---- cave-ins ---------------------------------------------------------------------

/// TRUE when no wall or rock stands within span tiles of T.
/proc/cave_in_unsupported(turf/T, span = CAVE_IN_SPAN)
	for(var/turf/near in range(span, T))
		if(isclosedturf(near))
			return FALSE
	return TRUE

/// Brings the ceiling down on a freshly mined tile when nothing holds it up.
/proc/check_cave_in(turf/T)
	if(!isopenturf(T) || !GLOB.surface_z || T.z >= GLOB.surface_z)
		return
	var/turf/above = SSmapping.get_turf_above(T)
	if(!above || isopenspace(above) || !cave_in_unsupported(T))
		return
	T.visible_message(span_warning("The ceiling groans and dust trickles down!"))
	playsound(T, 'sound/effects/explosioncreak1.ogg', 60, TRUE)
	new /obj/effect/temp_visual/dust_trickle(T, CAVE_IN_WARNING)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(cave_in), T), CAVE_IN_WARNING)

/// Drops rock on T and on some open tiles around it.
/proc/cave_in(turf/center)
	if(!isopenturf(center) || !cave_in_unsupported(center))
		return
	var/list/falling = list(center)
	for(var/turf/open/T in orange(1, center))
		if(!isopenspace(T) && !islava(T) && prob(50))
			falling += T
	playsound(center, 'sound/effects/break_stone.ogg', 80, TRUE)
	for(var/turf/T as anything in falling)
		new /obj/effect/temp_visual/rockfall(T)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(cave_in_land), falling), CAVE_IN_FALL)

/// The falling rock of cave_in() lands on these tiles.
/proc/cave_in_land(list/falling)
	for(var/turf/T as anything in falling)
		if(!isopenturf(T))
			continue
		for(var/mob/living/L in T)
			L.apply_damage(CAVE_IN_DAMAGE, BRUTE, BODY_ZONE_HEAD, L.run_armor_check(BODY_ZONE_HEAD, BLUNT))
			L.Knockdown(3 SECONDS)
			to_chat(L, span_userdanger("The ceiling caves in on you!"))
			var/list/escape = list()
			for(var/turf/open/out in orange(1, T))
				if(!(out in falling) && !out.is_blocked_turf() && !isopenspace(out))
					escape += out
			if(escape.len)
				L.forceMove(pick(escape))
		T.PlaceOnTop(/turf/closed/mineral/stone)

/// Called by /turf/closed/mineral/gets_drilled() before the rock is removed:
/// marks the first dig on the deepest level and checks the ceiling afterwards.
/turf/closed/mineral/proc/deep_dig_effects(mob/user)
	var/turf/here = src
	if(!GLOB.deep_breach_turf && GLOB.bottom_cave_z && z == GLOB.bottom_cave_z && (user in GLOB.dwarf_list))
		GLOB.deep_breach_turf = here
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(check_cave_in), here), 2)

// ---- forgotten beasts ---------------------------------------------------------------

/mob/living/simple_animal/hostile/cave_dragon/forgotten
	desc = "A vast thing from the deepest caverns, older than any fortress."
	icon = 'dwarfs/icons/mob/megabeasts.dmi'
	icon_state = "forgotten_spider"
	icon_dead = "forgotten_spider_dead"
	base_pixel_x = -56
	pixel_x = -56
	see_in_dark = 8
	robust_searching = TRUE
	stat_attack = HARD_CRIT
	/// Its body: "spider", "blob" or "brute". Picked at random when not set.
	var/body_plan

/mob/living/simple_animal/hostile/cave_dragon/forgotten/Initialize(mapload)
	. = ..()
	var/static/list/first = list("Ur", "Thog", "Mal", "Khor", "Zin", "Ash", "Dral", "Ves", "Gor", "Nul")
	var/static/list/second = list("ak", "oth", "ul", "esh", "orm", "ith", "ung", "ax", "em", "orn")
	name = "[pick(first)][pick(second)] the Forgotten Beast"
	real_name = name
	set_body_plan(body_plan || pick("spider", "blob", "brute"))

/// Gives the beast one of its bodies: the picture and what a dwarf sees.
/mob/living/simple_animal/hostile/cave_dragon/forgotten/proc/set_body_plan(plan)
	body_plan = plan
	icon_living = "forgotten_[plan]"
	icon_dead = "forgotten_[plan]_dead"
	icon_state = stat == DEAD ? icon_dead : icon_living
	switch(plan)
		if("spider")
			desc = "A huge spider with a red stripe down its back. It is older than any fortress."
		if("blob")
			desc = "A huge one-eyed blob with a spiral shell and long feelers. It is older than any fortress."
		if("brute")
			desc = "A huge eyeless brute with great horns. Its ribs are on the outside. It is older than any fortress."

/datum/round_event_control/forgotten_beast
	name = "Forgotten Beast"
	typepath = /datum/round_event/forgotten_beast
	weight = 8
	max_occurrences = 2
	earliest_start = 40 MINUTES
	delay = CARAVAN_YEAR_MINUTES / 2 MINUTES
	min_players = 1

/datum/round_event_control/forgotten_beast/canSpawnEvent(players_amt, gamemode)
	. = ..()
	if(!.)
		return FALSE
	return GLOB.deep_breach_turf && GLOB.fortress.created_wealth >= FORGOTTEN_BEAST_MIN_WEALTH

/datum/round_event/forgotten_beast
	announceWhen = 1
	var/mob/living/simple_animal/hostile/cave_dragon/forgotten/beast

/datum/round_event/forgotten_beast/start()
	var/turf/breach = GLOB.deep_breach_turf
	if(!breach)
		came_to_nothing()
		return
	var/turf/lair = find_lair(breach)
	if(!lair)
		came_to_nothing()
		return
	beast = new(lair)
	if(GLOB.deep_breach_storey)
		beast.set_storey(GLOB.deep_breach_storey)
	// It makes for the breach that woke it when it has no prey.
	beast.AddComponent(/datum/component/siege_march, breach, GLOB.deep_breach_storey)
	announce_to_ghosts(beast)
	GLOB.fortress.add_chronicle("[beast.name] woke in the deep caverns.")
	ps13_notify_fortress_members("megabeast", "[beast.name] woke in the deep caverns!")

/// An open, safe tile 20 to 40 tiles from the breach and well away from any living dwarf.
/datum/round_event/forgotten_beast/proc/find_lair(turf/breach)
	for(var/attempt in 1 to 60)
		var/turf/T = locate(clamp(breach.x + rand(-40, 40), 1, world.maxx), clamp(breach.y + rand(-40, 40), 1, world.maxy), breach.z)
		if(get_dist(T, breach) < 20)
			continue
		if(GLOB.deep_breach_storey)
			if(!storey_walkable(T, GLOB.deep_breach_storey))
				continue
		else if(!isopenturf(T) || islava(T) || isopenspace(T) || T.is_blocked_turf())
			continue
		var/near_dwarf = FALSE
		for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
			if(H.stat != DEAD && H.z == T.z && get_dist(H, T) < 15)
				near_dwarf = TRUE
				break
		if(!near_dwarf)
			return T
	return null

/datum/round_event/forgotten_beast/announce(fake)
	if(!beast)
		return
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat != DEAD)
			to_chat(H, span_userdanger("The ground shudders. In the deepest caverns, [beast.name] has woken."))

// ---- cave-ins on rock storeys (dwarfs/code/modules/storeys) -------------------------

/// TRUE when no undug rock or wall of storey stands within span tiles of T.
/proc/storey_cave_in_unsupported(turf/T, storey, span = CAVE_IN_SPAN)
	for(var/turf/near in range(span, T))
		if(!storey_dug(near, storey) || storey_wall_at(near, storey))
			return FALSE
	return TRUE

/// Brings the rock down on a freshly dug cell of a rock storey when nothing holds it up.
/proc/storey_check_cave_in(turf/T, storey)
	if(!STOREY_IS_ROCK(storey) || !storey_dug(T, storey) || !storey_cave_in_unsupported(T, storey))
		return
	for(var/mob/living/L in range(DEFAULT_MESSAGE_RANGE, T))
		if(same_storey(L, storey_piece_at(T, storey, /obj/structure/storey/dug)))
			to_chat(L, span_warning("The ceiling groans and dust trickles down!"))
	playsound(T, 'sound/effects/explosioncreak1.ogg', 60, TRUE)
	var/obj/effect/temp_visual/dust_trickle/dust = new(T, CAVE_IN_WARNING)
	dust.set_storey(storey)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(storey_cave_in), T, storey), CAVE_IN_WARNING)

/// Fills the cell of storey at center, and some dug cells around it, with rock again.
/proc/storey_cave_in(turf/center, storey)
	if(!STOREY_IS_ROCK(storey))
		return
	var/obj/structure/storey/dug/center_dug = storey_piece_at(center, storey, /obj/structure/storey/dug)
	if(!center_dug || center_dug.open || center_dug.fluid || storey_piece_at(center, storey, /obj/structure/storey/stairs) || storey_piece_at(center, storey, /obj/structure/storey/ladder) || !storey_cave_in_unsupported(center, storey))
		return
	var/list/falling = list(center)
	for(var/turf/T in orange(1, center))
		var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
		if(D && !D.open && !D.fluid && !storey_piece_at(T, storey, /obj/structure/storey/stairs) && !storey_piece_at(T, storey, /obj/structure/storey/ladder) && prob(50))
			falling += T
	playsound(center, 'sound/effects/break_stone.ogg', 80, TRUE)
	for(var/turf/T as anything in falling)
		storey_new(/obj/effect/temp_visual/rockfall, T, storey)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(storey_cave_in_land), falling, storey), CAVE_IN_FALL)

/// The falling rock of storey_cave_in() lands on these cells.
/proc/storey_cave_in_land(list/falling, storey)
	if(!STOREY_IS_ROCK(storey) || !islist(falling))
		return
	for(var/turf/T as anything in falling)
		if(!isturf(T))
			continue
		var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
		if(!D || D.open || D.fluid || storey_piece_at(T, storey, /obj/structure/storey/stairs) || storey_piece_at(T, storey, /obj/structure/storey/ladder))
			continue
		var/list/escape = list()
		for(var/turf/out in orange(1, T))
			if(!(out in falling) && storey_walkable(out, storey) && !storey_piece_at(out, storey, /obj/structure/storey/stairs) && !storey_piece_at(out, storey, /obj/structure/storey/ladder) && !storey_open_below(out, storey))
				escape += out
		for(var/atom/movable/AM as anything in T.contents.Copy())
			if(QDELETED(AM) || AM.loc != T || AM.storey != storey || AM.anchored || istype(AM, /obj/structure/storey))
				continue
			if(isliving(AM))
				var/mob/living/L = AM
				L.apply_damage(CAVE_IN_DAMAGE, BRUTE, BODY_ZONE_HEAD, L.run_armor_check(BODY_ZONE_HEAD, BLUNT))
				L.Knockdown(3 SECONDS)
				to_chat(L, span_userdanger("The ceiling caves in on you!"))
				if(QDELETED(AM) || AM.loc != T || AM.storey != storey)
					continue
			if(length(escape))
				AM.forceMove(pick(escape))
		var/list/pieces = storey_pieces_on(T, storey)
		for(var/obj/structure/storey/P as anything in pieces?.Copy())
			if(P.storey != storey || istype(P, /obj/structure/storey/stairs) || istype(P, /obj/structure/storey/ladder))
				continue
			// Avoid Destroy() calling storey_fall_all() and dropping survivors across storeys.
			P.floor = FALSE
			qdel(P)

#undef CAVE_IN_SPAN
#undef CAVE_IN_WARNING
#undef CAVE_IN_FALL
#undef CAVE_IN_DAMAGE
#undef FORTIFICATION_FAR_PASS
#undef FORTIFICATION_CARVE_TIME
#undef FORGOTTEN_BEAST_MIN_WEALTH

/*
 * Storeys over the surface: hills and peaks that rise above the surface tile.
 *
 * A level's "Sky Storeys" trait names one surface generator per storey, storey 1 first
 * (SSmapping.run_storey_generation). In storey mode a hill's rock at that height is a floor
 * with a natural wall on it, a hilltop is a floor of bare rock or grass, and open sky is
 * nothing. Natural stone stairs climb the hillsides from the storey below onto the hilltops.
 * People there keep the surface's daylight and weather; rock storeys get neither.
 */

/// Lays storey's cell at T for a hill: rock inside the hill (a floor and a natural wall), else its top (bare rock or grass).
/proc/storey_place_sky_cell(turf/T, storey, inside, bare)
	var/obj/structure/storey/floor/F = new(T, storey)
	if(!(F.flags_1 & INITIALIZED_1))
		F.storey = storey
	var/turf/ground = (inside || bare) ? /turf/open/floor/rock : /turf/open/floor/dirt/grass
	F.icon = initial(ground.icon)
	F.icon_state = initial(ground.icon_state)
	F.name = initial(ground.name)
	if(!inside)
		return F
	var/obj/structure/storey/wall/W = new(T, storey)
	if(!(W.flags_1 & INITIALIZED_1))
		W.storey = storey
	W.natural = TRUE
	var/turf/rock = /turf/closed/rock_dormant
	W.icon = initial(rock.icon)
	W.icon_state = initial(rock.icon_state)
	W.name = initial(rock.name)
	return F

/// TRUE when T is open grass on storey (a hilltop a tree may grow on).
/proc/storey_sky_grass(turf/T, storey)
	var/obj/structure/storey/floor/F = storey_piece_at(T, storey, /obj/structure/storey/floor)
	if(!F || storey_wall_at(T, storey) || storey_locate_at(/obj/structure/plant, T, storey))
		return FALSE
	var/turf/grass = /turf/open/floor/dirt/grass
	return F.icon_state == initial(grass.icon_state)

/// Natural stone stairs up the hillsides onto this storey's hilltops, a few per hill edge.
/datum/map_generator/surface/proc/storey_place_slopes(datum/mapgen_column/column)
	var/list/placed = list()
	var/list/dirs = list(NORTH, SOUTH, EAST, WEST)
	for(var/y in 2 to world.maxy - 1)
		for(var/x in 2 to world.maxx - 1)
			var/i = MAPGEN_INDEX_OF(x, y)
			if(column.elevation[i] != height_above - 1 || column.water[i] || !prob(10))
				continue
			for(var/dir in shuffle(dirs.Copy()))
				var/turf/T = locate(x, y, z)
				var/turf/top = get_step(T, dir)
				if(!top || column.elevation[MAPGEN_INDEX_OF(top.x, top.y)] != height_above)
					continue
				// Pieces are indexed only once atoms initialize, after generation: the elevation says
				// T is a hilltop floor on the storey below; on the surface check the turf itself.
				if(!(T.loc.type in allowed_areas) || (storey == 1 && T.is_blocked_turf()))
					break
				var/too_close = FALSE
				for(var/turf/other as anything in placed)
					if(abs(other.x - x) <= 5 && abs(other.y - y) <= 5)
						too_close = TRUE
						break
				if(too_close)
					break
				var/obj/structure/storey/stairs/S = new(T, storey, storey - 1)
				if(!(S.flags_1 & INITIALIZED_1))
					S.storey = storey
					S.from_storey = storey - 1
				S.setDir(dir)
				placed += T
				break

/// A pick on a natural wall over the surface: cuts the hill rock away. Returns TRUE when it did.
/proc/storey_cut_hill_rock(turf/T, storey, obj/item/I, mob/user)
	var/obj/structure/storey/wall/W = storey_wall_at(T, storey)
	if(!W?.natural)
		return FALSE
	if(!ISADVANCEDTOOLUSER(user))
		to_chat(user, span_warning("You don't have the dexterity to do this!"))
		return TRUE
	var/hardness_mod = 1 / max(I.hardness, 1)
	if(hardness_mod >= MAX_HARDNESS_QUOTIENT)
		playsound(T, pick('sound/effects/pickaxe_bounce1.ogg', 'sound/effects/pickaxe_bounce2.ogg'), 40, TRUE)
		to_chat(user, span_warning("\The [I] is too soft to mine this rock."))
		return TRUE
	var/site_key = coop_mining_site_key(T, storey, "hill_rock")
	if(coop_mining_user_busy(user, site_key))
		return TRUE
	to_chat(user, span_notice("You start picking the rock..."))
	var/datum/callback/hill_check = CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(coop_check_hill_rock), T, storey, W, user)
	var/datum/coop_mining_crew/crew = I.use_coop_mining_tool(T, user, 3 SECONDS * hardness_mod, site_key, volume = 50, extra_checks = hill_check, used_skill = /datum/skill/mining)
	if(!crew || QDELETED(W) || QDELETED(user) || user.storey != storey || !user.Adjacent(T))
		return TRUE
	qdel(W)
	if(prob(40))
		for(var/i in 1 to rand(1, 4))
			storey_new(/obj/item/stack/ore/stone/stone, T, storey)
	crew.award_experience(/datum/skill/mining, 0.8)
	crew.notify_helpers(span_notice("Together you finish cutting into the rock."))
	raise_dust(T, storey, "dig_dust")
	playsound(T, 'sound/effects/break_stone.ogg', 50, TRUE)
	return TRUE

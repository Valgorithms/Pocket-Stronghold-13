// Sparse world saving, in the style of Civ13's sparse levels.
//
// The caves and surface are generated from a seed, so a level doesn't need
// saving in full: the same seed rebuilds it. Only cells changed since
// generation are saved (dug, built, dropped, planted or picked up), plus tame
// and fortress animals. On boot the levels are generated from the saved seed
// and the saved cells are put back over them.
//
// Files (data/world_save/current/):
//   meta.json      format, map, size, seed, levels, cell counts
//   z<N>.json      cells: {"x,y": {turf, contents}}
//   animals.json   animals worth keeping, with their place
//   complete.txt   written last; a save without it is not loaded
//
//   dwarves.json   every dwarf, worn and held items included (fortress_save.dm)
//   adventure.json the party of an adventure (adventure_state.dm)
//   fortress.json  GLOB.fortress: wealth, title, chronicle, orders, positions
//
// Off unless PERSISTENT_WORLD is set in game_options.txt.

#define WORLD_SAVE_FORMAT 1
#define WORLD_SAVE_ROOT "data/world_save/"
#define WORLD_SAVE_CURRENT "data/world_save/current/"
#define WORLD_SAVE_PENDING "data/world_save/pending/"

GLOBAL_VAR_INIT(world_save_tracking, FALSE)
GLOBAL_LIST_INIT(world_save_dirty, alist())
GLOBAL_VAR(world_seed)

/atom/movable
	/// TRUE for things the world save stores and tracks moving: objects,
	/// but not effects or projectiles.
	var/world_save_tracked = FALSE

/obj
	world_save_tracked = TRUE

/obj/effect
	world_save_tracked = FALSE

/obj/projectile
	world_save_tracked = FALSE

/// The seed the levels are generated from. Read from the save when there is
/// one, so the same caves come back; otherwise picked now.
/proc/world_seed()
	if(isnull(GLOB.world_seed))
		var/list/meta = world_save_read_meta(WORLD_SAVE_CURRENT)
		var/datum/embark_site/site = embark_site()
		if(CONFIG_GET(flag/persistent_world) && meta && world_save_meta_fits(meta) && (!site.seed || meta["seed"] == site.seed))
			GLOB.world_seed = meta["seed"]
		else
			GLOB.world_seed = site.seed || rand(1, 999999)
	return GLOB.world_seed

/// The meta file of the save in folder, or null when it is absent or not
/// marked complete.
/proc/world_save_read_meta(folder)
	if(!fexists("[folder]complete.txt") || !fexists("[folder]meta.json"))
		return null
	var/list/meta
	try
		meta = json_decode(file2text("[folder]meta.json"))
	catch
		return null
	if(!islist(meta) || meta["format"] != WORLD_SAVE_FORMAT)
		return null
	return meta

/// TRUE when a save's meta matches the map loaded now.
/proc/world_save_meta_fits(list/meta)
	return meta["map"] == SSmapping.config?.map_name && meta["maxx"] == world.maxx && meta["maxy"] == world.maxy && meta["mapgen"] == MAPGEN_VERSION && meta["site"] == embark_site().signature()

SUBSYSTEM_DEF(world_save)
	name = "World Save"
	init_order = INIT_ORDER_WORLD_SAVE
	wait = 30 MINUTES
	flags = SS_BACKGROUND | SS_KEEP_TIMING
	runlevels = RUNLEVEL_GAME | RUNLEVEL_POSTGAME

	/// Cells restored at boot.
	var/loaded_cells = 0
	/// Animals restored at boot.
	var/loaded_animals = 0
	/// Crops and seeds of old heaps left out at boot.
	var/cleared_crops = 0
	/// Dwarves restored at boot.
	var/loaded_dwarves = 0
	/// Set by the wipe verb: nothing more is saved this round.
	var/wiped = FALSE
	/// TRUE while a save runs.
	var/saving = FALSE
	var/last_report = "off"

	/// Vars never saved: positions, appearance internals, references and
	/// flags that would break the restored atom, such as that somebody is at work on it.
	var/static/list/skipped_vars = alist(
		"type" = TRUE, "parent_type" = TRUE, "vars" = TRUE, "verbs" = TRUE,
		"loc" = TRUE, "locs" = TRUE, "x" = TRUE, "y" = TRUE, "z" = TRUE,
		"contents" = TRUE, "overlays" = TRUE, "underlays" = TRUE, "vis_contents" = TRUE, "vis_locs" = TRUE,
		"appearance" = TRUE, "transform" = TRUE, "filters" = TRUE, "tag" = TRUE, "gc_destroyed" = TRUE,
		"datum_flags" = TRUE, "flags_1" = TRUE, "opacity" = TRUE, "light_on" = TRUE, "smoothing_junction" = TRUE,
		"materials" = TRUE, "reagents" = TRUE, "busy" = TRUE, "key" = TRUE, "ckey" = TRUE, "client" = TRUE, "move_stacks" = TRUE,
		"render_target" = TRUE, "render_source" = TRUE, "world_save_tracked" = TRUE, "storey_base_invisibility" = TRUE, "storey_pending" = TRUE)

/datum/controller/subsystem/world_save/Initialize(start_timeofday)
	// A Fortress Mode fortress takes its home civilization and, when new, its
	// first wagon once the round starts (after any save is loaded).
	SSticker.OnRoundstart(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(fortress_round_started)))
	if(!CONFIG_GET(flag/persistent_world))
		last_report = "off (PERSISTENT_WORLD not set)"
		return ..()
	load_world()
	GLOB.world_save_tracking = TRUE
	return ..()

/datum/controller/subsystem/world_save/stat_entry(msg)
	msg = last_report
	return ..()

/datum/controller/subsystem/world_save/fire(resumed)
	if(GLOB.world_save_tracking)
		save_world("autosave")

/// The levels this saves: every fortress level (caves, surface and sky).
/datum/controller/subsystem/world_save/proc/saved_levels()
	return SSmapping.levels_by_trait(ZTRAIT_FORTRESS)

// ---- Saving ----

/// TRUE when movable A is stored with its cell.
/datum/controller/subsystem/world_save/proc/saveable(atom/movable/A)
	if(istype(A, /obj/structure/storey))
		return !QDELETED(A) // storey pieces are abstract but are the storey's ground
	return isobj(A) && A.world_save_tracked && A.invisibility < INVISIBILITY_ABSTRACT && !QDELETED(A)

/// TRUE for var names that hold world.time stamps, which mean nothing in the
/// next round (world.time starts over), so they are never saved.
/datum/controller/subsystem/world_save/proc/time_stamp_var(name)
	var/static/list/stamp_cache = alist()
	var/cached = stamp_cache[name]
	if(!isnull(cached))
		return cached
	var/res = !!(findtext(name, "time") || findtext(name, "cooldown") || copytext(name, 1, 6) == "last_" || copytext(name, 1, 6) == "next_" || copytext(name, -3) == "_cd")
	stamp_cache[name] = res
	return res

/// The plain vars of A that differ from its type's defaults.
/datum/controller/subsystem/world_save/proc/save_vars(atom/A)
	var/list/saved = list()
	for(var/name in A.vars)
		if(skipped_vars[name])
			continue
		var/value = A.vars[name]
		if(value == initial(A.vars[name]))
			continue
		if(!issaved(A.vars[name]) || time_stamp_var(name))
			continue
		if(isnum(value))
			if(value != value || value > 1e30 || value < -1e30)
				continue
		else if(name == "icon" && !istext(value) && !isnull(value))
			// Icons are kept by name (storey pieces wear the look of the turf they stand for).
			// One coloured by materials while running has no name: load_vars() makes it again.
			if("[value]" == "")
				continue
			value = "icon:[value]"
		else if(!istext(value) && !ispath(value) && !isnull(value))
			continue
		saved[name] = value
	return saved

/// What a save has to keep of this besides its plain vars: a list of numbers, text, type paths and
/// lists of those, or null. save_vars() leaves out every list and reference, so whatever is tied
/// to others, or remembers a list, says here what to keep and takes it back in world_save_extra_loaded().
/atom/proc/world_save_extra()
	return null

/// Takes back what world_save_extra() gave, with type paths as text. The saved vars and contents are
/// in place by then.
/atom/proc/world_save_extra_loaded(list/extra)
	return

/// What the grade and material gave a graded thing beyond its plain vars, or null.
/obj/proc/world_save_stats()
	if(!(obj_flags & (USES_GRADES|IGNORES_GRADES)))
		return null
	. = list()
	if(istype(armor))
		.["armor"] = list(armor.sharp, armor.pierce, armor.blunt, armor.fire, armor.acid, armor.magic, armor.wound)
	if(length(grade_parts))
		.["parts"] = grade_parts

/obj/item/world_save_stats()
	. = ..()
	if(!.)
		return
	.["speed"] = melee_cd
	if(istype(armor_penetration))
		.["penetration"] = list(armor_penetration.sharp, armor_penetration.pierce, armor_penetration.blunt, armor_penetration.fire, armor_penetration.acid, armor_penetration.magic)

/// Takes back what world_save_stats() gave.
/obj/proc/world_save_stats_loaded(list/stats)
	var/list/ratings = stats["armor"]
	if(length(ratings) == 7)
		armor = getArmor(arglist(ratings))
	if(length(stats["parts"]))
		grade_parts = stats["parts"]

/obj/item/world_save_stats_loaded(list/stats)
	. = ..()
	if(isnum(stats["speed"]))
		melee_cd = stats["speed"]
	var/list/ratings = stats["penetration"]
	if(length(ratings) == 6)
		armor_penetration = getArmorPen(arglist(ratings))

/// A tame animal keeps whose side it is on.
/mob/living/simple_animal/world_save_extra()
	. = ..()
	if(tame)
		. = list("faction" = SSworld_save.plain_faction(src))

/mob/living/simple_animal/world_save_extra_loaded(list/extra)
	. = ..()
	if(length(extra["faction"]))
		faction = extra["faction"]

/// The factions of L that mean something in another round: one's own faction is named after a reference.
/datum/controller/subsystem/world_save/proc/plain_faction(mob/living/L)
	. = list()
	for(var/name in L.faction)
		if(istext(name) && copytext(name, 1, 2) != "\[")
			. += name

/// The entries of a reagent's data that can be stored (the tastes of food, a blood type), or null.
/datum/controller/subsystem/world_save/proc/plain_data(list/data)
	if(!islist(data))
		return null
	var/list/kept = list()
	for(var/key in data)
		if(!istext(key))
			continue
		var/value = data[key]
		if(isnum(value) || istext(value))
			kept[key] = value
	return length(kept) ? kept : null

/// A storable record of A: type, changed vars, materials, reagents, what world_save_extra() and
/// world_save_stats() give, and contents.
/datum/controller/subsystem/world_save/proc/save_atom(atom/A)
	var/list/record = list("t" = A.type)
	var/list/saved_vars = save_vars(A)
	if(length(saved_vars))
		record["v"] = saved_vars
	if(A.materials)
		record["m"] = A.materials
	if(A.reagents && length(A.reagents.reagent_list))
		var/list/reagents = list()
		var/list/reagent_data = list()
		for(var/datum/reagent/R as anything in A.reagents.reagent_list)
			reagents["[R.type]"] = R.volume
			var/list/data = plain_data(R.data)
			if(data)
				reagent_data["[R.type]"] = data
		record["r"] = reagents
		if(length(reagent_data))
			record["rd"] = reagent_data
	var/obj/O = A
	var/list/stats = istype(O) ? O.world_save_stats() : null
	if(stats)
		record["s"] = stats
	var/list/extra = A.world_save_extra()
	if(length(extra))
		record["e"] = extra
	var/list/inside = list()
	for(var/atom/movable/inner as anything in A.contents)
		if(saveable(inner))
			inside += list(save_atom(inner))
	if(length(inside))
		record["c"] = inside
	return record

/// TRUE when animal A is worth keeping: alive, nobody playing it, and tame, a pet or
/// inside the fortress.
/datum/controller/subsystem/world_save/proc/keep_animal(mob/living/simple_animal/A)
	if(A.stat == DEAD || A.ckey || QDELETED(A) || A.adventure_foe || A.party_animal) // a party keeps its own (adventure_animals.dm)
		return FALSE
	if(istype(A.loc, /obj/structure/cage_trap))
		return FALSE // kept with the cage
	var/turf/T = get_turf(A)
	if(!T || !(T.z in saved_levels()))
		return FALSE
	return A.tame || istype(A, /mob/living/simple_animal/pet) || istype(T.loc, /area/fortress)

/// Writes the changed cells of every saved level, then swaps the new save in.
/// Returns the number of cells written, or -1 when it didn't save.
/datum/controller/subsystem/world_save/proc/save_world(reason)
	if(wiped || saving || !CONFIG_GET(flag/persistent_world))
		return -1
	saving = TRUE
	var/started = REALTIMEOFDAY
	var/written = 0
	var/animals_count = 0
	var/dwarves = 0
	try
		GLOB.adventure?.den?.put_down()
		fdel(WORLD_SAVE_PENDING)
		var/list/levels = saved_levels()
		var/list/cells_by_z = list()
		for(var/z in levels)
			cells_by_z["[z]"] = list()
		for(var/turf/T as anything in GLOB.world_save_dirty)
			if(QDELETED(T) || !("[T.z]" in cells_by_z))
				continue
			var/list/cell = list("turf" = save_atom_turf(T))
			var/list/inside = list()
			for(var/atom/movable/A as anything in T.contents)
				if(saveable(A))
					inside += list(save_atom(A))
			if(length(inside))
				cell["contents"] = inside
			var/list/cells = cells_by_z["[T.z]"]
			cells["[T.x],[T.y]"] = cell
			written++
			CHECK_TICK
		var/list/counts = list()
		for(var/z in levels)
			var/list/cells = cells_by_z["[z]"]
			counts["[z]"] = length(cells)
			text2file(json_encode(list("z" = z, "cells" = cells)), "[WORLD_SAVE_PENDING]z[z].json")
		var/list/animals = list()
		for(var/mob/living/simple_animal/A in GLOB.mob_living_list)
			if(keep_animal(A))
				var/list/record = save_atom(A)
				record["x"] = A.x
				record["y"] = A.y
				record["z"] = A.z
				animals += list(record)
		animals_count = length(animals)
		text2file(json_encode(animals), "[WORLD_SAVE_PENDING]animals.json")
		dwarves = save_dwarves(WORLD_SAVE_PENDING)
		save_fortress(WORLD_SAVE_PENDING)
		var/list/meta = list(
			"format" = WORLD_SAVE_FORMAT,
			"map" = SSmapping.config.map_name,
			"maxx" = world.maxx,
			"maxy" = world.maxy,
			"mapgen" = MAPGEN_VERSION,
			"site" = embark_site().signature(),
			"seed" = world_seed(),
			"levels" = levels,
			"cells" = counts,
			"animals" = animals_count,
			"dwarves" = dwarves,
			"reason" = reason,
			"round_id" = GLOB.round_id,
			"saved_at" = time_stamp("YYYY-MM-DD hh:mm:ss"))
		text2file(json_encode(meta), "[WORLD_SAVE_PENDING]meta.json")
		text2file("[time_stamp("YYYY-MM-DD hh:mm:ss")]", "[WORLD_SAVE_PENDING]complete.txt")
		if(!fexists("[WORLD_SAVE_PENDING]complete.txt"))
			log_world("ERROR: World save failed to write [WORLD_SAVE_PENDING]complete.txt.")
			saving = FALSE
			return -1
		fdel(WORLD_SAVE_CURRENT)
		fcopy(WORLD_SAVE_PENDING, WORLD_SAVE_CURRENT)
		if(!fexists("[WORLD_SAVE_CURRENT]complete.txt"))
			log_world("ERROR: World save failed to copy pending save to [WORLD_SAVE_CURRENT]; keeping pending copy.")
			saving = FALSE
			return -1
		fdel(WORLD_SAVE_PENDING)
	catch(var/exception/e)
		saving = FALSE
		stack_trace("World save failed ([reason]): [e.name] ([e.file]:[e.line])")
		return -1
	saving = FALSE
	last_report = "saved [written] cell\s, [animals_count] animal\s, [dwarves] dwarf\s ([reason], [round((REALTIMEOFDAY - started) / 10, 0.1)] s)"
	log_world("World save: [last_report]")
	return written

/// A storable record of turf T: its type, changed vars and materials. Turf
/// contents are stored with the cell, not here. "b" and "bm" are the turfs it was
/// laid over and their materials, when that isn't what its type stands on anyway.
/datum/controller/subsystem/world_save/proc/save_atom_turf(turf/T)
	var/lazy_skipped = storey_lazy_prepare_save(T)
	var/list/record = list("t" = T.type)
	if(lazy_skipped)
		record["ls"] = lazy_skipped
	var/list/saved_vars = save_vars(T)
	saved_vars?.Remove("baseturfs", "baseturf_materials") // kept as "b" and "bm" below
	if(length(saved_vars))
		record["v"] = saved_vars
	if(T.materials)
		record["m"] = T.materials
	if(islist(T.baseturfs))
		record["b"] = T.baseturfs
		record["bm"] = T.baseturf_materials
	else
		var/usual_base = initial(T.baseturfs)
		if(!usual_base || ispath(usual_base, /turf/baseturf_bottom) || ispath(usual_base, /turf/baseturf_skipover))
			usual_base = /turf/open/openspace // as assemble_baseturfs() does
		if(T.baseturfs != usual_base)
			record["b"] = list(T.baseturfs)
			record["bm"] = list(T.baseturf_materials)
	return record

// ---- Loading ----

/// The icon file some atom type uses whose name is name, or null. Looked up once per name.
/proc/icon_named(name)
	var/static/list/icons_by_name
	if(!icons_by_name)
		icons_by_name = alist()
		for(var/atom/type as anything in typesof(/atom))
			var/found = initial(type.icon)
			if(found && !icons_by_name["[found]"])
				icons_by_name["[found]"] = found
	return icons_by_name[name]

/// value as saved, with type paths turned back from text.
/datum/controller/subsystem/world_save/proc/load_value(value)
	if(istext(value) && copytext(value, 1, 6) == "icon:")
		return icon_named(copytext(value, 6))
	if(istext(value) && copytext(value, 1, 2) == "/")
		var/path = text2path(value)
		if(path)
			return path
	if(islist(value))
		var/list/out = list()
		for(var/key in value)
			var/loaded_key = load_value(key)
			if(!isnum(key) && !isnull(value[key]))
				out[loaded_key] = load_value(value[key])
			else
				out += loaded_key
		return out
	return value

/// Called on a thing or turf the world save has just put back, once its saved vars are set (and,
/// for a thing, its storey and contents). Saves never hold opacity, which is only ever set through
/// set_opacity(): whatever opens and closes works out here what it blocks of the sight from how
/// it stood, so saves written before this existed come back right as well.
/atom/proc/world_save_loaded()
	return

/// Sets the saved vars of record on A.
/datum/controller/subsystem/world_save/proc/load_vars(atom/A, list/record)
	if(record["m"])
		A.apply_material(load_value(record["m"]))
	var/list/saved_vars = record["v"]
	var/obj/O = A
	if(istype(O) && !record["s"] && isnum(saved_vars?["obj_flags"]) && (saved_vars["obj_flags"] & USES_GRADES))
		// From saves before these were kept: work out again what the grade and material give.
		O.update_stats(isnum(saved_vars["grade"]) ? saved_vars["grade"] : O.grade)
	for(var/name in saved_vars)
		if(!(name in A.vars) || skipped_vars[name])
			continue
		if(name == "icon" && saved_vars[name] == "icon:") // a nameless one, from saves before this was left out
			continue
		A.vars[name] = load_value(saved_vars[name])
	if(istype(O) && record["s"])
		O.world_save_stats_loaded(load_value(record["s"]))
	var/list/reagents = record["r"]
	var/list/reagent_data = record["rd"]
	if(A.reagents && length(reagents))
		A.reagents.clear_reagents()
		for(var/reagent in reagents)
			var/reagent_type = text2path(reagent)
			if(reagent_type)
				A.reagents.add_reagent(reagent_type, reagents[reagent], reagent_data?[reagent])

/// Makes the atom in record inside or on where, with its contents. Returns it.
/datum/controller/subsystem/world_save/proc/load_atom(list/record, atom/where)
	var/path = text2path("[record["t"]]")
	if(!ispath(path, /atom/movable))
		return null
	var/atom/movable/A = new path(where)
	// Some things fill themselves on creation (closets, kits); the save
	// already holds what was inside.
	for(var/atom/movable/inner as anything in A.contents)
		if(saveable(inner))
			qdel(inner)
	var/obj/structure/storey/piece = A
	if(istype(piece))
		piece.storey_index_remove()
	load_vars(A, record)
	if(istype(piece))
		piece.storey_index_add()
	if(A.storey)
		// Saved invisibility is the storey's; start again from the type's own.
		A.invisibility = initial(A.invisibility)
		A.storey_base_invisibility = null
		A.storey_visibility_update()
	if(istype(piece))
		piece.storey_loaded()
	for(var/list/inner in record["c"])
		load_atom(inner, A)
	if(islist(record["e"]))
		A.world_save_extra_loaded(record["e"])
	A.world_save_loaded()
	A.update_appearance()
	return A

/// The layers saved under a turf, one entry each: a layer's materials may be null or a list. Null if none were saved.
/datum/controller/subsystem/world_save/proc/load_turf_layers(list/saved)
	if(!length(saved))
		return null
	. = list()
	for(var/i in 1 to length(saved))
		. += list(load_value(saved[i]))

/// TRUE when record is a loose crop or seeds from a heap that the fortress has no use for: dwarves once picked
/// without end, and tens of thousands lay about. Those in crates and the first few of each kind on a cell always
/// stay. heaped counts them for the cell.
/datum/controller/subsystem/world_save/proc/heap_leftover(list/record, list/heaped)
	var/name = "[record["t"]]"
	if(isnull(heaped[name]))
		heaped[name] = ispath(text2path(name), /obj/item/growable) ? 0 : -INFINITY
	var/count = ++heaped[name]
	if(count <= CROP_HEAP_FEW)
		return FALSE
	return count > CROP_HEAP || record["v"]?["rotten"] || GLOB.growables_kept[text2path(name)] >= SEED_LIMIT

/// Puts one saved cell back at T: clears what generation placed there,
/// changes the turf and makes its contents.
/datum/controller/subsystem/world_save/proc/load_cell(turf/T, list/cell)
	var/list/turf_record = cell["turf"]
	storey_lazy_prepare_load(T, turf_record?["ls"] || 0)
	for(var/atom/movable/A as anything in T.contents)
		if(isobj(A))
			qdel(A)
		else if(isliving(A))
			var/mob/living/L = A
			if(!L.ckey)
				qdel(L)
	var/turf_path = text2path("[turf_record["t"]]")
	if(ispath(turf_path, /turf))
		var/materials = turf_record["m"] ? load_value(turf_record["m"]) : null
		var/list/bases = load_turf_layers(turf_record["b"])
		var/list/base_materials = load_turf_layers(turf_record["bm"])
		// A layer whose type is gone from the game would shift the rest: use the turf's own base instead.
		var/unknown = length(bases) != length(base_materials)
		for(var/base in bases)
			if(!ispath(base, /turf))
				unknown = TRUE
		if(unknown)
			bases = null
			base_materials = null
		if(T.type != turf_path || bases)
			T = T.ChangeTurf(turf_path, bases, base_materials, NONE, materials)
		else if(materials)
			T.apply_material(materials)
		var/list/saved_vars = turf_record["v"]
		for(var/name in saved_vars)
			if((name in T.vars) && !skipped_vars[name] && !(name == "icon" && saved_vars[name] == "icon:"))
				T.vars[name] = load_value(saved_vars[name])
		T.world_save_loaded()
		T.update_appearance()
	var/list/contents = cell["contents"]
	var/list/heaped = length(contents) > CROP_HEAP_FEW ? alist() : null
	for(var/list/record in contents)
		if(heaped && heap_leftover(record, heaped))
			cleared_crops++
			continue
		load_atom(record, T)
	GLOB.world_save_dirty[T] = TRUE
	return T

/// Restores the current save over the freshly generated levels.
/datum/controller/subsystem/world_save/proc/load_world()
	var/list/meta = world_save_read_meta(WORLD_SAVE_CURRENT)
	var/folder = WORLD_SAVE_CURRENT
	if(!meta)
		// A save that stopped between deleting and copying left its copy in pending.
		meta = world_save_read_meta(WORLD_SAVE_PENDING)
		folder = WORLD_SAVE_PENDING
	if(!meta)
		last_report = "no save yet (seed [world_seed()])"
		return
	if(!world_save_meta_fits(meta) || meta["seed"] != world_seed())
		last_report = "save is for another map or seed; starting fresh (seed [world_seed()])"
		log_world("World save: [last_report]")
		return
	var/list/levels = saved_levels()
	for(var/z in meta["levels"])
		if(!(z in levels) || !fexists("[folder]z[z].json"))
			continue
		var/list/level
		try
			level = json_decode(file2text("[folder]z[z].json"))
		catch
			log_world("ERROR: World save: could not decode [folder]z[z].json; skipped.")
			continue
		var/list/cells = islist(level) ? level["cells"] : null
		if(!islist(cells))
			continue
		for(var/key in cells)
			var/list/xy = splittext(key, ",")
			var/turf/T = locate(text2num(xy[1]), text2num(xy[2]), z)
			if(T)
				load_cell(T, cells[key])
				loaded_cells++
			CHECK_TICK
	if(fexists("[folder]animals.json"))
		var/list/saved_animals
		try
			saved_animals = json_decode(file2text("[folder]animals.json"))
		catch
			log_world("ERROR: World save: could not decode [folder]animals.json; skipped.")
		if(islist(saved_animals))
			// The map and its generation put their own animals out again, and the save has them all.
			for(var/mob/living/simple_animal/A in GLOB.mob_living_list)
				if(keep_animal(A))
					qdel(A)
			for(var/list/record in saved_animals)
				var/turf/T = locate(record["x"], record["y"], record["z"])
				if(T && load_atom(record, T))
					loaded_animals++
	loaded_dwarves = load_dwarves(folder)
	load_fortress(folder)
	last_report = "loaded [loaded_cells] cell\s, [loaded_animals] animal\s, [loaded_dwarves] dwarf\s from [meta["saved_at"]] (seed [world_seed()])"
	log_world("World save: [last_report]")
	if(cleared_crops)
		log_world("World save: left out [cleared_crops] crops and seeds of heaps")

// ---- Admin verbs ----

/client/proc/world_save_now()
	set category = "Server"
	set name = "Save World Now"
	set desc = "Saves the changed cells of the caves and surface now."
	if(!check_rights(R_SERVER))
		return
	if(!CONFIG_GET(flag/persistent_world))
		to_chat(usr, span_warning("World saving is off. Set PERSISTENT_WORLD in game_options.txt to turn it on."))
		return
	var/written = SSworld_save.save_world("admin [key_name(usr)]")
	if(written < 0)
		to_chat(usr, span_warning("The world was not saved ([SSworld_save.wiped ? "the save was wiped this round" : "a save is already running"])."))
		return
	message_admins("[key_name_admin(usr)] saved the world: [SSworld_save.last_report].")
	log_admin("[key_name(usr)] saved the world: [SSworld_save.last_report].")

/client/proc/world_save_wipe()
	set category = "Server"
	set name = "Wipe World Save"
	set desc = "Deletes the world save. The next round generates new caves and surface."
	if(!check_rights(R_SERVER))
		return
	if(tgui_alert(usr, "Delete the world save? Everything dug and built is lost next round, and nothing more is saved this round.", "Wipe World Save", list("Wipe", "Cancel")) != "Wipe")
		return
	SSworld_save.wiped = TRUE
	fdel(WORLD_SAVE_ROOT)
	SSworld_save.last_report = "wiped by [key_name(usr)]"
	message_admins("[key_name_admin(usr)] wiped the world save.")
	log_admin("[key_name(usr)] wiped the world save.")

#undef WORLD_SAVE_FORMAT
#undef WORLD_SAVE_ROOT
#undef WORLD_SAVE_CURRENT
#undef WORLD_SAVE_PENDING

// Power from wind and water, after Dwarf Fortress.
//
// Windmills and water wheels give power. Screw pumps and millstones take it. Axles and gear assemblies carry it from tile
// to tile and from storey to storey, and take a little themselves. Whatever is joined together is one gear train: it
// turns while it is given at least as much as all of it takes, idle machines too, and else all of it stands still.
//
// Nothing is reckoned while nothing changes. A part that is built, taken away, turned round or let out of line asks to
// be fitted again (power_refit()), and SSmillworks finds out what it is joined to now. Wind and water only change
// what a train is given (SSmillworks.unsure). Of a turning train only the machines have something to do (power_work()).
//
// A train itself is never saved. Its parts are, and they find each other again after a load.
//
// The parts are in windmill.dm, water_wheel.dm, axles.dm and millstone.dm, and in liquids/screw_pump.dm.
// Art: tools/sprites/create_millwork.py.

/obj/structure
	/// TRUE for a part of a gear train.
	var/carries_power = FALSE
	/// TRUE when its shaft goes through the floor under it and over it.
	var/shaft_through_floor = FALSE
	var/tmp/datum/gear_train/train
	/// TRUE while its train turns.
	var/tmp/turning = FALSE
	/// The sides on which something is joined to it.
	var/tmp/shaft_ends = NONE

/// Call once it is made, and leave_power() when it goes.
/obj/structure/proc/join_power()
	RegisterSignal(src, list(COMSIG_MOVABLE_MOVED, COMSIG_MOVABLE_STOREY_CHANGED), PROC_REF(power_part_moved))
	power_refit()

/obj/structure/proc/leave_power()
	SSmillworks.changed -= src
	SSmillworks.workers -= src
	train?.lose(src)

/obj/structure/proc/power_part_moved(datum/source)
	SIGNAL_HANDLER
	power_refit()

/// Something about it changed that decides what it is joined to.
/obj/structure/proc/power_refit()
	if(carries_power && !QDELETED(src))
		SSmillworks.changed[src] = TRUE

/// What it gives now, and what it takes.
/obj/structure/proc/power_given()
	return 0

/obj/structure/proc/power_taken()
	return 0

/// TRUE when a shaft goes in or out on that side of it (a cardinal, UP or DOWN).
/obj/structure/proc/power_joins(way)
	return TRUE

/// Looks again at what decides how much it gives.
/obj/structure/proc/power_look()
	return

/// Its train started or stopped, or something else is joined to it now.
/obj/structure/proc/power_changed()
	update_appearance()
	power_wake()

/// A machine's work while it turns. Returns how long until the next, or 0 to rest until power_wake().
/obj/structure/proc/power_work()
	return 0

/// There may be work for it.
/obj/structure/proc/power_wake()
	if(turning && !SSmillworks.workers[src])
		SSmillworks.workers[src] = world.time + 1 SECONDS

/// What is joined to it on that side.
/obj/structure/proc/power_beside(way)
	. = list()
	if(!isturf(loc) || !power_joins(way))
		return
	var/up_or_down = way & (UP | DOWN)
	var/turf/T
	var/on_storey = storey
	if(!up_or_down)
		T = get_step(src, way)
	else if(!storey_map())
		T = way == UP ? SSmapping.get_turf_above(loc) : SSmapping.get_turf_below(loc)
	else
		T = loc
		on_storey += way == UP ? 1 : -1
	for(var/obj/structure/S in T) // any storey: checked here
		if(!S.carries_power || S.storey != on_storey || QDELETED(S) || !S.power_joins(REVERSE_DIR(way)))
			continue
		if(!up_or_down || shaft_through_floor || S.shaft_through_floor)
			. += S

/obj/structure/proc/power_examine()
	. = list()
	if(train)
		. += span_notice("It [turning ? "turns" : "stands still"]. All that is joined to it gives [train.supply] power and needs [train.need].")

/// The ends of the shafts that go into it, for its overlays. What stands higher than its tile hides the one behind it, and
/// what is slim needs longer ones on its sides.
/obj/structure/proc/shaft_overlays(tall = TRUE, across = 0, slim = FALSE)
	. = list()
	for(var/way in GLOB.cardinals)
		if(!(shaft_ends & way) || (tall && way == NORTH))
			continue
		var/list/parts = islist(materials) ? materials : list()
		var/mutable_appearance/end = mutable_appearance(shaft_end_icon(parts[PART_PLANKS], parts[PART_INGOT]), "end_[slim && way != SOUTH ? "long_" : ""][dir2text(way)][turning ? "_turning" : ""]")
		end.pixel_x = across
		. += end

/proc/shaft_end_icon(wood, metal)
	var/static/list/made = list()
	var/key = "[wood]-[metal]"
	if(!made[key])
		made[key] = apply_palettes(icon('dwarfs/icons/structures/millwork.dmi'), list(wood || /datum/material/wood/pine/treated, metal || /datum/material/iron))
	return made[key]

/// The part of a gear train that stands on T on storey already, or null.
/proc/power_part_at(turf/T, storey)
	for(var/obj/structure/S in T) // any storey: checked here
		if(S.carries_power && S.storey == storey && !QDELETED(S))
			return S

// ---- a train ---------------------------------------------------------------------------------

/datum/gear_train
	/// Everything joined together.
	var/list/obj/structure/parts = list()
	var/supply = 0
	var/need = 0
	var/turning = FALSE

/// Takes in whatever is joined to first.
/datum/gear_train/New(obj/structure/first)
	take(first)
	for(var/i = 1, i <= length(parts), i++)
		var/obj/structure/here = parts[i]
		var/ends = NONE
		for(var/way in GLOB.cardinals + UP + DOWN)
			for(var/obj/structure/other as anything in here.power_beside(way))
				ends |= way
				if(other.train != src)
					take(other)
		here.shaft_ends = ends
		here.power_look()
	reckon()
	for(var/obj/structure/part as anything in parts)
		part.turning = turning
		part.power_changed()

/datum/gear_train/Destroy()
	for(var/obj/structure/part as anything in parts)
		part.train = null
	parts = null
	SSmillworks.unsure -= src
	return ..()

/datum/gear_train/proc/take(obj/structure/part)
	var/datum/gear_train/old = part.train
	if(old)
		old.parts -= part
		if(!length(old.parts))
			qdel(old)
	part.train = src
	parts += part

/// part is gone. The others may not hang together without it.
/datum/gear_train/proc/lose(obj/structure/part)
	parts -= part
	part.train = null
	if(!length(parts))
		qdel(src)
		return
	for(var/obj/structure/other as anything in parts)
		SSmillworks.changed[other] = TRUE

/datum/gear_train/proc/reckon()
	supply = 0
	need = 0
	for(var/obj/structure/part as anything in parts)
		supply += part.power_given()
		need += part.power_taken()
	turning = supply > 0 && supply >= need

/// What it is given changed: starts or stops it when that makes the difference.
/datum/gear_train/proc/look_again()
	var/before = turning
	reckon()
	if(turning == before)
		return
	for(var/obj/structure/part as anything in parts)
		part.turning = turning
		part.power_changed()

// ---- what keeps them going -------------------------------------------------------------------

SUBSYSTEM_DEF(millworks)
	name = "Wind and Water Power"
	flags = SS_NO_INIT | SS_BACKGROUND
	wait = 0.2 SECONDS
	/// Parts to fit again, as part = TRUE.
	var/list/changed = list()
	/// Trains that are given more or less than before, as train = TRUE.
	var/list/unsure = list()
	/// Machines with something to do, as machine = world.time of its next bit of work.
	var/list/workers = list()
	/// Water moved, froze or thawed somewhere: the wheels look again.
	var/water_stirred = FALSE
	var/next_water = 0

/datum/controller/subsystem/millworks/stat_entry(msg)
	msg = "C:[length(changed)]|W:[length(workers)]"
	return ..()

/datum/controller/subsystem/millworks/Recover()
	changed = SSmillworks.changed
	unsure = SSmillworks.unsure
	workers = SSmillworks.workers

/datum/controller/subsystem/millworks/fire(resumed = FALSE)
	if(length(changed))
		fit()
	if(water_stirred && world.time >= next_water)
		next_water = world.time + 2 SECONDS
		look_at_water()
	if(length(unsure))
		look_again()
	for(var/obj/structure/worker as anything in workers)
		if(world.time < workers[worker])
			continue
		work(worker)
		if(MC_TICK_CHECK)
			return

/datum/controller/subsystem/millworks/proc/work(obj/structure/worker)
	var/wait = worker.turning && worker.power_work()
	if(wait)
		workers[worker] = world.time + wait
	else
		workers -= worker

/// Finds out what every changed part is joined to now.
/datum/controller/subsystem/millworks/proc/fit()
	var/list/loose = changed
	changed = list()
	for(var/i = 1, i <= length(loose), i++) // it grows
		var/obj/structure/part = loose[i]
		var/datum/gear_train/old = part.train
		if(!old)
			continue
		for(var/obj/structure/other as anything in old.parts)
			loose[other] = TRUE
		qdel(old)
	for(var/obj/structure/part as anything in loose)
		if(!QDELETED(part) && !part.train)
			new /datum/gear_train(part)

/datum/controller/subsystem/millworks/proc/look_again()
	var/list/trains = unsure
	unsure = list()
	for(var/datum/gear_train/train as anything in trains)
		if(!QDELETED(train))
			train.look_again()

// ---- what stands in a train and does nothing else ----------------------------------------------

/obj/structure/millwork
	name = "millwork"
	icon = 'dwarfs/icons/structures/millwork.dmi'
	anchored = TRUE
	density = TRUE
	max_integrity = 200
	materials = list(PART_PLANKS=/datum/material/wood/pine/treated, PART_INGOT=/datum/material/iron)
	carries_power = TRUE
	/// The power it gives now.
	var/tmp/gives = 0

/obj/structure/millwork/Initialize(mapload)
	. = ..()
	join_power()

/obj/structure/millwork/Destroy()
	leave_power()
	return ..()

/obj/structure/millwork/world_save_loaded()
	. = ..()
	update_appearance()
	power_refit()

/obj/structure/millwork/setDir(newdir)
	. = ..()
	power_refit()

/obj/structure/millwork/build_material_icon(_file, state)
	return apply_palettes(..(), list(materials[PART_PLANKS], materials[PART_INGOT] || /datum/material/iron, materials[PART_CLOTH], materials[PART_STONE]))

/obj/structure/millwork/update_icon_state()
	. = ..()
	icon_state = "[initial(icon_state)][turning ? "_turning" : ""]"

/obj/structure/millwork/examine(mob/user)
	. = ..()
	. += power_examine()

/obj/structure/millwork/power_given()
	return gives

/// The power it could give now.
/obj/structure/millwork/proc/power_found()
	return 0

/obj/structure/millwork/power_look()
	var/found = power_found()
	if(found == gives)
		return
	gives = found
	if(train)
		SSmillworks.unsure[train] = TRUE

/// Has user turn it a quarter round with their building hammer. Sleeps.
/obj/structure/millwork/proc/turn_round(mob/living/user, obj/item/hammer)
	user.visible_message(span_notice("[user] starts turning [src] round."), span_notice("You start turning [src] round."))
	if(!do_after(user, 3 SECONDS, src) || QDELETED(src) || QDELETED(user) || QDELETED(hammer) || !user.is_holding(hammer) || !same_storey(user, src))
		return
	setDir(turn(dir, 90))
	playsound(src, 'sound/effects/stonelock.ogg', 40, TRUE)
	to_chat(user, span_notice("You turn [src] round. [which_way()]"))

/// Which way it lies, for somebody who looks at it.
/obj/structure/millwork/proc/which_way()
	return "Its shaft runs [dir & (NORTH | SOUTH) ? "north and south" : "east and west"]."

/// The blueprints of all this: only one part of a train fits on a tile.
/obj/structure/blueprint/proc/power_in_the_way()
	var/turf/T = get_turf(src)
	return power_part_at(T, storey)

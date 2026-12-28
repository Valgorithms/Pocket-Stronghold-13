// Creatures in a view that is turned between two sides of the map.
//
// The client turns pictures by quarters only, so there a creature showed one of its four sides, flat to the camera.
// People's limbs are put together for the angle (limb_turned.dm). A creature with moving pictures has pictures from
// between its sides instead, when its icon holds "[icon_state]_slant": it standing, "_slant_walk" walking, and
// "_slant_attack", "_slant_idle" and "_slant_look" for what it plays once. tools/sprites/create_megabeasts.py draws
// them for the big beasts in its ALL_ROUND, and says which way they face.
//
// Its own picture is the same for everybody, so whoever looks from there is shown a hidden second one of it.

/// How far past a quarter a view has to be turned to show a creature from between two sides.
#define CREATURE_SLANT_FROM 22.5
/// How long the second picture is kept after somebody last looked at it.
#define CREATURE_SLANT_KEPT (5 SECONDS)
/// The next step may come so much later than the last one ends, and it still walks.
#define CREATURE_SLANT_GAP (0.1 SECONDS)

/// Its pictures for views turned past their quarter: "45" and "-45", by how much.
/mob/living/simple_animal/var/tmp/list/slants

/// Returns the picture of this for a view turned so many degrees past its quarter, or null when its own is nearer or it has none.
/mob/living/simple_animal/proc/slant_for(past)
	// An icon made in play has no file name, and nothing is known of its states.
	if(abs(past) < CREATURE_SLANT_FROM || !"[icon]" || !limb_has_state(icon, "[icon_state]_slant"))
		return null
	var/by = past > 0 ? 45 : -45
	var/obj/effect/creature_slant/slant = LAZYACCESS(slants, "[by]") || new /obj/effect/creature_slant(null, src, by)
	slant.look()
	return slant

/// Plays the state of its icon that ends so once, from every side, or breaks off what it plays.
/mob/living/simple_animal/proc/creature_flick(ending = "")
	show_flick("[icon_state][ending]", src)
	var/slanted = "[icon_state]_slant[ending]"
	if(length(slants) && limb_has_state(icon, slanted))
		for(var/by in slants)
			flick(slanted, slants[by])

/// A creature seen from between two of its sides, drawn to a hidden picture of its own.
/obj/effect/creature_slant
	anchored = TRUE
	appearance_flags = KEEP_TOGETHER | KEEP_APART | PIXEL_SCALE
	vis_flags = VIS_INHERIT_ID | VIS_INHERIT_PLANE
	var/mob/living/simple_animal/owner
	/// How many degrees past their quarter the players look for whom it is.
	var/by = 0
	/// world.time when somebody last did.
	var/looked = 0

/obj/effect/creature_slant/Initialize(mapload, mob/living/simple_animal/creature, degrees)
	. = ..()
	owner = creature
	by = degrees
	render_target = "*creature-slant-[REF(creature)]-[degrees]"
	look()
	face(creature, creature.dir, creature.dir)
	LAZYSET(creature.slants, "[degrees]", src)
	creature.vis_contents += src
	RegisterSignal(creature, COMSIG_ATOM_DIR_CHANGE, PROC_REF(face))
	RegisterSignal(creature, COMSIG_PARENT_QDELETING, PROC_REF(creature_gone))
	addtimer(CALLBACK(src, PROC_REF(check_looked)), CREATURE_SLANT_KEPT)

/obj/effect/creature_slant/Destroy()
	if(owner)
		owner.vis_contents -= src
		LAZYREMOVE(owner.slants, "[by]")
		owner = null
	return ..()

/// Somebody looks at it, which a view does every tick: it stands or walks as its creature does, and wears what hangs on it, such as flames.
/obj/effect/creature_slant/proc/look()
	looked = world.time
	icon = owner.icon
	var/still = "[owner.icon_state]_slant"
	var/step_time = 32 / max(owner.glide_size, 1) * world.tick_lag
	var/walks = owner.stepped_at && world.time <= owner.stepped_at + step_time + CREATURE_SLANT_GAP
	icon_state = walks && limb_has_state(icon, "[still]_walk") ? "[still]_walk" : still
	if(length(overlays) || length(owner.overlays))
		overlays = owner.overlays

/obj/effect/creature_slant/proc/check_looked()
	if(world.time > looked + CREATURE_SLANT_KEPT)
		qdel(src)
	else
		addtimer(CALLBACK(src, PROC_REF(check_looked)), CREATURE_SLANT_KEPT)

/// The pictures are for looking from 45 degrees past the quarter, and those from 45 degrees before it are the same a
/// quarter further on. The client turns them by the quarter itself, as it does every picture.
/obj/effect/creature_slant/proc/face(datum/source, old_dir, new_dir)
	SIGNAL_HANDLER
	var/way = ISDIAGONALDIR(new_dir) ? new_dir & (EAST|WEST) : new_dir
	setDir(by > 0 ? way : turn(way, -90))

/obj/effect/creature_slant/proc/creature_gone(datum/source)
	SIGNAL_HANDLER
	qdel(src)

#undef CREATURE_SLANT_FROM
#undef CREATURE_SLANT_KEPT
#undef CREATURE_SLANT_GAP

// Whatever is wider than a tile hangs over both sides of it, and it does so whichever way the map is turned.
/datum/free_view/ps13/fv_mob_centred(mob/M)
	return M.base_pixel_x || M.base_pixel_y ? list(M.base_pixel_x, M.base_pixel_y) : null

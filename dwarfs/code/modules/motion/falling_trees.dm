// Trees move while they are felled: they shudder and shed leaves under the axe, and go over
// at the last cut. The tree itself is gone at once and its logs lie there at once, as before;
// what falls is a picture of it, and the logs come into sight when it has landed.
//
// Art: tools/sprites/create_motion_effects.py.

/// How long a tree takes to go over.
#define TREE_FALL_TIME (1.5 SECONDS)
/// How far above the bottom of its picture a tree's foot is.
#define TREE_FOOT 4

/// Where the tree is, in degrees, at the end of each part of its fall, and how long that part
/// takes: slowly at first. It bounces once.
GLOBAL_LIST_INIT(tree_fall, list(list(3, 3.5), list(10, 3), list(24, 2.5), list(46, 2), list(70, 1.6), list(89, 1.2), list(85, 0.6), list(89, 0.6)))

/// A felled tree going over.
/obj/effect/temp_visual/falling_tree
	name = "falling tree"
	randomdir = FALSE
	duration = 2.4 SECONDS

/// Looks like tree and goes over, to the east when way is 1 and to the west when it is -1.
/obj/effect/temp_visual/falling_tree/proc/fall(obj/structure/plant/tree/tree, way)
	appearance = tree.appearance
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	animate(src) // the shudder of the last cut
	transform = null
	var/height = world.icon_size * 1.5 - TREE_FOOT
	var/first = TRUE
	for(var/list/part as anything in GLOB.tree_fall)
		var/matrix/M = matrix()
		M.Translate(0, height)
		M.Turn(part[1] * way)
		M.Translate(0, -height)
		if(first)
			animate(src, transform = M, time = part[2])
			first = FALSE
		else
			animate(transform = M, time = part[2])
	animate(alpha = 255, time = 3)
	animate(alpha = 0, time = 4)

/// What flies about: leaves, dust.
/obj/effect/temp_visual/motion
	icon = 'dwarfs/icons/effects/motion.dmi'
	randomdir = FALSE
	layer = ABOVE_MOB_LAYER
	pixel_w = -32

/obj/effect/temp_visual/motion/leaves
	name = "falling leaves"
	icon_state = "leaves_pine"
	duration = 2.1 SECONDS

/obj/effect/temp_visual/motion/fall_dust
	name = "dust"
	icon_state = "fall_dust"
	duration = 1.05 SECONDS

/// Keeps thing out of sight for wait, then shows it. It is there all the time.
/proc/show_after(atom/movable/thing, wait)
	var/shown = thing.alpha
	thing.alpha = 0
	animate(thing, alpha = 0, time = wait)
	animate(alpha = shown, time = 2)

/// The tree shudders under the strokes of an axe for time.
/obj/structure/plant/tree/proc/shudder(time)
	var/matrix/lean = matrix()
	lean.Translate(0, world.icon_size * 1.5 - TREE_FOOT)
	lean.Turn(pick(-0.9, 0.9))
	lean.Translate(0, TREE_FOOT - world.icon_size * 1.5)
	animate(src, transform = matrix(), time = 4, loop = max(1, round(time / 10)))
	animate(transform = lean, time = 1)
	animate(transform = matrix(), time = 5, easing = ELASTIC_EASING)

/// Ends a shudder: the axe stopped.
/obj/structure/plant/tree/proc/stand_still()
	animate(src, transform = matrix(), time = 1)

/// Leaves come down from the crown.
/obj/structure/plant/tree/proc/shed_leaves()
	if(growthstage < 4)
		return
	var/look = species
	if(species == "apple" && is_on_surface(src))
		if(blighted_tree(src))
			return
		switch(tree_season())
			if("autumn")
				look = "apple_autumn"
			if("winter")
				return // it has none
	var/obj/effect/temp_visual/motion/leaves/L = storey_new(/obj/effect/temp_visual/motion/leaves, get_turf(src), storey_of(src))
	L?.icon_state = "leaves_[look]"

/// Shows the tree going over, away from feller, and keeps logs out of sight until it lies.
/obj/structure/plant/tree/proc/show_fall(mob/living/feller, list/logs)
	var/turf/here = get_turf(src)
	if(!here || growthstage < 3)
		return
	var/way = feller && feller.x != here.x ? (feller.x < here.x ? 1 : -1) : pick(1, -1)
	var/own_storey = storey_of(src)
	var/obj/effect/temp_visual/falling_tree/picture = storey_new(/obj/effect/temp_visual/falling_tree, here, own_storey)
	picture?.fall(src, way)
	shed_leaves()
	playsound(here, pick('sound/effects/creak1.ogg', 'sound/effects/creak2.ogg', 'sound/effects/creak3.ogg'), 60, TRUE)
	for(var/obj/log as anything in logs)
		show_after(log, TREE_FALL_TIME)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(tree_landed), here, own_storey, way), TREE_FALL_TIME - 1)

/// The trunk hits the ground: dust along it, and a thud.
/proc/tree_landed(turf/here, own_storey, way)
	var/obj/effect/temp_visual/motion/fall_dust/dust = storey_new(/obj/effect/temp_visual/motion/fall_dust, here, own_storey)
	dust?.pixel_w += 40 * way
	playsound(here, 'sound/effects/bang.ogg', 35, TRUE)

#undef TREE_FALL_TIME
#undef TREE_FOOT

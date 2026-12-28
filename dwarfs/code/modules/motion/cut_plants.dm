// A field shows that it was harvested: stubble stands where the crop was cut, until it is sown
// again or the stubble withers. A plant that lives on stands picked bare for a while.
//
// Art: the "-cut" states of growing.dmi, tools/sprites/create_cut_plants.py.

/obj/effect/temp_visual/cut_plant
	name = "stubble"
	icon = 'dwarfs/icons/farming/growing.dmi'
	layer = LOW_OBJ_LAYER + 0.01
	randomdir = FALSE
	duration = 1 MINUTES

/obj/effect/temp_visual/cut_plant/Initialize()
	. = ..()
	addtimer(CALLBACK(src, PROC_REF(wither)), duration - 2 SECONDS)

/obj/effect/temp_visual/cut_plant/proc/wither()
	animate(src, alpha = 0, time = 2 SECONDS)

/obj/structure/plant
	/// TRUE for a while after the harvest of a plant that lives on.
	var/tmp/picked = FALSE

/// How this plant looks cut or picked bare, or null.
/obj/structure/plant/proc/cut_state()
	var/state = "[species]-cut"
	return icon_exists(icon, state) ? state : null

/// Leaves the stubble of this plant behind. Call it when the plant goes.
/obj/structure/plant/proc/leave_stubble()
	var/state = cut_state()
	if(!state || !isturf(loc))
		return
	var/obj/effect/temp_visual/cut_plant/cut = storey_new(/obj/effect/temp_visual/cut_plant, loc, storey_of(src))
	cut.icon_state = state
	cut.pixel_w = pixel_w
	cut.pixel_z = pixel_z
	return cut

/// Shows this plant picked bare until half of the time its next fruits take.
/obj/structure/plant/proc/stand_picked()
	if(!cut_state())
		return
	picked = TRUE
	addtimer(CALLBACK(src, PROC_REF(sprout_again)), produce_delta / 2, TIMER_UNIQUE|TIMER_OVERRIDE)

/obj/structure/plant/proc/sprout_again()
	picked = FALSE
	update_appearance(UPDATE_ICON)

/// Whoever sows a place digs the stubble under.
/proc/clear_stubble(turf/T, storey)
	var/obj/effect/temp_visual/cut_plant/cut = storey_locate_at(/obj/effect/temp_visual/cut_plant, T, storey)
	if(cut)
		qdel(cut)

// Ghosts (audit row "Ghosts"), after Dwarf Fortress's restless dead.
//
// A dead dwarf left unburied for GHOST_RISE_TIME rises as a ghost near its body. The
// ghost drifts around and frightens the dwarves who see it (a bad thought). Left
// alone for GHOST_ANGRY_TIME more it turns angry: the fright is worse and it shoves
// the dwarves it reaches.
//
// A dwarf is laid to rest when its body lies in a closed sarcophagus or a grave (risen_dead.dm), or when a
// memorial slab is engraved with its name (for bodies that are lost or out of reach).
// Its ghost then fades away for good.
//
// Ghosts come back from the bodies after a load, so only the memorials are saved.

#define GHOST_RISE_TIME (10 MINUTES)
#define GHOST_ANGRY_TIME (20 MINUTES)
#define GHOST_SCARE_RANGE 5

/datum/fortress_state
	/// Names honoured by a memorial slab.
	var/list/memorials = list()
	/// Body ref to the world.time it was first found unburied. Not saved.
	var/list/unburied_since = list()
	/// Body ref to its /obj/effect/fortress_ghost. Not saved.
	var/list/fortress_ghosts = list()

/// TRUE when a dead dwarf has been laid to rest.
/datum/fortress_state/proc/laid_to_rest(mob/living/carbon/human/body)
	if(body.real_name in memorials)
		return TRUE
	if(istype(body.loc, /obj/structure/grave))
		return TRUE
	var/obj/structure/closet/crate/sarcophagus/S = body.loc
	return istype(S) && !S.opened

/// Every half minute: unburied dead rise, laid-to-rest ghosts fade, ghosts haunt.
/datum/fortress_state/proc/check_ghosts()
	for(var/mob/living/carbon/human/body in GLOB.dwarf_list)
		if(body.stat != DEAD)
			continue
		var/ref = REF(body)
		var/obj/effect/fortress_ghost/ghost = fortress_ghosts[ref]
		if(laid_to_rest(body))
			unburied_since -= ref
			if(ghost)
				lay_ghost_to_rest(body, ghost)
			continue
		if(body.walks_undead()) // no ghost while the body itself is up
			unburied_since -= ref
			if(ghost)
				fortress_ghosts -= ref
				qdel(ghost)
			continue
		if(isnull(unburied_since[ref]))
			unburied_since[ref] = world.time
			continue
		if(!ghost && world.time >= unburied_since[ref] + GHOST_RISE_TIME)
			ghost = raise_ghost(body)
		if(ghost && !ghost.angry && world.time >= unburied_since[ref] + GHOST_RISE_TIME + GHOST_ANGRY_TIME)
			ghost.become_angry()
	for(var/ref in fortress_ghosts.Copy())
		var/obj/effect/fortress_ghost/ghost = fortress_ghosts[ref]
		var/mob/living/body = locate(ref)
		if(QDELETED(ghost) || !body || body.stat != DEAD)
			fortress_ghosts -= ref
			unburied_since -= ref
			if(!QDELETED(ghost))
				qdel(ghost)
			continue
		ghost.haunt()

/datum/fortress_state/proc/raise_ghost(mob/living/carbon/human/body)
	var/turf/T = get_turf(body)
	if(!T)
		return null
	var/obj/effect/fortress_ghost/ghost = new(T, body)
	ghost.set_storey(storey_of(body))
	fortress_ghosts[REF(body)] = ghost
	var/text = "The ghost of [body.real_name] has risen. Bury the body or engrave a memorial slab to lay it to rest."
	add_chronicle("The ghost of [body.real_name] has risen.")
	tell_dwarves(span_warning(text))
	return ghost

/datum/fortress_state/proc/lay_ghost_to_rest(mob/living/carbon/human/body, obj/effect/fortress_ghost/ghost)
	fortress_ghosts -= REF(body)
	ghost.visible_message(span_notice("The ghost of [body.real_name] fades away, at peace."))
	qdel(ghost)
	add_chronicle("The ghost of [body.real_name] was laid to rest.")

/obj/effect/fortress_ghost
	name = "ghost"
	desc = "The restless spirit of a dwarf who was never laid to rest."
	anchored = TRUE
	density = FALSE
	alpha = 110
	color = "#a8c8ff"
	layer = ABOVE_MOB_LAYER
	var/ghost_of
	var/angry = FALSE

/obj/effect/fortress_ghost/Initialize(mapload, mob/living/carbon/human/body)
	. = ..()
	if(body)
		ghost_of = body.real_name
		name = "ghost of [body.real_name]"
		appearance = body.appearance
		name = "ghost of [body.real_name]"
		desc = initial(desc)
		alpha = initial(alpha)
		color = initial(color)
		layer = initial(layer)
		mouse_opacity = MOUSE_OPACITY_ICON
		transform = matrix()
	set_light(3, 1, "#a8c8ff") // a dead dwarf's own glow, so it is seen in a dark hall

/obj/effect/fortress_ghost/proc/become_angry()
	angry = TRUE
	color = "#ff9a9a"
	visible_message(span_danger("The ghost of [ghost_of] grows angry!"))
	add_chronicle_line("The ghost of [ghost_of] grew angry.")

/obj/effect/fortress_ghost/proc/add_chronicle_line(text)
	GLOB.fortress.add_chronicle(text)

/// Drifts a step and frightens the dwarves who see it.
/obj/effect/fortress_ghost/proc/haunt()
	var/turf/next = get_step(src, pick(GLOB.cardinals))
	if(next && (storey ? storey_walkable(next, storey) : !isclosedturf(next)))
		var/haunted = storey
		shoved_to(next, 1 SECONDS)
		set_storey(haunted)
	for(var/mob/living/carbon/human/H in viewers(GHOST_SCARE_RANGE, src))
		if(H.stat != CONSCIOUS || !(H in GLOB.dwarf_list) || !same_storey(src, H))
			continue
		SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "saw_ghost", angry ? /datum/mood_event/saw_angry_ghost : /datum/mood_event/saw_ghost, null, null, ghost_of)
		if(angry && get_dist(src, H) <= 1)
			var/shove_dir = get_dir(src, H) || pick(GLOB.cardinals)
			var/turf/away = get_step(H, shove_dir)
			if(away && (storey ? storey_walkable(away, storey) : !isclosedturf(away)) && !away.is_blocked_turf(storey = storey))
				H.visible_message(span_danger("Something unseen shoves [H]!"), span_userdanger("An icy hand shoves you!"))
				H.Move(away, shove_dir)

/obj/effect/fortress_ghost/ex_act(severity, target)
	return

/datum/mood_event/saw_ghost
	mood_change = -3
	timeout = 5 MINUTES

/datum/mood_event/saw_ghost/add_effects(name)
	description = span_warning("I saw the ghost of [name].\n")

/datum/mood_event/saw_angry_ghost
	mood_change = -6
	timeout = 5 MINUTES

/datum/mood_event/saw_angry_ghost/add_effects(name)
	description = span_boldwarning("The angry ghost of [name] is haunting us!\n")

// ---- memorial slabs ----------------------------------------------------------

GLOBAL_LIST_EMPTY(memorial_slabs)

/// How long a dwarf stands at a memorial it passes, and how long until it stops at one again.
#define MEMORIAL_STOP (4 SECONDS)
#define MEMORIAL_AGAIN (5 MINUTES)
/// The bond (relationships.dm) from which a dwarf never passes a friend's memorial by.
#define MEMORIAL_BOND 40

/// A dwarf the AI walks came past a memorial: it may stop and look at it for a moment, and a
/// friend of the dead always does.
/proc/dwarf_ai_pass_memorial(datum/ai_controller/controller)
	if(world.time < controller.blackboard["dwarf_memorial_at"])
		return
	var/mob/living/carbon/human/H = controller.pawn
	if(!istype(H) || !(H in GLOB.dwarf_list) || controller.blackboard["dwarf_threat"] || dwarf_ai_on_duty(H))
		return
	for(var/obj/structure/memorial_slab/slab as anything in GLOB.memorial_slabs)
		if(!slab.engraved_name || slab.z != H.z || get_dist(H, slab) > 1 || !same_storey(H, slab))
			continue
		controller.blackboard["dwarf_memorial_at"] = world.time + MEMORIAL_AGAIN
		if(prob(50) && GLOB.fortress.bond_between(H.real_name, slab.engraved_name) < MEMORIAL_BOND)
			return
		COOLDOWN_START(controller, movement_cooldown, MEMORIAL_STOP)
		H.face_atom(slab)
		H.visible_message(span_notice("[H] stops at [slab] for a moment."))
		H.limb_act("bow head")
		return

#undef MEMORIAL_STOP
#undef MEMORIAL_AGAIN
#undef MEMORIAL_BOND

/obj/structure/memorial_slab
	name = "memorial slab"
	desc = "A stone slab for remembering the dead. Engrave a name with a chisel to lay that dwarf to rest."
	icon = 'dwarfs/icons/structures/sign.dmi'
	icon_state = "sign"
	materials = /datum/material/stone
	anchored = TRUE
	density = TRUE
	var/engraved_name

/obj/structure/memorial_slab/Initialize(mapload)
	. = ..()
	GLOB.memorial_slabs += src
	var/mutable_appearance/stone = mutable_appearance('dwarfs/icons/structures/sign_symbols.dmi', "tombstone")
	stone.pixel_w = 12
	stone.pixel_z = 15
	add_overlay(stone)

/obj/structure/memorial_slab/Destroy()
	GLOB.memorial_slabs -= src
	return ..()

/obj/structure/memorial_slab/build_material_icon(_file, state)
	return apply_palettes(..(), materials)

/obj/structure/memorial_slab/examine(mob/user)
	. = ..()
	if(engraved_name)
		. += span_notice("It is engraved in memory of [engraved_name].")

/obj/structure/memorial_slab/attackby(obj/item/I, mob/user, params)
	if(!istype(I, /obj/item/chisel))
		return ..()
	if(engraved_name)
		to_chat(user, span_warning("[src] is already engraved for [engraved_name]."))
		return TRUE
	var/list/names = GLOB.fortress.restless_dead()
	if(!names.len)
		to_chat(user, span_warning("No dwarf waits for a memorial."))
		return TRUE
	var/list/lines = list()
	for(var/dead_name in names)
		lines += list(pick_line(dead_name, dead_name, icon = "cross"))
	var/pick = pick_one(user, "Memorial slab", "Whose name do you engrave?", lines)
	if(!pick || QDELETED(src) || QDELETED(user) || user.stat != CONSCIOUS || QDELETED(I) || !user.is_holding(I) || engraved_name || !user.Adjacent(src) || !same_storey(src, user))
		return TRUE
	carve(pick, user)
	return TRUE

/// The work of engraving dead_name, chisel stroke by chisel stroke. Returns TRUE when it was finished.
/obj/structure/memorial_slab/proc/carve(dead_name, mob/user)
	to_chat(user, span_notice("You start engraving [dead_name]'s name..."))
	user.limb_work_as("chisel")
	if(!do_after(user, 10 SECONDS, src) || QDELETED(src) || QDELETED(user) || user.stat != CONSCIOUS || engraved_name || !same_storey(src, user))
		return FALSE
	engrave(dead_name, user)
	return TRUE

/obj/structure/memorial_slab/proc/engrave(dead_name, mob/user)
	engraved_name = dead_name
	name = "memorial to [dead_name]"
	GLOB.fortress.memorials |= dead_name
	GLOB.fortress.add_chronicle("[user ? user.real_name : "Someone"] engraved a memorial to [dead_name].")
	GLOB.fortress.check_ghosts()

/// Names of dead dwarves not yet laid to rest.
/datum/fortress_state/proc/restless_dead()
	. = list()
	for(var/mob/living/carbon/human/body in GLOB.dwarf_list)
		if(body.stat == DEAD && !laid_to_rest(body))
			. |= body.real_name

/datum/fortress_state/proc/ghosts_save_record(list/record)
	record["memorials"] = memorials.Copy()
	return record

/datum/fortress_state/proc/ghosts_load_record(list/record)
	memorials = list()
	for(var/name in record["memorials"])
		if(istext(name))
			memorials |= name

/obj/structure/blueprint/memorial_slab
	name = "memorial slab"
	desc = "A slab to engrave with the name of a dwarf whose body was never buried."
	target_structure = /obj/structure/memorial_slab
	reqs = list(/obj/item/stack/sheet/stone=3)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 20

#undef GHOST_RISE_TIME
#undef GHOST_ANGRY_TIME
#undef GHOST_SCARE_RANGE

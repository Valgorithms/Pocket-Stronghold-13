// Dwarf AI: statues, display cases, trophies and museums (crafts/showpieces.dm, fortress/museums.dm).
//
// Between other work a dwarf cuts the trophy off a great beast that lies dead in sight, puts on
// show what a pedestal or case near it is there for, and sets up in a museum the statues that
// lie about. With nothing to do it goes to a museum. On its way it may stop at a statue or a case.
// Statues themselves are made to order, like any goods (dwarf_workshops.dm).

#define BB_SHOW_ITEM "dwarf_show_item"
#define BB_SHOW_NEXT "dwarf_show_next"
#define BB_MUSEUM_NEXT "dwarf_museum_next"
#define SHOW_LOOK (30 SECONDS)
#define SHOW_SIGHT 16
#define MUSEUM_REST (8 MINUTES)
/// How soon a dwarf that found no museum looks again.
#define MUSEUM_LOOK (1 MINUTES)
/// How long a dwarf stands before what it came to see, and before what it only passes.
#define MUSEUM_STAY (6 SECONDS)
#define SHOWPIECE_STOP (3 SECONDS)

/// Has H see to trophies, displays and statues. Returns TRUE when it is busy with it.
/proc/dwarf_ai_showpieces(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/weakref/ref = controller.blackboard[BB_SHOW_ITEM]
	var/obj/item/carried = ref?.resolve()
	if(carried && !(carried in H.held_items) && (!isturf(carried.loc) || controller.has_failed(carried)))
		carried = null
	if(!carried)
		controller.blackboard[BB_SHOW_ITEM] = null
		if(world.time < controller.blackboard[BB_SHOW_NEXT])
			return FALSE
	if(dwarf_ai_fill_display(H, controller, carried) || dwarf_ai_place_statue(H, controller, carried) || dwarf_ai_cut_trophy(H, controller))
		return TRUE
	// Nowhere left for what it carries: others may need the hands it takes.
	if(carried && (carried in H.held_items))
		H.dropItemToGround(carried)
	controller.blackboard[BB_SHOW_ITEM] = null
	controller.blackboard[BB_SHOW_NEXT] = world.time + SHOW_LOOK
	return FALSE

/// TRUE for a thing H may take for wanted: what it fetched for that, or what lies about.
/proc/dwarf_ai_free_to_show(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/I, obj/item/carried)
	if(I == carried)
		return TRUE
	if(!isturf(I.loc) || I.anchored || controller.has_failed(I) || !same_storey(H, I))
		return FALSE
	return GLOB.fortress.burrow_allows_tile(H, I.loc, storey_of(I))

/// Puts a thing on show that a display in sight is there for.
/proc/dwarf_ai_fill_display(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/carried)
	var/list/waiting = list()
	for(var/obj/structure/showpiece/display/D in GLOB.showpieces)
		if(D.z != H.z || get_dist(H, D) > SHOW_SIGHT || !same_storey(H, D) || D.on_show() || D.is_locked() || controller.has_failed(D))
			continue
		if(GLOB.fortress.burrow_allows_tile(H, get_turf(D), storey_of(D)))
			waiting += D
	if(!length(waiting))
		return FALSE
	var/list/things = carried ? list(carried) : list()
	if(!carried)
		for(var/obj/item/I in oview(SHOW_SIGHT, H))
			if(dwarf_ai_free_to_show(H, controller, I))
				things += I
	for(var/obj/item/I as anything in things)
		for(var/obj/structure/showpiece/display/D as anything in waiting)
			if(!D.wishes_for(I) || !D.can_show(I))
				continue
			controller.blackboard[BB_SHOW_ITEM] = WEAKREF(I)
			return dwarf_ai_bring_to(H, controller, I, D)
	return FALSE

/// The free tile of a museum for the next statue, or null: every other tile, so that ways stay open between them.
/proc/dwarf_ai_statue_spot(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	for(var/datum/stockpile/S as anything in GLOB.fortress.stockpiles)
		if(S.kind != FORTRESS_MUSEUM || S.z != H.z || S.storey != storey_of(H))
			continue
		for(var/turf/T as anything in S.turfs())
			if((T.x - S.x1) % 2 || (T.y - S.y1) % 2 || controller.has_failed(T) || get_dist(H, T) > SHOW_SIGHT * 2)
				continue
			if(statue_has_room(T, S.storey, H) && GLOB.fortress.burrow_allows_tile(H, T, S.storey))
				return T

/// Sets up in a museum a statue that lies about.
/proc/dwarf_ai_place_statue(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/carried)
	var/obj/item/statue/statue = carried
	if(!istype(statue))
		statue = null
		for(var/obj/item/statue/S in oview(SHOW_SIGHT, H))
			if(dwarf_ai_free_to_show(H, controller, S))
				statue = S
				break
	var/turf/spot = statue && dwarf_ai_statue_spot(H, controller)
	if(!spot)
		return FALSE
	controller.blackboard[BB_SHOW_ITEM] = WEAKREF(statue)
	if(statue in H.held_items)
		controller.blackboard["dwarf_target_storey"] = storey_of(H)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/set_up_statue, spot)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, statue)
	return TRUE

/datum/ai_behavior/dwarf_need/set_up_statue/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/datum/weakref/ref = controller.blackboard[BB_SHOW_ITEM]
	var/obj/item/statue/statue = ref?.resolve()
	if(!istype(statue) || !(statue in H.held_items))
		return FALSE
	if(get_turf(H) == T) // It can't stand where the dwarf does.
		dwarf_ai_wander(H)
		return TRUE
	controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_set_up), H, controller, statue, T)
	return TRUE

/proc/dwarf_ai_run_set_up(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/statue/statue, turf/T)
	dwarf_ai_wield(H, statue)
	if(!statue.set_up(H, T) && !QDELETED(controller))
		controller.note_failed(T)
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

// ---- trophies ---------------------------------------------------------------

/// Cuts the trophy off a great beast that lies dead in sight.
/proc/dwarf_ai_cut_trophy(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/mob/living/simple_animal/hostile/cave_dragon/body
	for(var/mob/living/simple_animal/hostile/cave_dragon/other in oview(SHOW_SIGHT, H))
		if(other.stat == DEAD && !other.trophy_taken && same_storey(H, other) && !controller.has_failed(other) && GLOB.fortress.burrow_allows_tile(H, get_turf(other), storey_of(other)))
			body = other
			break
	var/obj/item/blade = body && dwarf_bench_find_butcher_tool(H, controller)
	if(!blade?.get_sharpness())
		return FALSE
	if((blade in H.held_items) || dwarf_ai_is_stowed(H, blade))
		controller.blackboard["dwarf_bench_item"] = WEAKREF(blade)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/cut_trophy, body)
	else
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, blade)
	return TRUE

/datum/ai_behavior/dwarf_need/cut_trophy/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/hostile/cave_dragon/body)
	return body.stat == DEAD && !body.trophy_taken && same_storey(H, body)

/datum/ai_behavior/dwarf_need/cut_trophy/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/simple_animal/hostile/cave_dragon/body)
	var/obj/item/blade = dwarf_bench_take_bb_item(H, controller)
	if(!blade)
		return FALSE
	controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_cut_trophy), H, controller, blade, body)
	return TRUE

/proc/dwarf_ai_run_cut_trophy(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/item/blade, mob/living/simple_animal/hostile/cave_dragon/body)
	H.face_atom(body)
	if(!body.take_trophy(blade, H) && !QDELETED(controller) && !QDELETED(body))
		controller.note_failed(body)
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

// ---- looking ----------------------------------------------------------------

/// Sends H to a museum to look at something. Returns TRUE when it is on its way.
/proc/dwarf_ai_visit_museum(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(world.time < controller.blackboard[BB_MUSEUM_NEXT])
		return FALSE
	controller.blackboard[BB_MUSEUM_NEXT] = world.time + MUSEUM_LOOK
	var/list/sights = list()
	for(var/datum/stockpile/S as anything in GLOB.fortress.stockpiles)
		if(S.kind != FORTRESS_MUSEUM || S.z != H.z)
			continue
		for(var/obj/structure/showpiece/piece as anything in S.sights())
			if(!controller.has_failed(piece) && GLOB.fortress.burrow_allows_tile(H, get_turf(piece), S.storey))
				sights += piece
	if(!length(sights))
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/look_at_sight, pick(sights))
	return TRUE

/datum/ai_behavior/dwarf_need/look_at_sight/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/showpiece/piece)
	if(!piece.sight_grade())
		return FALSE
	controller.blackboard[BB_MUSEUM_NEXT] = world.time + MUSEUM_REST
	controller.blackboard["dwarf_busy_until"] = world.time + MUSEUM_STAY
	H.face_atom(piece)
	H.limb_act(pick("peer", "lean in", "nod"))
	H.visible_message(span_notice("[H] looks at [piece.sight()] for a while."))
	piece.admired_by(H)
	GLOB.fortress.satisfy_need(H, NEED_TAKE_IT_EASY) // even when it has seen it all before
	return TRUE

/// A dwarf the AI walks came past a showpiece: it stops for a moment and admires it.
/proc/dwarf_ai_pass_showpiece(datum/ai_controller/controller)
	var/mob/living/carbon/human/H = controller.pawn
	if(!istype(H) || world.time < H.next_admire || !(H in GLOB.dwarf_list) || controller.blackboard["dwarf_threat"] || dwarf_ai_on_duty(H))
		return
	var/obj/structure/showpiece/piece
	for(var/obj/structure/showpiece/other as anything in GLOB.showpieces)
		if(other.z == H.z && get_dist(H, other) <= 1 && same_storey(H, other) && other.sight_grade())
			piece = other
			break
	if(!piece?.admired_by(H))
		return
	COOLDOWN_START(controller, movement_cooldown, SHOWPIECE_STOP)
	H.face_atom(piece)
	H.visible_message(span_notice("[H] stops to look at [piece.sight()]."))
	H.limb_act(pick("peer", "nod"))

#undef BB_SHOW_ITEM
#undef BB_SHOW_NEXT
#undef BB_MUSEUM_NEXT
#undef SHOW_LOOK
#undef SHOW_SIGHT
#undef MUSEUM_REST
#undef MUSEUM_LOOK
#undef MUSEUM_STAY
#undef SHOWPIECE_STOP

// The dwarf AI and evil land (fortress/evil_lands.dm), and burying the dead anywhere.
//
// - Out in foul rain or near fog, whoever is not on duty makes for the nearest tile that is safe from it, under a
//   roof or out of the way of the fog. dwarf_ai_can_step() doesn't lead anybody out into it from there, except
//   somebody who runs for their life.
// - Whoever is covered in filth washes when there is water near.
// - Haulers bury the dead: dwarves in a free sarcophagus if there is one, else in a grave dug with a shovel. In
//   evil land they do it before all other work, and bury whatever else lies outside and could get up. Elsewhere
//   a dead dwarf waits a few minutes for its friends first.
// Companions and people of towns in Adventure Mode take shelter and wash as well.

/// How many tiles a search for shelter looks at.
#define SHELTER_REACH 1500
/// How long nobody looks for shelter again who found none.
#define SHELTER_AGAIN (10 SECONDS)
/// How far away a body, a sarcophagus or soft ground is seen to.
#define BURIAL_SIGHT 25
/// How long a dead dwarf lies before others bury it where the land is not evil.
#define BURIAL_WAIT (4 MINUTES)
/// How long somebody has to finish a burial they set out for before another may.
#define BURIAL_CLAIM (90 SECONDS)
#define WASH_SIGHT 10
/// How often somebody covered in filth looks for water.
#define WASH_AGAIN (8 SECONDS)

/mob/living
	/// Who set out to bury this body, and until when nobody else does.
	var/tmp/datum/weakref/burier
	var/tmp/burier_until = 0

// ---- shelter ----------------------------------------------------------------------------------------

/// TRUE when mover, run by the dwarf AI, won't step onto T on dest_storey because of the weather of evil land.
/proc/dwarf_ai_stays_in(atom/movable/mover, turf/cur, storey, turf/T, dest_storey)
	if(dest_storey >= 0 && storey < 0 && GLOB.fortress?.overseer?.alarm && GLOB.fortress.overseer.enabled)
		var/mob/living/carbon/human/H = mover
		return istype(H) && dwarf_ai_running(H) && !dwarf_ai_on_duty(H) && !H.adventurer
	if(!evil_weather_at(T, dest_storey) || evil_weather_at(cur, storey))
		return FALSE
	var/mob/living/carbon/human/H = mover
	if(!istype(H) || !istype(H.ai_controller, /datum/ai_controller/dwarf) || H.ai_controller.blackboard["dwarf_threat"])
		return FALSE
	var/mob/living/carbon/human/boss = istype(H.ai_controller, /datum/ai_controller/dwarf/companion) ? GLOB.adventure?.leader_for(H) : null
	if(boss && evil_weather_at(get_turf(boss), storey_of(boss)))
		return FALSE // it goes with the party
	return !dwarf_ai_on_duty(H)

/// Sends H out of foul rain or out of the way of fog. Returns TRUE when it queued something.
/proc/dwarf_ai_shelter(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!isturf(H.loc) || !evil_weather_at(H.loc, storey_of(H)) || world.time < controller.blackboard["dwarf_shelter_again"])
		return FALSE
	var/list/spot = dwarf_ai_shelter_spot(H, controller)
	if(!spot)
		controller.blackboard["dwarf_shelter_again"] = world.time + SHELTER_AGAIN
		return FALSE
	H.buckled?.unbuckle_mob(H)
	if(H.resting)
		H.set_resting(FALSE, TRUE)
	controller.blackboard["dwarf_target_storey"] = spot[2]
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/take_shelter, spot[1])
	return TRUE

/// The nearest tile H can walk to where no foul rain falls and no fog comes, as list(turf, storey), or null.
/proc/dwarf_ai_shelter_spot(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/list/tiles = list(H.loc)
	var/list/storeys = list(storey_of(H))
	var/list/seen = alist()
	seen["[storeys[1]]"] = alist(H.loc = TRUE)
	for(var/i = 1, i <= length(tiles) && i <= SHELTER_REACH, i++)
		var/turf/here = tiles[i]
		var/at = storeys[i]
		if(i > 1 && !evil_weather_at(here, at) && !controller.has_failed(here))
			return list(here, at)
		for(var/dir in GLOB.cardinals)
			var/turf/next = get_step(here, dir)
			if(!next)
				continue
			var/next_storey = GLOB.storey_pieces_count ? storey_step_from(at, here, next) : at
			var/key = "[next_storey]"
			if(seen[key]?[next] || !dwarf_ai_can_step(H, here, next, at, next_storey))
				continue
			if(!seen[key])
				seen[key] = alist()
			seen[key][next] = TRUE
			tiles += next
			storeys += next_storey

/// The same for a companion or somebody who lives in a town. A companion stays by the party while it is out.
/proc/adventure_takes_shelter(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, resident)
	if(!isturf(H.loc))
		return FALSE
	if(!resident)
		var/mob/living/carbon/human/boss = H.adventure_waiting ? null : GLOB.adventure?.leader_for(H)
		if(boss && evil_weather_at(get_turf(boss), storey_of(boss)))
			return FALSE
	return dwarf_ai_shelter(H, controller) || dwarf_ai_wash(H, controller)

/datum/ai_behavior/dwarf_need/take_shelter
	required_distance = 0

/datum/ai_behavior/dwarf_need/take_shelter/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	return !evil_weather_at(H.loc, storey_of(H))

// ---- washing ------------------------------------------------------------------------------------------

/// Sends H to wash filth off. Returns TRUE when it queued something.
/proc/dwarf_ai_wash(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(world.time < controller.blackboard["dwarf_wash_again"] || !H.GetComponent(/datum/component/filth))
		return FALSE
	controller.blackboard["dwarf_wash_again"] = world.time + WASH_AGAIN
	var/atom/nearest
	var/best = INFINITY
	for(var/atom/A in oview(WASH_SIGHT, H))
		var/distance = get_dist(H, A)
		if(distance >= best || !dwarf_ai_washes_at(H, A) || controller.has_failed(A))
			continue
		best = distance
		nearest = A
	if(!nearest)
		return FALSE
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/wash, nearest)
	return TRUE

/// TRUE when H can wash at A: open water, or a barrel with some in it.
/proc/dwarf_ai_washes_at(mob/living/carbon/human/H, atom/A)
	var/turf/open/water/W = A
	if(istype(W))
		return !W.frozen && !storey_of(H) && !evil_weather_at(W, 0)
	var/obj/structure/barrel/B = A
	return istype(B) && same_storey(H, B) && B.reagents?.has_reagent(/datum/reagent/water, 5)

/datum/ai_behavior/dwarf_need/wash/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/A)
	return dwarf_ai_washes_at(H, A)

/datum/ai_behavior/dwarf_need/wash/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, atom/A)
	H.face_atom(A)
	H.limb_work_for("scoop", 3 SECONDS)
	playsound(H, 'sound/effects/slosh.ogg', 25, TRUE)
	var/obj/structure/barrel/B = A
	if(istype(B))
		B.reagents.remove_reagent(/datum/reagent/water, 5)
	H.wash_off_filth()
	return TRUE

// ---- burying ------------------------------------------------------------------------------------------

/// The tools and weapons body still has on it.
/proc/dwarf_ai_left_on(mob/living/carbon/human/body)
	. = list()
	for(var/obj/item/I as anything in body.held_items + body.get_equipped_items(TRUE) + dwarf_ai_stowed_items(body))
		if(I && (I.tool_behaviour || istype(I, /obj/item/tongs) || trade_category(I) == "weapons"))
			. |= I

/// Has H take the tools off one of the fortress's dead, before they are lost with them. Returns TRUE when it queued something.
/proc/dwarf_ai_tools_of_dead(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!can_work_labor(H, FORTRESS_LABOR_HAUL))
		return FALSE
	for(var/mob/living/carbon/human/body in GLOB.dead_mob_list)
		if(!(body in GLOB.dwarf_list) || !isturf(body.loc) || body.z != H.z || body.pulledby || get_dist(H, body) > DWARF_AI_PATH_RANGE || controller.has_failed(body) || GLOB.fortress.work_claimed(H, "tools of [REF(body)]"))
			continue
		if(!dwarf_ai_storey_near(H, body) || !GLOB.fortress.burrow_allows_tile(H, body.loc, storey_of(body)) || !length(dwarf_ai_left_on(body)))
			continue
		GLOB.fortress.claim_work(H, "tools of [REF(body)]")
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/tools_of_dead, body)
		return TRUE
	return FALSE

/datum/ai_behavior/dwarf_need/tools_of_dead/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/body)
	return !QDELETED(body) && body.stat == DEAD && isturf(body.loc) && same_storey(H, body)

/datum/ai_behavior/dwarf_need/tools_of_dead/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/body)
	H.face_atom(body)
	controller.blackboard["dwarf_busy_until"] = world.time + 5 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_strip_tools), H, controller, body)
	return TRUE

/// Lays the tools of body on the ground beside it, for whoever needs them or tidies up.
/proc/dwarf_ai_strip_tools(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/body)
	H.limb_work_as("search")
	if(do_after(H, 3 SECONDS, body) && !QDELETED(body) && body.stat == DEAD && isturf(body.loc) && H.Adjacent(body) && same_storey(H, body))
		for(var/obj/item/I as anything in dwarf_ai_left_on(body))
			if(I.loc == body)
				body.dropItemToGround(I)
			else
				SEND_SIGNAL(I.loc, COMSIG_TRY_STORAGE_TAKE, I, body.loc)
			if(isturf(I.loc))
				I.set_storey(storey_of(body))
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

/// Has H bury somebody. Returns TRUE when it queued something.
/proc/dwarf_ai_bury(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(!can_work_labor(H, FORTRESS_LABOR_HAUL))
		return FALSE
	var/mob/living/body = H.pulling
	if(!istype(body) || body.stat != DEAD || controller.blackboard["dwarf_body"] != REF(body))
		body = dwarf_ai_body_to_bury(H, controller)
	if(!body)
		return FALSE
	var/pulled = H.pulling == body
	var/turf/lies = get_turf(body)
	var/obj/structure/closet/crate/sarcophagus/coffin = (body in GLOB.dwarf_list) ? dwarf_ai_coffin_for(H, controller, body) : null
	var/atom/place = coffin
	if(!coffin)
		if(!dwarf_ai_tool(H, TOOL_SHOVEL))
			var/obj/item/shovel = dwarf_ai_loose_tool(H, controller, TOOL_SHOVEL)
			if(!shovel)
				if(pulled)
					H.stop_pulling()
				return FALSE
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, shovel)
			return TRUE
		place = dwarf_ai_grave_spot(H, controller, body)
		if(!place)
			if(pulled)
				H.stop_pulling()
			controller.note_failed(body)
			return FALSE
	body.burier = WEAKREF(H)
	body.burier_until = world.time + BURIAL_CLAIM
	if(place == lies)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/dig_grave, body)
	else if(!pulled)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/take_body, body)
	else if(coffin)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/lay_in_coffin, coffin)
	else
		controller.blackboard["dwarf_target_storey"] = storey_of(H)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/lay_in_ground, place)
	return TRUE

/// The nearest body H should bury, or null.
/proc/dwarf_ai_body_to_bury(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	RETURN_TYPE(/mob/living)
	var/best = BURIAL_SIGHT + 1
	for(var/mob/living/body in GLOB.dead_mob_list)
		if(body.z != H.z || get_dist(H, body) >= best || !same_storey(H, body) || controller.has_failed(body) || !dwarf_ai_should_bury(body))
			continue
		if(body.burier_until > world.time && body.burier?.resolve() != H)
			continue
		if(!GLOB.fortress.burrow_allows_tile(H, get_turf(body), storey_of(body)) || (evil_weather_at(body.loc, storey_of(body)) && !evil_weather_at(H.loc, storey_of(H))))
			continue
		best = get_dist(H, body)
		. = body

/// TRUE for a body that should be put in the ground now.
/proc/dwarf_ai_should_bury(mob/living/body)
	if(body.stat != DEAD || !isturf(body.loc) || body.buckled || (body.pulledby && !istype(body.pulledby, /mob/living/carbon/human)))
		return FALSE
	var/evil = embark_site().evil_strength()
	if((body in GLOB.dwarf_list) && (evil || world.time >= body.timeofdeath + BURIAL_WAIT))
		return TRUE
	return evil && (body.can_rise() || (body.pulledby && falls_on(body)))

/// A free sarcophagus for body: the one of its own tomb, else the nearest nobody has claimed, or null.
/proc/dwarf_ai_coffin_for(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/carbon/human/body)
	RETURN_TYPE(/obj/structure/closet/crate/sarcophagus)
	var/best = INFINITY
	for(var/obj/structure/closet/crate/sarcophagus/coffin in range(BURIAL_SIGHT, H))
		if(!same_storey(H, coffin) || coffin.locked || controller.has_failed(coffin) || (locate(/mob/living) in coffin) || istype(coffin, /obj/structure/closet/crate/sarcophagus/tomb))
			continue
		var/datum/stockpile/tomb = GLOB.fortress.tomb_at(get_turf(coffin), storey_of(coffin))
		if(tomb?.owner_name && tomb.owner_name != body.real_name)
			continue
		var/distance = get_dist(H, coffin) - (tomb?.owner_name ? 1000 : 0)
		if(distance < best)
			best = distance
			. = coffin

/// The tomb that T on storey belongs to, or null.
/datum/fortress_state/proc/tomb_at(turf/T, storey)
	RETURN_TYPE(/datum/stockpile)
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind == FORTRESS_TOMB && S.storey == storey && (T in S.turfs()))
			return S

/// The nearest soft ground to body on its storey that H can walk to, or null.
/proc/dwarf_ai_grave_spot(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/body)
	var/turf/lies = get_turf(body)
	var/storey = storey_of(body)
	if(grave_ground(lies, storey))
		return lies
	var/best = INFINITY
	for(var/turf/T in range(BURIAL_SIGHT / 2, lies))
		var/distance = get_dist(lies, T)
		if(distance >= best || controller.has_failed(T) || !grave_ground(T, storey))
			continue
		best = distance
		. = T

/datum/ai_behavior/dwarf_need/take_body/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/body)
	return !QDELETED(body) && dwarf_ai_should_bury(body) && same_storey(H, body)

/datum/ai_behavior/dwarf_need/take_body/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/body)
	H.face_atom(body)
	H.start_pulling(body)
	controller.blackboard["dwarf_body"] = REF(body)
	return H.pulling == body

/datum/ai_behavior/dwarf_need/lay_in_coffin/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/closet/crate/sarcophagus/coffin)
	return !QDELETED(coffin) && !coffin.locked && isliving(H.pulling) && same_storey(H, coffin)

/datum/ai_behavior/dwarf_need/lay_in_coffin/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/closet/crate/sarcophagus/coffin)
	var/mob/living/body = H.pulling
	if(!coffin.opened && !coffin.open(H))
		return FALSE
	H.stop_pulling()
	H.face_atom(coffin)
	H.limb_act_at(coffin, "put low")
	body.forceMove(coffin.loc)
	body.set_storey(storey_of(coffin))
	coffin.close(H)
	if(body.loc != coffin)
		return FALSE
	H.visible_message(span_notice("[H] lays [body] in [coffin]."))
	GLOB.fortress.add_chronicle("[body.real_name] was buried.")
	return TRUE

/datum/ai_behavior/dwarf_need/dig_grave/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/body)
	return !QDELETED(body) && body.stat == DEAD && same_storey(H, body) && grave_ground(get_turf(body), storey_of(body))

/datum/ai_behavior/dwarf_need/dig_grave/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/body)
	return dwarf_ai_start_grave(H, controller, body)

/datum/ai_behavior/dwarf_need/lay_in_ground/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	return isliving(H.pulling) && grave_ground(T, storey_of(H))

/datum/ai_behavior/dwarf_need/lay_in_ground/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/mob/living/body = H.pulling
	H.stop_pulling()
	body.forceMove(T)
	body.set_storey(storey_of(H))
	return dwarf_ai_start_grave(H, controller, body)

/// Digs the grave with the shovel H has. The planner waits.
/proc/dwarf_ai_start_grave(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/body)
	var/obj/item/shovel = dwarf_ai_tool(H, TOOL_SHOVEL)
	if(!shovel || !dwarf_ai_wield(H, shovel))
		return FALSE
	if(H.pulling == body)
		H.stop_pulling()
	H.face_atom(body)
	controller.blackboard["dwarf_busy_until"] = world.time + 40 SECONDS
	INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_grave), H, controller, body, shovel)
	return TRUE

/proc/dwarf_ai_run_grave(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, mob/living/body, obj/item/shovel)
	if(!body.bury_with(shovel, H) && !QDELETED(controller) && !QDELETED(body))
		controller.note_failed(body)
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

#undef SHELTER_REACH
#undef SHELTER_AGAIN
#undef BURIAL_SIGHT
#undef BURIAL_WAIT
#undef BURIAL_CLAIM
#undef WASH_SIGHT
#undef WASH_AGAIN

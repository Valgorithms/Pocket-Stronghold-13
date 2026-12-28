// Dwarf AI: guildhalls and libraries (fortress/guilds.dm, fortress/libraries.dm).
//
// - With nothing to do, a dwarf goes to the hall of its craft now and then, or to any hall where
//   others gather and it could learn or teach. While it is there it shows its craft to those who
//   know less, or watches. Children go as well.
// - The scholar, and scholars who settled here, study in the library between other work. They
//   write down what was found out, and put loose books on the library's shelves.

#define BB_HALL_UNTIL "dwarf_hall_until"
#define BB_HALL_NEXT "dwarf_hall_next"
#define BB_STUDY_NEXT "dwarf_study_next"
/// How long a dwarf stays in a hall, and how long before it goes again.
#define HALL_STAY (2 MINUTES)
#define HALL_REST (8 MINUTES)
/// How soon a dwarf that found no hall to go to looks again.
#define HALL_LOOK (30 SECONDS)
#define STUDY_LOOK (1 MINUTES)
#define BOOK_SIGHT 14

// ---- guildhalls -------------------------------------------------------------

/// TRUE while H is at a hall, showing its craft or waiting for somebody to.
/proc/dwarf_ai_in_hall(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/until = controller.blackboard[BB_HALL_UNTIL]
	if(!until)
		return FALSE
	var/datum/stockpile/hall = guildhall_here(H)
	if(!hall || world.time >= max(until, hall.lesson_until))
		controller.blackboard[BB_HALL_UNTIL] = 0
		return FALSE
	if(world.time < hall.lesson_until || world.time < H.next_demonstration)
		return TRUE
	for(var/skill_type in hall.skills_to_show(H))
		if(length(hall.pupils_for(H, skill_type)))
			controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES
			INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_demonstrate), H, controller, skill_type)
			break
	return TRUE

/proc/dwarf_ai_run_demonstrate(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, skill_type)
	H.demonstrate(skill_type)
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

/// TRUE when hall is worth the walk for H: it is its craft's, or others gather there and it could learn or teach.
/proc/dwarf_ai_hall_wanted(mob/living/carbon/human/H, datum/stockpile/hall)
	if(hall.serves_craft(craft_of(H)))
		return TRUE
	return world.time < hall.gathering_until && (world.time >= H.next_lesson || length(hall.skills_to_show(H)))

/// Sends H to a guildhall. Returns TRUE when it is on its way.
/proc/dwarf_ai_go_to_hall(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	if(world.time < controller.blackboard[BB_HALL_NEXT])
		return FALSE
	controller.blackboard[BB_HALL_NEXT] = world.time + HALL_LOOK
	var/datum/stockpile/best
	for(var/datum/stockpile/S as anything in GLOB.fortress.stockpiles)
		if(S.kind == FORTRESS_GUILDHALL && dwarf_ai_hall_wanted(H, S) && (!best || S.gathering_until > best.gathering_until))
			best = S
	var/turf/spot = best && dwarf_ai_spot_in(H, controller, best)
	if(!spot)
		return FALSE
	controller.blackboard["dwarf_target_storey"] = best.storey
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/attend_hall, spot)
	return TRUE

/datum/ai_behavior/dwarf_need/attend_hall
	required_distance = 0

/datum/ai_behavior/dwarf_need/attend_hall/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	var/datum/stockpile/hall = guildhall_here(H)
	if(!hall)
		return FALSE
	controller.blackboard[BB_HALL_UNTIL] = world.time + HALL_STAY
	controller.blackboard[BB_HALL_NEXT] = world.time + HALL_REST
	hall.gathering_until = max(hall.gathering_until, world.time + HALL_STAY)
	return TRUE

// ---- the library ------------------------------------------------------------

/// Has scholar H study, write or shelve. Returns TRUE when it is busy with it.
/proc/dwarf_ai_scholar(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort.is_scholar(H) || world.time < controller.blackboard[BB_STUDY_NEXT])
		return FALSE
	if(length(fort.unwritten) && dwarf_ai_write(H, controller))
		return TRUE
	if(dwarf_ai_shelve(H, controller))
		return TRUE
	if(fort.library_here(H))
		if(!fort.ponder_trouble(H))
			controller.blackboard["dwarf_busy_until"] = world.time + 1 MINUTES
			INVOKE_ASYNC(GLOBAL_PROC, GLOBAL_PROC_REF(dwarf_ai_run_ponder), H, controller)
			return TRUE
	else if(world.time >= H.next_ponder && fort.study_topic())
		var/datum/stockpile/library = fort.fortress_library()
		var/turf/spot = library && dwarf_ai_spot_in(H, controller, library)
		if(spot)
			controller.blackboard["dwarf_target_storey"] = library.storey
			controller.queue_behavior(/datum/ai_behavior/dwarf_need/enter_library, spot)
			return TRUE
	controller.blackboard[BB_STUDY_NEXT] = world.time + STUDY_LOOK
	return FALSE

/proc/dwarf_ai_run_ponder(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	H.study_quietly()
	if(!QDELETED(controller))
		controller.blackboard["dwarf_busy_until"] = 0

/datum/ai_behavior/dwarf_need/enter_library
	required_distance = 0

/datum/ai_behavior/dwarf_need/enter_library/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, turf/T)
	return !!GLOB.fortress.location_at(get_turf(H), storey_of(H), FORTRESS_LIBRARY)

/proc/dwarf_ai_book_to_shelve(obj/item/writing/book)
	return !!book.title

/// Has H put a loose book on a shelf of a library. Returns TRUE when it is busy with it.
/proc/dwarf_ai_shelve(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/obj/structure/bookcase/shelf
	for(var/datum/stockpile/S as anything in GLOB.fortress.stockpiles)
		if(S.kind != FORTRESS_LIBRARY || S.z != H.z || S.storey != storey_of(H))
			continue
		for(var/obj/structure/bookcase/B as anything in S.bookcases())
			if(!B.is_full() && get_dist(H, B) <= BOOK_SIGHT && !controller.has_failed(B))
				shelf = B
	var/obj/item/book = shelf && dwarf_ai_find_wanted(H, controller, /obj/item/writing, GLOBAL_PROC_REF(dwarf_ai_book_to_shelve))
	return book ? dwarf_ai_bring_to(H, controller, book, shelf) : FALSE

#undef BB_HALL_UNTIL
#undef BB_HALL_NEXT
#undef BB_STUDY_NEXT
#undef HALL_STAY
#undef HALL_REST
#undef HALL_LOOK
#undef STUDY_LOOK
#undef BOOK_SIGHT

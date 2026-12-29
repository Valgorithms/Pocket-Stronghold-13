// Engravings (audit row "Smoothing, engraving, statues"), after Dwarf Fortress's
// engraved walls and floors.
//
// Rough rock floors are already smoothed into tiles with a chisel. A chisel used on
// a tiled floor engraves it, and on a stone wall offers an engraving or an arrow
// slit: the dwarf picks a subject from the
// fortress's chronicle (or the fortress itself), and the engraving's quality follows
// their masonry skill and stress. An engraving
// - shows its subject, quality and maker when examined, and a faint mark on the stone;
// - makes the room more beautiful (area beauty, which drives the room thoughts);
// - adds to the fortress's created wealth.
// Digging out or rebuilding the engraved stone destroys the engraving.
//
// Engravings are kept in the fortress record by position and put back after a load.

#define ENGRAVING_TIME (8 SECONDS)
#define ENGRAVING_BEAUTY_PER_GRADE 20
#define ENGRAVING_SUBJECTS 12

/datum/fortress_state
	/// "x,y,z,storey" to list("subject", "grade", "maker").
	var/list/engravings = list()
	/// "x,y,z,storey" of engravings whose turf has the mark and beauty this round. Not saved.
	var/list/applied_engravings = list()

/proc/engraving_quality(grade)
	var/static/list/names = list("crude", "fine", "superior", "exceptional", "masterful", "legendary")
	return names[clamp(grade, 1, 6)]

/// The storey is in the key so storey maps can tell tiles apart ("x,y,z,storey").
/proc/engraving_key(turf/T, storey = 0)
	return "[T.x],[T.y],[T.z],[storey]"

/// TRUE for stone that can be engraved.
/proc/can_engrave_turf(turf/T)
	return istype(T, /turf/open/floor/tiles) || istype(T, /turf/open/floor/bigtiles) || istype(T, /turf/closed/wall/stone)

/// The storey piece of T on storey that can be engraved: a built stone wall, or a tiled floor. Null when none can.
/proc/storey_engravable(turf/T, storey)
	var/obj/structure/storey/wall/W = storey_piece_at(T, storey, /obj/structure/storey/wall)
	if(W)
		var/turf/closed/wall/stone/stone = /turf/closed/wall/stone
		return !W.natural && W.icon == initial(stone.icon) ? W : null
	var/turf/open/floor/tiles/tiles = /turf/open/floor/tiles
	var/turf/open/floor/bigtiles/big = /turf/open/floor/bigtiles
	for(var/obj/structure/storey/P as anything in storey_pieces_on(T, storey))
		if(P.storey == storey && P.floor && P.icon == initial(tiles.icon) && (P.icon_state == initial(tiles.icon_state) || P.icon_state == initial(big.icon_state)))
			return P
	return null

/// TRUE for stone of storey at T that can be engraved.
/proc/can_engrave(turf/T, storey = 0)
	return storey ? !!storey_engravable(T, storey) : can_engrave_turf(T)

/// What a dwarf may engrave: the latest chronicle entries and the fortress itself.
/datum/fortress_state/proc/engraving_subjects()
	. = list("the fortress itself")
	var/start = max(length(chronicle) - ENGRAVING_SUBJECTS + 1, 1)
	for(var/i in length(chronicle) to start step -1)
		var/list/entry = chronicle[i]
		. |= "[entry["text"]]"

/// The grade a dwarf's engraving comes out at.
/datum/fortress_state/proc/engraving_grade(mob/living/user)
	var/level = user.get_skill_level(/datum/skill/masonry)
	var/grade = clamp(round(level / 2) + rand(0, 1) + 1, 1, 6)
	return clamp(grade - stress_grade_penalty(user), 1, 6)

/// Engraves T on storey. Returns the engraving's record, or null.
/datum/fortress_state/proc/engrave(turf/T, mob/living/user, subject, grade, storey = 0)
	if(!can_engrave(T, storey) || engravings[engraving_key(T, storey)])
		return null
	var/list/entry = list("subject" = "[subject]", "grade" = grade, "maker" = user ? user.real_name : "an unknown dwarf")
	engravings[engraving_key(T, storey)] = entry
	apply_engraving(T, storey)
	add_created_wealth(grade * grade * 5)
	if(grade >= 5)
		add_chronicle("[entry["maker"]] made a [engraving_quality(grade)] engraving of [subject].")
	return entry

/// Puts an engraving's mark and beauty on its turf.
/datum/fortress_state/proc/apply_engraving(turf/T, storey = 0)
	var/key = engraving_key(T, storey)
	var/list/entry = engravings[key]
	if(!entry || (key in applied_engravings))
		return
	if(!can_engrave(T, storey))
		engravings -= key
		return
	applied_engravings += key
	if(storey)
		// Storey views draw the mark (storey_draw_ground), and the piece takes it with it.
		var/obj/structure/storey/P = storey_engravable(T, storey)
		P.engraved = entry["grade"]
	else
		T.add_overlay(engraving_mark(entry["grade"], T))
	var/area/A = get_area(T)
	if(A)
		A.totalbeauty += entry["grade"] * ENGRAVING_BEAUTY_PER_GRADE
		A.update_beauty()
	if(!storey)
		RegisterSignal(T, COMSIG_TURF_CHANGE, PROC_REF(on_engraved_turf_change), TRUE)

/// The carving seen on an engraved tile: better work is cut deeper. The tile at T always shows the same symbol.
/proc/engraving_mark(grade, turf/T)
	var/static/list/symbols = list("dwarf", "pickaxe", "axe", "hammer", "anvil", "circle", "sword", "goblin")
	var/static/list/marks = list()
	var/symbol = symbols[(T.x * 3 + T.y * 5) % length(symbols) + 1]
	var/key = "[symbol][grade]"
	if(!marks[key])
		var/mutable_appearance/mark = mutable_appearance('dwarfs/icons/effects/fortress.dmi', "engraving_[symbol]")
		mark.alpha = min(170 + grade * 15, 255)
		mark.appearance_flags = RESET_COLOR
		marks[key] = mark
	return marks[key]

/// The engraved stone is dug out or rebuilt: the engraving is gone.
/datum/fortress_state/proc/on_engraved_turf_change(turf/source, path, list/new_baseturfs, flags, list/post_change_callbacks)
	SIGNAL_HANDLER
	UnregisterSignal(source, COMSIG_TURF_CHANGE)
	lose_engraving(source, 0)

/// The engraving of storey at source is gone, with its beauty.
/datum/fortress_state/proc/lose_engraving(turf/source, storey)
	var/key = engraving_key(source, storey)
	var/list/entry = engravings[key]
	if(!entry)
		return
	engravings -= key
	applied_engravings -= key
	var/area/A = get_area(source)
	if(A)
		A.totalbeauty -= entry["grade"] * ENGRAVING_BEAUTY_PER_GRADE
		A.update_beauty()

/// Every half minute: puts back engravings restored from the save.
/datum/fortress_state/proc/check_engravings()
	if(length(applied_engravings) == length(engravings))
		return
	for(var/key in engravings.Copy())
		if(key in applied_engravings)
			continue
		var/list/coords = splittext(key, ",")
		var/turf/T = (length(coords) == 3 || length(coords) == 4) ? locate(text2num(coords[1]), text2num(coords[2]), text2num(coords[3])) : null
		if(!T)
			engravings -= key
			continue
		if(length(coords) == 3) // saved before storeys: storey 0
			var/list/entry = engravings[key]
			engravings -= key
			engravings[engraving_key(T)] = entry
		apply_engraving(T, length(coords) == 4 ? text2num(coords[4]) : 0)

/// Examine text for an engraved turf, or null.
/datum/fortress_state/proc/engraving_text(turf/T, storey = 0)
	var/list/entry = engravings[engraving_key(T, storey)]
	if(!entry)
		return null
	return span_notice("It bears a [engraving_quality(entry["grade"])] engraving of [entry["subject"]], made by [entry["maker"]].")

/// Seconds a dwarf takes to cut a rough rock floor into tiles.
#define STOREY_TILE_TIME (5 SECONDS)

/// A chisel used on storey at T: cuts a rough rock floor into tiles, and engraves tiles and built stone walls.
/proc/storey_chisel(turf/T, storey, obj/item/chisel/I, mob/living/user)
	if(storey_engravable(T, storey))
		return try_engrave(T, I, user, storey)
	var/obj/structure/storey/dug/D = storey_piece_at(T, storey, /obj/structure/storey/dug)
	var/turf/open/floor/rock/rough = /turf/open/floor/rock
	if(!D || D.open || D.fluid || D.icon_state != initial(rough.icon_state) || storey_wall_at(T, storey))
		return FALSE
	to_chat(user, span_notice("You start carving stone floor..."))
	if(!I.use_tool(T, user, STOREY_TILE_TIME, volume = 50, used_skill = /datum/skill/masonry) || QDELETED(user) || QDELETED(D) || storey_of(user) != storey || storey_wall_at(T, storey) || D.icon_state != initial(rough.icon_state))
		return TRUE
	storey_build_turf(T, storey, istype(I) && I.chisel_bigtiles ? /turf/open/floor/bigtiles : /turf/open/floor/tiles, D.materials || /datum/material/stone)
	to_chat(user, span_notice("You finish carving stone floor."))
	user.adjust_experience(/datum/skill/masonry, rand(3, 6))
	return TRUE

#undef STOREY_TILE_TIME

/// A dwarf engraves T on storey with a chisel. Returns TRUE if the chisel was used here.
/proc/try_engrave(turf/T, obj/item/I, mob/living/user, storey = 0)
	if(I.tool_behaviour != TOOL_CHISEL || !can_engrave(T, storey))
		return FALSE
	var/atom/stone = storey ? storey_engravable(T, storey) : T
	var/datum/fortress_state/fort = GLOB.fortress
	if(fort.engravings[engraving_key(T, storey)])
		to_chat(user, span_warning("[stone] is already engraved."))
		return TRUE
	var/list/subjects = list()
	for(var/told in fort.engraving_subjects())
		subjects += list(pick_line(told, told, icon = "monument"))
	var/subject = dwarf_ai_running(user) ? pick(fort.engraving_subjects()) : pick_one(user, "Engrave", "What will the picture show?", subjects)
	if(!subject || QDELETED(user) || user.stat != CONSCIOUS || QDELETED(I) || !user.is_holding(I) || !user.Adjacent(T) || storey_of(user) != storey || !can_engrave(T, storey))
		return TRUE
	to_chat(user, span_notice("You start engraving [stone]..."))
	if(!I.use_tool(T, user, ENGRAVING_TIME, volume = 50, used_skill = /datum/skill/masonry) || QDELETED(user) || storey_of(user) != storey || !can_engrave(T, storey))
		return TRUE
	var/grade = fort.engraving_grade(user)
	if(!fort.engrave(T, user, subject, grade, storey))
		return TRUE
	user.adjust_experience(/datum/skill/masonry, rand(4, 8))
	to_chat(user, span_notice("You finish a [engraving_quality(grade)] engraving of [subject]."))
	return TRUE

/turf/open/floor/tiles/attackby(obj/item/I, mob/user, params)
	if(try_engrave(src, I, user))
		return TRUE
	return ..()

/turf/open/floor/bigtiles/attackby(obj/item/I, mob/user, params)
	if(try_engrave(src, I, user))
		return TRUE
	return ..()

/turf/open/floor/tiles/examine(mob/user)
	. = ..()
	var/text = GLOB.fortress.engraving_text(src)
	if(text)
		. += text

/turf/open/floor/bigtiles/examine(mob/user)
	. = ..()
	var/text = GLOB.fortress.engraving_text(src)
	if(text)
		. += text

/obj/structure/storey/examine(mob/user)
	. = ..()
	var/text = engraved && GLOB.fortress.engraving_text(get_turf(src), storey)
	if(text)
		. += text

/turf/closed/wall/stone/examine(mob/user)
	. = ..()
	var/text = GLOB.fortress.engraving_text(src)
	if(text)
		. += text

/datum/fortress_state/proc/engravings_save_record(list/record)
	var/list/saved = list()
	for(var/key in engravings)
		var/list/entry = engravings[key]
		saved[key] = entry.Copy()
	record["engravings"] = saved
	return record

/datum/fortress_state/proc/engravings_load_record(list/record)
	engravings = list()
	applied_engravings = list()
	var/list/saved = record["engravings"]
	if(!islist(saved))
		return
	for(var/key in saved)
		var/list/entry = saved[key]
		if(!istext(key) || !islist(entry) || !istext(entry["subject"]) || !isnum(entry["grade"]))
			continue
		engravings[key] = list("subject" = entry["subject"], "grade" = clamp(entry["grade"], 1, 6), "maker" = istext(entry["maker"]) ? entry["maker"] : "an unknown dwarf")

#undef ENGRAVING_TIME
#undef ENGRAVING_BEAUTY_PER_GRADE
#undef ENGRAVING_SUBJECTS

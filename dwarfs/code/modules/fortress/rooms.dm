// Bedrooms, offices and tombs (Fortress Mode), after Dwarf Fortress's assigned rooms.
//
// A room is a stockpile zone of kind FORTRESS_BEDROOM, FORTRESS_OFFICE or FORTRESS_TOMB,
// marked out on the Plan page of the Fortress window and saved with them. It belongs to one dwarf, or to
// nobody. The leader or the manager assigns it; a dwarf without a bedroom also claims a free
// one by sleeping in it (sleep.dm). Married dwarves share a bedroom. A dwarf has one room of
// each kind at most.
//
// - What lies and stands in a room, and its engravings, make its value, and the value
//   its rank (room_rank_name()).
// - Bedroom: needs a bed. The richer it is, the better its owner wakes.
// - Office: needs a chair. The mayor, the sheriff and the manager expect one, and the
//   mayor and the sheriff a bedroom that befits them. Rooms good enough please them, and
//   missing or poor ones annoy them.
// - Tomb: needs a sarcophagus. A dwarf laid to rest in its tomb comforts the fortress,
//   the more the richer the tomb. A tomb nobody owns goes to the first dwarf laid in it.
//
// Dead dwarves lose their bedroom and office, and keep their tomb.

#define ROOM_MAX_COUNT 60

/datum/stockpile
	/// Key and name of the dwarf a room belongs to. A tomb goes by the name, as its owner's
	/// player may have another dwarf by the time it is needed.
	var/owner_key
	var/owner_name
	/// TRUE once a tomb's dwarf has been laid to rest in it.
	var/occupied = FALSE

/// TRUE for the kinds of zone that belong to a dwarf.
/proc/stockpile_is_room(kind)
	return kind == FORTRESS_BEDROOM || kind == FORTRESS_OFFICE || kind == FORTRESS_TOMB

/// The room's rank by its value, 1 to 8.
/datum/stockpile/proc/room_rank()
	. = 1
	var/value = location_value()
	for(var/needed in list(100, 250, 500, 1000, 1500, 2500, 10000))
		if(value >= needed)
			.++

/datum/stockpile/proc/room_rank_name(rank = room_rank())
	return room_rank_words(kind, rank)

/proc/room_rank_words(kind, rank)
	var/list/names
	switch(kind)
		if(FORTRESS_OFFICE)
			names = list("meager office", "modest office", "office", "decent office", "splendid office", "throne room", "opulent throne room", "royal throne room")
		if(FORTRESS_TOMB)
			names = list("grave", "servant's burial chamber", "burial chamber", "tomb", "fine tomb", "mausoleum", "grand mausoleum", "royal mausoleum")
		else
			names = list("meager quarters", "modest quarters", "quarters", "decent quarters", "fine quarters", "great bedroom", "grand bedroom", "royal bedroom")
	return names[clamp(rank, 1, 8)]

/// What a room of kind can't do without.
/proc/room_furniture(kind)
	switch(kind)
		if(FORTRESS_OFFICE)
			return /obj/structure/chair
		if(FORTRESS_TOMB)
			return /obj/structure/closet/crate/sarcophagus
	return /obj/structure/bed

/// The first piece in the room of what its kind needs, or null.
/datum/stockpile/proc/room_piece()
	var/wanted = room_furniture(kind)
	for(var/turf/T as anything in turfs())
		for(var/obj/structure/S in T) // any storey: checked below
			if(istype(S, wanted) && storey_of(S) == storey && !istype(S, /obj/structure/bed/hospital))
				return S
	return null

/datum/stockpile/proc/room_furnished()
	return !!room_piece()

/// TRUE when the room is H's, or a bedroom of H's spouse.
/datum/stockpile/proc/belongs_to(mob/living/carbon/human/H)
	if(!H || !owner_name)
		return FALSE
	if(kind == FORTRESS_TOMB)
		return owner_name == H.real_name
	if(owner_key == fortress_member_key(H))
		return TRUE
	return kind == FORTRESS_BEDROOM && GLOB.fortress.spouses[H.real_name] == owner_name

/datum/stockpile/proc/set_owner(mob/living/carbon/human/H)
	owner_key = H ? fortress_member_key(H) : null
	owner_name = H?.real_name

/// The room's line for the stocks report.
/datum/stockpile/proc/room_words()
	var/static/list/missing = list(FORTRESS_BEDROOM = "no bed yet", FORTRESS_OFFICE = "no chair yet", FORTRESS_TOMB = "no sarcophagus yet")
	return "[room_rank_name()], worth [round(location_value())], [owner_name ? "[occupied ? "resting place of" : "belongs to"] [html_encode(owner_name)]" : "belongs to nobody"][room_furnished() ? "" : ", [missing[kind]]"]"

/// H's own room of kind, else for a bedroom its spouse's, or null.
/datum/fortress_state/proc/room_of(mob/living/carbon/human/H, kind)
	RETURN_TYPE(/datum/stockpile)
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind != kind || !S.belongs_to(H))
			continue
		if(S.owner_name == H.real_name)
			return S
		. = S

/// How many zones of the rooms' kind there are, or of all the others.
/datum/fortress_state/proc/count_zones(rooms)
	. = 0
	for(var/datum/stockpile/S as anything in stockpiles)
		if(stockpile_is_room(S.kind) == rooms)
			.++

/// TRUE when the fortress can keep track of another zone of kind.
/datum/fortress_state/proc/zone_fits(kind, stockpile_limit)
	var/rooms = stockpile_is_room(kind)
	return count_zones(rooms) < (rooms ? ROOM_MAX_COUNT : stockpile_limit)

/// Gives room S to H, or to nobody. H gives up the room of that kind it had.
/datum/fortress_state/proc/assign_room(datum/stockpile/S, mob/living/carbon/human/H)
	if(!(S in stockpiles) || !stockpile_is_room(S.kind) || S.occupied)
		return FALSE
	if(H)
		if(QDELETED(H) || H.stat == DEAD || !(H in GLOB.dwarf_list))
			return FALSE
		for(var/datum/stockpile/other as anything in stockpiles)
			if(other != S && other.kind == S.kind && !other.occupied && other.owner_key == fortress_member_key(H))
				other.set_owner(null)
	S.set_owner(H)
	if(H)
		to_chat(H, span_notice("The [S.name] is now your [S.kind]."))
	return TRUE

/// H lies down in bed: a bedroom nobody owns becomes H's when H has none.
/datum/fortress_state/proc/claim_bedroom_of(mob/living/carbon/human/H, obj/structure/bed/bed)
	if(!istype(bed) || istype(bed, /obj/structure/bed/hospital) || !(H in GLOB.dwarf_list))
		return FALSE
	var/datum/stockpile/room = location_at(get_turf(bed), storey_of(bed), FORTRESS_BEDROOM)
	if(!room || room.owner_name || room_of(H, FORTRESS_BEDROOM))
		return FALSE
	return assign_room(room, H)

/// The rank of room of kind the holder of position id expects, or 0.
/proc/position_room_rank(id, kind)
	switch(id)
		if(FORTRESS_POSITION_MAYOR)
			return kind == FORTRESS_TOMB ? 0 : 4
		if(FORTRESS_POSITION_SHERIFF)
			return kind == FORTRESS_TOMB ? 0 : 2
		if(FORTRESS_POSITION_MANAGER)
			return kind == FORTRESS_OFFICE ? 1 : 0
	return 0

/// The rank of room of kind H's positions call for, or 0.
/datum/fortress_state/proc/expected_room_rank(mob/living/carbon/human/H, kind)
	. = 0
	for(var/id in positions)
		if(holds_position(H, id))
			. = max(., position_room_rank(id, kind))

/// Every half minute (SSfortress): rooms of the dead come free, officials judge their
/// rooms, and tombs take their dead.
/datum/fortress_state/proc/check_rooms()
	var/list/living = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(QDELETED(H) || H.stat == DEAD)
			continue
		living[fortress_member_key(H)] = H
		for(var/kind in list(FORTRESS_OFFICE, FORTRESS_BEDROOM))
			judge_room(H, kind)
	for(var/datum/stockpile/S as anything in stockpiles)
		if(S.kind == FORTRESS_TOMB)
			check_tomb(S)
		else if(S.owner_name && stockpile_is_room(S.kind) && !is_away(S.owner_key))
			var/mob/living/carbon/human/owner = living[S.owner_key]
			if(owner?.real_name != S.owner_name)
				S.set_owner(null)

/// An official's thought about their office or bedroom.
/datum/fortress_state/proc/judge_room(mob/living/carbon/human/H, kind)
	var/category = "position_[kind]"
	var/expected = expected_room_rank(H, kind)
	if(!expected)
		SEND_SIGNAL(H, COMSIG_CLEAR_MOOD_EVENT, category)
		return
	var/datum/stockpile/room = room_of(H, kind)
	if(room && room.room_furnished() && room.room_rank() >= expected)
		SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, category, /datum/mood_event/fitting_room, null, null, kind)
	else
		SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, category, /datum/mood_event/unfit_room, null, null, room_rank_words(kind, expected))

/// Notes the dwarf that lies in a closed sarcophagus in tomb S.
/datum/fortress_state/proc/check_tomb(datum/stockpile/S)
	if(S.occupied)
		return
	for(var/turf/T as anything in S.turfs())
		for(var/obj/structure/closet/crate/sarcophagus/grave in T) // any storey: checked below
			if(storey_of(grave) != S.storey || grave.opened)
				continue
			for(var/mob/living/carbon/human/body in grave)
				if(body.stat != DEAD || (S.owner_name && S.owner_name != body.real_name))
					continue
				S.set_owner(body)
				S.occupied = TRUE
				var/rank = S.room_rank()
				var/rank_name = S.room_rank_name(rank)
				add_chronicle("[body.real_name] was laid to rest in [S.name], a [rank_name].")
				for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
					if(H.stat != DEAD)
						SEND_SIGNAL(H, COMSIG_ADD_MOOD_EVENT, "tomb", /datum/mood_event/laid_in_tomb, CEILING(rank / 2, 1), null, body.real_name, rank_name)
				return

/datum/mood_event/fitting_room
	mood_change = 2

/datum/mood_event/fitting_room/add_effects(kind)
	description = span_nicegreen("My [kind] befits my position.\n")

/datum/mood_event/unfit_room
	mood_change = -2

/datum/mood_event/unfit_room/add_effects(wanted)
	description = span_warning("Someone in my position should have a [wanted] at least.\n")

/datum/mood_event/laid_in_tomb
	mood_change = 1
	timeout = 20 MINUTES

/datum/mood_event/laid_in_tomb/add_effects(name, rank_name)
	description = span_nicegreen("[name] rests in a [rank_name].\n")

#undef ROOM_MAX_COUNT

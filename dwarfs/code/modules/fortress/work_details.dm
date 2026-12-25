// Work details: Dwarf Fortress's labors, for the dwarves the AI runs.
//
// DF keeps two things apart. A skill is how well a dwarf does a job. A labor is
// whether it may do that kind of job at all. PS13 has the first; this file adds
// the second, so a fortress can say "only Urist farms" and mean it.
//
// A work detail has the labors its dwarves may do, a list of the dwarves ticked
// into it, and one of three modes:
//
// - Everybody does this: all dwarves may do them.
// - Only selected do this: only the dwarves ticked into it may.
// - Nobody does this: everyone is refused these labors, including a dwarf ticked
//   into it. The ban wins over any other detail, as in DF.
//
// can_work_labor() settles one dwarf and one labor:
//
// 1. a dwarf a player is in is theirs: it may always do its own work, so the
//    control never takes work away from the person playing;
// 2. a ban (Nobody) in any named detail that lists the labor refuses it, ticked
//    or not;
// 3. the dwarf's own override, set with the verb;
// 4. a named detail that grants the labor (an Only detail the dwarf is ticked
//    into, or an Everybody detail), whichever detail was made first; a named
//    Only detail it is not ticked into refuses it when no detail grants it;
// 5. the fortress's default detail;
// 6. with none of those, it may, so a fortress nobody has organised works the
//    way it always has.
//
// Details are saved with the fortress.

// ---- the fortress -------------------------------------------------------------------

/datum/fortress_state
	/// Named work details, by name, the default one included.
	var/list/datum/work_detail/work_details = list()
	/// fortress_member_key() of a dwarf = labor name to TRUE or FALSE.
	var/list/work_overrides = list()

/// The labors a fortress may hand out, by name.
/proc/fortress_labors()
	var/static/list/labors = list(FORTRESS_LABOR_WORKSHOP, FORTRESS_LABOR_MINE, FORTRESS_LABOR_FARM,
		FORTRESS_LABOR_HAUL, FORTRESS_LABOR_TIDY, FORTRESS_LABOR_SOCIALISE)
	return labors

/// "workshop work", "digging and felling" and so on, for the panels and messages.
/proc/labor_text(labor)
	switch(labor)
		if(FORTRESS_LABOR_WORKSHOP)
			return "working the workshops"
		if(FORTRESS_LABOR_MINE)
			return "digging and felling"
		if(FORTRESS_LABOR_FARM)
			return "farming"
		if(FORTRESS_LABOR_HAUL)
			return "hauling"
		if(FORTRESS_LABOR_TIDY)
			return "tidying up"
		if(FORTRESS_LABOR_SOCIALISE)
			return "going out"
	return labor

/// "Everybody does this", "Only selected do this" or "Nobody does this".
/proc/work_detail_mode_text(mode)
	switch(mode)
		if(WORK_DETAIL_NOBODY)
			return "Nobody does this"
		if(WORK_DETAIL_ONLY)
			return "Only selected do this"
	return "Everybody does this"

/// A named work detail.
/datum/work_detail
	var/name
	/// WORK_DETAIL_ONLY, WORK_DETAIL_EVERYONE or WORK_DETAIL_NOBODY.
	var/mode = WORK_DETAIL_ONLY
	/// The labor names its dwarves may do.
	var/list/labors = list()
	/// fortress_member_key()s of the dwarves ticked into this detail.
	var/list/members = list()
	/// For the fortress's own default detail: labor name to its own mode, so the leader
	/// can stop farming without also stopping the labs. Empty for a named detail, whose
	/// one mode covers every labor it lists, as in DF.
	var/list/labor_modes = list()

/// The mode this detail gives the labor.
/datum/work_detail/proc/labor_mode(labor)
	var/own = labor_modes[labor]
	return isnull(own) ? mode : own

/// TRUE when this detail gives the dwarf key the labor, FALSE when it refuses it, null
/// when it says nothing about it.
/datum/work_detail/proc/allows(labor, key)
	if(!(labor in labors))
		return null
	var/mode_for_labor = labor_mode(labor)
	switch(mode_for_labor)
		if(WORK_DETAIL_NOBODY)
			return FALSE
		if(WORK_DETAIL_EVERYONE)
			return TRUE
	return key in members

/datum/work_detail/proc/to_list()
	return list("name" = name, "mode" = mode, "labors" = labors.Copy(), "members" = members.Copy(), "labor_modes" = labor_modes.Copy())

/datum/work_detail/proc/from_list(list/data)
	if(!islist(data) || !istext(data["name"]))
		return FALSE
	name = trim(strip_html_simple("[data["name"]]", 32))
	if(!length(name))
		return FALSE
	mode = (data["mode"] in list(WORK_DETAIL_ONLY, WORK_DETAIL_EVERYONE, WORK_DETAIL_NOBODY)) ? data["mode"] : WORK_DETAIL_ONLY
	labors = list()
	var/list/given = data["labors"]
	for(var/labor in given)
		if(labor in fortress_labors())
			labors += labor
	members = list()
	var/list/ticked = data["members"]
	for(var/key in ticked)
		if(istext(key))
			members += key
	labor_modes = list()
	var/list/modes = data["labor_modes"]
	if(islist(modes))
		for(var/labor in modes)
			var/given_mode = modes[labor]
			if(labor in labors && (given_mode in list(WORK_DETAIL_ONLY, WORK_DETAIL_EVERYONE, WORK_DETAIL_NOBODY)))
				labor_modes[labor] = given_mode
	return TRUE

/// The named detail called name, or null.
/datum/fortress_state/proc/work_detail_named(name)
	return work_details[name]

/// The fortress's default detail, made if it has none yet: every labor, everyone.
/datum/fortress_state/proc/default_work_detail()
	var/datum/work_detail/detail = work_details[WORK_DETAIL_DEFAULT]
	if(!detail)
		detail = new
		detail.name = WORK_DETAIL_DEFAULT
		detail.mode = WORK_DETAIL_EVERYONE
		detail.labors = list()
		work_details[WORK_DETAIL_DEFAULT] = detail
	// A fortress that has organised nothing simply does not rule on a labor, so the
	// default detail lists every labor and leaves each to the mode: an unlisted
	// labor must never be decided by the default detail's Nobody mode by accident.
	// A labor whose mode was set on its own keeps that mode; the rest are Everyone,
	// which is what the fortress did before anyone organised it.
	for(var/labor in fortress_labors())
		if(isnull(detail.labor_modes[labor]))
			detail.labor_modes[labor] = WORK_DETAIL_EVERYONE
		if(!(labor in detail.labors))
			detail.labors += labor
	return detail

/// TRUE when H may be given a kind of work now.
/proc/can_work_labor(mob/living/carbon/human/H, labor)
	if(!istype(H) || !(labor in fortress_labors()))
		return FALSE
	// A player's dwarf is theirs: an order never takes work away from the player.
	if(H.client)
		return TRUE
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort)
		return TRUE
	var/key = fortress_member_key(H)
	// A ban on a named detail listing the labor stops everyone, ticked or not:
	// Nobody does this wins over every other detail.
	for(var/name in fort.work_details)
		var/datum/work_detail/detail = fort.work_details[name]
		if(detail.name == WORK_DETAIL_DEFAULT)
			continue
		if((labor in detail.labors) && detail.labor_mode(labor) == WORK_DETAIL_NOBODY)
			return FALSE
	var/list/overrides = fort.work_overrides[key]
	if(islist(overrides) && !isnull(overrides[labor]))
		return overrides[labor]
	// What the named details say does not depend on the order they were made in:
	// any detail that gives the dwarf the labor lets it, and a detail that keeps
	// it to its own ticked dwarves refuses only when no detail gave it.
	// The fortress's default detail is the fallback for a labor no named detail
	// has an opinion on.
	var/refused_by_only = FALSE
	for(var/name in fort.work_details)
		var/datum/work_detail/detail = fort.work_details[name]
		if(detail.name == WORK_DETAIL_DEFAULT)
			continue
		var/allowed = detail.allows(labor, key)
		if(allowed)
			return TRUE
		if(allowed == FALSE)
			refused_by_only = TRUE
	if(refused_by_only)
		return FALSE
	var/datum/work_detail/default_detail = fort.work_details[WORK_DETAIL_DEFAULT]
	if(default_detail)
		var/allowed = default_detail.allows(labor, key)
		if(!isnull(allowed))
			return allowed
	return TRUE

/// Makes a work detail. Returns it, or null when the name is taken or the fortress is full.
/datum/fortress_state/proc/add_work_detail(name, list/labors, mode = WORK_DETAIL_ONLY)
	name = trim(strip_html_simple("[name]", 32))
	if(!length(name) || work_details[name] || length(work_details) >= WORK_DETAIL_MAX)
		return null
	var/datum/work_detail/detail = new
	detail.name = name
	detail.mode = (mode in list(WORK_DETAIL_ONLY, WORK_DETAIL_EVERYONE, WORK_DETAIL_NOBODY)) ? mode : WORK_DETAIL_ONLY
	for(var/labor in labors)
		if(labor in fortress_labors())
			detail.labors += labor
	work_details[name] = detail
	return detail

/// Removes a named detail. The default detail stays.
/datum/fortress_state/proc/remove_work_detail(datum/work_detail/detail)
	if(!detail || detail.name == WORK_DETAIL_DEFAULT)
		return FALSE
	work_details -= detail.name
	qdel(detail)
	return TRUE

/// Sets a detail's mode, or with a labor given, that labor's own mode in the default
/// detail. Returns FALSE for a named detail given a labor.
/datum/fortress_state/proc/set_work_detail_mode(datum/work_detail/detail, mode, labor)
	if(!detail || !(mode in list(WORK_DETAIL_ONLY, WORK_DETAIL_EVERYONE, WORK_DETAIL_NOBODY)))
		return FALSE
	if(labor)
		if(!(labor in fortress_labors()) || detail.name != WORK_DETAIL_DEFAULT)
			return FALSE
		if(!(labor in detail.labors))
			detail.labors += labor
		detail.labor_modes[labor] = mode
		return TRUE
	detail.mode = mode
	return TRUE

/// Ticks a dwarf into a detail, or out of it.
/datum/fortress_state/proc/toggle_work_detail_member(datum/work_detail/detail, mob/living/carbon/human/H)
	if(!detail || !istype(H))
		return FALSE
	var/key = fortress_member_key(H)
	if(key in detail.members)
		detail.members -= key
	else
		detail.members += key
	return TRUE

/// Ticks a labor into a detail, or out of it.
/datum/fortress_state/proc/toggle_work_detail_labor(datum/work_detail/detail, labor)
	if(!detail || !(labor in fortress_labors()))
		return FALSE
	if(labor in detail.labors)
		detail.labors -= labor
	else
		detail.labors += labor
	return TRUE

/// Lets, or stops, this dwarf doing a labor, whatever the details say. null clears it.
/datum/fortress_state/proc/set_work_override(mob/living/carbon/human/H, labor, allowed)
	if(!istype(H) || !(labor in fortress_labors()))
		return FALSE
	var/key = fortress_member_key(H)
	if(!islist(work_overrides[key]))
		work_overrides[key] = list()
	if(isnull(allowed))
		work_overrides[key] -= labor
	else
		work_overrides[key][labor] = !!allowed
	if(!length(work_overrides[key]))
		work_overrides -= key
	return TRUE

// ---- saving -------------------------------------------------------------------------

/datum/fortress_state/proc/work_details_save_record(list/record)
	var/list/saved = list()
	for(var/name in work_details)
		var/datum/work_detail/detail = work_details[name]
		saved += list(detail.to_list())
	record["work_details"] = saved
	// work_overrides is keyed by member key to a list of labor to TRUE/FALSE, which
	// JSON turns into nested objects. Copy each inner list so a later override does
	// not change the record, the way orders copy their conditions.
	var/list/override_records = list()
	for(var/key in work_overrides)
		var/list/given = work_overrides[key]
		if(islist(given) && length(given))
			override_records[key] = given.Copy()
	record["work_overrides"] = override_records

/datum/fortress_state/proc/work_details_load_record(list/record)
	QDEL_LIST(work_details)
	work_details = list()
	work_overrides = list()
	for(var/list/entry in record["work_details"])
		var/datum/work_detail/detail = new
		if(detail.from_list(entry))
			work_details[detail.name] = detail
		else
			qdel(detail)
	var/list/overrides = record["work_overrides"]
	if(islist(overrides))
		for(var/key in overrides)
			var/list/given = overrides[key]
			if(!islist(given))
				continue
			var/list/kept = list()
			for(var/labor in given)
				// JSON gives 1 and 0 back for what were TRUE and FALSE.
				if(labor in fortress_labors())
					kept[labor] = !!given[labor]
			if(length(kept))
				work_overrides["[key]"] = kept
	default_work_detail()

// ---- the verb -----------------------------------------------------------------------

/// Who may organise the fortress's work: the leader, the manager, or anyone while
/// the fortress has no living leader (the stockpile rule).
/mob/living/carbon/human/verb/fortress_work_details()
	set name = "Work Details"
	set category = "IC"
	set desc = "Say which dwarves may dig, farm, haul, work the workshops and go out."
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort.can_manage_stockpiles(src))
		to_chat(src, span_warning("Only the fortress's leader or manager sets the work details."))
		return
	var/datum/work_detail/detail = fort.default_work_detail()
	var/list/choices = list()
	for(var/labor in fortress_labors())
		choices["[capitalize(labor_text(labor))]: [work_detail_mode_text(detail.labor_mode(labor))]"] = labor
	var/choice = tgui_input_list(src, "Who does what in the fortress?", "Work details", choices + list("Make a named detail", "Remove a named detail", "Toggle a labor in a detail", "Set a detail's mode", "Tick a dwarf into a detail", "Set one dwarf's own work"))
	if(!choice || QDELETED(src) || !fort.can_manage_stockpiles(src))
		return
	if(choice in choices)
		var/labor = choices[choice]
		var/mode = tgui_input_list(src, "[capitalize(labor_text(labor))]: who does it?", "Work details", list(WORK_DETAIL_EVERYONE, WORK_DETAIL_ONLY, WORK_DETAIL_NOBODY))
		if(!mode || QDELETED(src) || !fort.can_manage_stockpiles(src))
			return
		fort.set_work_detail_mode(detail, mode, labor)
		to_chat(src, span_notice("[capitalize(labor_text(labor))]: [work_detail_mode_text(detail.labor_mode(labor))]."))
		return
	switch(choice)
		if("Make a named detail")
			var/name = tgui_input_text(src, "Name the detail.", "New work detail", "Mining", 32)
			if(!name || QDELETED(src) || !fort.can_manage_stockpiles(src))
				return
			var/labor = tgui_input_list(src, "What does this detail do?", "New work detail", fortress_labors())
			if(!labor || QDELETED(src) || !fort.can_manage_stockpiles(src))
				return
			var/datum/work_detail/made = fort.add_work_detail(name, list(labor))
			if(!made)
				to_chat(src, span_warning("That name is taken, or the fortress has as many details as it can keep."))
				return
			to_chat(src, span_notice("You make the [made.name] work detail: [labor_text(labor)], [work_detail_mode_text(made.mode)]."))
		if("Remove a named detail")
			var/datum/work_detail/chosen = pick_detail(fort)
			if(!chosen || QDELETED(src) || !fort.can_manage_stockpiles(src) || QDELETED(chosen) || fort.work_detail_named(chosen.name) != chosen)
				return
			var/removed_name = chosen.name
			if(!fort.remove_work_detail(chosen))
				to_chat(src, span_warning("The default detail cannot be removed."))
				return
			to_chat(src, span_notice("You remove the [removed_name] work detail."))
		if("Toggle a labor in a detail")
			var/datum/work_detail/chosen = pick_detail(fort)
			if(!chosen || QDELETED(src) || !fort.can_manage_stockpiles(src) || QDELETED(chosen) || fort.work_detail_named(chosen.name) != chosen)
				return
			if(chosen.name == WORK_DETAIL_DEFAULT)
				to_chat(src, span_warning("Change the default detail's labors using the per-labor entries above."))
				return
			var/labor = tgui_input_list(src, "[chosen.name]: toggle which labor?", "Work details", fortress_labors())
			if(!labor || QDELETED(src) || !fort.can_manage_stockpiles(src) || QDELETED(chosen) || fort.work_detail_named(chosen.name) != chosen)
				return
			if(!fort.toggle_work_detail_labor(chosen, labor))
				return
			to_chat(src, span_notice("[chosen.name] [labor in chosen.labors ? "now covers" : "no longer covers"] [labor_text(labor)]."))
		if("Set a detail's mode")
			var/datum/work_detail/chosen = pick_detail(fort)
			if(!chosen || QDELETED(src) || !fort.can_manage_stockpiles(src) || QDELETED(chosen) || fort.work_detail_named(chosen.name) != chosen)
				return
			if(chosen.name == WORK_DETAIL_DEFAULT)
				to_chat(src, span_warning("Change the default detail's modes using the per-labor entries above."))
				return
			var/mode = tgui_input_list(src, "[chosen.name]: who does its labors?", "Work details", list(WORK_DETAIL_EVERYONE, WORK_DETAIL_ONLY, WORK_DETAIL_NOBODY))
			if(!mode || QDELETED(src) || !fort.can_manage_stockpiles(src) || QDELETED(chosen) || fort.work_detail_named(chosen.name) != chosen)
				return
			if(!fort.set_work_detail_mode(chosen, mode))
				return
			to_chat(src, span_notice("[chosen.name]: [work_detail_mode_text(chosen.mode)]."))
		if("Tick a dwarf into a detail")
			var/datum/work_detail/chosen = pick_detail(fort)
			if(!chosen || QDELETED(src) || !fort.can_manage_stockpiles(src) || QDELETED(chosen) || fort.work_detail_named(chosen.name) != chosen)
				return
			var/list/dwarves = dwarves_by_name()
			var/mob/living/carbon/human/who = dwarves[tgui_input_list(src, "[chosen.name]: tick a dwarf in or out", "Work details", dwarves)]
			if(!who || QDELETED(src) || !fort.can_manage_stockpiles(src) || QDELETED(chosen) || fort.work_detail_named(chosen.name) != chosen || QDELETED(who))
				return
			fort.toggle_work_detail_member(chosen, who)
			to_chat(src, span_notice("[who.real_name] is [fortress_member_key(who) in chosen.members ? "now" : "no longer"] in the [chosen.name] detail."))
		if("Set one dwarf's own work")
			var/list/dwarves = dwarves_by_name()
			var/mob/living/carbon/human/who = dwarves[tgui_input_list(src, "Whose work?", "Work details", dwarves)]
			if(!who || QDELETED(src) || !fort.can_manage_stockpiles(src) || QDELETED(who))
				return
			var/labor = tgui_input_list(src, "Which kind of work?", "Work details", fortress_labors())
			if(!labor || QDELETED(src) || !fort.can_manage_stockpiles(src) || QDELETED(who))
				return
			var/answer = tgui_input_list(src, "[who.real_name]: [labor_text(labor)]?", "Work details", list("Let them", "Do not let them", "Follow the details"))
			if(!answer || QDELETED(src) || !fort.can_manage_stockpiles(src) || QDELETED(who))
				return
			fort.set_work_override(who, labor, answer == "Let them" ? TRUE : (answer == "Do not let them" ? FALSE : null))
			to_chat(src, span_notice("[who.real_name]: [labor_text(labor)] - [answer]."))

/// Picks one of the fortress's details.
/mob/living/carbon/human/proc/pick_detail(datum/fortress_state/fort)
	var/list/choices = list()
	for(var/name in fort.work_details)
		var/datum/work_detail/detail = fort.work_details[name]
		choices["[detail.name] - [work_detail_mode_text(detail.mode)]"] = detail
	return choices[tgui_input_list(src, "Which detail?", "Work details", choices)]

/// The fortress's living dwarves, name to mob.
/mob/living/carbon/human/proc/dwarves_by_name()
	var/list/choices = list()
	for(var/mob/living/carbon/human/H as anything in GLOB.dwarf_list)
		if(H.stat == DEAD)
			continue
		choices["[H.real_name][H.client ? " (played)" : ""]"] = H
	return choices

// Fortress wealth, after Dwarf Fortress's created wealth.
//
// Each thing the fortress makes adds its worth: its material's value times a
// quality multiplier. The total, kept on GLOB.fortress, counts toward the
// fortress's title and decides when migrant waves come. It only ever grows;
// losing things does not lower it.

/// Quality multipliers for grades 1 to 6, as Dwarf Fortress values quality levels.
#define FORTRESS_GRADE_MULTIPLIERS list(1, 2, 3, 4, 5, 12)

/// How many times its plain worth a thing of grade is worth.
/proc/grade_worth(grade)
	var/static/list/multipliers = FORTRESS_GRADE_MULTIPLIERS
	return multipliers[clamp(grade || 1, 1, length(multipliers))]

/// Worth of one object made of its materials at its grade.
/proc/fortress_item_value(obj/O)
	var/base = 0
	if(islist(O.materials))
		for(var/part in O.materials)
			var/datum/material/M = get_material(O.materials[part])
			base += M ? M.value : 1
	else if(O.materials)
		var/datum/material/M = get_material(O.materials)
		base = M ? M.value : 1
	base = max(base, 1)
	var/obj/item/item = O
	if(istype(item))
		base += item.craft_value
	var/value = base * grade_worth(O.grade)
	if(isstack(O))
		var/obj/item/stack/S = O
		value *= S.amount
	else if(istype(item))
		var/obj/item/clothing/garment = O
		if(istype(garment))
			value *= garment.wear_share()
		value += item.gem_value()
	return value

/// Adds the worth of a newly made object to the fortress's created wealth.
/proc/record_created_wealth(obj/O)
	if(QDELETED(O))
		return
	GLOB.fortress.add_created_wealth(fortress_item_value(O))
	GLOB.fortress.on_item_made(O)

/// A word for how rich the fortress is, for players.
/proc/fortress_wealth_words()
	switch(GLOB.fortress.created_wealth)
		if(0 to 399)
			return "a poor camp"
		if(400 to 1499)
			return "a modest hold"
		if(1500 to 3999)
			return "a prosperous fortress"
		if(4000 to 9999)
			return "a wealthy fortress"
		else
			return "a fabulously rich fortress"

/datum/action/check_fortress_wealth
	name = "Appraise the fortress"
	button_icon_state = "message"

/datum/action/check_fortress_wealth/Trigger()
	. = ..()
	if(!.)
		return FALSE
	var/datum/fortress_state/fort = GLOB.fortress
	to_chat(owner, span_notice("By the work done so far this is [fortress_wealth_words()], worth about [round(fort.created_wealth)]. It is \a [fort.title_name()] of [fort.population()] dwarves. Wealth draws migrants, and goblins. [fort.positions_words()] [fort.caravan_words()]"))

#undef FORTRESS_GRADE_MULTIPLIERS

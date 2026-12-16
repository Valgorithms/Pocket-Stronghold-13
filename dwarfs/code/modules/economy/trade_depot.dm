// The trade depot, after Dwarf Fortress's trade depot (NPC economy step E1).
//
// One depot per fortress. Caravans park beside it (caravan.dm). Goods to sell are
// hauled onto the depot's tile or the eight tiles around it, loose or in crates.
// The trade window lists them beside the caravan's goods; values show as well as
// the trader's appraisal allows:
// - up to novice: a guess to the nearest 50, marked "~" and "?"
// - adequate and competent: to the nearest 10, marked "~"
// - proficient and better: exact
//
// The merchants' mood shows how the deal stands for them: red refuses, yellow is
// barely fair, green is a good deal.

GLOBAL_LIST_EMPTY(trade_depots)

/// A value as a trader with this appraisal level sees it.
/proc/appraised_value_text(value, level)
	value = round(value)
	if(value <= 0)
		return "0"
	if(level >= SKILL_LEVEL_PROFICIENT)
		return "[value]"
	if(level >= SKILL_LEVEL_ADEQUATE)
		return "~[max(round(value, 10), 10)]"
	return "~[max(round(value, 50), 50)]?"

/// How the merchants feel about a deal: "bad", "average" or "good".
/proc/trade_mood(given, taken)
	if(given < taken)
		return "bad"
	if(given < taken * 1.1)
		return "average"
	return "good"

/obj/structure/trade_depot
	name = "trade depot"
	desc = "Where caravans park and trade. Put goods to sell on the depot or the tiles around it, loose or in crates."
	icon = 'dwarfs/icons/structures/sign.dmi'
	icon_state = "sign"
	anchored = TRUE
	density = TRUE
	materials = /datum/material/wood/pine/treated

/obj/structure/trade_depot/Initialize(mapload)
	. = ..()
	GLOB.trade_depots += src

/obj/structure/trade_depot/Destroy()
	GLOB.trade_depots -= src
	return ..()

/obj/structure/trade_depot/examine(mob/user)
	. = ..()
	. += "<br>[GLOB.fortress.caravan_words()]"

/obj/structure/trade_depot/attack_hand(mob/user)
	. = ..()
	if(.)
		return
	ui_interact(user)

/obj/structure/trade_depot/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_TradeDepot", name)
		ui.open()
		ui.set_autoupdate(TRUE)

/obj/structure/trade_depot/ui_data(mob/user)
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/caravan/C = fort.caravan
	var/level = user.get_skill_level(/datum/skill/appraisal)
	var/list/data = list()
	data["caravan"] = C ? C.civ_name : null
	data["status"] = fort.caravan_words()
	data["appraisal"] = SSskills.level_names[level]
	var/mob/broker = fort.position_holder(FORTRESS_POSITION_BROKER)
	data["broker"] = broker ? broker.real_name : null
	data["can_trade"] = !!(C && fort.may_trade(user))
	if(!C)
		return data
	data["leaves_in"] = DisplayTimeText(max(C.leaves_at - world.time, 0))
	var/list/ours = list()
	for(var/obj/item/I as anything in fort.depot_goods())
		var/ref = REF(I)
		ours += list(list("ref" = ref, "name" = I.name, "value" = appraised_value_text(fortress_item_value(I), level), "offered" = !!C.offered[ref]))
	data["ours"] = ours
	var/list/theirs = list()
	var/list/supplies = embark_supplies()
	for(var/id in C.stock)
		theirs += list(list("id" = id, "name" = supplies[id][1], "have" = C.stock[id], "wanted" = C.wanted[id] || 0, "value" = appraised_value_text(caravan_good_value(id), level)))
	data["theirs"] = theirs
	var/list/values = fort.deal_values()
	data["given"] = appraised_value_text(values[1], level)
	data["taken"] = appraised_value_text(values[2], level)
	data["mood"] = trade_mood(values[1], values[2])
	return data

/obj/structure/trade_depot/ui_act(action, params)
	. = ..()
	if(.)
		return
	var/mob/user = usr
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/caravan/C = fort.caravan
	if(!C || !fort.may_trade(user))
		return FALSE
	switch(action)
		if("offer")
			var/ref = "[params["ref"]]"
			if(C.offered[ref])
				C.offered -= ref
				return TRUE
			for(var/obj/item/I as anything in fort.depot_goods())
				if(REF(I) == ref)
					C.offered[ref] = WEAKREF(I)
					return TRUE
		if("want")
			var/id = "[params["id"]]"
			if(!C.stock[id])
				return FALSE
			var/count = clamp(round(text2num("[params["count"]]")), 0, C.stock[id])
			if(count)
				C.wanted[id] = count
			else
				C.wanted -= id
			return TRUE
		if("clear")
			C.offered.Cut()
			C.wanted.Cut()
			return TRUE
		if("trade")
			return fort.make_trade(user)
	return FALSE

/obj/structure/blueprint/trade_depot
	name = "trade depot blueprint"
	desc = "Where caravans park and trade. A fortress needs only one."
	target_structure = /obj/structure/trade_depot
	reqs = list(/obj/item/stack/sheet/planks=10, /obj/item/stack/sheet/stone=10)
	cat = BLUEPRINT_CAT_CONSTRUCTION
	build_exp = 120

/obj/structure/blueprint/trade_depot/can_build(mob/user)
	. = ..()
	if(. && fortress_trade_depot())
		to_chat(user, span_warning("The fortress already has a trade depot."))
		return FALSE

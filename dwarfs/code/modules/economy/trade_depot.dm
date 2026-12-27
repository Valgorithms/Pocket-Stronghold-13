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
// The deal's colour shows how it stands for the merchants: red refuses, yellow is
// barely enough, green is a good deal. The rules are in trading.dm.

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

/// How the merchants feel about a deal when they want margin profit: "bad"
/// (refused), "average" (barely enough) or "good".
/proc/trade_mood(given, taken, margin = 0)
	if(taken <= 0)
		return given > 0 ? "good" : null
	var/profit = (given - taken) / taken
	if(profit < margin && profit < 0.5)
		return "bad"
	if(profit < margin + 0.1)
		return "average"
	return "good"

/// The merchants' mood as words.
/proc/caravan_mood_words(mood)
	switch(mood)
		if(-INFINITY to -3)
			return "angry"
		if(-2 to -1)
			return "annoyed"
		if(0 to 2)
			return "calm"
		if(3 to 6)
			return "pleased"
	return "delighted"

/obj/structure/trade_depot
	name = "trade depot"
	desc = "Where caravans park and trade. Put goods to sell on the depot or the tiles around it, loose or in crates."
	icon = 'dwarfs/icons/structures/trade.dmi'
	icon_state = "depot"
	pixel_x = -16
	base_pixel_x = -16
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
	data["partners"] = fort.partners_data(user)
	if(!C)
		return data
	data["leaves_in"] = DisplayTimeText(max(C.leaves_at - world.time, 0), 1)
	data["home"] = C.home
	data["merchant_mood"] = caravan_mood_words(C.mood)
	data["relations"] = fort.caravan_relations()
	data["race"] = race_plural(C.race)
	var/list/ours = list()
	var/list/counter_names = list()
	for(var/obj/item/I as anything in fort.depot_goods())
		var/ref = REF(I)
		var/note = I.stolen_goods ? "stolen" : (I.foreign_goods ? "from [I.foreign_goods]" : null)
		var/category = trade_category(I)
		ours += list(list("ref" = ref, "name" = I.name, "value" = appraised_value_text(fort.trade_value_of(I), level), "weight" = trade_weight(I), "offered" = !!C.offered[ref], "note" = note, "wanted" = !!(category && (category in C.wants))))
		if(C.counter[ref])
			counter_names += I.name
	data["ours"] = ours
	data["counter"] = counter_names
	var/list/theirs = list()
	var/list/supplies = embark_supplies()
	for(var/id in C.stock)
		theirs += list(list("id" = id, "name" = supplies[id][1], "have" = C.stock[id], "wanted" = C.wanted[id] || 0, "value" = appraised_value_text(fort.caravan_price(id), level), "weight" = caravan_good_weight(id), "requested" = C.requests[id] || 0))
	data["theirs"] = theirs
	var/list/values = fort.deal_values()
	data["given"] = appraised_value_text(values[1], level)
	data["taken"] = appraised_value_text(values[2], level)
	data["mood"] = trade_mood(values[1], values[2], fort.trade_margin(user))
	data["load"] = C.load() - values[4] + values[3]
	data["capacity"] = C.capacity
	data["wants"] = C.wants
	data["liaison"] = C.liaison
	if(C.liaison)
		data["signed"] = C.signed
		data["can_agree"] = !!fort.may_agree(user)
		data["news"] = fort.liaison_news()
		var/list/draft = list()
		for(var/id in supplies)
			draft += list(list("id" = id, "name" = supplies[id][1], "category" = supplies[id][2], "level" = C.draft[id] || 0))
		data["draft"] = draft
	return data

/obj/structure/trade_depot/ui_act(action, params)
	. = ..()
	if(.)
		return
	var/mob/user = usr
	var/datum/fortress_state/fort = GLOB.fortress
	var/datum/caravan/C = fort.caravan
	if(action == "messenger")
		return fort.send_messenger(user, "[params["civ"]]")
	if(action == "tribute")
		return fort.demand_tribute(user, "[params["civ"]]")
	if(action == "release_tribute")
		return fort.release_tribute(user, "[params["civ"]]")
	if(!C)
		return FALSE
	switch(action)
		if("request")
			var/raw_level = text2num("[params["level"]]")
			if(!isnum(raw_level))
				return FALSE
			return fort.set_draft_request(user, "[params["id"]]", raw_level)
		if("sign")
			return fort.sign_agreement(user)
	if(!fort.may_trade(user))
		return FALSE
	if(action != "accept_counter")
		C.counter.Cut()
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
			var/raw_count = text2num("[params["count"]]")
			if(!isnum(raw_count))
				return FALSE
			var/count = clamp(round(raw_count), 0, C.stock[id])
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
			fort.make_trade(user)
			return TRUE
		if("accept_counter")
			fort.accept_counteroffer(user)
			return TRUE
		if("reject_counter")
			return TRUE
		if("gift")
			return fort.give_gift(user)
		if("seize")
			return fort.seize_goods(user)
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

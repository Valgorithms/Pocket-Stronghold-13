// The windows of a running adventure: talking to somebody (tgui "_AdventureTalk") and
// the party's log (tgui "_AdventureLog"), with the verbs and the click that open them.

/// How near you stand to talk and trade.
#define ADVENTURE_TALK_RANGE 3

/// A click with an empty hand on help intent. TRUE when it opened the talk window.
/mob/living/carbon/human/proc/adventure_talk_click(mob/living/carbon/human/user)
	if(!GLOB.adventure || !istype(user) || user == src || user.a_intent != INTENT_HELP || stat != CONSCIOUS)
		return FALSE
	if(!adventure_role && !(src in GLOB.adventure.companions))
		return FALSE
	var/datum/adventure_talk/talk = new(user, src)
	talk.ui_interact(user)
	return TRUE

/mob/living/carbon/human/verb/adventure_talk_to(mob/living/carbon/human/H as mob in view(3))
	set name = "Talk To"
	set category = "IC"
	if(!istype(H) || !H.adventure_talk_click(src))
		to_chat(src, span_notice("[H == src ? "You mutter to yourself" : "They have nothing to say"]."))

/mob/living/carbon/human/verb/adventure_log_verb()
	set name = "Adventure Log"
	set category = "IC"
	if(!GLOB.adventure)
		to_chat(src, span_notice("You are not on an adventure. Begin one from the Fortress Menu in the lobby."))
		return
	var/datum/adventure_log/log = new(src)
	log.ui_interact(src)

// ---- talking ---------------------------------------------------------------------

/datum/adventure_talk
	var/mob/living/carbon/human/user
	var/mob/living/carbon/human/other

/datum/adventure_talk/New(mob/living/carbon/human/user, mob/living/carbon/human/other)
	src.user = user
	src.other = other

/datum/adventure_talk/Destroy()
	user = null
	other = null
	return ..()

/datum/adventure_talk/ui_close(mob/user)
	qdel(src)

/datum/adventure_talk/ui_state(mob/user)
	return GLOB.conscious_state

/datum/adventure_talk/ui_status(mob/M, datum/ui_state/state)
	if(M != user || QDELETED(other) || other.stat != CONSCIOUS || !GLOB.adventure)
		return UI_CLOSE
	if(get_dist(user, other) > ADVENTURE_TALK_RANGE || user.z != other.z || !same_storey(user, other))
		return UI_CLOSE
	return ..()

/datum/adventure_talk/ui_interact(mob/M, datum/tgui/ui)
	ui = SStgui.try_update_ui(M, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(M, src, "_AdventureTalk", other.real_name)
		ui.open()

/datum/adventure_talk/proc/role()
	return other.adventure_role?["role"]

/// What they say first.
/datum/adventure_talk/proc/greeting()
	var/datum/adventure_state/A = GLOB.adventure
	if(!role())
		return other.adventure_waiting ? "I'll be right here." : "Lead on."
	switch(role())
		if("leader")
			return A.renown >= 10 ? "Word of your deeds came ahead of you. Welcome to [A.place["name"]]." : "Welcome to [A.place["name"]]. We could use a strong arm."
		if("trader")
			return "Have a look. I buy, too."
		if("guard")
			return "Keep your weapons sheathed inside [A.place["name"]]."
		if("wanderer")
			return "I have seen enough of this place. Going anywhere?"
		if("retired adventurer")
			return "I walked the roads once, like you."
	return "Good day, traveller."

/datum/adventure_talk/ui_data(mob/M)
	var/datum/adventure_state/A = GLOB.adventure
	var/list/data = list(
		"name" = other.real_name,
		"role" = role() ? A.role_name(role()) : "companion",
		"greeting" = greeting(),
		"coin" = A.coin,
		"rumours" = role() ? A.rumours : list(),
		"quests" = list(),
		"goods" = list(),
		"companion" = !role(),
		"waiting" = other.adventure_waiting ? TRUE : FALSE,
		"hire" = role() == "wanderer" ? A.hire_price() : null)
	if(role() == "leader")
		var/list/quest_data = list()
		for(var/list/quest in A.quests)
			if(A.quest_home_here(quest) && quest["state"] != "paid")
				quest_data += list(list("id" = quest["id"], "text" = quest["text"], "state" = quest["state"], "coin" = quest["coin"],
					"missing" = quest["kind"] == "recover" && quest["state"] == "done" && !A.carried_heirloom(quest["id"])))
		for(var/list/quest in A.offers)
			if(!A.quest_by_id(quest["id"]))
				quest_data += list(list("id" = quest["id"], "text" = quest["text"], "state" = "offered", "coin" = quest["coin"], "missing" = FALSE))
		data["quests"] = quest_data
		var/letters = 0
		for(var/list/quest in A.quests)
			if(quest["kind"] == "letter" && quest["state"] == "open" && A.quest_here(quest))
				letters++
		data["letters"] = letters
	if(role() == "trader")
		var/list/goods = adventure_goods()
		var/list/good_data = list()
		for(var/id in goods)
			good_data += list(list("id" = id, "name" = goods[id][1], "category" = goods[id][2], "price" = adventure_good_price(id)))
		data["goods"] = good_data
		var/obj/item/held = user.get_active_held_item()
		data["held"] = held ? held.name : null
		data["held_price"] = adventure_sell_price(held)
	return data

/datum/adventure_talk/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	var/datum/adventure_state/A = GLOB.adventure
	switch(action)
		if("accept")
			return role() == "leader" && A.accept_quest(params["id"])
		if("report")
			var/list/quest = A.quest_by_id(params["id"])
			return role() == "leader" && quest && A.pay_quest(quest)
		if("letters")
			return role() == "leader" && A.deliver_letters()
		if("buy")
			var/id = params["id"]
			if(role() != "trader" || !(id in adventure_goods()))
				return FALSE
			var/price = adventure_good_price(id)
			if(A.coin < price)
				to_chat(user, span_warning("The party's purse holds only [A.coin] coins."))
				return FALSE
			A.coin -= price
			var/obj/item/I = adventure_make_good(id, get_turf(user))
			user.put_in_hands(I)
			to_chat(user, span_notice("You buy [I] for [price] coins."))
			return TRUE
		if("sell")
			var/obj/item/held = user.get_active_held_item()
			var/price = adventure_sell_price(held)
			if(role() != "trader" || !price || !user.temporarilyRemoveItemFromInventory(held))
				return FALSE
			A.coin += price
			to_chat(user, span_notice("You sell [held] for [price] coins."))
			qdel(held)
			return TRUE
		if("hire")
			var/refusal = A.hire(other)
			if(refusal)
				to_chat(user, span_warning(refusal))
			return TRUE
		if("wait")
			if(role())
				return FALSE
			other.adventure_waiting = !other.adventure_waiting
			return TRUE
	return FALSE

// ---- the log -----------------------------------------------------------------------

/datum/adventure_log
	var/mob/living/carbon/human/user

/datum/adventure_log/New(mob/living/carbon/human/user)
	src.user = user

/datum/adventure_log/Destroy()
	user = null
	return ..()

/datum/adventure_log/ui_close(mob/user)
	qdel(src)

/datum/adventure_log/ui_state(mob/user)
	return GLOB.always_state

/datum/adventure_log/ui_status(mob/M, datum/ui_state/state)
	return M == user && GLOB.adventure ? UI_INTERACTIVE : UI_CLOSE

/datum/adventure_log/ui_interact(mob/M, datum/tgui/ui)
	ui = SStgui.try_update_ui(M, src, ui)
	if(!ui && !QDELETED(src))
		ui = new(M, src, "_AdventureLog", "Adventure Log")
		ui.open()

/datum/adventure_log/ui_data(mob/M)
	var/datum/adventure_state/A = GLOB.adventure
	var/list/members = list()
	for(var/mob/living/carbon/human/H as anything in (A.living_members() + A.companions))
		var/companion = (H in A.companions)
		members += list(list("name" = H.real_name, "trade" = companion ? "companion" : H.fortress_profession, "player" = companion ? null : H.fortress_owner,
			"health" = clamp(round(H.health / H.maxHealth * 100), 0, 100), "played" = H.client ? TRUE : FALSE))
	var/list/quest_data = list()
	for(var/list/quest in A.quests)
		if(quest["state"] != "paid")
			quest_data += list(list("id" = quest["id"], "text" = quest["text"], "state" = quest["state"], "place" = quest["place"], "x" = quest["x"], "y" = quest["y"], "home" = quest["home"], "coin" = quest["coin"]))
	return list(
		"place" = A.place["name"],
		"about" = A.place["text"],
		"date" = GLOB.fortress.date_text(),
		"coin" = A.coin,
		"renown" = A.renown,
		"members" = members,
		"foes" = A.is_settlement() ? 0 : length(A.note_foes()) && counterlist_sum(A.note_foes()),
		"quests" = quest_data,
		"may_lead" = A.may_lead(user),
		"set_out_refusal" = A.set_out_refusal(user),
		"can_retire" = A.is_settlement() && !!A.party[user.ckey] && !A.leaving)

/datum/adventure_log/ui_act(action, list/params)
	. = ..()
	if(.)
		return
	switch(action)
		if("set_out")
			return GLOB.adventure.set_out(user)
		if("retire")
			INVOKE_ASYNC(src, PROC_REF(retire_prompt))
			return TRUE
	return FALSE

/datum/adventure_log/proc/retire_prompt()
	var/mob/living/carbon/human/H = user
	if(tgui_alert(H, "Settle down in [GLOB.adventure.place["name"]] for good? [H.real_name] stays here and you leave the party.", "Retire", list("Settle down", "Cancel")) != "Settle down")
		return
	if(!QDELETED(H) && H.client && GLOB.adventure.bodies[H.ckey] == H)
		GLOB.adventure.retire(H)

#undef ADVENTURE_TALK_RANGE

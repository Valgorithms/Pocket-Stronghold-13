// Trading with another player: what the shared core's trade table (core/core/modules/trade/trade_table.dm) asks of Pocket Stronghold.

/mob/living/carbon/human/verb/trade_with()
	set name = "Trade"
	set desc = "Offer to swap things. Nothing changes hands until you both agree."
	set category = null
	set src in oview(1)

	if(ishuman(usr))
		trade_desk().ask(usr, src)

/datum/core_hooks/ps13/trade_refusal(mob/M, mob/other)
	var/mob/living/carbon/human/H = M
	var/mob/living/carbon/human/them = other
	if(!istype(H) || !istype(them) || QDELETED(H) || QDELETED(them))
		return "You can't trade with that."
	if(H.stat || H.incapacitated())
		return "You can't trade like this."
	if(them.stat || them.incapacitated() || (!them.client && !ps13_discord_watch_for_mob(them)))
		return "[them] doesn't answer."
	if(!within_reach(H, them))
		return "You need to stand next to [them] to trade."
	return null

/// What H holds, has in the pockets and keeps in open bags. What is worn has to be taken off first.
/datum/core_hooks/ps13/trade_goods(mob/M)
	. = list()
	var/mob/living/carbon/human/H = M
	if(!istype(H))
		return
	var/list/bags = list()
	for(var/obj/item/I in (H.held_items + H.get_equipped_items(TRUE)))
		if(!(I.item_flags & ABSTRACT) && !HAS_TRAIT(I, TRAIT_NODROP) && (H.is_holding(I) || I == H.l_store || I == H.r_store))
			. |= I
		if(I.GetComponent(/datum/component/storage))
			bags |= I
	for(var/obj/item/bag as anything in bags)
		var/datum/component/storage/ST = bag.GetComponent(/datum/component/storage)
		if(ST.locked)
			continue
		for(var/obj/item/I in ST.real_location())
			if(I.invisibility <= H.see_invisible && !HAS_TRAIT(I, TRAIT_NODROP))
				. |= I

/// What lies in a thing that holds things, for its name in a trade: " with bread, rope and 2 more".
/proc/trade_inside(obj/item/bag)
	if(!bag.GetComponent(/datum/component/storage))
		return ""
	var/list/names = list()
	for(var/obj/item/I in bag)
		names += I.name
	if(!length(names))
		return " (empty)"
	var/more = length(names) - 3
	if(more > 1)
		names.Cut(4)
		names += "[more] more"
	return " with [english_list(names)]"

/datum/core_hooks/ps13/trade_name(atom/movable/thing)
	var/obj/item/stack/stack = thing
	return "[istype(stack) ? "[stack.amount] " : ""][thing.name][isitem(thing) ? trade_inside(thing) : ""]"

/datum/core_hooks/ps13/trade_words(list/offer)
	var/list/names = list()
	for(var/thing in offer)
		names += trade_name(thing)
	return english_list(names, "nothing")

/datum/core_hooks/ps13/trade_take(mob/M, atom/movable/thing)
	var/obj/item/I = thing
	if(QDELETED(I) || !istype(I))
		return FALSE
	if(I.loc == M)
		if(!M.temporarilyRemoveItemFromInventory(I) || QDELETED(I))
			return FALSE
		I.moveToNullspace()
		return TRUE
	var/datum/component/storage/ST = I.loc?.GetComponent(/datum/component/storage)
	if(!ST || !ST.remove_from_storage(I, null))
		return FALSE
	ST._removal_reset(I) // it goes on to somebody, and doesn't end here
	return !QDELETED(I)

/datum/core_hooks/ps13/trade_give(mob/M, atom/movable/thing)
	var/obj/item/I = thing
	var/mob/living/carbon/human/H = M
	if(QDELETED(I) || !istype(H))
		return
	if(length(H.get_empty_held_indexes()) && H.put_in_hands(I))
		return
	for(var/obj/item/bag in (H.get_equipped_items(TRUE) + H.held_items))
		if(bag != I && SEND_SIGNAL(bag, COMSIG_TRY_STORAGE_INSERT, I, null, TRUE, FALSE) && I.loc == bag)
			return
	if(!H.put_in_hands(I) && !QDELETED(I) && isturf(I.loc) && storey_of(I) != storey_of(H))
		I.set_storey(storey_of(H))

/datum/core_hooks/ps13/trade_shown(mob/A, mob/B, list/from_a, list/from_b)
	var/mob/living/carbon/human/H = A
	if(istype(H))
		H.limb_trade(B, length(from_a) ? from_a[1] : null, length(from_b) ? from_b[1] : null)

/datum/core_hooks/ps13/trade_done(mob/A, mob/B, words_a, words_b)
	log_game("Trade at [AREACOORD(A)]: [key_name(A)] gave [words_a]; [key_name(B)] gave [words_b].")

/datum/core_hooks/ps13/trade_window(mob/M, html)
	var/datum/discord_watch/W = ps13_discord_watch_for_mob(M)
	if(!W)
		..()
	else if(html)
		W.open_page("trade", "Trade", 440, 480, html, FALSE, null, REF(trade_desk()))
	else
		discord_activity().close_window(W, "trade")

/datum/discord_activity/ps13/page_item(datum/discord_watch/W, atom/movable/thing)
	. = page_thing(W, thing)
	.[3] += trade_inside(thing)

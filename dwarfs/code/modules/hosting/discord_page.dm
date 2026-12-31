/*
 * The browser page's side tabs (core/tools/discord_activity/public/frame.js), as Pocket Stronghold fills them in.
 *
 * page_frame() names the tabs, page_panel() says what stands in the open one, page_act() does what was chosen there.
 * The page draws the blocks and has tabs of its own for what lies nearby, every command and its settings.
 */

/datum/discord_watch/ps13
	/// The part of the body the Body tab tells about, and the kind of gestures the Moves tab lists.
	var/page_zone = BODY_ZONE_CHEST
	var/page_gestures = "Face"

/// Parts of the page's body figure that belong to each part of the body.
/proc/ps13_page_figure(zone)
	var/static/list/parts = list(
		BODY_ZONE_HEAD = list("head"),
		BODY_ZONE_PRECISE_EYES = list("eyes"),
		BODY_ZONE_PRECISE_MOUTH = list("mouth"),
		BODY_ZONE_CHEST = list("chest"),
		BODY_ZONE_PRECISE_GROIN = list("groin"),
		BODY_ZONE_R_ARM = list("right arm"),
		BODY_ZONE_PRECISE_R_HAND = list("right hand"),
		BODY_ZONE_L_ARM = list("left arm"),
		BODY_ZONE_PRECISE_L_HAND = list("left hand"),
		BODY_ZONE_R_LEG = list("right leg"),
		BODY_ZONE_PRECISE_R_FOOT = list("right foot"),
		BODY_ZONE_L_LEG = list("left leg"),
		BODY_ZONE_PRECISE_L_FOOT = list("left foot"),
	)
	return zone ? parts[zone] : parts

/// Where each worn thing hangs around the figure: slot, name, place on a sheet 300 wide and 290 high, and what it covers.
/proc/ps13_page_slots()
	var/static/list/slots = list(
		list(ITEM_SLOT_EARS, "Ears", list(32, 2), null),
		list(ITEM_SLOT_EYES, "Eyes", list(81, 2), null),
		list(ITEM_SLOT_MASK, "Mask", list(179, 2), list("head")),
		list(ITEM_SLOT_HEAD, "Head", list(130, 2), list("head")),
		list(ITEM_SLOT_NECK, "Neck", list(228, 2), null),
		list(ITEM_SLOT_GLOVES, "Gloves", list(4, 58), list("right hand", "left hand")),
		list(ITEM_SLOT_SUITSTORE, "Suit storage", list(64, 58), null),
		list(ITEM_SLOT_BACK, "Back", list(196, 58), null),
		list(ITEM_SLOT_ICLOTHING, "Uniform", list(196, 148), list("chest", "groin", "right arm", "left arm", "right leg", "left leg")),
		list(ITEM_SLOT_OCLOTHING, "Suit", list(256, 58), list("chest", "groin")),
		list(ITEM_SLOT_BELT, "Belt", list(64, 148), null),
		list(ITEM_SLOT_RPOCKET, "Right pocket", list(64, 196), null),
		list(ITEM_SLOT_LPOCKET, "Left pocket", list(196, 196), null),
		list(ITEM_SLOT_FEET, "Shoes", list(64, 244), list("right foot", "left foot")),
	)
	return slots

/datum/discord_activity/ps13/page_frame(datum/discord_watch/W, mob/M)
	if(fortress_lobby() || !ishuman(M) || M.stat == DEAD)
		return null
	var/static/list/frame = list(
		"tabs" = list(
			list("id" = "bag", "name" = "Bag"),
			list("id" = "worn", "name" = "Worn"),
			list("id" = "fight", "name" = "Fight"),
			list("id" = "body", "name" = "Body"),
			list("id" = "moves", "name" = "Moves"),
			list("id" = "work", "name" = "Work"),
			list("id" = "fortress", "name" = "Fortress"),
			list("id" = "rest", "name" = "Rest"),
		),
		"channels" = list(
			list("Speech", list("say", "emote", "name")),
			list("Fights", list("danger", "userdanger", "warning")),
			list("OOC", list("ooc", "looc")),
		),
	)
	return frame

/datum/discord_activity/ps13/page_panel(datum/discord_watch/W, mob/M, panel)
	var/mob/living/carbon/human/H = M
	if(!page_frame(W, M))
		return null
	switch(panel)
		if("bag")
			return page_bag(W, H)
		if("worn")
			return list(list("kind" = "doll", "use" = "worn", "slots" = page_worn(W, H)), list("kind" = "note", "text" = "Click a thing to use what you hold on it. With an empty hand, the click opens it or takes it off. Click a slot marked Here to put on what you hold."))
		if("fight")
			return page_fight(H)
		if("body")
			return page_body(W, H)
		if("moves")
			return page_moves(W, H)
		if("work")
			return page_work(H)
		if("fortress")
			return page_fortress(H)
		if("rest")
			return page_rest(W, H)
	return null

/// A thing as the page's boxes take it.
/datum/discord_activity/ps13/proc/page_thing(datum/discord_watch/W, obj/item/I, held = FALSE)
	prepare_atom(I)
	var/obj/item/stack/stack = I
	return list(W.menu_id(I), W.dump.app_index(I, I.appearance), "[I.name]", istype(stack) ? stack.amount : 1, held ? 1 : 0)

/// What H carries that holds things: the worn first, then what is in hand.
/datum/discord_activity/ps13/proc/page_bags(mob/living/carbon/human/H)
	. = list()
	for(var/obj/item/I in (H.get_equipped_items(TRUE) + H.held_items))
		if(I.GetComponent(/datum/component/storage))
			. |= I

/datum/discord_activity/ps13/proc/page_bag(datum/discord_watch/W, mob/living/carbon/human/H)
	. = list()
	var/obj/item/active = H.get_active_held_item()
	var/list/hands = list()
	var/list/free = list() // the empty hands, so that a thing can be dragged onto their places
	for(var/index in 1 to length(H.held_items))
		var/obj/item/I = H.held_items[index]
		var/atom/movable/screen/place = H.hud_used?.hand_slots["[index]"]
		if(I)
			hands += list(page_thing(W, I, I == active))
		else if(place)
			free += W.menu_id(place)
	. += list(list("kind" = "bag", "title" = "Hands", "items" = hands, "places" = length(H.held_items), "free" = free))
	for(var/obj/item/bag as anything in page_bags(H))
		var/datum/component/storage/ST = bag.GetComponent(/datum/component/storage)
		var/atom/inside = ST.real_location()
		var/list/items = list()
		for(var/obj/item/I in inside)
			if(I.invisibility <= H.see_invisible)
				items += list(page_thing(W, I))
		. += list(list("kind" = "bag", "title" = "[bag.name]", "items" = items, "places" = ST.max_items, "id" = W.menu_id(bag)))
		if(active && active != bag && ST.can_be_inserted(active, TRUE, H))
			. += list(list("kind" = "act", "text" = "Put [active.name] in", "part" = "stow", "value" = W.menu_id(bag)))
	. += list(list("kind" = "presses", "title" = "With your hands", "groups" = list("Hands")))

/datum/discord_activity/ps13/page_carried(datum/discord_watch/W, mob/M)
	var/mob/living/carbon/human/H = M
	if(!istype(H))
		return null
	var/list/things = list()
	var/obj/item/active = H.get_active_held_item()
	var/obj/item/other = H.get_inactive_held_item()
	for(var/obj/item/I in list(active, other))
		things += list(list(W.menu_id(I), "[I.name]", "hand"))
	for(var/obj/item/bag as anything in page_bags(H))
		var/datum/component/storage/ST = bag.GetComponent(/datum/component/storage)
		for(var/obj/item/I in ST.real_location())
			if(I.invisibility <= H.see_invisible)
				things += list(list(W.menu_id(I), "[I.name]", "bag"))
	for(var/obj/item/I in H.get_equipped_items(TRUE))
		things += list(list(W.menu_id(I), "[I.name]", "worn"))
	return list("hands" = list(active ? W.menu_id(active) : 0, other ? W.menu_id(other) : 0), "things" = things)

/datum/discord_activity/ps13/proc/page_worn(datum/discord_watch/W, mob/living/carbon/human/H)
	. = list()
	var/obj/item/active = H.get_active_held_item()
	for(var/list/row as anything in ps13_page_slots())
		var/slot = row[1]
		var/obj/item/I = H.get_item_by_slot(slot)
		. += list(list(slot, row[2], row[3], row[4], I ? page_thing(W, I) : null, (!I && active?.mob_can_equip(H, null, slot, TRUE)) ? 1 : 0, 0, 0))
	for(var/side in list("right", "left"))
		var/index = side == "right" ? 2 : 1
		var/obj/item/I = H.held_items[index]
		var/atom/movable/screen/place = H.hud_used?.hand_slots["[index]"]
		. += list(list("[side] hand", "[capitalize(side)] hand", list(side == "right" ? 4 : 256, 148), null, I ? page_thing(W, I, index == H.active_hand_index) : null, 0, index == H.active_hand_index ? 2 : 1, place ? W.menu_id(place) : 0))

/datum/discord_activity/ps13/proc/page_fight(mob/living/carbon/human/H)
	var/static/list/intents = list(
		list(INTENT_HELP, "Help", "Touch, use and help without harm"),
		list(INTENT_DISARM, "Disarm", "Shove people, or knock things from their hands"),
		list(INTENT_GRAB, "Grab", "Take hold of people"),
		list(INTENT_HARM, "Harm", "Strike to hurt"),
	)
	var/list/zones = list()
	for(var/zone in ps13_page_figure())
		zones += list(list(zone, parse_zone(zone), ps13_page_figure(zone)))
	return list(
		list("kind" = "beside", "blocks" = list(
			list(list("kind" = "title", "text" = "Aim for"), list("kind" = "doll", "use" = "aim", "zones" = zones, "on" = H.zone_selected)),
			list(
				list("kind" = "set", "title" = "Intent", "part" = "intent", "options" = intents, "on" = H.a_intent),
				list("kind" = "presses", "title" = "Now", "groups" = list("Fighting"), "ids" = list("attack", "throw", "resist", "face", "run")),
			),
		)),
	)

/// Says what is wrong with a part of the body, or "" when nothing is.
/datum/discord_activity/ps13/proc/page_wounds(obj/item/bodypart/part)
	var/list/wrong = list()
	if(part.brute_dam > 0)
		wrong += "bruised or cut ([round(part.brute_dam, 1) || 1])"
	if(part.burn_dam > 0)
		wrong += "burned ([round(part.burn_dam, 1) || 1])"
	if(part.get_bleed_rate() > 0)
		wrong += "bleeding"
	if(length(part.embedded_objects))
		wrong += "[english_list(part.embedded_objects)] stuck in it"
	return wrong.Join(", ")

/datum/discord_activity/ps13/proc/page_body(datum/discord_watch/ps13/W, mob/living/carbon/human/H)
	var/static/list/limbs = list(
		BODY_ZONE_HEAD = list("head"),
		BODY_ZONE_CHEST = list("chest", "groin"),
		BODY_ZONE_R_ARM = list("right arm", "right hand"),
		BODY_ZONE_L_ARM = list("left arm", "left hand"),
		BODY_ZONE_R_LEG = list("right leg", "right foot"),
		BODY_ZONE_L_LEG = list("left leg", "left foot"),
	)
	var/list/zones = list()
	for(var/zone in limbs)
		var/obj/item/bodypart/part = H.get_bodypart(zone)
		var/hurt = part ? min(100, round((part.brute_dam + part.burn_dam) * 100 / max(1, part.max_damage))) : 100
		zones += list(list(zone, parse_zone(zone), limbs[zone], hurt, part ? page_wounds(part) : "missing", part?.current_gauze ? 1 : 0))
	var/obj/item/bodypart/looked = H.get_bodypart(W.page_zone)
	var/list/told = list(list("kind" = "title", "text" = parse_zone(W.page_zone)), list("kind" = "text", "text" = looked ? (capitalize(page_wounds(looked)) || "Unhurt.") : "Missing."))
	if(looked?.current_gauze)
		told += list(list("kind" = "note", "text" = "Bandaged with [looked.current_gauze.name]."))
	var/obj/item/active = H.get_active_held_item()
	if(looked && active)
		told += list(list("kind" = "act", "text" = "Use [active.name] here", "part" = "treat", "value" = W.page_zone))
	told += list(list("kind" = "act", "text" = "Look yourself over", "part" = "look over", "value" = 1))
	. = list(list("kind" = "beside", "blocks" = list(list(list("kind" = "doll", "use" = "body", "zones" = zones, "on" = W.page_zone)), told)))
	var/list/rows = list()
	var/list/needs = list()
	for(var/line in H.get_status_tab_items())
		var/cut = findtext(line, ": ")
		if(!cut)
			continue
		var/name = trim(copytext(line, 1, cut))
		if(name in list("Intent", "Pace", "Date", "Outside"))
			continue
		var/list/row = list(capitalize(name), capitalize(splittext(copytext(line, cut + 2), " (weight")[1]))
		if(copytext(line, 1, 2) == " ")
			needs += list(row)
		else
			rows += list(row)
	if(length(rows))
		. += list(list("kind" = "facts", "title" = "How you are", "rows" = rows))
	if(length(needs))
		. += list(list("kind" = "facts", "title" = "What you long for", "rows" = needs))

/datum/discord_activity/ps13/proc/page_moves(datum/discord_watch/ps13/W, mob/living/carbon/human/H)
	. = list(list("kind" = "dances", "on" = H.limb_dancing()))
	. += list(list("kind" = "presses", "title" = "Moving", "ids" = list("run", "prone", "buckle", "unpull", "face")))
	var/atom/movable/screen/emote_button/button = H.hud_used && (locate(/atom/movable/screen/emote_button) in H.hud_used.infodisplay)
	if(!button)
		return
	var/list/groups = list()
	for(var/list/emote as anything in button.ui_data(H)["emotes"])
		if(emote["key"] == "dance")
			continue
		LAZYADD(groups[emote["group"]], list(list(emote["key"], emote["name"], "")))
	if(length(groups["Rest"]))
		. += list(list("kind" = "set", "title" = "Sit and lie on the ground", "part" = "emote", "options" = groups["Rest"]))
	groups -= "Rest"
	if(!length(groups))
		return
	var/shown = groups[W.page_gestures] ? W.page_gestures : groups[1]
	var/list/kinds = list()
	for(var/kind in groups)
		kinds += list(list(kind, kind, ""))
	. += list(
		list("kind" = "set", "title" = "Gestures", "part" = "gestures", "options" = kinds, "on" = shown),
		list("kind" = "set", "part" = "emote", "options" = groups[shown]),
	)

/datum/discord_activity/ps13/proc/page_work(mob/living/carbon/human/H)
	. = list()
	var/list/rows = list()
	var/static/list/needed = SKILL_EXP_LIST
	for(var/skill_type in H.known_skills)
		var/datum/skill/S = H.known_skills[skill_type]
		var/words = SSskills.level_names[S.level]
		if(S.level < length(needed))
			words += ", [clamp(round((S.experience - needed[S.level]) * 100 / (needed[S.level + 1] - needed[S.level])), 0, 100)]% to the next"
		var/rust = S.rust_label()
		if(rust)
			words += " ([rust])"
		rows += list(list(capitalize(S.name), words))
	if(length(rows))
		. += list(list("kind" = "facts", "title" = "Skills", "rows" = rows))
	else
		. += list(list("kind" = "note", "text" = "You have no skills yet. They grow as you work."))
	. += list(list("kind" = "commands", "topics" = list("Learning and trade")))

/// The pages of the Fortress window, in the order of its menu.
/proc/ps13_page_fortress_pages()
	var/static/list/pages = list(
		list("title" = "Fortress", "pages" = list("overview" = "Overview", "people" = "People", "nobles" = "Nobles", "petitions" = "Petitions", "learning" = "Guilds and library", "chronicle" = "Chronicle", "home" = "Home")),
		list("title" = "Work", "pages" = list("orders" = "Orders", "plan" = "Plan", "stocks" = "Stocks", "labour" = "Labour", "animals" = "Animals")),
		list("title" = "Defence", "pages" = list("squads" = "Squads", "burrows" = "Burrows", "justice" = "Justice")),
	)
	return pages

/datum/discord_activity/ps13/proc/page_fortress(mob/living/carbon/human/H)
	var/datum/fortress_state/fort = GLOB.fortress
	if(!fort)
		return null
	. = list(
		list("kind" = "facts", "title" = embark_site()?.fortress_name || "Pocket Stronghold", "rows" = list(
			list("Standing", capitalize(fort.title_name())),
			list("Date", fort.date_text()),
			list("Outside", fort.outdoors_text()),
			list("People", "[fort.population()]"),
			list("Wealth", "[round(fort.created_wealth)]"),
			list("You are on", storey_name(storey_of(H))),
		)),
		list("kind" = "note", "text" = fort.standing_words(H)),
	)
	var/list/badges = fort.window_badges(H)
	for(var/list/group as anything in ps13_page_fortress_pages())
		var/list/options = list()
		var/list/pages = group["pages"]
		for(var/id in pages)
			options += list(list(id, badges[id] ? "[pages[id]] ([badges[id]["count"]])" : pages[id], "Open this page of the Fortress window"))
		. += list(list("kind" = "set", "title" = group["title"], "part" = "fortress", "options" = options))

/datum/discord_activity/ps13/page_act(datum/discord_watch/ps13/W, mob/M, part, value)
	var/mob/living/carbon/human/H = M
	if(!istype(W) || !page_frame(W, M))
		return FALSE
	switch(part)
		if("aim")
			if(!(value in ps13_page_figure()))
				return FALSE
			H.page_aim(value)
			return TRUE
		if("intent")
			if(!(value in list(INTENT_HELP, INTENT_DISARM, INTENT_GRAB, INTENT_HARM)))
				return FALSE
			H.a_intent_change(value)
			return TRUE
		if("wear")
			return page_wear(W, H, value)
		if("stow")
			var/obj/item/bag = W.resolve_thing(value)
			var/obj/item/held = H.get_active_held_item()
			if(!held || held == bag || !(bag in page_bags(H)))
				return FALSE
			var/datum/component/storage/ST = bag.GetComponent(/datum/component/storage)
			if(!ST.can_be_inserted(held, FALSE, H))
				return FALSE
			H.limb_reach_into(bag)
			return ST.handle_item_insertion(held, FALSE, H)
		if("check")
			if(!(value in list(BODY_ZONE_HEAD, BODY_ZONE_CHEST, BODY_ZONE_R_ARM, BODY_ZONE_L_ARM, BODY_ZONE_R_LEG, BODY_ZONE_L_LEG)))
				return FALSE
			W.page_zone = value
			return TRUE
		if("treat")
			var/obj/item/held = H.get_active_held_item()
			if(!held || !H.get_bodypart(value))
				return FALSE
			var/aimed = H.zone_selected
			var/meant = H.a_intent
			H.page_aim(value)
			H.a_intent_change(INTENT_HELP) // nobody strikes themselves from here
			held.melee_attack_chain(H, H)
			if(!QDELETED(H) && H.zone_selected == value)
				H.page_aim(aimed)
			if(!QDELETED(H) && H.a_intent == INTENT_HELP)
				H.a_intent_change(meant)
			return TRUE
		if("look over")
			if(!H.check_self_for_injuries())
				W.push_line(span_notice("Nothing is stuck in you."))
			return TRUE
		if("gestures")
			if(!istext(value))
				return FALSE
			W.page_gestures = copytext(value, 1, 33)
			return TRUE
		if("emote")
			var/atom/movable/screen/emote_button/button = H.hud_used && (locate(/atom/movable/screen/emote_button) in H.hud_used.infodisplay)
			return button?.do_emote(H, value)
		if("dance")
			if(!istext(value))
				return FALSE
			if(!length(value))
				return H.limb_stop_dancing()
			value = lowertext(value)
			if(!(value in limb_dance_names()))
				W.push_line(span_warning("There is no dance called [html_encode(copytext_char(value, 1, 41))]. The dances are [english_list(limb_dance_names())]."))
				return FALSE
			// Going from one dance to the next is not said again each time.
			return H.limb_dancing() ? H.limb_emote("dance", value) : H.emote("dance [value]", intentional = TRUE)
		if("sleep")
			return H.fall_asleep(60 SECONDS)
		if("fortress")
			return (istext(value) && (value in fortress_pages())) ? open_fortress_window(H, value) : FALSE
	return FALSE

/// Takes off what is worn at slot, or puts what is in hand there. For a hand: takes that hand into use.
/datum/discord_activity/ps13/proc/page_wear(datum/discord_watch/W, mob/living/carbon/human/H, slot)
	if(slot == "right hand" || slot == "left hand")
		H.activate_hand(slot == "right hand" ? 2 : 1)
		return TRUE
	var/known = FALSE
	for(var/list/row as anything in ps13_page_slots())
		if(row[1] == slot)
			known = TRUE
			break
	if(!known)
		return FALSE
	if(H.get_item_by_slot(slot) && H.get_active_held_item())
		if(H.get_inactive_held_item())
			W.push_line(span_warning("Your hands are full."))
			return FALSE
		H.swap_hand()
	H.attack_ui(slot)
	return TRUE

/// Aims at zone, as a click on the HUD's figure does.
/mob/proc/page_aim(zone)
	var/atom/movable/screen/zone_sel/figure = hud_used?.zone_select
	if(istype(figure))
		figure.set_selected_zone(zone, src)
	else
		zone_selected = zone

/datum/discord_activity/ps13/page_dances(datum/discord_watch/W, mob/M, name)
	var/mob/living/carbon/human/H = M
	var/datum/species/kind = istype(H) ? H.dna?.species : null
	if(!kind?.limb_masks || fortress_lobby())
		return null
	if(!isnull(name))
		return (name in limb_dance_names()) ? list("steps" = limb_dance_steps(name)) : null
	var/datum/limb_joints/joints = new kind.limb_joints_type
	return list(
		"groups" = list(list("Dances", "", limb_dance_names())),
		"joints" = joints.for_page(),
		"masks" = ps13_limb_mask_set_key(kind.limb_masks),
		"beat" = 400,
	)

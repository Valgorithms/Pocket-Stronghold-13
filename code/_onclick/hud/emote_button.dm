/datum/hud/proc/add_emote_panel(mob/owner)
	var/atom/movable/screen/using

	using = new /atom/movable/screen/emote_button()
	using.screen_loc = ui_emotes
	using.hud = src
	infodisplay += using

/atom/movable/screen/emote_button
	name = "Emotes"
	icon = 'icons/hud/midnight_extended.dmi'
	icon_state = "emotes"
	var/cooldown = 0

/atom/movable/screen/emote_button/Click()
	ui_interact(usr)

/atom/movable/screen/emote_button/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_EmoteMenu", name)
		ui.open()

/atom/movable/screen/emote_button/ui_status(mob/user)
	return UI_INTERACTIVE

/// Plain names for the gestures whose keys say little, and the page each gesture stands on. The rest go under
/// "Body" by their own key.
/atom/movable/screen/emote_button/proc/plain_names()
	var/static/list/names = list(
		"blink_r" = "Blink fast", "blush" = "Blush", "crack" = "Crack your fingers", "cross" = "Cross your arms",
		"dap" = "Knock fists", "eyebrow" = "Raise an eyebrow", "getup" = "Get up", "kneesup" = "Sit, knees up",
		"lieback" = "Lie on your back", "pale" = "Go pale", "raise" = "Raise your hands", "shake" = "Shake your head",
		"sitback" = "Sit back", "smug" = "Smile smugly", "twitch_s" = "Twitch a little", "wag" = "Wag your tail",
		"wing" = "Move your wings", "wsmile" = "Smile weakly", "sign" = "Show a number", "signal" = "Show fingers",
		"deathgasp" = "Fall as if dead", "surrender" = "Give up", "inhale" = "Breathe in", "exhale" = "Breathe out",
		"handshake" = "Shake hands", "agony" = "Scream in agony", "point" = "Point", "faint" = "Faint")
	return names

/atom/movable/screen/emote_button/proc/page_of(key)
	switch(key)
		if("sit", "sitback", "kneesup", "kneel", "lounge", "lieback", "getup")
			return "Rest"
		if("blink", "blink_r", "blush", "eyebrow", "frown", "glare", "grimace", "grin", "look", "pale", "pout", "scowl",
			"smile", "smug", "stare", "wink", "wsmile", "drool")
			return "Face"
		if("agony", "burp", "chuckle", "cough", "cry", "gasp", "giggle", "groan", "grumble", "gurgle", "laugh", "moan",
			"mumble", "scream", "sigh", "sneeze", "sniff", "snore", "whimper", "whistle", "yawn", "choke", "gag", "inhale", "exhale", "fart")
			return "Voice"
	return "Body"

/atom/movable/screen/emote_button/ui_data(mob/user)
	var/list/L = list()
	var/list/keys = list("me", "help") // these want words, or a line of chat
	var/list/names = plain_names()

	for(var/key in GLOB.emote_list)
		for(var/datum/emote/P in GLOB.emote_list[key])
			if(P.key in keys)
				continue
			if(P.can_run_emote(user, status_check = FALSE , intentional = TRUE))
				keys += P.key
				L += list(list("key" = P.key, "name" = names[P.key] || capitalize(P.key), "group" = page_of(P.key)))

	var/list/data = list()
	data["emotes"] = L

	return data

/atom/movable/screen/emote_button/ui_act(action, params)
	. = ..()
	if(.)
		return
	if(!usr || QDELETED(usr))
		return FALSE
	return do_emote(usr, action == "emote" ? params["key"] : action)

/// Does the emote of this key for user, if they can and not more than one a second.
/atom/movable/screen/emote_button/proc/do_emote(mob/user, emote_key)
	if(cooldown > world.time || !istext(emote_key))
		return FALSE
	emote_key = lowertext(emote_key)
	var/list/candidates = GLOB.emote_list[emote_key]
	if(!LAZYLEN(candidates))
		return FALSE
	var/allowed = FALSE
	for(var/datum/emote/P in candidates)
		if(P.can_run_emote(user, status_check = FALSE, intentional = TRUE))
			allowed = TRUE
			break
	if(!allowed)
		return FALSE
	cooldown = world.time + 1 SECONDS
	user.emote(emote_key)
	return TRUE

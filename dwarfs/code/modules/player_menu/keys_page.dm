// The Keys page: every action and the keys that do it.

/datum/player_menu_page/keys
	id = "keys"

/datum/player_menu_page/keys/page_static_data(datum/player_menu/window, mob/user)
	var/list/actions = list()
	for(var/id in GLOB.keybindings_by_name)
		var/datum/keybinding/action = GLOB.keybindings_by_name[id]
		if(action.category == CATEGORY_ADMIN && !window.prefs.parent?.holder)
			continue
		actions += list(list(
			"id" = id,
			"name" = action.full_name,
			"text" = action.description,
			"category" = action.category,
		))
	return list("actions" = actions, "most_keys" = MAX_KEYS_PER_KEYBIND)

/datum/player_menu_page/keys/page_data(datum/player_menu/window, mob/user)
	var/datum/preferences/prefs = window.prefs
	var/list/keys = list()
	for(var/key in prefs.key_bindings)
		if(key == "Unbound")
			continue
		for(var/id in prefs.key_bindings[key])
			keys[id] += list(key)
	return list("keys" = keys, "letters_act" = prefs.hotkeys)

/datum/player_menu_page/keys/page_act(datum/player_menu/window, mob/user, action, list/params, datum/tgui/ui, datum/ui_state/state)
	var/datum/preferences/prefs = window.prefs
	switch(action)
		if("bind")
			if(!prefs.bind_key(params["id"], pressed_key(params), params["instead_of"]))
				return FALSE
		if("unbind")
			if(!prefs.unbind_key(params["id"], params["key"]))
				return FALSE
		if("letters_act")
			prefs.hotkeys = !prefs.hotkeys
			if(prefs.parent)
				winset(prefs.parent, null, "input.focus=true")
		if("usual_keys")
			prefs.key_bindings = deepCopyList(prefs.hotkeys ? GLOB.hotkey_keybinding_list_by_key : GLOB.classic_keybinding_list_by_key)
		else
			return FALSE
	prefs.parent?.set_macros()
	prefs.save_soon()
	return TRUE

/// The key the player pressed in the window, named as BYOND names it, such as "CtrlShiftNorth". Null for none.
/datum/player_menu_page/keys/proc/pressed_key(list/params)
	var/key = params["key"]
	if(!istext(key) || length_char(key) > 12)
		return null
	key = uppertext(key)
	key = GLOB._kbMap[key] || key
	if(params["numpad"])
		key = GLOB.numpad_keys[key] || "Numpad[key]"
	var/static/regex/plain = regex(@"^([A-Za-z0-9]+|[^\w\s<>&])$")
	if(!plain.Find(key))
		return null
	var/list/held = list()
	if(params["alt"] || key == "Alt")
		held += "Alt"
	if(params["ctrl"] || key == "Ctrl")
		held += "Ctrl"
	if(params["shift"] || key == "Shift")
		held += "Shift"
	return "[held.Join()][(key in held) ? "" : key]"

/// Makes full_key do an action, in place of the key instead_of when that did it. Returns TRUE when it does.
/datum/preferences/proc/bind_key(action, full_key, instead_of)
	if(!full_key || full_key == "Unbound" || !GLOB.keybindings_by_name[action])
		return FALSE
	var/list/keys = list()
	for(var/key in key_bindings)
		if(action in key_bindings[key])
			keys += key
	keys -= "Unbound"
	if(full_key in keys)
		return FALSE
	if(instead_of in keys)
		take_key(action, instead_of)
	else if(length(keys) >= MAX_KEYS_PER_KEYBIND)
		return FALSE
	take_key(action, "Unbound")
	key_bindings[full_key] = sort_list((key_bindings[full_key] || list()) + action)
	return TRUE

/// Makes a key no longer do an action. Returns TRUE when it did.
/datum/preferences/proc/unbind_key(action, key)
	if(!GLOB.keybindings_by_name[action] || key == "Unbound" || !take_key(action, key))
		return FALSE
	for(var/other in key_bindings)
		if(action in key_bindings[other])
			return TRUE
	LAZYADD(key_bindings["Unbound"], action) // so that a later check doesn't take it for a new action without keys
	return TRUE

/datum/preferences/proc/take_key(action, key)
	if(!istext(key) || !(action in key_bindings[key]))
		return FALSE
	key_bindings[key] -= action
	if(!length(key_bindings[key]))
		key_bindings -= key
	return TRUE

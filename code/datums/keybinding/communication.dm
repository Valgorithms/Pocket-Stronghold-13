/datum/keybinding/client/communication
	category = CATEGORY_COMMUNICATION

/datum/keybinding/client/communication/say
	hotkey_keys = list("F3", "T")
	name = "Say"
	full_name = "Say something"
	keybind_signal = COMSIG_KB_CLIENT_SAY_DOWN

/datum/keybinding/client/communication/ooc
	hotkey_keys = list("O")
	name = "OOC"
	full_name = "Write in the players' own chat (OOC)"
	keybind_signal = COMSIG_KB_CLIENT_OOC_DOWN

/datum/keybinding/client/communication/me
	hotkey_keys = list("F4", "M")
	name = "Emote"
	full_name = "Do something in your own words"
	description = "Such as scratching your beard."
	keybind_signal = COMSIG_KB_CLIENT_ME_DOWN

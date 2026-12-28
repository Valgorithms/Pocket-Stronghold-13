GLOBAL_LIST_EMPTY(classic_keybinding_list_by_key)
GLOBAL_LIST_EMPTY(hotkey_keybinding_list_by_key)
GLOBAL_LIST_EMPTY(keybindings_by_name)

// This is a mapping from JS keys to Byond - ref: https://keycode.info/
GLOBAL_LIST_INIT(_kbMap, list(
	"UP" = "North",
	"RIGHT" = "East",
	"DOWN" = "South",
	"LEFT" = "West",
	"INSERT" = "Insert",
	"HOME" = "Northwest",
	"PAGEUP" = "Northeast",
	"DEL" = "Delete",
	"END" = "Southwest",
	"PAGEDOWN" = "Southeast",
	"SPACEBAR" = "Space",
	"ALT" = "Alt",
	"SHIFT" = "Shift",
	"CONTROL" = "Ctrl",
	// as WebView2 names them
	"ARROWUP" = "North",
	"ARROWRIGHT" = "East",
	"ARROWDOWN" = "South",
	"ARROWLEFT" = "West",
	"DELETE" = "Delete",
	"BACKSPACE" = "Back",
	"ENTER" = "Return",
	"TAB" = "Tab",
	" " = "Space"
	))

/// What BYOND calls the keys of the number pad that aren't digits.
GLOBAL_LIST_INIT(numpad_keys, list(
	"*" = "Multiply",
	"+" = "Add",
	"-" = "Subtract",
	"." = "Decimal",
	"/" = "Divide",
	"Return" = "Return"
	))

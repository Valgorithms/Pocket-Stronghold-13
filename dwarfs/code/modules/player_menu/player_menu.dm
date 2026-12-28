// Character and Settings: a player's own dwarf and everything about how the game looks, sounds and
// listens, in one window with a menu down its left side (tgui/packages/tgui/interfaces/_PlayerMenu).
//
// It is a /datum/hub_window (dwarfs/code/modules/fortress/hub_window.dm). Looks is in looks_page.dm,
// Trade and skills in trade_page.dm, Keys in keys_page.dm. The other pages are lists of
// /datum/player_setting (player_settings.dm): a new setting is one datum there and nothing in tgui.
// Whatever is changed counts at once and is saved a moment later, so there is no Save button.

/client
	/// This player's Character and Settings window. Made when first opened.
	var/tmp/datum/player_menu/player_menu

/// Every page, by id.
/proc/player_menu_pages()
	RETURN_TYPE(/list)
	var/static/list/datum/player_menu_page/pages
	if(!pages)
		pages = make_hub_pages(/datum/player_menu_page)
		for(var/page_id in player_settings_table())
			var/datum/player_menu_page/settings/page = new
			page.id = page_id
			pages[page_id] = page
	return pages

/// Opens player's Character and Settings window on page_id, or on the page it showed last.
/proc/open_player_menu(client/player, page_id)
	if(!istype(player) || !player.prefs || !player.mob)
		return FALSE
	var/datum/preferences/prefs = player.prefs
	if(prefs.slot_randomized) // a round rolled this character's looks; show what was saved
		prefs.load_character(prefs.default_slot)
		prefs.slot_randomized = FALSE
	if(!player.player_menu)
		player.player_menu = new(prefs)
	if(page_id)
		player.player_menu.show_page(player.mob, page_id)
	player.player_menu.ui_interact(player.mob)
	return TRUE

/datum/player_menu
	parent_type = /datum/hub_window
	page = "looks"
	/// Whose window this is.
	var/datum/preferences/prefs
	/// Which way the dwarf in the picture looks.
	var/turned = SOUTH

/datum/player_menu/New(datum/preferences/prefs)
	src.prefs = prefs

/datum/player_menu/Destroy()
	. = ..()
	prefs = null

/datum/player_menu/pages()
	return player_menu_pages()

/datum/player_menu/may_see(mob/user, page_id)
	if(page_id == "admin" && !prefs.parent?.holder)
		return FALSE
	return ..()

/datum/player_menu/ui_state(mob/user)
	return GLOB.always_state

/datum/player_menu/ui_status(mob/user, datum/ui_state/state)
	return user?.client && user.client == prefs.parent ? UI_INTERACTIVE : UI_CLOSE

/datum/player_menu/may_act(mob/user)
	return user?.client && user.client == prefs.parent

/datum/player_menu/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "_PlayerMenu", "Character and Settings")
		ui.open()
		ui.set_autoupdate(TRUE)

/datum/player_menu/ui_assets(mob/user)
	return list(get_asset_datum(/datum/asset/spritesheet_batched/dwarf_heads))

/datum/player_menu/ui_data(mob/user)
	if(!may_see(user, page)) // an admin's rights went
		show_page(user, "looks")
	return ..()

/datum/player_menu/hub_data(mob/user)
	return ..() + list(
		"name" = prefs.real_name,
		"admin" = !!prefs.parent?.holder,
		"guest" = !prefs.path,
		"fortress" = fortress_role(),
	)

/datum/player_menu_page
	parent_type = /datum/hub_page

/// Saves what was changed, once nothing more was changed for a moment.
/datum/preferences/proc/save_soon()
	addtimer(CALLBACK(src, PROC_REF(save_everything)), 2 SECONDS, TIMER_UNIQUE | TIMER_OVERRIDE)

/datum/preferences/proc/save_everything()
	save_preferences()
	save_character()

// Links in the chat that open the window.
/datum/preferences/Topic(href, list/href_list)
	. = ..()
	if(!parent || usr?.client != parent)
		return
	if(href_list["open"] in player_menu_pages())
		open_player_menu(parent, href_list["open"])

/datum/verbs/menu/settings/verb/character_window()
	set name = "Character"
	set category = "Settings"
	set desc = "Your dwarf's looks, trade and skills"
	open_player_menu(usr.client, "looks")

/datum/verbs/menu/settings/verb/settings_window()
	set name = "Settings"
	set category = "Settings"
	set desc = "How the game looks, sounds and listens to your keys"
	open_player_menu(usr.client, "screen")

/client/verb/ghost_settings_window()
	set name = "Ghost Settings"
	set category = "Ghost"
	set desc = "What you see and hear after death"
	open_player_menu(src, "ghost")

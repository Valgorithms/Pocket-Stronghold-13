// The lobby screen: timber boards on chains at the right, each with a picture and a name, and
// a notice board at the left with what a player wants to know before going in.
//
// Which boards hang there depends on the world: lobby_boards(). A board does one thing,
// board_click(), and knows its own words and picture, board_look(). The art is
// dwarfs/icons/ui/lobby*.dmi, drawn by tools/sprites/create_lobby.py.
//
// The browser page has a narrower window and no title turf in it. Its players get the title picture
// with the Play board under the sign, see browser_screen(); the other boards need a BYOND client.

/// From the top of the window to the first board, and how much lower each next one hangs, in pixels.
#define LOBBY_BOARDS_TOP 24
#define LOBBY_BOARD_STEP 44
/// The length of the chains that a board's picture has over it.
#define LOBBY_BOARD_CHAIN 10
/// How far above their places the boards start.
#define LOBBY_BOARDS_LOWERED 300

/datum/hud/new_player
	var/atom/movable/screen/lobby/notice/notice

/datum/hud/new_player/New(mob/owner)
	..()
	if(owner?.client?.interviewee)
		return
	if(istype(owner, /mob/dead/new_player/discord))
		browser_screen(owner)
		return
	var/from_top = LOBBY_BOARDS_TOP - LOBBY_BOARD_CHAIN
	hang(new /atom/movable/screen/lobby/chains, "RIGHT:-2", 0)
	for(var/board_type in lobby_boards())
		var/atom/movable/screen/lobby/button/board = new board_type
		board.owner = REF(owner)
		hang(board, "RIGHT:-2", from_top)
		from_top += LOBBY_BOARD_STEP
	hang(new /atom/movable/screen/lobby/chains, "LEFT:2", 0)
	notice = new
	hang(notice, "LEFT:2", LOBBY_BOARDS_TOP)
	SSlobby_notice.show_to(src)

/datum/hud/new_player/Destroy()
	notice = null
	return ..()

/// The lobby screen of the browser page, whose window is 480 pixels each way. The page places a picture
/// by its lower left corner: the title, 608 wide, in the middle, and the Play board hanging from its sign.
/datum/hud/new_player/proc/browser_screen(mob/owner)
	var/atom/movable/screen/lobby/title/title = new
	title.screen_loc = "1:-64,1"
	title.hud = src
	static_inventory += title
	var/atom/movable/screen/lobby/button/play/board = new
	board.owner = REF(owner)
	board.screen_loc = "1:158,1:348"
	board.hud = src
	static_inventory += board

/// Puts something on the lobby screen, its upper edge this far under the top of the window.
/datum/hud/new_player/proc/hang(atom/movable/screen/lobby/thing, side, from_top)
	thing.screen_loc = "[side],TOP:-[from_top]"
	thing.hud = src
	static_inventory += thing
	thing.come_down()

/// The boards of this world's lobby screen, from the top.
/proc/lobby_boards()
	RETURN_TYPE(/list)
	. = list()
	if(fortress_lobby())
		. += /atom/movable/screen/lobby/button/play
	else
		. += /atom/movable/screen/lobby/button/enter
		. += /atom/movable/screen/lobby/button/watch
	. += /atom/movable/screen/lobby/button/character
	. += /atom/movable/screen/lobby/button/settings
	. += /atom/movable/screen/lobby/button/wiki
	. += /atom/movable/screen/lobby/button/vote

/atom/movable/screen/lobby
	plane = SPLASHSCREEN_PLANE
	layer = LOBBY_BUTTON_LAYER
	screen_loc = "TOP,CENTER"

/// Lets it down from above the window, slower and slower.
/atom/movable/screen/lobby/proc/come_down()
	transform = matrix(1, 0, 0, 0, 1, LOBBY_BOARDS_LOWERED)
	animate(src, transform = matrix(), time = 1.6 SECONDS, easing = CUBIC_EASING | EASE_OUT)

/// The title picture behind the boards, for the browser page. Everybody else stands before the title turf.
/// The page gets it as a file, since it is too big to be sent with a frame.
/atom/movable/screen/lobby/title
	name = "Pocket Stronghold 13"
	icon = 'icons/runtime/default_title.dmi'
	layer = LOBBY_BACKGROUND_LAYER
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT

/// The chains from the top of the window to the first board.
/atom/movable/screen/lobby/chains
	icon = 'dwarfs/icons/ui/lobby_chains.dmi'
	icon_state = "chains"
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT

/// The board with the news. SSlobby_notice writes on it.
/atom/movable/screen/lobby/notice
	icon = 'dwarfs/icons/ui/lobby_notice.dmi'
	icon_state = "notice"
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	maptext_x = 9
	maptext_y = 9
	maptext_width = 150
	maptext_height = 177
	/// The letters. Named here so that the players get the file.
	var/font = 'html/fontloader/fonts/lilgard.ttf'

/atom/movable/screen/lobby/button
	icon = 'dwarfs/icons/ui/lobby.dmi'
	///Is the button currently enabled?
	var/enabled = TRUE
	///Is the button currently being hovered over with the mouse?
	var/highlighted = FALSE
	/// The ref of the mob that owns this button. Only the owner can click on it.
	var/owner

/atom/movable/screen/lobby/button/Initialize(mapload)
	. = ..()
	update_appearance(UPDATE_ICON)

/// The player whose lobby screen this is, or null.
/atom/movable/screen/lobby/button/proc/player()
	RETURN_TYPE(/mob/dead/new_player)
	var/mob/dead/new_player/player = hud?.mymob
	return istype(player) ? player : null

/// The state in lobby.dmi of what the board says now.
/atom/movable/screen/lobby/button/proc/board_look()
	return base_icon_state

/// What a click on the board does.
/atom/movable/screen/lobby/button/proc/board_click(mob/dead/new_player/player)
	return

/atom/movable/screen/lobby/button/Click(location, control, params)
	if(owner != REF(usr) || !enabled)
		return
	. = ..()
	var/mob/dead/new_player/player = player()
	if(!player)
		return
	animate(src, pixel_y = -3, time = 1)
	animate(pixel_y = 0, time = 2)
	board_click(player)
	if(!QDELETED(src))
		update_appearance(UPDATE_ICON)
	return TRUE

/atom/movable/screen/lobby/button/MouseEntered(location, control, params)
	if(owner != REF(usr))
		return
	. = ..()
	highlighted = TRUE
	update_appearance(UPDATE_ICON)

/atom/movable/screen/lobby/button/MouseExited()
	if(owner != REF(usr))
		return
	. = ..()
	highlighted = FALSE
	update_appearance(UPDATE_ICON)

/atom/movable/screen/lobby/button/update_icon_state()
	. = ..()
	icon_state = "[board_look()][!enabled ? "_disabled" : (highlighted ? "_highlighted" : "")]"

/atom/movable/screen/lobby/button/proc/set_button_status(status)
	if(status == enabled)
		return FALSE
	enabled = status
	update_appearance(UPDATE_ICON)
	return TRUE

/// Fortress Mode's lobby: opens the Fortress Menu.
/atom/movable/screen/lobby/button/play
	name = "Play"
	desc = "Found a fortress, join one or go on an adventure."
	base_icon_state = "play"

/atom/movable/screen/lobby/button/play/board_click(mob/dead/new_player/player)
	open_fortress_menu(player)

/// Before a round starts it says whether the player is ready for it, and afterwards it lets them migrate.
/atom/movable/screen/lobby/button/enter
	name = "Ready"
	desc = "Come with the first wagon when the round starts, or migrate to the fortress later."
	base_icon_state = "not_ready"
	/// TRUE from the moment a round starts.
	var/under_way = FALSE

/atom/movable/screen/lobby/button/enter/Initialize(mapload)
	under_way = SSticker.current_state >= GAME_STATE_SETTING_UP
	RegisterSignal(SSticker, COMSIG_TICKER_ENTER_SETTING_UP, PROC_REF(round_starts))
	RegisterSignal(SSticker, COMSIG_TICKER_ERROR_SETTING_UP, PROC_REF(round_put_off))
	return ..()

/atom/movable/screen/lobby/button/enter/proc/round_starts()
	SIGNAL_HANDLER
	under_way = TRUE
	update_appearance(UPDATE_ICON)

/atom/movable/screen/lobby/button/enter/proc/round_put_off()
	SIGNAL_HANDLER
	under_way = FALSE
	update_appearance(UPDATE_ICON)

/atom/movable/screen/lobby/button/enter/board_look()
	if(under_way)
		return "migrate"
	return player()?.ready == PLAYER_READY_TO_PLAY ? "ready" : "not_ready"

/atom/movable/screen/lobby/button/enter/board_click(mob/dead/new_player/player)
	if(!under_way)
		player.ready = player.ready == PLAYER_READY_TO_PLAY ? PLAYER_NOT_READY : PLAYER_READY_TO_PLAY
		SSlobby_notice.fire()
		return
	if(!player.client)
		return
	if(!SSrespawns.can_spawn_character(player, player.client.prefs.real_name))
		tgui_alert(player, "[player.client.prefs.real_name] is already in the game. Choose or make another character first.", "Migrate", list("OK"))
		return
	player.Try_Latejion()

/// Watch the round as a ghost.
/atom/movable/screen/lobby/button/watch
	name = "Watch"
	desc = "Look on as a ghost. You can't play in this round afterwards."
	base_icon_state = "watch"

/atom/movable/screen/lobby/button/watch/Initialize(mapload)
	enabled = SSticker.current_state > GAME_STATE_STARTUP
	if(!enabled)
		RegisterSignal(SSticker, COMSIG_TICKER_ENTER_PREGAME, PROC_REF(open_to_ghosts))
	return ..()

/atom/movable/screen/lobby/button/watch/proc/open_to_ghosts()
	SIGNAL_HANDLER
	UnregisterSignal(SSticker, COMSIG_TICKER_ENTER_PREGAME)
	set_button_status(TRUE)

/atom/movable/screen/lobby/button/watch/board_click(mob/dead/new_player/player)
	player.make_me_an_observer()

/atom/movable/screen/lobby/button/character
	name = "Character"
	desc = "Your dwarf's looks, trade and skills."
	base_icon_state = "character"

/atom/movable/screen/lobby/button/character/board_click(mob/dead/new_player/player)
	open_player_menu(player.client, "looks")

/atom/movable/screen/lobby/button/settings
	name = "Settings"
	desc = "How the game looks, sounds and listens to your keys."
	base_icon_state = "settings"

/atom/movable/screen/lobby/button/settings/board_click(mob/dead/new_player/player)
	open_player_menu(player.client, "screen")

/atom/movable/screen/lobby/button/wiki
	name = "Wiki"
	desc = "Opens the player guides in your browser."
	base_icon_state = "wiki"

/atom/movable/screen/lobby/button/wiki/board_click(mob/dead/new_player/player)
	player.client?.wiki()

/// The vote that is on, or in the Fortress Mode lobby a vote for the server's other game.
/atom/movable/screen/lobby/button/vote
	name = "Vote"
	desc = "Vote, or call a vote."
	base_icon_state = "vote"

/atom/movable/screen/lobby/button/vote/board_click(mob/dead/new_player/player)
	if(fortress_lobby() && !SSvote.mode)
		player.vote_game_mode()
	else
		SSvote.ui_interact(player)

#undef LOBBY_BOARD_STEP
#undef LOBBY_BOARDS_TOP
#undef LOBBY_BOARD_CHAIN
#undef LOBBY_BOARDS_LOWERED

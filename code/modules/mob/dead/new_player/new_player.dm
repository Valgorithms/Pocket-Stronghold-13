/mob/dead/new_player
	var/ready = 0
	var/spawning = 0//Referenced when you want to delete the new_player later on in the code.

	flags_1 = NONE

	invisibility = INVISIBILITY_ABSTRACT

	density = FALSE
	stat = DEAD
	hud_type = /datum/hud/new_player
	hud_possible = list()

	var/mob/living/new_character	//for instant transfer once the round is set up

	//Used to make sure someone doesn't get spammed with messages if they're ineligible for roles
	var/ineligible_for_roles = FALSE

/mob/dead/new_player/Initialize()
	if(client && SSticker.state == GAME_STATE_STARTUP)
		var/atom/movable/screen/splash/S = new(client, TRUE, TRUE)
		S.Fade(TRUE)

	if(length(GLOB.newplayer_start))
		forceMove(pick(GLOB.newplayer_start))
	else
		forceMove(locate(1,1,1))

	ComponentInitialize()

	. = ..()

	GLOB.new_player_list += src

/mob/dead/new_player/Destroy()
	GLOB.new_player_list -= src
	QDEL_NULL(fortress_menu)
	return ..()

/mob/dead/new_player/prepare_huds()
	return

/mob/dead/new_player/Topic(href, href_list[])
	if(src != usr)
		return

	if(!client)
		return

	if(client.interviewee)
		return FALSE

	if(href_list["viewpoll"])
		var/datum/poll_question/poll = locate(href_list["viewpoll"]) in GLOB.polls
		poll_player(poll)

	if(href_list["votepollref"])
		var/datum/poll_question/poll = locate(href_list["votepollref"]) in GLOB.polls
		vote_on_poll_handler(poll, href_list)

	if(href_list["fortress_go"] && fortress_lobby())
		var/datum/fortress_record/rec = GLOB.fortress_store?.get(href_list["fortress_go"])
		if(rec)
			fortress_join(rec)
		return

/mob/dead/new_player/proc/Try_Latejion()
	var/answer = tgui_alert(src, "Confirm Migrate", "Migrate", list("Yes", "No"))

	if(answer != "Yes" || QDELETED(src) || !src.client)
		return

	if(!SSticker?.IsRoundInProgress())
		to_chat(usr, span_danger("The round is either not ready or has already finished..."))
		return

	AttemptLateSpawn()

//When you cop out of the round (NB: this HAS A SLEEP FOR PLAYER INPUT IN IT)
/mob/dead/new_player/proc/make_me_an_observer(force_observe=FALSE)
	if(QDELETED(src) || !src.client)
		ready = PLAYER_NOT_READY
		return FALSE

	var/less_input_message
	if(SSlag_switch.measures[DISABLE_DEAD_KEYLOOP])
		less_input_message = " - Notice: ghosts are currenly restricted."
	var/this_is_like_playing_right = tgui_alert(usr, "Are you sure you wish to observe? You will not be able to play this round![less_input_message]","Player Setup",list("Yes","No"))

	if(QDELETED(src) || !src.client || this_is_like_playing_right != "Yes")
		ready = PLAYER_NOT_READY
		src << browse(null, "window=playersetup") //closes the player setup window
		return FALSE

	var/mob/dead/observer/observer = new()
	spawning = TRUE

	observer.started_as_observer = TRUE
	close_spawn_windows()
	var/obj/effect/landmark/observer_start/O = locate(/obj/effect/landmark/observer_start) in GLOB.landmarks_list
	to_chat(src, span_notice("Now teleporting."))
	if (O)
		observer.forceMove(O.loc)
	else
		to_chat(src, span_notice("Teleporting failed. Ahelp an admin please."))
		stack_trace("There's no freaking observer landmark available on this map or you're making observers before the map is initialised")
	observer.key = key
	observer.client = client
	observer.set_ghost_appearance()
	if(observer.client && observer.client.prefs)
		observer.real_name = observer.client.prefs.real_name
		observer.name = observer.real_name
		observer.client.init_verbs()
	observer.update_icon()
	observer.stop_sound_channel(CHANNEL_LOBBYMUSIC)
	deadchat_broadcast(" has observed.", "<b>[observer.real_name]</b>", follow_target = observer, turf_target = get_turf(observer), message_type = DEADCHAT_DEATHRATTLE)
	QDEL_NULL(mind)
	qdel(src)

	return TRUE

/proc/send_to_latejoin(mob/character, buckle=FALSE)
	if(character.fortress_keep_place)
		character.fortress_keep_place = FALSE
		return
	var/obj/landmark = pick(GLOB.start_landmarks_map_edge)
	var/turf/T = get_turf(landmark)
	character.forceMove(T)

/mob/dead/new_player/proc/AttemptLateSpawn()
	if(adventure_join_refused())
		return
	mind.assigned_role = "Dwarf" // SSjob removed so we assing it manually

	var/mob/living/character = create_character(TRUE) //creates the human and transfers vars and mind
	var/returning = character.fortress_keep_place

	send_to_latejoin(character)

	SSticker.minds += character.mind
	character.client.init_verbs() // init verbs for the late join
	var/mob/living/carbon/human/humanc
	if(ishuman(character))
		humanc = character	//Let's retypecast the var to be human,
		if(!returning)
			humanc.throw_alert("migrantsense", /atom/movable/screen/alert/migrant)

	GLOB.joined_player_list += character.ckey

	if(!returning)
		to_chat(character, span_italics("You have set out on a journey to join a nearby fortress. May fortune smile upon you and guide you safely to your destination."))
	log_manifest(character.mind.key,character.mind,character,latejoin = TRUE)
	character.log_message("has migrated.", LOG_GAME)
	deadchat_broadcast("[character] has migrated.", follow_target=character, message_type=DEADCHAT_ARRIVALRATTLE)
	SSblackbox.record_feedback("amount", "migrated", 1)
	SSrespawns.character_spawned(character, character.real_name)

/mob/dead/new_player/proc/create_character(transfer_after)
	spawning = 1
	close_spawn_windows()

	var/mob/living/carbon/human/waiting = fortress_waiting_dwarf(ckey)
	if(waiting)
		return return_to_dwarf(waiting, transfer_after)
	var/mob/living/carbon/human/unclaimed = fortress_unclaimed_dwarf(embark_profession_of(client?.prefs?.loadout), ckey)
	if(unclaimed)
		return claim_dwarf(unclaimed, transfer_after)

	var/mob/living/carbon/human/H = new(loc)
	H.fortress_owner = ckey

	var/frn = CONFIG_GET(flag/force_random_names)
	var/admin_anon_names = SSticker.anonymousnames
	if(!frn)
		frn = is_banned_from(ckey, "Appearance")
		if(QDELETED(src))
			return
	if(frn)
		client.prefs.random_character()
		client.prefs.real_name = client.prefs.pref_species.random_name(gender,1)

	if(admin_anon_names)//overrides random name because it achieves the same effect and is an admin enabled event tool
		client.prefs.random_character()
		client.prefs.real_name = anonymous_name(src)

	var/is_antag
	if(mind in GLOB.pre_setup_antags)
		is_antag = TRUE


	H.dna.update_dna_identity()
	if(mind)
		if(transfer_after)
			mind.late_joiner = TRUE
		mind.active = FALSE					//we wish to transfer the key manually
		mind.original_character_slot_index = client.prefs.default_slot
		mind.transfer_to(H) //won't transfer key since the mind is not active
		mind.set_original_character(H)

	client.prefs.copy_to(H, antagonist = is_antag, is_latejoiner = transfer_after)
	client.init_verbs()
	. = H
	new_character = .
	if(transfer_after)
		transfer_character()

/// Puts a returning player back in the dwarf the world save kept for them,
/// instead of making a new character.
/mob/dead/new_player/proc/return_to_dwarf(mob/living/carbon/human/H, transfer_after)
	H.fortress_keep_place = TRUE
	if(mind)
		if(transfer_after)
			mind.late_joiner = TRUE
		mind.active = FALSE
		mind.transfer_to(H)
		mind.set_original_character(H)
	fortress_wake_dwarf(H)
	client.init_verbs()
	. = H
	new_character = .
	if(transfer_after)
		transfer_character()

/// Gives a player one of the first wagon's sleeping or AI-run dwarves.
/mob/dead/new_player/proc/claim_dwarf(mob/living/carbon/human/H, transfer_after)
	var/was_asleep = HAS_TRAIT_FROM(H, TRAIT_KNOCKEDOUT, FORTRESS_ASLEEP_TRAIT)
	var/old_key = fortress_member_key(H)
	H.fortress_owner = ckey
	GLOB.fortress?.rekey_fortress_member(old_key, ckey)
	H.fortress_reserved = null
	. = return_to_dwarf(H, transfer_after)
	to_chat(H, span_notice("You are [H.real_name], [H.fortress_profession ? "a [lowertext(H.fortress_profession)]" : "a dwarf"] who came to the fortress.[was_asleep ? " You wake at the map edge." : " You take over where [H.p_they()] stood."]"))
	fortress_tell_companions(H)

/mob/dead/new_player/proc/transfer_character()
	. = new_character
	if(.)
		new_character.key = key		//Manually transfer the key to log them in,
		new_character.stop_sound_channel(CHANNEL_LOBBYMUSIC)
		new_character = null
		qdel(src)

/mob/dead/new_player/proc/ViewManifest()
	if(!client)
		return
	if(world.time < client.crew_manifest_delay)
		return
	client.crew_manifest_delay = world.time + (1 SECONDS)

	var/dat = "<html><head><meta http-equiv='Content-Type' content='text/html; charset=UTF-8'></head><body>"
	dat += "<h4>Crew Manifest</h4>"

	src << browse(dat, "window=manifest;size=387x420;can_close=1")

/mob/dead/new_player/Move()
	return 0


/mob/dead/new_player/proc/close_spawn_windows()

	src << browse(null, "window=latechoices") //closes late choices window
	src << browse(null, "window=playersetup") //closes the player setup window
	src << browse(null, "window=preferences") //closes job selection
	src << browse(null, "window=mob_occupation")
	src << browse(null, "window=pdec")
	src << browse(null, "window=latechoices") //closes late job selection

// Used to make sure that a player has a valid job preference setup, used to knock players out of eligibility for anything if their prefs don't make sense.
// A "valid job preference setup" in this situation means at least having one job set to low, or not having "return to lobby" enabled
// Prevents "antag rolling" by setting antag prefs on, all jobs to never, and "return to lobby if preferences not available"
// Doing so would previously allow you to roll for antag, then send you back to lobby if you didn't get an antag role
// This also does some admin notification and logging as well, as well as some extra logic to make sure things don't go wrong
/mob/dead/new_player/proc/check_preferences()
	if(!client)
		return FALSE //Not sure how this would get run without the mob having a client, but let's just be safe.
	return TRUE

/**
 * Prepares a client for the interview system, and provides them with a new interview
 *
 * This proc will both prepare the user by removing all verbs from them, as well as
 * giving them the interview form and forcing it to appear.
 */
/mob/dead/new_player/proc/register_for_interview()
	// First we detain them by removing all the verbs they have on client
	for (var/v in client.verbs)
		var/procpath/verb_path = v
		remove_verb(client, verb_path)

	// Then remove those on their mob as well
	for (var/v in verbs)
		var/procpath/verb_path = v
		remove_verb(src, verb_path)

	// Then we create the interview form and show it to the client
	var/datum/interview/I = GLOB.interviews.interview_for_client(client)
	if (I)
		I.ui_interact(src)

	// Add verb for re-opening the interview panel, and re-init the verbs for the stat panel
	add_verb(src, /mob/dead/new_player/proc/open_interview)

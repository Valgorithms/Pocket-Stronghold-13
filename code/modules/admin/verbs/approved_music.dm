// Host-approved MP3s streamed to every client's chat panel, ported from Civ13's
// radio music (Civ13/Civ13 code/modules/1713/radio_music.dm). The game sends
// only a track ID and the time into the track; each browser fetches the file
// straight from the host-configured HTTPS origin, and periodic snapshots keep
// late joiners and slow loaders on the same moment.
//
// config/radio-music.json uses Civ13's format:
//   {"origin": "https://civ13.github.io", "tracks": {"<id>": {"title": "...", "seconds": 180, "rights": "..."}}}
// Files live at <origin>/civ13-radio/<id>.mp3. Entries with a jukebox_owner are
// a player's own tracks: only that account can play them, on a music box.

#define APPROVED_MUSIC_MAX_TRACKS 16
#define APPROVED_MUSIC_RESYNC (15 SECONDS)
#define APPROVED_MUSIC_MAX_BOXES 4
/// Music box hearing range in tiles; volume falls 12 points a tile, as on Civ13's jukebox.
#define MUSIC_BOX_RANGE 7

/client/var/tmp/list/music_box_play
/client/var/tmp/music_box_gain
/client/var/tmp/music_box_synced

GLOBAL_DATUM(approved_music, /datum/approved_music)

/// Returns the approved music service, loading config/radio-music.json the first time.
/proc/approved_music_service()
	if(!GLOB.approved_music)
		GLOB.approved_music = new
		if(fexists("config/radio-music.json") && !GLOB.approved_music.load_catalogue(file2text("config/radio-music.json")))
			log_world("Approved music disabled: config/radio-music.json is invalid.")
	return GLOB.approved_music

/// Returns TRUE for "https://" followed by a lowercase DNS name with at least two labels and a letter-only top label.
// Checked label by label: one regex over the whole name misses names such as
// civ13.github.io in BYOND's engine.
/proc/approved_music_valid_origin(host)
	if(!istext(host) || length(host) > 160 || copytext(host, 1, 9) != "https://")
		return FALSE
	var/list/labels = splittext(copytext(host, 9), ".")
	if(length(labels) < 2)
		return FALSE
	var/regex/label_pattern = regex(@"^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$")
	for(var/label in labels)
		if(!label_pattern.Find(label) || label_pattern.match != label)
			return FALSE
	var/top = labels[length(labels)]
	if(findtext(top, regex(@"^(?:local|localhost|internal|lan|home|test|invalid)$")))
		return FALSE
	var/regex/top_pattern = regex(@"^[a-z]{2,24}$")
	return top_pattern.Find(top) && top_pattern.match == top

/datum/approved_music
	/// The HTTPS origin every track is fetched from.
	var/origin
	/// Track ID -> list("id", "title", "duration" in deciseconds, "owner" ckey or null).
	var/list/tracks = list()
	/// The track on air: list("id", "title", "duration", "start", "url"), or null.
	var/list/playing
	/// Timer that sends position snapshots while a track is on air.
	var/resync_timer
	/// Music box -> its track: list("id", "title", "duration", "start", "url", "owner").
	var/list/boxes = list()
	/// Timer that updates who hears each music box while any is playing.
	var/box_timer

/// Validates the catalogue JSON and keeps it. Returns FALSE and keeps nothing if any part is invalid.
/datum/approved_music/proc/load_catalogue(text)
	if(!istext(text) || !length(text) || length(text) > 8192)
		return FALSE
	var/list/document
	try
		document = json_decode(text)
	catch
		return FALSE
	if(!islist(document))
		return FALSE
	var/host = document["origin"]
	var/list/entries = document["tracks"]
	if(!approved_music_valid_origin(host) || !islist(entries) || !length(entries) || length(entries) > APPROVED_MUSIC_MAX_TRACKS)
		return FALSE
	var/regex/id_pattern = regex(@"^[a-z0-9][a-z0-9_-]{0,31}$")
	var/list/validated = list()
	for(var/id in entries)
		if(!istext(id) || !id_pattern.Find(id) || id_pattern.match != id)
			return FALSE
		var/list/track = entries[id]
		if(!islist(track))
			return FALSE
		var/title = track["title"]
		var/duration = track["seconds"]
		var/rights = track["rights"]
		if(!istext(title) || !length(trim(title)) || length(title) > 80 || !istext(rights) || !length(trim(rights)) || length(rights) > 180)
			return FALSE
		if(!isnum(duration) || duration != round(duration) || duration < 3 || duration > 900)
			return FALSE
		var/owner = track["jukebox_owner"]
		if(!isnull(owner) && (!istext(owner) || ckey(owner) != owner || !istext(track["approval"]) || !length(trim(track["approval"]))))
			return FALSE
		validated[id] = list("id" = id, "title" = title, "duration" = duration SECONDS, "owner" = owner)
	origin = host
	tracks = validated
	return TRUE

/// Puts a track on air for everyone. Returns FALSE for an unknown ID.
/datum/approved_music/proc/start(id)
	var/list/track = tracks[id]
	if(!track || track["owner"])
		return FALSE
	stop(FALSE)
	// Everyone's panel switches to the admin track; music boxes resume after it.
	for(var/client/C as anything in GLOB.clients)
		C.music_box_play = null
	playing = track.Copy()
	playing["start"] = world.time
	playing["url"] = "[origin]/civ13-radio/[id].mp3"
	for(var/client/C as anything in GLOB.clients)
		send_to(C)
	resync_timer = addtimer(CALLBACK(src, PROC_REF(resync)), APPROVED_MUSIC_RESYNC, TIMER_STOPPABLE | TIMER_LOOP)
	return TRUE

/// Takes the track off air and, if told to, stops it in every chat panel.
/datum/approved_music/proc/stop(notify = TRUE)
	if(resync_timer)
		deltimer(resync_timer)
		resync_timer = null
	if(!playing)
		return
	playing = null
	if(notify)
		for(var/client/C as anything in GLOB.clients)
			C.tgui_panel?.stop_music()

/// Seconds into the track on air.
/datum/approved_music/proc/elapsed()
	return (world.time - playing["start"]) / 10

/// Sends the track on air to one client, starting at the current moment.
/datum/approved_music/proc/send_to(client/C)
	if(!playing || !C?.prefs || !(C.prefs.toggles & SOUND_MIDI))
		return
	C.tgui_panel?.play_music(playing["url"], list("start" = elapsed(), "sync" = TRUE, "title" = playing["title"]))

/// Sends a position snapshot so each panel can correct drift, and ends the track when it is over.
/datum/approved_music/proc/resync()
	if(!playing)
		return
	if(world.time >= playing["start"] + playing["duration"])
		stop(FALSE)
		return
	var/list/payload = list("url" = playing["url"], "elapsed" = elapsed())
	for(var/client/C as anything in GLOB.clients)
		if(C.prefs && (C.prefs.toggles & SOUND_MIDI) && C.tgui_panel?.is_ready())
			C.tgui_panel.window.send_message("audio/syncMusic", payload)

/// Track IDs anyone may play: those without an owner.
/datum/approved_music/proc/shared_tracks()
	. = list()
	for(var/id in tracks)
		if(!tracks[id]["owner"])
			. += id

/// Track IDs the account (a ckey) may play on a music box: shared ones plus its own.
/datum/approved_music/proc/box_tracks(account)
	. = shared_tracks()
	for(var/id in tracks)
		if(account && tracks[id]["owner"] == account)
			. += id

/// Starts track id on box. Returns FALSE when user may not play it or too many boxes play.
/datum/approved_music/proc/start_box(obj/item/music_box/box, mob/user, id)
	if(QDELETED(box) || !(id in box_tracks(user?.ckey)))
		return FALSE
	if(!boxes[box] && length(boxes) >= APPROVED_MUSIC_MAX_BOXES)
		return FALSE
	var/list/track = tracks[id]
	var/list/play = track.Copy()
	play["start"] = world.time
	play["url"] = "[origin]/civ13-radio/[id].mp3"
	boxes[box] = play
	box.update_appearance()
	log_game("[key_name(user)] started [id] on a music box at [AREACOORD(box)]")
	if(!box_timer)
		box_timer = addtimer(CALLBACK(src, PROC_REF(tick_boxes)), 1 SECONDS, TIMER_STOPPABLE | TIMER_LOOP)
	tick_boxes()
	return TRUE

/// Stops box and silences everyone who was hearing it.
/datum/approved_music/proc/stop_box(obj/item/music_box/box)
	var/list/play = boxes[box]
	if(!play)
		return
	boxes -= box
	if(!QDELETED(box))
		box.update_appearance()
	for(var/client/C as anything in GLOB.clients)
		if(C.music_box_play == play)
			C.music_box_play = null
			C.tgui_panel?.stop_music()
	if(!length(boxes) && box_timer)
		deltimer(box_timer)
		box_timer = null

/// Each second: ends finished boxes and sends each listener the loudest box they hear.
/datum/approved_music/proc/tick_boxes()
	for(var/obj/item/music_box/box as anything in boxes.Copy())
		var/list/play = boxes[box]
		if(QDELETED(box) || world.time >= play["start"] + play["duration"])
			stop_box(box)
	var/list/heard = list()
	for(var/obj/item/music_box/box as anything in boxes)
		for(var/mob/listener in get_hearers_in_view(MUSIC_BOX_RANGE, box))
			var/client/C = listener.client
			if(!C?.prefs || !(C.prefs.toggles & SOUND_MIDI))
				continue
			var/gain = 100 - 12 * get_dist(get_turf(box), get_turf(listener))
			var/list/best = heard[C]
			if(gain > 0 && (!best || gain > best[2]))
				heard[C] = list(box, gain)
	for(var/client/C as anything in GLOB.clients)
		if(playing)
			continue
		var/list/hearing = heard[C]
		if(!hearing)
			if(C.music_box_play)
				C.music_box_play = null
				C.tgui_panel?.stop_music()
			continue
		var/list/play = boxes[hearing[1]]
		var/gain = hearing[2]
		var/elapsed = (world.time - play["start"]) / 10
		if(C.music_box_play != play)
			C.music_box_play = play
			C.tgui_panel?.play_music(play["url"], list("start" = elapsed, "sync" = TRUE, "gain" = gain, "title" = play["title"]))
		else if(gain != C.music_box_gain || world.time >= C.music_box_synced + APPROVED_MUSIC_RESYNC)
			if(C.tgui_panel?.is_ready())
				C.tgui_panel.window.send_message("audio/syncMusic", list("url" = play["url"], "elapsed" = elapsed, "gain" = gain))
		else
			continue
		C.music_box_gain = gain
		C.music_box_synced = world.time

/client/proc/play_approved_music()
	set category = "Admin.Fun"
	set name = "Play Approved Music"
	set desc = "Stream a host-approved MP3 to everyone's chat panel"
	if(!check_rights(R_SOUND))
		return
	var/datum/approved_music/music = approved_music_service()
	if(!length(music.shared_tracks()))
		to_chat(src, span_boldwarning("No approved music. The host adds tracks in config/radio-music.json."), confidential = TRUE)
		return
	var/list/choices = list()
	for(var/id in music.shared_tracks())
		choices["[music.tracks[id]["title"]] ([id])"] = id
	if(music.playing)
		choices["Stop the music"] = null
	var/choice = tgui_input_list(src, "Choose an approved track", "Play Approved Music", choices)
	if(!choice)
		return
	var/id = choices[choice]
	if(!id)
		music.stop()
		log_admin("[key_name(src)] stopped approved music")
		message_admins("[key_name_admin(src)] stopped approved music")
		return
	if(!music.start(id))
		return
	log_admin("[key_name(src)] played approved music [id]")
	message_admins("[key_name_admin(src)] played approved music: [music.tracks[id]["title"]] ([id])")
	SSblackbox.record_feedback("tally", "admin_verb", 1, "Play Approved Music")

#undef APPROVED_MUSIC_MAX_TRACKS
#undef APPROVED_MUSIC_RESYNC
#undef APPROVED_MUSIC_MAX_BOXES
#undef MUSIC_BOX_RANGE

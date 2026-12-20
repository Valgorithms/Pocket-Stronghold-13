// Host-approved MP3s streamed to every client's chat panel, ported from Civ13's
// radio music (Civ13/Civ13 code/modules/1713/radio_music.dm). The game sends
// only a track ID and the time into the track; each browser fetches the file
// straight from the host-configured HTTPS origin, and periodic snapshots keep
// late joiners and slow loaders on the same moment.
//
// config/radio-music.json uses Civ13's format:
//   {"origin": "https://civ13.github.io", "tracks": {"<id>": {"title": "...", "seconds": 180, "rights": "..."}}}
// Files live at <origin>/civ13-radio/<id>.mp3. Entries with a jukebox_owner are
// Civ13 player jukebox tracks and are skipped here.

#define APPROVED_MUSIC_MAX_TRACKS 16
#define APPROVED_MUSIC_RESYNC (15 SECONDS)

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
	/// Track ID -> list("id", "title", "duration" in deciseconds).
	var/list/tracks = list()
	/// The track on air: list("id", "title", "duration", "start", "url"), or null.
	var/list/playing
	/// Timer that sends position snapshots while a track is on air.
	var/resync_timer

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
		if(!isnull(track["jukebox_owner"]))
			continue
		validated[id] = list("id" = id, "title" = title, "duration" = duration SECONDS)
	origin = host
	tracks = validated
	return TRUE

/// Puts a track on air for everyone. Returns FALSE for an unknown ID.
/datum/approved_music/proc/start(id)
	var/list/track = tracks[id]
	if(!track)
		return FALSE
	stop(FALSE)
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

/client/proc/play_approved_music()
	set category = "Admin.Fun"
	set name = "Play Approved Music"
	set desc = "Stream a host-approved MP3 to everyone's chat panel"
	if(!check_rights(R_SOUND))
		return
	var/datum/approved_music/music = approved_music_service()
	if(!length(music.tracks))
		to_chat(src, span_boldwarning("No approved music. The host adds tracks in config/radio-music.json."), confidential = TRUE)
		return
	var/list/choices = list()
	for(var/id in music.tracks)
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

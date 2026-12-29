// BSM WebPanel Operator actions for Pocket Stronghold 13:
//   - players     online clients and their mobs
//   - inspect     read-only object/mob/turf summary and contents
//   - find        bounded atom search by type, optional name and z
//   - panel_view  chunked single-frame appearance dump (no HUD)
//   - panel_watch incremental live-view delta stream for BSM WebGL 2 live map (no HUD)
//
// All actions live in the "observe" scope (read-only) and plug into /datum/agent_api/ps13.

#define PS13_PANEL_VIEW_PART 24000
#define PS13_PANEL_VIEW_MAX_BYTES 4000000
#define PS13_PANEL_WATCH_IDLE 300
#define PS13_PANEL_WATCH_MAX_SESSIONS 8
#define PS13_PANEL_WATCH_MAX_THINGS 20000

/proc/ps13_panel_view_center(datum/target)
	if(isturf(target))
		return target
	if(!isatom(target) || isarea(target))
		agent_fail("bad_target", "a view needs a mob, an object or a tile")
	var/atom/movable/M = target
	for(var/atom/at = M; at && !isturf(at); at = at.loc)
		if(ismob(at))
			return at
	var/turf/T = get_turf(M)
	if(!T)
		agent_fail("invalid_state", "that is not on the map")
	return T

/datum/agent_action/players
	name = "players"
	scope = "observe"
	reads_only = TRUE

/datum/agent_action/players/perform(datum/agent_api/api, datum/agent_identity/A, list/req)
	var/list/rows = list()
	for(var/client/C as anything in GLOB.clients)
		if(!C)
			continue
		var/mob/M = C.mob
		var/area/AR = M ? get_area(M) : null
		var/list/row = list(
			"ckey" = C.ckey,
			"key" = C.key,
			"inactivity" = C.inactivity,
			"admin_rank" = C.holder ? C.holder.rank.name : null,
			"mob" = M ? api.encode(M) : null,
			"area" = AR ? AR.name : null,
		)
		if(isliving(M))
			var/mob/living/L = M
			row["stat"] = L.stat
			row["health"] = L.health
		rows += list(row)
	api.audit_read(A, "players", "[rows.len] online")
	return rows

/datum/agent_action/inspect
	name = "inspect"
	scope = "observe"
	reads_only = TRUE

/datum/agent_action/inspect/perform(datum/agent_api/api, datum/agent_identity/A, list/req)
	var/datum/target = api.resolve(req["target"])
	if(target == "global" || target == world || istype(target, /client) || api.protected_target(target))
		agent_fail("forbidden", "that object is not inspectable from the panel")
	var/list/out = list(
		"ref" = agent_ref(target),
		"type" = "[target.type]",
	)
	if(isatom(target))
		var/atom/At = target
		out["name"] = At.name
		out["desc"] = At.desc
		out["density"] = At.density
		var/turf/T = get_turf(At)
		if(T)
			out["x"] = T.x
			out["y"] = T.y
			out["z"] = T.z
		var/area/AR = get_area(At)
		if(AR)
			out["area"] = AR.name
		if(At.loc)
			out["loc"] = api.encode(At.loc)
		var/list/items = list()
		var/total = 0
		for(var/atom/C as anything in At.contents) // any storey
			total++
			if(items.len < 50)
				items += list(api.encode(C))
		out["contents"] = items
		out["contents_len"] = total
	if(ismob(target))
		var/mob/M = target
		out["ckey"] = M.ckey
		out["stat"] = M.stat
		if(isliving(M))
			var/mob/living/L = M
			out["health"] = L.health
			out["max_health"] = L.maxHealth
	api.audit_read(A, "inspect", "[out["name"] || out["type"]] ([out["ref"]])")
	return out

/datum/agent_action/find
	name = "find"
	scope = "observe"
	reads_only = TRUE

/datum/agent_action/find/perform(datum/agent_api/api, datum/agent_identity/A, list/req)
	var/raw_type = req["type"]
	if(!istext(raw_type) || copytext(raw_type, 1, 2) != "/")
		agent_fail("invalid_args", "type must be a path starting with /")
	var/path = text2path(raw_type)
	if(!ispath(path, /atom))
		agent_fail("bad_type", "type must be an /atom path")
	var/needle = istext(req["name"]) && length(req["name"]) ? lowertext(req["name"]) : null
	var/want_z = isnum(req["z"]) ? round(req["z"]) : null
	var/limit = clamp(round(text2num("[req["limit"]]") || 50), 1, 50)
	var/list/results = list()
	var/total = 0
	var/list/source = ispath(path, /mob) ? GLOB.mob_list : world
	for(var/atom/At in source)
		if(!istype(At, path))
			continue
		if(want_z)
			var/turf/T = get_turf(At)
			if(!T || T.z != want_z)
				continue
		if(needle && !findtext(lowertext("[At.name]"), needle))
			continue
		total++
		if(results.len < limit)
			results += list(api.encode(At))
	api.audit_read(A, "find", "[raw_type] -> [total]")
	return list("results" = results, "total" = total)

/datum/agent_action/panel_view
	name = "panel_view"
	scope = "observe"
	reads_only = TRUE
	var/tmp/list/held_views = null
	var/tmp/next_view_id = 0

/datum/agent_action/panel_view/perform(datum/agent_api/api, datum/agent_identity/A, list/req)
	var/part = round(text2num("[req["part"]]") || 1)
	LAZYINITLIST(held_views)
	var/list/held = held_views[A.name]
	var/label = null
	if(part > 1)
		if(!held || text2num("[req["view"]]") != held[1])
			agent_fail("view_gone", "That view was replaced; start again with part 1.")
	else
		var/datum/target = api.resolve(req["target"])
		if(target == "global")
			agent_fail("bad_target", "a view needs a mob, an object or a tile")
		var/radius = clamp(round(text2num("[req["radius"]]") || 7), 1, 7)
		var/atom/center = ps13_panel_view_center(target)
		var/list/dump = ps13_discord_view_dump(center, radius)
		dump["provenance"] = list("truthLayer" = "live-operator-view")
		var/text = json_encode(dump)
		if(length(text) > PS13_PANEL_VIEW_MAX_BYTES)
			agent_fail("too_large", "That view is too large; use a smaller radius.")
		held = list(++next_view_id, text)
		held_views[A.name] = held
		label = isturf(center) ? "[center.x], [center.y], [center.z]" : "[center]"
		api.audit_read(A, "panel_view", "[center] ([agent_ref(center)]) radius [radius]")
	var/text = held[2]
	var/parts = max(1, -round(-length_char(text) / PS13_PANEL_VIEW_PART))
	if(part < 1 || part > parts)
		agent_fail("bad_request", "part must be from 1 to [parts]")
	var/start = (part - 1) * PS13_PANEL_VIEW_PART + 1
	var/list/out = list(
		"view" = held[1],
		"part" = part,
		"parts" = parts,
		"chars" = length_char(text),
		"text" = copytext_char(text, start, start + PS13_PANEL_VIEW_PART),
	)
	if(label)
		out["name"] = label
	if(part == parts)
		held_views -= A.name
	return out

/datum/ps13_panel_watch
	var/id = 0
	var/agent_name
	var/last_read = 0
	var/frame = 0
	var/text
	var/head
	var/list/cells
	var/list/things
	var/list/thing_refs
	var/datum/discord_appearance_table/dump
	var/last_audited

/datum/ps13_panel_watch/proc/start_over()
	dump = discord_activity().new_appearance_table()
	things = list()
	thing_refs = list()
	head = null
	cells = list()

/datum/ps13_panel_watch/proc/thing_id(atom/movable/A)
	var/key = REF(A)
	. = things[key]
	if(!.)
		thing_refs += key
		. = thing_refs.len
		things[key] = .

/datum/ps13_panel_watch/proc/look(atom/center, radius)
	. = list()
	var/turf/here = get_turf(center)
	if(!here)
		agent_fail("invalid_state", "that is not on the map")
	var/center_storey = storey_of(center)
	var/mob/M = ismob(center) ? center : null
	var/see = M ? M.see_invisible : SEE_INVISIBLE_LIVING
	if(center_storey)
		see = max(see, STOREY_INVISIBILITY)
	var/x1 = max(1, here.x - radius)
	var/y1 = max(1, here.y - radius)
	var/x2 = min(world.maxx, here.x + radius)
	var/y2 = min(world.maxy, here.y + radius)
	var/list/areas = list()
	for(var/turf/T in block(locate(x1, y1, here.z), locate(x2, y2, here.z)))
		var/area/place = T.loc
		var/area_app = place ? areas[place] : null
		if(place && !area_app)
			area_app = dump.app_index(place, place.appearance)
			areas[place] = area_app
		var/list/cell = list(T.x, T.y, area_app, dump.app_index(T, T.appearance))
		for(var/atom/movable/A as anything in T) // any storey: filtered by storey_hidden_from()
			if(A.loc != T || A.invisibility > see)
				continue
			if(storey_hidden_from(A, center_storey, center_storey, TRUE))
				continue
			var/app = dump.app_index(A, A.appearance)
			var/tid = things[REF(A)] || thing_id(A)
			cell += list(app, A.step_x, A.step_y, tid, 0)
		.[T] = cell

/datum/ps13_panel_watch/proc/next_frame(atom/center, radius)
	if(!dump || dump.needs_reset() || thing_refs.len > PS13_PANEL_WATCH_MAX_THINGS)
		start_over()
	var/first = !dump.sent_appearances
	var/list/view = look(center, radius)
	var/turf/here = get_turf(center)
	var/center_storey = storey_of(center)
	var/mob/M = ismob(center) ? center : null
	var/see = M ? M.see_invisible : SEE_INVISIBLE_LIVING
	if(center_storey)
		see = max(see, STOREY_INVISIBILITY)
	var/label = isturf(center) ? "[here.x], [here.y], [here.z]" : "[center]"
	var/list/out = list(
		"region" = list(max(1, here.x - radius), max(1, here.y - radius), min(world.maxx, here.x + radius), min(world.maxy, here.y + radius), here.z),
		"center" = list(here.x, here.y),
		"world_size" = list(world.maxx, world.maxy, world.maxz),
		"radius" = radius,
		"see_invisible" = see,
		"plane_masters" = list(),
		"name" = label,
		"me" = M ? thing_id(M) : 0,
	)
	var/now_head = json_encode(out)
	var/changed = first || now_head != head
	head = now_head
	var/list/new_cells = list()
	var/list/old_cells = cells
	cells = view
	for(var/turf/T as anything in view)
		if(!(view[T] ~= old_cells[T]))
			new_cells += list(view[T])
	var/list/gone = list()
	for(var/turf/T as anything in old_cells)
		if(!view[T])
			gone += "[T.x],[T.y]"
	if(new_cells.len || gone.len)
		changed = TRUE
	if(!changed)
		return null
	out["cells"] = new_cells
	out["gone"] = gone
	out["delta"] = 1
	out["flat"] = 1
	out["icon_size"] = world.icon_size
	out["map_format"] = world.map_format
	out["reset"] = first ? 1 : 0
	out["appearances"] = dump.unsent_appearances()
	out["icons"] = dump.unsent_icons()
	dump.mark_sent()
	return json_encode(out)

/datum/agent_action/panel_watch
	name = "panel_watch"
	scope = "observe"
	reads_only = TRUE
	var/tmp/list/watches = null
	var/tmp/next_watch_id = 0

/datum/agent_action/panel_watch/perform(datum/agent_api/api, datum/agent_identity/A, list/req)
	LAZYINITLIST(watches)
	for(var/key in watches)
		var/datum/ps13_panel_watch/old = watches[key]
		if(world.time - old.last_read > PS13_PANEL_WATCH_IDLE)
			watches -= key
	var/req_watch = isnull(req["watch"]) ? 0 : round(text2num("[req["watch"]]") || 0)
	var/datum/ps13_panel_watch/W = req_watch > 0 ? watches["[req_watch]"] : null
	if(req_watch > 0 && (!W || W.agent_name != A.name))
		agent_fail("watch_gone", "That watch has ended.")
	var/part = round(text2num("[req["part"]]") || 1)
	if(part > 1)
		if(!W || !W.text || text2num("[req["frame"]]") != W.frame)
			agent_fail("watch_gone", "That frame was replaced.")
	else
		var/datum/target = api.resolve(req["target"])
		if(target == "global")
			agent_fail("bad_target", "a live view needs a mob, an object or a tile")
		var/radius = clamp(round(text2num("[req["radius"]]") || 7), 1, 7)
		var/atom/center = ps13_panel_view_center(target)
		if(!W)
			if(watches.len >= PS13_PANEL_WATCH_MAX_SESSIONS)
				agent_fail("busy", "Too many live watches are open.")
			W = new
			W.id = ++next_watch_id
			W.agent_name = A.name
			W.start_over()
			watches["[W.id]"] = W
			api.audit_read(A, "panel_watch", "started [center] ([agent_ref(center)]) radius [radius]")
			W.last_audited = isturf(center) ? "turf" : agent_ref(center)
		else if(!isturf(center) && W.last_audited != agent_ref(center))
			api.audit_read(A, "panel_watch", "jumped to [center] ([agent_ref(center)]) radius [radius]")
			W.last_audited = agent_ref(center)
		W.last_read = world.time
		W.frame++
		W.text = W.next_frame(center, radius)
		if(!W.text)
			return list("watch" = W.id, "same" = TRUE)
		if(length(W.text) > PS13_PANEL_VIEW_MAX_BYTES)
			watches -= "[W.id]"
			agent_fail("too_large", "That view is too large to send.")
	W.last_read = world.time
	var/parts = max(1, -round(-length_char(W.text) / PS13_PANEL_VIEW_PART))
	if(part < 1 || part > parts)
		agent_fail("bad_request", "part must be from 1 to [parts]")
	var/start = (part - 1) * PS13_PANEL_VIEW_PART + 1
	. = list(
		"watch" = W.id,
		"frame" = W.frame,
		"part" = part,
		"parts" = parts,
		"text" = copytext_char(W.text, start, start + PS13_PANEL_VIEW_PART),
	)
	if(part == parts)
		W.text = null

#undef PS13_PANEL_VIEW_PART
#undef PS13_PANEL_VIEW_MAX_BYTES
#undef PS13_PANEL_WATCH_IDLE
#undef PS13_PANEL_WATCH_MAX_SESSIONS
#undef PS13_PANEL_WATCH_MAX_THINGS

// How rain and snow look and sound to whoever is out on the surface (weather.dm says when they fall).
//
// The game's own window: drops fall as particles over the whole screen, on a plane under the darkness
// and the light, so what is out of sight stays black and the night dims them. What is under a roof
// is masked: a picture on each such tile in view goes on WEATHER_COVER_PLANE, which is never seen itself.
// A turned or tilted view is drawn over the game, so there the drops go over that and nothing is masked.
//
// The page that shows the game in a browser has no such planes: there each tile under the open sky
// gets a tile of falling rain (/datum/discord_activity/ps13/weather_app_index()).
//
// The pictures are drawn by tools/sprites/create_weather.py: thin, pale and see-through.

#define WEATHER_ICON 'dwarfs/icons/effects/weather.dmi'
#define WEATHER_SOUND 'sound/ambience/rain_mid.ogg'
/// The sheet of rain for the browser is this many tiles wide and high. As SHEET in create_weather.py.
#define WEATHER_SHEET 4
/// How loud rain is out in it, and under a roof on the surface.
#define WEATHER_LOUD 22
#define WEATHER_MUFFLED 9
/// How many tiles past the edge of the view the roofs are masked, for whoever walks on before the next look.
#define COVER_MARGIN 5
/// The layer of the browser's rain, under its darkness (PS13_DISCORD_DARK_LAYER).
#define PS13_DISCORD_WEATHER_LAYER 99

/particles/weather
	icon = WEATHER_ICON
	width = 1100
	height = 900
	spawning = 0

/particles/weather/rain
	icon_state = "drop"
	count = 750
	color = "#ffffffa8"
	lifespan = generator("num", 6, 10, NORMAL_RAND)
	fadein = 2
	fade = 3
	position = generator("box", list(-520, -260, 0), list(560, 440, 0))
	velocity = list(-2, -23, 0)

/// The rain of evil land: fewer drops, heavier and slower. It takes the colour of its kind.
/particles/weather/rain/foul
	icon_state = "foul_drop"
	count = 700
	lifespan = generator("num", 10, 15, NORMAL_RAND)
	velocity = list(-1, -15, 0)

/particles/weather/snow
	icon_state = "flake"
	count = 500
	color = "#ffffffc8"
	lifespan = generator("num", 50, 80, NORMAL_RAND)
	fadein = 12
	fade = 15
	position = generator("box", list(-520, -260, 0), list(560, 440, 0))
	velocity = generator("box", list(-0.8, -4, 0), list(0.8, -2.6, 0))
	drift = generator("box", list(-0.04, 0, 0), list(0.04, 0, 0))

/// The rain or snow over one player's screen.
/atom/movable/screen/weather
	name = ""
	icon = null
	screen_loc = "CENTER"
	plane = WEATHER_PLANE
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	/// FALLING_RAIN, FALLING_SNOW or FALLING_FOUL while it falls.
	var/kind

/// Lets new_kind fall from now on. With null no new drops come, and the last ones fall and fade.
/atom/movable/screen/weather/proc/fall(new_kind)
	if(kind == new_kind)
		return
	kind = new_kind
	switch(kind)
		if(FALLING_RAIN)
			particles = new /particles/weather/rain
			particles.spawning = 75
		if(FALLING_FOUL)
			particles = new /particles/weather/rain/foul
			particles.color = "[embark_site().foul_rain()?.colour]c0"
			particles.spawning = 45
		if(FALLING_SNOW)
			particles = new /particles/weather/snow
			particles.spawning = 7
		else
			if(particles)
				particles.spawning = 0

/atom/movable/screen/plane_master/weather
	name = "weather plane master"
	plane = WEATHER_PLANE
	appearance_flags = PLANE_MASTER
	blend_mode = BLEND_OVERLAY
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	render_relay_plane = RENDER_PLANE_GAME

/atom/movable/screen/plane_master/weather/Initialize(mapload)
	. = ..()
	add_filter("roofs", 1, alpha_mask_filter(render_source = WEATHER_COVER_RENDER_TARGET, flags = MASK_INVERSE))

/atom/movable/screen/plane_master/weather_cover
	name = "weather cover plane master"
	plane = WEATHER_COVER_PLANE
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	render_target = WEATHER_COVER_RENDER_TARGET
	render_relay_plane = null

/atom/movable/screen/plane_master/weather_tilt
	name = "tilted weather plane master"
	plane = WEATHER_TILT_PLANE
	appearance_flags = PLANE_MASTER
	blend_mode = BLEND_OVERLAY
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	render_relay_plane = RENDER_PLANE_MASTER

/client
	var/tmp/atom/movable/screen/weather/weather_view
	/// The pictures that mask the roofs in view: turf -> image.
	var/tmp/list/weather_covers
	/// How loud the rain plays to this player.
	var/tmp/weather_volume = 0

/// What the player's mob, or whoever looks on, has of the weather. Called every two seconds.
/client/proc/show_weather()
	var/kind = GLOB.fortress.falling()
	var/turf/here = kind && mob && !isnewplayer(mob) ? get_turf(mob) : null
	var/storey = here ? storey_of(mob) : 0
	if(!here || !is_on_surface(mob) || !(here.loc in GLOB.outdoors.sky_areas()))
		hide_weather()
		return
	if(!weather_view)
		weather_view = new
	var/turned = free_view_turned()
	weather_view.plane = turned ? WEATHER_TILT_PLANE : WEATHER_PLANE
	// The night dims what is under it, but not what is over a turned view.
	weather_view.alpha = turned ? round(255 * max(0.35, GLOB.outdoors.brightness())) : 255
	weather_view.fall(kind)
	screen |= weather_view
	cover_roofs(here, storey, turned)
	var/loud = 0
	if(kind != FALLING_SNOW && (prefs?.toggles & SOUND_AMBIENCE))
		loud = falls_on(here, storey) ? WEATHER_LOUD : WEATHER_MUFFLED
	hear_weather(loud)

/// Takes the weather off this player's screen at once: they are under the ground, or it is over.
/client/proc/hide_weather()
	hear_weather(0)
	if(!weather_view)
		return
	if(!GLOB.fortress.falling() && weather_view.kind)
		weather_view.fall(null) // the last drops fall, and the next look takes the rest away
		return
	screen -= weather_view
	QDEL_NULL(weather_view)
	for(var/turf/T as anything in weather_covers)
		images -= weather_covers[T]
	weather_covers = null

/// Masks the tiles in view that are under a roof.
/client/proc/cover_roofs(turf/here, storey, turned)
	var/list/before = weather_covers
	var/list/now = list()
	if(!turned)
		var/list/size = getviewsize(view)
		for(var/turf/T as anything in RECT_TURFS(round(size[1] / 2) + COVER_MARGIN, round(size[2] / 2) + COVER_MARGIN, here))
			// Rain does fall on the tops of walls and rocks.
			if(isclosedturf(T) || falls_on(T, storey))
				continue
			var/image/cover = before?[T]
			if(!cover)
				cover = image('icons/effects/alphacolors.dmi', T, "white")
				cover.plane = WEATHER_COVER_PLANE
				cover.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
				images += cover
			now[T] = cover
	for(var/turf/T as anything in before)
		if(!now[T])
			images -= before[T]
	weather_covers = now

/client/proc/hear_weather(volume)
	if(volume == weather_volume)
		return
	var/playing = weather_volume > 0
	weather_volume = volume
	if(!volume)
		SEND_SOUND(src, sound(null, channel = CHANNEL_WEATHER))
		return
	var/sound/S = sound(WEATHER_SOUND, repeat = TRUE, wait = FALSE, volume = volume, channel = CHANNEL_WEATHER)
	if(playing)
		S.status = SOUND_UPDATE
	SEND_SOUND(src, S)

// ---- the page in a browser ------------------------------------------------------------

/// The number of the picture of falling rain or snow on T.
/datum/discord_activity/ps13/proc/weather_app_index(datum/discord_watch/ps13/W, datum/discord_appearance_table/D, turf/T, kind)
	var/state = "[kind]-[T.x % WEATHER_SHEET]-[T.y % WEATHER_SHEET]"
	var/cached = W.weather_apps[state]
	if(cached)
		return cached
	var/image/drops = image(WEATHER_ICON, null, state)
	if(kind == FALLING_FOUL)
		drops.color = embark_site().foul_rain()?.colour
	drops.plane = ABOVE_GAME_PLANE
	drops.layer = PS13_DISCORD_WEATHER_LAYER
	drops.mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	drops.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	. = D.app_index(drops)
	W.weather_apps[state] = .

/// How dark the four corners of T, on a storey under the sky, are to somebody on the page, 0 to 255 each, or null by
/// day. lit is the light of the lamps carried about there (storey_lit_turfs()).
/proc/outdoor_darkness(turf/T, list/lit)
	var/sky = GLOB.outdoors.brightness()
	if(sky >= 0.94 || !(T.loc in GLOB.outdoors.sky_areas()))
		return null
	. = list()
	// A lamp shows little on a dull day.
	var/shows = clamp((0.85 - sky) * 2.5, 0, 1)
	var/list/carried = lit?[T]
	var/list/corners = list(T.lighting_corner_SW, T.lighting_corner_SE, T.lighting_corner_NW, T.lighting_corner_NE)
	for(var/i in 1 to 4)
		var/datum/lighting_corner/corner = corners[i]
		var/lamp = max(corner ? max(corner.lum_r, corner.lum_g, corner.lum_b) : 0, carried ? carried[i] : 0)
		. += round(255 * (1 - clamp(sky + lamp * shows, 0, 1)))

/// Lets everybody who plays in a browser hear the rain where they are.
/proc/ps13_discord_weather_sound()
	var/datum/discord_activity/DA = discord_activity()
	if(!length(DA?.watches))
		return
	var/raining = GLOB.fortress.falling() in list(FALLING_RAIN, FALLING_FOUL)
	for(var/did in DA.watches)
		var/datum/discord_watch/W = DA.watches[did]
		var/mob/M = W?.playing ? W.target_mob() : null
		var/volume = 0
		if(raining && M && !isnewplayer(M) && is_on_surface(M) && (get_area(M) in GLOB.outdoors.sky_areas()))
			volume = falls_on(M) ? WEATHER_LOUD : WEATHER_MUFFLED
		if(W)
			W.hear_loop(CHANNEL_WEATHER, "[WEATHER_SOUND]", volume)

#undef WEATHER_ICON
#undef WEATHER_SOUND
#undef WEATHER_SHEET
#undef WEATHER_LOUD
#undef WEATHER_MUFFLED
#undef COVER_MARGIN
#undef PS13_DISCORD_WEATHER_LAYER

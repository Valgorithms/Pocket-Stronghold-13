/particles/smoke
	icon = 'dwarfs/icons/effects/particles.dmi'
	icon_state = list("smoke1", "smoke2")
	width = 500
	height = 500
	count = 20
	spawning = 0
	lifespan = 0.6 SECONDS
	fade = 0.5 SECONDS
	gravity = list(0, 1)
	velocity = generator("box", list(-1, 0.7), list(1, 2))
	drift = generator("box", list(-1, 0), list(1, 0))

/particles/smoke/oven
	position = generator("box", list(-1, 22), list(1, 24))

/particles/smoke/smelter
	position = generator("box", list(-3, 13), list(3, 17))

/particles/smoke/forge
	position = generator("box", list(-6, 32), list(6, 35))

/particles/smoke/alloy_smelter
	position = generator("box", list(-5, 26), list(5, 30))

/// A thin column that climbs slowly off an open fire.
/particles/smoke/campfire
	lifespan = 2.2 SECONDS
	fade = 1.4 SECONDS
	fadein = 0.4 SECONDS
	color = "#c8c4c0a0"
	gravity = list(0, 0.03)
	velocity = generator("box", list(-0.2, 0.7), list(0.2, 1.1))
	drift = generator("box", list(-0.06, 0), list(0.06, 0))
	position = generator("box", list(-4, 2), list(4, 6))

/// From between the plates of a stove.
/particles/smoke/campfire/stove
	position = generator("box", list(-10, 0), list(10, 3))

/// From the firebox of a brewery, up past its kettle.
/particles/smoke/campfire/brewery
	position = generator("box", list(-6, 14), list(6, 17))

/// The warmth of rotting leaves, thin and slow.
/particles/smoke/campfire/steam
	color = "#e4eae880"
	velocity = generator("box", list(-0.15, 0.4), list(0.15, 0.7))
	position = generator("box", list(-9, 3), list(9, 8))

/// Smoke rises off this thing: amount puffs a tick, none for 0. Things that never burned have no
/// particles of their own.
/atom/movable/proc/give_off_smoke(kind, amount)
	if(amount && !particles)
		particles = new kind
	if(particles)
		particles.spawning = amount

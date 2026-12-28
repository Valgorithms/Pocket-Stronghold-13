/datum/skill/swimming
	name = "Swimming"
	title = "Swimmer"
	desc = "Cross deep water. The better the swimmer, the faster they are and the later they tire."
	modifiers = list(
		// How much slower than on land
		SKILL_SPEED_MODIFIER = list(5, 4, 3.5, 3, 2.7, 2.4, 2.1, 1.8, 1.5, 1.2, 1),
		// Stamina for two seconds of it
		SKILL_AMOUNT_MAX_MODIFIER = list(30, 12, 10, 8, 6, 5, 4, 3, 2, 1, 0)
	)

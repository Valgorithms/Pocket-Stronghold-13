/datum/skill/hunting
	name = "Hunting"
	title = "Hunter"
	desc = "Read tracks and come near game before it notices. A better hunter gets closer and tells more from a track."
	modifiers = list(
		// How far away game notices them, as a share.
		SKILL_SPEED_MODIFIER = list(1, 0.95, 0.9, 0.85, 0.8, 0.75, 0.7, 0.65, 0.6, 0.55, 0.5)
		)

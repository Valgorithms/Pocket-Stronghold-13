/datum/skill/ambush
	name = "Ambushing"
	title = "Ambusher"
	desc = "Sneak up on people unseen, and strike harder when they don't expect it."
	modifiers = list(
		// How much slower than walking upright
		SKILL_SPEED_MODIFIER = list(2.5, 2.2, 1.9, 1.7, 1.5, 1.3, 1.1, 0.9, 0.7, 0.5, 0.3),
		// How likely they are noticed, as a share of somebody without the skill
		SKILL_PROBS_MODIFIER = list(1, 0.85, 0.75, 0.65, 0.57, 0.5, 0.43, 0.37, 0.31, 0.25, 0.2)
	)

// Personality facets and values, after Dwarf Fortress's personality system.
//
// Every sentient creature has 50 personality facets (0-100, seven levels with
// 40-60 Neutral producing no report) and 33 separate personality values
// (-50..+50, seven levels with -10..+10 Neutral producing no report).
//
// Facets are species-biased via /datum/species (e.g. dwarves sit slightly above
// average on GREED with median 55; goblins are capped low on ALTRUISM with
// median 25 and cap 50). Values are a separate belief model with cultural
// species biases and defined conflict relationships with facets.
//
// Profiles are generated deterministically from a creature's stable identity
// key (fortress_identity_key, persisted in fortress_uid across ownership
// changes and saves) and species, so the same dwarf keeps identical facets and
// values across claiming and saves without needing extra save data.

/// Definition of a single Dwarf Fortress personality facet (0-100), optionally
/// specialized with a species' min/median/max bias.
/datum/personality_facet
	/// Canonical DF facet token (one of FACET_*).
	var/token
	/// Lowest score this species may roll (0-100).
	var/min_value = PERSONALITY_FACET_MIN
	/// Median score this species rolls (0-100).
	var/median_value = PERSONALITY_FACET_MEDIAN
	/// Highest score this species may roll (0-100).
	var/max_value = PERSONALITY_FACET_MAX
	/// TRUE for facets marked with a dagger on the DF wiki (>60 vs <40 forms grudges).
	var/grudge_forming = FALSE
	/// Brief overview phrase when high (>60).
	var/high_summary
	/// Brief overview phrase when low (<40).
	var/low_summary
	/// Non-neutral level name (FACET_LEVEL_*) -> description text.
	var/list/descriptions
	/// Conflicting value token (VALUE_*) -> FACET_CONFLICT_OPPOSITE or FACET_CONFLICT_SAME.
	var/list/conflicts

/datum/personality_facet/New(
	facet_token,
	is_grudge_forming = FALSE,
	high_text = null,
	low_text = null,
	list/level_descriptions = null,
	list/value_conflicts = null,
	min_val = PERSONALITY_FACET_MIN,
	median_val = PERSONALITY_FACET_MEDIAN,
	max_val = PERSONALITY_FACET_MAX
)
	token = facet_token
	grudge_forming = is_grudge_forming
	high_summary = high_text
	low_summary = low_text
	descriptions = level_descriptions
	conflicts = value_conflicts
	min_value = clamp(min_val, PERSONALITY_FACET_MIN, PERSONALITY_FACET_MAX)
	max_value = clamp(max_val, min_value, PERSONALITY_FACET_MAX)
	median_value = clamp(median_val, min_value, max_value)

/// Returns a copy of this facet definition with the given species bias bounds.
/datum/personality_facet/proc/clone_with_bias(min_val, median_val, max_val)
	return new /datum/personality_facet(
		token,
		grudge_forming,
		high_summary,
		low_summary,
		descriptions,
		conflicts,
		min_val,
		median_val,
		max_val
	)

/// Returns the Traits-tab report line for score, or null if Neutral (40-60).
/datum/personality_facet/proc/report(score)
	var/level = personality_facet_level(score)
	if(level == FACET_LEVEL_NEUTRAL)
		return null
	return descriptions?[level]

/// Returns the brief overview summary phrase for score, or null if Neutral (40-60).
/datum/personality_facet/proc/summary(score)
	if(score > FACET_THRESHOLD_NEUTRAL_MAX)
		return high_summary
	if(score < FACET_THRESHOLD_NEUTRAL_MIN)
		return low_summary
	return null

/// TRUE when facet_score and value_score actively clash under this facet's conflict rules.
/datum/personality_facet/proc/conflicts_with(value_token, facet_score, value_score)
	if(!conflicts)
		return FALSE
	var/direction = conflicts[value_token]
	if(!direction)
		return FALSE
	var/facet_sign = 0
	if(facet_score > FACET_THRESHOLD_NEUTRAL_MAX)
		facet_sign = 1
	else if(facet_score < FACET_THRESHOLD_NEUTRAL_MIN)
		facet_sign = -1
	if(!facet_sign)
		return FALSE
	var/value_sign = 0
	if(value_score > VALUE_THRESHOLD_NEUTRAL_MAX)
		value_sign = 1
	else if(value_score < VALUE_THRESHOLD_NEUTRAL_MIN)
		value_sign = -1
	if(!value_sign)
		return FALSE
	if(direction == FACET_CONFLICT_OPPOSITE)
		return facet_sign != value_sign
	if(direction == FACET_CONFLICT_SAME)
		return facet_sign == value_sign
	return FALSE

/// Definition of a single Dwarf Fortress personality value (-50..+50), separate
/// from facets, optionally specialized with a species' cultural bias.
/datum/personality_value
	/// Canonical DF value token (one of VALUE_*).
	var/token
	/// Lowest score this species may roll (-50..+50).
	var/min_value = PERSONALITY_VALUE_MIN
	/// Median score this species rolls (-50..+50).
	var/median_value = PERSONALITY_VALUE_MEDIAN
	/// Highest score this species may roll (-50..+50).
	var/max_value = PERSONALITY_VALUE_MAX
	/// Level name (VALUE_LEVEL_*) -> description text.
	var/list/descriptions

/datum/personality_value/New(
	value_token,
	list/level_descriptions = null,
	min_val = PERSONALITY_VALUE_MIN,
	median_val = PERSONALITY_VALUE_MEDIAN,
	max_val = PERSONALITY_VALUE_MAX
)
	token = value_token
	descriptions = level_descriptions
	min_value = clamp(min_val, PERSONALITY_VALUE_MIN, PERSONALITY_VALUE_MAX)
	max_value = clamp(max_val, min_value, PERSONALITY_VALUE_MAX)
	median_value = clamp(median_val, min_value, max_value)

/// Returns a copy of this value definition with the given cultural bias bounds.
/datum/personality_value/proc/clone_with_bias(min_val, median_val, max_val)
	return new /datum/personality_value(token, descriptions, min_val, median_val, max_val)

/// Returns the description text for any score (including Neutral).
/datum/personality_value/proc/describe(score)
	return descriptions?[personality_value_level(score)]

/// Returns the Values-tab report line for score, or null if Neutral (-10..+10).
/datum/personality_value/proc/report(score)
	var/level = personality_value_level(score)
	if(level == VALUE_LEVEL_NEUTRAL)
		return null
	return descriptions?[level]

// ---- 7-level tables ----

/// Maps a 0-100 facet score to its Dwarf Fortress seven-level name.
/proc/personality_facet_level(score)
	var/val = clamp(score, PERSONALITY_FACET_MIN, PERSONALITY_FACET_MAX)
	if(val <= FACET_THRESHOLD_LOWEST_MAX)
		return FACET_LEVEL_LOWEST
	if(val <= FACET_THRESHOLD_VERY_LOW_MAX)
		return FACET_LEVEL_VERY_LOW
	if(val <= FACET_THRESHOLD_LOW_MAX)
		return FACET_LEVEL_LOW
	if(val <= FACET_THRESHOLD_NEUTRAL_MAX)
		return FACET_LEVEL_NEUTRAL
	if(val <= FACET_THRESHOLD_HIGH_MAX)
		return FACET_LEVEL_HIGH
	if(val <= FACET_THRESHOLD_VERY_HIGH_MAX)
		return FACET_LEVEL_VERY_HIGH
	return FACET_LEVEL_HIGHEST

/// Maps a -50..+50 value score to its Dwarf Fortress seven-level name.
/proc/personality_value_level(score)
	var/val = clamp(score, PERSONALITY_VALUE_MIN, PERSONALITY_VALUE_MAX)
	if(val <= VALUE_THRESHOLD_ABHORRENCE_MAX)
		return VALUE_LEVEL_ABHORRENCE
	if(val <= VALUE_THRESHOLD_VERY_NEGATIVE_MAX)
		return VALUE_LEVEL_VERY_NEGATIVE
	if(val <= VALUE_THRESHOLD_NEGATIVE_MAX)
		return VALUE_LEVEL_NEGATIVE
	if(val <= VALUE_THRESHOLD_NEUTRAL_MAX)
		return VALUE_LEVEL_NEUTRAL
	if(val <= VALUE_THRESHOLD_POSITIVE_MAX)
		return VALUE_LEVEL_POSITIVE
	if(val <= VALUE_THRESHOLD_VERY_POSITIVE_MAX)
		return VALUE_LEVEL_VERY_POSITIVE
	return VALUE_LEVEL_ABSOLUTISM

/// Returns the report text for a facet token at score, or null if Neutral (40-60) or unknown.
/proc/personality_facet_report(token, score)
	var/list/registry = personality_facet_registry()
	var/datum/personality_facet/facet = registry[token]
	if(!facet)
		return null
	return facet.report(score)

/// Returns the report text for a value token at score, or null if Neutral (-10..+10) or unknown.
/proc/personality_value_report(token, score)
	var/list/registry = personality_value_registry()
	var/datum/personality_value/val = registry[token]
	if(!val)
		return null
	return val.report(score)

// ---- Canonical 50-facet and 33-value registries ----

/// Returns the cached assoc list of all 50 canonical DF facets (FACET_* -> /datum/personality_facet).
/proc/personality_facet_registry()
	var/static/list/registry
	if(islist(registry))
		return registry
	registry = list()
	registry[FACET_LOVE_PROPENSITY] = new /datum/personality_facet(
		FACET_LOVE_PROPENSITY,
		FALSE,
		"Quick to love",
		"Slow to love",
		list(
			FACET_LEVEL_HIGHEST = "is always in love with somebody and easily develops positive feelings",
			FACET_LEVEL_VERY_HIGH = "very easily falls into love and develops positive feelings",
			FACET_LEVEL_HIGH = "can easily fall in love or develop positive sentiments",
			FACET_LEVEL_LOW = "does not easily fall in love and rarely develops positive sentiments",
			FACET_LEVEL_VERY_LOW = "is not the type to fall in love or even develop positive feelings",
			FACET_LEVEL_LOWEST = "never falls in love or develops positive feelings toward anything"
		),
		list(VALUE_ROMANCE = FACET_CONFLICT_OPPOSITE)
	)
	registry[FACET_HATE_PROPENSITY] = new /datum/personality_facet(
		FACET_HATE_PROPENSITY,
		FALSE,
		"Hateful",
		"Slow to hate",
		list(
			FACET_LEVEL_HIGHEST = "is often inflamed by hatred and easily develops hatred toward things",
			FACET_LEVEL_VERY_HIGH = "is prone to hatreds and often develops negative feelings",
			FACET_LEVEL_HIGH = "is quick to form negative views about things",
			FACET_LEVEL_LOW = "does not easily hate or develop negative feelings",
			FACET_LEVEL_VERY_LOW = "very rarely develops negative feelings toward things",
			FACET_LEVEL_LOWEST = "never feels hatred toward anyone or anything"
		)
	)
	registry[FACET_ENVY_PROPENSITY] = new /datum/personality_facet(
		FACET_ENVY_PROPENSITY,
		FALSE,
		"Envious",
		"Not envious",
		list(
			FACET_LEVEL_HIGHEST = "is consumed by overpowering feelings of jealousy",
			FACET_LEVEL_VERY_HIGH = "is prone to strong feelings of jealousy",
			FACET_LEVEL_HIGH = "often feels envious of others",
			FACET_LEVEL_LOW = "doesn't often feel envious of others",
			FACET_LEVEL_VERY_LOW = "is rarely jealous",
			FACET_LEVEL_LOWEST = "never envies others their status, situation or possessions"
		)
	)
	registry[FACET_CHEER_PROPENSITY] = new /datum/personality_facet(
		FACET_CHEER_PROPENSITY,
		FALSE,
		"Cheerful",
		"Cheerless",
		list(
			FACET_LEVEL_HIGHEST = "often feels filled with joy",
			FACET_LEVEL_VERY_HIGH = "can be very happy and optimistic",
			FACET_LEVEL_HIGH = "is often cheerful",
			FACET_LEVEL_LOW = "is rarely happy or enthusiastic",
			FACET_LEVEL_VERY_LOW = "is dour as a rule",
			FACET_LEVEL_LOWEST = "is never the slightest bit cheerful about anything"
		),
		list(VALUE_MERRIMENT = FACET_CONFLICT_OPPOSITE)
	)
	registry[FACET_DEPRESSION_PROPENSITY] = new /datum/personality_facet(
		FACET_DEPRESSION_PROPENSITY,
		FALSE,
		"Depression-prone",
		"Not easily depressed",
		list(
			FACET_LEVEL_HIGHEST = "is frequently depressed",
			FACET_LEVEL_VERY_HIGH = "is often sad and dejected",
			FACET_LEVEL_HIGH = "often feels discouraged",
			FACET_LEVEL_LOW = "rarely feels discouraged",
			FACET_LEVEL_VERY_LOW = "almost never feels discouraged",
			FACET_LEVEL_LOWEST = "never feels discouraged"
		)
	)
	registry[FACET_ANGER_PROPENSITY] = new /datum/personality_facet(
		FACET_ANGER_PROPENSITY,
		FALSE,
		"Anger-prone",
		"Slow to anger",
		list(
			FACET_LEVEL_HIGHEST = "is in a constant state of internal rage",
			FACET_LEVEL_VERY_HIGH = "is very quick to anger",
			FACET_LEVEL_HIGH = "is quick to anger",
			FACET_LEVEL_LOW = "is slow to anger",
			FACET_LEVEL_VERY_LOW = "is very slow to anger",
			FACET_LEVEL_LOWEST = "never becomes angry"
		)
	)
	registry[FACET_ANXIETY_PROPENSITY] = new /datum/personality_facet(
		FACET_ANXIETY_PROPENSITY,
		FALSE,
		"Anxious",
		"Not anxious",
		list(
			FACET_LEVEL_HIGHEST = "is a nervous wreck",
			FACET_LEVEL_VERY_HIGH = "is always tense and jittery",
			FACET_LEVEL_HIGH = "is often nervous",
			FACET_LEVEL_LOW = "has a calm demeanor",
			FACET_LEVEL_VERY_LOW = "has a very calm demeanor",
			FACET_LEVEL_LOWEST = "has an incredibly calm demeanor"
		)
	)
	registry[FACET_LUST_PROPENSITY] = new /datum/personality_facet(
		FACET_LUST_PROPENSITY,
		FALSE,
		"Lustful",
		"Not lustful",
		list(
			FACET_LEVEL_HIGHEST = "is constantly ablaze with feelings of lust",
			FACET_LEVEL_VERY_HIGH = "is prone to strong feelings of lust",
			FACET_LEVEL_HIGH = "often feels lustful",
			FACET_LEVEL_LOW = "does not often feel lustful",
			FACET_LEVEL_VERY_LOW = "rarely looks on others with lust",
			FACET_LEVEL_LOWEST = "never feels lustful passions"
		)
	)
	registry[FACET_STRESS_VULNERABILITY] = new /datum/personality_facet(
		FACET_STRESS_VULNERABILITY,
		FALSE,
		"Easily stressed",
		"Resilient",
		list(
			FACET_LEVEL_HIGHEST = "becomes completely helpless in stressful situations",
			FACET_LEVEL_VERY_HIGH = "cracks easily under pressure",
			FACET_LEVEL_HIGH = "doesn't handle stress well",
			FACET_LEVEL_LOW = "can handle stress",
			FACET_LEVEL_VERY_LOW = "is confident under pressure",
			FACET_LEVEL_LOWEST = "is impervious to the effects of stress"
		)
	)
	registry[FACET_GREED] = new /datum/personality_facet(
		FACET_GREED,
		FALSE,
		"Greedy",
		"Not greedy",
		list(
			FACET_LEVEL_HIGHEST = "is as avaricious as they come, obsessed with acquiring wealth",
			FACET_LEVEL_VERY_HIGH = "is very greedy",
			FACET_LEVEL_HIGH = "has a greedy streak",
			FACET_LEVEL_LOW = "doesn't focus on material goods",
			FACET_LEVEL_VERY_LOW = "desires little for themself in the way of possessions",
			FACET_LEVEL_LOWEST = "often neglects their own wellbeing, having no interest in material goods"
		)
	)
	registry[FACET_IMMODERATION] = new /datum/personality_facet(
		FACET_IMMODERATION,
		FALSE,
		"Intemperate",
		"Temperate",
		list(
			FACET_LEVEL_HIGHEST = "is ruled by irresistible cravings and urges",
			FACET_LEVEL_VERY_HIGH = "feels strong urges and seeks short-term rewards",
			FACET_LEVEL_HIGH = "occasionally overindulges",
			FACET_LEVEL_LOW = "doesn't often experience strong cravings or urges",
			FACET_LEVEL_VERY_LOW = "only rarely feels strong cravings or urges",
			FACET_LEVEL_LOWEST = "never feels tempted to overindulge in anything"
		),
		list(VALUE_SELF_CONTROL = FACET_CONFLICT_SAME)
	)
	registry[FACET_VIOLENT] = new /datum/personality_facet(
		FACET_VIOLENT,
		TRUE,
		"Brawler",
		"Avoid fights",
		list(
			FACET_LEVEL_HIGHEST = "is given to rough-and-tumble brawling, even to the point of starting fights for no reason",
			FACET_LEVEL_VERY_HIGH = "would never pass up a chance for a good fistfight",
			FACET_LEVEL_HIGH = "likes to brawl",
			FACET_LEVEL_LOW = "tends to avoid any physical confrontations",
			FACET_LEVEL_VERY_LOW = "does not enjoy participating in physical confrontations",
			FACET_LEVEL_LOWEST = "would flee even the most necessary battle to avoid any form of physical confrontation"
		),
		list(
			VALUE_TRANQUILITY = FACET_CONFLICT_SAME,
			VALUE_MARTIAL_PROWESS = FACET_CONFLICT_OPPOSITE
		)
	)
	registry[FACET_PERSEVERANCE] = new /datum/personality_facet(
		FACET_PERSEVERANCE,
		FALSE,
		"Stubborn",
		"Quick to give up",
		list(
			FACET_LEVEL_HIGHEST = "is unbelievably stubborn and will stick with even the most futile action once their mind is made up",
			FACET_LEVEL_VERY_HIGH = "is very stubborn",
			FACET_LEVEL_HIGH = "is stubborn",
			FACET_LEVEL_LOW = "has a noticeable lack of perseverance",
			FACET_LEVEL_VERY_LOW = "doesn't stick with things if even minor difficulties arise",
			FACET_LEVEL_LOWEST = "drops any activity at the slightest hint of difficulty or even the suggestion of effort being required"
		),
		list(VALUE_PERSEVERANCE = FACET_CONFLICT_OPPOSITE)
	)
	registry[FACET_WASTEFULNESS] = new /datum/personality_facet(
		FACET_WASTEFULNESS,
		TRUE,
		"Wasteful",
		"Not wasteful",
		list(
			FACET_LEVEL_HIGHEST = "is completely careless with resources when completing projects and invariably wastes a lot of time and effort",
			FACET_LEVEL_VERY_HIGH = "is not careful with resources when working on projects and often spends unnecessary effort",
			FACET_LEVEL_HIGH = "tends to be a little wasteful when working on projects",
			FACET_LEVEL_LOW = "tends to be a little tight with resources when working on projects",
			FACET_LEVEL_VERY_LOW = "is stingy with resources on projects and refuses to expend any extra effort",
			FACET_LEVEL_LOWEST = "cuts any corners possible when working on a project, regardless of the consequences, rather than wasting effort or resources"
		)
	)
	registry[FACET_DISCORD] = new /datum/personality_facet(
		FACET_DISCORD,
		TRUE,
		"Prone to discord",
		"Seeks harmony",
		list(
			FACET_LEVEL_HIGHEST = "revels in chaos and discord, and encourages it whenever possible",
			FACET_LEVEL_VERY_HIGH = "finds a chaotic mess preferable to the boredom of harmonious living",
			FACET_LEVEL_HIGH = "doesn't mind a little tumult and discord in day-to-day living",
			FACET_LEVEL_LOW = "prefers that everyone live as harmoniously as possible",
			FACET_LEVEL_VERY_LOW = "feels best when everyone gets along without any strife or contention",
			FACET_LEVEL_LOWEST = "would be deeply satisfied if everyone could live as one in complete harmony"
		),
		list(VALUE_HARMONY = FACET_CONFLICT_SAME)
	)
	registry[FACET_FRIENDLINESS] = new /datum/personality_facet(
		FACET_FRIENDLINESS,
		TRUE,
		"Flatterer",
		"Quarreler",
		list(
			FACET_LEVEL_HIGHEST = "is quite a bold flatterer, extremely friendly but just a little insufferable",
			FACET_LEVEL_VERY_HIGH = "is very friendly and always tries to say nice things to others",
			FACET_LEVEL_HIGH = "is a friendly individual",
			FACET_LEVEL_LOW = "is somewhat quarrelsome",
			FACET_LEVEL_VERY_LOW = "is unfriendly and disagreeable",
			FACET_LEVEL_LOWEST = "is a dyed-in-the-wool quarreler, never missing a chance to lash out in verbal hostility"
		),
		list(
			VALUE_HARMONY = FACET_CONFLICT_OPPOSITE,
			VALUE_FRIENDSHIP = FACET_CONFLICT_OPPOSITE
		)
	)
	registry[FACET_POLITENESS] = new /datum/personality_facet(
		FACET_POLITENESS,
		TRUE,
		"Polite",
		"Rude",
		list(
			FACET_LEVEL_HIGHEST = "exhibits a refined politeness and is determined to keep the guiding rules of etiquette and decorum as if life itself depended on it",
			FACET_LEVEL_VERY_HIGH = "is very polite and observes appropriate rules of decorum when possible",
			FACET_LEVEL_HIGH = "is quite polite",
			FACET_LEVEL_LOW = "could be considered rude",
			FACET_LEVEL_VERY_LOW = "is very impolite and inconsiderate of propriety",
			FACET_LEVEL_LOWEST = "is a vulgar being who does not care a lick for even the most basic rules of civilized living"
		),
		list(VALUE_DECORUM = FACET_CONFLICT_OPPOSITE)
	)
	registry[FACET_DISDAIN_ADVICE] = new /datum/personality_facet(
		FACET_DISDAIN_ADVICE,
		FALSE,
		"Disdains advice",
		"Overreliant on advice",
		list(
			FACET_LEVEL_HIGHEST = "disdains even the best advice of associates and family, relying strictly on their own counsel",
			FACET_LEVEL_VERY_HIGH = "dislikes receiving advice, preferring to keep their own counsel",
			FACET_LEVEL_HIGH = "has a tendency to go it alone, without considering the advice of others",
			FACET_LEVEL_LOW = "tends to ask others for help with difficult decisions",
			FACET_LEVEL_VERY_LOW = "relies on the advice of others during decision making",
			FACET_LEVEL_LOWEST = "is unable to make decisions without a great deal of input from others"
		)
	)
	registry[FACET_BRAVERY] = new /datum/personality_facet(
		FACET_BRAVERY,
		FALSE,
		"Fearless",
		"Fearful",
		list(
			FACET_LEVEL_HIGHEST = "is utterly fearless when confronted with danger, to the point of lacking common sense",
			FACET_LEVEL_VERY_HIGH = "is incredibly brave in the face of looming danger, perhaps a bit foolhardy",
			FACET_LEVEL_HIGH = "is brave in the face of imminent danger",
			FACET_LEVEL_LOW = "is somewhat fearful in the face of imminent danger",
			FACET_LEVEL_VERY_LOW = "has great trouble mastering fear when confronted by danger",
			FACET_LEVEL_LOWEST = "is a coward, completely overwhelmed by fear when confronted with danger"
		)
	)
	registry[FACET_CONFIDENCE] = new /datum/personality_facet(
		FACET_CONFIDENCE,
		FALSE,
		"Overconfident",
		"Pusillanimous",
		list(
			FACET_LEVEL_HIGHEST = "presupposes success in any venture requiring their skills with what could be called blind overconfidence",
			FACET_LEVEL_VERY_HIGH = "is extremely confident of themself in situations requiring their skills",
			FACET_LEVEL_HIGH = "is generally quite confident of their abilities when undertaking specific ventures",
			FACET_LEVEL_LOW = "sometimes acts with little determination and confidence",
			FACET_LEVEL_VERY_LOW = "lacks confidence in their abilities",
			FACET_LEVEL_LOWEST = "has no confidence at all in their talent and abilities"
		)
	)
	registry[FACET_VANITY] = new /datum/personality_facet(
		FACET_VANITY,
		TRUE,
		"Vain",
		"Not vain",
		list(
			FACET_LEVEL_HIGHEST = "is completely wrapped up in their own appearance, abilities and other personal matters",
			FACET_LEVEL_VERY_HIGH = "is greatly pleased by their own looks and accomplishments",
			FACET_LEVEL_HIGH = "is pleased by their own appearance and talents",
			FACET_LEVEL_LOW = "is not inherently proud of their talents and accomplishments",
			FACET_LEVEL_VERY_LOW = "takes no pleasure in their talents and appearance",
			FACET_LEVEL_LOWEST = "could not care less about their appearance, talents or other personal vanities"
		)
	)
	registry[FACET_AMBITION] = new /datum/personality_facet(
		FACET_AMBITION,
		TRUE,
		"Ambitious",
		"Not ambitious",
		list(
			FACET_LEVEL_HIGHEST = "has a relentless drive, completely consumed by ambition",
			FACET_LEVEL_VERY_HIGH = "is very ambitious, always looking for a way to better their situation",
			FACET_LEVEL_HIGH = "is quite ambitious",
			FACET_LEVEL_LOW = "isn't particularly ambitious",
			FACET_LEVEL_VERY_LOW = "is not driven and rarely feels the need to pursue even a modest success",
			FACET_LEVEL_LOWEST = "has no ambition whatsoever"
		)
	)
	registry[FACET_GRATITUDE] = new /datum/personality_facet(
		FACET_GRATITUDE,
		TRUE,
		"Gracious",
		"Ungrateful",
		list(
			FACET_LEVEL_HIGHEST = "unerringly returns favors and has a profound sense of gratitude for the kind actions of others",
			FACET_LEVEL_VERY_HIGH = "feels a strong need to reciprocate any favor done for them",
			FACET_LEVEL_HIGH = "is grateful when others help them out and tries to return favors",
			FACET_LEVEL_LOW = "takes offered help and gifts without feeling particularly grateful",
			FACET_LEVEL_VERY_LOW = "accepts favors without developing a sense of obligation, preferring to act as the current situation demands",
			FACET_LEVEL_LOWEST = "does not feel the slightest need to reciprocate favors that others do for them, no matter how major the help or how much they needed it"
		)
	)
	registry[FACET_IMMODESTY] = new /datum/personality_facet(
		FACET_IMMODESTY,
		TRUE,
		"Extravagant",
		"Austere",
		list(
			FACET_LEVEL_HIGHEST = "always presents themself as extravagantly as possible, displaying a magnificent image to the world",
			FACET_LEVEL_VERY_HIGH = "likes to present themself boldly, even if it would offend an average sense of modesty",
			FACET_LEVEL_HIGH = "doesn't mind wearing something special now and again",
			FACET_LEVEL_LOW = "prefers to present themself modestly",
			FACET_LEVEL_VERY_LOW = "presents themself modestly and frowns on any flashy accoutrements",
			FACET_LEVEL_LOWEST = "cleaves to an austere lifestyle, disdaining even minor immodesties in appearance"
		)
	)
	registry[FACET_HUMOR] = new /datum/personality_facet(
		FACET_HUMOR,
		TRUE,
		"Zany",
		"Humorless",
		list(
			FACET_LEVEL_HIGHEST = "finds something humorous in everything, no matter how serious or inappropriate",
			FACET_LEVEL_VERY_HIGH = "finds the humor in most situations",
			FACET_LEVEL_HIGH = "has an active sense of humor",
			FACET_LEVEL_LOW = "has little interest in joking around",
			FACET_LEVEL_VERY_LOW = "does not find most jokes humorous",
			FACET_LEVEL_LOWEST = "is utterly humorless"
		)
	)
	registry[FACET_VENGEFUL] = new /datum/personality_facet(
		FACET_VENGEFUL,
		TRUE,
		"Vengeful",
		"Not vengeful",
		list(
			FACET_LEVEL_HIGHEST = "is vengeful and never forgets or forgives past grievances",
			FACET_LEVEL_VERY_HIGH = "has little time for forgiveness and will generally seek retribution",
			FACET_LEVEL_HIGH = "tends to hang on to grievances",
			FACET_LEVEL_LOW = "doesn't tend to hold on to grievances",
			FACET_LEVEL_VERY_LOW = "does not generally seek retribution for past wrongs",
			FACET_LEVEL_LOWEST = "has no sense of vengeance or retribution"
		)
	)
	registry[FACET_PRIDE] = new /datum/personality_facet(
		FACET_PRIDE,
		FALSE,
		"Proud",
		"Low self esteem",
		list(
			FACET_LEVEL_HIGHEST = "is absorbed in delusions of self-importance",
			FACET_LEVEL_VERY_HIGH = "has an overinflated sense of self-worth",
			FACET_LEVEL_HIGH = "thinks they are fairly important in the grand scheme of things",
			FACET_LEVEL_LOW = "is very humble",
			FACET_LEVEL_VERY_LOW = "has a low sense of self-esteem",
			FACET_LEVEL_LOWEST = "is completely convinced of their own worthlessness"
		)
	)
	registry[FACET_CRUELTY] = new /datum/personality_facet(
		FACET_CRUELTY,
		TRUE,
		"Cruel",
		"Merciful",
		list(
			FACET_LEVEL_HIGHEST = "is deliberately cruel to those unfortunate enough to be subject to their sadism",
			FACET_LEVEL_VERY_HIGH = "is sometimes cruel",
			FACET_LEVEL_HIGH = "generally acts impartially and is rarely moved to mercy",
			FACET_LEVEL_LOW = "often acts with compassion",
			FACET_LEVEL_VERY_LOW = "is easily moved to mercy",
			FACET_LEVEL_LOWEST = "always acts with mercy and compassion at the forefront of their considerations"
		),
		list(VALUE_POWER = FACET_CONFLICT_OPPOSITE)
	)
	registry[FACET_SINGLEMINDED] = new /datum/personality_facet(
		FACET_SINGLEMINDED,
		FALSE,
		"Single-minded",
		"Scatterbrained",
		list(
			FACET_LEVEL_HIGHEST = "pursues matters with a single-minded focus, often overlooking other matters",
			FACET_LEVEL_VERY_HIGH = "can be very single-minded",
			FACET_LEVEL_HIGH = "generally acts with a narrow focus on the current activity",
			FACET_LEVEL_LOW = "can occasionally lose focus on the matter at hand",
			FACET_LEVEL_VERY_LOW = "is somewhat scatterbrained",
			FACET_LEVEL_LOWEST = "is a complete scatterbrain, unable to focus on a single matter for more than a passing moment"
		)
	)
	registry[FACET_HOPEFUL] = new /datum/personality_facet(
		FACET_HOPEFUL,
		TRUE,
		"Hopeful",
		"Quick to despair",
		list(
			FACET_LEVEL_HIGHEST = "has such a developed sense of optimism that they always assume the best outcome will eventually occur, no matter what",
			FACET_LEVEL_VERY_HIGH = "is an optimist",
			FACET_LEVEL_HIGH = "generally finds themself quite hopeful about the future",
			FACET_LEVEL_LOW = "tends to assume the worst of two outcomes will be the one that comes to pass",
			FACET_LEVEL_VERY_LOW = "is a pessimist",
			FACET_LEVEL_LOWEST = "despairs of anything positive happening in the future and lives without feelings of hope"
		)
	)
	registry[FACET_CURIOUS] = new /datum/personality_facet(
		FACET_CURIOUS,
		TRUE,
		"Curious",
		"Incurious",
		list(
			FACET_LEVEL_HIGHEST = "is implacably curious, without any respect for propriety or privacy",
			FACET_LEVEL_VERY_HIGH = "is very curious, sometimes to their detriment",
			FACET_LEVEL_HIGH = "is curious and eager to learn",
			FACET_LEVEL_LOW = "isn't particularly curious about the world",
			FACET_LEVEL_VERY_LOW = "is very rarely moved by curiosity",
			FACET_LEVEL_LOWEST = "is incurious and never seeks out knowledge or information to satisfy themself"
		)
	)
	registry[FACET_BASHFUL] = new /datum/personality_facet(
		FACET_BASHFUL,
		FALSE,
		"Bashful",
		"Shameless",
		list(
			FACET_LEVEL_HIGHEST = "is gripped by a crippling shyness",
			FACET_LEVEL_VERY_HIGH = "is bashful",
			FACET_LEVEL_HIGH = "tends to consider what others think of them",
			FACET_LEVEL_LOW = "is not particularly interested in what others think of them",
			FACET_LEVEL_VERY_LOW = "is generally unhindered by the thoughts of others concerning their actions",
			FACET_LEVEL_LOWEST = "is shameless, absolutely unfazed by the thoughts of others"
		)
	)
	registry[FACET_PRIVACY] = new /datum/personality_facet(
		FACET_PRIVACY,
		FALSE,
		"Private",
		"Overshares",
		list(
			FACET_LEVEL_HIGHEST = "is private to the point of paranoia, unwilling to reveal even basic information about themself",
			FACET_LEVEL_VERY_HIGH = "has a strong tendency toward privacy",
			FACET_LEVEL_HIGH = "tends not to reveal personal information",
			FACET_LEVEL_LOW = "tends to share their own experiences and thoughts with others",
			FACET_LEVEL_VERY_LOW = "is not a private person and freely shares details of their life",
			FACET_LEVEL_LOWEST = "shares intimate details of their life without sparing a thought to repercussions or propriety"
		),
		list(VALUE_STOICISM = FACET_CONFLICT_OPPOSITE)
	)
	registry[FACET_PERFECTIONIST] = new /datum/personality_facet(
		FACET_PERFECTIONIST,
		TRUE,
		"Perfectionist",
		"Inattentive",
		list(
			FACET_LEVEL_HIGHEST = "is obsessed with details and will often take a great deal of extra time to make sure things are done the right way",
			FACET_LEVEL_VERY_HIGH = "is a perfectionist",
			FACET_LEVEL_HIGH = "tries to do things correctly each time",
			FACET_LEVEL_LOW = "doesn't try to get things done perfectly",
			FACET_LEVEL_VERY_LOW = "is inattentive to detail in their own work",
			FACET_LEVEL_LOWEST = "is frustratingly sloppy and careless with every task they set to carry out"
		)
	)
	registry[FACET_CLOSEMINDED] = new /datum/personality_facet(
		FACET_CLOSEMINDED,
		FALSE,
		"Obstinate",
		"Acquiescing",
		list(
			FACET_LEVEL_HIGHEST = "is completely closed-minded and never changes their mind after forming an initial idea",
			FACET_LEVEL_VERY_HIGH = "is intellectually stubborn, rarely changing their mind during a debate regardless of the merits",
			FACET_LEVEL_HIGH = "tends to be a bit stubborn in changing their mind about things",
			FACET_LEVEL_LOW = "doesn't cling tightly to ideas and is open to changing their mind",
			FACET_LEVEL_VERY_LOW = "often finds themself changing their mind to agree with somebody else",
			FACET_LEVEL_LOWEST = "easily changes their mind and will generally go with the prevailing view on anything"
		)
	)
	registry[FACET_TOLERANT] = new /datum/personality_facet(
		FACET_TOLERANT,
		TRUE,
		"Tolerant",
		"Intolerant",
		list(
			FACET_LEVEL_HIGHEST = "is not bothered in the slightest by deviations from the norm or even extreme differences in lifestyle or appearance",
			FACET_LEVEL_VERY_HIGH = "is very comfortable around others that are different from them",
			FACET_LEVEL_HIGH = "is quite comfortable with others that have a different appearance or culture",
			FACET_LEVEL_LOW = "is somewhat uncomfortable around those that appear unusual or live differently from them",
			FACET_LEVEL_VERY_LOW = "is made deeply uncomfortable by differences in culture or appearance",
			FACET_LEVEL_LOWEST = "cannot tolerate differences in culture, lifestyle or appearance"
		)
	)
	registry[FACET_EMOTIONALLY_OBSESSIVE] = new /datum/personality_facet(
		FACET_EMOTIONALLY_OBSESSIVE,
		FALSE,
		"Emotional obsessive",
		"Emotionally distant",
		list(
			FACET_LEVEL_HIGHEST = "is emotionally obsessive, forming life-long attachments even if they aren't reciprocated",
			FACET_LEVEL_VERY_HIGH = "forms strong emotional bonds with others, at times to their detriment",
			FACET_LEVEL_HIGH = "has a tendency toward forming deep emotional bonds with others",
			FACET_LEVEL_LOW = "tends to form only tenuous emotional bonds with others",
			FACET_LEVEL_VERY_LOW = "forms only fleeting and rare emotional bonds with others",
			FACET_LEVEL_LOWEST = "does not have feelings of emotional attachment and has never felt even a moment's connection with another being"
		)
	)
	registry[FACET_SWAYED_BY_EMOTIONS] = new /datum/personality_facet(
		FACET_SWAYED_BY_EMOTIONS,
		FALSE,
		"Swayed by emotions",
		"Unswayed by emotions",
		list(
			FACET_LEVEL_HIGHEST = "is buffeted by others' emotions and can't help but to respond to them",
			FACET_LEVEL_VERY_HIGH = "is swayed by emotional appeals",
			FACET_LEVEL_HIGH = "tends to be swayed by the emotions of others",
			FACET_LEVEL_LOW = "tends not to be swayed by emotional appeals",
			FACET_LEVEL_VERY_LOW = "does not generally respond to emotional appeals",
			FACET_LEVEL_LOWEST = "is never moved by the emotions of others"
		)
	)
	registry[FACET_ALTRUISM] = new /datum/personality_facet(
		FACET_ALTRUISM,
		TRUE,
		"Altruistic",
		"Not altruistic",
		list(
			FACET_LEVEL_HIGHEST = "is truly fulfilled by assisting those in need",
			FACET_LEVEL_VERY_HIGH = "finds helping others very emotionally rewarding",
			FACET_LEVEL_HIGH = "finds helping others emotionally rewarding",
			FACET_LEVEL_LOW = "does not go out of their way to help others",
			FACET_LEVEL_VERY_LOW = "dislikes helping others",
			FACET_LEVEL_LOWEST = "feels helping others is an imposition on their time"
		),
		list(VALUE_SACRIFICE = FACET_CONFLICT_OPPOSITE)
	)
	registry[FACET_DUTIFULNESS] = new /datum/personality_facet(
		FACET_DUTIFULNESS,
		TRUE,
		"Dutiful",
		"Not dutiful",
		list(
			FACET_LEVEL_HIGHEST = "has a profound sense of duty and obligation",
			FACET_LEVEL_VERY_HIGH = "has a strong sense of duty",
			FACET_LEVEL_HIGH = "has a sense of duty",
			FACET_LEVEL_LOW = "finds obligations confining",
			FACET_LEVEL_VERY_LOW = "dislikes obligations and will try to avoid being bound by them",
			FACET_LEVEL_LOWEST = "hates vows, obligations, promises and other binding elements that could restrict their life"
		),
		list(
			VALUE_LAW = FACET_CONFLICT_OPPOSITE,
			VALUE_LOYALTY = FACET_CONFLICT_OPPOSITE,
			VALUE_INDEPENDENCE = FACET_CONFLICT_SAME
		)
	)
	registry[FACET_THOUGHTLESSNESS] = new /datum/personality_facet(
		FACET_THOUGHTLESSNESS,
		TRUE,
		"Thoughtless",
		"Overcautious",
		list(
			FACET_LEVEL_HIGHEST = "never deliberates before acting, to the point of being considered thoughtless",
			FACET_LEVEL_VERY_HIGH = "doesn't generally think before acting",
			FACET_LEVEL_HIGH = "can sometimes act without deliberation",
			FACET_LEVEL_LOW = "tends to think before acting",
			FACET_LEVEL_VERY_LOW = "can get caught up in internal deliberations when action is necessary",
			FACET_LEVEL_LOWEST = "never acts without prolonged deliberation, even to their own detriment and the harm of those around them"
		)
	)
	registry[FACET_ORDERLINESS] = new /datum/personality_facet(
		FACET_ORDERLINESS,
		TRUE,
		"Orderly",
		"Sloppy",
		list(
			FACET_LEVEL_HIGHEST = "is obsessed with order and structure in their own life, with everything kept in its proper place",
			FACET_LEVEL_VERY_HIGH = "lives an orderly life, organized and neat",
			FACET_LEVEL_HIGH = "tries to keep their things orderly",
			FACET_LEVEL_LOW = "tends to make a small mess with their own possessions",
			FACET_LEVEL_VERY_LOW = "is sloppy with their living space",
			FACET_LEVEL_LOWEST = "is completely oblivious to any conception of neatness and will just leave things strewn about without a care"
		)
	)
	registry[FACET_TRUST] = new /datum/personality_facet(
		FACET_TRUST,
		FALSE,
		"Trusting",
		"Distrustful",
		list(
			FACET_LEVEL_HIGHEST = "is naturally trustful of everybody",
			FACET_LEVEL_VERY_HIGH = "is very trusting",
			FACET_LEVEL_HIGH = "is trusting",
			FACET_LEVEL_LOW = "is slow to trust others",
			FACET_LEVEL_VERY_LOW = "does not trust others",
			FACET_LEVEL_LOWEST = "sees others as selfish and conniving"
		)
	)
	registry[FACET_GREGARIOUSNESS] = new /datum/personality_facet(
		FACET_GREGARIOUSNESS,
		FALSE,
		"Gregarious",
		"Loner",
		list(
			FACET_LEVEL_HIGHEST = "truly treasures the company of others",
			FACET_LEVEL_VERY_HIGH = "enjoys being in crowds",
			FACET_LEVEL_HIGH = "enjoys the company of others",
			FACET_LEVEL_LOW = "tends to avoid crowds",
			FACET_LEVEL_VERY_LOW = "prefers to be alone",
			FACET_LEVEL_LOWEST = "considers spending time alone much more important than associating with others"
		)
	)
	registry[FACET_ASSERTIVENESS] = new /datum/personality_facet(
		FACET_ASSERTIVENESS,
		FALSE,
		"Overbearing",
		"Unassertive",
		list(
			FACET_LEVEL_HIGHEST = "is assertive to the point of aggression, unwilling to let others get a word in edgewise when they have something to say",
			FACET_LEVEL_VERY_HIGH = "has an overbearing personality",
			FACET_LEVEL_HIGH = "is assertive",
			FACET_LEVEL_LOW = "tends to be passive in discussions",
			FACET_LEVEL_VERY_LOW = "only rarely tries to assert themself in conversation",
			FACET_LEVEL_LOWEST = "would never under any circumstances speak up or otherwise put forth their point of view in a discussion"
		)
	)
	registry[FACET_ACTIVITY_LEVEL] = new /datum/personality_facet(
		FACET_ACTIVITY_LEVEL,
		FALSE,
		"Frenetic",
		"Leisurely",
		list(
			FACET_LEVEL_HIGHEST = "is driven by a bouncing frenetic energy",
			FACET_LEVEL_VERY_HIGH = "lives at a high-energy kinetic pace",
			FACET_LEVEL_HIGH = "lives a fast-paced life",
			FACET_LEVEL_LOW = "likes to take it easy",
			FACET_LEVEL_VERY_LOW = "lives at a slow-going and leisurely pace",
			FACET_LEVEL_LOWEST = "has an utterly languid pace of easy living, calm and slow"
		)
	)
	registry[FACET_EXCITEMENT_SEEKING] = new /datum/personality_facet(
		FACET_EXCITEMENT_SEEKING,
		TRUE,
		"Thrill-seeker",
		"Avoids excitement",
		list(
			FACET_LEVEL_HIGHEST = "never fails to seek out the most stressful and even dangerous situations",
			FACET_LEVEL_VERY_HIGH = "seeks out exciting and adventurous situations",
			FACET_LEVEL_HIGH = "likes a little excitement now and then",
			FACET_LEVEL_LOW = "doesn't seek out excitement",
			FACET_LEVEL_VERY_LOW = "actively avoids exciting or stressful situations",
			FACET_LEVEL_LOWEST = "does everything in their power to avoid excitement and stress"
		),
		list(VALUE_TRANQUILITY = FACET_CONFLICT_SAME)
	)
	registry[FACET_IMAGINATION] = new /datum/personality_facet(
		FACET_IMAGINATION,
		TRUE,
		"Flights of fancy",
		"Fact-oriented",
		list(
			FACET_LEVEL_HIGHEST = "is bored by reality and would rather disappear utterly and forever into a world of made-up fantasy",
			FACET_LEVEL_VERY_HIGH = "is given to flights of fancy to the point of distraction",
			FACET_LEVEL_HIGH = "has an active imagination",
			FACET_LEVEL_LOW = "isn't given to flights of fancy",
			FACET_LEVEL_VERY_LOW = "is grounded in reality",
			FACET_LEVEL_LOWEST = "is interested only in facts and the real world"
		)
	)
	registry[FACET_ABSTRACT_INCLINED] = new /datum/personality_facet(
		FACET_ABSTRACT_INCLINED,
		TRUE,
		"Inclined to abstract",
		"Not inclined to abstract",
		list(
			FACET_LEVEL_HIGHEST = "eschews practical concerns for philosophical discussion, puzzles, riddles and the world of ideas",
			FACET_LEVEL_VERY_HIGH = "strongly prefers discussions of ideas and abstract concepts over handling specific practical issues",
			FACET_LEVEL_HIGH = "has a tendency to consider ideas and abstractions over practical applications",
			FACET_LEVEL_LOW = "likes to keep things practical, without delving too deeply into the abstract",
			FACET_LEVEL_VERY_LOW = "dislikes abstract discussions and would much rather focus on practical examples",
			FACET_LEVEL_LOWEST = "is concerned only with matters practical to the situation at hand, with absolutely no inclination toward abstract discussion"
		)
	)
	registry[FACET_ART_INCLINED] = new /datum/personality_facet(
		FACET_ART_INCLINED,
		TRUE,
		"Artistically inclined",
		"Not inclined to create art",
		list(
			FACET_LEVEL_HIGHEST = "can easily become absorbed in art and the beauty of the natural world",
			FACET_LEVEL_VERY_HIGH = "is greatly moved by art and natural beauty",
			FACET_LEVEL_HIGH = "is moved by art and natural beauty",
			FACET_LEVEL_LOW = "does not have a great aesthetic sensitivity",
			FACET_LEVEL_VERY_LOW = "is not readily moved by art or natural beauty",
			FACET_LEVEL_LOWEST = "is completely unmoved by art or the beauty of nature"
		),
		list(
			VALUE_ARTWORK = FACET_CONFLICT_OPPOSITE,
			VALUE_NATURE = FACET_CONFLICT_OPPOSITE
		)
	)
	return registry

/// Returns the cached assoc list of all 33 canonical DF values (VALUE_* -> /datum/personality_value).
/proc/personality_value_registry()
	var/static/list/registry
	if(islist(registry))
		return registry
	registry = list()
	registry[VALUE_LAW] = new /datum/personality_value(
		VALUE_LAW,
		list(
			VALUE_LEVEL_ABSOLUTISM = "is an absolute believer in the rule of law",
			VALUE_LEVEL_VERY_POSITIVE = "has a great deal of respect for the law",
			VALUE_LEVEL_POSITIVE = "respects the law",
			VALUE_LEVEL_NEUTRAL = "doesn't feel strongly about the law",
			VALUE_LEVEL_NEGATIVE = "does not respect the law",
			VALUE_LEVEL_VERY_NEGATIVE = "disdains the law",
			VALUE_LEVEL_ABHORRENCE = "finds the idea of laws abhorrent"
		)
	)
	registry[VALUE_LOYALTY] = new /datum/personality_value(
		VALUE_LOYALTY,
		list(
			VALUE_LEVEL_ABSOLUTISM = "has the highest regard for loyalty",
			VALUE_LEVEL_VERY_POSITIVE = "greatly prizes loyalty",
			VALUE_LEVEL_POSITIVE = "values loyalty",
			VALUE_LEVEL_NEUTRAL = "doesn't particularly value loyalty",
			VALUE_LEVEL_NEGATIVE = "views loyalty unfavorably",
			VALUE_LEVEL_VERY_NEGATIVE = "disdains loyalty",
			VALUE_LEVEL_ABHORRENCE = "is disgusted by the idea of loyalty"
		)
	)
	registry[VALUE_FAMILY] = new /datum/personality_value(
		VALUE_FAMILY,
		list(
			VALUE_LEVEL_ABSOLUTISM = "sees family as one of the most important things in life",
			VALUE_LEVEL_VERY_POSITIVE = "values family greatly",
			VALUE_LEVEL_POSITIVE = "values family",
			VALUE_LEVEL_NEUTRAL = "does not care about family one way or the other",
			VALUE_LEVEL_NEGATIVE = "is put off by family",
			VALUE_LEVEL_VERY_NEGATIVE = "lacks any respect for family",
			VALUE_LEVEL_ABHORRENCE = "finds the idea of family loathsome"
		)
	)
	registry[VALUE_FRIENDSHIP] = new /datum/personality_value(
		VALUE_FRIENDSHIP,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes friendship is a key to the ideal life",
			VALUE_LEVEL_VERY_POSITIVE = "sees friendship as one of the finer things in life",
			VALUE_LEVEL_POSITIVE = "thinks friendship is important",
			VALUE_LEVEL_NEUTRAL = "does not care about friendship",
			VALUE_LEVEL_NEGATIVE = "finds friendship burdensome",
			VALUE_LEVEL_VERY_NEGATIVE = "is completely put off by the idea of friends",
			VALUE_LEVEL_ABHORRENCE = "finds the whole idea of friendship disgusting"
		)
	)
	registry[VALUE_POWER] = new /datum/personality_value(
		VALUE_POWER,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that the acquisition of power over others is the ideal goal in life and worthy of the highest respect",
			VALUE_LEVEL_VERY_POSITIVE = "sees power over others as something to strive for",
			VALUE_LEVEL_POSITIVE = "respects power",
			VALUE_LEVEL_NEUTRAL = "doesn't find power particularly praiseworthy",
			VALUE_LEVEL_NEGATIVE = "has a negative view of those who exercise power over others",
			VALUE_LEVEL_VERY_NEGATIVE = "hates those who wield power over others",
			VALUE_LEVEL_ABHORRENCE = "finds the acquisition and use of power abhorrent and would have all masters toppled"
		)
	)
	registry[VALUE_TRUTH] = new /datum/personality_value(
		VALUE_TRUTH,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes the truth is inviolable regardless of the cost",
			VALUE_LEVEL_VERY_POSITIVE = "believes that honesty is a high ideal",
			VALUE_LEVEL_POSITIVE = "values honesty",
			VALUE_LEVEL_NEUTRAL = "does not particularly value the truth",
			VALUE_LEVEL_NEGATIVE = "finds blind honesty foolish",
			VALUE_LEVEL_VERY_NEGATIVE = "sees lying as an important means to an end",
			VALUE_LEVEL_ABHORRENCE = "is repelled by the idea of honesty and lies without compunction"
		)
	)
	registry[VALUE_CUNNING] = new /datum/personality_value(
		VALUE_CUNNING,
		list(
			VALUE_LEVEL_ABSOLUTISM = "holds well-laid plans and shrewd deceptions in the highest regard",
			VALUE_LEVEL_VERY_POSITIVE = "greatly respects the shrewd and guileful",
			VALUE_LEVEL_POSITIVE = "values cunning",
			VALUE_LEVEL_NEUTRAL = "does not really value cunning and guile",
			VALUE_LEVEL_NEGATIVE = "sees guile and cunning as indirect and somewhat worthless",
			VALUE_LEVEL_VERY_NEGATIVE = "holds shrewd and crafty individuals in the lowest esteem",
			VALUE_LEVEL_ABHORRENCE = "is utterly disgusted by guile and cunning"
		)
	)
	registry[VALUE_ELOQUENCE] = new /datum/personality_value(
		VALUE_ELOQUENCE,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that artful speech and eloquent expression are of the highest ideals",
			VALUE_LEVEL_VERY_POSITIVE = "deeply respects eloquent speakers",
			VALUE_LEVEL_POSITIVE = "values eloquence",
			VALUE_LEVEL_NEUTRAL = "doesn't value eloquence so much",
			VALUE_LEVEL_NEGATIVE = "finds eloquence and artful speech off-putting",
			VALUE_LEVEL_VERY_NEGATIVE = "finds themself somewhat disgusted with eloquent speakers",
			VALUE_LEVEL_ABHORRENCE = "sees artful speech and eloquence as a wasteful form of deliberate deception and treats it as such"
		)
	)
	registry[VALUE_FAIRNESS] = new /datum/personality_value(
		VALUE_FAIRNESS,
		list(
			VALUE_LEVEL_ABSOLUTISM = "holds fairness as one of the highest ideals and despises cheating of any kind",
			VALUE_LEVEL_VERY_POSITIVE = "has great respect for fairness",
			VALUE_LEVEL_POSITIVE = "respects fair-dealing and fair-play",
			VALUE_LEVEL_NEUTRAL = "does not care about fairness",
			VALUE_LEVEL_NEGATIVE = "sees life as unfair and doesn't mind it that way",
			VALUE_LEVEL_VERY_NEGATIVE = "finds the idea of fair-dealing foolish and cheats when they find it profitable",
			VALUE_LEVEL_ABHORRENCE = "is disgusted by the idea of fairness and will freely cheat anybody at any time"
		)
	)
	registry[VALUE_DECORUM] = new /datum/personality_value(
		VALUE_DECORUM,
		list(
			VALUE_LEVEL_ABSOLUTISM = "views decorum as a high ideal and is deeply offended by those that fail to maintain it",
			VALUE_LEVEL_VERY_POSITIVE = "greatly respects those that observe decorum and maintain their dignity",
			VALUE_LEVEL_POSITIVE = "values decorum, dignity and proper behavior",
			VALUE_LEVEL_NEUTRAL = "doesn't care very much about decorum",
			VALUE_LEVEL_NEGATIVE = "finds maintaining decorum a silly, fumbling waste of time",
			VALUE_LEVEL_VERY_NEGATIVE = "sees those that attempt to maintain dignified and proper behavior as vain and offensive",
			VALUE_LEVEL_ABHORRENCE = "is affronted by the whole notion of maintaining decorum and finds so-called dignified people disgusting"
		)
	)
	registry[VALUE_TRADITION] = new /datum/personality_value(
		VALUE_TRADITION,
		list(
			VALUE_LEVEL_ABSOLUTISM = "holds the maintenance of tradition as one of the highest ideals",
			VALUE_LEVEL_VERY_POSITIVE = "is a firm believer in the value of tradition",
			VALUE_LEVEL_POSITIVE = "values tradition",
			VALUE_LEVEL_NEUTRAL = "doesn't have any strong feelings about tradition",
			VALUE_LEVEL_NEGATIVE = "disregards tradition",
			VALUE_LEVEL_VERY_NEGATIVE = "finds the following of tradition foolish and limiting",
			VALUE_LEVEL_ABHORRENCE = "is disgusted by tradition and would flout any they encounter if given a chance"
		)
	)
	registry[VALUE_ARTWORK] = new /datum/personality_value(
		VALUE_ARTWORK,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that the creation and appreciation of artwork is one of the highest ideals",
			VALUE_LEVEL_VERY_POSITIVE = "greatly respects artists and their works",
			VALUE_LEVEL_POSITIVE = "values artwork",
			VALUE_LEVEL_NEUTRAL = "doesn't care about art one way or another",
			VALUE_LEVEL_NEGATIVE = "finds artwork boring",
			VALUE_LEVEL_VERY_NEGATIVE = "sees the whole pursuit of art as silly",
			VALUE_LEVEL_ABHORRENCE = "finds art offensive and would have it destroyed whenever possible"
		)
	)
	registry[VALUE_COOPERATION] = new /datum/personality_value(
		VALUE_COOPERATION,
		list(
			VALUE_LEVEL_ABSOLUTISM = "places cooperation as one of the highest ideals",
			VALUE_LEVEL_VERY_POSITIVE = "sees cooperation as very important in life",
			VALUE_LEVEL_POSITIVE = "values cooperation",
			VALUE_LEVEL_NEUTRAL = "doesn't see cooperation as valuable",
			VALUE_LEVEL_NEGATIVE = "dislikes cooperation",
			VALUE_LEVEL_VERY_NEGATIVE = "views cooperation as a low ideal not worthy of any respect",
			VALUE_LEVEL_ABHORRENCE = "is thoroughly disgusted by cooperation"
		)
	)
	registry[VALUE_INDEPENDENCE] = new /datum/personality_value(
		VALUE_INDEPENDENCE,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that freedom and independence are completely non-negotiable and would fight to defend them",
			VALUE_LEVEL_VERY_POSITIVE = "treasures independence",
			VALUE_LEVEL_POSITIVE = "values independence",
			VALUE_LEVEL_NEUTRAL = "doesn't really value independence one way or another",
			VALUE_LEVEL_NEGATIVE = "finds the ideas of independence and freedom somewhat foolish",
			VALUE_LEVEL_VERY_NEGATIVE = "sees freedom and independence as completely worthless",
			VALUE_LEVEL_ABHORRENCE = "hates freedom and would crush the independent spirit wherever it is found"
		)
	)
	registry[VALUE_STOICISM] = new /datum/personality_value(
		VALUE_STOICISM,
		list(
			VALUE_LEVEL_ABSOLUTISM = "views any show of emotion as offensive",
			VALUE_LEVEL_VERY_POSITIVE = "thinks it is of the utmost importance to present a bold face and never grouse, complain or even show emotion",
			VALUE_LEVEL_POSITIVE = "believes it is important to conceal emotions and refrain from complaining",
			VALUE_LEVEL_NEUTRAL = "doesn't see much value in being stoic",
			VALUE_LEVEL_NEGATIVE = "sees no value in holding back complaints and concealing emotions",
			VALUE_LEVEL_VERY_NEGATIVE = "feels that those who attempt to conceal their emotions are vain and foolish",
			VALUE_LEVEL_ABHORRENCE = "sees concealment of emotions as a betrayal and tries their best never to associate with such secretive fools"
		)
	)
	registry[VALUE_INTROSPECTION] = new /datum/personality_value(
		VALUE_INTROSPECTION,
		list(
			VALUE_LEVEL_ABSOLUTISM = "feels that introspection and all forms of self-examination are the keys to a good life and worthy of respect",
			VALUE_LEVEL_VERY_POSITIVE = "deeply values introspection",
			VALUE_LEVEL_POSITIVE = "sees introspection as important",
			VALUE_LEVEL_NEUTRAL = "doesn't really see the value in self-examination",
			VALUE_LEVEL_NEGATIVE = "finds introspection to be a waste of time",
			VALUE_LEVEL_VERY_NEGATIVE = "thinks that introspection is valueless and those that waste time in self-examination are deluded fools",
			VALUE_LEVEL_ABHORRENCE = "finds the whole idea of introspection completely offensive and contrary to the ideals of a life well-lived"
		)
	)
	registry[VALUE_SELF_CONTROL] = new /datum/personality_value(
		VALUE_SELF_CONTROL,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that self-mastery and the denial of impulses are of the highest ideals",
			VALUE_LEVEL_VERY_POSITIVE = "finds moderation and self-control to be very important",
			VALUE_LEVEL_POSITIVE = "values self-control",
			VALUE_LEVEL_NEUTRAL = "doesn't particularly value self-control",
			VALUE_LEVEL_NEGATIVE = "finds those that deny their impulses somewhat stiff",
			VALUE_LEVEL_VERY_NEGATIVE = "sees the denial of impulses as a vain and foolish pursuit",
			VALUE_LEVEL_ABHORRENCE = "has abandoned any attempt at self-control and finds the whole concept deeply offensive"
		)
	)
	registry[VALUE_TRANQUILITY] = new /datum/personality_value(
		VALUE_TRANQUILITY,
		list(
			VALUE_LEVEL_ABSOLUTISM = "views tranquility as one of the highest ideals",
			VALUE_LEVEL_VERY_POSITIVE = "strongly values tranquility and quiet",
			VALUE_LEVEL_POSITIVE = "values tranquility and a peaceful day",
			VALUE_LEVEL_NEUTRAL = "doesn't have a preference between tranquility and tumult",
			VALUE_LEVEL_NEGATIVE = "prefers a noisy, bustling life to boring days without activity",
			VALUE_LEVEL_VERY_NEGATIVE = "is greatly disturbed by quiet and a peaceful existence",
			VALUE_LEVEL_ABHORRENCE = "is disgusted by tranquility and would that the world would constantly churn with noise and activity"
		)
	)
	registry[VALUE_HARMONY] = new /datum/personality_value(
		VALUE_HARMONY,
		list(
			VALUE_LEVEL_ABSOLUTISM = "would have the world operate in complete harmony without the least bit of strife or disorder",
			VALUE_LEVEL_VERY_POSITIVE = "strongly believes that a peaceful and ordered society without dissent is best",
			VALUE_LEVEL_POSITIVE = "values a harmonious existence",
			VALUE_LEVEL_NEUTRAL = "sees equal parts of harmony and discord as part of life",
			VALUE_LEVEL_NEGATIVE = "doesn't respect a society that has settled into harmony without debate and strife",
			VALUE_LEVEL_VERY_NEGATIVE = "can't fathom why anyone would want to live in an orderly and harmonious society",
			VALUE_LEVEL_ABHORRENCE = "believes deeply that chaos and disorder are the truest expressions of life and would disrupt harmony wherever it is found"
		)
	)
	registry[VALUE_MERRIMENT] = new /datum/personality_value(
		VALUE_MERRIMENT,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that little is better in life than a good party",
			VALUE_LEVEL_VERY_POSITIVE = "truly values merrymaking and parties",
			VALUE_LEVEL_POSITIVE = "finds merrymaking and partying worthwhile activities",
			VALUE_LEVEL_NEUTRAL = "doesn't really value merrymaking",
			VALUE_LEVEL_NEGATIVE = "sees merrymaking as a waste",
			VALUE_LEVEL_VERY_NEGATIVE = "is disgusted by merrymakers",
			VALUE_LEVEL_ABHORRENCE = "is appalled by merrymaking, parties and other such worthless activities"
		)
	)
	registry[VALUE_CRAFTSMANSHIP] = new /datum/personality_value(
		VALUE_CRAFTSMANSHIP,
		list(
			VALUE_LEVEL_ABSOLUTISM = "holds craftsmanship to be of the highest ideals and celebrates talented artisans and their masterworks",
			VALUE_LEVEL_VERY_POSITIVE = "has a great deal of respect for worthy craftsmanship",
			VALUE_LEVEL_POSITIVE = "values good craftsmanship",
			VALUE_LEVEL_NEUTRAL = "doesn't particularly care about craftsmanship",
			VALUE_LEVEL_NEGATIVE = "considers craftsmanship to be relatively worthless",
			VALUE_LEVEL_VERY_NEGATIVE = "sees the pursuit of good craftsmanship as a total waste",
			VALUE_LEVEL_ABHORRENCE = "views craftsmanship with disgust and would desecrate a so-called masterwork or two if they could get away with it"
		)
	)
	registry[VALUE_MARTIAL_PROWESS] = new /datum/personality_value(
		VALUE_MARTIAL_PROWESS,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that martial prowess defines the good character of an individual",
			VALUE_LEVEL_VERY_POSITIVE = "deeply respects skill at arms",
			VALUE_LEVEL_POSITIVE = "values martial prowess",
			VALUE_LEVEL_NEUTRAL = "does not really value skills related to fighting",
			VALUE_LEVEL_NEGATIVE = "finds those that develop skill with weapons and fighting distasteful",
			VALUE_LEVEL_VERY_NEGATIVE = "thinks that the pursuit of the skills of warfare and fighting is a low pursuit indeed",
			VALUE_LEVEL_ABHORRENCE = "abhors those that pursue the mastery of weapons and skill with fighting"
		)
	)
	registry[VALUE_SKILL] = new /datum/personality_value(
		VALUE_SKILL,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that the mastery of a skill is one of the highest pursuits",
			VALUE_LEVEL_VERY_POSITIVE = "really respects those that take the time to master a skill",
			VALUE_LEVEL_POSITIVE = "respects the development of skill",
			VALUE_LEVEL_NEUTRAL = "doesn't care if others take the time to master skills",
			VALUE_LEVEL_NEGATIVE = "finds the pursuit of skill mastery off-putting",
			VALUE_LEVEL_VERY_NEGATIVE = "believes that the time taken to master a skill is a horrible waste",
			VALUE_LEVEL_ABHORRENCE = "sees the whole idea of taking time to master a skill as appalling"
		)
	)
	registry[VALUE_HARD_WORK] = new /datum/personality_value(
		VALUE_HARD_WORK,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that hard work is one of the highest ideals and a key to the good life",
			VALUE_LEVEL_VERY_POSITIVE = "deeply respects those that work hard at their labors",
			VALUE_LEVEL_POSITIVE = "values hard work",
			VALUE_LEVEL_NEUTRAL = "doesn't really see the point of working hard",
			VALUE_LEVEL_NEGATIVE = "sees working hard as a foolish waste of time",
			VALUE_LEVEL_VERY_NEGATIVE = "thinks working hard is an abject idiocy",
			VALUE_LEVEL_ABHORRENCE = "finds the proposition that one should work hard in life utterly abhorrent"
		)
	)
	registry[VALUE_SACRIFICE] = new /datum/personality_value(
		VALUE_SACRIFICE,
		list(
			VALUE_LEVEL_ABSOLUTISM = "finds sacrifice to be one of the highest ideals",
			VALUE_LEVEL_VERY_POSITIVE = "believes that those who sacrifice for others should be deeply respected",
			VALUE_LEVEL_POSITIVE = "values sacrifice",
			VALUE_LEVEL_NEUTRAL = "doesn't particularly respect sacrifice as a virtue",
			VALUE_LEVEL_NEGATIVE = "sees sacrifice as wasteful and foolish",
			VALUE_LEVEL_VERY_NEGATIVE = "finds sacrifice to be the height of folly",
			VALUE_LEVEL_ABHORRENCE = "thinks that the entire concept of sacrifice for others is truly disgusting"
		)
	)
	registry[VALUE_COMPETITION] = new /datum/personality_value(
		VALUE_COMPETITION,
		list(
			VALUE_LEVEL_ABSOLUTISM = "holds the idea of competition among the most important and would encourage it wherever possible",
			VALUE_LEVEL_VERY_POSITIVE = "views competition as a crucial driving force in the world",
			VALUE_LEVEL_POSITIVE = "sees competition as reasonably important",
			VALUE_LEVEL_NEUTRAL = "doesn't have strong views on competition",
			VALUE_LEVEL_NEGATIVE = "sees competition as wasteful and silly",
			VALUE_LEVEL_VERY_NEGATIVE = "deeply dislikes competition",
			VALUE_LEVEL_ABHORRENCE = "finds the very idea of competition obscene"
		)
	)
	registry[VALUE_PERSEVERANCE] = new /datum/personality_value(
		VALUE_PERSEVERANCE,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that perseverance is one of the greatest qualities somebody can have",
			VALUE_LEVEL_VERY_POSITIVE = "greatly respects individuals that persevere through their trials and labors",
			VALUE_LEVEL_POSITIVE = "respects perseverance",
			VALUE_LEVEL_NEUTRAL = "doesn't think much about the idea of perseverance",
			VALUE_LEVEL_NEGATIVE = "sees perseverance in the face of adversity as bull-headed and foolish",
			VALUE_LEVEL_VERY_NEGATIVE = "thinks there is something deeply wrong with people that persevere through adversity",
			VALUE_LEVEL_ABHORRENCE = "finds the notion that one would persevere through adversity completely abhorrent"
		)
	)
	registry[VALUE_LEISURE_TIME] = new /datum/personality_value(
		VALUE_LEISURE_TIME,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes that it would be a fine thing if all time were leisure time",
			VALUE_LEVEL_VERY_POSITIVE = "treasures leisure time and thinks it is very important in life",
			VALUE_LEVEL_POSITIVE = "values leisure time",
			VALUE_LEVEL_NEUTRAL = "doesn't think one way or the other about leisure time",
			VALUE_LEVEL_NEGATIVE = "finds leisure time wasteful",
			VALUE_LEVEL_VERY_NEGATIVE = "is offended by leisure time and leisurely living",
			VALUE_LEVEL_ABHORRENCE = "believes that those that take leisure time are evil and finds the whole idea disgusting"
		)
	)
	registry[VALUE_COMMERCE] = new /datum/personality_value(
		VALUE_COMMERCE,
		list(
			VALUE_LEVEL_ABSOLUTISM = "sees engaging in commerce as a high ideal in life",
			VALUE_LEVEL_VERY_POSITIVE = "really respects commerce and those that engage in trade",
			VALUE_LEVEL_POSITIVE = "respects commerce",
			VALUE_LEVEL_NEUTRAL = "doesn't particularly respect commerce",
			VALUE_LEVEL_NEGATIVE = "is somewhat put off by trade and commerce",
			VALUE_LEVEL_VERY_NEGATIVE = "finds those that engage in trade and commerce to be fairly disgusting",
			VALUE_LEVEL_ABHORRENCE = "holds the view that commerce is a vile obscenity"
		)
	)
	registry[VALUE_ROMANCE] = new /datum/personality_value(
		VALUE_ROMANCE,
		list(
			VALUE_LEVEL_ABSOLUTISM = "sees romance as one of the highest ideals",
			VALUE_LEVEL_VERY_POSITIVE = "thinks romance is very important in life",
			VALUE_LEVEL_POSITIVE = "values romance",
			VALUE_LEVEL_NEUTRAL = "doesn't care one way or the other about romance",
			VALUE_LEVEL_NEGATIVE = "finds romance distasteful",
			VALUE_LEVEL_VERY_NEGATIVE = "is somewhat disgusted by romance",
			VALUE_LEVEL_ABHORRENCE = "finds even the abstract idea of romance repellent"
		)
	)
	registry[VALUE_NATURE] = new /datum/personality_value(
		VALUE_NATURE,
		list(
			VALUE_LEVEL_ABSOLUTISM = "holds nature to be of greater value than most aspects of civilization",
			VALUE_LEVEL_VERY_POSITIVE = "has a deep respect for animals, plants and the natural world",
			VALUE_LEVEL_POSITIVE = "values nature",
			VALUE_LEVEL_NEUTRAL = "doesn't care about nature one way or another",
			VALUE_LEVEL_NEGATIVE = "finds nature somewhat disturbing",
			VALUE_LEVEL_VERY_NEGATIVE = "has a deep dislike of the natural world",
			VALUE_LEVEL_ABHORRENCE = "would just as soon have nature and the great outdoors burned to ashes and converted into a great mining pit"
		)
	)
	registry[VALUE_PEACE] = new /datum/personality_value(
		VALUE_PEACE,
		list(
			VALUE_LEVEL_ABSOLUTISM = "believes the idea of war is utterly repellent and would have peace at all costs",
			VALUE_LEVEL_VERY_POSITIVE = "believes that peace is always preferable to war",
			VALUE_LEVEL_POSITIVE = "values peace over war",
			VALUE_LEVEL_NEUTRAL = "doesn't particularly care between war and peace",
			VALUE_LEVEL_NEGATIVE = "sees war as a useful means to an end",
			VALUE_LEVEL_VERY_NEGATIVE = "believes war is preferable to peace in general",
			VALUE_LEVEL_ABHORRENCE = "thinks that the world should be engaged in perpetual warfare"
		)
	)
	registry[VALUE_KNOWLEDGE] = new /datum/personality_value(
		VALUE_KNOWLEDGE,
		list(
			VALUE_LEVEL_ABSOLUTISM = "finds the quest for knowledge to be of the very highest value",
			VALUE_LEVEL_VERY_POSITIVE = "views the pursuit of knowledge as deeply important",
			VALUE_LEVEL_POSITIVE = "values knowledge",
			VALUE_LEVEL_NEUTRAL = "doesn't see the attainment of knowledge as important",
			VALUE_LEVEL_NEGATIVE = "finds the pursuit of knowledge to be a waste of effort",
			VALUE_LEVEL_VERY_NEGATIVE = "thinks the quest for knowledge is a delusional fantasy",
			VALUE_LEVEL_ABHORRENCE = "sees the attainment and preservation of knowledge as an offensive enterprise engaged in by arrogant fools"
		)
	)
	return registry

// ---- Species-level facet and value bias definitions ----

/datum/species
	/// Assoc list of FACET_* -> list(min, median, max) overriding default 0/50/100 bounds.
	var/list/personality_facet_biases
	/// Assoc list of VALUE_* -> list(min, median, max) overriding default -50/0/+50 bounds.
	var/list/personality_value_biases

/// Returns this species' cached map of FACET_* -> /datum/personality_facet (with species biases applied).
/datum/species/proc/get_personality_facets()
	var/static/list/by_species = list()
	var/list/cached = by_species[type]
	if(islist(cached))
		return cached
	var/list/base = personality_facet_registry()
	var/list/result = list()
	for(var/token in base)
		var/datum/personality_facet/facet = base[token]
		var/list/bias = personality_facet_biases?[token]
		if(islist(bias) && length(bias) >= 3)
			result[token] = facet.clone_with_bias(bias[1], bias[2], bias[3])
		else
			result[token] = facet
	by_species[type] = result
	return result

/// Returns this species' /datum/personality_facet for token, or null if unknown.
/datum/species/proc/get_personality_facet(token)
	RETURN_TYPE(/datum/personality_facet)
	var/list/facets = get_personality_facets()
	return facets[token]

/// Returns this species' cached map of VALUE_* -> /datum/personality_value (with cultural biases applied).
/datum/species/proc/get_personality_values()
	var/static/list/by_species = list()
	var/list/cached = by_species[type]
	if(islist(cached))
		return cached
	var/list/base = personality_value_registry()
	var/list/result = list()
	for(var/token in base)
		var/datum/personality_value/val = base[token]
		var/list/bias = personality_value_biases?[token]
		if(islist(bias) && length(bias) >= 3)
			result[token] = val.clone_with_bias(bias[1], bias[2], bias[3])
		else
			result[token] = val
	by_species[type] = result
	return result

/// Returns this species' /datum/personality_value for token, or null if unknown.
/datum/species/proc/get_personality_value(token)
	RETURN_TYPE(/datum/personality_value)
	var/list/values = get_personality_values()
	return values[token]

/// Resolves a /datum/species instance or /datum/species typepath to a singleton instance for bias lookups.
/proc/resolve_personality_species(species_or_type)
	RETURN_TYPE(/datum/species)
	if(istype(species_or_type, /datum/species))
		return species_or_type
	var/species_type = ispath(species_or_type, /datum/species) ? species_or_type : /datum/species
	var/static/list/singletons = list()
	var/datum/species/S = singletons[species_type]
	if(!S)
		S = new species_type()
		singletons[species_type] = S
	return S

/// Returns the /datum/personality_facet (with species bias) for species_or_type and token.
/proc/species_personality_facet(species_or_type, token)
	RETURN_TYPE(/datum/personality_facet)
	var/datum/species/S = resolve_personality_species(species_or_type)
	return S.get_personality_facet(token)

/// Returns the /datum/personality_value (with species bias) for species_or_type and token.
/proc/species_personality_value(species_or_type, token)
	RETURN_TYPE(/datum/personality_value)
	var/datum/species/S = resolve_personality_species(species_or_type)
	return S.get_personality_value(token)

// ---- Deterministic biased generator ----

/// Deterministically rolls an integer score in [min_val, max_val] centered at
/// median_val using Dwarf Fortress's 7-tier bell distribution, seeded from seed.
/proc/personality_roll_biased(seed, min_val, median_val, max_val, hard_min, hard_max)
	var/lo = clamp(min_val, hard_min, hard_max)
	var/hi = clamp(max_val, lo, hard_max)
	var/med = clamp(median_val, lo, hi)
	var/hash = md5(seed)
	var/tier_roll = hex2num(copytext(hash, 1, 5)) % PERSONALITY_TIER_SCALE
	var/frac = hex2num(copytext(hash, 5, 9)) / PERSONALITY_HASH_UINT16_MAX
	var/t = 0
	if(tier_roll < PERSONALITY_TIER_LOWEST_CUTOFF)
		t = PERSONALITY_OFFSET_LOWEST_MIN + frac * PERSONALITY_OFFSET_LOWEST_SPAN
	else if(tier_roll < PERSONALITY_TIER_VERY_LOW_CUTOFF)
		t = PERSONALITY_OFFSET_VERY_LOW_MIN + frac * PERSONALITY_OFFSET_VERY_LOW_SPAN
	else if(tier_roll < PERSONALITY_TIER_LOW_CUTOFF)
		t = PERSONALITY_OFFSET_LOW_MIN + frac * PERSONALITY_OFFSET_LOW_SPAN
	else if(tier_roll < PERSONALITY_TIER_NEUTRAL_CUTOFF)
		t = PERSONALITY_OFFSET_NEUTRAL_MIN + frac * PERSONALITY_OFFSET_NEUTRAL_SPAN
	else if(tier_roll < PERSONALITY_TIER_HIGH_CUTOFF)
		t = PERSONALITY_OFFSET_HIGH_MIN + frac * PERSONALITY_OFFSET_HIGH_SPAN
	else if(tier_roll < PERSONALITY_TIER_VERY_HIGH_CUTOFF)
		t = PERSONALITY_OFFSET_VERY_HIGH_MIN + frac * PERSONALITY_OFFSET_VERY_HIGH_SPAN
	else
		t = PERSONALITY_OFFSET_HIGHEST_MIN + frac * PERSONALITY_OFFSET_HIGHEST_SPAN
	var/raw = t < 0 ? (med + t * (med - lo)) : (med + t * (hi - med))
	return clamp(round(raw + PERSONALITY_ROUND_HALF), lo, hi)

/// A creature's generated personality: 50 facets (0-100) and 33 values (-50..+50).
/datum/personality_profile
	/// Fortress member key / ckey this profile was deterministically seeded from.
	var/seed_key
	/// Species typepath whose biases were used.
	var/species_type = /datum/species
	/// Map of FACET_* token -> integer score (0-100).
	var/list/facets
	/// Map of VALUE_* token -> integer score (-50..+50).
	var/list/values

/datum/personality_profile/New(key, species_or_type = /datum/species/dwarf)
	seed_key = "[key]"
	var/datum/species/S = resolve_personality_species(species_or_type)
	species_type = S.type
	facets = list()
	values = list()
	var/list/facet_defs = S.get_personality_facets()
	for(var/token in facet_defs)
		var/datum/personality_facet/facet = facet_defs[token]
		facets[token] = personality_roll_biased(
			"[seed_key]:facet:[token]",
			facet.min_value,
			facet.median_value,
			facet.max_value,
			PERSONALITY_FACET_MIN,
			PERSONALITY_FACET_MAX
		)
	var/list/value_defs = S.get_personality_values()
	for(var/token in value_defs)
		var/datum/personality_value/val = value_defs[token]
		values[token] = personality_roll_biased(
			"[seed_key]:value:[token]",
			val.min_value,
			val.median_value,
			val.max_value,
			PERSONALITY_VALUE_MIN,
			PERSONALITY_VALUE_MAX
		)

/// Returns the integer score (0-100) for facet token, or null if unknown.
/datum/personality_profile/proc/get_facet(token)
	return facets?[token]

/// Returns the 7-level name (FACET_LEVEL_*) for facet token, or null if unknown.
/datum/personality_profile/proc/get_facet_level(token)
	var/score = get_facet(token)
	if(isnull(score))
		return null
	return personality_facet_level(score)

/// Returns the Traits-tab report for facet token, or null if Neutral (40-60) or unknown.
/datum/personality_profile/proc/get_facet_report(token)
	var/score = get_facet(token)
	if(isnull(score))
		return null
	return personality_facet_report(token, score)

/// Returns the integer score (-50..+50) for value token, or null if unknown.
/datum/personality_profile/proc/get_value(token)
	return values?[token]

/// Returns the 7-level name (VALUE_LEVEL_*) for value token, or null if unknown.
/datum/personality_profile/proc/get_value_level(token)
	var/score = get_value(token)
	if(isnull(score))
		return null
	return personality_value_level(score)

/// Returns the Values-tab report for value token, or null if Neutral (-10..+10) or unknown.
/datum/personality_profile/proc/get_value_report(token)
	var/score = get_value(token)
	if(isnull(score))
		return null
	return personality_value_report(token, score)

/// TRUE when this profile's facet_token clashes with its value_token.
/datum/personality_profile/proc/has_conflict(facet_token, value_token)
	var/list/registry = personality_facet_registry()
	var/datum/personality_facet/facet = registry[facet_token]
	if(!facet)
		return FALSE
	var/facet_score = get_facet(facet_token)
	var/value_score = get_value(value_token)
	if(isnull(facet_score) || isnull(value_score))
		return FALSE
	return facet.conflicts_with(value_token, facet_score, value_score)

/// Returns a list of active facet-value conflicts in this profile:
/// each entry is list("facet" = token, "value" = token, "facet_score" = num, "value_score" = num).
/datum/personality_profile/proc/get_conflicts()
	. = list()
	var/list/registry = personality_facet_registry()
	for(var/facet_token in registry)
		var/datum/personality_facet/facet = registry[facet_token]
		if(!facet.conflicts)
			continue
		var/facet_score = facets[facet_token]
		for(var/value_token in facet.conflicts)
			var/value_score = values[value_token]
			if(facet.conflicts_with(value_token, facet_score, value_score))
				. += list(list(
					"facet" = facet_token,
					"value" = value_token,
					"facet_score" = facet_score,
					"value_score" = value_score
				))

/// TRUE when this profile and other form a grudge mismatch on facet_token:
/// facet_token must be grudge-forming, with one score >60 and the other <40.
/datum/personality_profile/proc/has_grudge_mismatch(datum/personality_profile/other, facet_token)
	if(!istype(other))
		return FALSE
	var/list/registry = personality_facet_registry()
	var/datum/personality_facet/facet = registry[facet_token]
	if(!facet?.grudge_forming)
		return FALSE
	var/mine = get_facet(facet_token)
	var/theirs = other.get_facet(facet_token)
	if(isnull(mine) || isnull(theirs))
		return FALSE
	return (mine > FACET_THRESHOLD_NEUTRAL_MAX && theirs < FACET_THRESHOLD_NEUTRAL_MIN) || (theirs > FACET_THRESHOLD_NEUTRAL_MAX && mine < FACET_THRESHOLD_NEUTRAL_MIN)

/// Returns all grudge-forming facet tokens where this profile and other clash (>60 vs <40).
/datum/personality_profile/proc/get_grudge_facets(datum/personality_profile/other)
	. = list()
	if(!istype(other))
		return
	var/list/registry = personality_facet_registry()
	for(var/token in registry)
		if(has_grudge_mismatch(other, token))
			. += token

/// Returns up to limit brief overview summary phrases for the most extreme
/// non-neutral facets, ranked by distance from this species' median for each facet.
/datum/personality_profile/proc/summary_traits(limit = PERSONALITY_SUMMARY_DEFAULT_LIMIT)
	. = list()
	if(limit <= 0)
		return
	var/datum/species/S = resolve_personality_species(species_type)
	var/list/species_facets = S.get_personality_facets()
	var/list/picked = list()
	for(var/i in 1 to limit)
		var/best_token = null
		var/best_dist = -1
		for(var/token in facets)
			if(token in picked)
				continue
			var/score = facets[token]
			if(score >= FACET_THRESHOLD_NEUTRAL_MIN && score <= FACET_THRESHOLD_NEUTRAL_MAX)
				continue
			var/datum/personality_facet/species_facet = species_facets[token]
			var/median = species_facet ? species_facet.median_value : PERSONALITY_FACET_MEDIAN
			var/dist = abs(score - median)
			if(dist > best_dist)
				best_dist = dist
				best_token = token
		if(!best_token)
			break
		picked += best_token
		var/datum/personality_facet/facet = species_facets[best_token]
		var/phrase = facet?.summary(facets[best_token])
		if(phrase)
			. += lowertext(phrase)

/// Deterministically generates a /datum/personality_profile for key and species_or_type.
/proc/generate_personality(key, species_or_type = /datum/species/dwarf)
	RETURN_TYPE(/datum/personality_profile)
	return new /datum/personality_profile(key, species_or_type)

// ---- Human mob integration ----

/mob/living/carbon/human
	/// Cached personality profile, deterministically generated from fortress_identity_key and species.
	var/datum/personality_profile/personality

/// Returns this mob's /datum/personality_profile, generating or refreshing it when identity or species changes.
/mob/living/carbon/human/proc/ensure_personality()
	RETURN_TYPE(/datum/personality_profile)
	var/key = fortress_identity_key(src)
	var/datum/species/S = dna?.species
	var/species_type = S ? S.type : /datum/species/human
	if(!personality || personality.seed_key != "[key]" || personality.species_type != species_type)
		personality = generate_personality(key, S || species_type)
	return personality

/// Returns this mob's 0-100 score for facet token.
/mob/living/carbon/human/proc/get_personality_facet(token)
	return ensure_personality().get_facet(token)

/// Returns this mob's 7-level name (FACET_LEVEL_*) for facet token.
/mob/living/carbon/human/proc/get_personality_facet_level(token)
	return ensure_personality().get_facet_level(token)

/// Returns this mob's -50..+50 score for value token.
/mob/living/carbon/human/proc/get_personality_value(token)
	return ensure_personality().get_value(token)

/// Returns this mob's 7-level name (VALUE_LEVEL_*) for value token.
/mob/living/carbon/human/proc/get_personality_value_level(token)
	return ensure_personality().get_value_level(token)

/// Returns active facet-value conflicts for this mob.
/mob/living/carbon/human/proc/get_personality_conflicts()
	return ensure_personality().get_conflicts()

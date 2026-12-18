// Syndromes, after Dwarf Fortress's syndrome system.
//
// A syndrome is a named bundle of timed effect stages. A stage has a delay
// before it begins, a duration, and an effect datum whose on_start/on_tick/on_end
// hooks run on the afflicted mob. Timed stages expire on their own; a chronic
// stage lasts until the syndrome is cured. A syndrome can carry an identifier
// (DF's SYN_IDENTIFIER): a second exposure to the same identifier is merged into
// the active syndrome, adding concentration and refreshing its timers.
//
// Application is by direct call, or through reagent exposure. Each syndrome
// declares the transmission routes (contact, ingested, inhaled, injected) it
// can be contracted by; reagent exposure maps the reagent method (TOUCH/PATCH,
// INGEST, VAPOR, INJECT) onto those routes. Inebriation is the first affliction
// built on this layer and drives the existing drunkenness meter and effects.

#define INEBRIATION_DECAY_BASE 0.005
#define INEBRIATION_DECAY_RATE 0.02
#define INEBRIATION_SLUR_CHANCE 16
#define INEBRIATION_SLUR_ADD 2
#define INEBRIATION_JITTER_DECAY 1.5
#define INEBRIATION_SLURRING_MAX 5
#define INEBRIATION_SLURRING_RATE 0.6
#define INEBRIATION_CONFUSION_CHANCE 16
#define INEBRIATION_CONFUSION_AMOUNT 2
#define INEBRIATION_DIZZY_RATE 5
#define INEBRIATION_VOMIT_CHANCE 1.5
#define INEBRIATION_VOMIT_CONFUSION 15
#define INEBRIATION_HEAVY_DIZZY_RATE 12.5
#define INEBRIATION_BLUR_CHANCE 30
#define INEBRIATION_BLUR_AMOUNT 5
#define INEBRIATION_BLUR_RATE 2.5
#define INEBRIATION_TOX_RATE 0.5
#define INEBRIATION_NAP_CHANCE 2.5
#define INEBRIATION_BRAIN_RATE 0.2
#define INEBRIATION_FATAL_TOX_RATE 1
#define INEBRIATION_ALERT "drunk"
#define INEBRIATION_MOOD "drunk"
#define INEBRIATION_SLEEP_MESSAGE "Just a quick nap..."

/// A syndrome definition: a named bundle of timed effect stages.
/datum/syndrome
	/// Display name shown on the status tab.
	var/name = "syndrome"
	/// Shared identifier used to merge repeated exposures, or null.
	var/identifier = null
	/// Transmission routes this syndrome can be contracted by (SYNDROME_ROUTE_*).
	var/transmission_routes = NONE
	/// Stage type paths or instances, run in delay order.
	var/list/stages = list()
	/// Concentration contributed by one exposure (DF's SYN_CONCENTRATION_ADDED amount).
	var/concentration_added = 0
	/// Highest concentration this syndrome can build to.
	var/max_concentration = 0

/datum/syndrome/New()
	. = ..()
	var/list/built_stages = list()
	for(var/stage_type in stages)
		if(ispath(stage_type, /datum/syndrome_stage))
			var/datum/syndrome_stage/stage = new stage_type()
			built_stages += stage
		else if(istype(stage_type, /datum/syndrome_stage))
			built_stages += stage_type
	stages = built_stages
	if(stages.len > 1)
		sortTim(stages, GLOBAL_PROC_REF(cmp_syndrome_stage_delay))

/// Orders stages by their delay, then list order.
/proc/cmp_syndrome_stage_delay(datum/syndrome_stage/a, datum/syndrome_stage/b)
	return a.delay - b.delay

/// A timed stage of a syndrome: when it starts, how long it lasts and what it does.
/datum/syndrome_stage
	/// Effect datum created when this stage begins.
	var/effect_type = /datum/syndrome_effect
	/// Delay after contraction before this stage begins, in deciseconds.
	var/delay = 0
	/// Duration in deciseconds, or SYNDROME_STAGE_CHRONIC to persist until cured.
	var/duration = SYNDROME_STAGE_CHRONIC

/// The effect hooks a syndrome stage runs on its mob.
/datum/syndrome_effect
	/// Called when the stage starts on the mob.
/datum/syndrome_effect/proc/on_start(mob/living/target, datum/active_syndrome/active)
	return

	/// Called every mob life tick while the stage is active.
/datum/syndrome_effect/proc/on_tick(mob/living/target, datum/active_syndrome/active, delta_time)
	return

	/// Called when the stage ends, expires or the syndrome is cured.
/datum/syndrome_effect/proc/on_end(mob/living/target, datum/active_syndrome/active)
	return

/// Runtime state of one stage in an active syndrome.
/datum/active_syndrome_stage
	/// The stage definition from the syndrome.
	var/datum/syndrome_stage/stage
	/// Effect instance while the stage runs.
	var/datum/syndrome_effect/effect
	/// TRUE once the stage has begun.
	var/started = FALSE
	/// TRUE once the stage has ended or was removed by curing.
	var/ended = FALSE

/// A syndrome active on one mob: elapsed time, concentration and its stages.
/datum/active_syndrome
	/// The contracted syndrome definition.
	var/datum/syndrome/syndrome
	/// Mob carrying this syndrome.
	var/mob/living/holder
	/// Deciseconds elapsed since contraction or the last merge.
	var/elapsed = 0
	/// Current concentration (DF's syndrome concentration).
	var/concentration = 0
	/// Runtime stage states, in delay order.
	var/list/datum/active_syndrome_stage/stages = list()
	/// TRUE once all stages ended or the syndrome was cured.
	var/finished = FALSE

/datum/active_syndrome/New(datum/syndrome/syndrome_type, mob/living/target)
	. = ..()
	syndrome = syndrome_type
	holder = target
	concentration = syndrome.concentration_added
	for(var/datum/syndrome_stage/stage as anything in syndrome.stages)
		var/datum/active_syndrome_stage/run = new
		run.stage = stage
		stages += run

/// Advances every stage by delta_time (seconds), starting, ticking and expiring them in order.
/datum/active_syndrome/proc/tick(delta_time = SSMOBS_DT)
	if(finished || QDELETED(holder))
		return
	elapsed += delta_time * (1 SECONDS)
	var/live = FALSE
	for(var/datum/active_syndrome_stage/run as anything in stages)
		if(run.ended)
			continue
		var/datum/syndrome_stage/stage = run.stage
		if(!run.started)
			if(elapsed < stage.delay)
				live = TRUE
				continue
			run.started = TRUE
			var/effect_type = stage.effect_type
			run.effect = new effect_type()
			run.effect.on_start(holder, src)
			if(finished)
				return
		if(stage.duration != SYNDROME_STAGE_CHRONIC && elapsed >= stage.delay + stage.duration)
			run.ended = TRUE
			if(run.effect)
				run.effect.on_end(holder, src)
				QDEL_NULL(run.effect)
			if(finished)
				return
			continue
		live = TRUE
		if(run.effect)
			run.effect.on_tick(holder, src, delta_time)
			if(finished)
				return
	if(!live)
		finish()

/// Ends every running or pending stage and removes the syndrome from its holder.
/datum/active_syndrome/proc/finish()
	if(finished)
		return
	finished = TRUE
	for(var/datum/active_syndrome_stage/run as anything in stages)
		if(!run.started || run.ended)
			run.ended = TRUE
			continue
		run.ended = TRUE
		if(run.effect)
			run.effect.on_end(holder, src)
			QDEL_NULL(run.effect)
	var/mob/living/old_holder = holder
	holder = null
	if(old_holder)
		old_holder.active_syndromes -= src

/// Merges a same-identifier exposure: adds concentration and refreshes the stages.
/datum/active_syndrome/proc/merge(datum/syndrome/other)
	if(other.max_concentration > syndrome.max_concentration)
		syndrome.max_concentration = other.max_concentration
	if(other.concentration_added)
		concentration += other.concentration_added
		if(syndrome.max_concentration > 0)
			concentration = min(concentration, syndrome.max_concentration)
	elapsed = 0
	for(var/datum/active_syndrome_stage/run as anything in stages)
		if(!run.ended)
			continue
		run.started = FALSE
		run.ended = FALSE

/// Maps reagent exposure methods onto the syndrome transmission routes.
/proc/syndrome_route_for_methods(methods)
	. = NONE
	if(methods & (TOUCH|PATCH))
		. |= SYNDROME_ROUTE_CONTACT
	if(methods & INGEST)
		. |= SYNDROME_ROUTE_INGESTED
	if(methods & VAPOR)
		. |= SYNDROME_ROUTE_INHALED
	if(methods & INJECT)
		. |= SYNDROME_ROUTE_INJECTED

/// Applies a syndrome to this mob. routes is null for direct application, or
/// SYNDROME_ROUTE_* bits to enforce the syndrome's transmission route flags.
/mob/living/proc/apply_syndrome(syndrome_type, routes = null)
	if(!ispath(syndrome_type, /datum/syndrome))
		return null
	var/datum/syndrome/definition = new syndrome_type()
	if(!isnull(routes) && !(definition.transmission_routes & routes))
		qdel(definition)
		return null
	if(definition.identifier)
		for(var/datum/active_syndrome/active as anything in active_syndromes)
			if(active.syndrome.identifier != definition.identifier)
				continue
			active.merge(definition)
			qdel(definition)
			if(!active.finished)
				active.tick(0)
			return active
	var/datum/active_syndrome/active = new(definition, src)
	active_syndromes += active
	active.tick(0)
	return active

/// The active syndrome of this type on the mob, or null.
/mob/living/proc/has_syndrome(syndrome_type)
	for(var/datum/active_syndrome/active as anything in active_syndromes)
		if(istype(active.syndrome, syndrome_type))
			return active
	return null

/// Ends every active syndrome of the given type (or all syndromes if null), removing all their stages.
/mob/living/proc/cure_syndrome(syndrome_type = null)
	var/cured_any = FALSE
	for(var/datum/active_syndrome/active as anything in active_syndromes.Copy())
		if(syndrome_type && !istype(active.syndrome, syndrome_type))
			continue
		active.finish()
		cured_any = TRUE
	return cured_any

/// Ticks every active syndrome. Called from mob life.
/mob/living/proc/process_syndromes(delta_time = SSMOBS_DT)
	if(!length(active_syndromes))
		return
	for(var/datum/active_syndrome/active as anything in active_syndromes.Copy())
		if(QDELETED(active) || active.finished)
			continue
		active.tick(delta_time)

/// Comma-separated names of active syndromes for the status tab.
/mob/living/proc/syndrome_status_text()
	var/list/names = list()
	for(var/datum/active_syndrome/active as anything in active_syndromes)
		if(!active.finished)
			names += active.syndrome.name
	return english_list(names)

// INEBRIATION //

/// Alcohol inebriation, rebuilt on the syndrome layer, driving the existing drunkenness meter.
/datum/syndrome/inebriation
	name = "inebriation"
	identifier = SYNDROME_IDENTIFIER_INEBRIATION
	transmission_routes = SYNDROME_ROUTE_INGESTED|SYNDROME_ROUTE_INJECTED
	concentration_added = 100
	max_concentration = 1000
	stages = list(
		/datum/syndrome_stage/inebriation/euphoria,
		/datum/syndrome_stage/inebriation/dizziness,
		/datum/syndrome_stage/inebriation/blackout,
	)

/datum/syndrome_stage/inebriation/euphoria
	effect_type = /datum/syndrome_effect/inebriation/euphoria
	delay = 0
	duration = SYNDROME_STAGE_CHRONIC

/datum/syndrome_stage/inebriation/dizziness
	effect_type = /datum/syndrome_effect/inebriation/dizziness
	delay = INEBRIATION_DIZZINESS_DELAY
	duration = INEBRIATION_SYMPTOM_DURATION

/datum/syndrome_stage/inebriation/blackout
	effect_type = /datum/syndrome_effect/inebriation/blackout
	delay = INEBRIATION_BLACKOUT_DELAY
	duration = INEBRIATION_SYMPTOM_DURATION

/// Shared helpers for the inebriation effects.
/datum/syndrome_effect/inebriation

/// TRUE while the mob has any ethanol, in its body or stomach.
/datum/syndrome_effect/inebriation/proc/has_alcohol(mob/living/carbon/carbon)
	if(carbon.reagents?.has_reagent_subtype(/datum/reagent/consumable/ethanol))
		return TRUE
	var/obj/item/organ/stomach/belly = carbon.getorganslot(ORGAN_SLOT_STOMACH)
	if(belly?.reagents?.has_reagent_subtype(/datum/reagent/consumable/ethanol))
		return TRUE
	return FALSE

/// Euphoria and the drunkenness meter itself: decay, mood, slurring and the drunk alert.
/datum/syndrome_effect/inebriation/euphoria/on_tick(mob/living/target, datum/active_syndrome/active, delta_time)
	if(!iscarbon(target))
		active.finish()
		return
	var/mob/living/carbon/carbon = target
	carbon.drunkenness = max(carbon.drunkenness - ((INEBRIATION_DECAY_BASE + (carbon.drunkenness * INEBRIATION_DECAY_RATE)) * delta_time), 0)
	if(carbon.drunkenness >= INEBRIATION_DRUNK_THRESHOLD)
		SEND_SIGNAL(carbon, COMSIG_ADD_MOOD_EVENT, INEBRIATION_MOOD, /datum/mood_event/drunk)
		if(DT_PROB(INEBRIATION_SLUR_CHANCE, delta_time))
			carbon.slurring += INEBRIATION_SLUR_ADD
		carbon.jitteriness = max(carbon.jitteriness - (INEBRIATION_JITTER_DECAY * delta_time), 0)
		carbon.throw_alert(INEBRIATION_ALERT, /atom/movable/screen/alert/drunk)
		carbon.sound_environment_override = SOUND_ENVIRONMENT_PSYCHOTIC
	else
		SEND_SIGNAL(carbon, COMSIG_CLEAR_MOOD_EVENT, INEBRIATION_MOOD)
		carbon.clear_alert(INEBRIATION_ALERT)
		carbon.sound_environment_override = SOUND_ENVIRONMENT_NONE
	if(carbon.drunkenness >= INEBRIATION_SLURRING_THRESHOLD && carbon.slurring < INEBRIATION_SLURRING_MAX)
		carbon.slurring += INEBRIATION_SLURRING_RATE * delta_time
	if(carbon.drunkenness <= 0 && !has_alcohol(carbon))
		active.finish()

/datum/syndrome_effect/inebriation/euphoria/on_end(mob/living/target, datum/active_syndrome/active)
	if(!iscarbon(target))
		return
	var/mob/living/carbon/carbon = target
	SEND_SIGNAL(carbon, COMSIG_CLEAR_MOOD_EVENT, INEBRIATION_MOOD)
	carbon.clear_alert(INEBRIATION_ALERT)
	carbon.sound_environment_override = SOUND_ENVIRONMENT_NONE
	carbon.drunkenness = 0

/// Dizziness and nausea: confusion, Dizzy and vomiting at the medium thresholds.
/datum/syndrome_effect/inebriation/dizziness/on_tick(mob/living/target, datum/active_syndrome/active, delta_time)
	if(!iscarbon(target))
		return
	var/mob/living/carbon/carbon = target
	if(carbon.drunkenness >= INEBRIATION_DIZZY_THRESHOLD)
		if(DT_PROB(INEBRIATION_CONFUSION_CHANCE, delta_time))
			carbon.add_confusion(INEBRIATION_CONFUSION_AMOUNT)
		carbon.Dizzy(INEBRIATION_DIZZY_RATE * delta_time)
	if(carbon.drunkenness >= INEBRIATION_VOMIT_THRESHOLD)
		if(DT_PROB(INEBRIATION_VOMIT_CHANCE, delta_time))
			carbon.add_confusion(INEBRIATION_VOMIT_CONFUSION)
			carbon.vomit()
		carbon.Dizzy(INEBRIATION_HEAVY_DIZZY_RATE * delta_time)

/// Blurry vision, toxin damage, brain damage and the final fatal dose.
/datum/syndrome_effect/inebriation/blackout/on_tick(mob/living/target, datum/active_syndrome/active, delta_time)
	if(!iscarbon(target))
		return
	var/mob/living/carbon/carbon = target
	if(carbon.drunkenness >= INEBRIATION_BLUR_THRESHOLD)
		if(DT_PROB(INEBRIATION_BLUR_CHANCE, delta_time))
			carbon.blur_eyes(INEBRIATION_BLUR_AMOUNT)
	if(carbon.drunkenness >= INEBRIATION_BLACKOUT_THRESHOLD)
		carbon.blur_eyes(INEBRIATION_BLUR_RATE * delta_time)
	if(carbon.drunkenness >= INEBRIATION_TOX_THRESHOLD)
		carbon.adjustToxLoss(INEBRIATION_TOX_RATE * delta_time)
		if(!carbon.stat && DT_PROB(INEBRIATION_NAP_CHANCE, delta_time))
			to_chat(carbon, span_warning(INEBRIATION_SLEEP_MESSAGE))
	if(carbon.drunkenness >= INEBRIATION_SEVERE_TOX_THRESHOLD)
		carbon.adjustToxLoss(INEBRIATION_TOX_RATE * delta_time)
		carbon.adjustOrganLoss(ORGAN_SLOT_BRAIN, INEBRIATION_BRAIN_RATE * delta_time)
	if(carbon.drunkenness >= INEBRIATION_FATAL_THRESHOLD)
		carbon.adjustToxLoss(INEBRIATION_FATAL_TOX_RATE * delta_time)

#undef INEBRIATION_DECAY_BASE
#undef INEBRIATION_DECAY_RATE
#undef INEBRIATION_SLUR_CHANCE
#undef INEBRIATION_SLUR_ADD
#undef INEBRIATION_JITTER_DECAY
#undef INEBRIATION_SLURRING_MAX
#undef INEBRIATION_SLURRING_RATE
#undef INEBRIATION_CONFUSION_CHANCE
#undef INEBRIATION_CONFUSION_AMOUNT
#undef INEBRIATION_DIZZY_RATE
#undef INEBRIATION_VOMIT_CHANCE
#undef INEBRIATION_VOMIT_CONFUSION
#undef INEBRIATION_HEAVY_DIZZY_RATE
#undef INEBRIATION_BLUR_CHANCE
#undef INEBRIATION_BLUR_AMOUNT
#undef INEBRIATION_BLUR_RATE
#undef INEBRIATION_TOX_RATE
#undef INEBRIATION_NAP_CHANCE
#undef INEBRIATION_BRAIN_RATE
#undef INEBRIATION_FATAL_TOX_RATE
#undef INEBRIATION_ALERT
#undef INEBRIATION_MOOD
#undef INEBRIATION_SLEEP_MESSAGE

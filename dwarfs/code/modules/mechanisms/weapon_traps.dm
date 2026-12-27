// Weapon traps and upright spikes, after Dwarf Fortress.
//
// Weapon trap: a slab with up to five real weapons on springs under it. An intruder who steps on
// it is struck at by every one of them; each hits or misses, the better made the likelier, and
// armour counts as against any blow. The trap winds itself up again. A victim killed outright may
// jam it, and then somebody has to clear it. It spares whom springs_trap() spares.
//
// Upright spikes: iron spikes that a cord drives up through the floor and draws down again. They
// ask nobody whose side they are on. While they stand, whoever falls on them from above is
// impaled.
//
// Art: tools/sprites/create_defences.py.

#define WEAPON_TRAP_MAX 5
/// Between two strikes.
#define WEAPON_TRAP_REST (4 SECONDS)
#define WEAPON_TRAP_CLEAR_TIME (5 SECONDS)
#define WEAPON_TRAP_JAM_CHANCE 50
/// Chance of each weapon to hit, and what each grade of the weapon over the first adds.
#define WEAPON_TRAP_HIT_CHANCE 55
#define WEAPON_TRAP_HIT_GRADE 6
#define SPIKE_DAMAGE 18
#define SPIKE_PENETRATION 10

/// Traps and siege engines that dwarves nobody plays may have to see to (dwarf_defences.dm).
GLOBAL_LIST_EMPTY(fortress_defences)

/// TRUE for a structure that keeps attackers out or hurts them.
/proc/is_fortress_defence(atom/A)
	var/static/list/kinds = typecacheof(list(/obj/structure/drawbridge, /obj/structure/cage_trap, /obj/structure/stone_fall_trap,
		/obj/structure/weapon_trap, /obj/structure/spike_trap, /obj/structure/portcullis, /obj/structure/siege_engine))
	return is_type_in_typecache(A, kinds)

// Which wounds a strike from below makes.
/proc/trap_strike_zone()
	return pick(BODY_ZONE_CHEST, BODY_ZONE_CHEST, BODY_ZONE_L_LEG, BODY_ZONE_R_LEG, BODY_ZONE_L_ARM, BODY_ZONE_R_ARM)

/obj/structure/weapon_trap
	name = "weapon trap"
	desc = "A slab with slits in it, over springs. Put weapons into it: they strike at the first intruder who steps on it."
	icon = 'dwarfs/icons/structures/traps.dmi'
	icon_state = "weapon_trap"
	anchored = TRUE
	density = FALSE
	layer = LOW_OBJ_LAYER
	materials = /datum/material/stone
	/// TRUE when a body is caught in it.
	var/jammed = FALSE
	var/tmp/next_strike = 0

/obj/structure/weapon_trap/Initialize(mapload)
	. = ..()
	watch_for_steps()
	GLOB.fortress_defences += src

/obj/structure/weapon_trap/Destroy()
	GLOB.fortress_defences -= src
	for(var/obj/item/I as anything in weapons())
		give_back(I)
	return ..()

/obj/structure/weapon_trap/update_icon_state()
	. = ..()
	icon_state = jammed ? "weapon_trap_jammed" : "weapon_trap"

/obj/structure/weapon_trap/examine(mob/user)
	. = ..()
	var/list/names = list()
	for(var/obj/item/I as anything in weapons())
		names += I.name
	. += span_notice(length(names) ? "It holds [english_list(names)]." : "It is empty. It takes up to [WEAPON_TRAP_MAX] weapons.")
	if(jammed)
		. += span_warning("A body has jammed it. Clear it with an empty hand.")

/obj/structure/weapon_trap/proc/weapons()
	. = list()
	for(var/obj/item/I in contents)
		. += I

/// Lays I on the ground beside the trap's slits.
/obj/structure/weapon_trap/proc/give_back(obj/item/I)
	I.forceMove(drop_location())
	I.set_storey(storey_of(src))

/// TRUE when I can be fitted.
/obj/structure/weapon_trap/proc/takes(obj/item/I)
	return istype(I) && !istype(I, /obj/item/gun) && trade_category(I) == "weapons" && trap_force(I) >= 5

/// How hard the springs drive I: as hard as somebody with both hands on it.
/obj/structure/weapon_trap/proc/trap_force(obj/item/I)
	var/datum/component/two_handed/grip = I.GetComponent(/datum/component/two_handed)
	return max(I.force, grip?.force_wielded)

/obj/structure/weapon_trap/attackby(obj/item/I, mob/living/user, params)
	if(user.a_intent == INTENT_HARM || !takes(I))
		return ..()
	if(jammed)
		to_chat(user, span_warning("Clear [src] first."))
		return TRUE
	if(length(weapons()) >= WEAPON_TRAP_MAX)
		to_chat(user, span_warning("[src] holds [WEAPON_TRAP_MAX] weapons already."))
		return TRUE
	if(!user.transferItemToLoc(I, src))
		return TRUE
	user.visible_message(span_notice("[user] fits [I] into [src]."), span_notice("You fit [I] into [src]."))
	return TRUE

/obj/structure/weapon_trap/attack_hand(mob/living/user)
	. = ..()
	if(.)
		return
	if(jammed)
		clear_jam(user)
		return TRUE
	var/list/choices = list()
	for(var/obj/item/I as anything in weapons())
		choices["[I.name] ([length(choices) + 1])"] = I
	if(!length(choices))
		to_chat(user, span_notice("[src] is empty. Put a weapon into it."))
		return TRUE
	var/choice = tgui_input_list(user, "Take which weapon out?", "Weapon trap", choices)
	var/obj/item/taken = choice ? choices[choice] : null
	if(!taken || QDELETED(src) || QDELETED(user) || QDELETED(taken) || taken.loc != src || !user.Adjacent(src) || !same_storey(user, src))
		return TRUE
	give_back(taken)
	user.put_in_hands(taken)
	to_chat(user, span_notice("You take [taken] out of [src]."))
	return TRUE

/// Clears the body out of the slits. Sleeps. Returns TRUE when it is done.
/obj/structure/weapon_trap/proc/clear_jam(mob/living/user)
	user.visible_message(span_notice("[user] starts clearing [src]."), span_notice("You start clearing [src]."))
	user.limb_work_as("tinker")
	if(!do_after(user, WEAPON_TRAP_CLEAR_TIME, src) || QDELETED(src) || QDELETED(user) || !jammed || !same_storey(user, src))
		return FALSE
	jammed = FALSE
	update_appearance()
	to_chat(user, span_notice("[src] is clear and strikes again."))
	return TRUE

/obj/structure/weapon_trap/stepped_on(mob/living/L)
	if(!jammed && world.time >= next_strike && springs_trap(L) && length(weapons()))
		next_strike = world.time + WEAPON_TRAP_REST
		addtimer(CALLBACK(src, PROC_REF(strike)), 1)

/// Every weapon strikes at whoever set the trap off. Those who are over it already get away.
/obj/structure/weapon_trap/proc/strike()
	var/list/armed = weapons()
	if(jammed || !length(armed))
		return FALSE
	show_flick("weapon_trap_striking", src)
	playsound(src, 'sound/weapons/bladeslice.ogg', 60, TRUE)
	addtimer(CALLBACK(src, PROC_REF(look_again)), WEAPON_TRAP_REST + 1, TIMER_UNIQUE)
	for(var/mob/living/L in loc) // any storey: checked below
		if(!same_storey(src, L) || !springs_trap(L))
			continue
		. = TRUE
		var/hits = 0
		for(var/obj/item/I as anything in armed)
			if(!prob(WEAPON_TRAP_HIT_CHANCE + WEAPON_TRAP_HIT_GRADE * (I.grade - 1)))
				continue
			hits++
			var/zone = trap_strike_zone()
			L.apply_damage(trap_force(I), I.damtype, zone, L.run_armor_check(zone, I.atck_type, armour_penetration = I.get_armorpen(), silent = TRUE), attack_type = I.atck_type)
			if(QDELETED(L))
				break
		if(QDELETED(L))
			continue
		if(!hits)
			L.visible_message(span_danger("Weapons spring out of the floor and miss [L]!"), span_userdanger("Weapons spring out of the floor and miss you!"))
			continue
		L.visible_message(span_danger("Weapons spring out of the floor and strike [L]!"), span_userdanger("Weapons spring out of the floor and strike you!"))
		if(L.stat == DEAD && prob(WEAPON_TRAP_JAM_CHANCE))
			jammed = TRUE
	if(jammed)
		visible_message(span_warning("[src] is jammed."))
		update_appearance()

/// Wound up again: strikes whoever still stands on it.
/obj/structure/weapon_trap/proc/look_again()
	for(var/mob/living/L in loc) // any storey: checked below
		if(same_storey(src, L))
			stepped_on(L)

/obj/structure/blueprint/weapon_trap
	name = "weapon trap"
	desc = "A slab over springs. The weapons you put into it strike at intruders."
	target_structure = /obj/structure/weapon_trap
	reqs = list(/obj/item/stack/sheet/stone=3, /obj/item/ingot=2)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 80

// ---- upright spikes --------------------------------------------------------------------

/obj/structure/spike_trap
	name = "upright spikes"
	desc = "Iron spikes under a slab with holes in it. A lever or pressure plate tied to it with string drives them up through anybody who stands there, friend or foe, and draws them down again."
	icon = 'dwarfs/icons/structures/traps.dmi'
	icon_state = "spikes"
	anchored = TRUE
	density = FALSE
	layer = LOW_OBJ_LAYER
	materials = /datum/material/iron
	works_by_cord = TRUE
	/// TRUE while the spikes stand out of the floor.
	var/up = FALSE

/obj/structure/spike_trap/update_icon_state()
	. = ..()
	icon_state = up ? "spikes_up" : "spikes"

/obj/structure/spike_trap/examine(mob/user)
	. = ..()
	. += span_notice(up ? "The spikes are up." : "The spikes are down.")

/obj/structure/spike_trap/cord_pulled(state)
	var/want_up = isnull(state) ? !up : state
	if(want_up == up)
		return FALSE
	up = want_up
	update_appearance()
	show_flick(up ? "spikes_rising" : "spikes_sinking", src)
	playsound(src, 'sound/effects/stonelock.ogg', 40, TRUE)
	if(up)
		for(var/mob/living/L in loc) // any storey: checked below
			if(L.stat != DEAD && same_storey(src, L) && !(L.movement_type & (FLYING|FLOATING)))
				impale(L, 2)
	return TRUE

/// Runs so many spikes into L.
/obj/structure/spike_trap/proc/impale(mob/living/L, spikes)
	L.visible_message(span_danger("Spikes run into [L]!"), span_userdanger("Spikes run into you!"))
	playsound(src, 'sound/weapons/bladeslice.ogg', 50, TRUE)
	for(var/i in 1 to spikes)
		var/zone = trap_strike_zone()
		L.apply_damage(SPIKE_DAMAGE, BRUTE, zone, L.run_armor_check(zone, PIERCE, armour_penetration = SPIKE_PENETRATION, silent = TRUE), attack_type = PIERCE)
		if(QDELETED(L))
			return
	L.Knockdown(1 SECONDS)

/// Called when this one has fallen onto T: standing spikes there wound it.
/mob/living/proc/fall_on_spikes(turf/T)
	var/obj/structure/spike_trap/spikes = storey_locate(/obj/structure/spike_trap, T, src)
	if(spikes?.up)
		spikes.impale(src, 4)

/obj/structure/blueprint/spike_trap
	name = "upright spikes"
	desc = "Iron spikes that a lever or pressure plate drives up through the floor."
	target_structure = /obj/structure/spike_trap
	reqs = list(/obj/item/stack/sheet/stone=2, /obj/item/ingot=3)
	cat = BLUEPRINT_CAT_UTILS
	build_exp = 80

#undef WEAPON_TRAP_MAX
#undef WEAPON_TRAP_REST
#undef WEAPON_TRAP_CLEAR_TIME
#undef WEAPON_TRAP_JAM_CHANCE
#undef WEAPON_TRAP_HIT_CHANCE
#undef WEAPON_TRAP_HIT_GRADE
#undef SPIKE_DAMAGE
#undef SPIKE_PENETRATION

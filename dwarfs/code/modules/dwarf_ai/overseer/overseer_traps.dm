// Weapon traps where everything that comes for the dwarves has to pass: at the foot of the first stairs, one tile
// wide, and before them on the surface. The overseer has them built once there is a barracks and iron to spare, and
// any dwarf who may see to defences puts weapons into them that no soldier lacks.

/// Weapons the overseer wants in a trap.
#define OVERSEER_TRAP_WEAPONS 4
/// Bars that have to be left for the smith when a trap is begun.
#define OVERSEER_TRAP_BARS 4
/// How far a dwarf goes to arm a trap, or fetches a weapon for it.
#define DWARF_ARM_REACH 40
/// How often a dwarf looks whether a trap wants a weapon.
#define DWARF_ARM_LOOK (20 SECONDS)

/// Where the traps go, the most useful first: list(turf, storey).
/datum/overseer/proc/trap_spots()
	return list(
		list(spot(0, 0), -1), // everybody who comes down steps here
		list(spot(1, 1), 0),
		list(spot(1, 0), -1),
		list(spot(2, 0), -1),
		list(spot(1, 1), -1),
		list(spot(1, -1), -1))

/// Its traps that stand.
/datum/overseer/proc/traps()
	. = list()
	if(isnull(x0))
		return
	for(var/list/place as anything in trap_spots())
		var/obj/structure/weapon_trap/trap = storey_locate_at(/obj/structure/weapon_trap, place[1], place[2])
		if(trap)
			. += trap

/// How many of its traps are ready to strike.
/datum/overseer/proc/traps_ready()
	. = 0
	for(var/obj/structure/weapon_trap/trap as anything in traps())
		if(!trap.jammed && length(trap.weapons()))
			.++

/// How many weapons its traps still want.
/datum/overseer/proc/trap_weapons_wanted()
	. = 0
	for(var/obj/structure/weapon_trap/trap as anything in traps())
		. += max(OVERSEER_TRAP_WEAPONS - length(trap.weapons()), 0)

/// Has the next trap built when there is iron for it.
/datum/overseer/proc/build_traps()
	if(!count_done("barracks") || trap_weapons_wanted() || stocks["bars"] < OVERSEER_TRAP_BARS)
		return
	for(var/obj/structure/blueprint/weapon_trap/begun in GLOB.fortress_blueprints)
		return
	var/most = 1 + round(GLOB.fortress.population() / 5)
	for(var/list/place as anything in trap_spots())
		if(most-- <= 0)
			return
		if(place[1] && !storey_locate_at(/obj/structure/weapon_trap, place[1], place[2]) && lay_blueprint(/obj/structure/blueprint/weapon_trap, place[1], place[2]))
			return

/// Puts a spare weapon into one of the overseer's traps. Returns TRUE when H went to do it.
/proc/dwarf_ai_arm_traps(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller)
	var/datum/overseer/overseer = GLOB.fortress?.overseer
	if(!overseer?.enabled || world.time < controller.blackboard["dwarf_next_arm"] || !can_work_labor(H, FORTRESS_LABOR_DEFENCE) || GLOB.fortress.squad_of(H))
		return FALSE
	controller.blackboard["dwarf_next_arm"] = world.time + DWARF_ARM_LOOK
	var/obj/structure/weapon_trap/open
	for(var/obj/structure/weapon_trap/trap as anything in overseer.traps())
		if(!trap.jammed && length(trap.weapons()) < OVERSEER_TRAP_WEAPONS && !controller.has_failed(trap) && get_dist(H, trap) <= DWARF_ARM_REACH && dwarf_ai_storey_near(H, trap))
			open = trap
			break
	if(!open || overseer.enemy_here())
		return FALSE
	var/obj/item/weapon = dwarf_ai_trap_weapon(H, open)
	if(weapon)
		controller.queue_behavior(/datum/ai_behavior/dwarf_need/arm_trap, open)
		return TRUE
	// Soldiers come first.
	for(var/mob/living/carbon/human/soldier as anything in overseer.soldiers())
		if(!dwarf_ai_weapon(soldier))
			return FALSE
	var/best = INFINITY
	for(var/obj/item/I in dwarf_ai_supply_candidates(H))
		if(open.takes(I) && !I.for_merchants && dwarf_ai_item_accessible(H, controller, I, TRUE) && dwarf_ai_storey_dist(H, I) < best)
			best = dwarf_ai_storey_dist(H, I)
			weapon = I
	if(!weapon)
		return FALSE
	controller.blackboard["dwarf_next_arm"] = 0
	controller.queue_behavior(/datum/ai_behavior/dwarf_need/fetch_tool, weapon)
	return TRUE

/// A weapon in H's hands that trap takes, or null. Tools stay with whoever works with them.
/proc/dwarf_ai_trap_weapon(mob/living/carbon/human/H, obj/structure/weapon_trap/trap)
	RETURN_TYPE(/obj/item)
	for(var/obj/item/I in H.held_items)
		if(trap.takes(I))
			return I

/datum/ai_behavior/dwarf_need/arm_trap/usable(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/weapon_trap/trap)
	return !trap.jammed && !!dwarf_ai_trap_weapon(H, trap)

/datum/ai_behavior/dwarf_need/arm_trap/use(mob/living/carbon/human/H, datum/ai_controller/dwarf/controller, obj/structure/weapon_trap/trap)
	var/obj/item/weapon = dwarf_ai_trap_weapon(H, trap)
	H.a_intent = INTENT_HELP
	H.face_atom(trap)
	H.limb_use(trap, weapon)
	trap.attackby(weapon, H)
	return weapon.loc == trap

#undef OVERSEER_TRAP_WEAPONS
#undef OVERSEER_TRAP_BARS
#undef DWARF_ARM_REACH
#undef DWARF_ARM_LOOK

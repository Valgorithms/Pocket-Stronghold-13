// Gem setting: a cut gem is put into the gem cutter (structures/gemcutter.dm), then the finished thing that gets it.

#define GEM_SET_TIME (12 SECONDS)

/datum/skill/gem_setting
	name = "Gem setting"
	title = "Gem setter"
	desc = "Set cut gems into finished things. A better setter works faster and makes more of the stone."
	modifiers = list(
		SKILL_SPEED_MODIFIER = list(1.5, 1.4, 1.3, 1.2, 1.1, 1, 0.9, 0.8, 0.7, 0.6, 0.5)
		)

/obj/item/stack/sheet/mineral/gem
	/// What it adds to the worth of a thing it is set in, before the setter's grade.
	var/setting_value = 15

/obj/item/stack/sheet/mineral/gem/diamond
	setting_value = 30

/obj/item/stack/sheet/mineral/gem/ruby
	setting_value = 20

/obj/item/stack/sheet/mineral/gem/sapphire
	setting_value = 20

/obj/item
	/// The kind of cut gem that is set in it, or null.
	var/gem_set
	/// How well it was set, 1 to 6.
	var/gem_grade = 0

/// TRUE for finished things that a gem can be set in. Arms and metal armour are the smith's work.
/obj/item/proc/takes_gem()
	return FALSE

/obj/item/clothing/takes_gem()
	return !(item_flags & ITEM_SMELTABLE)

/obj/item/clothing/head/crown/takes_gem()
	return TRUE

/obj/item/trinket/takes_gem()
	return TRUE

/obj/item/unglazed/takes_gem()
	return TRUE

/obj/item/codex/takes_gem()
	return TRUE

/obj/item/scepter/takes_gem()
	return TRUE

/obj/item/music_box/takes_gem()
	return TRUE

/obj/item/lute/takes_gem()
	return TRUE

/obj/item/reagent_containers/glass/jug/takes_gem()
	return TRUE

/obj/item/reagent_containers/glass/cup/takes_gem()
	return TRUE

/obj/item/reagent_containers/glass/flask/takes_gem()
	return TRUE

/// The worth of the gem set in it.
/obj/item/proc/gem_value()
	if(!ispath(gem_set, /obj/item/stack/sheet/mineral/gem))
		return 0
	var/obj/item/stack/sheet/mineral/gem/stone = gem_set
	return initial(stone.setting_value) * max(gem_grade, 1)

/// The picture of the stone that lies over the thing it is set in.
/obj/item/proc/gem_look()
	return "set_gem"

/obj/item/trinket/ring/gem_look()
	return "ring_gem"

/obj/item/trinket/amulet/gem_look()
	return "amulet_gem"

/obj/item/update_overlays()
	. = ..()
	if(!gem_set)
		return
	var/static/list/colours = list(
		/obj/item/stack/sheet/mineral/gem/diamond = "#dff2f6",
		/obj/item/stack/sheet/mineral/gem/sapphire = "#4f78e0",
		/obj/item/stack/sheet/mineral/gem/ruby = "#d8404c",
		/obj/item/stack/sheet/mineral/gem/glowgem = "#58d8d8")
	var/mutable_appearance/stone = mutable_appearance('dwarfs/icons/items/crafts.dmi', gem_look())
	stone.appearance_flags = RESET_COLOR
	stone.color = colours[gem_set]
	. += stone

/obj/structure/gemcutter
	/// The kind of cut gem that lies ready to be set, or null.
	var/loaded_gem

/obj/structure/gemcutter/examine(mob/user)
	. = ..()
	if(loaded_gem)
		var/obj/item/stone = loaded_gem
		. += "<br>[span_notice("\A [initial(stone.name)] lies ready. Use a finished thing on [src] to set it, or an empty hand to take it out.")]"
	else
		. += "<br>[span_notice("Use a rough gem on it to cut it, or a cut gem to set it in something.")]"

/obj/structure/gemcutter/world_save_loaded()
	. = ..()
	busy = FALSE
	icon_state = "gemcutter"

/obj/structure/gemcutter/attack_hand(mob/user)
	if(!loaded_gem || busy)
		return ..()
	var/obj/item/stone = new loaded_gem(get_turf(src))
	loaded_gem = null
	hand_over(stone, user)
	to_chat(user, span_notice("You take [stone] out of [src]."))

/// Lays one cut gem G ready.
/obj/structure/gemcutter/proc/load_gem(obj/item/stack/sheet/mineral/gem/G, mob/user)
	if(loaded_gem || busy)
		to_chat(user, span_warning((busy ? "Currently busy." : "A gem lies ready in [src] already.")))
		return FALSE
	var/kind = G.type
	var/gem_name = G.name
	if(!G.use(1))
		return FALSE
	loaded_gem = kind
	to_chat(user, span_notice("You lay [gem_name] ready. Now use the thing it goes into on [src]."))
	return TRUE

/// user sets the gem that lies ready into I. Returns TRUE when it is done.
/obj/structure/gemcutter/proc/set_gem(obj/item/I, mob/user)
	if(!loaded_gem)
		to_chat(user, span_warning("Put a cut gem into [src] first."))
		return FALSE
	if(I.gem_set)
		to_chat(user, span_warning("A gem is set in [I] already."))
		return FALSE
	if(busy)
		to_chat(user, span_warning("Currently busy."))
		return FALSE
	busy = TRUE
	icon_state = "gemcutter_on"
	to_chat(user, span_notice("You start setting the gem into [I]."))
	user.limb_work_as("tinker")
	. = do_after(user, GEM_SET_TIME * user.get_skill_modifier(/datum/skill/gem_setting, SKILL_SPEED_MODIFIER), src)
	if(QDELETED(src))
		return FALSE
	busy = FALSE
	icon_state = "gemcutter"
	if(!. || QDELETED(user) || QDELETED(I) || !user.is_holding(I) || !loaded_gem || I.gem_set)
		return FALSE
	var/obj/item/stone = loaded_gem
	I.gem_set = loaded_gem
	loaded_gem = null
	I.gem_grade = roll_item_quality(user, /datum/skill/gem_setting, I)
	I.update_appearance()
	user.adjust_experience(/datum/skill/gem_setting, 15 * I.gem_grade)
	GLOB.fortress.satisfy_need(user, NEED_CRAFT)
	GLOB.fortress.add_created_wealth(I.gem_value())
	GLOB.fortress.count_bench_job(/datum/bench_job/set_gem)
	to_chat(user, span_notice("You set \a [initial(stone.name)] into [I]."))

/datum/bench_job/set_gem
	label = "Set: a gem in finished goods"

#undef GEM_SET_TIME

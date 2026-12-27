/datum/reagent/tannin
	name = "tannin"
	color = "#571d06"

/datum/reagent/tannin/expose_obj(obj/exposed_obj, reac_volume)
	. = ..()
	if(istype(exposed_obj, /obj/item/stack/sheet/dryhide))
		var/obj/item/stack/sheet/dryhide/D = exposed_obj
		var/mob/user = ismob(exposed_obj.loc) ? exposed_obj.loc : null
		var/turf/drop = get_turf(holder?.my_atom) || get_turf(D)
		var/drop_storey = holder?.my_atom ? storey_of(holder.my_atom) : storey_of(D)
		if(drop)
			var/obj/item/stack/sheet/leather/L = new(drop, D.leather_amount || 1)
			if(drop_storey)
				L.set_storey(drop_storey)
		qdel(D)
		holder?.remove_reagent(type, rand(3, 12))
		if(user)
			user.adjust_experience(/datum/skill/skinning, rand(2, 8))
	else if(istype(exposed_obj, /obj/item/stack/sheet/planks))
		if(ispath(exposed_obj.materials, /datum/material/wood/treated))
			return
		var/used_per_item = 4
		var/obj/item/stack/S = exposed_obj
		var/amount_possible = min(round(volume / used_per_item), S.amount)
		if(amount_possible <= 0)
			return
		var/mob/user = ismob(exposed_obj.loc) ? exposed_obj.loc : null
		var/turf/drop = get_turf(holder?.my_atom) || get_turf(S)
		var/drop_storey = holder?.my_atom ? storey_of(holder.my_atom) : storey_of(S)
		if(S.use(amount_possible))
			holder?.remove_reagent(type, amount_possible * used_per_item)
			if(drop)
				var/obj/item/stack/sheet/planks/P = new(drop, amount_possible)
				if(drop_storey)
					P.set_storey(drop_storey)
				P.apply_material(/datum/material/wood/treated)
			if(user)
				user.adjust_experience(/datum/skill/logging, rand(1, 2) * amount_possible)

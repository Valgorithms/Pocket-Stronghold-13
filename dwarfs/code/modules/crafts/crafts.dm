// What the crafts of this folder share: the kinds of work that can be ordered, and what the makers put into a thing.
//
// Dwarf Fortress names behind it: docs/porting/df-crafts.md. Art: tools/sprites/create_craft_things.py.

/// Work on things that exist already. A workshop order can ask for it like for a thing to be made.
/datum/bench_job
	/// Its name among the workshop orders.
	var/label

/// TRUE for what a workshop order may ask for.
/proc/orderable_path(path)
	return ispath(path, /obj) || ispath(path, /datum/reagent) || ispath(path, /datum/bench_job)

/// Counts amount things done of a kind of work toward the workshop orders that ask for it.
/datum/fortress_state/proc/count_bench_job(job_path, amount = 1)
	for(var/id in orders)
		var/datum/job_order/order = orders[id]
		if(order.kind != JOB_ORDER_KIND_MAKE || order.state == JOB_ORDER_DONE || !ispath(order.make_path, /datum/bench_job) || !ispath(job_path, order.make_path))
			continue
		order.made += amount
		if(order.made < order.amount)
			return
		if(!order.claimant_name)
			order.claimant_name = "the fortress"
		complete_order(order)
		return

/obj/item
	/// What it is worth beyond what it is made of (fortress/wealth.dm).
	var/craft_value = 0

/// This was assembled at a workshop out of parts, which are deleted after it.
/obj/proc/crafted_out_of(list/parts, mob/user)
	return

/// Lines about the workmanship, for whoever looks at it.
/obj/proc/craft_notes()
	return list()

/obj/item/craft_notes()
	. = ..()
	if(gem_set)
		var/obj/item/stack/stone = gem_set
		. += "It is set with \a [engraving_quality(gem_grade)] cut [initial(stone.name)]."

/// Puts I in user's hands, or on user's storey at their feet.
/proc/hand_over(obj/item/I, mob/user)
	if(!user.put_in_hands(I) && storey_of(user))
		I.set_storey(storey_of(user))

/// Puts a new heap on the heaps of the same kind that lie with it.
/proc/heap_up(obj/item/stack/heap)
	for(var/obj/item/stack/other in heap.loc)
		if(other != heap && same_storey(other, heap) && heap.can_merge(other))
			heap.merge(other)
			if(QDELETED(heap))
				return other
	return heap

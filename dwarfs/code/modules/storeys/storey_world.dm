/*
 * Storeys and the rest of the world: who hears whom, what a shot can hit.
 *
 * - Speech and visible messages off the surface reach those on the same storey whom the
 *   storey's own open ground joins to the speaker (get_hearers_in_view -> storey_hearers).
 *   On the surface, things off it are invisible and so never in view.
 * - Shots take the storey of whoever fired them and hit only things on that storey; off the
 *   surface a turf in the way is the storey's rock or wall and stops the shot (projectile.dm).
 * - Hostile animals only attack what shares their storey (hostile.dm CanAttack).
 */

/// Hearers on storey within view_radius of center: hearing things whose storey is storey and
/// whom sight on that storey reaches (storey_seen_turfs, the rule view() follows on a z-level),
/// plus whatever they carry.
/proc/storey_hearers(view_radius, turf/center, storey)
	. = list()
	var/rx = view_radius
	var/ry = view_radius
	if(!isnum(view_radius))
		var/list/size = getviewsize(view_radius)
		rx = round(size[1] / 2)
		ry = round(size[2] / 2)
	var/list/seen = storey_seen_turfs(center, storey, rx, ry)
	for(var/atom/movable/movable in range(view_radius, center))
		var/list/recursive_contents = LAZYACCESS(movable.important_recursive_contents, RECURSIVE_CONTENTS_HEARING_SENSITIVE)
		if(!recursive_contents || !storey_shares(movable, storey))
			continue
		if(!seen[get_turf(movable)])
			continue
		. += recursive_contents
		SEND_SIGNAL(movable, COMSIG_ATOM_HEARER_IN_VIEW, .)

/// TRUE when shot P cannot hit target: target is on another storey, or P is off the surface and target is a turf.
/proc/storey_projectile_misses(obj/projectile/P, atom/target)
	if(isturf(target))
		return P.storey != 0
	if(!ismovable(target))
		return FALSE
	return !storey_shares(target, P.storey)

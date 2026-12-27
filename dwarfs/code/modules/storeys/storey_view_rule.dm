/*
 * BYOND's own sight rule, run on a storey.
 *
 * On a z-level map BYOND itself decides which tiles a player sees: sight spreads outward tile
 * by tile, walls stop it, and the walls and corners that close off a seen room are shown. A
 * storey shares its tile with every other storey, so BYOND cannot be asked; this is the same
 * rule worked on the storey's own rock and walls, so a tunnel or a hill looks as it did when
 * it was a level of its own. Checked against view() itself on random maps (BYOND 516.1690);
 * /datum/unit_test/storey_view_rule repeats that check on a small scale.
 *
 * The steps, as BYOND's author describes them:
 *  1. Rings of tiles ever further out (a square around the eye): a tile is "near" when a tile
 *     next to it on the ring inside it is near and lets sight through.
 *  2. Diamonds ever further out (tiles as many steps from the eye): a tile is seen when the
 *     tile a step closer, straight along x or y, is seen and lets sight through. A wall
 *     reached this way is seen; open ground is seen only when it is also near.
 *  3. A wall between two seen tiles, left and right or over and under, is seen.
 *  4. A wall in the corner of two seen walls, with seen open ground diagonally across, is seen.
 */

#define STOREY_RULE_INDEX(x, y) (((x) - 1) * h + (y))

/// Which tiles of a w by h grid someone at (cx, cy) sees. opaque is a flat list with a true
/// value where a tile stops sight, indexed (x - 1) * h + y with x and y counted from 1.
/// Returns a flat list of the same shape: non-zero where the tile is seen.
/proc/storey_view_rule(list/opaque, w, h, cx, cy)
	var/static/list/topo_cache = alist()
	var/topo_key = "[w],[h],[cx],[cy]"
	var/list/topo = topo_cache[topo_key]
	var/n = w * h
	var/list/xs
	var/list/ys
	var/list/rings
	var/list/diamonds
	if(topo)
		xs = topo[1]
		ys = topo[2]
		rings = topo[3]
		diamonds = topo[4]
	else
		xs = new /list(n)
		ys = new /list(n)
		rings = list()    // rings[r]: tiles r away from the eye, counting diagonals as one step
		diamonds = list() // diamonds[m]: tiles m straight steps away from the eye
		for(var/x in 1 to w)
			var/col = (x - 1) * h
			for(var/y in 1 to h)
				var/i = col + y
				xs[i] = x
				ys[i] = y
				var/ax = abs(x - cx)
				var/ay = abs(y - cy)
				var/r = max(ax, ay)
				if(!r)
					continue
				while(length(rings) < r)
					rings += list(list())
				var/list/ring = rings[r]
				ring += i
				var/m = ax + ay
				while(length(diamonds) < m)
					diamonds += list(list())
				var/list/diamond = diamonds[m]
				diamond += i
		topo_cache[topo_key] = list(xs, ys, rings, diamonds)

	var/list/vis = new /list(n)
	var/list/near = new /list(n)
	for(var/i in 1 to n)
		vis[i] = 0
		near[i] = 0

	// 1. Near: the eye's own value stays 0, so every tile beside it is near.
	for(var/d in 0 to length(rings) - 1)
		for(var/i in rings[d + 1])
			var/x = xs[i]
			var/y = ys[i]
			var/hit = FALSE
			var/x_min = x > 1 ? x - 1 : 1
			var/x_max = x < w ? x + 1 : w
			var/y_min = y > 1 ? y - 1 : 1
			var/y_max = y < h ? y + 1 : h
			for(var/nx in x_min to x_max)
				var/ncol = (nx - 1) * h
				for(var/ny in y_min to y_max)
					var/ni = ncol + ny
					if(ni != i && near[ni] == d)
						hit = TRUE
						break
				if(hit)
					break
			if(hit)
				near[i] = opaque[i] ? -1 : d + 1

	// 2. Seen along straight steps.
	for(var/d in 0 to length(diamonds) - 1)
		for(var/i in diamonds[d + 1])
			var/x = xs[i]
			var/y = ys[i]
			if(!((x > 1 && vis[i - h] == d) || (x < w && vis[i + h] == d) || (y > 1 && vis[i - 1] == d) || (y < h && vis[i + 1] == d)))
				continue
			if(opaque[i])
				vis[i] = -1
			else if(near[i])
				vis[i] = d + 1
	vis[STOREY_RULE_INDEX(cx, cy)] = 1

	// 3. Walls between two seen tiles.
	var/list/found = list()
	for(var/i in 1 to n)
		if(!opaque[i] || vis[i])
			continue
		var/x = xs[i]
		var/y = ys[i]
		if(x > 1 && x < w && vis[i - h] && vis[i + h])
			found += i
		else if(y > 1 && y < h && vis[i - 1] && vis[i + 1])
			found += i
	for(var/i in found)
		vis[i] = -1

	// 4. Corners, judged with the walls of step 3 already seen.
	found = list()
	for(var/i in 1 to n)
		if(!opaque[i] || vis[i])
			continue
		var/x = xs[i]
		var/y = ys[i]
		var/left_ok = x > 1 && vis[i - h] && opaque[i - h]
		var/right_ok = x < w && vis[i + h] && opaque[i + h]
		var/down_ok = y > 1 && vis[i - 1] && opaque[i - 1]
		var/up_ok = y < h && vis[i + 1] && opaque[i + 1]
		if((left_ok && down_ok && vis[i - h - 1] && !opaque[i - h - 1]) || \
			(left_ok && up_ok && vis[i - h + 1] && !opaque[i - h + 1]) || \
			(right_ok && down_ok && vis[i + h - 1] && !opaque[i + h - 1]) || \
			(right_ok && up_ok && vis[i + h + 1] && !opaque[i + h + 1]))
			found += i
	for(var/i in found)
		vis[i] = -1
	return vis

#undef STOREY_RULE_INDEX

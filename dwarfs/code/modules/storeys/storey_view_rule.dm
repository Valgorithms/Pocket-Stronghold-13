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
	var/n = w * h
	var/list/vis = new /list(n)
	var/list/near = new /list(n)
	var/list/xs = new /list(n)
	var/list/ys = new /list(n)
	var/list/rings = list()    // rings[r]: tiles r away from the eye, counting diagonals as one step
	var/list/diamonds = list() // diamonds[m]: tiles m straight steps away from the eye
	for(var/x in 1 to w)
		for(var/y in 1 to h)
			var/i = STOREY_RULE_INDEX(x, y)
			vis[i] = 0
			near[i] = 0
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

	// 1. Near: the eye's own value stays 0, so every tile beside it is near.
	for(var/d in 0 to length(rings) - 1)
		for(var/i in rings[d + 1])
			var/x = xs[i]
			var/y = ys[i]
			var/hit = FALSE
			for(var/nx in max(1, x - 1) to min(w, x + 1))
				for(var/ny in max(1, y - 1) to min(h, y + 1))
					if(near[STOREY_RULE_INDEX(nx, ny)] == d && (nx != x || ny != y))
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
		var/corner = FALSE
		for(var/nx in list(x - 1, x + 1))
			if(nx < 1 || nx > w)
				continue
			for(var/ny in list(y - 1, y + 1))
				if(ny < 1 || ny > h)
					continue
				var/across = STOREY_RULE_INDEX(nx, ny)
				var/beside = STOREY_RULE_INDEX(nx, y)
				var/over = STOREY_RULE_INDEX(x, ny)
				if(vis[across] && !opaque[across] && vis[beside] && opaque[beside] && vis[over] && opaque[over])
					corner = TRUE
					break
			if(corner)
				break
		if(corner)
			found += i
	for(var/i in found)
		vis[i] = -1
	return vis

#undef STOREY_RULE_INDEX

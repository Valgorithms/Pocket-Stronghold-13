---
name: ps13-storey-code
description: Write or review Pocket Stronghold 13 code that runs on the storey map - the storey helpers to use instead of turf checks, making things on a storey, generation-time pieces, the storey files, and how to test. Use when code moves, places, finds, sees or hits things on the df_storeys map.
---

# Code on the storey map

The storey map (`_maps/df_storeys.json`, the default) keeps every level on one
z: a tile is (x, y, z, storey). Code in `dwarfs/code/modules/storeys/` is split
by concern: core, movement, pieces, sight, rock, build, surface, world.

## Use the storey helpers

| Instead of | Use |
| --- | --- |
| a thing's turf alone | `storey_of(thing)` (held things take the holder's) |
| checking a turf is open | `storey_walkable`, `T.is_blocked_turf(storey = s)` |
| the turf's floor | `storey_floor_at` |
| `locate(type) in T` | `storey_locate(type, T, who)` / `storey_locate_at(type, T, storey)` |
| `!T.density` for fling/escape/spawn | `storey_walkable(T, s)` / `!T.is_blocked_turf(TRUE, storey = s)` |
| `range()`, `orange()`, `view()`, `oview()`, `viewers()` | filter each hit with `same_storey()` or `within_reach()` |
| two things on the same turf | `get_turf(A) == get_turf(B) && same_storey(A, B)` (`same_storey` compares storeys only) |
| writing or reading a thing's `opacity` | `set_opacity()`; off the surface it is kept in `storey_opaque`, so read `opacity || storey_opaque` |

Never fall back to another storey when a same-storey lookup misses (for example,
no `. ||= A` in actuator searches), and filter `dwarf_ai_path`, haul orders and
depot lookups by `same_storey()` / matching `pile.storey`.

## Making things and yields

- Make things off the surface with `storey_new(type, T, storey)` or
  `set_storey()`. Things made in play join the storey of the thing that made them
  (`storey_made_by` walks the calling procs, then `usr`) when that maker is on or
  next to the tile. Anything else, such as spawns with no maker, multi-tile
  structures (e.g. brewery halves) and depot/tribute/craft drops, needs
  `storey_new` or `set_storey`.
- Atoms made during map generation initialize later without their creation
  arguments: set `storey` directly when `INITIALIZED_1` is not set yet, and
  never read the piece index while generating.
- Cave-ins and rock fills must skip `/obj/structure/storey/stairs` and
  `/obj/structure/storey/ladder`, exclude `storey_open_below()` from escape
  lists, and set `P.floor = FALSE` before `qdel(P)` so `Destroy()` does not
  trigger `storey_fall_all()` and drop survivors across storeys.
- After every `do_after()` or `use_tool()`, revalidate `QDELETED()`,
  `Adjacent()`, `storey_of()`, walls, stairs, fluid and target state before
  changing storeys or deleting/spawning pieces.
- Pieces are `/obj/structure/storey/*`.

## Testing

Add a `/datum/unit_test` that places things on two storeys of one turf and
checks they do not meet (see `code/modules/unit_tests/storeys.dm`). Build the storey maps with
`tools/build/build storeys` and run `ps13-pr-preflight`.

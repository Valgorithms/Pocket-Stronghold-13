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
| `locate(type) in T` | `storey_locate_at` |
| two things on the same turf | `get_turf(A) == get_turf(B) && same_storey(A, B)` (`same_storey` compares storeys only) |
| writing or reading a thing's `opacity` | `set_opacity()`; off the surface it is kept in `storey_opaque`, so read `opacity || storey_opaque` |

## Making things

- Make things off the surface with `storey_new(type, T, storey)` or
  `set_storey()`. Things made in play join the storey of the thing that made them
  (`storey_made_by` walks the calling procs, then `usr`) when that maker is on or
  next to the tile. Anything else, such as spawns with no maker, needs `storey_new`.
- Atoms made during map generation initialize later without their creation
  arguments: set `storey` directly when `INITIALIZED_1` is not set yet, and
  never read the piece index while generating.
- Pieces are `/obj/structure/storey/*`.

## Testing

Add a `/datum/unit_test` that places things on two storeys of one turf and
checks they do not meet (see `code/modules/unit_tests/storeys.dm`). Build the storey maps with
`tools/build/build storeys` and run `ps13-pr-preflight`.

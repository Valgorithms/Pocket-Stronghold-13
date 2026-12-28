// Storeys: several floors of one tile on a single z-level (dwarfs/code/modules/storeys/).
// Storey 0 is the turf itself (the surface); 1, 2, ... are over it, and rock storeys
// -1, -2, ... are under it, where undug rock is no object at all.

/// Highest storey over the surface.
#define STOREY_TOP 8
/// Deepest rock storey.
#define STOREY_BOTTOM -32

/// TRUE when storey is a storey that exists (STOREY_BOTTOM to STOREY_TOP).
#define STOREY_VALID(storey) (isnum(storey) && (storey) == round(storey) && (storey) >= STOREY_BOTTOM && (storey) <= STOREY_TOP)
/// TRUE when storey is a rock storey, under the surface.
#define STOREY_IS_ROCK(storey) ((storey) < 0)

/// The storey a movable is on (0 for anything else).
#define STOREY_OF(thing) (ismovable(thing) ? thing:storey : 0)

/// Index of x, y in a row-by-row list of the world's cells.
#define MAPGEN_INDEX_OF(x, y) (((y) - 1) * world.maxx + (x))

/// The ground that shows through an opening. No open space is drawn on a storey map, so its planes are free.
#define STOREY_BELOW_GROUND_PLANE TRANSPARENT_FLOOR_PLANE
/// Large things that stand on that ground.
#define STOREY_BELOW_THING_PLANE OPENSPACE_PLANE

/// Index key of a storey in a turf's storey_pieces list.
#define STOREY_KEY(storey) "[storey]"

/// From /atom/movable/proc/set_storey(): (old_storey, new_storey)
#define COMSIG_MOVABLE_STOREY_CHANGED "movable_storey_changed"

/// Invisibility of things off the surface: over SEE_INVISIBLE_LIVING, under observers.
#define STOREY_INVISIBILITY 30

/// Side length of a lazy storey materialization chunk (power of 2 for bitshift indexing).
#define STOREY_CHUNK_SIZE 16
#define STOREY_CHUNK_SHIFT 4

/// Ensures the chunk containing T on storey s is materialized when lazy storey generation is active.
#define STOREY_ENSURE(T, s) if(GLOB.storey_lazy_pending && (s) && (T)) { storey_lazy_ensure(T, s); }

/// Darkness of a storey tile with no light at all.
#define STOREY_DARK_ALPHA 255
/// How long the storey one climbed from stays under the floors that fade in over it, a little longer than they take.
#define STOREY_CLIMB_FADE (0.6 SECONDS)

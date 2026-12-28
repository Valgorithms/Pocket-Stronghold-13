// How worn a piece of cloth or leather clothing is (dwarfs/code/modules/tailoring/clothes_wear.dm).

#define CLOTHES_NEW 0
#define CLOTHES_WORN 1
#define CLOTHES_THREADBARE 2
#define CLOTHES_TATTERED 3
#define CLOTHES_RAGS 4

/// Wear, out of 100, at which each stage begins.
#define CLOTHES_WORN_AT 25
#define CLOTHES_THREADBARE_AT 50
#define CLOTHES_TATTERED_AT 75
#define CLOTHES_RAGS_AT 100
/// Wear at which the fortress wants a new piece made.
#define CLOTHES_REPLACE_AT 65

/// Minutes of play between looks at what everybody wears.
#define CLOTHES_CHECK_MINUTES 5
/// Minutes of play that a plain garment lasts in an ordinary life: four years.
#define CLOTHES_LIFE_MINUTES (4 * CARAVAN_YEAR_MINUTES)

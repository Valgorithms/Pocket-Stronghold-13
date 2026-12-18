// Dwarf Fortress specs: personality needs and focus.
// See docs/porting/df-needs-focus.md and dwarfs/code/modules/fortress/needs.dm.

/// A need's value when it is fully satisfied.
#define NEED_VALUE_MAX 400
/// Weight tiers a personality facet assigns to a need (DF: "proposed weights").
#define NEED_WEIGHT_1 1
#define NEED_WEIGHT_2 2
#define NEED_WEIGHT_5 5
#define NEED_WEIGHT_10 10

/// Focus ratios, as DF's percentage of met over unmet need value.
#define FOCUS_NEUTRAL 100
#define FOCUS_VERY_FOCUSED 140
#define FOCUS_QUITE_FOCUSED 120
#define FOCUS_FOCUSED 101
#define FOCUS_DISTRACTED 61

/// Focus boosts or penalises effective skill by up to this fraction either way.
#define FOCUS_SKILL_SWING 0.5

/// Fortress minutes for a weight-1 need to fall from satisfied to the bottom.
/// DF: fulfil every ~2 years at weight 1, ~1 year at weight 2, ~6 months at 5,
/// ~3 months at 10. Scaled to the fortress year (CARAVAN_YEAR_MINUTES).
#define NEED_WEIGHT_1_DRAIN_MINUTES (CARAVAN_YEAR_MINUTES * 2)
#define NEED_DISTRACTED_THRESHOLD -1000
/// Minutes each SSfortress tick advances needs (30 seconds = 0.5 minutes,
/// matching caravan_minutes).
#define NEED_TICK_MINUTES 0.5

/// Need identifiers.
#define NEED_PRAY "pray"
#define NEED_SOCIAL "social"
#define NEED_DRINK "drink"
#define NEED_CRAFT "craft"
#define NEED_LEARN "learn"
#define NEED_MARTIAL "martial"
#define NEED_EAT_WELL "eat_well"
#define NEED_CREATE "create"
#define NEED_TAKE_IT_EASY "take_it_easy"


// Skill levels
#define SKILL_LEVEL_NONE 1
#define SKILL_LEVEL_NOVICE 2
#define SKILL_LEVEL_ADEQUATE 3
#define SKILL_LEVEL_COMPETENT 4
#define SKILL_LEVEL_PROFICIENT 5
#define SKILL_LEVEL_ADEPT 6
#define SKILL_LEVEL_EXPERT 7
#define SKILL_LEVEL_ACCOMPLISHED 8
#define SKILL_LEVEL_MASTER 9
#define SKILL_LEVEL_GRANDMASTER 10
#define SKILL_LEVEL_LEGEND 11

// Level experience requirements
#define SKILL_EXP_NONE 0
#define SKILL_EXP_NOVICE 100
#define SKILL_EXP_ADEQUATE 250
#define SKILL_EXP_COMPETENT 500
#define SKILL_EXP_PROFICIENT 800
#define SKILL_EXP_ADEPT 1200
#define SKILL_EXP_EXPERT 1700
#define SKILL_EXP_ACCOMPLISHED 2300
#define SKILL_EXP_MASTER 3000
#define SKILL_EXP_GRANDMASTER 3800
#define SKILL_EXP_LEGEND 5000

//Allows us to get EXP from level, or level from EXP
#define SKILL_EXP_LIST list(SKILL_EXP_NONE, SKILL_EXP_NOVICE, SKILL_EXP_ADEQUATE, SKILL_EXP_COMPETENT, SKILL_EXP_PROFICIENT, SKILL_EXP_ADEPT, SKILL_EXP_EXPERT, SKILL_EXP_ACCOMPLISHED, SKILL_EXP_MASTER, SKILL_EXP_GRANDMASTER, SKILL_EXP_LEGEND)

//Skill modifier types
#define SKILL_SPEED_MODIFIER "skill_speed_modifier"//ideally added/subtracted in speed calculations to make you do stuff faster
#define SKILL_PROBS_MODIFIER "skill_probability_modifier"//ideally added/subtracted where beneficial in prob(x) calls
#define SKILL_PROBS2_MODIFIER "skill_probability2_modifier"//ideally added/subtracted where beneficial in prob(x) calls
#define SKILL_RANDS_MODIFIER "skill_randomness_modifier"//ideally added/subtracted where beneficial in rand(x,y) calls
#define SKILL_SMITHING_MODIFIER "skill_smithing_modifier"//for smithing minigame
#define SKILL_AMOUNT_MIN_MODIFIER "skill_amount_min_modifier"
#define SKILL_AMOUNT_MAX_MODIFIER "skill_amount_max_modifier"
//Combat related modifiers
#define SKILL_PARRY_MODIFIER "skill_parry_modifier"//passive dodge/parry chance on weapon skills
#define SKILL_MISS_MODIFIER "skill_miss_modifier"//passive misses in combat; the higher the level the lesser the miss chance
#define SKILL_DAMAGE_MODIFIER "skill_damage_modifier"
#define SKILL_PENETRATION_MODIFIER "skill_penetration_modifier"

//number defines
#define CLEAN_SKILL_BEAUTY_ADJUSTMENT	-15//It's a denominator so no 0. Higher number = less cleaning xp per cleanable. Negative value means cleanables with negative beauty give xp.
#define CLEAN_SKILL_GENERIC_WASH_XP	1.5//Value. Higher number = more XP when cleaning non-cleanables (walls/floors/lips)

// Skill rust (skill_rust.dm), after Dwarf Fortress's SKILL_RATE token.
#define SKILL_RUST_UNUSED_CAP 8
#define SKILL_RUST_RUST_CAP 16
#define SKILL_RUST_DEMOTION_CAP 16
#define SKILL_RUST_MAX_LAYERS 6
/// A Dwarf Fortress year has 336 days, and the fortress calendar is CARAVAN_YEAR_MINUTES long.
#define SKILL_RUST_DAYS_PER_YEAR 336

// Status-penalty thresholds (item_quality.dm), after DF's Skill penalties table.
#define SKILL_PENALTY_DROWSY_THRESHOLD 100
#define SKILL_PENALTY_STAMINA_TIRED_RATIO 0.2
#define SKILL_PENALTY_STAMINA_OVEREXERTED_RATIO 0.4
#define SKILL_PENALTY_STAMINA_EXHAUSTED_RATIO 0.7
#define SKILL_PENALTY_HALF 0.5
#define SKILL_PENALTY_QUARTER 0.25
#define SKILL_PENALTY_THREE_QUARTERS 0.75

// Item quality (item_quality.dm), after Dwarf Fortress's item quality points roll.
#define QUALITY_POINTS_BASE_RANGE 10
#define QUALITY_POINTS_PER_SKILL_LEVEL 5
#define QUALITY_GRADE_1_MAX_POINTS 21
#define QUALITY_GRADE_2_MAX_POINTS 29
#define QUALITY_GRADE_3_MAX_POINTS 34
#define QUALITY_GRADE_4_MAX_POINTS 44
#define QUALITY_GRADE_5_MAX_POINTS 54
#define QUALITY_MASTERWORK_POINTS 55
#define QUALITY_MASTERWORK_CHANCE 3
#define QUALITY_PREFERENCE_POINTS 10

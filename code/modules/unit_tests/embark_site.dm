/// fortress.json settings: refused when wrong, and the same seed and site
/// always give the same land while different ones give different land.
/datum/unit_test/embark_site

/datum/unit_test/embark_site/Run()
	var/datum/embark_site/site = new
	TEST_ASSERT_EQUAL(site.load(list("seed" = 0)), "seed must be a whole number from 1 to 999999", "seed 0 refused")
	site = new
	TEST_ASSERT_EQUAL(site.load(list("trees" = 140)), "trees must be a number from 0 to 100", "trees out of range refused")
	site = new
	TEST_ASSERT_EQUAL(site.load(list("river" = "lava")), "river must be none, brook, river or major", "unknown river refused")
	site = new
	TEST_ASSERT_EQUAL(site.load(list("save_root" = "../etc")), "save_root must be a relative folder of letters, digits, -, _ and /", "save_root may not climb out")
	site = new
	TEST_ASSERT_EQUAL(site.load(list("roster" = list("Some Key"))), "roster entries must be ckeys", "roster takes ckeys")
	site = new
	TEST_ASSERT(isnull(site.load(list("seed" = 4242, "relief" = 80, "trees" = 100, "river" = "major", "lakes" = FALSE, "savagery" = 100, "save_root" = "fortresses/a", "roster" = list("somekey")))), "a good file loads")
	TEST_ASSERT_EQUAL(site.wildlife_cap(150), 225, "full savagery raises the wildlife cap")

	var/datum/mapgen_column/first = column_for(4242, site)
	var/datum/mapgen_column/again = column_for(4242, site)
	TEST_ASSERT(first.relief ~= again.relief, "the same seed and site give the same relief")
	TEST_ASSERT(first.water ~= again.water, "the same seed and site give the same water")
	var/datum/mapgen_column/other_seed = column_for(4243, site)
	TEST_ASSERT(!(first.relief ~= other_seed.relief), "another seed gives other land")

	var/datum/embark_site/bare = new
	bare.load(list("trees" = 0, "river" = "none", "lakes" = FALSE))
	var/datum/mapgen_column/dry = column_for(4242, bare)
	for(var/w in dry.water)
		TEST_ASSERT(!w, "no rivers or lakes when the site has none")
	var/thick = 0
	var/thin = 0
	for(var/i in 1 to first.cells)
		thick += first.forest[i]
		thin += dry.forest[i]
	TEST_ASSERT(thick > thin, "a thickly wooded site has more forest than a bare one")

/datum/unit_test/embark_site/proc/column_for(seed, datum/embark_site/site)
	rand_seed(seed)
	return new /datum/mapgen_column(seed, site)

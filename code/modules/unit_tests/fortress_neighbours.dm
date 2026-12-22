/// The neighbours: the world lists hostile sites in raid range nearest first, the
/// slot's site file takes them, and nearer neighbours send bigger raids.
/datum/unit_test/fortress_neighbours

/datum/unit_test/fortress_neighbours/Run()
	var/datum/world_params/params = new
	params.set_size(33)
	var/datum/fortress_world/made
	for(var/seed in 4242 to 4249)
		var/datum/fortress_world/candidate = new
		if(!candidate.generate(params, seed))
			made = candidate
			break
	TEST_ASSERT(made, "a world is made")
	var/list/enemy
	for(var/list/site in made.sites)
		if(made.is_enemy_site(site))
			enemy = site
			break
	TEST_ASSERT(enemy, "the world has a hostile site")
	var/ex = (enemy["tile"] - 1) % made.width + 1
	var/ey = round((enemy["tile"] - 1) / made.width) + 1
	var/list/near = made.hostile_neighbours(ex, ey)
	TEST_ASSERT(length(near), "a hostile site is its own neighbour")
	TEST_ASSERT_EQUAL(near[1]["distance"], 0, "the nearest neighbour comes first")
	for(var/i in 2 to length(near))
		TEST_ASSERT(near[i]["distance"] >= near[i - 1]["distance"], "neighbours are sorted by distance")
	TEST_ASSERT(isnull(neighbours_check(near)), "the neighbours list is valid")
	var/datum/embark_site/site = new
	TEST_ASSERT(isnull(site.load(list("seed" = 9, "neighbours" = near))), "the slot's site file takes the neighbours")
	var/datum/embark_site/bad = new
	TEST_ASSERT(bad.load(list("neighbours" = list(list("name" = "X")))), "a neighbour without race and distance is refused")
	TEST_ASSERT_EQUAL(made.hostile_neighbours(ex, ey, 0, 1).len, 1, "the limit holds")

	TEST_ASSERT_EQUAL(fortress_neighbour_bonus(list("distance" = 3)), 2, "a neighbour within 4 regions sends two more")
	TEST_ASSERT_EQUAL(fortress_neighbour_bonus(list("distance" = 7)), 1, "within 8, one more")
	TEST_ASSERT_EQUAL(fortress_neighbour_bonus(list("distance" = 11)), 0, "farther, none")
	TEST_ASSERT_EQUAL(fortress_neighbour_from(list("name" = "Gorehold", "civ" = "The Hordes")), " from Gorehold of The Hordes", "raids say where they come from")

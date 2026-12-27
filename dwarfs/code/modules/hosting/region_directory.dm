// Pocket Stronghold 13's region directory subtype for BSM / shard_group status checks.
// Backed by core/core/modules/regions/region_directory.dm (/datum/region_directory).

/datum/region_directory/ps13

/datum/region_directory/ps13/kind_valid(kind)
	if(kind in list("PS13_LOBBY", "PS13_FORT", "PS13_ROUND"))
		return TRUE
	return ..()

/datum/region_directory/ps13/describe_game(list/answer)
	answer["map"] = SSmapping?.config?.map_name || "Loading..."

/datum/region_directory/ps13/proc/load_shard_region_file(path = "config/shard_region.json")
	if(!fexists(path))
		return FALSE
	var/raw = file2text(path)
	if(!istext(raw) || !length(raw))
		return FALSE
	var/list/data
	try
		data = json_decode(raw)
	catch
		core_hooks().log_core("ps13 regions: invalid JSON in [path]")
		return FALSE
	if(!islist(data) || !data["group"] || !data["region"] || !islist(data["regions"]))
		return FALSE
	return configure(data)

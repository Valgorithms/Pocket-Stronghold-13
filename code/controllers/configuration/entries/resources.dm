/datum/config_entry/keyed_list/external_rsc_urls
	key_mode = KEY_MODE_TEXT
	value_mode = VALUE_MODE_FLAG

/datum/config_entry/flag/asset_simple_preload

/datum/config_entry/string/asset_transport
/datum/config_entry/string/asset_transport/ValidateAndSet(str_val)
	return (lowertext(str_val) in list("simple", "webroot")) && ..(lowertext(str_val))

/datum/config_entry/string/asset_cdn_webroot
	protection = CONFIG_ENTRY_LOCKED

/datum/config_entry/string/asset_cdn_webroot/ValidateAndSet(str_var)
	if (!str_var || trim(str_var) == "")
		return FALSE
	if (str_var && str_var[length(str_var)] != "/")
		str_var += "/"
	return ..(str_var)

/datum/config_entry/string/asset_cdn_url
	protection = CONFIG_ENTRY_LOCKED
	default = null

/datum/config_entry/string/asset_cdn_url/ValidateAndSet(str_var)
	if (!str_var || trim(str_var) == "")
		return FALSE
	if (str_var && str_var[length(str_var)] != "/")
		str_var += "/"
	return ..(str_var)

/datum/config_entry/string/asset_cdn_base_url
	protection = CONFIG_ENTRY_LOCKED
	default = null

/datum/config_entry/string/asset_cdn_base_url/ValidateAndSet(str_var)
	if (!istext(str_var))
		return FALSE
	var/cleaned = trim(str_var)
	if (!length(cleaned))
		return FALSE
	var/lower = lowertext(cleaned)
	if (lower == "off" || lower == "disabled" || lower == "none")
		return ..("off")
	return ..(cleaned)

/datum/config_entry/string/asset_manifest_path
	protection = CONFIG_ENTRY_LOCKED
	default = null

/datum/config_entry/string/asset_manifest_path/ValidateAndSet(str_var)
	if (!istext(str_var))
		return FALSE
	var/cleaned = trim(str_var)
	if (!length(cleaned))
		return FALSE
	return ..(cleaned)

/datum/config_entry/number/asset_preload_policy
	default = -1
	min_val = -1
	max_val = 2

/datum/config_entry/string/asset_ui_mode
	default = null

/datum/config_entry/string/asset_ui_mode/ValidateAndSet(str_val)
	return (lowertext(str_val) in list("auto", "webroot", "browse_rsc")) && ..(lowertext(str_val))

/datum/config_entry/string/asset_stream_cdn_url
	protection = CONFIG_ENTRY_LOCKED
	default = null

/datum/config_entry/string/asset_stream_cdn_url/ValidateAndSet(str_var)
	if (!istext(str_var))
		return FALSE
	var/cleaned = trim(str_var)
	if (!length(cleaned))
		return FALSE
	var/lower = lowertext(cleaned)
	if (lower == "off" || lower == "disabled" || lower == "none")
		return ..("off")
	return ..(cleaned)

/datum/config_entry/string/asset_stream_manifest
	protection = CONFIG_ENTRY_LOCKED
	default = null

/datum/config_entry/string/asset_stream_manifest/ValidateAndSet(str_var)
	if (!istext(str_var))
		return FALSE
	var/cleaned = trim(str_var)
	if (!length(cleaned))
		return FALSE
	return ..(cleaned)

/datum/config_entry/number/asset_stream_preload_policy
	default = -1
	min_val = -1
	max_val = 2

/datum/config_entry/string/asset_stream_ui_mode
	default = "auto"

/datum/config_entry/string/asset_stream_ui_mode/ValidateAndSet(str_val)
	return (lowertext(str_val) in list("auto", "webroot", "browse_rsc")) && ..(lowertext(str_val))


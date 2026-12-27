#define PS13_DEFAULT_WIKI_URL "https://valgorithms.github.io/Pocket-Stronghold-13/wiki/"

/// Builds a safe Pocket Stronghold 13 mdBook wiki URL for an optional search query or allowlisted page.
/proc/ps13_wiki_url(query = "", page = "")
	var/wikiurl = CONFIG_GET(string/wikiurl)
	if(!istext(wikiurl) || !length(trim(wikiurl)))
		wikiurl = PS13_DEFAULT_WIKI_URL
	wikiurl = trim(wikiurl)
	if(copytext(wikiurl, -1) != "/")
		wikiurl += "/"
	var/static/list/allowed_pages = list(
		"getting-started/how-to-play.html",
		"fortress/storeys.html",
		"fortress/stockpiles.html",
		"fortress/work-details.html",
		"fortress/burrows-alerts.html",
		"fortress/titles-wealth.html",
		"dwarf/health.html",
		"defence/squads.html",
		"defence/threats.html",
		"trade/caravans.html",
	)
	if(istext(page) && (page in allowed_pages))
		return "[wikiurl][page]"
	if(istext(query) && length(trim(query)))
		return "[wikiurl]?search=[url_encode(trim(query))]"
	return wikiurl

//Please use mob or src (not usr) in these procs. This way they can be called in the same fashion as procs.
/client/verb/wiki(query as text|null)
	set name = "wiki"
	set desc = "Type what you want to know about, or leave blank to open the Pocket Stronghold 13 wiki."
	set category = "OOC"
	var/output = ps13_wiki_url(query)
	if(output)
		src << link(output)
	else
		to_chat(src, span_danger("The wiki URL is not set in the server configuration."))
	return

#undef PS13_DEFAULT_WIKI_URL

/client/verb/forum()
	set name = "forum"
	set desc = "Visit the forum."
	set category = null
	var/forumurl = CONFIG_GET(string/forumurl)
	if(forumurl)
		if(tgui_alert(src, "This will open the forum in your browser. Are you sure?",, list("Yes","No"))!="Yes")
			return
		src << link(forumurl)
	else
		to_chat(src, span_danger("The forum URL is not set in the server configuration."))
	return

/client/verb/rules()
	set name = "rules"
	set desc = "Show Server Rules."
	set category = null
	var/rulesurl = CONFIG_GET(string/rulesurl)
	if(rulesurl)
		if(tgui_alert(src, "This will open the rules in your browser. Are you sure?",, list("Yes","No"))!="Yes")
			return
		src << link(rulesurl)
	else
		to_chat(src, span_danger("The rules URL is not set in the server configuration."))
	return

/client/verb/github()
	set name = "github"
	set desc = "Visit Github"
	set category = null
	var/githuburl = CONFIG_GET(string/githuburl)
	if(githuburl)
		if(tgui_alert(src, "This will open the Github repository in your browser. Are you sure?",, list("Yes","No"))!="Yes")
			return
		src << link(githuburl)
	else
		to_chat(src, span_danger("The Github URL is not set in the server configuration."))
	return

/client/verb/reportissue()
	set name = "report-issue"
	set desc = "Report an issue"
	set category = null
	var/githuburl = CONFIG_GET(string/githuburl)
	if(githuburl)
		var/message = "This will open the Github issue reporter in your browser. Are you sure?"
		// We still use tgalert here because some people were concerned that if someone wanted to report that tgui wasn't working
		// then the report issue button being tgui-based would be problematic.
		if(tgalert(src, message, "Report Issue","Yes","No")!="Yes")
			return

		// Keep a static version of the template to avoid reading file
		var/static/issue_template = file2text(".github/ISSUE_TEMPLATE/bug_report.md")

		// Get a local copy of the template for modification
		var/local_template = issue_template

		// Remove comment header
		var/content_start = findtext(local_template, "<")
		if(content_start)
			local_template = copytext(local_template, content_start)

		// Insert round
		if(GLOB.round_id)
			local_template = replacetext(local_template, "## Round ID:\n", "## Round ID:\n[GLOB.round_id]")

		var/url_params = "Reporting client version: [byond_version].[byond_build]\n\n[local_template]"
		DIRECT_OUTPUT(src, link("[githuburl]/issues/new?body=[url_encode(url_params)]"))
	else
		to_chat(src, span_danger("The Github URL is not set in the server configuration."))
	return

/client/verb/changelog()
	set name = "📘 Changelog"
	set category = null
	var/datum/asset/simple/namespaced/changelog = get_asset_datum(/datum/asset/simple/namespaced/changelog)
	changelog.send(src)
	src << browse(changelog.get_htmlloader("changelog.html"), "window=changes;size=675x650")
	if(prefs.lastchangelog != GLOB.changelog_hash)
		prefs.lastchangelog = GLOB.changelog_hash
		prefs.save_preferences()
		winset(src, "infowindow.changelog", "font-style=;")

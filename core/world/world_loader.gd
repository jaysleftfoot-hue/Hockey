class_name WorldLoader
extends RefCounted
## Reads everything about the hockey world from a league pack's world folder: settings.json, countries.json and one file per
## league in world/leagues. Whatever a pack leaves out comes from the default pack. See README.md.

const FOLDER := "world"
const KINDS: Array[String] = ["farm", "top", "junior", "college", "school"]
const SETTING_LIMITS := {
	"youngest": [14, 17], "farm_age": [18, 23], "sign_age": [18, 25], "ice_time_matters": [0, 3], "free_agents_from_abroad": [0, 60], "history_years": [1, 30],
}
const LEAGUE_LIMITS := {"level": [25, 90], "games": [2, 120], "playoff_teams": [0, 16], "best_of": [1, 9], "imports": [0, 1]}
const TEAM_SIZE_LIMITS := {"F": [12, 20], "D": [6, 12], "G": [1, 4]}

## Explains why read() returned nothing.
var error := ""


## The plan for a pack: { settings, countries, leagues }, with a farm team for each of the `main_teams`. Empty on failure.
func read(pack: String, main_teams: Array[Team]) -> Dictionary:
	error = ""
	var usual := LeagueLoader.DEFAULT_PACK.path_join(FOLDER)
	var own := pack.path_join(FOLDER)
	var settings := _merged(usual, own, "settings.json")
	var countries := _merged(usual, own, "countries.json")
	if error != "":
		return {}
	settings["enabled"] = settings.get("enabled", true)
	error = _settings_problem(settings)
	if error == "":
		error = _countries_problem(countries)
	if error != "":
		return {}
	var table: Dictionary = countries["countries"]
	var files := {}
	if settings.get("default_leagues", true) or own == usual:
		_find_files(usual.path_join("leagues"), files)
	_find_files(own.path_join("leagues"), files)
	var leagues := {}
	var names := files.keys()
	names.sort()
	for id: String in names:
		var data := _read_json(files[id])
		if error != "":
			return {}
		if data.get("skip", false):
			continue
		error = _league_problem(data, table)
		if error != "":
			error = "%s: %s" % [files[id], error]
			return {}
		leagues[id] = data
	_give_out_farms(leagues, settings, main_teams)
	return {"settings": settings, "countries": table, "leagues": leagues}


static func _find_files(folder: String, files: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() == "json":
			files[file.get_basename()] = folder.path_join(file)


## The default file with the pack's own values on top. Countries are added one by one.
func _merged(usual: String, own: String, file: String) -> Dictionary:
	var data := _read_json(usual.path_join(file))
	if own == usual or error != "" or not FileAccess.file_exists(own.path_join(file)):
		return data
	var custom := _read_json(own.path_join(file))
	for key: String in custom:
		if key == "countries" and custom[key] is Dictionary:
			(data[key] as Dictionary).merge(custom[key], true)
		else:
			data[key] = custom[key]
	return data


func _read_json(path: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		error = "%s, line %d: %s" % [path, json.get_error_line() + 1, json.get_error_message()]
		return {}
	if not json.data is Dictionary:
		error = "%s should contain a JSON object." % path
		return {}
	return json.data


# --- Farm teams ---

## Every main league team needs one. Those named as a team's "parent" come first, then spare ones, then made-up ones.
static func _give_out_farms(leagues: Dictionary, settings: Dictionary, main_teams: Array[Team]) -> void:
	for id: String in leagues:
		if str(leagues[id]["kind"]) != "farm":
			continue
		var entries: Array = leagues[id]["teams"]
		var used: Array = []
		var cities := {}
		var without: Array[Team] = []
		for team in main_teams:
			cities[team.city] = true
		for team in main_teams:
			var match_found := false
			for entry: Dictionary in entries:
				if str(entry.get("parent", "")) == team.id and not entry in used:
					used.append(entry)
					match_found = true
					break
			if not match_found:
				without.append(team)
		for entry: Dictionary in entries:
			if without.is_empty():
				break
			if not entry in used and not cities.has(str(entry["city"])):
				entry["parent"] = without.pop_front().id
				used.append(entry)
		for i in without.size():
			used.append(_make_up_farm(without[i], i, used, settings))
		leagues[id]["teams"] = used
		# One farm league is enough. Others are ordinary leagues without a parent.
		return


static func _make_up_farm(team: Team, index: int, others: Array, settings: Dictionary) -> Dictionary:
	var names: Array = settings["farm_names"]
	var blurbs: Array = settings["farm_blurbs"]
	var code := team.city.to_upper().replace(" ", "").left(2) + "F"
	var number := 1
	while others.any(func(entry: Dictionary) -> bool: return str(entry["id"]) == code):
		number += 1
		code = team.city.to_upper().replace(" ", "").left(1) + "F%d" % number
	return {
		"parent": team.id, "id": code, "city": team.city, "name": str(names[index % names.size()]),
		"primary": team.secondary.to_html(false), "secondary": team.primary.to_html(false),
		"arena": "The Practice Rink", "about": str(blurbs[index % blurbs.size()]).replace("{parent}", team.name),
	}


# --- Checking ---

static func _settings_problem(settings: Dictionary) -> String:
	for key: String in SETTING_LIMITS:
		var problem := LeagueLoader.number_problem(settings, key, SETTING_LIMITS[key])
		if problem != "":
			return "world/settings.json: " + problem
	for key: String in ["enabled", "default_leagues"]:
		if not settings.get(key, true) is bool:
			return "world/settings.json: \"%s\" must be true or false." % key
	if not settings.get("team_size") is Dictionary:
		return "world/settings.json: \"team_size\" must say how many F, D and G a team has."
	for group: String in TEAM_SIZE_LIMITS:
		if not settings["team_size"].has(group):
			return "world/settings.json: \"team_size\" is missing %s." % group
		var problem := LeagueLoader.number_problem(settings["team_size"], group, TEAM_SIZE_LIMITS[group])
		if problem != "":
			return "world/settings.json, \"team_size\": " + problem
	for key: String in ["farm_names", "farm_blurbs"]:
		if not settings.get(key) is Array or (settings[key] as Array).is_empty():
			return "world/settings.json: \"%s\" must be a list with at least one entry." % key
	return ""


static func _countries_problem(data: Dictionary) -> String:
	if not data.get("countries") is Dictionary or (data["countries"] as Dictionary).is_empty():
		return "world/countries.json needs a \"countries\" set."
	var total := 0.0
	for code: String in data["countries"]:
		var where := "world/countries.json, %s: " % code
		if not data["countries"][code] is Dictionary:
			return where + "should be a set of named values."
		var country: Dictionary = data["countries"][code]
		var problem := LeagueLoader.number_problem(country, "share", [0, 1000000])
		if problem != "":
			return where + problem
		total += float(country.get("share", 0))
		var position: Variant = country.get("position")
		if not position is Array or position.size() != 2 or not position.all(func(value: Variant) -> bool: return value is float or value is int):
			return where + "\"position\" must be a latitude and a longitude, such as [58.9, 15.2]."
		var regions: Variant = country.get("regions", {})
		if not regions is Dictionary:
			return where + "\"regions\" must be a set of named regions."
		for part: Variant in regions.values() if not regions.is_empty() else [country]:
			if not part is Dictionary or not part.get("cities") is Array or part["cities"].is_empty():
				return where + "needs a \"cities\" list" + (" in every region." if not regions.is_empty() else ".")
	return "" if total > 0.0 else "world/countries.json: at least one country needs a \"share\" above 0."


static func _league_problem(data: Dictionary, table: Dictionary) -> String:
	if str(data.get("name", "")) == "":
		return "needs a \"name\"."
	if not str(data.get("kind", "")) in KINDS:
		return "\"kind\" must be one of %s." % ", ".join(KINDS)
	var countries: Variant = data.get("countries", [data.get("country", "")])
	if not countries is Array or countries.is_empty():
		return "\"countries\" must be a list of country codes."
	for code: Variant in countries:
		if not table.has(str(code)):
			return "the country \"%s\" isn't in countries.json." % code
	if not data.get("regions", []) is Array or not data.get("sponsors", []) is Array:
		return "\"regions\" and \"sponsors\" must be lists."
	for region: Variant in data.get("regions", []):
		if not countries.any(func(code: Variant) -> bool: return table[str(code)].get("regions", {}).has(str(region))):
			return "the region \"%s\" isn't in countries.json." % region
	var ages: Variant = data.get("ages")
	if not ages is Array or ages.size() != 2 or not ages.all(func(value: Variant) -> bool: return value is float or value is int) \
			or ages[0] < 14 or ages[1] > 50 or ages[0] > ages[1]:
		return "\"ages\" must be the youngest and the oldest age, such as [15, 20]."
	if not data.has("level"):
		return "needs a \"level\", the usual overall of its players."
	for key: String in LEAGUE_LIMITS:
		var problem := LeagueLoader.number_problem(data, key, LEAGUE_LIMITS[key])
		if problem != "":
			return problem
	return _teams_problem(data)


static func _teams_problem(data: Dictionary) -> String:
	if not data.get("teams") is Array or (data["teams"].size() < 2 and str(data["kind"]) != "farm"):
		return "needs a \"teams\" list with at least 2 teams."
	var codes := {}
	for entry: Variant in data["teams"]:
		if not entry is Dictionary:
			return "every team should be a set of named values."
		for key: String in ["id", "city", "name"]:
			if str(entry.get(key, "")) == "":
				return "every team needs an \"id\", a \"city\" and a \"name\"."
		var code := str(entry["id"])
		if codes.has(code):
			return "two teams share the id \"%s\"." % code
		if "/" in code:
			return "the id \"%s\" can't have a slash in it." % code
		codes[code] = true
		for key: String in ["primary", "secondary"]:
			if entry.has(key) and not Color.html_is_valid(str(entry[key])):
				return "team %s: \"%s\" should be a color such as \"#1f3f7a\"." % [code, key]
	return ""

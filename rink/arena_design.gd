class_name ArenaDesign
extends RefCounted
## Reads the descriptions of arenas. Each is a small file in rink/arenas, and players can add their own
## in an "arenas" folder next to their team graphics. README.md explains what can go in one.

const FOLDER := "res://rink/arenas"
const FALLBACK := "bowl"
## The order teams without a choice are given arenas in.
const BUILT_IN: Array[String] = ["bowl", "barn", "octagon", "glasshouse", "timber", "community", "saddle", "drum", "foundry", "sails", "theatre", "stack"]

## Everything a file can hold, with the value used when it is left out.
const MODEL := {
	"title": "Arena", "base": "", "corners": "round", "first_row": 2.3, "first_height": 0.55,
	"tiers": [],
	"wall": {"material": "plain", "color": "#22262e", "gap": 3.0, "left": "", "right": "", "near": "", "far": "", "band": ""},
	"floor": "#2a2d33", "resurfacer": false,
	"roof": {"shape": "flat", "height": 24.0, "peak": 0.0, "material": "deck", "color": "#0d0f14"},
	"frames": {"style": "truss", "count": 8, "tall": 1.8, "width": 0.16, "color": "#30343c", "material": "plain"},
	"lights": {"color": "#f2faff", "columns": 7, "rows": 4, "length": 3.4, "width": 0.7, "drop": 3.0, "ring": false, "power": 5.0},
	"scoreboard": {"shape": "cube", "width": 6.0, "height": 3.0, "y": 14.5, "color": "#14171d"},
	"banners": {"count": 0, "width": 1.5, "height": 2.6, "drop": 3.0, "where": "ends"},
	"boards": {"cap": "#1d4f9c", "kick": "#f5c518"},
	"mural": {"walls": "ends", "show": "both", "text": "", "words": "", "back": "", "height": 7.0},
	"decor": {"style": "none", "count": 12, "color": "primary", "other": "secondary", "drop": 2.0},
	"fans": {"wear": "primary", "other": "secondary", "share": 0.42},
	"house_light": 0.3, "ice_light": 0.8, "crowd_light": 0.34, "tint": "#ffffff",
	"camera": {"height": 11.6, "back": 29.0},
	"outside": {
		"walls": "", "wall_color": "", "roof_color": "#4a5058", "roof_shape": "", "roof_overhang": 1.2, "entrance": "canopy",
		"windows": "band", "window_color": "#ffd9a0", "columns": 0, "sign": "roof", "base_height": 0.0, "base_color": "#6a6f76",
	},
}
const TIER := {
	"rows": 10, "depth": 0.85, "rise": 0.42, "gap": 0.0, "lift": 0.0, "sides": ["all"], "seats": "seats",
	"colors": ["primary"], "fill": [0.95, 0.9], "openings": -1, "suites": 0.0, "suite_color": "#ffc98a", "ribbon": false,
	"front": "plain", "front_color": "#22262e", "columns": false, "rail": true, "from_ice": false,
}
## Keeps odd numbers from making a building that can't be drawn or that hides the ice.
const LIMITS := {
	"first_row": [1.6, 8.0], "first_height": [0.2, 2.0], "rows": [1, 30], "depth": [0.7, 1.6], "rise": [0.12, 0.62],
	"gap": [-4.0, 8.0], "lift": [0.0, 8.0], "openings": [-1, 24], "suites": [0.0, 4.0], "height": [0.5, 45.0], "peak": [0.0, 15.0], "tall": [0.2, 5.0],
	"count": [0, 40], "columns": [0, 40], "width": [0.05, 14.0], "length": [0.3, 20.0], "drop": [0.0, 12.0], "power": [1.0, 8.0], "y": [13.0, 30.0],
	"back": [20.0, 40.0], "house_light": [0.1, 1.0], "ice_light": [0.1, 2.0], "crowd_light": [0.2, 0.6], "roof_overhang": [0.0, 6.0], "base_height": [0.0, 12.0], "share": [0.0, 0.8],
}
const MOST_TIERS := 4


## Gives every team without an arena one, spread evenly. The same teams always get the same arenas.
static func assign(teams: Array[Team]) -> void:
	var used := {}
	for team in teams:
		if not exists(team.arena, team):
			team.arena = ""
		used[team.arena] = int(used.get(team.arena, 0)) + 1
	for i in teams.size():
		if not teams[i].arena.is_empty():
			continue
		var before := teams[i - 1].arena if i > 0 else ""
		var after := teams[i + 1].arena if i + 1 < teams.size() else ""
		var best := ""
		for k in BUILT_IN.size():
			var option := BUILT_IN[k]
			if option == before or option == after:
				continue
			if best.is_empty() or int(used.get(option, 0)) < int(used.get(best, 0)):
				best = option
		teams[i].arena = best
		used[best] = int(used.get(best, 0)) + 1


static func exists(name: String, team: Team = null) -> bool:
	return not _path(name, team).is_empty()


## The complete description of the arena a team plays in. Always returns something that can be built.
static func for_team(team: Team) -> Dictionary:
	var name := team.arena
	if not exists(name, team):
		name = FALLBACK
	var design := read(name, team)
	# What makes the building this team's own goes on top: first from the league, then from the player's files.
	for changes: Dictionary in [team.interior, TeamArt.arena_changes(team)]:
		if not changes.is_empty():
			design = _finished(_over(design, changes), name)
	return design


static func read(name: String, team: Team = null, steps := 0) -> Dictionary:
	var path := _path(name, team)
	var data: Variant = null
	if path:
		# A stray mistake in someone's file should be a warning, not an error.
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path)) == OK:
			data = json.data
		else:
			push_warning("%s, line %d: %s" % [path, json.get_error_line() + 1, json.get_error_message()])
	if not data is Dictionary:
		return read(FALLBACK) if name != FALLBACK else _clean({}, MODEL)
	var own: Dictionary = data
	var based_on := str(own.get("base", ""))
	# A file can change just a few things about another arena.
	if based_on and based_on != name and steps < 4 and exists(based_on, team):
		own = _over(read(based_on, team, steps + 1), own)
	return _finished(own, name)


## Fills in and corrects everything. "seats" is a short way to color the stands: one entry for each tier, or for all.
static func _finished(own: Dictionary, name: String) -> Dictionary:
	var design := _clean(own, MODEL)
	var seats: Array = own.get("seats", []) if own.get("seats", []) is Array else []
	var tiers: Array = []
	for tier: Variant in (own.get("tiers", []) if own.get("tiers", []) is Array else []):
		if tier is Dictionary and tiers.size() < MOST_TIERS:
			tiers.append(_clean(tier, TIER))
			if seats:
				var chosen: Variant = seats[mini(tiers.size(), seats.size()) - 1]
				tiers[-1]["colors"] = chosen if chosen is Array and not (chosen as Array).is_empty() else [str(chosen)]
	design["tiers"] = tiers
	design["name"] = name
	return design


## "primary" and "secondary" are the team's colours, "dark" and "light" are shades of the first, and "accent" is the
## brighter of the two; anything else is a colour code.
static func color(text: Variant, team: Team, fallback := Color.DIM_GRAY) -> Color:
	var chosen := fallback
	match str(text):
		"primary": chosen = team.primary
		"secondary": chosen = team.secondary
		"dark": chosen = team.primary.darkened(0.6)
		"light": chosen = team.primary.lerp(Color(0.93, 0.93, 0.92), 0.8)
		"accent": chosen = team.primary if _strength(team.primary) > _strength(team.secondary) else team.secondary
		_: return Color.from_string(str(text), fallback)
	# Very dark team colours would look like holes in the building.
	if chosen.v < 0.22 and str(text) != "dark":
		chosen.v = 0.22
	return chosen


static func _strength(color_: Color) -> float:
	return color_.v * (0.35 + color_.s)


static func _path(name: String, team: Team) -> String:
	# A name must not lead to another folder.
	if name.is_empty() or not name.is_valid_filename() or name.begins_with("."):
		return ""
	if team:
		for folder in team.graphics:
			var own := folder.get_base_dir().path_join("arenas").path_join(name + ".json")
			if FileAccess.file_exists(own):
				return own
	var built_in := FOLDER.path_join(name + ".json")
	return built_in if FileAccess.file_exists(built_in) else ""


static func _over(under: Dictionary, over: Dictionary) -> Dictionary:
	var result := under.duplicate(true)
	for key: Variant in over:
		if over[key] is Dictionary and result.get(key) is Dictionary:
			result[key] = _over(result[key], over[key])
		else:
			result[key] = over[key]
	return result


## Copies what makes sense from data and uses the model's values for the rest.
static func _clean(data: Dictionary, model: Dictionary) -> Dictionary:
	var result := {}
	for key: String in model:
		var usual: Variant = model[key]
		var given: Variant = data.get(key, usual)
		if usual is float or usual is int:
			if not (given is float or given is int):
				given = usual
			var limits: Array = LIMITS.get(key, [])
			if limits:
				given = clampf(given, limits[0], limits[1])
			result[key] = int(given) if usual is int else float(given)
		elif usual is Dictionary:
			result[key] = _clean(given if given is Dictionary else {}, usual)
		elif usual is Array:
			result[key] = given if given is Array and not (given as Array).is_empty() else usual
		elif usual is bool:
			result[key] = given if given is bool else usual
		else:
			result[key] = str(given)
	return result
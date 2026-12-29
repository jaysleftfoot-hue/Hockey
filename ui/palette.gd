class_name Palette
extends RefCounted
## Reads the menu colors from theme.json and does the color sums: how readable a color is on
## another, and how to change it until it is. The player's own file wins over the game's.

const DEFAULT_PATH := "res://ui/theme.json"
const OWN_FOLDER := "user://theme"
const OWN_PATH := "user://theme/theme.json"
## The least contrast for normal writing.
const READABLE := 4.5
## Used if even the game's own file is damaged.
const COLORS := {
	"background": "#070a0f", "panel": "#0f151e", "stripe": "#151d28", "raised": "#222d3b", "line": "#2b3747",
	"text": "#eef3f9", "muted": "#a3b2c4", "accent": "#7fd0f5", "go": "#ffb52e",
	"good": "#74dd98", "warning": "#ffa264", "bad": "#ff8d86",
	"replay_tag": "#e2f04a", "replay_panel": "#0f151e", "replay_wipe": "#f4f7fb",
}
const RATINGS: Array[Dictionary] = [
	{"from": 85, "color": "#7ddcff"}, {"from": 77, "color": "#63db94"}, {"from": 69, "color": "#c5dd62"},
	{"from": 61, "color": "#f3cc5c"}, {"from": 52, "color": "#f3a266"}, {"from": 0, "color": "#ec8580"},
]
const DARK_INK := Color("0a0e14")

var colors := {}
## { from, color }, highest first.
var ratings: Array[Dictionary] = []
var team_bar := true
## What is wrong with the player's file, in plain words.
var problems: Array[String] = []


static func read(own_path := OWN_PATH) -> Palette:
	var palette := Palette.new()
	for key: String in COLORS:
		palette.colors[key] = Color(COLORS[key])
	for step in RATINGS:
		palette.ratings.append({"from": step["from"], "color": Color(step["color"])})
	palette._add_file(DEFAULT_PATH)
	palette.problems.clear()
	if FileAccess.file_exists(own_path):
		palette._add_file(own_path)
		palette._check_contrast()
	return palette


## Puts a copy of the game's file in the player's folder, unless there is one already. Returns the folder.
static func prepare_folder() -> String:
	DirAccess.make_dir_recursive_absolute(OWN_FOLDER)
	if not FileAccess.file_exists(OWN_PATH):
		var file := FileAccess.open(OWN_PATH, FileAccess.WRITE)
		if file:
			file.store_string(FileAccess.get_file_as_string(DEFAULT_PATH))
	return ProjectSettings.globalize_path(OWN_FOLDER)


func _add_file(path: String) -> void:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		problems.append("theme.json has a typing mistake on line %d (%s), so the game's own colors are used." % [json.get_error_line() + 1, json.get_error_message()])
		return
	if not json.data is Dictionary:
		problems.append("theme.json should start with { and end with }, so the game's own colors are used.")
		return
	var data: Dictionary = json.data
	for key: Variant in data:
		if str(key).begins_with("_"):
			continue
		if colors.has(key):
			if _is_color(data[key]):
				colors[key] = Color.html(data[key])
			else:
				problems.append("theme.json: \"%s\" isn't a color like #1a2b3c, so the usual one is used." % key)
		elif key == "team_bar":
			if data[key] is bool:
				team_bar = data[key]
			else:
				problems.append("theme.json: \"team_bar\" should be true or false.")
		elif key == "ratings":
			_add_ratings(data[key])
		else:
			problems.append("theme.json: \"%s\" isn't something the game knows, so it is skipped." % key)


func _add_ratings(steps: Variant) -> void:
	var found: Array[Dictionary] = []
	if steps is Array:
		for step: Variant in steps:
			if step is Dictionary and _is_color(step.get("color")) and (step.get("from") is float or step.get("from") is int):
				found.append({"from": int(step["from"]), "color": Color.html(step["color"])})
	if found.is_empty() or found.size() != (steps as Array).size():
		problems.append("theme.json: every step in \"ratings\" needs a \"from\" number and a \"color\", so the usual ones are used.")
		return
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["from"] > b["from"])
	ratings = found


static func _is_color(value: Variant) -> bool:
	return value is String and Color.html_is_valid(value)


func _check_contrast() -> void:
	for key: String in ["text", "muted", "accent", "good", "warning", "bad"]:
		for behind: String in ["panel", "stripe"]:
			if contrast(colors[key], colors[behind]) < READABLE:
				problems.append("theme.json: \"%s\" is hard to read on \"%s\"." % [key, behind])
				break


func rating_color(value: int) -> Color:
	for step in ratings:
		if value >= int(step["from"]):
			return step["color"]
	return ratings[-1]["color"]


static func luminance(color: Color) -> float:
	var linear := color.srgb_to_linear()
	return linear.r * 0.2126 + linear.g * 0.7152 + linear.b * 0.0722


## From 1, the same, to 21, black on white.
static func contrast(a: Color, b: Color) -> float:
	var first := luminance(a)
	var second := luminance(b)
	return (maxf(first, second) + 0.05) / (minf(first, second) + 0.05)


## White or black, whichever is easier to read on this color.
static func ink_on(color: Color) -> Color:
	return Color.WHITE if contrast(Color.WHITE, color) >= contrast(DARK_INK, color) else DARK_INK


## The color itself, or as little lighter or darker as it takes to be read on `behind`.
static func readable(color: Color, behind: Color, wanted := READABLE) -> Color:
	var target := Color.WHITE if luminance(behind) < 0.18 else Color.BLACK
	for step in 20:
		var tried := color.lerp(target, step / 20.0)
		if contrast(tried, behind) >= wanted:
			return tried
	return target


## Writing that is a little quieter than `ink`, as far as it stays easy to read.
static func softer(ink: Color, behind: Color, amount: float) -> Color:
	while amount > 0.0:
		if contrast(ink.lerp(behind, amount), behind) >= READABLE + 0.2:
			return ink.lerp(behind, amount)
		amount -= 0.04
	return ink


## A team color that can fill a wide bar: never glaring, and always with readable writing on it.
static func bar_color(color: Color) -> Color:
	var bar := Color(color, 1.0)
	while luminance(bar) > 0.62:
		bar = bar.darkened(0.04)
	while contrast(ink_on(bar), bar) < READABLE + 0.3:
		bar = bar.darkened(0.04)
	return bar


## The team color to use for small marks and writing on dark panels. Teams in black, white or grey
## show their other color if that says more.
static func mark_color(primary: Color, secondary: Color, behind: Color, wanted := 6.0) -> Color:
	var plain := primary.s < 0.2 or primary.v < 0.2
	var other_plain := secondary.s < 0.2 or secondary.v < 0.2
	return readable(secondary if plain and not other_plain else primary, behind, wanted)

## A team color dark enough for white writing on top, for the big plates and pictures. Teams in black,
## white or grey show their other color if that says more.
static func deep_color(primary: Color, secondary: Color) -> Color:
	var plain := primary.s < 0.2 or primary.v < 0.2
	var other_plain := secondary.s < 0.2 or secondary.v < 0.2
	var deep := Color(secondary if plain and not other_plain else primary, 1.0)
	while contrast(Color.WHITE, deep) < 6.0:
		deep = deep.darkened(0.05)
	# Black would be lost on the dark page.
	return deep if luminance(deep) > 0.012 else deep.lerp(Color("4a5564"), 0.6)
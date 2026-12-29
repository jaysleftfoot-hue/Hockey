class_name LowerThird
extends Scorebug
## The graphic near the bottom of the picture that says who scored, who sits in the box or how a player is doing. This is
## what all networks share: what to say, coming and going, where to stand and how to fit names. Each design is a file in
## this folder, with the same name as the score graphic it belongs to. It borrows that one's colors, letters and shapes.
## TvFacts makes what it says, and TvDesk decides when.

const THIRDS := "res://match/lower_thirds/"
## Room for the buttons at the bottom of the picture.
const LOW := 70.0
## The same during a replay, when the score graphic at the bottom is gone.
const REPLAY_LOW := 22.0
## How far it stays from the sides.
const SIDE := 44.0
const IN_TIME := 0.7
const OUT_TIME := 0.35
## The room a score graphic at the bottom needs above it for its tabs and news.
const NEWS_ROOM := 54.0

enum Stand { LEFT, MIDDLE, RIGHT, WIDE }

var stand := Stand.LEFT
## The sizes for a player and for both teams.
var person_box := Vector2(500, 90)
var teams_box := Vector2(500, 90)
## What it says, see TvFacts.
var c := {}
## How much of it is there, from 0 to 1.
var shown := 0.0
## The room the score graphic needs.
var taken := Rect2()
## Whether the buttons are at the top, because the score graphic is where they would be.
var has_bottom := false
## For the tests: everything it writes, as { text, area (from its own corner), size, wanted, color }.
var takes_notes := false
var notes: Array[Dictionary] = []
## For the tests: leaves out the writing, to see what is behind it.
var is_wordless := false

var _wanted := false
var _left := 0.0


## The lower third for a game. `on_tv` comes from Networks.plan().
static func make(on_tv: Dictionary, home: Team, away: Team, bug: Scorebug = null) -> LowerThird:
	var third: LowerThird = (load(THIRDS + design_for(on_tv) + ".gd") as GDScript).new()
	third.plan = on_tv
	third.network = on_tv["network"]
	third.teams = [home, away]
	if bug:
		third.keep_clear_of(bug)
	return third


## The network's own choice, or the one that goes with its score graphic. A list goes along with the list of score graphics.
static func design_for(on_tv: Dictionary) -> String:
	var station: Dictionary = on_tv["network"]
	var chosen: Array = station.get("lower_third", [])
	if chosen.is_empty():
		return on_tv["design"]
	return chosen[clampi((station["design"] as Array).find(on_tv["design"]), 0, chosen.size() - 1)]


func _ready() -> void:
	super()
	var own: Dictionary = network.get("lower_third_colors", {})
	main = own.get("main", main)
	dark = own.get("dark", dark)
	accent = own.get("accent", accent)
	ink = own.get("ink", ink)
	hide()


## Comes up with something to say, for a number of seconds.
func put(words: Dictionary, seconds := INF) -> void:
	c = words
	box = person_box if words.has("name") else teams_box
	_wanted = true
	_left = seconds
	shown = 0.0
	modulate.a = 1.0 if UiKit.motion else 0.0
	show()
	queue_redraw()


## Goes away in its own way.
func take_off() -> void:
	_wanted = false


## Goes away at once.
func clear() -> void:
	_wanted = false
	shown = 0.0
	hide()


func is_up() -> bool:
	return visible


func is_leaving() -> bool:
	return visible and not _wanted


## Moves it along. `rate` is how much faster than life the match runs.
func advance(delta: float, rate: float) -> void:
	if not visible:
		return
	_left -= delta * rate
	if _left <= 0.0:
		_wanted = false
	var before := shown
	shown = move_toward(shown, 1.0 if _wanted else 0.0, delta / (IN_TIME if _wanted else OUT_TIME))
	if shown <= 0.0 and not _wanted:
		hide()
	elif shown != before:
		if UiKit.motion:
			queue_redraw()
		else:
			# Less motion: only a fade, and nothing is painted again.
			modulate.a = shown


func show_state(_now: BugState) -> void:
	pass


# --- Where it stands ---

## Leaves room for a score graphic at the bottom, its tabs and its news.
func keep_clear_of(bug: Scorebug) -> void:
	taken = Rect2()
	has_bottom = bug.is_low()
	if bug.place in [Scorebug.Place.BOTTOM, Scorebug.Place.BOTTOM_LEFT]:
		var wide := maxf(bug.box.x, 640.0)
		var high := bug.box.y + EDGE + NEWS_ROOM
		taken = Rect2(EDGE if bug.place == Scorebug.Place.BOTTOM_LEFT else -wide / 2.0, -high, wide, high)
		if bug.place == Scorebug.Place.BOTTOM:
			taken.position.x += 0.5 * 1152.0


func origin() -> Vector2:
	var at := Vector2(SIDE, size.y - LOW - box.y)
	match stand:
		Stand.MIDDLE:
			at.x = roundf((size.x - box.x) / 2.0)
		Stand.RIGHT:
			at.x = size.x - SIDE - box.x
		Stand.WIDE:
			at.x = 0.0
	if is_replay():
		# The score graphic is away meanwhile.
		if has_bottom:
			at.y = size.y - REPLAY_LOW - box.y
	elif taken.has_area():
		var zone := Rect2(taken.position + Vector2((size.x - 1152.0) / 2.0 if taken.position.x > EDGE else 0.0, size.y), taken.size)
		if zone.intersects(Rect2(at, box)):
			at.y = zone.position.y - box.y
	return at


## The part of the picture it covers, with everything that sticks out.
func area_used() -> Rect2:
	return Rect2(origin(), box)


func _draw() -> void:
	if looks.is_empty() or c.is_empty():
		return
	notes.clear()
	draw_set_transform(origin())
	if c.has("name"):
		_paint_person()
	else:
		_paint_teams()
	draw_set_transform(Vector2.ZERO)


## One player: c.number, c.name, c.line, c.facts, c.tag and c.note, in the colors of looks[c.side].
func _paint_person() -> void:
	pass


## Both teams: c.tag, c.line, c.big and c.rows.
func _paint_teams() -> void:
	pass


# --- Coming and going ---

## How far a part of it has come, from 0 to 1. It starts and ends at these shares of the whole movement. On the way out
## everything runs backwards.
func stage(from: float, to: float) -> float:
	return _ease((shown - from) / (to - from)) if UiKit.motion else 1.0


# --- Fitting words ---

func label(area: Rect2, text: String, type: String, font_size: int, color: Color, side := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var fits := font_size
	while width_of(text, type, fits) > area.size.x and fits > 8:
		fits -= 1
	if takes_notes and text != "" and color.a > 0.0:
		var wide := width_of(text, type, fits)
		var x := area.position.x + (area.size.x - wide) * (0.0 if side == HORIZONTAL_ALIGNMENT_LEFT else (1.0 if side == HORIZONTAL_ALIGNMENT_RIGHT else 0.5))
		notes.append({"text": text, "area": Rect2(x, area.get_center().y - fits * 0.35, wide, fits * 0.7), "size": fits, "wanted": font_size, "color": color})
	if is_wordless:
		return
	super(area, text, type, fits, color, side)


## Writing that fades in.
func words(area: Rect2, text: String, type: String, font_size: int, color: Color, there: float, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	label(area, text, type, font_size, Color(color, color.a * there), side)


## The whole name, or the first letter of the first name if there is no room.
func name_for(wide: float, type: String, font_size: int, capitals := false) -> String:
	var whole: String = c["name"].to_upper() if capitals else c["name"]
	if width_of(whole, type, font_size) <= wide * 1.18:
		return whole
	return c["short"].to_upper() if capitals else c["short"]


## The line below the name, or a shorter one if it would get too small.
func line_for(wide: float, type: String, font_size: int) -> String:
	var line: String = c["line"]
	if c.has("brief") and (width_of(line, type, font_size) > wide * 1.2 or width_of(line, type, mini(font_size, 14)) > wide):
		return c["brief"]
	return line


## Such as "POWER PLAY GOAL".
func heading() -> String:
	return ("%s %s" % [c.get("note", ""), c["tag"]]).strip_edges()


## A number with its label below. Both sit on the same lines wherever it's used in a row.
func fact(area: Rect2, entry: Array, type: String, font_size: int, color: Color, small_type: String, small: int, small_color: Color, there: float) -> void:
	var split := area.position.y + area.size.y * 0.62
	words(Rect2(area.position.x, area.position.y, area.size.x, split - area.position.y), entry[0], type, font_size, color, there, HORIZONTAL_ALIGNMENT_CENTER)
	words(Rect2(area.position.x, split, area.size.x, area.end.y - split - 2.0), entry[1], small_type, small, small_color, there, HORIZONTAL_ALIGNMENT_CENTER)


## One of the rows that compare the teams: the away team's number, what it is, and the home team's.
func compare(area: Rect2, row: Array, type: String, font_size: int, color: Color, small_type: String, small: int, small_color: Color, there: float) -> void:
	var middle := minf(width_of(row[1], small_type, small) + 20.0, area.size.x - 80.0)
	var side := (area.size.x - middle) / 2.0
	words(Rect2(area.position.x, area.position.y, side, area.size.y), row[0], type, font_size, color, there, HORIZONTAL_ALIGNMENT_RIGHT)
	words(Rect2(area.position.x + side, area.position.y, middle, area.size.y), row[1], small_type, small, small_color, there, HORIZONTAL_ALIGNMENT_CENTER)
	words(Rect2(area.position.x + side + middle, area.position.y, side, area.size.y), row[2], type, font_size, color, there)


## The name of a team, which always fits better than city and name.
func team_name(side: int, capitals := true) -> String:
	return teams[side].name.to_upper() if capitals else teams[side].name


## City and name of both, or just their names if one of them has no room for more.
func long_names(wide: float, type: String, font_size: int) -> Array[String]:
	var whole: Array[String] = []
	for team in teams:
		whole.append(team.full_name().to_upper())
	if width_of(whole[0], type, font_size) <= wide and width_of(whole[1], type, font_size) <= wide:
		return whole
	return [team_name(0), team_name(1)]


## A shape from the left, as far as it has come.
static func part_of(area: Rect2, there: float, from_right := false) -> Rect2:
	var wide := area.size.x * there
	return Rect2(area.end.x - wide if from_right else area.position.x, area.position.y, wide, area.size.y)


func is_replay() -> bool:
	return c.get("replay", false)

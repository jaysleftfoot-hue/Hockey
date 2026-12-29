class_name TacticDrawing
extends Control
## A small drawing of what a tactic means: our players in the team's color, theirs as rings, and arrows
## for who goes where. The end of the rink is seen from above with the net on the right.

const PLAYS := {
	"forecheck/balanced": {"us": [Vector2(0.58, 0.5), Vector2(0.4, 0.22), Vector2(0.4, 0.78), Vector2(0.18, 0.35), Vector2(0.18, 0.65)], "them": [Vector2(0.88, 0.8)], "arrows": [[Vector2(0.62, 0.54), Vector2(0.83, 0.74)]]},
	"forecheck/aggressive": {"us": [Vector2(0.62, 0.45), Vector2(0.6, 0.85), Vector2(0.45, 0.2), Vector2(0.22, 0.35), Vector2(0.22, 0.65)], "them": [Vector2(0.88, 0.8)], "arrows": [[Vector2(0.65, 0.5), Vector2(0.84, 0.72)], [Vector2(0.65, 0.86), Vector2(0.82, 0.84)]]},
	"forecheck/trap": {"us": [Vector2(0.42, 0.5), Vector2(0.22, 0.14), Vector2(0.22, 0.5), Vector2(0.22, 0.86), Vector2(0.06, 0.5)], "them": [Vector2(0.72, 0.5)], "arrows": [], "stops": [[Vector2(0.67, 0.5), Vector2(0.46, 0.5)]]},
	"backcheck/balanced": {"us": [Vector2(0.76, 0.36), Vector2(0.76, 0.64), Vector2(0.22, 0.56), Vector2(0.26, 0.2), Vector2(0.14, 0.82)], "them": [Vector2(0.5, 0.5), Vector2(0.5, 0.2)], "arrows": [[Vector2(0.26, 0.56), Vector2(0.44, 0.52)]]},
	"backcheck/hard": {"us": [Vector2(0.76, 0.36), Vector2(0.76, 0.64), Vector2(0.22, 0.5), Vector2(0.22, 0.2), Vector2(0.22, 0.8)], "them": [Vector2(0.56, 0.5), Vector2(0.56, 0.2)], "arrows": [[Vector2(0.26, 0.5), Vector2(0.48, 0.5)], [Vector2(0.26, 0.23), Vector2(0.5, 0.36)], [Vector2(0.26, 0.77), Vector2(0.5, 0.64)]]},
	"backcheck/high": {"us": [Vector2(0.76, 0.36), Vector2(0.76, 0.64), Vector2(0.4, 0.62), Vector2(0.5, 0.3), Vector2(0.16, 0.5)], "them": [Vector2(0.6, 0.5), Vector2(0.6, 0.18)], "arrows": [[Vector2(0.13, 0.5), Vector2(0.02, 0.5)]]},
	"breakout/balanced": {"us": [Vector2(0.88, 0.78), Vector2(0.86, 0.3), Vector2(0.68, 0.5), Vector2(0.6, 0.88), Vector2(0.56, 0.16)], "them": [Vector2(0.72, 0.7)], "arrows": [[Vector2(0.56, 0.88), Vector2(0.36, 0.82)]], "passes": [Vector2(0.88, 0.78), Vector2(0.6, 0.88)]},
	"breakout/stretch": {"us": [Vector2(0.88, 0.72), Vector2(0.86, 0.3), Vector2(0.66, 0.5), Vector2(0.4, 0.86), Vector2(0.1, 0.3)], "them": [Vector2(0.72, 0.62), Vector2(0.7, 0.84)], "arrows": [], "passes": [Vector2(0.88, 0.72), Vector2(0.1, 0.3)]},
	"breakout/safe": {"us": [Vector2(0.88, 0.8), Vector2(0.86, 0.4), Vector2(0.52, 0.6), Vector2(0.42, 0.8), Vector2(0.42, 0.3)], "them": [Vector2(0.76, 0.74)], "arrows": [[Vector2(0.86, 0.9), Vector2(0.2, 0.93)]]},
	"attack/balanced": {"us": [Vector2(0.42, 0.24), Vector2(0.42, 0.76), Vector2(0.68, 0.46), Vector2(0.8, 0.8), Vector2(0.8, 0.34)], "them": [], "arrows": [], "passes": [Vector2(0.42, 0.24), Vector2(0.42, 0.76), Vector2(0.8, 0.8), Vector2(0.68, 0.46)]},
	"attack/rush": {"us": [Vector2(0.26, 0.5), Vector2(0.3, 0.14), Vector2(0.3, 0.86), Vector2(0.12, 0.7)], "them": [Vector2(0.62, 0.4), Vector2(0.62, 0.6)], "arrows": [[Vector2(0.3, 0.5), Vector2(0.5, 0.5)], [Vector2(0.34, 0.14), Vector2(0.74, 0.3)], [Vector2(0.34, 0.86), Vector2(0.74, 0.7)], [Vector2(0.16, 0.7), Vector2(0.32, 0.7)]]},
	"attack/cycle": {"us": [Vector2(0.84, 0.86), Vector2(0.62, 0.84), Vector2(0.76, 0.56), Vector2(0.42, 0.72), Vector2(0.4, 0.4)], "them": [], "arrows": [[Vector2(0.81, 0.89), Vector2(0.66, 0.89)], [Vector2(0.63, 0.78), Vector2(0.72, 0.6)], [Vector2(0.79, 0.6), Vector2(0.84, 0.78)]]},
	"attack/points": {"us": [Vector2(0.4, 0.2), Vector2(0.4, 0.8), Vector2(0.84, 0.46), Vector2(0.8, 0.6), Vector2(0.78, 0.86)], "them": [], "arrows": [[Vector2(0.44, 0.22), Vector2(0.8, 0.42)], [Vector2(0.44, 0.78), Vector2(0.76, 0.58)]]},
	"offense/balanced": {"us": [Vector2(0.66, 0.28), Vector2(0.7, 0.62), Vector2(0.4, 0.5)], "them": [], "arrows": [[Vector2(0.69, 0.31), Vector2(0.87, 0.46)], [Vector2(0.44, 0.5), Vector2(0.86, 0.5)]]},
	"offense/shoot": {"us": [Vector2(0.42, 0.18), Vector2(0.38, 0.5), Vector2(0.42, 0.82), Vector2(0.66, 0.22), Vector2(0.66, 0.78)], "them": [], "arrows": [[Vector2(0.46, 0.21), Vector2(0.86, 0.46)], [Vector2(0.42, 0.5), Vector2(0.86, 0.5)], [Vector2(0.46, 0.79), Vector2(0.86, 0.54)], [Vector2(0.69, 0.25), Vector2(0.88, 0.45)], [Vector2(0.69, 0.75), Vector2(0.88, 0.55)]]},
	"offense/patient": {"us": [Vector2(0.45, 0.2), Vector2(0.45, 0.8), Vector2(0.7, 0.24), Vector2(0.72, 0.56)], "them": [], "arrows": [[Vector2(0.77, 0.55), Vector2(0.87, 0.51)]], "passes": [Vector2(0.45, 0.2), Vector2(0.45, 0.8), Vector2(0.7, 0.24), Vector2(0.72, 0.56)]},
	"defense/balanced": {"us": [Vector2(0.78, 0.36), Vector2(0.78, 0.64), Vector2(0.64, 0.5), Vector2(0.48, 0.3), Vector2(0.48, 0.7)], "them": [Vector2(0.4, 0.2), Vector2(0.4, 0.8)], "arrows": []},
	"defense/pressure": {"us": [Vector2(0.7, 0.5), Vector2(0.56, 0.32), Vector2(0.56, 0.68), Vector2(0.72, 0.8), Vector2(0.72, 0.2)], "them": [Vector2(0.4, 0.2), Vector2(0.4, 0.8), Vector2(0.86, 0.9)], "arrows": [[Vector2(0.53, 0.3), Vector2(0.44, 0.23)], [Vector2(0.53, 0.7), Vector2(0.44, 0.77)], [Vector2(0.75, 0.82), Vector2(0.82, 0.88)]]},
	"defense/collapse": {"us": [Vector2(0.8, 0.4), Vector2(0.8, 0.6), Vector2(0.72, 0.5), Vector2(0.7, 0.34), Vector2(0.7, 0.66)], "them": [Vector2(0.4, 0.2), Vector2(0.38, 0.5), Vector2(0.4, 0.8)], "arrows": []},
}
## How much of the last three minutes the net is empty.
const PULLED := {"late": 1.0, "normal": 2.0, "early": 3.0}

var play := ""
## Not chosen: everything is dimmer.
var dim := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _draw() -> void:
	var topic := play.get_slice("/", 0)
	var choice := play.get_slice("/", 1)
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.BACKGROUND, 0.6))
	if PLAYS.has(play):
		_draw_play(PLAYS[play])
	elif topic == "ice_time":
		_draw_shares(Tactics.LINE_SHARE[choice])
	elif topic == "match_lines":
		_draw_lines(choice == "yes")
	elif topic == "pull_goalie":
		_draw_clock(PULLED[choice])
	elif topic == "power_play":
		_draw_play({"us": _places(Systems.POWER_SPOTS[choice]), "them": [], "arrows": []})
	elif topic == "penalty_kill":
		var hunted := [[Vector2(0.5, 0.36), Vector2(0.4, 0.24)], [Vector2(0.78, 0.36), Vector2(0.84, 0.16)], [Vector2(0.78, 0.64), Vector2(0.84, 0.84)]]
		_draw_play({"us": _places(Systems.KILL_SPOTS[choice]), "them": [], "arrows": hunted if choice == "pressure" else []})
	elif topic == "adjust":
		_draw_score(choice == "yes")


func _tint() -> Color:
	return Color(UiKit.TEAM_MARK, 0.55 if dim else 1.0)


func _quiet() -> Color:
	return Color(UiKit.TEXT, 0.4 if dim else 0.75)


## The end of the rink fills the drawing, whatever shape that has.
func _at(spot: Vector2) -> Vector2:
	return spot * size


func _draw_play(what: Dictionary) -> void:
	var faint := Color(UiKit.TEXT, 0.16)
	draw_rect(Rect2(_at(Vector2(0.33, 0)), Vector2(3, size.y)), Color(RinkDrawing.BLUE, 0.55))
	draw_rect(Rect2(_at(Vector2(0.92, 0)), Vector2(1.5, size.y)), Color(RinkDrawing.RED, 0.6))
	for y: float in [0.24, 0.76]:
		draw_arc(_at(Vector2(0.7, y)), size.y * 0.17, 0, TAU, 40, faint, 1.5, true)
	draw_arc(_at(Vector2(0.92, 0.5)), size.y * 0.13, PI / 2, PI * 1.5, 24, Color(RinkDrawing.BLUE, 0.7), 1.5, true)
	draw_rect(Rect2(_at(Vector2(0.92, 0.5)) + Vector2(1, -size.y * 0.07), Vector2(size.y * 0.08, size.y * 0.14)), _quiet(), false, 1.5)
	if what.has("passes"):
		var points := PackedVector2Array()
		for spot: Vector2 in what["passes"]:
			points.append(_at(spot))
		for i in points.size() - 1:
			draw_dashed_line(points[i], points[i + 1], _quiet(), 1.5, 5.0)
	for arrow: Array in what["arrows"]:
		_draw_arrow(_at(arrow[0]), _at(arrow[1]), _tint())
	for arrow: Array in what.get("stops", []):
		_draw_arrow(_at(arrow[0]), _at(arrow[1]), _quiet())
	for spot: Vector2 in what["them"]:
		draw_arc(_at(spot), 5.0, 0, TAU, 20, _quiet(), 2.0, true)
	for spot: Vector2 in what["us"]:
		draw_circle(_at(spot), 5.5, _tint(), true, -1, true)


func _draw_arrow(from: Vector2, to: Vector2, color: Color) -> void:
	var along := (to - from).normalized()
	var across := along.orthogonal() * 5.0
	draw_line(from, to - along * 6.0, color, 2.0, true)
	draw_colored_polygon(PackedVector2Array([to, to - along * 9.0 + across, to - along * 9.0 - across]), color)


## Places on the ice, in meters from the middle, as places in the drawing.
static func _places(spots: Array) -> Array:
	return spots.map(func(spot: Vector2) -> Vector2:
		return Vector2(remap(absf(spot.x), MatchDirector.BLUE_LINE, MatchDirector.GOAL_LINE, 0.335, 0.92), 0.5 + spot.y / MatchDirector.HALF_WIDTH / 2.0))


## What happens when we are behind, and when we lead.
func _draw_score(is_on: bool) -> void:
	var tall := size.y / 2
	for i in 2:
		var middle := tall * (i + 0.5)
		draw_string(UiKit.label_font, Vector2(12, middle + 5), ["BEHIND", "AHEAD"][i], HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.TINY, _quiet())
		var from := Vector2(size.x * (0.46 if i == 0 or not is_on else 0.84), middle)
		var to := Vector2(size.x * (0.84 if i == 0 or not is_on else 0.46), middle)
		if is_on:
			_draw_arrow(from, to, _tint())
		else:
			draw_line(from, to, _quiet(), 2.0, true)


## A bar for each line, as long as its share of the ice time.
func _draw_shares(shares: Array) -> void:
	var tall := (size.y - 4) / shares.size()
	var letters := mini(UiKit.TINY, int(tall))
	for i in shares.size():
		var top := 2 + i * tall
		draw_string(UiKit.label_font, Vector2(10, top + tall / 2 + letters * 0.36), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, letters, _quiet())
		Slashes.stroke(self, Rect2(26, top + tall * 0.2, (size.x - 80) * float(shares[i]) / 0.34, tall * 0.6), _tint())
		draw_string(UiKit.label_font, Vector2(size.x - 44, top + tall / 2 + letters * 0.36), "%d%%" % roundi(float(shares[i]) * 100), HORIZONTAL_ALIGNMENT_RIGHT, 36, letters, _quiet())


## Our lines on the left, theirs on the right, and who meets whom.
func _draw_lines(matched: bool) -> void:
	for i in 4:
		var y := size.y * (0.17 + i * 0.22)
		var meets: int = [2, 1, 0, 3][i] if matched else i
		var other := size.y * (0.17 + meets * 0.22)
		draw_line(Vector2(size.x * 0.36, y), Vector2(size.x * 0.64, other), _tint() if matched and i == 2 else Color(UiKit.TEXT, 0.22), 2.0, true)
		for j in 3:
			draw_circle(Vector2(size.x * 0.32 - j * 13, y), 4.5, _tint(), true, -1, true)
			draw_arc(Vector2(size.x * 0.68 + j * 13, y), 4.0, 0, TAU, 20, _quiet(), 2.0, true)


func _draw_clock(minutes: float) -> void:
	var left := 20.0
	var wide := size.x - 40
	var middle := size.y * 0.5
	draw_rect(Rect2(left, middle - 5, wide, 10), Color(UiKit.TEXT, 0.14))
	var from := left + wide * (1.0 - minutes / 3.5)
	Slashes.stroke(self, Rect2(from, middle - 5, left + wide - from, 10), _tint())
	for i in 4:
		var x := left + wide * (1.0 - i / 3.5)
		draw_rect(Rect2(x - 1, middle - 7, 1.5, 14), _quiet())
		draw_string(UiKit.label_font, Vector2(x - 20, middle + 19), "%d:00" % i, HORIZONTAL_ALIGNMENT_CENTER, 40, UiKit.TINY, _quiet())
	draw_string(UiKit.label_font, Vector2(from, middle - 9), "EMPTY NET", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.TINY, _tint())

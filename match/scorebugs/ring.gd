extends Scorebug
## BOOM Sports, in prime time: a black ring in the middle of the picture with the clock inside. The line around it runs
## out with the period, and turns amber for a power play.

const CENTER := Vector2(236, 46)
const RADIUS := 45.0


func _init() -> void:
	box = Vector2(472, 92)
	place = Place.TOP


func _at(side: int, x: float, y: float, wide: float, high: float) -> Rect2:
	return Rect2(x if side == 1 else box.x - x - wide, y, wide, high)


func _paint() -> void:
	shadow(Rect2(0, 20, box.x, 52), 26)
	for side: int in [1, 0]:
		alert_tab(side, rounded(_at(side, 34, 60, 168, 34), 12), "bold", 15, false, 12.0)
	alert_tab(2, rounded(Rect2(CENTER.x - 56, 80, 112, 34), 12), "bold", 15, false, 12.0)
	for side: int in [1, 0]:
		_paint_wing(side)
	_paint_ring()


func _paint_wing(side: int) -> void:
	var look := looks[side]
	var wing := rounded(_at(side, 0, 20, 250, 52), 26)
	plate(wing, dark.lightened(0.16), dark)
	var chip := rounded(_at(side, 3, 23, 140, 46), 23)
	plate(chip, look["fill"], look["deep"])
	if is_goal(side):
		flood(wing, 0.0, side == 1)
		for i in 3:
			var ring := fmod(_goal_age / 1.1 + i / 3.0, 1.0)
			var radius := RADIUS + 6.0 + ring * 150.0
			var half := asin(25.0 / radius)
			var middle := PI if side == 1 else 0.0
			arc(CENTER, radius, middle - half, middle + half, 16, Color(look["ink"], (1.0 - ring) * 0.3 * goal_words()), 3.0)
		spaced(_at(side, 14, 20, 124, 52), "GOAL", "wide", 29, Color(look["ink"], goal_words()), 5.0)
	else:
		crest(side, _at(side, 11, 27, 38, 38))
		label(_at(side, 52, 22, 84, 28), teams[side].id, "wide", 24, look["ink"])
		label(_at(side, 52, 49, 84, 16), "%d SHOTS" % state.shots[side], "narrow", 17, look["ink"])
	score(side, _at(side, 143, 20, 50, 52), "bold", 40, Color.WHITE if not is_goal(side) else look["ink"])


func _paint_ring() -> void:
	disc(CENTER, RADIUS + 1.0, Color(0, 0, 0, 0.5))
	disc(CENTER, RADIUS, dark)
	if state.share < 1.0:
		arc(CENTER, RADIUS - 3.5, -PI / 2.0, PI * 1.5 - TAU * state.share, maxi(int(72 * (1.0 - state.share)), 4), Color(1, 1, 1, 0.16), 4.0)
	var line := accent
	if state.time_left != "" or state.empty[0] or state.empty[1]:
		line = ALERT
	if state.share > 0.0:
		arc(CENTER, RADIUS - 3.5, -PI / 2.0 - TAU * state.share, -PI / 2.0, maxi(int(72 * state.share), 4), line, 4.0)
	if is_goal():
		var pulse := goal_beat(0.75)
		arc(CENTER, RADIUS + pulse * 10.0, 0, TAU, 72, Color(looks[_goal_side]["trim"], (1.0 - pulse) * goal_cover()), 4.0)
	mark(Rect2(CENTER.x - 24, 15, 48, 14))
	if state.period == "":
		label(Rect2(CENTER.x - 38, 32, 76, 30), state.clock, "bold", 22, Color.WHITE)
	else:
		label(Rect2(CENTER.x - 38, 31, 76, 28), state.clock, "clock", 26, Color.WHITE)
		label(Rect2(CENTER.x - 28, 60, 56, 16), state.period, "bold", 16, fresh(accent))


func _paint_news(text: String, shown: float) -> void:
	var top := box.y + GAP + maxf(2.0 * tabs_out(), 22.0 * tabs_out(true))
	var wide := (minf(width_of(text, "bold", 15), 640.0) + 36.0) * shown
	var area := Rect2((box.x - wide) / 2.0, top, maxf(wide, 26.0), 26)
	shadow(area, 13, 0.25)
	plate(rounded(area, 13), dark.lightened(0.12), dark)
	var whole := wide * (1.0 / shown - 1.0) / 2.0
	label(area.grow_individual(whole - 16.0, 0, whole - 16.0, 0), text, "bold", 15, Color(1, 1, 1, clampf(shown * 5.0 - 4.0, 0.0, 1.0)))

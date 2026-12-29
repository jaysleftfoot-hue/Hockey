extends "res://match/scorebugs/bsn.gd"
## BonSportsNetwork, the final: the cup in the middle, a gold frame, great crests on both sides and an engraved line below
## with the series.

const MIDDLE := 370.0
const WING := Rect2(22, 18, 264, 56)


func _init() -> void:
	box = Vector2(740, 104)
	place = Place.TOP


func _at(side: int, x: float, y: float, wide: float, high: float) -> Rect2:
	return Rect2(x if side == 1 else box.x - x - wide, y, wide, high)


func _paint() -> void:
	for side: int in [1, 0]:
		alert_tab(side, cut(_at(side, 70, box.y - 10, 190, 32), 0, 0, 7, 7), "tall", 17, false, 6.0)
	alert_tab(2, cut(Rect2(MIDDLE - 60, box.y - 6, 120, 28), 0, 0, 7, 7), "tall", 17, false, 6.0)
	frame(Rect2(10, 14, box.x - 20, 86), 16, accent, 2.0)
	for side: int in [1, 0]:
		_paint_wing(side)
	_paint_foot()
	_paint_center()


func _paint_wing(side: int) -> void:
	var look := looks[side]
	var area := _at(side, WING.position.x, WING.position.y, WING.size.x, WING.size.y)
	var shape := cut(area, 12.0 if side == 1 else 0.0, 0.0 if side == 1 else 12.0, 0, 0)
	plate(shape, look["fill"].lightened(0.04), look["deep"])
	if is_goal(side):
		flood(shape, 22.0 if side == 1 else -22.0, side == 1)
		spaced(_at(side, 30, 18, 180, 56), "GOAL", "tall", 46, Color(look["ink"], goal_words()), lerpf(3.0, 20.0, _ease(_goal_age / 1.8)))
		gleam(shape, accent)
	else:
		crest(side, _at(side, 28, 19, 54, 54))
		label(_at(side, 88, 19, 76, 38), teams[side].id, "tall", 40, look["ink"])
		pips(side, _at(side, 100, 57, 52, 13), accent, side == 0)
		label(_at(side, 166, 24, 46, 14), "SHOTS", "narrow", 16, look["ink"])
		label(_at(side, 166, 39, 46, 26), str(state.shots[side]), "tall", 25, look["ink"])
	var card := _at(side, 214, 18, 72, 56)
	plate(rect_points(card), Color.WHITE, Color("d9d2c0"))
	score(side, card, "tall", 54, dark)


## The engraved line under the teams.
func _paint_foot() -> void:
	draw_rect(Rect2(14, 74, box.x - 28, 1.5), accent)
	var heading := round_line() if round_line() != "" else str(network["event"]).to_upper()
	spaced(Rect2(30, 76, 250, 22), heading, "tall", 18, accent.lightened(0.3), 2.0)
	label(Rect2(460, 76, 250, 22), _joined([game_line(), series_line()]), "narrow", 19, ink)


func _paint_center() -> void:
	var area := Rect2(286, 0, 168, box.y)
	plate(cut(area, 18, 18, 18, 18), accent.lightened(0.35), accent.darkened(0.35))
	plate(cut(area.grow(-2.0), 17, 17, 17, 17), main.lightened(0.12), dark)
	thread(Vector2(area.position.x + 14, 40), Vector2(area.end.x - 14, 40), accent)
	if state.period == "":
		label(Rect2(294, 42, 152, 52), state.clock, "tall", 38, ink)
	else:
		label(Rect2(294, 42, 152, 34), state.clock, "clock_tall", 39, ink)
		label(Rect2(294, 77, 152, 20), state.period, "tall", 20, fresh(accent.lightened(0.15)))
	if is_goal():
		# Sparks of gold around the cup.
		for i in 14:
			var way := Vector2.from_angle(TAU * i / 14.0 + 0.2)
			var far := goal_beat(1.0)
			var from := Vector2(MIDDLE, 20) + way * Vector2(56, 16) * (0.7 + far * 0.8)
			draw_line(from, from + way * 7.0, Color(accent.lightened(0.4), (1.0 - far) * goal_words()), 1.6, true)
	mark(Rect2(MIDDLE - 50, 6, 100, 30))

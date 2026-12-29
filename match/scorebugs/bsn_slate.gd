extends "res://match/scorebugs/bsn.gd"
## BonSportsNetwork, first round: a small dark slate in the corner, in silver.


func _init() -> void:
	box = Vector2(268, 104)
	place = Place.TOP_LEFT


func _paint() -> void:
	for side: int in [1, 0]:
		alert_tab(side, cut(Rect2(10.0 if side == 1 else 135.0, box.y - 6, 123, 28), 0, 0, 6, 6), "tall", 16, false, 6.0)
	alert_tab(2, cut(Rect2(68, box.y - 6, 132, 28), 0, 0, 6, 6), "tall", 16, false, 6.0)
	frame(Rect2(Vector2.ZERO, box), 9, SILVER)
	mark(Rect2(12, 5, 56, 20))
	draw_line(Vector2(80, 7), Vector2(80, 23), Color(SILVER, 0.4), 1.0)
	if state.period == "":
		label(Rect2(86, 2, 172, 27), state.clock, "tall", 23, ink)
	else:
		label(Rect2(86, 2, 66, 27), state.period, "narrow", 19, fresh(SILVER))
		label(Rect2(160, 2, 96, 27), state.clock, "clock_tall", 25, ink)
	for side: int in [1, 0]:
		_paint_team(side, 2.0 if side == 1 else 135.0)
	label(Rect2(10, 64, 40, 18), str(state.shots[1]), "tall", 18, ink)
	label(Rect2(60, 64, 148, 18), "SHOTS ON GOAL", "narrow", 16, SILVER)
	label(Rect2(218, 64, 40, 18), str(state.shots[0]), "tall", 18, ink)
	draw_line(Vector2(10, 83), Vector2(box.x - 10, 83), Color(SILVER, 0.3), 1.0)
	var line := _joined([game_line(), series_line()])
	label(Rect2(12, 85, box.x - 24, 16), line if line != "" else str(network["name"]).to_upper(), "narrow", 17, ink)


func _paint_team(side: int, x: float) -> void:
	var look := looks[side]
	var area := Rect2(x, 30, 131, 33)
	plate(rect_points(area), look["fill"], look["deep"])
	draw_rect(Rect2(x, 30, 131, 2), look["trim"])
	if is_goal(side):
		flood(rect_points(area), 12.0)
		label(Rect2(x + 6, 31, 84, 32), "GOAL", "tall", 27, Color(look["ink"], goal_words()))
		gleam(rect_points(area), SILVER)
	else:
		crest(side, Rect2(x + 5, 33, 28, 28))
		label(Rect2(x + 36, 31, 52, 32), teams[side].id, "tall", 26, look["ink"])
	score(side, Rect2(x + 90, 31, 38, 32), "tall", 33, look["ink"])

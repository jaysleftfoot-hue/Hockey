extends "res://match/scorebugs/bsn.gd"
## BonSportsNetwork, second round: a long rail across the top with silver score plates, a first line of gold, and the
## series hanging below it.


func _init() -> void:
	box = Vector2(684, 42)
	place = Place.TOP


func _paint() -> void:
	alert_tab(1, cut(Rect2(94, box.y - 6, 126, 28), 0, 0, 6, 6), "tall", 16, false, 6.0)
	alert_tab(0, cut(Rect2(434, box.y - 6, 126, 28), 0, 0, 6, 6), "tall", 16, false, 6.0)
	alert_tab(2, cut(Rect2(564, box.y - 6, 110, 28), 0, 0, 6, 6), "tall", 16, false, 6.0)
	_paint_series()
	frame(Rect2(Vector2.ZERO, box), 10, SILVER)
	thread(Vector2(8, box.y - 2), Vector2(box.x - 8, box.y - 2), accent, 2.0)
	mark(Rect2(14, 9, 68, 24))
	_paint_team(1)
	label(Rect2(290, 3, 74, 14), "SHOTS", "narrow", 15, SILVER)
	label(Rect2(290, 16, 36, 22), str(state.shots[1]), "tall", 20, ink)
	label(Rect2(328, 16, 36, 22), str(state.shots[0]), "tall", 20, ink)
	draw_line(Vector2(327, 19), Vector2(327, 36), Color(SILVER, 0.4), 1.0)
	_paint_team(0)
	if state.period == "":
		label(Rect2(566, 0, 110, box.y), state.clock, "tall", 25, ink)
	else:
		label(Rect2(564, 0, 42, box.y), state.period, "tall", 20, fresh(accent))
		label(Rect2(608, 0, 70, box.y), state.clock, "clock_tall", 28, ink)


func _paint_team(side: int) -> void:
	var look := looks[side]
	var left := 94.0 if side == 1 else 364.0
	var area := Rect2(left, 4, 196, 34)
	var plate_x := left + 150.0 if side == 1 else left
	var words_x := left if side == 1 else left + 46.0
	plate(rect_points(area), look["fill"], look["deep"])
	if is_goal(side):
		flood(rect_points(area), 14.0 if side == 1 else -14.0, side == 0)
		spaced(Rect2(words_x, 4, 150, 34), "GOAL", "tall", 28, Color(look["ink"], goal_words()), lerpf(2.0, 12.0, _ease(_goal_age / 1.6)))
		gleam(rect_points(area), accent)
	else:
		crest(side, Rect2(words_x + (6.0 if side == 1 else 90.0), 5.5, 54, 31))
		label(Rect2(words_x + (68.0 if side == 1 else 8.0), 4, 74, 34), teams[side].id, "tall", 29, look["ink"])
	plate(rect_points(Rect2(plate_x, 4, 46, 34)), Color.WHITE, Color("bcc6d5"))
	score(side, Rect2(plate_x, 4, 46, 34), "tall", 33, dark)


func _paint_series() -> void:
	var line := _joined([game_line(), series_line()])
	if line == "":
		return
	var area := Rect2(226, box.y - 2, 202, 24)
	plate(cut(area, 0, 0, 8, 8), accent.lightened(0.2), accent.darkened(0.3))
	plate(cut(area.grow_individual(-1.5, 0, -1.5, -1.5), 0, 0, 7.4, 7.4), main, dark)
	label(area.grow_individual(-10, -2, -10, 0), line, "narrow", 17, ink)


func news_top() -> float:
	return box.y + GAP + TAB * (1.0 if series_line() != "" else maxf(tabs_out(), tabs_out(true)))

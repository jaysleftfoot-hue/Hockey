extends "res://match/scorebugs/bsn.gd"
## BonSportsNetwork, the round before the final: a tall box on the right with large crests, a gold frame and a diamond for
## every win in the series.


func _init() -> void:
	box = Vector2(376, 130)
	place = Place.TOP_RIGHT


func _paint() -> void:
	# The teams are above each other, so the tabs say whose they are.
	for side: int in [1, 0]:
		var tab := Rect2(13.0 if side == 1 else 190.0, box.y - 6, 173, 28)
		alert_tab(side, cut(tab, 0, 0, 6, 6), "tall", 17, false, 6.0, "%s  %s" % [teams[side].id, _tab_texts[side]])
	alert_tab(2, cut(Rect2(190, box.y - 6, 173, 28), 0, 0, 6, 6), "tall", 17, false, 6.0)
	frame(Rect2(Vector2.ZERO, box), 12, accent, 2.0)
	mark(Rect2(14, 5, 58, 20))
	var heading := round_line() if round_line() != "" else str(network["event"]).to_upper()
	label(Rect2(82, 3, 282, 24), heading, "narrow", 17, accent.lightened(0.25), HORIZONTAL_ALIGNMENT_RIGHT)
	for side: int in [1, 0]:
		_paint_team(side, 29.0 if side == 1 else 69.0)
	plate(rect_points(Rect2(285, 29, 89, 78)), main.lightened(0.13), main.lightened(0.02))
	draw_line(Vector2(285.5, 29), Vector2(285.5, 107), Color(accent, 0.6), 1.0)
	if state.period == "":
		label(Rect2(289, 29, 81, 78), state.clock, "tall", 31, ink)
	else:
		label(Rect2(288, 34, 84, 40), state.clock, "clock_tall", 35, ink)
		label(Rect2(288, 74, 84, 26), state.period, "tall", 21, fresh(accent))
	label(Rect2(14, 109, 348, 19), _joined([game_line(), series_line()]), "narrow", 18, ink)


func _paint_team(side: int, y: float) -> void:
	var look := looks[side]
	var area := Rect2(2, y, 283, 38)
	plate(rect_points(area), look["fill"], look["deep"])
	if is_goal(side):
		var whole := rect_points(area.grow_individual(0, 0, -95, 0))
		flood(whole, 18.0)
		spaced(Rect2(8, y, 176, 38), "GOAL", "tall", 34, Color(look["ink"], goal_words()), lerpf(3.0, 18.0, _ease(_goal_age / 1.6)))
		gleam(whole, accent)
	else:
		crest(side, Rect2(8, y + 2, 66, 34))
		label(Rect2(80, y, 55, 38), teams[side].id, "tall", 32, look["ink"])
		pips(side, Rect2(138, y + 9, 48, 20), accent)
	draw_rect(Rect2(190, y, 95, 38), Color(dark, 0.42 if Palette.luminance(look["ink"]) > 0.5 else 0.78))
	score(side, Rect2(192, y, 48, 38), "tall", 38, Color.WHITE)
	label(Rect2(240, y + 4, 42, 12), "SHOTS", "narrow", 15, SILVER)
	label(Rect2(240, y + 16, 42, 20), str(state.shots[side]), "tall", 20, Color.WHITE)

extends Scorebug
## CSB Sports: two square tiles side by side with big scores in the bottom corner, on a blue bar with the clock.

const TILE := Vector2(148, 52)


func _init() -> void:
	box = Vector2(299, 80)
	place = Place.BOTTOM_LEFT


func _paint() -> void:
	shadow(Rect2(Vector2.ZERO, box))
	for side: int in [1, 0]:
		alert_tab(side, rect_points(Rect2(0.0 if side == 1 else TILE.x + 3.0, -21, TILE.x, 21)), "bold", 14, true)
	draw_rect(Rect2(Vector2.ZERO, box), dark)
	for side: int in [1, 0]:
		_paint_tile(side, 0.0 if side == 1 else TILE.x + 3.0)
	var bar := Rect2(0, TILE.y + 2, box.x, box.y - TILE.y - 2)
	plate(rect_points(bar), main.lightened(0.06), main.darkened(0.22))
	draw_rect(Rect2(bar.position, Vector2(box.x, 1)), Color(1, 1, 1, 0.35))
	mark(Rect2(8, bar.position.y + 4, 46, 18), [Color.WHITE, accent, main])
	label(Rect2(56, bar.position.y, 50, 26), "SPORTS", "narrow", 16, Color.WHITE)
	var middle := tabs_out(true)
	if middle > 0.0:
		draw_rect(Rect2(212, bar.position.y, 87, 26), Color(ALERT, middle))
		label(Rect2(216, bar.position.y, 79, 26), _tab_texts[2], "tall", 16, Color(ALERT_INK, middle))
	if state.period == "":
		label(Rect2(106, bar.position.y, 186, 26), state.clock, "bold", 21, Color.WHITE)
	else:
		label(Rect2(108, bar.position.y, 84, 26), state.clock, "clock", 23, Color.WHITE)
		if middle <= 0.0:
			label(Rect2(226, bar.position.y, 62, 26), state.period, "bold", 17, fresh(accent), HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			label(Rect2(188, bar.position.y, 24, 26), state.period, "tall", 15, fresh(accent))


func _paint_tile(side: int, x: float) -> void:
	var look := looks[side]

	plate(rect_points(Rect2(Vector2(x, 0), TILE)), look["fill"].lightened(0.06), look["deep"])
	crest(side, Rect2(x + 4, 4, 44, 44))
	label(Rect2(x + 49, 4, 50, 25), teams[side].id, "tall", 25, look["ink"])
	label(Rect2(x + 48, 30, 52, 17), "SOG %d" % state.shots[side], "narrow", 17, look["ink"])
	var card := Rect2(x + 101, 0, TILE.x - 101, TILE.y)
	plate(rect_points(card), Color.WHITE, Color("dfe5ee"))
	draw_rect(Rect2(card.position, Vector2(3, TILE.y)), look["trim"])
	if is_goal(side):
		# The tile flips over like a card, and back at the end.
		var turn := goal_cover()
		var high := TILE.y * absf(turn * 2.0 - 1.0)
		var face_up := turn > 0.5
		var area := Rect2(x, (TILE.y - high) / 2.0, 101, high)
		draw_rect(Rect2(x, 0, 101, TILE.y), dark)
		plate(rect_points(area), Color.WHITE if face_up else look["fill"], Color("dfe5ee") if face_up else look["deep"])
		if face_up:
			label(area, "GOAL", "tall", 40, Color(Palette.readable(look["fill"], Color.WHITE), goal_words()))
			draw_rect(Rect2(x, 0, 101.0 * (1.0 - _goal_age / GOAL_TIME), 3), look["trim"])
	score(side, card.grow_individual(-3, 0, 0, 0), "tall", 44, dark)


func _paint_news(text: String, shown: float) -> void:
	var top := -26.0 - GAP - 21.0 * tabs_out()
	_news_strip(text, shown, Rect2(0, top, 0, 26), dark, Color.WHITE, accent, "narrow", 17)

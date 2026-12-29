extends Scorebug
## NBD Sports: a thin ribbon across the whole top of the picture. The news runs in it, and the teams' records when there
## is none. Dull grey with a shimmer, like a pigeon's neck.

const HIGH := 36.0
const TEAM := 206.0


func _init() -> void:
	box = Vector2(1152, HIGH)
	place = Place.TOP


func origin() -> Vector2:
	box.x = size.x
	return Vector2.ZERO


func _paint() -> void:
	shadow(Rect2(Vector2.ZERO, box), 0.0, 0.3)
	alert_tab(1, rect_points(Rect2(126, HIGH - 1, TEAM, 21)), "bold", 14)
	alert_tab(0, rect_points(Rect2(126 + TEAM + 3, HIGH - 1, TEAM, 21)), "bold", 14)
	alert_tab(2, rect_points(Rect2(126 + TEAM * 2 + 3, HIGH - 1, 146, 21)), "bold", 14)
	plate(rect_points(Rect2(Vector2.ZERO, box)), main, dark)
	_shimmer(Rect2(0, HIGH - 2.5, box.x, 2.5))
	mark(Rect2(18, 5, 92, 25))
	_paint_team(1, 126)
	_paint_team(0, 126 + TEAM + 3)
	var x := 126 + TEAM * 2 + 3
	plate(rect_points(Rect2(x, 0, 146, HIGH - 2.5)), Color("f4f6f8"), Color("d3d9e0"))
	if state.period == "":
		label(Rect2(x + 6, 0, 134, HIGH - 2), state.clock, "bold", 22, dark)
	else:
		label(Rect2(x + 8, 0, 46, HIGH - 2), state.period, "narrow", 19, fresh(dark))
		label(Rect2(x + 54, 0, 86, HIGH - 2), state.clock, "clock", 24, dark)
	if _news_shown <= 0.0:
		var records := "%s %s     %s %s" % [teams[1].id, teams[1].record_text(), teams[0].id, teams[0].record_text()]
		label(_rest(), records if teams[0].games_played() + teams[1].games_played() > 0 else str(network["slogan"]), "narrow", 17, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_LEFT)


## What is left of the ribbon, right of the clock.
func _rest() -> Rect2:
	var x := 126 + TEAM * 2 + 3 + 146 + 18
	return Rect2(x, 0, box.x - x - 18, HIGH - 2)


## Green to violet and back.
func _shimmer(area: Rect2) -> void:
	var colors: Array[Color] = [accent, Color("8f7bd6"), Color("5aa9c9"), accent, Color("b57bc4"), accent]
	var points := PackedVector2Array()
	var tints := PackedColorArray()
	for i in colors.size():
		points.append(Vector2(area.position.x + area.size.x * i / (colors.size() - 1.0), area.get_center().y))
		tints.append(colors[i])
	stripe(points, tints, area.size.y)


func _paint_team(side: int, x: float) -> void:
	var look := looks[side]
	var area := Rect2(x, 0, TEAM, HIGH - 2.5)
	plate(rect_points(area), look["fill"], look["deep"])
	draw_rect(Rect2(x, 0, 3, area.size.y), look["trim"])
	crest(side, Rect2(x + 14, 1.5, 46, area.size.y - 3))
	if is_goal(side):
		flood(rect_points(area.grow_individual(0, 0, -44, 0)), 20.0)
		label(Rect2(x + 6, 0, TEAM - 56, area.size.y), "GOAL  %s" % teams[side].id, "wide", 21, Color(look["ink"], goal_words()))
	else:
		label(Rect2(x + 68, 0, 48, area.size.y), teams[side].id, "narrow", 25, look["ink"])
		label(Rect2(x + 117, 2, 44, 13), "SHOTS", "narrow", 15, look["ink"])
		label(Rect2(x + 117, 15, 44, 17), str(state.shots[side]), "tall", 20, look["ink"])
	plate(rect_points(Rect2(x + TEAM - 44, 0, 44, area.size.y)), dark.lightened(0.12), dark)
	score(side, Rect2(x + TEAM - 44, 0, 44, area.size.y), "bold", 27, Color.WHITE)


func _paint_news(text: String, shown: float) -> void:
	label(Rect2(_rest().position + Vector2(0, (1.0 - shown) * 14.0), _rest().size), text, "narrow", 18, Color(1, 1, 1, shown), HORIZONTAL_ALIGNMENT_LEFT)

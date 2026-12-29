extends Scorebug
## YAPN, in prime time: a hard-edged box with one team above the other, a red block for the network and a clock that
## leans into the picture.

const ROW := 38.0


func _init() -> void:
	box = Vector2(372, 78)
	place = Place.TOP_LEFT


func _paint() -> void:
	shadow(Rect2(0, 0, box.x - 8, box.y))
	_paint_tab()
	plate(slab(Rect2(270, 0, 96, box.y), 0, 14), dark.lightened(0.12), dark)
	for side: int in [1, 0]:
		_paint_row(side, 0.0 if side == 1 else ROW + 2.0)
	_paint_shots()
	# The network's block.
	plate(rect_points(Rect2(0, 0, 80, box.y)), main.lightened(0.07), main.darkened(0.25))
	plate(PackedVector2Array([Vector2(0, box.y), Vector2(0, 46), Vector2(80, 26), Vector2(80, box.y)]), Color(0, 0, 0, 0.13), Color(0, 0, 0, 0.13))
	mark(Rect2(8, 17, 66, 26), [ink, ink, main])
	label(Rect2(6, 50, 68, 14), "PRIME TIME", "tall", 16, accent)
	_paint_clock()


func _paint_row(side: int, y: float) -> void:
	var look := looks[side]
	var area := Rect2(80, y, 150, ROW)
	plate(rect_points(area), look["fill"], look["deep"])
	crest(side, Rect2(86, y + 2, 52, ROW - 4))
	label(Rect2(142, y, 52, ROW), teams[side].id, "bold", 25, look["ink"])
	draw_rect(Rect2(area.end.x - 34, y, 34, ROW), Color(look["deep"].darkened(0.25), 0.55) if Palette.luminance(look["ink"]) > 0.5 else Color(1, 1, 1, 0.3))
	if alert(side) != "":
		draw_rect(Rect2(80, y, 5, ROW), ALERT)
	if is_goal(side):
		flood(rect_points(area.grow_individual(0, 0, -36, 0)), 26.0)
		# The word slams in from close by.
		var slam := _ease((_goal_age - 0.2) / 0.22)
		label(Rect2(84, y, 108, ROW), "GOAL!", "wide_lean", int(lerpf(52.0, 26.0, slam)) if UiKit.motion else 26, Color(look["ink"], goal_words()))
		var flash := 1.0 - goal_beat(0.5)
		draw_rect(Rect2(area.end.x - 34, y, 34, ROW), Color(main, flash * goal_cover()))
	score(side, Rect2(area.end.x - 36, y, 38, ROW), "bold", 31, look["ink"] if not is_goal(side) else Color.WHITE)


func _paint_shots() -> void:
	plate(rect_points(Rect2(230, 0, 42, box.y)), dark.lightened(0.2), dark.lightened(0.05))
	label(Rect2(230, 3, 42, 26), str(state.shots[1]), "bold", 20, Color.WHITE)
	label(Rect2(230, 32, 42, 14), "SHOTS", "tall", 15, Color("d5dae1"))
	label(Rect2(230, 49, 42, 26), str(state.shots[0]), "bold", 20, Color.WHITE)


func _paint_clock() -> void:
	if state.period == "":
		label(Rect2(276, 0, 90, box.y), state.clock, "bold", 25, Color.WHITE)
	else:
		label(Rect2(278, 5, 92, 38), state.clock, "clock", 28 if state.clock.length() < 6 else 26, Color.WHITE)
		label(Rect2(276, 45, 88, 24), state.period, "bold", 18, fresh(Color("e3e7ec")))
	plate(slab(Rect2(272, box.y - 4, 94.5, 4), 0, 0.7), main, main)


## One tab for whoever has something to tell, with the team's name, as the teams are above each other.
func _paint_tab() -> void:
	var words: Array[String] = []
	for side: int in [1, 0]:
		if _tabs[side] > 0.0:
			var both := _tabs[0] > 0.0 and _tabs[1] > 0.0
			words.append("%s  %s" % [teams[side].id, _tab_texts[side].replace("POWER PLAY", "PP").replace("EMPTY NET", "EN") if both else _tab_texts[side]])
	if _tabs[2] > 0.0:
		words = [_tab_texts[2]]
	var which := _tabs.find(_tabs.max())
	alert_tab(which, slab(Rect2(80, box.y - 1, 192, 23), 0, 5), "bold", 15, false, 0.0, "    ".join(words))


func _paint_news(text: String, shown: float) -> void:
	var top := box.y + GAP + 22.0 * maxf(tabs_out(), tabs_out(true))
	_news_strip(text, shown, Rect2(0, top, 0, 26), dark.lightened(0.05), Color.WHITE, main, "bold", 15)

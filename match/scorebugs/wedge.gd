extends Scorebug
## FAUX Sports: two leaning wings at the bottom of the picture that meet at a dark wedge with the clock. Loud and heavy.

const HUB := Rect2(248, 0, 144, 58)
const LEAN := 13.0

static var _dot_picture: Texture2D


func _init() -> void:
	box = Vector2(640, 58)
	place = Place.BOTTOM


## Mirrors an area for the home team, on the right.
func _at(side: int, x: float, y: float, wide: float, high: float) -> Rect2:
	return Rect2(x if side == 1 else box.x - x - wide, y, wide, high)


func _wing(side: int, x: float, y: float, wide: float, high: float) -> PackedVector2Array:
	var lean := LEAN * high / 46.0
	return slab(_at(side, x, y, wide, high), lean, lean) if side == 1 else slab(_at(side, x, y, wide, high), -lean, -lean)


func _paint() -> void:
	shadow(Rect2(16, 16, box.x - 32, 41), 4)
	for side: int in [1, 0]:
		alert_tab(side, _wing(side, 66, -8, 168, 24), "tall_lean", 17, true, 4.0)
	alert_tab(2, rect_points(Rect2(HUB.position.x + 14, -20, HUB.size.x - 28, 24)), "tall_lean", 17, true, 4.0)
	for side: int in [1, 0]:
		_paint_wing(side)
	_paint_hub()


## Halftone dots that grow towards the clock, as one picture.
static func _dots() -> Texture2D:
	if _dot_picture == null:
		var all := ""
		for column in 6:
			for row in 5:
				all += "<circle cx='%.1f' cy='%d' r='%.1f' fill='#fff'/>" % [14 + column * 9 - row * 2.4, 5 + row * 9, 0.8 + column * 0.3]
		_dot_picture = DPITexture.create_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='256' height='184' viewBox='0 0 64 46'>%s</svg>" % all)
	return _dot_picture


func _paint_wing(side: int) -> void:
	var look := looks[side]
	var wing := _wing(side, 0, 12, 252, 46)
	plate(wing, look["fill"], look["deep"])
	var dots := _at(side, 114, 12, 64, 46)
	draw_texture_rect(_dots(), Rect2(dots.position, dots.size * Vector2(1 if side == 1 else -1, 1)), false, Color(look["ink"], 0.10))
	plate(_wing(side, 0, 12, 7, 46), look["trim"], look["trim"])
	crest(side, _at(side, 18, 14, 42, 42))
	label(_at(side, 64, 15, 62, 40), teams[side].id, "wide_lean", 25, look["ink"])
	label(_at(side, 127, 16, 48, 14), "SHOTS", "narrow", 15, look["ink"])
	label(_at(side, 127, 32, 48, 22), str(state.shots[side]), "wide_lean", 20, look["ink"])
	plate(_wing(side, 176, 12, 72, 46), Color.WHITE, Color("d5dbe4"))
	if is_goal(side):
		flood(wing, LEAN if side == 1 else -LEAN, side == 1)
		var words := goal_words()
		for i in 3:
			# The word marches out from the clock.
			var strength := 1.0 if i == int(goal_beat(0.6) * 3.0) else 0.34
			label(_at(side, 126 - i * 58, 14, 56, 42), "GOAL", "wide_lean", 19, Color(look["ink"], words * strength))
		plate(_wing(side, 184, 12, 64, 46), Color.WHITE, Color("d5dbe4"))
	score(side, _at(side, 186 if side == 1 else 184, 13, 62, 45), "wide_lean", 37, dark)


func _paint_hub() -> void:
	plate(slab(HUB, -8, 8), dark.lightened(0.1), dark.darkened(0.25))
	plate(slab(Rect2(HUB.position.x - 6, 0, HUB.size.x + 12, 19), -2, 2), main.lightened(0.08), main)
	mark(Rect2(HUB.position.x + 20, 2, HUB.size.x - 40, 15))
	if state.period == "":
		label(Rect2(HUB.position.x + 6, 20, HUB.size.x - 12, 38), state.clock, "wide_lean", 24, Color.WHITE)
	else:
		label(Rect2(HUB.position.x + 2, 20, 50, 38), state.period, "wide_lean", 16, fresh(accent))
		label(Rect2(HUB.position.x + 50, 20, 92, 38), state.clock, "clock", 28 if state.clock.length() < 6 else 22, Color.WHITE)


func _paint_news(text: String, shown: float) -> void:
	var top := -25.0 - GAP - maxf(8.0 * tabs_out(), 20.0 * tabs_out(true))
	var area := Rect2(0, top, minf(width_of(text, "tall_lean", 18), 600.0) + 44.0, 25)
	area.position.x = (box.x - area.size.x * shown) / 2.0
	area.size.x *= shown
	plate(slab(area, 7, 7), dark.lightened(0.1), dark)
	plate(slab(Rect2(area.position, Vector2(8, 25)), 7, 7), main, main)
	var whole := area.size.x * (1.0 / shown - 1.0) / 2.0
	label(area.grow_individual(whole - 18.0, 0, whole - 12.0, 0), text, "tall_lean", 18, Color(1, 1, 1, clampf(shown * 5.0 - 4.0, 0.0, 1.0)))

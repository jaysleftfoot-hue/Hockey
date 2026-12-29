extends Scorebug
## What the four playoff graphics of BonSportsNetwork have in common: midnight blue, cut corners, thin metal lines that go
## from silver to gold as the playoffs go on, the cup, and the state of the series.

const SILVER := Color("d6dfec")
## How far a tab hangs below the graphic.
const TAB := 22.0

static var _diamonds := {}


## The frame: dark blue glass with a line of metal around it.
func frame(area: Rect2, corner: float, metal: Color, thick := 1.5) -> void:
	shadow(area.grow(-3.0), corner, 0.42)
	plate(cut(area, corner, corner, corner, corner), metal.lightened(0.25), metal.darkened(0.35))
	plate(cut(area.grow(-thick), corner - thick * 0.4, corner - thick * 0.4, corner - thick * 0.4, corner - thick * 0.4), main.lightened(0.06), dark)


## A line of metal that fades out at both ends.
func thread(from: Vector2, to: Vector2, metal: Color, thick := 1.0) -> void:
	var middle := from.lerp(to, 0.5)
	stripe(PackedVector2Array([from, middle, to]), PackedColorArray([Color(metal, 0.0), metal, Color(metal, 0.0)]), thick)


## One small diamond for every game a team needs, filled in for those it has won.
func pips(side: int, area: Rect2, metal: Color, from_right := false) -> void:
	var wins := series_wins(side)
	var edge: Color = looks[side]["ink"]
	var step := minf(area.size.x / maxi(wins[1], 1), 13.0)
	var half := minf(step * 0.38, area.size.y / 2.0)
	for i in wins[1]:
		var x := area.position.x + step * (i + 0.5)
		if from_right:
			x = area.end.x - step * (i + 0.5)
		var spot := Vector2(x, area.get_center().y)
		var area_of_one := Rect2(spot - Vector2(half, half), Vector2(half, half) * 2.0)
		# On a color close to the metal, wins are filled in with the color of the writing.
		var won := metal.lightened(0.15) if Palette.contrast(metal, looks[side]["fill"]) >= 3.0 else edge
		draw_texture_rect(_diamond(i < wins[0]), area_of_one, false, won if i < wins[0] else edge)


## A white diamond, filled in or just its outline.
static func _diamond(filled: bool) -> Texture2D:
	if not _diamonds.has(filled):
		var inside := "" if filled else "M32 14 14 32 32 50 50 32z"
		_diamonds[filled] = DPITexture.create_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='64' height='64'><path d='M32 1 63 32 32 63 1 32z%s' fill='#fff' fill-rule='evenodd'/></svg>" % inside)
	return _diamonds[filled]

## Light that runs over the graphic after a goal.
func gleam(shape: PackedVector2Array, metal: Color) -> void:
	if not UiKit.motion or not is_goal():
		return
	var bounds := bounds_of(shape)
	var x := lerpf(bounds.position.x - 60.0, bounds.end.x + 60.0, goal_beat(1.3))
	for i in 3:
		var wide := 34.0 - i * 10.0
		var band := slab(Rect2(x - wide / 2.0, bounds.position.y, wide, bounds.size.y), 16, 16)
		for part in Geometry2D.intersect_polygons(shape, band):
			plate(part, Color(metal.lightened(0.5), 0.16), Color(metal.lightened(0.5), 0.05))


func _joined(parts: Array[String]) -> String:
	return "  •  ".join(parts.filter(func(part: String) -> bool: return part != ""))


func _paint_news(text: String, shown: float) -> void:
	_news_strip(text, shown, Rect2(0, news_top(), 0, 26), dark, ink, accent, "narrow", 17)


## Where the news goes, below everything else.
func news_top() -> float:
	return box.y + GAP + TAB * maxf(tabs_out(), tabs_out(true))

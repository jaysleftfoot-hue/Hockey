extends LowerThird
## What the four lower thirds of BonSportsNetwork have in common: midnight blue glass, cut corners and thin metal lines
## that go from silver to gold as the playoffs go on.

const SILVER := Color("d6dfec")


## Dark blue glass with a line of metal around it.
func frame(area: Rect2, corner: float, metal: Color, thick := 1.5) -> void:
	if area.size.x < corner * 2.0 + 4.0 or area.size.y < 4.0:
		return
	corner = minf(corner, area.size.y / 2.0 - 1.0)
	shadow(area.grow(-3.0), corner, 0.42)
	plate(cut(area, corner, corner, corner, corner), metal.lightened(0.25), metal.darkened(0.35))
	var inner := maxf(corner - thick * 0.4, 0.0)
	plate(cut(area.grow(-thick), inner, inner, inner, inner), main.lightened(0.06), dark)


## A line of metal that fades out at both ends.
func thread(from: Vector2, to: Vector2, metal: Color, thick := 1.0) -> void:
	stripe(PackedVector2Array([from, from.lerp(to, 0.5), to]), PackedColorArray([Color(metal, 0.0), metal, Color(metal, 0.0)]), thick)


## Light that runs over a rectangle once while it comes in.
func gleam(area: Rect2, metal: Color) -> void:
	var way := (shown - 0.45) / 0.55
	if not UiKit.motion or way <= 0.0 or way >= 1.0 or is_leaving():
		return
	var x := lerpf(area.position.x - 50.0, area.end.x + 50.0, way)
	for part in Geometry2D.intersect_polygons(rect_points(area), slab(Rect2(x - 22.0, area.position.y, 44.0, area.size.y), 18, 18)):
		plate(part, Color(metal.lightened(0.5), 0.3), Color(metal.lightened(0.5), 0.08))


## The series after this game, or the round.
func series_words() -> String:
	return Networks.series_text(plan).to_upper()


## The tag that says it's a replay.
func replay_tag(area: Rect2, metal: Color, there: float) -> void:
	if not is_replay() or there <= 0.02:
		return
	plate(cut(part_of(area, there), 5, 5, 5, 5), metal.lightened(0.2), metal.darkened(0.12))
	words(area.grow_individual(-6, 0, -6, 0), "REPLAY", "tall", 18, dark, clampf(there * 3.0 - 2.0, 0.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

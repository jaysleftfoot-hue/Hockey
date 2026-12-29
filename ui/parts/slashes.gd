class_name Slashes
extends Control
## Two slanted strokes in the team's colors, in front of headings.

var tall := 13.0


func _init(height := 13.0) -> void:
	tall = height
	custom_minimum_size = Vector2(tall * 0.95, tall)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	stroke(self, Rect2(0, 0, tall * 0.55, tall), UiKit.TEAM_MARK)
	stroke(self, Rect2(tall * 0.48, 0, tall * 0.42, tall), Color(UiKit.TEXT, 0.55))


## A bar that leans forward and fills the area.
static func stroke(on: CanvasItem, area: Rect2, color: Color, slant := UiKit.SLANT) -> void:
	var lean := minf(area.size.y * slant, area.size.x)
	var points := PackedVector2Array([
		area.position + Vector2(lean, 0), Vector2(area.end.x, area.position.y), Vector2(area.end.x - lean, area.end.y), Vector2(area.position.x, area.end.y)])
	on.draw_colored_polygon(points, color)
	points.append(points[0])
	on.draw_polyline(points, color, 0.8, true)

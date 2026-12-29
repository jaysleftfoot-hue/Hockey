class_name TrendChart
extends Control
## A line through numbers over time. Pointing at it shows the nearest one.

const TOP := 12.0
const BOTTOM := 18.0
const LEFT := 30.0

var values: Array[float] = []
## What each value is, for the pointer and the first and last under the line.
var names: Array[String] = []
var color := Color.WHITE
## A dashed line at this height, such as an even record. NAN for none.
var level := NAN
var _pointed := -1


static func make(parent: Node, new_values: Array[float], new_names: Array[String], new_color: Color, tall := 110.0) -> TrendChart:
	var chart := TrendChart.new()
	chart.values = new_values
	chart.names = new_names
	chart.color = new_color
	chart.custom_minimum_size = Vector2(120, tall)
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(chart)
	return chart


func _init() -> void:
	mouse_exited.connect(func() -> void:
		_pointed = -1
		queue_redraw())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and values.size() > 0:
		var nearest := clampi(roundi((event.position.x - LEFT) / maxf(_step(), 0.01)), 0, values.size() - 1)
		if nearest != _pointed:
			_pointed = nearest
			queue_redraw()


func _step() -> float:
	return (size.x - LEFT - 8) / maxi(values.size() - 1, 1)


func _range() -> Vector2:
	var low: float = values.min()
	var high: float = values.max()
	if not is_nan(level):
		low = minf(low, level)
		high = maxf(high, level)
	var room := maxf((high - low) * 0.12, 1.0)
	return Vector2(floorf(low - room), ceilf(high + room))


func _place(index: int, span: Vector2) -> Vector2:
	return Vector2(LEFT + index * _step(), _height(values[index], span))


func _height(value: float, span: Vector2) -> float:
	return TOP + (size.y - TOP - BOTTOM) * (1.0 - (value - span.x) / (span.y - span.x))


func _draw() -> void:
	if values.is_empty():
		return
	var span := _range()
	var font := UiKit.plain_font
	for edge: float in [span.x, span.y] if is_nan(level) else [span.x, level, span.y]:
		var y := _height(edge, span)
		draw_rect(Rect2(LEFT, y, size.x - LEFT, 1), Color(UiKit.LINE, 0.6))
		draw_string(font, Vector2(0, y + 4), str(roundi(edge)), HORIZONTAL_ALIGNMENT_RIGHT, LEFT - 6, UiKit.TINY - 1, UiKit.MUTED)
	if not is_nan(level):
		draw_dashed_line(Vector2(LEFT, _height(level, span)), Vector2(size.x, _height(level, span)), UiKit.MUTED, 1, 4)
	var points := PackedVector2Array()
	for i in values.size():
		points.append(_place(i, span))
	if points.size() > 1:
		draw_polyline(points, color, 2.0, true)
	if points.size() < 24:
		for point in points:
			draw_circle(point, 3.0, color, true, -1, true)
	draw_string(font, Vector2(LEFT, size.y - 2), names[0], HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.TINY - 1, UiKit.MUTED)
	if names.size() > 1:
		draw_string(font, Vector2(LEFT, size.y - 2), names[-1], HORIZONTAL_ALIGNMENT_RIGHT, size.x - LEFT, UiKit.TINY - 1, UiKit.MUTED)
	if _pointed >= 0 and _pointed < points.size():
		_draw_pointed(points[_pointed])


func _draw_pointed(at: Vector2) -> void:
	draw_circle(at, 4.5, UiKit.TEXT, true, -1, true)
	var text := "%s: %s" % [names[_pointed], str(snappedf(values[_pointed], 0.01)).trim_suffix(".0")]
	var wide := UiKit.bold_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.TINY).x
	var left := clampf(at.x - wide / 2 - 6, 0, size.x - wide - 12)
	var top := at.y - 26 if at.y > 34 else at.y + 10
	draw_rect(Rect2(left, top, wide + 12, 19), UiKit.RAISED)
	draw_string(UiKit.bold_font, Vector2(left + 6, top + 14), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.TINY, UiKit.TEXT)
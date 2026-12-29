class_name Meter
extends Control
## A bar of slanted pieces: how full something is, and a mark for a limit.

const PIECE := 9.0
const GAP := 2.0

var value := 0.0
var most := 100.0
## A thin line at this value, or less than 0 for none.
var mark := -1.0
var color := Color.WHITE
var thickness := 9.0


static func make(parent: Node, new_value: float, new_most: float, new_color: Color, tall := 9.0) -> Meter:
	var meter := Meter.new()
	meter.value = new_value
	meter.most = maxf(new_most, 0.001)
	meter.color = new_color
	meter.thickness = tall
	meter.custom_minimum_size = Vector2(40, tall)
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(meter)
	if UiKit.is_opening and UiKit.motion:
		meter.value = 0.0
		meter.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).tween_method(meter._show_value, 0.0, new_value, UiKit.QUICK * 2.0)
	return meter


func _show_value(now: float) -> void:
	value = now
	queue_redraw()


func _draw() -> void:
	var top := (size.y - thickness) / 2
	var count := maxi(int((size.x + GAP) / (PIECE + GAP)), 1)
	var wide := (size.x + GAP) / count - GAP
	var full := clampf(value / most, 0, 1) * count
	for i in count:
		var place := Rect2(i * (wide + GAP), top, wide, thickness)
		_piece(place, 1.0, UiKit.RAISED)
		if i < full:
			_piece(place, minf(full - i, 1.0), color)
	if mark >= 0.0:
		draw_rect(Rect2(size.x * clampf(mark / most, 0, 1) - 1, top - 3, 2, thickness + 6), UiKit.TEXT)


func _piece(place: Rect2, share: float, tint: Color) -> void:
	var lean := thickness * UiKit.SLANT
	var right := place.position.x + place.size.x * share
	draw_primitive(PackedVector2Array([
		Vector2(place.position.x + lean, place.position.y), Vector2(right + lean, place.position.y), Vector2(right, place.end.y), Vector2(place.position.x, place.end.y)]),
		PackedColorArray([tint]), PackedVector2Array())

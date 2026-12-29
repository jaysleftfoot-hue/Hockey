class_name RatingDial
extends Control
## A rating as a big number inside a gauge.

const FROM := 0.75 * PI
const TURN := 1.5 * PI

var value := 0
var text := ""
var title := ""
var _shown := 0.0


## `text` is what is written, which can be a range such as "77-83".
static func make(parent: Node, new_text: String, new_value: int, new_title: String, across := 84.0) -> RatingDial:
	var dial := RatingDial.new()
	dial.value = new_value
	dial.text = new_text
	dial.title = new_title
	dial.custom_minimum_size = Vector2(across, across)
	dial.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dial.tooltip_text = "%s: %s" % [new_title, new_text]
	parent.add_child(dial)
	dial._shown = new_value
	if UiKit.is_opening and UiKit.motion:
		dial._shown = 0.0
		dial.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).tween_method(func(now: float) -> void:
			dial._shown = now
			dial.queue_redraw(), 0.0, float(new_value), UiKit.QUICK * 2.5)
	return dial


func _draw() -> void:
	var middle := size / 2
	var radius := minf(size.x, size.y) / 2 - 4
	var color := UiKit.rating_color(value)
	draw_circle(middle, radius + 3, Color(UiKit.BACKGROUND, 0.72), true, -1, true)
	draw_arc(middle, radius, FROM, FROM + TURN, 48, UiKit.RAISED, 5.0, true)
	# Nobody rated under 40 plays here, so the gauge starts there and small differences show.
	var share := clampf((_shown - 40.0) / 59.0, 0.02, 1.0)
	draw_arc(middle, radius, FROM, FROM + TURN * share, 48, color, 5.0, true)
	var letters := int(radius * (1.05 if text.length() < 3 else 0.62))
	var wide := UiKit.head_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	draw_string(UiKit.head_font, middle + Vector2(-wide / 2, letters * 0.31), text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, color)
	var small := UiKit.TINY - 1
	var words := title.to_upper()
	wide = UiKit.label_font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	draw_string(UiKit.label_font, Vector2(middle.x - wide / 2, size.y - 5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, small, UiKit.TEXT)

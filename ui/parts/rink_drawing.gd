class_name RinkDrawing
extends Control
## The lines of a rink seen from above, faint behind the lineup. The attack goes to the left.

const RED := Color("d8475a")
const BLUE := Color("4d8fd6")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	var ice := StyleBoxFlat.new()
	ice.bg_color = Color(UiKit.PANEL.lerp(Color("9fc4e6"), 0.10), 0.9)
	ice.set_corner_radius_all(26)
	ice.border_color = Color(UiKit.TEXT, 0.2)
	ice.set_border_width_all(2)
	ice.anti_aliasing_size = 1.0
	draw_style_box(ice, Rect2(Vector2.ZERO, size))
	var middle := size / 2
	_line_at(0.5, RED, 5.0)
	_line_at(0.36, BLUE, 5.0)
	_line_at(0.64, BLUE, 5.0)
	_line_at(0.055, RED, 2.0)
	_line_at(0.945, RED, 2.0)
	var round_spot := size.y * 0.16
	draw_arc(middle, round_spot, 0, TAU, 64, Color(BLUE, 0.22), 2.0, true)
	for x: float in [0.2, 0.8]:
		for y: float in [0.27, 0.73]:
			var spot := Vector2(size.x * x, size.y * y)
			draw_arc(spot, round_spot, 0, TAU, 64, Color(RED, 0.2), 2.0, true)
			draw_circle(spot, 5.0, Color(RED, 0.28), true, -1, true)
	for x: float in [0.055, 0.945]:
		var from := -PI / 2 if x < 0.5 else PI / 2
		draw_arc(Vector2(size.x * x, middle.y), size.y * 0.09, from, from + PI, 32, Color(BLUE, 0.3), 2.0, true)


func _line_at(across: float, color: Color, thick: float) -> void:
	draw_rect(Rect2(size.x * across - thick / 2, 2, thick, size.y - 4), Color(color, 0.26))

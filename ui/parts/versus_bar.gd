class_name VersusBar
extends Control
## Two teams' numbers for the same thing, as one bar split between their colors.

var left := 0.0
var right := 0.0
var left_color := Color.WHITE
var right_color := Color.WHITE


static func make(parent: Node, left_value: float, right_value: float, left_team: Team, right_team: Team) -> VersusBar:
	var bar := VersusBar.new()
	bar.left = left_value
	bar.right = right_value
	bar.left_color = Palette.mark_color(left_team.primary, left_team.secondary, UiKit.PANEL, 3.0)
	bar.right_color = Palette.mark_color(right_team.primary, right_team.secondary, UiKit.PANEL, 3.0)
	bar.custom_minimum_size = Vector2(80, 7)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)
	return bar


func _draw() -> void:
	if left + right <= 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), UiKit.RAISED)
		return
	var split := clampf(left / (left + right), 0.0, 1.0) * size.x
	var lean := size.y * UiKit.SLANT
	if split > 2.0:
		draw_primitive(PackedVector2Array([Vector2.ZERO, Vector2(split - 2 + lean, 0), Vector2(split - 2 - lean, size.y), Vector2(0, size.y)]), PackedColorArray([left_color]), PackedVector2Array())
	if size.x - split > 2.0:
		draw_primitive(PackedVector2Array([Vector2(split + 2 + lean, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(split + 2 - lean, size.y)]), PackedColorArray([right_color]), PackedVector2Array())
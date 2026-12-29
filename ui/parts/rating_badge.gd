class_name RatingBadge
extends PanelContainer
## A rating as a big colored number, with what it is underneath.

static func make(parent: Node, text: String, value: int, title := "", font_size := UiKit.BIG) -> RatingBadge:
	var badge := RatingBadge.new()
	var color := UiKit.rating_color(value)
	badge.add_theme_stylebox_override("panel", UiKit.slab(UiKit.PANEL.lerp(color, 0.2), 8, 0))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(badge)
	var column := UiKit.column(badge, 0)
	var number := UiKit.headline(column, text, font_size, color)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.custom_minimum_size.x = font_size * 1.3
	if title != "":
		UiKit.caption(column, title, UiKit.TEXT).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return badge
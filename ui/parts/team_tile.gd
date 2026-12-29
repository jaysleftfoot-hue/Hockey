class_name TeamTile
extends Button
## A team to choose on the start screen: its crest, name and overall. The chosen one is filled with its color.

var team: Team
var is_chosen := false:
	set(on):
		is_chosen = on
		queue_redraw()


static func make(parent: Node, new_team: Team, action: Callable) -> TeamTile:
	var tile := TeamTile.new()
	tile.team = new_team
	tile.custom_minimum_size = Vector2(150, 62)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tile.accessibility_name = "%s, %d overall" % [new_team.full_name(), new_team.overall()]
	tile.tooltip_text = new_team.full_name()
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		tile.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	tile.pressed.connect(action)
	parent.add_child(tile)
	return tile


func _draw() -> void:
	var color := Palette.deep_color(team.primary, team.secondary)
	var far := UiKit.PANEL.lerp(color, 0.75 if is_chosen else (0.35 if is_hovered() else 0.08))
	var near := color if is_chosen else UiKit.PANEL.lerp(color, 0.7 if is_hovered() else 0.42)
	draw_primitive(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]), PackedColorArray([Color(near, 0.95), Color(far, 0.92), Color(far, 0.92), Color(near, 0.95)]), PackedVector2Array())
	draw_rect(Rect2(0, 0, size.x, 1), Color(1, 1, 1, 0.2))
	var across := minf(size.y - 14, 64.0)
	draw_texture_rect(UiKit.team_picture(team, int(across)), Rect2(12, (size.y - across) / 2, across, across), false)
	var left := across + 26
	var room := size.x - left - 52
	var middle := size.y / 2
	if team.level != "":
		middle -= 9
		var level_colors := {"contender": UiKit.GOOD, "middle": Color(1, 1, 1, 0.8), "needs_help": UiKit.WARNING, "dumpster_fire": UiKit.BAD}
		draw_string(UiKit.label_font, Vector2(left, middle + 32), TeamLevels.TITLES[team.level], HORIZONTAL_ALIGNMENT_LEFT, room + 40, UiKit.TINY, level_colors[team.level])
	draw_string(UiKit.label_font, Vector2(left, middle - 6), team.city.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, room, UiKit.TINY, Color(1, 1, 1, 0.8), TextServer.JUSTIFICATION_NONE)
	var letters := UiKit.HEADING
	while letters > UiKit.TINY and UiKit.head_font.get_string_size(team.name, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > room:
		letters -= 1
	draw_string(UiKit.head_font, Vector2(left, middle + 16), team.name, HORIZONTAL_ALIGNMENT_LEFT, room, letters, Color.WHITE)
	var overall := team.overall()
	draw_string(UiKit.head_font, Vector2(size.x - 48, middle + 9), str(overall), HORIZONTAL_ALIGNMENT_RIGHT, 36, UiKit.HEADING + 2, UiKit.rating_color(overall))
	if is_chosen:
		draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), UiKit.TEXT, false, 2.0)

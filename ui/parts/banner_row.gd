class_name BannerRow
extends Control
## The champions of past seasons as banners hanging from the rafters, the latest first. The first one
## is empty: it waits for this season's champion.

signal season_chosen(season: Dictionary)

const TALL := 148.0
const WIDE := 124.0
const GAP := 12.0

var league: League
var _hover := -1


func _init() -> void:
	custom_minimum_size.y = TALL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	accessibility_name = "Champions by season"
	mouse_exited.connect(func() -> void:
		_hover = -1
		queue_redraw())


func _draw() -> void:
	draw_rect(Rect2(0, 0, size.x, 4), UiKit.RAISED.lightened(0.1))
	_draw_banner(0, UiKit.PANEL, null, league.season_text(), "To be won")
	for i in _count():
		var season := _season(i)
		var team := league.team_by_id(str(season["champion_id"]))
		_draw_banner(i + 1, Palette.deep_color(team.primary, team.secondary) if team else UiKit.RAISED, team, league.season_text(int(season["year"])), team.name if team else str(season["champion"]))


## How many champions fit.
func _count() -> int:
	return mini(int((size.x + GAP) / (WIDE + GAP)) - 1, league.history.size())


func _season(index: int) -> Dictionary:
	return league.history[league.history.size() - 1 - index]


func _draw_banner(index: int, color: Color, team: Team, year: String, words: String) -> void:
	var left := index * (WIDE + GAP)
	var low := size.y - 22
	var shape := PackedVector2Array([Vector2(left, 4), Vector2(left + WIDE, 4), Vector2(left + WIDE, low), Vector2(left + WIDE / 2, size.y - 2), Vector2(left, low)])
	var bright := color.lightened(0.12 if index == _hover else 0.0)
	draw_polygon(shape, PackedColorArray([bright.darkened(0.35), bright.darkened(0.35), bright, bright, bright]))
	shape.append(shape[0])
	draw_polyline(shape, Color(UiKit.TEXT, 0.5 if team else 0.2), 1.5, true)
	if team:
		draw_texture_rect(UiKit.team_picture(team, 52), Rect2(left + WIDE / 2 - 26, 34, 52, 52), false)
	else:
		_write("?", left, 78, UiKit.head_font, 48, UiKit.MUTED)
	_write(year, left, 25, UiKit.head_font, UiKit.TITLE, UiKit.TEXT)
	_write(words.to_upper(), left, 108, UiKit.label_font, UiKit.BODY, UiKit.TEXT if team else UiKit.MUTED)


func _write(text: String, left: float, line: float, font: Font, letters: int, color: Color) -> void:
	while letters > 9 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > WIDE - 12:
		letters -= 1
	draw_string(font, Vector2(left, line), text, HORIZONTAL_ALIGNMENT_CENTER, WIDE, letters, color)


func _get_tooltip(at: Vector2) -> String:
	var index := int(at.x / (WIDE + GAP)) - 1
	return str(_season(index)["champion"]) if index >= 0 and index < _count() else ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var found := int(event.position.x / (WIDE + GAP))
		found = found if found > 0 and found <= _count() else -1
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if found > 0 else Control.CURSOR_ARROW
		if found != _hover:
			_hover = found
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _hover > 0:
		season_chosen.emit(_season(_hover - 1))

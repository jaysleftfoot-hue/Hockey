class_name ScheduleStrip
extends Control
## The user's latest results and next games in one line. A finished game opens its report, a coming
## one the other team.

signal game_chosen(fixture: Fixture)
signal team_chosen(team: Team)

const TALL := 58.0
const CELL := 112.0

var league: League
var _games: Array[Fixture] = []
var _next := -1
var _hover := -1


func _init() -> void:
	custom_minimum_size.y = TALL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	accessibility_name = "Latest results and next games"
	mouse_exited.connect(func() -> void:
		_hover = -1
		queue_redraw())
	resized.connect(refresh)


## Shows as many games as fit, with the next one after about a third of them.
func refresh() -> void:
	if league == null:
		return
	var all: Array[Fixture] = league.fixtures.filter(func(fixture: Fixture) -> bool: return fixture.involves(league.user_team))
	var next := all.size()
	for i in all.size():
		if all[i].result == null:
			next = i
			break
	var count := mini(maxi(int(size.x / CELL), 1), all.size())
	var first := clampi(next - count / 3, 0, maxi(all.size() - count, 0))
	_games = all.slice(first, first + count)
	_next = next - first
	queue_redraw()


func _cell(index: int) -> Rect2:
	var wide := (size.x + 3) / _games.size()
	return Rect2(index * wide, 0, wide - 3, size.y)


func _draw() -> void:
	for i in _games.size():
		_draw_game(_games[i], _cell(i), i == _next, i == _hover)


func _draw_game(fixture: Fixture, area: Rect2, is_next: bool, pointed: bool) -> void:
	var us := 0 if fixture.home == league.user_team else 1
	var other := fixture.away if us == 0 else fixture.home
	draw_rect(area, Color(UiKit.PANEL.lightened(0.14 if pointed else 0.05), 0.93))
	draw_rect(Rect2(area.position, Vector2(area.size.x, 1)), Color(UiKit.TEXT, 0.13))
	var ink := UiKit.TEXT
	var quiet := UiKit.MUTED
	if is_next:
		draw_rect(area, UiKit.TEXT.darkened(0.08) if pointed else UiKit.TEXT)
		ink = Palette.ink_on(UiKit.TEXT)
		quiet = ink.lerp(UiKit.TEXT, 0.25)
	var day := UiKit.date(league, fixture.day).get_slice(", ", 1).to_upper()
	_write(("NEXT  " if is_next else "") + day, area.position + Vector2(9, 17), UiKit.label_font, UiKit.TINY, quiet)
	draw_texture_rect(UiKit.team_picture(other, 28), Rect2(area.position + Vector2(8, 23), Vector2(28, 28)), false)
	_write("%s %s" % ["vs" if us == 0 else "at", other.id], area.position + Vector2(42, 44), UiKit.label_font, UiKit.BODY + 1, ink)
	if fixture.result == null:
		return
	var letter := TeamForm.letter(fixture, league.user_team)
	var color := StatTable.result_color(letter)
	draw_rect(Rect2(area.position.x, area.end.y - 3, area.size.x, 3), color)
	var score := "%s %d-%d" % [letter, fixture.result.goals[us], fixture.result.goals[1 - us]]
	var wide := UiKit.head_font.get_string_size(score, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.BODY + 1).x
	_write(score, Vector2(area.end.x - wide - 8, area.position.y + 18), UiKit.head_font, UiKit.BODY + 1, color)


func _write(text: String, at: Vector2, font: Font, letters: int, color: Color) -> void:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, color)


func _get_tooltip(at: Vector2) -> String:
	for i in _games.size():
		if _cell(i).has_point(at):
			return "%s at %s, %s" % [_games[i].away.full_name(), _games[i].home.full_name(), UiKit.date(league, _games[i].day)]
	return ""


func _gui_input(event: InputEvent) -> void:
	if _games.is_empty():
		return
	if event is InputEventMouseMotion:
		var found := clampi(int(event.position.x / maxf(size.x, 1.0) * _games.size()), 0, _games.size() - 1)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		if found != _hover:
			_hover = found
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _hover >= 0:
		var fixture := _games[mini(_hover, _games.size() - 1)]
		if fixture.result:
			game_chosen.emit(fixture)
		else:
			team_chosen.emit(fixture.away if fixture.home == league.user_team else fixture.home)

class_name Ticker
extends Control
## The strip along the bottom of the office: the latest scores around the league, and for a while
## whatever the game has to say. Clicking a score opens the game.

signal game_chosen(fixture: Fixture)

const TALL := 30.0
const MESSAGE_SECONDS := 7.0

var league: League

var _day_text := ""
var _games: Array[Fixture] = []
## Where each game that fits was drawn.
var _places: Array[Rect2] = []
var _hover := -1
var _message := ""
## How far the message has slid in, from 0 to 1.
var _slide := 0.0
var _left := 0.0


func _init() -> void:
	custom_minimum_size.y = TALL
	clip_contents = true
	accessibility_name = "Latest scores and messages"
	mouse_exited.connect(func() -> void:
		_hover = -1
		queue_redraw())
	set_process(false)


func say(text: String) -> void:
	_message = text
	tooltip_text = text
	_left = MESSAGE_SECONDS
	_slide = 0.0 if UiKit.motion else 1.0
	set_process(text != "")
	queue_redraw()


func _process(delta: float) -> void:
	_left -= delta
	if _slide < 1.0:
		_slide = minf(_slide + delta / (UiKit.QUICK * 1.5), 1.0)
		queue_redraw()
	if _left <= 0.0:
		say("")


## Finds the scores of the last day that was played.
func refresh() -> void:
	_games.clear()
	for i in range(league.fixtures.size() - 1, -1, -1):
		var fixture := league.fixtures[i]
		if fixture.result == null:
			continue
		if not _games.is_empty() and fixture.day != _games[0].day:
			break
		_games.append(fixture)
	_games.reverse()
	# The user's own game comes first.
	for fixture in _games:
		if fixture.involves(league.user_team):
			_games.erase(fixture)
			_games.push_front(fixture)
			break
	_day_text = UiKit.date(league, _games[0].day).to_upper() if not _games.is_empty() else ""
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.BACKGROUND, 0.93))
	draw_rect(Rect2(0, 0, size.x, 1), UiKit.LINE)
	_places.clear()
	if _message != "":
		_draw_message()
	elif _games.is_empty():
		_draw_news()
	else:
		_draw_scores()


func _draw_message() -> void:
	var eased := 1.0 - pow(1.0 - _slide, 3.0)
	var wide := size.x * eased
	draw_rect(Rect2(0, 1, wide, size.y - 1), UiKit.TEAM_BAR)
	Slashes.stroke(self, Rect2(wide - 26, 1, 16, size.y - 1), UiKit.TEAM_LINE)
	_write(_message, 16, UiKit.plain_font if _message.length() * 8 > size.x else UiKit.bold_font, UiKit.BODY, UiKit.ON_TEAM, size.x - 60)


## Before the first game there are no scores, so the latest news is shown.
func _draw_news() -> void:
	var at := _tag("NEWS")
	_write(str(league.news[-1]["text"]) if not league.news.is_empty() else "Welcome to the %s. The games have not started yet." % league.name, at, UiKit.plain_font, UiKit.SMALL, UiKit.MUTED, size.x - at - 12)


func _draw_scores() -> void:
	var at := _tag(_day_text)
	for i in _games.size():
		var fixture := _games[i]
		var wide := _game_width(fixture)
		if at + wide > size.x:
			break
		var place := Rect2(at, 1, wide, size.y - 1)
		_places.append(place)
		if i == _hover:
			draw_rect(place, Color(UiKit.TEXT, 0.1))
		if fixture.involves(league.user_team):
			draw_rect(Rect2(at, size.y - 3, wide, 3), UiKit.TEAM_MARK)
		var x := at + 10
		for side: int in [1, 0]:
			var team := fixture.home if side == 0 else fixture.away
			draw_texture_rect(UiKit.team_picture(team), Rect2(x, (size.y - 18) / 2, 18, 18), false)
			var won := fixture.result.winner() == side
			x = _write(team.id, x + 23, UiKit.label_font, UiKit.BODY, UiKit.TEXT if won else UiKit.MUTED) + 6
			x = _write(str(fixture.result.goals[side]), x, UiKit.head_font, UiKit.TITLE, UiKit.TEXT if won else UiKit.MUTED) + 12
		if fixture.result.decided_in != "REG":
			_write(fixture.result.decided_in, x - 5, UiKit.label_font, UiKit.TINY, UiKit.WARNING)
		at += wide
		draw_rect(Rect2(at, 7, 1, size.y - 14), UiKit.LINE)


func _game_width(fixture: Fixture) -> float:
	var words := UiKit.label_font.get_string_size(fixture.home.id + fixture.away.id, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.BODY).x
	return words + 112 + (18 if fixture.result.decided_in != "REG" else 0)


## The plate at the left end. Returns where the rest starts.
func _tag(text: String) -> float:
	var wide := UiKit.label_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.SMALL).x + 40
	draw_rect(Rect2(0, 1, wide - 12, size.y - 1), UiKit.TEAM_BAR)
	Slashes.stroke(self, Rect2(wide - 24, 1, 20, size.y - 1), UiKit.TEAM_BAR)
	_write(text, 14, UiKit.label_font, UiKit.SMALL, UiKit.ON_TEAM)
	return wide


## Returns where the writing ends.
func _write(text: String, left: float, font: Font, letters: int, color: Color, room := -1.0) -> float:
	var line := (size.y + font.get_ascent(letters) - font.get_descent(letters)) / 2
	draw_string(font, Vector2(left, line), text, HORIZONTAL_ALIGNMENT_LEFT, room, letters, color, TextServer.JUSTIFICATION_NONE)
	return left + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var found := -1
		for i in _places.size():
			if _places[i].has_point(event.position):
				found = i
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if found >= 0 or _message != "" else Control.CURSOR_ARROW
		if found != _hover:
			_hover = found
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _message != "":
			say("")
		elif _hover >= 0 and _hover < _games.size():
			game_chosen.emit(_games[_hover])

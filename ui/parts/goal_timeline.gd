class_name GoalTimeline
extends Control
## A game from left to right with a crest at every goal: the away team above the line, the home team under it.

const TALL := 76.0
const CREST := 26.0

var _fixture: Fixture
var _periods := 3
## Periods after this many are overtime.
var _regular := 3
var _minutes := 20.0


static func make(parent: Node, fixture: Fixture, rules: Dictionary) -> GoalTimeline:
	var line := GoalTimeline.new()
	line._fixture = fixture
	line._minutes = float(rules["period_minutes"])
	line._regular = int(rules["periods"])
	line._periods = line._regular
	for goal in fixture.result.scoring:
		line._periods = maxi(line._periods, int(goal["period"]))
	line.custom_minimum_size.y = TALL
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.tooltip_text = "Every goal by the clock, the away team above the line and the home team under it."
	parent.add_child(line)
	return line


func _draw() -> void:
	var middle := size.y / 2
	var wide := size.x / _periods
	for period in _periods:
		draw_rect(Rect2(period * wide + 2, middle - 9, wide - 4, 18), Color(UiKit.RAISED, 0.7))
		draw_string(UiKit.label_font, Vector2(period * wide + 10, middle + 5), "PERIOD %d" % (period + 1) if period < _regular else "OVERTIME", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.TINY, UiKit.MUTED)
	var last: Array[float] = [-100.0, -100.0]
	for goal in _fixture.result.scoring:
		var side := int(goal["side"])
		var team := _fixture.home if side == 0 else _fixture.away
		var at := (int(goal["period"]) - 1 + clampf(float(goal["time"]) / (_minutes * 60.0), 0.0, 1.0)) * wide
		draw_rect(Rect2(at - 1, middle + 4 if side == 0 else middle - 11, 2, 7), UiKit.TEXT)
		# Goals soon after each other stand side by side.
		var left := clampf(maxf(at - CREST / 2, last[side] + CREST * 0.8), 0.0, size.x - CREST)
		last[side] = left
		draw_texture_rect(UiKit.team_picture(team, int(CREST)), Rect2(left, middle + 10 if side == 0 else middle - 10 - CREST, CREST, CREST), false)

class_name PlayoffTab
extends HubTab
## The playoff bracket, one column per round. Before the playoffs it shows how it would look today.
## With four rounds and two conferences, each conference has a side and the final is in the middle.

var _status: Label
var _hero: TeamHero
var _bracket: HBoxContainer
## The boxes of each round, to draw the lines between them.
var _boxes: Array[Array] = []


func _ready() -> void:
	_status = UiKit.paragraph(_head("Playoffs"), "")
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hero = TeamHero.make(self, 150, 0, 0)
	_hero.crest_spots = [0.66]
	_hero.crest_strength = 0.24
	var area := ScrollContainer.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.follow_focus = true
	add_child(area)
	_bracket = UiKit.row(area, 16)
	_bracket.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bracket.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bracket.draw.connect(_draw_lines)
	_bracket.sort_children.connect(_bracket.queue_redraw)


func refresh() -> void:
	UiKit.clear(_bracket)
	_boxes.clear()
	_hero.visible = false
	var playoffs := league.playoffs
	if not bool(league.rules["playoffs"]):
		_status.text = "This league has no playoffs. Whoever finishes first wins the %s." % league.rules["championship_name"]
		return
	if playoffs == null:
		_status.text = "%d of %d teams get in. This is how it would look if the playoffs started today." % [Playoffs.team_count(league), league.teams.size()]
		playoffs = _bracket_today()
	elif playoffs.is_over():
		_status.text = ""
		_build_champion(playoffs)
	else:
		_status.text = playoffs.round_name(playoffs.rounds.size() - 1)
	var last := playoffs.round_count() - 1
	var two_sided := playoffs.by_conference and last >= 3
	# Each column: the round, and which half of its series. 0 is the left side, 1 the right and -1 everything.
	var columns: Array[Vector2i] = []
	for i in last + 1:
		_boxes.append([])
		columns.append(Vector2i(i, 0 if two_sided and i < last else -1))
	if two_sided:
		for i in range(last - 1, -1, -1):
			columns.append(Vector2i(i, 1))
	_bracket.add_theme_constant_override("separation", 12 if two_sided else 16)
	for place in columns:
		var i := place.x
		var series_count: int = playoffs.rounds[0].size() >> i
		var from := series_count / 2 if place.y == 1 else 0
		var to := series_count / 2 if place.y == 0 else series_count
		var column := UiKit.column(_bracket, 6)
		column.custom_minimum_size.x = 150 if two_sided else 220
		if two_sided:
			column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			column.size_flags_stretch_ratio = 1.0
		var title := playoffs.round_name(i)
		if two_sided and i == last - 1:
			title = "%s final" % playoffs.rounds[0][place.y * playoffs.rounds[0].size() / 2].high.conference
		UiKit.panel_title(column, title)
		var series_column := UiKit.column(column, 8)
		series_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
		series_column.alignment = BoxContainer.ALIGNMENT_CENTER
		if i >= playoffs.rounds.size():
			for j in range(from, to):
				_build_open_place(series_column, i)
			continue
		for series: Playoffs.Series in playoffs.rounds[i].slice(from, to):
			_build_series(series_column, series, i, playoffs.wild_cards)


## The first round with the teams in line now, without starting anything.
func _bracket_today() -> Playoffs:
	var playoffs := Playoffs.new()
	var slots := playoffs._seed_teams(league)
	var first: Array = []
	for i in range(0, slots.size(), 2):
		first.append(playoffs._make_series(league, slots[i], slots[i + 1], 1))
	playoffs.rounds.append(first)
	return playoffs


func _build_champion(playoffs: Playoffs) -> void:
	var team := playoffs.champion()
	_hero.visible = true
	UiKit.clear(_hero.body)
	_hero.show_teams([team], team)
	var row := UiKit.row(_hero.body, 16)
	var stars := team.roster.duplicate()
	stars.sort_custom(func(a: Player, b: Player) -> bool:
		return _playoff_points(a) > _playoff_points(b))
	UiKit.picture(UiKit.margin(row, 22, 0), UiKit.team_picture(team, 104), 104)
	var words := UiKit.column(row, 0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	UiKit.caption(words, "%s champions" % league.season_text(), Color(1, 1, 1, 0.9))
	UiKit.big_name(words, team.full_name(), func() -> void: team_opened.emit(team), 50)
	UiKit.label(words, "They won the %s." % league.rules["championship_name"], UiKit.BODY + 1, Color.WHITE)
	var faces := UiKit.row(row, -34)
	for player: Player in stars.slice(0, 3):
		var picture := PortraitView.make(faces, player, team, 150)
		picture.custom_minimum_size.x = 200
		picture.mouse_filter = Control.MOUSE_FILTER_PASS
		picture.tooltip_text = "%s, %s in the playoffs" % [player.full_name(), UiKit.plural(_playoff_points(player), "point")]


static func _playoff_points(player: Player) -> int:
	return int(player.playoff_stats.get("g", 0)) + int(player.playoff_stats.get("a", 0))


## A series whose teams aren't known yet.
func _build_open_place(parent: Node, round_number: int) -> void:
	var box := UiKit.panel(parent)
	var outside: Control = box.get_parent()
	outside.modulate.a = 0.7
	outside.custom_minimum_size.y = 76
	outside.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_boxes[round_number].append(outside)
	UiKit.label(box, "To be decided", UiKit.BODY, UiKit.MUTED).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _build_series(parent: Node, series: Playoffs.Series, round_number: int, wild_cards: bool) -> void:
	var box := UiKit.panel(parent)
	box.add_theme_constant_override("separation", 3)
	_boxes[round_number].append(box.get_parent())
	(box.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	if league.user_team in [series.high, series.low]:
		var frame := UiKit.sheet()
		frame.edge = UiKit.TEAM_MARK
		(box.get_parent() as Control).add_theme_stylebox_override("panel", frame)
	for side in 2:
		var team := series.high if side == 0 else series.low
		var row := UiKit.row(box, 8)
		if team == null:
			UiKit.label(row, "No opponent in this round", UiKit.SMALL, UiKit.MUTED)
			continue
		var out := not series.winner() in [null, team]
		var seed_number := series.high_seed if side == 0 else series.low_seed
		UiKit.label(row, "WC" if wild_cards and seed_number > 3 else str(seed_number), UiKit.TINY, UiKit.MUTED).custom_minimum_size.x = 14
		UiKit.picture(row, UiKit.team_picture(team, 28), 28)
		var link := UiKit.link(row, team.name, func() -> void: team_opened.emit(team), UiKit.TITLE)
		link.add_theme_font_override("font", UiKit.label_font)
		if out:
			link.add_theme_color_override("font_color", UiKit.MUTED)
		UiKit.headline(row, str(series.wins[side]) if series.low and league.playoffs else "", UiKit.HEADING, UiKit.MUTED if out else UiKit.TEXT)


## The winners of neighboring series meet, so every box is joined to the two before it.
func _draw_lines() -> void:
	for i in range(1, _boxes.size()):
		for j in _boxes[i].size():
			for box: Control in _boxes[i - 1].slice(j * 2, j * 2 + 2):
				var leftwards: bool = box.global_position.x > (_boxes[i][j] as Control).global_position.x
				var from := _edge(box, 0.0 if leftwards else 1.0)
				var to := _edge(_boxes[i][j], 1.0 if leftwards else 0.0)
				var middle := (from.x + to.x) / 2
				_bracket.draw_polyline(PackedVector2Array([from, Vector2(middle, from.y), Vector2(middle, to.y), to]), UiKit.MUTED.lerp(UiKit.BACKGROUND, 0.4), 1.5)


func _edge(box: Control, side: float) -> Vector2:
	return box.global_position - _bracket.global_position + Vector2(box.size.x * side, box.size.y / 2)

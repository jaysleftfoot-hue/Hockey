class_name GameReport
extends HubTab
## What happened in a finished game: the score by period, the goals and how the teams compared.
## open() says which game.

const ROWS := {
	"Shots": "", "Shot attempts": "attempts", "Expected goals": "xg", "Power plays": "pp", "Hits": "hits",
	"Blocked shots": "blocks", "Faceoffs won": "faceoffs", "Penalty minutes": "pim",
}

var fixture: Fixture

var _hero: TeamHero
var _line: HBoxContainer
var _periods: VBoxContainer
var _compared: VBoxContainer
var _goals: StatTable


func _ready() -> void:
	_hero = TeamHero.make(self, 152, 0, 0)
	_hero.crest_spots = [0.08, 0.92]
	_line = UiKit.row(UiKit.panel(self), 0)
	var halves := UiKit.row(self, UiKit.SPACE)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := UiKit.column(halves)
	left.size_flags_stretch_ratio = 1.5
	UiKit.panel_title(left, "Goals")
	_goals = _table(left, [
		StatTable.col("Time", 76, {"left": true, "fixed": true}), StatTable.col("Team", 76, {"left": true, "short": true, "fixed": true}), StatTable.col("Goal", 130, {"left": true, "grow": 1.0, "fixed": true}),
		StatTable.col("Assists", 170, {"left": true, "grow": 1.5, "fixed": true}), StatTable.col("", 90, {"left": true, "fixed": true}), StatTable.col("Score", 54, {"fixed": true, "tip": "Away team first"})])
	var right := UiKit.scroll(halves)
	_periods = UiKit.panel(right, "By period")
	_compared = UiKit.panel(right, "How they compared")
	(_compared.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	_compared.add_theme_constant_override("separation", 4)


func open(about: Variant) -> void:
	fixture = about


func refresh() -> void:
	var result := fixture.result
	UiKit.clear(_line)
	GoalTimeline.make(_line, fixture, league.rules)
	_build_score(result)
	_build_periods(result)
	_build_compared(result)
	_fill_goals(result)


func _build_score(result: GameResult) -> void:
	UiKit.clear(_hero.body)
	_hero.show_teams([fixture.away, fixture.home], fixture.home)
	var row := UiKit.row(_hero.body, 0)
	_build_team(row, fixture.away, false)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.BACKGROUND.lerp(UiKit.PANEL, 0.5), 0.96), 22, 4, 0))
	row.add_child(plate)
	var middle := UiKit.column(plate, -8)
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	UiKit.caption(middle, {"OT": "Final, overtime", "SO": "Final, shootout"}.get(result.decided_in, "Final")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var score := UiKit.row(middle, 24)
	for side: int in [1, 0]:
		var goals := UiKit.headline(score, str(result.goals[side]), 84, UiKit.TEXT if result.winner() in [side, -1] else UiKit.MUTED)
		goals.custom_minimum_size.x = 92
		goals.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.caption(middle, UiKit.date(league, fixture.day, true) + (", playoffs" if fixture.is_playoff() else "")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_team(row, fixture.home, true)


func _build_team(row: HBoxContainer, team: Team, at_right: bool) -> void:
	var align := HORIZONTAL_ALIGNMENT_LEFT if at_right else HORIZONTAL_ALIGNMENT_RIGHT
	var names := UiKit.column(UiKit.margin(row, 24, 0), -2)
	(names.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	UiKit.caption(names, team.city, Color(1, 1, 1, 0.85)).horizontal_alignment = align
	UiKit.big_name(names, team.name, func() -> void: team_opened.emit(team), 42).alignment = align
	var won := fixture.result.winner() == (0 if at_right else 1)
	var ending := UiKit.label(names, "%s, %s" % ["Home" if at_right else "Away", "won" if won else ("tied" if fixture.result.winner() == -1 else "lost")], UiKit.BODY, Color.WHITE)
	ending.horizontal_alignment = align


func _build_periods(result: GameResult) -> void:
	_clear_below_title(_periods)
	var regular := int(league.rules["periods"])
	var columns := regular
	for goal in result.scoring:
		columns = maxi(columns, int(goal["period"]))
	if result.decided_in == "OT":
		columns = maxi(columns, regular + 1)
	var grid := GridContainer.new()
	grid.columns = columns + 2 + int(result.decided_in == "SO")
	grid.add_theme_constant_override("h_separation", 14)
	_periods.add_child(grid)
	var titles: Array[String] = [""]
	for period in range(1, columns + 1):
		titles.append(str(period) if period <= regular else ("OT" if columns == regular + 1 else "OT%d" % (period - regular)))
	if result.decided_in == "SO":
		titles.append("SO")
	titles.append("Total")
	for title in titles:
		_number(grid, title, UiKit.MUTED, UiKit.TINY)
	for side: int in [1, 0]:
		var team := fixture.home if side == 0 else fixture.away
		var link := _team_link(grid, team, team.name, UiKit.SMALL)
		(link.get_parent() as Control).custom_minimum_size.x = 110
		for period in range(1, columns + 1):
			_number(grid, str(result.scoring.filter(func(goal: Dictionary) -> bool: return int(goal["side"]) == side and int(goal["period"]) == period).size()))
		if result.decided_in == "SO":
			_number(grid, "1" if result.winner() == side else "0")
		_number(grid, str(result.goals[side])).add_theme_font_override("font", UiKit.bold_font)


static func _number(parent: Node, text: String, color := UiKit.TEXT, size := UiKit.SMALL) -> Label:
	var label := UiKit.label(parent, text, size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return label


static func _clear_below_title(box: Node) -> void:
	for child in box.get_children().slice(1):
		box.remove_child(child)
		child.queue_free()


func _build_compared(result: GameResult) -> void:
	_clear_below_title(_compared)
	for what: String in ROWS:
		var key: String = ROWS[what]
		var values: Array[float] = [result.shots[1], result.shots[0]]
		var texts: Array[String] = [str(result.shots[1]), str(result.shots[0])]
		if key != "":
			if result.team_stats.size() != 2:
				continue
			for i in 2:
				var stats := result.team_stats[1 - i]
				values[i] = float(stats["ppg"] if key == "pp" else stats[key])
				texts[i] = "%.1f" % values[i] if key == "xg" else ("%d of %d" % [stats["ppg"], stats["pp"]] if key == "pp" else str(int(values[i])))
		var row := UiKit.row(_compared, 8)
		UiKit.label(row, texts[0], UiKit.BODY).custom_minimum_size.x = 50
		var title := UiKit.short_label(row, what, UiKit.SMALL, UiKit.MUTED)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_number(row, texts[1], UiKit.TEXT, UiKit.BODY).custom_minimum_size.x = 50
		VersusBar.make(_compared, values[0], values[1], fixture.away, fixture.home)


func _fill_goals(result: GameResult) -> void:
	var rows: Array[StatTable.Row] = []
	var tally: Array[int] = [0, 0]
	var last_period := 0
	for goal in result.scoring:
		var period := int(goal["period"])
		if period != last_period:
			last_period = period
			rows.append(StatTable.heading("PERIOD %d" % period if period <= int(league.rules["periods"]) else "OVERTIME"))
		var side := int(goal["side"])
		tally[side] += 1
		var helpers := (goal["assists"] as Array).map(func(id: Variant) -> String: return _name_of(id))
		var kind: String = {"PP": "Power play", "SH": "Short-handed"}.get(goal.get("strength", "EV"), "")
		var scorer := league.player_by_id(int(goal["scorer"]))
		rows.append(StatTable.row([
			"%d:%02d" % [int(goal["time"]) / 60, int(goal["time"]) % 60], fixture.home if side == 0 else fixture.away, scorer if scorer else "A former player",
			", ".join(helpers) if not helpers.is_empty() else {"text": "Unassisted", "color": UiKit.MUTED}, "Empty net" if goal.get("empty_net", false) else kind, "%d-%d" % [tally[1], tally[0]]]))
	if result.decided_in == "SO":
		rows.append(StatTable.heading("%s WON THE SHOOTOUT" % (fixture.home if result.winner() == 0 else fixture.away).name.to_upper()))
	_goals.set_rows(rows, "No goals in regulation or overtime.")


func _name_of(id: Variant) -> String:
	var player := league.player_by_id(int(id))
	return "%s. %s" % [player.first_name.left(1), player.last_name] if player else "A former player"
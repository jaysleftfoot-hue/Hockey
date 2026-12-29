class_name ScheduleTab
extends HubTab
## A team's games, past and coming. Clicking a finished one shows what happened in it.

var _choice: OptionButton
var _table_view: StatTable
var _side: VBoxContainer
var _shown: Team


func _ready() -> void:
	var bar := _head("Schedule")
	_choice = _team_choice(bar, func(_index: int) -> void: refresh())
	UiKit.spacer(bar)
	var parts := UiKit.row(self, UiKit.SPACE)
	parts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table_view = _table(parts, [
		StatTable.col("Date", 104, {"left": true, "grow": 0.4}), StatTable.col("", 34, {"left": true, "tip": "Home (vs) or away (at)"}), StatTable.col("Opponent", 170, {"left": true, "grow": 2.0}),
		StatTable.col("Result", 60, {"left": true, "tip": "O is a loss in overtime or a shootout"}), StatTable.col("Score", 66), StatTable.col("Shots", 62), StatTable.col("Record", 80, {"fixed": true, "tip": "After the game"})])
	_table_view.size_flags_stretch_ratio = 2.4
	_table_view.row_chosen.connect(func(fixture: Fixture) -> void: game_opened.emit(fixture))
	_side = UiKit.scroll(parts)


func open(_about: Variant) -> void:
	_shown = null


func refresh() -> void:
	var team: Team = _choice.get_selected_metadata()
	var rows: Array[StatTable.Row] = []
	var so_far: Array = []
	var next := false
	var in_playoffs := false
	for fixture in league.fixtures:
		if not fixture.involves(team):
			continue
		if fixture.is_playoff() and not in_playoffs:
			in_playoffs = true
			rows.append(StatTable.heading("PLAYOFFS"))
		var is_next := fixture.result == null and not next
		next = next or is_next
		if fixture.result and not fixture.is_playoff():
			so_far.append(TeamForm.letter(fixture, team))
		rows.append(_row(fixture, team, so_far, is_next))
	_table_view.set_rows(rows, "The schedule is made in training camp.")
	if _shown != team:
		_shown = team
		_table_view.scroll_to_marked()
	_build_side(team, so_far)


func _row(fixture: Fixture, team: Team, so_far: Array, is_next: bool) -> StatTable.Row:
	var at_home := fixture.home == team
	var cells: Array = [{"text": UiKit.date(league, fixture.day), "sort": fixture.day}, "vs" if at_home else "at", fixture.away if at_home else fixture.home]
	if fixture.result == null:
		cells.append({"text": "Next", "color": UiKit.TEAM_MARK} if is_next else null)
		return StatTable.row(cells, null, is_next)
	var us := 0 if at_home else 1
	var letter := TeamForm.letter(fixture, team)
	var suffix := " " + fixture.result.decided_in if fixture.result.decided_in != "REG" else ""
	cells.append_array([
		{"text": {"W": "Win", "L": "Loss", "O": "Loss", "T": "Tie"}[letter], "color": StatTable.result_color(letter), "sort": letter},
		{"text": "%d-%d%s" % [fixture.result.goals[us], fixture.result.goals[1 - us], suffix], "sort": fixture.result.goals[us] - fixture.result.goals[1 - us]},
		{"text": "%d-%d" % [fixture.result.shots[us], fixture.result.shots[1 - us]], "sort": fixture.result.shots[us] - fixture.result.shots[1 - us]},
		TeamForm.record_text(so_far) if not fixture.is_playoff() else ""])
	return StatTable.row(cells, fixture)


func _build_side(team: Team, results: Array) -> void:
	UiKit.clear(_side)
	var box := UiKit.panel(_side, "Season so far")
	if results.is_empty():
		UiKit.paragraph(box, "No games played yet.", UiKit.SMALL, UiKit.MUTED)
		return
	var home: Array = []
	var away: Array = []
	var above: Array[float] = []
	var names: Array[String] = []
	var tally := 0
	for fixture in TeamForm.games(league, team):
		if fixture.is_playoff():
			continue
		var letter := TeamForm.letter(fixture, team)
		(home if fixture.home == team else away).append(letter)
		tally += {"W": 1, "L": -1, "O": -1}.get(letter, 0)
		above.append(tally)
		names.append(UiKit.date(league, fixture.day))
	var facts := HFlowContainer.new()
	facts.add_theme_constant_override("h_separation", 22)
	facts.add_theme_constant_override("v_separation", 8)
	box.add_child(facts)
	UiKit.fact(facts, "Record", TeamForm.record_text(results))
	UiKit.fact(facts, "At home", TeamForm.record_text(home))
	UiKit.fact(facts, "Away", TeamForm.record_text(away))
	UiKit.fact(facts, "Streak", TeamForm.streak(results))
	UiKit.fact(facts, "Goals a game", "%.1f" % (team.count("gf") / float(team.games_played())))
	UiKit.fact(facts, "Against", "%.1f" % (team.count("ga") / float(team.games_played())))
	UiKit.label(box, "Last 10", UiKit.TINY, UiKit.MUTED)
	FormStrip.make(box, results)
	if above.size() > 1:
		var chart := UiKit.panel(_side, "Wins above an even record")
		TrendChart.make(chart, above, names, UiKit.TEAM_MARK, 150).level = 0.0
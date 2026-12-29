class_name LeadersTab
extends HubTab
## Everyone's numbers this season, best first. Click a heading to see who leads in something else.

const SKATER_COLUMNS := [
	["GP", "gp", "Games played"], ["G", "g", "Goals"], ["A", "a", "Assists"], ["PTS", "", "Points"], ["+/-", "pm", "Goals for minus goals against while he was on the ice at even strength"],
	["PIM", "pim", "Penalty minutes"], ["PPG", "ppg", "Power play goals"], ["Shots", "s", "Shots on goal"], ["Hits", "hit", "Hits"], ["Blk", "blk", "Blocked shots"],
]

var _cards: HBoxContainer
var _table_view: StatTable
var _hint: Label
var _goalies := false
var _playoffs := false


func _ready() -> void:
	var bar := _head("Leaders")
	UiKit.segments(bar, ["Skaters", "Goalies"], 0, func(index: int) -> void:
		_goalies = index == 1
		_set_columns()
		refresh())
	UiKit.segments(bar, ["Regular season", "Playoffs"], 0, func(index: int) -> void:
		_playoffs = index == 1
		refresh())
	_hint = UiKit.short_label(bar, "", UiKit.SMALL, UiKit.MUTED)
	_cards = UiKit.row(self, UiKit.SPACE)
	_table_view = _table(self, [])
	_table_view.row_chosen.connect(func(player: Player) -> void: player_opened.emit(player))
	_set_columns()


func _set_columns() -> void:
	var columns: Array[Dictionary] = [
		StatTable.col("", 40, {"fixed": true}), StatTable.col("Player", 160, {"left": true, "grow": 3.0}), StatTable.col("Team", 78, {"left": true, "short": true}),
		StatTable.col("Pos", 42, {"left": true})]
	if _goalies:
		columns.append_array([
			StatTable.col("GP", 50, {"tip": "Games played"}), StatTable.col("W", 50, {"tip": "Wins"}), StatTable.col("Saves", 64), StatTable.col("GA", 56, {"tip": "Goals against"}),
			StatTable.col("SO", 50, {"tip": "Shutouts"}), StatTable.col("SV%", 64, {"kind": "share", "tip": "Share of shots saved"})])
	else:
		for column: Array in SKATER_COLUMNS:
			columns.append(StatTable.col(column[0], 50, {"tip": column[2], "grow": 0.2, "kind": "signed" if column[0] == "+/-" else ""}))
		columns.append(StatTable.col("TOI", 60, {"tip": "Ice time per game"}))
	_table_view.set_columns(columns)
	_table_view.sort_by(9 if _goalies else 7)


func refresh() -> void:
	var rows: Array[StatTable.Row] = []
	var most_games := 0
	# { player, team, stats, games }
	var found: Array = []
	for team in league.teams:
		for player in team.everyone():
			var stats := player.playoff_stats if _playoffs else player.stats
			var games := int(stats.get("gp", 0))
			if games > 0 and player.is_goalie() == _goalies:
				most_games = maxi(most_games, games)
				found.append([player, team, stats, games])
	# One great night doesn't make a leader.
	if _goalies:
		found = found.filter(func(entry: Array) -> bool: return entry[3] >= most_games * 0.3)
	for entry: Array in found:
		rows.append(_row(entry[0], entry[1], entry[2], entry[3]))
	_build_cards(found)
	_hint.text = "Goalies with at least %d games." % ceili(most_games * 0.3) if _goalies and most_games > 0 else ""
	_table_view.numbers_first = true
	_table_view.set_rows(rows, "No games played yet.")


## The best in the four things people ask about first.
func _build_cards(found: Array) -> void:
	UiKit.clear(_cards)
	_cards.visible = not found.is_empty()
	var best := func(title: String, number: Callable, text: String) -> void:
		if found.is_empty():
			return
		var first: Array = found.reduce(func(a: Array, b: Array) -> Array: return a if number.call(a[2]) >= number.call(b[2]) else b)
		var value := text % number.call(first[2])
		StarCard.make(_cards, first[0], first[1], title, value.trim_prefix("0") if text == "%.3f" else value, func() -> void: player_opened.emit(first[0]))
	var count := func(key: String) -> Callable: return func(stats: Dictionary) -> int: return int(stats.get(key, 0))
	if _goalies:
		best.call("Save %", Player.save_percentage, "%.3f")
		best.call("Wins", count.call("w"), "%d")
		best.call("Shutouts", count.call("so"), "%d")
		best.call("Saves", count.call("sv"), "%d")
		return
	best.call("Points", func(stats: Dictionary) -> int: return int(stats.get("g", 0)) + int(stats.get("a", 0)), "%d")
	best.call("Goals", count.call("g"), "%d")
	best.call("Assists", count.call("a"), "%d")
	best.call("Plus-minus", count.call("pm"), "%+d")


func _row(player: Player, team: Team, stats: Dictionary, games: int) -> StatTable.Row:
	var cells: Array = [null, StatTable.name_cell(player), team, player.position]
	if _goalies:
		cells.append_array([games, int(stats.get("w", 0)), int(stats.get("sv", 0)), int(stats.get("ga", 0)), int(stats.get("so", 0)), Player.save_percentage(stats)])
	else:
		for column: Array in SKATER_COLUMNS:
			cells.append(int(stats.get(column[1], 0)) if column[1] != "" else int(stats.get("g", 0)) + int(stats.get("a", 0)))
		var seconds := int(stats.get("toi", 0)) / games
		cells.append({"text": "%d:%02d" % [seconds / 60, seconds % 60], "sort": seconds})
	return StatTable.row(cells, player, team == league.user_team)
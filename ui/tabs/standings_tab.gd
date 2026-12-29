class_name StandingsTab
extends HubTab
## The league table: everyone together, or split by conference or division.

var _views: Array[String] = ["League"]
var _view := 0
var _cards: HBoxContainer
var _table_view: StatTable


func _ready() -> void:
	for what: String in ["conference", "division"]:
		if _groups(what).size() > 1:
			_views.append(what.capitalize())
	if Playoffs.has_wild_cards(league):
		_views.append("Wild card")
	var bar := _head("Standings")
	if _views.size() > 1:
		UiKit.segments(bar, _views, 0, func(index: int) -> void:
			_view = index
			refresh())
	_cards = UiKit.row(self, UiKit.SPACE)
	_table_view = _table(self, [
		StatTable.col("", 36, {"tip": "Place"}), StatTable.col("Team", 190, {"left": true, "grow": 3.0}), StatTable.col("Division", 90, {"left": true, "grow": 1.0, "extra": true}),
		StatTable.col("GP", 44, {"tip": "Games played"}), StatTable.col("W", 40, {"tip": "Wins"}), StatTable.col("L", 40, {"tip": "Losses"}), StatTable.col("OTL", 46, {"tip": "Losses in overtime or a shootout"}),
		StatTable.col("PTS", 48, {"tip": "Points"}), StatTable.col("PTS%", 58, {"kind": "share", "tip": "Share of the points it could have won"}), StatTable.col("GF", 46, {"tip": "Goals for"}), StatTable.col("GA", 46, {"tip": "Goals against"}),
		StatTable.col("DIFF", 52, {"kind": "signed", "tip": "Goal difference"}), StatTable.col("Last 10", 178), StatTable.col("Streak", 60, {"tip": "W3 means three wins in a row"})])
	_table_view.row_chosen.connect(func(team: Team) -> void: team_opened.emit(team))


func _groups(what: String) -> Array[String]:
	var found: Array[String] = []
	for team in league.teams:
		var group := str(team.get(what))
		if group != "" and not group in found:
			found.append(group)
	return found


func refresh() -> void:
	var table := league.standings()
	var results := TeamForm.everyone(league)
	var rows: Array[StatTable.Row] = []
	if _view == 0:
		_add(rows, table, results)
	elif _views[_view] == "Wild card":
		_add_wild_cards(rows, table, results)
	else:
		var what := _views[_view].to_lower()
		for group in _groups(what):
			rows.append(StatTable.heading(group.to_upper()))
			_add(rows, table.filter(func(team: Team) -> bool: return str(team.get(what)) == group), results)
	_table_view.set_rows(rows)
	_build_cards(table, results)


## Who would get into the playoffs today: three from each division and two more from each conference.
func _add_wild_cards(rows: Array[StatTable.Row], table: Array[Team], results: Dictionary) -> void:
	for conference: Array in Playoffs.divisions_of(table):
		for division: Array in conference:
			rows.append(StatTable.heading((division[0] as Team).division.to_upper()))
			_add(rows, _as_teams(division.slice(0, 3)), results)
		var race := Playoffs.wild_card_race(conference, table)
		rows.append(StatTable.heading("%s WILD CARDS" % (race[0] as Team).conference.to_upper()))
		_add(rows, _as_teams(race.slice(0, 2)), results)
		rows.append(StatTable.heading("%s, OUTSIDE THE PLAYOFFS" % (race[0] as Team).conference.to_upper()))
		_add(rows, _as_teams(race.slice(2)), results)


static func _as_teams(list: Array) -> Array[Team]:
	var teams: Array[Team] = []
	teams.assign(list)
	return teams


## The teams that stand out so far.
func _build_cards(table: Array[Team], results: Dictionary) -> void:
	UiKit.clear(_cards)
	var played := table.filter(func(team: Team) -> bool: return team.games_played() > 0)
	_cards.visible = not played.is_empty()
	if played.is_empty():
		return
	var card := func(title: String, score: Callable, text: String) -> void:
		var best: Team = played.reduce(func(a: Team, b: Team) -> Team: return a if score.call(a) >= score.call(b) else b)
		StarCard.make_team(_cards, best, title, text % absf(score.call(best)), func() -> void: team_opened.emit(best))
	card.call("First place", func(team: Team) -> float: return team.points(league.rules) - table.find(team) * 0.001, "%.0f pts")
	card.call("Most goals a game", func(team: Team) -> float: return team.count("gf") / float(team.games_played()), "%.1f")
	card.call("Fewest against", func(team: Team) -> float: return -team.count("ga") / float(team.games_played()), "%.1f")
	card.call("Wins in the last 10", func(team: Team) -> float: return (results[team.id] as Array).slice(-10).count("W"), "%.0f")


func _add(rows: Array[StatTable.Row], teams: Array[Team], results: Dictionary) -> void:
	for i in teams.size():
		var team := teams[i]
		var games := team.games_played()
		var latest: Array = results[team.id]
		var best := games * int(league.rules["points_win"])
		var streak := TeamForm.streak(latest)
		rows.append(StatTable.row([
			i + 1, team, team.division, games, team.count("w"), team.count("l"), team.count("otl"), team.points(league.rules),
			team.points(league.rules) / float(best) if best > 0 else null, team.count("gf"), team.count("ga"), team.count("gf") - team.count("ga"),
			latest.slice(-10), {"text": streak, "color": StatTable.result_color(streak.left(1)), "sort": int(streak.substr(1)) * (1 if streak.begins_with("W") else -1)}],
			team, team == league.user_team))
class_name WorldTab
extends HubTab
## The leagues outside the main one: the list on the left, and on the right one league's standings, leaders, players,
## playoffs and past winners.

enum View { STANDINGS, SCORERS, GOALIES, PLAYERS, PLAYOFFS, WINNERS }
const VIEWS: Array[String] = ["Standings", "Scorers", "Goalies", "Players", "Playoffs", "Past winners"]
## How many of the best now, and of the best later, are listed from all leagues together.
const MOST_PLAYERS := 120

## The league on show, or null for all of them together.
var _shown: WorldLeague
var _view := View.STANDINGS
var _list: StatTable
var _title: Label
var _under: Label
var _about: Label
var _views: HBoxContainer
var _cards: HBoxContainer
var _table_view: StatTable


func _ready() -> void:
	var bar := _head("World")
	_views = UiKit.segments(bar, VIEWS, 0, func(index: int) -> void:
		_view = index as View
		refresh()
		_table_view.scroll_to_top())
	var halves := UiKit.row(self, UiKit.SPACE)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = _table(halves, [StatTable.col("League", 190, {"left": true, "grow": 1.0, "fixed": true}), StatTable.col("", 76, {"fixed": true})])
	_list.custom_minimum_size.x = 322
	_list.size_flags_horizontal = Control.SIZE_FILL
	_list.keeps_selection = true
	_list.fills = false
	_list.row_chosen.connect(func(data: Variant) -> void:
		office.go_to("World", data))
	var right := UiKit.column(halves)
	var words := UiKit.panel(right)
	words.add_theme_constant_override("separation", 0)
	_title = UiKit.short_label(words, "", UiKit.HEADING)
	_title.add_theme_font_override("font", UiKit.head_font)
	_under = UiKit.short_label(words, "", UiKit.SMALL, UiKit.MUTED)
	_about = UiKit.paragraph(words, "", UiKit.SMALL)
	_cards = UiKit.row(right, UiKit.SPACE)
	_table_view = _table(right, [])
	_table_view.row_chosen.connect(func(data: Variant) -> void:
		if data is Player:
			player_opened.emit(data)
		else:
			team_opened.emit(data))


## Opens a league's page, or the list of everyone when `about` is "all". Without either, the user's farm league.
func open(about: Variant) -> void:
	if league.world == null:
		return
	if about is WorldLeague:
		_shown = about
	elif about is String and about == "all":
		_shown = null
	elif _shown == null:
		var farm := league.world.farm_of(league.user_team)
		_shown = league.world.league_of(farm) if farm else league.world.leagues[0]
	_table_view.scroll_to_top()


func refresh() -> void:
	if league.world == null:
		_title.text = "This league has no other leagues around it."
		_views.visible = false
		return
	league.world.sync(league)
	_fill_list()
	_views.visible = _shown != null
	UiKit.clear(_cards)
	if _shown == null:
		_title.text = "The best players of all leagues"
		_under.text = "Click a heading to sort, for example by potential or by age."
		_about.text = "Everyone here plays outside the %s. \"Rights\" says which of its teams he belongs to, if any." % league.name
		_fill_players(_best_of_all())
		return
	_title.text = _shown.name
	_under.text = "%s   |   ages %d to %d   |   %d games   |   playing for the %s" % [
		", ".join(_shown.countries.map(league.world.people.country_name)), _shown.youngest, _shown.oldest, _shown.games, _shown.trophy]
	_about.text = _shown.about
	_build_cards()
	match _view:
		View.STANDINGS:
			_fill_standings()
		View.SCORERS:
			_fill_skaters()
		View.GOALIES:
			_fill_goalies()
		View.PLAYERS:
			_fill_players(_players())
		View.PLAYOFFS:
			_fill_playoffs()
		View.WINNERS:
			_fill_winners()


func _fill_list() -> void:
	var rows: Array[StatTable.Row] = [StatTable.row([{"text": "Best players of all leagues"}, null], "all", _shown == null)]
	for grown: bool in [true, false]:
		rows.append(StatTable.heading("PROFESSIONALS" if grown else "JUNIORS, COLLEGE AND SCHOOL"))
		var part := league.world.leagues.filter(func(world_league: WorldLeague) -> bool: return world_league.is_pro() == grown)
		part.sort_custom(func(a: WorldLeague, b: WorldLeague) -> bool:
			return a.kind == "farm" if (a.kind == "farm") != (b.kind == "farm") else a.id < b.id)
		for world_league: WorldLeague in part:
			rows.append(StatTable.row([{"text": world_league.name, "tip": world_league.name}, {"text": "/".join(world_league.countries), "color": UiKit.MUTED}], world_league, world_league == _shown))
	_list.set_rows(rows)


## Who leads the table, scores the most and stops the most.
func _build_cards() -> void:
	var first := _shown.standings()[0]
	_cards.visible = first.played > 0
	if not _cards.visible:
		return
	if _shown.champion != "":
		first = _shown.team_by_id(_shown.champion)
	StarCard.make_team(_cards, first, "Champion" if _shown.champion != "" else "First place", first.record_text(), func() -> void: team_opened.emit(first))
	for what: String in ["points", "sv_pct"]:
		for player in _shown.leaders(what, 1):
			league.world.fill_in(league, player)
			var value := ("%.3f" % WorldLeague.number(player, what)).trim_prefix("0") if what == "sv_pct" else "%d pts" % WorldLeague.number(player, what)
			StarCard.make(_cards, player, league.world.club_of(player), "Top goalie" if what == "sv_pct" else "Top scorer", value, func() -> void: player_opened.emit(player))


func _fill_standings() -> void:
	var is_farm := _shown.kind == "farm"
	_table_view.set_columns([
		StatTable.col("", 36, {"tip": "Place", "fixed": true}), StatTable.col("Team", 180, {"left": true, "grow": 3.0}),
		StatTable.col("Farm of" if is_farm else "", 76 if is_farm else 0, {"left": true, "short": true, "tip": "The team it develops players for"}),
		StatTable.col("GP", 44, {"tip": "Games played"}), StatTable.col("W", 40, {"tip": "Wins"}), StatTable.col("L", 40, {"tip": "Losses"}), StatTable.col("OTL", 46, {"tip": "Losses in overtime or a shootout"}),
		StatTable.col("PTS", 48, {"tip": "Points"}), StatTable.col("GF", 46, {"tip": "Goals for", "extra": true}), StatTable.col("GA", 46, {"tip": "Goals against", "extra": true}),
		StatTable.col("DIFF", 52, {"kind": "signed", "tip": "Goal difference"}), StatTable.col("Last 10", 178, {"extra": true})])
	var rows: Array[StatTable.Row] = []
	for team in _shown.standings():
		var parent := league.team_by_id(team.parent) if team.parent != "" else null
		rows.append(StatTable.row([rows.size() + 1, team, parent, team.played, team.count("w"), team.count("l"), team.count("otl"), team.table_points(),
			team.count("gf"), team.count("ga"), team.count("gf") - team.count("ga"), Array(team.recent.split("", false))], team, team.parent == league.user_team.id))
	_table_view.set_rows(rows)


## The columns every list of players starts with.
func _who_columns(more: Array[Dictionary]) -> void:
	var columns: Array[Dictionary] = [
		StatTable.col("", 40, {"fixed": true}), StatTable.col("Player", 150, {"left": true, "grow": 3.0}), StatTable.col("Pos", 42, {"left": true}), StatTable.col("Age", 42),
		StatTable.col("From", 52, {"left": true, "tip": "His country"}), StatTable.col("Club", 76, {"left": true})]
	columns.append_array(more)
	columns.append(StatTable.col("Rights", 66, {"left": true, "short": true, "tip": "The team in the %s he belongs to" % league.name}))
	_table_view.set_columns(columns)
	_table_view.numbers_first = true


func _who(player: Player) -> Array:
	return [null, StatTable.name_cell(player), player.position, player.age, {"text": player.nationality, "tip": "%s, %s" % [player.hometown, league.world.people.country_name(player.nationality)]},
		club_cell(league.world.club_of(player))]


## A club by its three letters.
static func club_cell(club: WorldTeam) -> Variant:
	if club == null:
		return null
	return {"text": club.code, "icon": UiKit.team_picture(club), "in_color": true, "link": club, "tip": club.full_name()}


func _rows_of(players: Array[Player], numbers: Callable) -> void:
	var rights := _rights()
	var rows: Array[StatTable.Row] = []
	for player in players:
		var team: Team = rights.get(player.id)
		rows.append(StatTable.row(_who(player) + (numbers.call(player) as Array) + [team], player, team == league.user_team))
	_table_view.set_rows(rows, "No games played yet.")


## Whom everybody belongs to, by player id.
func _rights() -> Dictionary:
	var owners := {}
	for team in league.teams:
		for player in team.everyone():
			owners[player.id] = team
	return owners


func _fill_skaters() -> void:
	_who_columns([StatTable.col("GP", 46, {"tip": "Games played"}), StatTable.col("G", 46, {"tip": "Goals"}), StatTable.col("A", 46, {"tip": "Assists"}), StatTable.col("PTS", 52, {"tip": "Points"})])
	_rows_of(_shown.leaders("points", 100), func(player: Player) -> Array:
		var line := player.club_stats
		return [int(line.get("gp", 0)), int(line.get("g", 0)), int(line.get("a", 0)), int(WorldLeague.number(player, "points"))])


func _fill_goalies() -> void:
	_who_columns([StatTable.col("GP", 46, {"tip": "Games played"}), StatTable.col("W", 46, {"tip": "Wins"}), StatTable.col("GA", 50, {"tip": "Goals against"}), StatTable.col("SO", 46, {"tip": "Shutouts"}),
		StatTable.col("SV%", 60, {"kind": "share", "tip": "Share of shots saved"})])
	_rows_of(_shown.leaders("sv_pct", 100), func(player: Player) -> Array:
		var line := player.club_stats
		return [int(line.get("gp", 0)), int(line.get("w", 0)), int(line.get("ga", 0)), int(line.get("so", 0)), Player.save_percentage(line)])


func _fill_players(players: Array[Player]) -> void:
	_who_columns([StatTable.col("OVR", 54, {"kind": "rating", "tip": "Overall"}), StatTable.col("POT", 64, {"tip": "Potential: what the scouts expect him to become"}), StatTable.col("This season", 150, {"left": true, "fixed": true})])
	_table_view.sort_by(6)
	_rows_of(players, func(player: Player) -> Array:
		return [player.overall(), StatTable.potential(player), {"text": WorldLeague.stat_text(player) if int(player.club_stats.get("gp", 0)) > 0 else "", "color": UiKit.MUTED}])


func _players() -> Array[Player]:
	var all: Array[Player] = []
	for team in _shown.teams:
		team.count_games()
		all.append_array(team.roster)
	return all


## The best now and the best later.
func _best_of_all() -> Array[Player]:
	var now: Array = []
	var later: Array = []
	for player in league.world.everyone():
		now.append([player.overall(), player.id, player])
		later.append([player.seen_potential(), player.id, player])
	var chosen := {}
	for list: Array in [now, later]:
		list.sort()
		for entry: Array in list.slice(-MOST_PLAYERS):
			chosen[entry[2]] = true
			league.world.club_of(entry[2]).count_games()
	var found: Array[Player] = []
	found.assign(chosen.keys())
	return found


func _fill_playoffs() -> void:
	_table_view.numbers_first = false
	_table_view.set_columns([StatTable.col("Winner so far", 180, {"left": true, "grow": 1.0, "fixed": true}), StatTable.col("Games", 70, {"fixed": true}), StatTable.col("Against", 180, {"left": true, "grow": 1.0, "fixed": true})])
	var rows: Array[StatTable.Row] = []
	for i in range(_shown.bracket.size() - 1, -1, -1):
		var is_final: bool = _shown.bracket[i].size() == 1
		rows.append(StatTable.heading("FINAL" if is_final else ("SEMIFINALS" if _shown.bracket[i].size() == 2 else "FIRST ROUND")))
		for series: Dictionary in _shown.bracket[i]:
			var ahead := 0 if series["wins"][0] >= series["wins"][1] else 1
			rows.append(StatTable.row([_shown.team_by_id(series["teams"][ahead]), "%d - %d" % [series["wins"][ahead], series["wins"][1 - ahead]], _shown.team_by_id(series["teams"][1 - ahead])]))
	_table_view.set_rows(rows, "The best %d teams play for the %s after the regular season." % [_shown.playoff_teams, _shown.trophy])


func _fill_winners() -> void:
	_table_view.numbers_first = false
	_table_view.set_columns([
		StatTable.col("Season", 84, {"left": true}), StatTable.col("Champion", 150, {"left": true, "grow": 1.0}), StatTable.col("Runner-up", 150, {"left": true, "grow": 1.0}),
		StatTable.col("Top scorer", 170, {"left": true, "grow": 1.0}), StatTable.col("Top goalie", 170, {"left": true, "grow": 1.0})])
	var rows: Array[StatTable.Row] = []
	for i in range(_shown.history.size() - 1, -1, -1):
		var season := _shown.history[i]
		var cells: Array = [league.season_text(int(season["year"])), _shown.team_by_id(season["champion"]), _shown.team_by_id(season["runner_up"])]
		for award: String in ["scorer", "goalie"]:
			var who: Dictionary = season.get(award, {})
			cells.append({"text": who["name"], "tip": who["text"], "link": league.player_by_id(int(who["id"]))} if not who.is_empty() else null)
		rows.append(StatTable.row(cells))
	_table_view.set_rows(rows, "Nobody has won it yet.")
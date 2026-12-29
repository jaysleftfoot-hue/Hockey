class_name HistoryTab
extends HubTab
## Past champions, award winners and the best careers.

const COUNT := 100

var _banners: BannerRow
var _seasons: StatTable
var _awards: StatTable
var _careers: StatTable
var _awards_title: Label
var _season_shown := {}


func _ready() -> void:
	_head("History")
	_banners = BannerRow.new()
	_banners.league = league
	_banners.season_chosen.connect(func(season: Dictionary) -> void:
		_seasons.choose(season)
		_show_awards(season))
	add_child(_banners)
	_seasons = _table(self, [
		StatTable.col("Season", 80, {"left": true}), StatTable.col("Champion", 150, {"left": true, "grow": 1.0}), StatTable.col("Beat in the final", 150, {"left": true, "grow": 1.0}),
		StatTable.col("Best record", 150, {"left": true, "grow": 1.0}), StatTable.col("Your team", 150, {"left": true, "grow": 1.0}), StatTable.col("Your record", 90), StatTable.col("Place", 60)])
	_seasons.keeps_selection = true
	_seasons.row_chosen.connect(_show_awards)
	var halves := UiKit.row(self, UiKit.SPACE)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := UiKit.column(halves, 4)
	left.size_flags_stretch_ratio = 1.4
	_awards_title = UiKit.panel_title(left, "Awards").get_child(1)
	_awards = _table(left, [
		StatTable.col("Award", 150, {"left": true, "grow": 0.6, "fixed": true}), StatTable.col("Winner", 130, {"left": true, "grow": 0.8, "fixed": true}),
		StatTable.col("Team", 74, {"left": true, "short": true, "fixed": true}), StatTable.col("Season stats", 170, {"left": true, "grow": 1.0, "fixed": true})])
	var right := UiKit.column(halves, 4)
	UiKit.panel_title(right, "Career leaders")
	_careers = _table(right, [
		StatTable.col("", 36, {"fixed": true}), StatTable.col("Player", 130, {"left": true, "grow": 1.0}), StatTable.col("GP", 48, {"tip": "Games played"}),
		StatTable.col("G", 46, {"tip": "Goals"}), StatTable.col("A", 46, {"tip": "Assists"}), StatTable.col("PTS", 50, {"tip": "Points"})])
	_careers.numbers_first = true
	_careers.row_chosen.connect(func(player: Player) -> void: player_opened.emit(player))
	_careers.sort_by(5)


func refresh() -> void:
	_banners.queue_redraw()
	_seasons.visible = not league.history.is_empty()
	var rows: Array[StatTable.Row] = []
	for i in range(league.history.size() - 1, -1, -1):
		var season := league.history[i]
		rows.append(StatTable.row([
			league.season_text(int(season["year"])), _team_cell(season["champion"]), _team_cell(season["runner_up"]), _team_cell(season["best_record"]), _team_cell(season["user_team"]), season["user_record"],
			{"text": Owner.ordinal(int(season["user_place"])), "sort": int(season["user_place"])} if int(season["user_place"]) > 0 else null], season, season["champion_id"] == league.user_team.id))
	_seasons.set_rows(rows, "No season has finished yet.")
	_seasons.size_flags_stretch_ratio = clampf(0.13 + rows.size() * 0.07, 0.2, 0.6)
	if not league.history.is_empty():
		if not _season_shown in league.history:
			_season_shown = league.history[-1]
		_seasons.choose(_season_shown)
		_show_awards(_season_shown)
	else:
		_awards.set_rows([], "Awards are given after the playoffs.")
	_fill_careers()


## History keeps names, so a team that still has the same name can be opened.
func _team_cell(title: String) -> Variant:
	for team in league.teams:
		if team.full_name() == title:
			return team
	return title


func _show_awards(season: Dictionary) -> void:
	_season_shown = season
	var rows: Array[StatTable.Row] = []
	for award: Dictionary in season["awards"]:
		var team := league.team_by_id(str(award["team"]))
		rows.append(StatTable.row([award["award"], award["player"], team if team else str(award["team"]), award["line"]], null, team == league.user_team))
	_awards.set_rows(rows)
	_awards_title.text = ("Awards " + league.season_text(int(season["year"]))).to_upper()


func _fill_careers() -> void:
	var entries: Array = []
	for team in league.teams:
		for player in team.everyone():
			if not player.is_goalie() and (player.stat("gp") > 0 or not player.career.is_empty()):
				entries.append([player, player.career_totals()])
	for player in league.retired:
		if player["position"] != "G":
			entries.append([player["name"], player])
	var points := func(totals: Dictionary) -> int: return int(totals.get("g", 0)) + int(totals.get("a", 0))
	entries.sort_custom(func(a: Array, b: Array) -> bool: return points.call(a[1]) > points.call(b[1]))
	var rows: Array[StatTable.Row] = []
	for entry: Array in entries.slice(0, COUNT):
		var totals: Dictionary = entry[1]
		var who: Variant = entry[0] if entry[0] is Player else {"text": entry[0], "note": "retired", "note_color": UiKit.MUTED}
		rows.append(StatTable.row([null, who, int(totals.get("gp", 0)), int(totals.get("g", 0)), int(totals.get("a", 0)), points.call(totals)], entry[0] if entry[0] is Player else null))
	_careers.set_rows(rows, "Nobody has played yet.")
class_name RosterTab
extends HubTab
## A team's page: how it is doing and all its players, by their stats or their ratings.

const SHORT_RATINGS := {
	"skating": "SKA", "shooting": "SHO", "passing": "PAS", "puck_handling": "PUC", "checking": "CHE", "defense": "DEF", "faceoffs": "FAC",
	"reflexes": "REF", "positioning": "POS", "rebounds": "REB",
}

var _choice: OptionButton
var _hero: TeamHero
var _facts: HBoxContainer
var _spotlight: Spotlight
var _table_view: StatTable
var _hint: Label
var _name: Button
var _by_ratings := false


func _ready() -> void:
	_hero = TeamHero.make(self, 124, 16, 12)
	_hero.crest_spots = [0.8]
	var column := UiKit.column(_hero.body, 6)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var bar := UiKit.row(column, 14)
	_name = UiKit.big_name(bar, "", func() -> void: pass, 34)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.focus_mode = Control.FOCUS_NONE
	_choice = _team_choice(bar, func(index: int) -> void: team_opened.emit(_choice.get_item_metadata(index)))
	UiKit.segments(bar, ["Stats", "Ratings"], 0, func(index: int) -> void:
		_by_ratings = index == 1
		_set_columns()
		refresh())
	_facts = UiKit.row(column, 24)
	var row := UiKit.row(self, UiKit.SPACE)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table_view = _table(row, [])
	_table_view.row_chosen.connect(func(player: Player) -> void: player_opened.emit(player))
	_spotlight = Spotlight.make(row, league, _table_view)
	_hint = UiKit.paragraph(self, "", UiKit.TINY, UiKit.MUTED)
	_set_columns()


func open(about: Variant) -> void:
	_choose_team(_choice, about if about is Team else league.user_team)
	_table_view.scroll_to_top()


func _set_columns() -> void:
	var columns: Array[Dictionary] = [
		StatTable.col("#", 34, {"tip": "Number"}), StatTable.col("Player", 150, {"left": true, "grow": 3.0}),
		StatTable.col("Pos", 40, {"left": true, "tip": "Position"}), StatTable.col("Hand", 48, {"left": true, "tip": "The side a skater shoots from, or the hand a goalie catches with"}),
		StatTable.col("Age", 42), StatTable.col("OVR", 50, {"kind": "rating", "tip": "Overall"}), StatTable.col("POT", 58, {"tip": "Potential: what the scouts expect him to become"}),
	]
	if _by_ratings:
		for key: String in Player.SKATER_RATINGS + Player.GOALIE_RATINGS:
			columns.append(StatTable.col(SHORT_RATINGS[key], 48, {"kind": "rating", "tip": key.capitalize(), "grow": 0.3}))
		columns.append(SenseRows.column())
	else:
		columns.append_array([
			StatTable.col("Salary", 76, {"kind": "money", "grow": 0.5}), StatTable.col("Years", 58, {"tip": "Years left. +3 means a new three-year deal follows"}),
			StatTable.col("GP", 42, {"tip": "Games played"}), StatTable.col("G", 38, {"tip": "Goals"}), StatTable.col("A", 38, {"tip": "Assists"}), StatTable.col("PTS", 44, {"tip": "Points"}),
			StatTable.col("+/-", 44, {"kind": "signed", "extra": true, "tip": "Goals for minus goals against while he was on the ice at even strength"}),
			StatTable.col("TOI", 52, {"extra": true, "tip": "Ice time per game"}),
			StatTable.col("SV%", 52, {"kind": "share", "tip": "Share of shots saved"})])
	_table_view.set_columns(columns)
	_hint.text = "Click a player to see his page, or a heading to sort. " + ("Point at a heading to see which rating it is." if _by_ratings else "Between seasons, the stats are last season's.")


func refresh() -> void:
	var team: Team = _choice.get_selected_metadata()
	_build_facts(team)
	var rows: Array[StatTable.Row] = []
	if league.phase == League.RESIGNING:
		var expired := team.everyone().filter(func(player: Player) -> bool: return player.contract_years <= 0)
		if not expired.is_empty():
			rows.append(StatTable.heading("EXPIRED CONTRACTS"))
			for player: Player in expired:
				rows.append(_row(player))
	for list: Array in [team.roster, team.reserves]:
		var limit := int(league.rules["roster_max" if list == team.roster else "reserve_max"])
		rows.append(StatTable.heading("%s  (%d OF %d)" % ["ACTIVE ROSTER" if list == team.roster else "RESERVES", list.size(), limit]))
		for position in Player.POSITIONS:
			for player in Team.sorted_at(list, position):
				if league.phase != League.RESIGNING or player.contract_years > 0:
					rows.append(_row(player))
	_table_view.set_rows(rows)
	var best := team.everyone()
	best.sort_custom(func(a: Player, b: Player) -> bool: return a.overall() > b.overall())
	_spotlight.show_one_of(best)


func _build_facts(team: Team) -> void:
	UiKit.clear(_facts)
	_hero.show_teams([team], team)
	_name.text = team.full_name().to_upper()
	_name.resized.emit()
	RatingBadge.make(_facts, str(team.overall()), team.overall(), "", UiKit.HEADING).tooltip_text = "Team overall"
	var results: Array = TeamForm.everyone(league)[team.id]
	if not results.is_empty():
		_fact("Record", team.record_text())
		_fact("Place", Owner.ordinal(TeamForm.place(league, team)))
		var form := UiKit.column(_facts, 3)
		form.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		UiKit.caption(form, "Last 10", Color(1, 1, 1, 0.85))
		FormStrip.make(form, results)
	_fact("Strength", "%s of %d" % [Owner.ordinal(team.rank + 1), league.teams.size()])
	_fact("Outlook", team.direction.capitalize())
	_fact("Prospects", Owner.ordinal(TeamLevels.prospect_place(league, team)))
	if team.coach:
		_fact("Coach", str(team.coach.overall()))
		_facts.get_child(-1).tooltip_text = "%s, %d years old. Tactics %d, teaching %d, motivation %d." % [team.coach.name, team.coach.age, team.coach.tactics, team.coach.teaching, team.coach.motivation]
	if int(league.rules["salary_cap"]) <= 0:
		return
	var money := UiKit.column(_facts, 5)
	money.alignment = BoxContainer.ALIGNMENT_CENTER
	var space := league.cap_space(team)
	UiKit.short_label(money, "Payroll %s of %s. %s %s." % [UiKit.money(league.payroll(team)), UiKit.money(league.salary_cap()), UiKit.money(absi(space)), "left" if space >= 0 else "over the cap"],
		UiKit.SMALL, Color.WHITE)
	Meter.make(money, league.payroll(team), league.salary_cap(), Color.WHITE if space >= 0 else UiKit.WARNING)


func _fact(title: String, value: String) -> void:
	var number := UiKit.fact(_facts, title, value, Color.WHITE)
	(number.get_parent().get_child(0) as Label).add_theme_color_override("font_color", Color(1, 1, 1, 0.85))


func _row(player: Player) -> StatTable.Row:
	var cells: Array = [player.number, StatTable.name_cell(player), player.position, player.hand(), player.age, player.overall(), StatTable.potential(player)]
	if _by_ratings:
		for key: String in Player.SKATER_RATINGS + Player.GOALIE_RATINGS:
			cells.append(int(player.rating(key)) if player.is_goalie() == (key in Player.GOALIE_RATINGS) else null)
		cells.append(SenseRows.cell(player))
		return StatTable.row(cells, player)
	var stats := _recent_stats(player)
	var years := {"text": str(player.contract_years) if player.contract_years > 0 else "0", "sort": player.contract_years}
	if player.contract_years <= 0:
		years["color"] = UiKit.WARNING
	if not player.extension.is_empty():
		years["text"] += "+%d" % int(player.extension["years"])
	var games := int(stats.get("gp", 0))
	cells.append_array([player.salary, years, games])
	if player.is_goalie():
		cells.append_array([null, null, null, null, null, Player.save_percentage(stats) if games > 0 else null])
	else:
		var seconds := int(stats.get("toi", 0)) / maxi(games, 1)
		cells.append_array([int(stats.get("g", 0)), int(stats.get("a", 0)), int(stats.get("g", 0)) + int(stats.get("a", 0)), int(stats.get("pm", 0)),
			{"text": "%d:%02d" % [seconds / 60, seconds % 60], "sort": seconds} if games > 0 else null, null])
	return StatTable.row(cells, player)
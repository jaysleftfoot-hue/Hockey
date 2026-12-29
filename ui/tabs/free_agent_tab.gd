class_name FreeAgentTab
extends HubTab
## Players without a team and what they ask for.

const GROUPS := {"Everyone": "", "Centers": "C", "Left wings": "LW", "Right wings": "RW", "Defense": "D", "Goalies": "G"}

var _wanted := ""
var _summary: Label
var _table_view: StatTable
var _spotlight: Spotlight


func _ready() -> void:
	var bar := _head("Free agents")
	UiKit.segments(bar, GROUPS.keys(), 0, func(index: int) -> void:
		_wanted = GROUPS.values()[index]
		refresh())
	_summary = UiKit.paragraph(bar, "", UiKit.SMALL, UiKit.MUTED)
	_summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var parts := UiKit.row(self, UiKit.SPACE)
	parts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table_view = _table(parts, [
		StatTable.col("Player", 170, {"left": true, "grow": 3.0}), StatTable.col("Pos", 44, {"left": true}), StatTable.col("Hand", 50, {"left": true, "tip": "The side a skater shoots from, or the hand a goalie catches with"}),
		StatTable.col("Age", 46), StatTable.col("OVR", 54, {"kind": "rating", "tip": "Overall"}), StatTable.col("POT", 64, {"tip": "Potential: what the scouts expect him to become"}), SenseRows.column(),
		StatTable.col("Asks for", 90, {"kind": "money", "grow": 0.5, "tip": "A year, for the length he likes best"}), StatTable.col("Years", 56, {"tip": "The length he likes best"}),
		StatTable.col("Last season", 130, {"grow": 0.6, "extra": true, "fixed": true}), StatTable.col("Your offer", 130, {"grow": 0.6})])
	_table_view.row_chosen.connect(func(player: Player) -> void: player_opened.emit(player))
	_table_view.sort_by(4)
	_spotlight = Spotlight.make(parts, league, _table_view)
	UiKit.paragraph(self, "Click a player to make him an offer.", UiKit.TINY, UiKit.MUTED)


func refresh() -> void:
	var team := league.user_team
	var text := "Your cap space: %s." % UiKit.money(league.cap_space(team)) if int(league.rules["salary_cap"]) > 0 else ""
	match league.phase:
		League.FREE_AGENCY:
			text += " Offers are answered when the day ends. Prices drop a little every day."
		League.DRAFT, League.RESIGNING:
			text += " Free agency opens after re-signing."
	_summary.text = text
	var rows: Array[StatTable.Row] = []
	for player in league.free_agents:
		if not _wanted in ["", player.position]:
			continue
		var years := Contracts.preferred_years(league, player)
		var bid := Contracts.bid_for(league, player)
		rows.append(StatTable.row([
			StatTable.name_cell(player), player.position, player.hand(), player.age, player.overall(), StatTable.potential(player), SenseRows.cell(player),
			Contracts.asking_price(league, player, team, years), years, _last_season(player),
			{"text": "%s x %d" % [UiKit.money(int(bid["salary"])), int(bid["years"])], "sort": int(bid["salary"]), "color": UiKit.GOOD} if not bid.is_empty() else null],
			player, not bid.is_empty()))
	_table_view.set_rows(rows, "Nobody is available right now.")
	_spotlight.show_one_of(_table_view.shown_data())


static func _last_season(player: Player) -> Variant:
	if player.career.is_empty():
		return null
	var season := player.career[-1]
	var stats: Dictionary = season["stats"]
	var games := int(stats.get("gp", 0))
	if player.is_goalie():
		return "%d GP, %s" % [games, ("%.3f" % Player.save_percentage(stats)).trim_prefix("0")]
	return "%d GP, %d PTS" % [games, int(stats.get("g", 0)) + int(stats.get("a", 0))]
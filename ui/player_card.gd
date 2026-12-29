class_name PlayerCard
extends HubTab
## A player's page: who he is, his ratings, contract, season and career, and what the GM can do with
## him right now. open() says which player.

## How much more than the asking price can be offered to win a free agent.
const RAISES := {"What he asks for": 1.0, "5% more": 1.05, "10% more": 1.1, "20% more": 1.2}

var player: Player

var _team: Team
## Where he plays outside the main league, or null.
var _club: WorldTeam
var _hero: TeamHero
var _ratings: VBoxContainer
var _middle: VBoxContainer
var _actions: VBoxContainer
var _problem: Label
var _career: StatTable
var _career_goalie := false


func _ready() -> void:
	_hero = TeamHero.make(self, 190, 0, 0)
	_hero.crest_spots = [0.6]
	var parts := UiKit.row(self, UiKit.SPACE)
	parts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ratings = UiKit.scroll(parts)
	(_ratings.get_parent() as Control).size_flags_stretch_ratio = 0.52
	var right := UiKit.column(parts)
	var halves := UiKit.row(right, UiKit.SPACE)
	_middle = UiKit.column(halves)
	_middle.size_flags_stretch_ratio = 1.25
	_actions = UiKit.column(halves)
	_career = _table(right, [])
	resized.connect(func() -> void: _hero.custom_minimum_size.y = clampf(size.y * 0.3, 160, 280))


func open(about: Variant) -> void:
	player = about
	_career.scroll_to_top()


func refresh() -> void:
	_team = league.team_of(player)
	_club = league.world.club_of(player) if league.world else null
	if _club:
		league.world.fill_in(league, player)
	for part: Node in [_hero.body, _ratings, _middle, _actions]:
		UiKit.clear(part)
	_build_top()
	_build_ratings(UiKit.panel(_ratings, "Ratings"))
	if _club:
		_build_club_season()
	if not _is_prospect() and (_club == null or int(_recent_stats(player).get("gp", 0)) > 0):
		_build_season()
	_build_progress()
	var box := UiKit.panel(_actions, "Draft" if _is_prospect() else "Contract")
	if _is_prospect():
		ScoutReport.make(UiKit.panel(_actions, "Scouting"), league, player, refresh)
	_build_contract(box)
	_problem = UiKit.paragraph(box, "", UiKit.SMALL, UiKit.WARNING)
	_problem.visible = false
	_middle.visible = _middle.get_child_count() > 0
	_build_career()


func _is_prospect() -> bool:
	return player in league.draft.prospects


func _build_top() -> void:
	var colors: Team = _team if _team else _club
	_hero.show_teams([colors], _team)
	var row := UiKit.row(_hero.body, 26)
	var picture := PortraitView.make(row, player, colors, 0, Portraits.Kind.HALF_TURNED)
	picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picture.size_flags_stretch_ratio = 0.3
	var names := UiKit.column(row, 0)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	if _club:
		names.add_theme_constant_override("separation", -3)
	UiKit.short_label(names, player.first_name, UiKit.HEADING, Color(1, 1, 1, 0.92)).add_theme_font_override("font", UiKit.label_font)
	var title := UiKit.big_name(names, player.last_name, func() -> void: pass, 58)
	title.tooltip_text = player.full_name()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.focus_mode = Control.FOCUS_NONE
	var home := "   |   From %s, %s" % [player.hometown, league.world.people.country_name(player.nationality)] if player.nationality != "" and league.world else ""
	UiKit.short_label(names, "%s   |   %d years old   |   %s %s%s" % [
		{"C": "Center", "LW": "Left wing", "RW": "Right wing", "D": "Defenseman", "G": "Goalie"}[player.position], player.age,
		"Catches" if player.is_goalie() else "Shoots", "left" if player.hand() == "L" else "right", home], UiKit.BODY + 1, Color.WHITE)
	if _team:
		_team_link(names, _team, _team.full_name() + ("" if player in _team.roster else " (reserves)"))
	elif _standing() != "":
		UiKit.label(names, _standing(), UiKit.BODY, Color.WHITE)
	if _club:
		_team_link(names, _club, "%s, %s" % [_club.full_name(), league.world.league_of(_club).name])
	if not player.is_healthy():
		_note(row, "Injured", player.injury.capitalize(), "back in %s" % UiKit.plural(player.injury_days, "day"), UiKit.BAD)
	if not player.drafted.is_empty():
		var pick := int(player.drafted["number"])
		_note(row, "Drafted", str(int(player.drafted["year"])), "round %d%s" % [int(player.drafted["round"]), ", pick %d" % pick if pick > 0 else ""])
	if player.number > 0 and _team:
		var number := UiKit.headline(row, str(player.number), 120, Color(1, 1, 1, 0.9))
		number.add_theme_font_override("font", UiKit.title_font)
		number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dials := UiKit.row(row, 10)
	RatingDial.make(dials, str(player.overall()), player.overall(), "Overall", 116)
	RatingDial.make(dials, player.potential_text(), player.seen_potential(), "Potential", 116)
	UiKit.row(row, 0).custom_minimum_size.x = 1


func _note(parent: Node, title: String, value: String, more: String, color := Color.WHITE) -> void:
	var both := UiKit.fact(parent, title, value, color).get_parent()
	(both as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(both.get_child(0) as Label).add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	UiKit.label(both, more, UiKit.SMALL, Color.WHITE)


func _standing() -> String:
	if player in league.free_agents:
		return "Free agent"
	if _is_prospect():
		return "Draft class of %d" % league.draft.year
	return "" if _club else "No longer in the league"


func _build_ratings(box: VBoxContainer) -> void:
	box.add_theme_constant_override("separation", 2)
	Attributes.build(box, player, Attributes.usual(league, player.position), 30 if size.y > 620.0 else 24, _is_prospect())
	if not _is_prospect() or SenseRows.is_known(player):
		SenseRows.build(box, player, SenseRows.usual(league, player.position), 30 if size.y > 620.0 else 24)
	UiKit.paragraph(box, "The lines on the bars are what is usual for his position.", UiKit.TINY, UiKit.MUTED)
	if not player.career.is_empty() and int(player.career[-1]["year"]) < league.year:
		var change := player.overall() - int(player.career[-1]["overall"])
		if change != 0:
			UiKit.label(box, "%+d overall since %s" % [change, league.season_text(int(player.career[-1]["year"]))], UiKit.SMALL, UiKit.GOOD if change > 0 else UiKit.WARNING)
	if _is_prospect():
		UiKit.paragraph(box, "Your scouts find out his ratings one by one.", UiKit.SMALL, UiKit.MUTED)


func _build_season() -> void:
	var stats := _recent_stats(player)
	var is_old := player.stats.is_empty() and not stats.is_empty()
	var box := UiKit.panel(_middle, "Last season, %s" % league.season_text(int(player.career[-1]["year"])) if is_old else "This season")
	var games := int(stats.get("gp", 0))
	if games == 0:
		UiKit.paragraph(box, "He hasn't played.", UiKit.SMALL, UiKit.MUTED)
		return
	var facts := GridContainer.new()
	facts.columns = 5
	facts.add_theme_constant_override("h_separation", 32)
	facts.add_theme_constant_override("v_separation", 6)
	box.add_child(facts)
	UiKit.fact(facts, "Games", str(games))
	if player.is_goalie():
		UiKit.fact(facts, "Wins", str(int(stats.get("w", 0))))
		UiKit.fact(facts, "Save %", ("%.3f" % Player.save_percentage(stats)).trim_prefix("0"))
		UiKit.fact(facts, "Goals against", "%.2f" % (float(stats.get("ga", 0)) / games))
		UiKit.fact(facts, "Shutouts", str(int(stats.get("so", 0))))
		return
	UiKit.fact(facts, "Goals", str(int(stats.get("g", 0))))
	UiKit.fact(facts, "Assists", str(int(stats.get("a", 0))))
	UiKit.fact(facts, "Points", str(int(stats.get("g", 0)) + int(stats.get("a", 0))))
	var balance := int(stats.get("pm", 0))
	UiKit.fact(facts, "+/-", "%+d" % balance if balance != 0 else "0")
	UiKit.fact(facts, "Shots", str(int(stats.get("s", 0))))
	UiKit.fact(facts, "Hits", str(int(stats.get("hit", 0))))
	UiKit.fact(facts, "Blocks", str(int(stats.get("blk", 0))))
	UiKit.fact(facts, "Penalties", "%d min" % int(stats.get("pim", 0)))
	var seconds := int(stats.get("toi", 0)) / games
	UiKit.fact(facts, "Ice time", "%d:%02d" % [seconds / 60, seconds % 60])


func _build_club_season() -> void:
	var world_league := league.world.league_of(_club)
	var box := UiKit.panel(_middle, "This season, %s" % world_league.name)
	_club.count_games()
	var line := player.club_stats
	if int(line.get("gp", 0)) == 0:
		UiKit.paragraph(box, "He hasn't played for %s yet." % _club.full_name(), UiKit.SMALL, UiKit.MUTED)
		return
	var facts := UiKit.row(box, 32)
	UiKit.fact(facts, "Games", "%d of %d" % [int(line["gp"]), _club.played])
	if player.is_goalie():
		UiKit.fact(facts, "Wins", str(int(line.get("w", 0))))
		UiKit.fact(facts, "Save %", ("%.3f" % Player.save_percentage(line)).trim_prefix("0"))
		UiKit.fact(facts, "Shutouts", str(int(line.get("so", 0))))
		return
	UiKit.fact(facts, "Goals", str(int(line.get("g", 0))))
	UiKit.fact(facts, "Assists", str(int(line.get("a", 0))))
	UiKit.fact(facts, "Points", str(int(WorldLeague.number(player, "points"))))


## His overall from season to season, once there is more than one.
func _build_progress() -> void:
	var values: Array[float] = []
	var years: Array[String] = []
	for season in player.career:
		values.append(int(season["overall"]))
		years.append(league.season_text(int(season["year"])))
	if player.career.is_empty() or int(player.career[-1]["year"]) != league.year:
		values.append(player.overall())
		years.append(league.season_text())
	if values.size() > 1:
		TrendChart.make(UiKit.panel(_ratings, "Overall by season"), values, years, UiKit.TEAM_MARK, 96)


func _build_contract(box: VBoxContainer) -> void:
	if _is_prospect():
		_build_draft(box)
		return
	if player.contract_years > 0:
		UiKit.headline(box, Contracts.deal_text(player.salary, player.contract_years), UiKit.TITLE)
	elif _team:
		UiKit.label(box, "His contract has run out.", UiKit.BODY, UiKit.WARNING)
	if not player.extension.is_empty():
		UiKit.paragraph(box, "Then %s" % Contracts.deal_text(int(player.extension["salary"]), int(player.extension["years"])))
	if _team == null:
		if player in league.free_agents or league.world and league.world.can_sign(league, player):
			_build_signing(box)
		elif _club:
			UiKit.paragraph(box, "He can sign with a team once he is %d, or be drafted at %d." % [int(league.world.settings["sign_age"]), WorldYear.DRAFT_AGE], UiKit.SMALL, UiKit.MUTED)
	elif _team == league.user_team:
		_build_own_actions(box)
	else:
		_build_trade(box)


func _build_draft(box: VBoxContainer) -> void:
	var pick := league.draft.on_the_clock()
	if league.phase != League.DRAFT or pick == null or pick.owner != league.user_team:
		UiKit.paragraph(box, "He can be chosen in the %d draft." % league.draft.year, UiKit.SMALL, UiKit.MUTED)
		return
	UiKit.main_button(box, "Draft him with pick %d" % pick.number, func() -> void:
		league.draft.choose(league, player)
		tab_wanted.emit("Draft")
		_done("You drafted %s." % player.full_name()))


func _build_trade(box: VBoxContainer) -> void:
	var reason := Trades.closed_reason(league)
	if reason == "":
		reason = Trades.untradeable_reason(league, player)
	if reason == "":
		UiKit.button(box, "Trade for him", func() -> void: trade_wanted.emit(player))
	else:
		UiKit.paragraph(box, reason, UiKit.SMALL, UiKit.MUTED)


## Lets the GM choose how many years to offer. Returns the drop-down, where item i is i + 1 years.
func _years_choice(box: VBoxContainer) -> OptionButton:
	var best := Contracts.preferred_years(league, player)
	var items: Array[String] = []
	for years in range(1, int(league.rules["max_contract_years"]) + 1):
		var price := Contracts.asking_price(league, player, league.user_team, years)
		items.append(Contracts.deal_text(price, years) + ("  (he likes this best)" if years == best else ""))
	var choice := UiKit.option(box, items, func(_index: int) -> void: pass)
	choice.clip_text = true
	choice.fit_to_longest_item = false
	choice.select(best - 1)
	return choice


func _build_own_actions(box: VBoxContainer) -> void:
	if Contracts.can_extend(league, player):
		UiKit.label(box, "New contract" + (", starting next season" if player.contract_years > 0 else ""), UiKit.TINY, UiKit.MUTED)
		var choice := _years_choice(box)
		UiKit.main_button(box, "Sign him", func() -> void:
			_try(Contracts.extend(league, _team, player, choice.selected + 1), "%s signed a new contract." % player.full_name()))
	var moves := HFlowContainer.new()
	moves.add_theme_constant_override("h_separation", 6)
	moves.add_theme_constant_override("v_separation", 6)
	box.add_child(moves)
	if player in _team.roster:
		UiKit.button(moves, "Send to reserves", func() -> void:
			_try(Rosters.send_down(league, _team, player), "%s was sent to the reserves." % player.full_name()))
	else:
		UiKit.button(moves, "Call up", func() -> void:
			_try(Rosters.call_up(league, _team, player), "%s was called up to the active roster." % player.full_name()))
	if Trades.closed_reason(league) == "" and Trades.untradeable_reason(league, player) == "":
		UiKit.button(moves, "Trade him", func() -> void: trade_wanted.emit(player))
	UiKit.button(moves, "Release", _on_release).theme_type_variation = "DangerButton"


func _on_release() -> void:
	var cost := Rosters.release_cost(league, player)
	var text := "Release %s? He becomes a free agent and any team can sign him." % player.full_name()
	if cost > 0 and player.contract_years > 0:
		text += "\n\n%s a year stays on your payroll for %s." % [UiKit.money(cost), UiKit.plural(player.contract_years, "year")]
	UiKit.confirm(self, "Release a player", text, "Release him", func() -> void:
		_try(Rosters.release(league, _team, player), "%s was released." % player.full_name()))


func _build_signing(box: VBoxContainer) -> void:
	var team := league.user_team
	if int(league.rules["salary_cap"]) > 0:
		UiKit.label(box, "You have %s of cap space." % UiKit.money(league.cap_space(team)), UiKit.SMALL, UiKit.MUTED)
	UiKit.label(box, "What he asks for", UiKit.TINY, UiKit.MUTED)
	var choice := _years_choice(box)
	if league.phase != League.FREE_AGENCY:
		if league.phase in [League.DRAFT, League.RESIGNING]:
			UiKit.paragraph(box, "You can make him an offer once free agency opens.", UiKit.SMALL, UiKit.MUTED)
			return
		UiKit.main_button(box, "Sign him", func() -> void:
			var years := choice.selected + 1
			var price := Contracts.asking_price(league, player, team, years)
			_try(league.world.sign(league, team, player, price, years) if _club else Contracts.sign_free_agent(league, team, player, price, years),
				"%s signed with you." % player.full_name()))
		return
	UiKit.label(box, "Your offer", UiKit.TINY, UiKit.MUTED)
	var raise := UiKit.option(box, RAISES.keys(), func(_index: int) -> void: pass)
	UiKit.main_button(box, "Make this offer", func() -> void:
		var years := choice.selected + 1
		var salary := Contracts.round_salary(league, Contracts.asking_price(league, player, team, years) * float(RAISES.values()[raise.selected]))
		if _club:
			league.world.offer(league, player)
		_try(Contracts.make_bid(league, player, salary, years), "You offered %s %s. He answers when the day ends." % [player.full_name(), Contracts.deal_text(salary, years)]))
	var bid := Contracts.bid_for(league, player)
	if not bid.is_empty():
		UiKit.paragraph(box, "On the table: " + Contracts.deal_text(int(bid["salary"]), int(bid["years"])), UiKit.SMALL, UiKit.GOOD)
		UiKit.button(box, "Take the offer back", func() -> void:
			Contracts.withdraw_bid(league, player)
			_done("You took back your offer to %s." % player.full_name()))


## Refreshes the page when it worked, or explains why it didn't.
func _try(problem: String, success: String) -> void:
	if problem == "":
		_done(success)
	else:
		_problem.text = problem
		_problem.visible = true


## The button that was pressed goes away when the page refreshes, so wait until it is done with.
func _done(text: String) -> void:
	changed.emit.call_deferred(text)


func _build_career() -> void:
	var goalie := player.is_goalie()
	if _career.columns().is_empty() or goalie != _career_goalie:
		_career_goalie = goalie
		_set_career_columns(goalie)
	var rows: Array[StatTable.Row] = []
	if player.stat("gp") > 0:
		rows.append(_career_row(league.season_text(), _team, player.overall(), player.stats, player.playoff_stats))
	for i in range(player.career.size() - 1, -1, -1):
		var season := player.career[i]
		rows.append(_career_row(league.season_text(int(season["year"])), league.team_by_id(str(season["team"])), int(season["overall"]), season["stats"], season["playoffs"]))
	if league.world:
		_add_club_rows(rows)
	if player.career.size() + (1 if player.stat("gp") > 0 else 0) > 1:
		var total := {}
		for season in player.career:
			Player.add_totals(total, season["playoffs"])
		Player.add_totals(total, player.playoff_stats)
		var row := _career_row("Career", null, null, player.career_totals(), total)
		row.marked = true
		rows.append(row)
	_career.set_rows(rows, "He hasn't played anywhere yet.")


## Puts his seasons in other leagues between those in this one, newest first.
func _add_club_rows(rows: Array[StatTable.Row]) -> void:
	var seasons: Array = player.path.duplicate()
	if _club and int(player.club_stats.get("gp", 0)) > 0:
		var now: Array = [league.year, _club.id, player.age, player.overall()]
		for key: String in World.GOALIE_STATS if player.is_goalie() else World.SKATER_STATS:
			now.append(int(player.club_stats.get(key, 0)))
		seasons.append(now)
	for season: Array in seasons:
		var text := league.season_text(int(season[World.PATH_YEAR]))
		var row := _career_row(text, league.world.team_by_id(season[World.PATH_CLUB]), int(season[World.PATH_OVERALL]), World.path_stats(player, season), {})
		row.dimmed = true
		# Nobody counts these outside the main league.
		if not player.is_goalie():
			for i in range(7, 10):
				row.cells[i] = null
		row.cells[6 if player.is_goalie() else 10] = null
		var place := 0
		while place < rows.size() and str(rows[place].cells[0]) > text:
			place += 1
		rows.insert(place, row)


func _set_career_columns(goalie: bool) -> void:
	var columns: Array[Dictionary] = [
		StatTable.col("Season", 84, {"left": true, "fixed": true}), StatTable.col("Team", 170, {"left": true, "grow": 2.0, "fixed": true}), StatTable.col("OVR", 54, {"kind": "rating", "fixed": true})]
	for title: Array in ([["GP", "Games played"], ["W", "Wins"], ["SV%", "Share of shots saved"], ["Playoff GP", ""], ["Playoff SV%", ""]] if goalie
			else [["GP", "Games played"], ["G", "Goals"], ["A", "Assists"], ["PTS", "Points"], ["+/-", ""], ["PIM", "Penalty minutes"], ["Shots", ""], ["Playoff GP", ""], ["Playoff PTS", ""]]):
		columns.append(StatTable.col(title[0], 90 if str(title[0]).begins_with("Playoff") else 54, {"tip": title[1], "fixed": true, "grow": 0.4, "kind": {"SV%": "share", "Playoff SV%": "share", "+/-": "signed"}.get(title[0], "")}))
	_career.set_columns(columns)


func _career_row(season: String, team: Team, overall: Variant, stats: Dictionary, playoffs: Dictionary) -> StatTable.Row:
	var cells: Array = [season, team, overall, int(stats.get("gp", 0))]
	var played := int(playoffs.get("gp", 0))
	if player.is_goalie():
		cells.append_array([int(stats.get("w", 0)), Player.save_percentage(stats), played, Player.save_percentage(playoffs) if played > 0 else null])
	else:
		var goals := int(stats.get("g", 0))
		var assists := int(stats.get("a", 0))
		cells.append_array([goals, assists, goals + assists, int(stats.get("pm", 0)), int(stats.get("pim", 0)), int(stats.get("s", 0)), played,
			int(playoffs.get("g", 0)) + int(playoffs.get("a", 0)) if played > 0 else null])
	return StatTable.row(cells)
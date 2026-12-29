class_name HomeTab
extends HubTab
## The GM's desk: the next game across the top with both teams' stars, the games around it, what needs
## attention, the team's best players, the table and the news.

const NEWS_LINES := 40

var _hero: TeamHero
var _strip: ScheduleStrip
var _left: VBoxContainer
var _stars: HBoxContainer
var _players: StatTable
var _standings: StatTable
var _news: RichTextLabel
var _only_mine := false


func _ready() -> void:
	_hero = TeamHero.make(self, 200, 0, 0)
	_strip = ScheduleStrip.new()
	_strip.league = league
	_strip.game_chosen.connect(func(fixture: Fixture) -> void: game_opened.emit(fixture))
	_strip.team_chosen.connect(func(team: Team) -> void: team_opened.emit(team))
	add_child(_strip)
	var parts := UiKit.row(self, UiKit.SPACE)
	parts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left = UiKit.scroll(parts)
	_build_players(_tall_panel(parts, 1.1))
	_build_standings(_tall_panel(parts, 1.0))
	_build_news(_tall_panel(parts, 1.05))
	resized.connect(func() -> void: _hero.custom_minimum_size.y = clampf(size.y * 0.33, 196, 310))


static func _tall_panel(parent: Node, share: float) -> VBoxContainer:
	var box := UiKit.panel(parent)
	(box.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	(box.get_parent() as Control).size_flags_stretch_ratio = share
	return box


func _build_players(box: VBoxContainer) -> void:
	UiKit.more_button(UiKit.panel_title(box, "Your best players"), "Rosters", func() -> void: tab_wanted.emit("Rosters"))
	_stars = UiKit.row(box, UiKit.SPACE)
	_players = _table(box, [
		StatTable.col("Player", 96, {"grow": 1.0, "left": true, "fixed": true}), StatTable.col("Pos", 36, {"left": true, "fixed": true}),
		StatTable.col("OVR", 48, {"kind": "rating", "tip": "Overall", "fixed": true}), StatTable.col("G", 32, {"tip": "Goals", "fixed": true}),
		StatTable.col("A", 32, {"tip": "Assists", "fixed": true}), StatTable.col("PTS", 40, {"tip": "Points", "fixed": true})])


func _build_standings(box: VBoxContainer) -> void:
	UiKit.more_button(UiKit.panel_title(box, "Standings"), "Full table", func() -> void: tab_wanted.emit("Standings"))
	_standings = _table(box, [
		StatTable.col("", 28, {"fixed": true}), StatTable.col("Team", 96, {"grow": 1.0, "left": true, "fixed": true}),
		StatTable.col("GP", 36, {"tip": "Games played", "fixed": true, "extra": true}), StatTable.col("PTS", 40, {"tip": "Points", "fixed": true}),
		StatTable.col("Last 5", 86, {"fixed": true})])


func _build_news(box: VBoxContainer) -> void:
	UiKit.segments(UiKit.panel_title(box, "News"), ["League", "My team"], 0, func(index: int) -> void:
		_only_mine = index == 1
		_refresh_news())
	_news = RichTextLabel.new()
	_news.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_news.focus_mode = Control.FOCUS_ALL
	box.add_child(_news)


func refresh() -> void:
	UiKit.clear(_left)
	_refresh_hero()
	_strip.visible = not league.fixtures.is_empty()
	_strip.refresh()
	_build_to_do()
	_build_offers()
	_build_owner()
	_build_payroll()
	_refresh_players()
	_refresh_standings()
	_refresh_news()


## What comes next, with the ways to go on.
func _refresh_hero() -> void:
	UiKit.clear(_hero.body)
	var fixture := league.next_fixture(league.user_team) if league.phase in [League.SEASON, League.PLAYOFFS] else null
	var row := UiKit.row(_hero.body, 0)
	if fixture:
		_hero.crest_spots = [0.12, 0.88]
		_hero.crest_strength = 0.13
		_hero.show_teams([fixture.away, fixture.home], fixture.home)
		_build_side(row, fixture.away, false)
		_build_middle(row, fixture)
		_build_side(row, fixture.home, true)
		return
	_hero.crest_spots = [0.6]
	_hero.crest_strength = 0.2
	_hero.show_teams([league.user_team], league.user_team)
	_build_phase(row)


func _build_phase(row: HBoxContainer) -> void:
	var words := UiKit.column(UiKit.margin(row, 26, 0), 4)
	(words.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	var ways := office.steps()
	UiKit.caption(words, "%s   %s" % [league.season_text(), HubScreen.PHASE_NAMES[league.phase]], Color(1, 1, 1, 0.85))
	var title := UiKit.short_label(words, str(ways[0]["text"]).to_upper(), 46, Color.WHITE)
	title.add_theme_font_override("font", UiKit.title_font)
	UiKit.paragraph(words, _phase_help(), UiKit.BODY + 1, Color(1, 1, 1, 0.9))
	var buttons := UiKit.row(UiKit.margin(words, 4, 8), 14)
	UiKit.main_button(buttons, ways[0]["text"], ways[0]["action"]).custom_minimum_size.y = 36
	if ways.size() == 2:
		UiKit.button(buttons, ways[1]["text"], ways[1]["action"])
	_build_star(row, league.user_team, false)


## The team's best player, standing at the side and facing the middle.
func _build_star(row: HBoxContainer, team: Team, at_left: bool) -> void:
	var picture := PortraitView.make(row, star_of(team), team, 0, Portraits.Kind.HALF_TURNED if at_left else Portraits.Kind.HALF)
	picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picture.size_flags_stretch_ratio = 0.62


## The best healthy skater, who is the face of the team.
static func star_of(team: Team) -> Player:
	var best: Player = null
	for player in team.roster:
		if not player.is_goalie() and player.is_healthy() and (best == null or player.overall() > best.overall()):
			best = player
	return best


func _build_side(row: HBoxContainer, team: Team, at_right: bool) -> void:
	if not at_right:
		_build_star(row, team, true)
	var align := HORIZONTAL_ALIGNMENT_RIGHT if at_right else HORIZONTAL_ALIGNMENT_LEFT
	var words := UiKit.column(UiKit.margin(row, 12, 0), -2)
	(words.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	UiKit.caption(words, team.city, Color(1, 1, 1, 0.85)).horizontal_alignment = align
	var title := UiKit.big_name(words, team.name, func() -> void: team_opened.emit(team), 48)
	title.alignment = align
	var place := "%s, %s" % [team.record_text(), Owner.ordinal(TeamForm.place(league, team))] if team.games_played() > 0 else "First game"
	var facts := UiKit.label(words, place, UiKit.BODY, Color(1, 1, 1, 0.92))
	facts.horizontal_alignment = align
	facts.add_theme_font_override("font", UiKit.bold_font)
	var under := UiKit.row(UiKit.margin(words, 0, 8), 8)
	under.alignment = BoxContainer.ALIGNMENT_END if at_right else BoxContainer.ALIGNMENT_BEGIN
	RatingBadge.make(under, str(team.overall()), team.overall(), "", UiKit.HEADING).tooltip_text = "Team overall"
	FormStrip.make(under, TeamForm.everyone(league)[team.id], 5)
	if at_right:
		_build_star(row, team, false)


## The day, how the teams compare, and the buttons.
func _build_middle(row: HBoxContainer, fixture: Fixture) -> void:
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.BACKGROUND.lerp(UiKit.PANEL, 0.5), 0.96), 14, 8, 0))
	plate.custom_minimum_size.x = 280
	row.add_child(plate)
	var box := UiKit.column(plate, 2)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var when := UiKit.date(league, fixture.day)
	if fixture.is_playoff():
		var series := league.playoffs.current_series(league.user_team)
		if series:
			when = "%s, series %d-%d" % [league.playoffs.round_name(league.playoffs.rounds.size() - 1), series.wins[0], series.wins[1]]
	var title := UiKit.short_label(box, when.to_upper(), UiKit.TITLE + 2)
	title.add_theme_font_override("font", UiKit.head_font)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if fixture.home.games_played() > 0 and fixture.away.games_played() > 0:
		var per_game := func(team: Team, key: String) -> float: return team.count(key) / float(team.games_played())
		_compare(box, "Goals a game", per_game.call(fixture.away, "gf"), per_game.call(fixture.home, "gf"), true)
		_compare(box, "Goals against", per_game.call(fixture.away, "ga"), per_game.call(fixture.home, "ga"), false)
	_compare(box, "Overall", fixture.away.overall(), fixture.home.overall(), true)
	var ways := office.steps()
	var buttons := UiKit.row(UiKit.margin(box, 0, 6), 10)
	var play := UiKit.main_button(buttons, ways[0]["text"], ways[0]["action"])
	play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play.custom_minimum_size.y = 36
	if ways.size() > 1:
		var watch := UiKit.button(buttons, ways[1]["text"], ways[1]["action"])
		watch.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## One line of the comparison. The better number is bright and underlined.
func _compare(parent: Node, what: String, away: float, home: float, more_is_better: bool) -> void:
	var row := UiKit.row(parent, 4)
	var numbers: Array[float] = [away, home]
	for side in 2:
		var better := away != home and (numbers[side] > numbers[1 - side]) == more_is_better
		var number := UiKit.headline(row, str(int(numbers[side])) if what == "Overall" else "%.1f" % numbers[side], UiKit.TITLE + 2, UiKit.TEXT if better else UiKit.MUTED)
		number.custom_minimum_size.x = 46
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if better:
			var mark := UiKit.box(Color.TRANSPARENT, 0, 0, 0)
			mark.border_color = UiKit.TEXT
			mark.border_width_bottom = 2
			number.add_theme_stylebox_override("normal", mark)
		if side == 0:
			var title := UiKit.caption(row, what)
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _phase_help() -> String:
	match league.phase:
		League.PRESEASON:
			return "Set your roster and lines, look for trades and sign free agents. The games start when you do."
		League.DRAFT:
			return "Teams take turns choosing from this year's 18-year-olds."
		League.RESIGNING:
			return "Offer new deals to players whose contracts have run out. Whoever is left can sign with anyone."
		League.FREE_AGENCY:
			return "Make offers on the Free agents screen. Players answer when the day ends."
	return "The rest of the league plays on." if league.has_games_left() else "All the games have been played."


func _build_to_do() -> void:
	var jobs := _jobs()
	if jobs.is_empty():
		return
	var box := UiKit.panel(_left, "Needs your attention")
	for job: Array in jobs:
		var row := UiKit.row(box, 8)
		var mark := UiKit.picture(row, Icons.of(job[2], 16), 16)
		mark.modulate = job[3]
		UiKit.paragraph(row, job[0], UiKit.SMALL).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		UiKit.button(row, job[1], func() -> void: tab_wanted.emit(job[1])).size_flags_vertical = Control.SIZE_SHRINK_CENTER


## { what, screen that helps, icon, color }
func _jobs() -> Array:
	var jobs: Array = []
	var team := league.user_team
	if league.phase == League.PRESEASON:
		for problem in Rosters.season_problems(league, team):
			jobs.append([problem, "Rosters", "roster", UiKit.WARNING])
	var hurt: Array[String] = []
	var ending := 0
	for player in team.everyone():
		if not player.is_healthy() and player in team.roster:
			hurt.append("%s (%s)" % [player.full_name(), UiKit.plural(player.injury_days, "day")])
		if Contracts.can_extend(league, player):
			ending += 1
	if not hurt.is_empty():
		jobs.append(["Injured: %s." % ", ".join(hurt), "Lines", "hurt", UiKit.BAD])
	if ending > 0:
		jobs.append(["%s in the last year of a contract. You can offer new deals now." % (UiKit.plural(ending, "player") + (" is" if ending == 1 else " are"))
			if league.phase != League.RESIGNING else "%s without a contract for next season." % UiKit.plural(ending, "player"), "Rosters", "signing", UiKit.ACCENT])
	if league.phase == League.SEASON and Trades.closed_reason(league) == "":
		jobs.append(["The trade deadline is %s." % UiKit.date(league, Trades.deadline_day(league)), "Trades", "trades", UiKit.ACCENT])
	return jobs


func _build_offers() -> void:
	for entry in league.trade_offers.duplicate():
		var offer: TradeOffer = entry["offer"]
		var other := offer.teams[0]
		var box := UiKit.panel(_left)
		UiKit.label(UiKit.panel_title(box, "Trade offer"), "stands for %s" % UiKit.plural(int(entry["days"]), "more day"), UiKit.TINY, UiKit.MUTED)
		_team_link(box, other)
		for side in 2:
			UiKit.label(box, "You get" if side == 0 else "You give", UiKit.TINY, UiKit.MUTED)
			for player in offer.players(side):
				_build_asset(box, player)
			for pick in offer.picks(side):
				UiKit.label(box, pick.text(), UiKit.SMALL)
		var row := UiKit.row(box, 6)
		UiKit.main_button(row, "Accept", func() -> void: _accept(offer))
		UiKit.button(row, "Turn down", func() -> void:
			league.trade_offers.erase(entry)
			changed.emit("You turned down the %s." % other.name))


func _build_asset(box: Node, player: Player) -> void:
	var row := UiKit.row(box, 8)
	UiKit.label(row, player.position, UiKit.SMALL, UiKit.MUTED).custom_minimum_size.x = 24
	_player_link(row, player, UiKit.SMALL)
	UiKit.label(row, "age %d, %s" % [player.age, Contracts.deal_text(player.salary, player.contract_years)], UiKit.TINY, UiKit.MUTED)
	UiKit.label(row, str(player.overall()), UiKit.BODY, UiKit.rating_color(player.overall())).add_theme_font_override("font", UiKit.bold_font)


func _accept(offer: TradeOffer) -> void:
	var problem := Trades.rule_problem(league, offer)
	if problem != "":
		UiKit.tell(self, "This trade isn't possible", problem)
		return
	UiKit.confirm(self, "Accept the trade", "You get: %s\n\nYou give: %s\n\nA trade can't be undone." % [offer.list_text(0), offer.list_text(1)], "Make the trade", func() -> void:
		Trades.complete(league, offer)
		changed.emit("The trade with the %s is done." % offer.teams[0].name))


func _refresh_standings() -> void:
	var results := TeamForm.everyone(league)
	var teams := league.standings()
	var rows: Array[StatTable.Row] = []
	for i in teams.size():
		var team := teams[i]
		rows.append(StatTable.row([i + 1, {"text": team.name, "icon": UiKit.team_picture(team), "link": team}, team.games_played(), team.points(league.rules), (results[team.id] as Array).slice(-5)], null, team == league.user_team))
	_standings.set_rows(rows)
	_standings.scroll_to_marked()


func _refresh_players() -> void:
	var started := league.phase in [League.SEASON, League.PLAYOFFS] and league.user_team.games_played() > 0
	var skaters := league.user_team.roster.filter(func(player: Player) -> bool: return not player.is_goalie())
	skaters.sort_custom(func(a: Player, b: Player) -> bool:
		return a.points() > b.points() if started and a.points() != b.points() else a.overall() > b.overall())
	UiKit.clear(_stars)
	var rows: Array[StatTable.Row] = []
	for player: Player in skaters:
		var stats := _recent_stats(player)
		var goals := int(stats.get("g", 0))
		var assists := int(stats.get("a", 0))
		rows.append(StatTable.row([player, player.position, player.overall(), goals, assists, goals + assists]))
	_players.set_rows(rows)
	if not skaters.is_empty():
		var best: Player = skaters[0]
		StarCard.make(_stars, best, league.user_team, "Points" if started else "Best skater", str(best.points() if started else best.overall()), func() -> void: player_opened.emit(best))
	var goalies := league.user_team.depth("G")
	# In small windows there is only room for one card.
	if not goalies.is_empty() and get_viewport_rect().size.x > 1400:
		var goalie: Player = goalies[0]
		StarCard.make(_stars, goalie, league.user_team, "In goal", str(goalie.overall()), func() -> void: player_opened.emit(goalie))


func _build_owner() -> void:
	var box := UiKit.panel(_left, "The owner")
	UiKit.paragraph(box, "Goal: %s" % str(league.owner["goal"]).to_lower())
	var reputation := Difficulty.reputation(league)
	if reputation != "":
		UiKit.paragraph(box, reputation, UiKit.SMALL, UiKit.MUTED)
	var trust := int(league.owner["trust"])
	var color := UiKit.GOOD if trust >= 50 else (UiKit.WARNING if trust >= 25 else UiKit.BAD)
	Meter.make(box, trust, 100, color)
	UiKit.paragraph(box, "%s. Trust %d of 100." % [Owner.mood(league), trust], UiKit.SMALL, UiKit.MUTED)


func _build_payroll() -> void:
	if int(league.rules["salary_cap"]) <= 0:
		return
	var team := league.user_team
	var box := UiKit.panel(_left, "Payroll")
	var space := league.cap_space(team)
	UiKit.paragraph(box, "%s %s" % [UiKit.money(absi(space)), "left under the cap" if space >= 0 else "over the cap"], UiKit.BODY, UiKit.TEXT if space >= 0 else UiKit.WARNING)
	Meter.make(box, league.payroll(team), league.salary_cap(), UiKit.ACCENT if space >= 0 else UiKit.WARNING)
	UiKit.paragraph(box, "%s of %s." % [UiKit.money(league.payroll(team)), UiKit.money(league.salary_cap())], UiKit.SMALL, UiKit.MUTED)
	for entry in team.dead_cap:
		UiKit.paragraph(box, "Still paying %s %s a year for %s." % [entry["name"], UiKit.money(int(entry["amount"])), UiKit.plural(int(entry["years"]), "year")], UiKit.SMALL, UiKit.MUTED)


func _refresh_news() -> void:
	_news.clear()
	var shown := 0
	var last := ""
	for i in range(league.news.size() - 1, -1, -1):
		var entry := league.news[i]
		var mine := league.user_team.id in (entry["teams"] as Array)
		if _only_mine and not mine:
			continue
		if _when(entry) != last:
			last = _when(entry)
			_add_news(last.to_upper(), UiKit.TINY, UiKit.MUTED, UiKit.label_font)
		_add_news(entry["text"], UiKit.SMALL, UiKit.TEAM_MARK if mine and not _only_mine else UiKit.TEXT, UiKit.plain_font, league.team_by_id(str(entry["teams"][0])) if not (entry["teams"] as Array).is_empty() else null)
		shown += 1
		if shown >= NEWS_LINES:
			break
	if shown == 0:
		_add_news("Nothing has happened yet.", UiKit.SMALL, UiKit.MUTED, UiKit.plain_font)


func _add_news(text: String, font_size: int, color: Color, font: Font, team: Team = null) -> void:
	if _news.get_total_character_count() > 0:
		_news.newline()
	if team:
		_news.add_image(UiKit.team_picture(team), 16, 16, Color.WHITE, INLINE_ALIGNMENT_CENTER)
		_news.add_text("  ")
	_news.push_font(font)
	_news.push_font_size(font_size)
	_news.push_color(color)
	_news.add_text(text)
	for i in 3:
		_news.pop()


func _when(entry: Dictionary) -> String:
	if entry["phase"] in [League.SEASON, League.PLAYOFFS] and int(entry["year"]) == league.year:
		return UiKit.date(league, int(entry["day"]))
	return "%s, %s" % [league.season_text(int(entry["year"])), str(HubScreen.PHASE_NAMES[entry["phase"]]).to_lower()]
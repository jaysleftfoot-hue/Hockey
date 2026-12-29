class_name DraftTab
extends HubTab
## The draft class, the scouting board, who has picked whom and the user's picks.

const FOCUS := {"Everyone": "", "Forwards": "F", "Defense": "D", "Goalies": "G"}

var _hero: TeamHero
## What the list shows.
const SHOWN: Array[String] = ["Everyone", "My board"]

var _focus_row: HBoxContainer
var _points: Label
var _only_board := false
var _prospects: StatTable
var _picks: StatTable
var _spotlight: Spotlight


func _ready() -> void:
	_hero = TeamHero.make(self, 124, 0, 0)
	_hero.crest_spots = [0.6]
	_focus_row = UiKit.row(self, 12)
	UiKit.segments(_focus_row, SHOWN, 0, func(index: int) -> void:
		_only_board = index == 1
		refresh())
	_points = UiKit.label(_focus_row, "", UiKit.BODY)
	_points.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_points.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.label(_focus_row, "Points you don't use go to", UiKit.SMALL, UiKit.MUTED).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiKit.segments(_focus_row, FOCUS.keys(), FOCUS.values().find(league.scouting_focus), func(index: int) -> void: league.scouting_focus = FOCUS.values()[index])
	var halves := UiKit.row(self, UiKit.SPACE)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prospects = _table(halves, [
		StatTable.col("Rank", 50, {"tip": "How your scouts rank them"}), StatTable.col("Public", 54, {"tip": "Where everybody else ranks him"}), StatTable.col("Prospect", 168, {"left": true, "grow": 2.0}), StatTable.col("Pos", 46, {"left": true}), StatTable.col("Hand", 50, {"left": true, "extra": true}),
		StatTable.col("OVR", 56, {"kind": "rating", "tip": "Overall now"}), StatTable.col("Potential", 82, {"tip": "What the scouts expect him to become"}), SenseRows.column(),
		StatTable.col("Scouted", 74, {"tip": "How much your scouts know about him"}), StatTable.col("Points", 62, {"tip": "What your scouts spend on him every week. Click to change it."}),
		StatTable.col("From", 50, {"left": true, "extra": true, "tip": "His country"}), StatTable.col("Club", 76, {"left": true, "tip": "Where he plays now"}), StatTable.col("This season", 134, {"left": true, "fixed": true, "extra": true, "tip": "With his club"})])
	_prospects.size_flags_stretch_ratio = 2.1
	_prospects.row_chosen.connect(func(player: Player) -> void: player_opened.emit(player))
	_picks = _table(halves, [])
	_spotlight = Spotlight.make(halves, league, _prospects)
	_spotlight.board_changed.connect(refresh)


func refresh() -> void:
	var draft := league.draft
	_focus_row.visible = _before_draft() and Draft.rounds(league) > 0
	_build_hero(draft)
	if Draft.rounds(league) == 0:
		return
	var players: Array[Player] = draft.prospects.duplicate()
	Draft.sort_by_scouts(league, players)
	var public := {}
	for player in players:
		public[player] = public.size() + 1
	Draft.sort_by_scouts(league, players, true)
	_points.text = "%d of %d points left this week, %d of %d places on your board taken" % [Scouting.points(league) - Scouting.planned(league), Scouting.points(league), Scouting.places_taken(league), Scouting.BOARD_SIZE]
	var rows: Array[StatTable.Row] = []
	for i in players.size():
		var player := players[i]
		if _only_board and not league.scouting_board.has(player.id) and player.scouted < Scouting.FULL:
			continue
		rows.append(StatTable.row([i + 1, public[player], StatTable.name_cell(player), player.position, player.hand(), player.overall(), StatTable.potential(player), SenseRows.cell(player) if SenseRows.is_known(player) else "?", _scouted_cell(player), _points_cell(player)] + _club_cells(player), player))
	_prospects.set_rows(rows, "Click in the Points column to put a prospect on your board." if _only_board and not players.is_empty() else "Every prospect has been chosen.")
	_spotlight.show_one_of(_prospects.shown_data())
	_fill_picks(draft)


func _scouted_cell(player: Player) -> Dictionary:
	var share := Scouting.share(player)
	return {"bar": share, "sort": share, "color": UiKit.GOOD if share >= 1.0 else UiKit.ACCENT, "tip": "%d%% scouted" % roundi(share * 100.0)}


## What is spent on him every week. Each click spends more, and after the most he is off the board.
func _points_cell(player: Player) -> Variant:
	if player.scouted >= Scouting.FULL:
		return {"text": "Done", "sort": -1, "color": UiKit.MUTED}
	if not _before_draft():
		return null
	var on_board := league.scouting_board.has(player.id)
	var amount := int(league.scouting_board.get(player.id, -1))
	return {"text": str(amount) if on_board else "+", "sort": amount, "color": UiKit.TEXT if on_board else UiKit.MUTED, "press": func() -> void: _spend_more(player)}


func _spend_more(player: Player) -> void:
	var before := int(league.scouting_board.get(player.id, -1))
	var problem := ""
	for amount in Scouting.STEPS:
		if amount > maxi(before, 0):
			problem = Scouting.plan(league, player, amount)
			break
	if before >= Scouting.MOST_A_WEEK or problem != "" and before >= 0:
		problem = Scouting.plan(league, player, -1)
	elif problem != "":
		problem = Scouting.plan(league, player, 0)
	refresh()
	if problem != "":
		_points.text = problem


## Where a prospect is from, plays, and how he does there.
func _club_cells(player: Player) -> Array:
	if league.world == null:
		return [player.nationality]
	var club := league.world.club_of(player)
	if club:
		club.count_games()
	var line := WorldLeague.stat_text(player) if int(player.club_stats.get("gp", 0)) > 0 else ""
	# Once the season is over it is in his past.
	if line == "" and not player.path.is_empty():
		var before := Player.new()
		before.position = player.position
		before.club_stats = World.path_stats(player, player.path[-1])
		line = WorldLeague.stat_text(before)
	return [{"text": player.nationality, "tip": "%s, %s" % [player.hometown, league.world.people.country_name(player.nationality)]}, WorldTab.club_cell(club), {"text": line, "color": UiKit.MUTED}]


## Who is choosing now, or whose draft it is, with the player the scouts like best.
func _build_hero(draft: Draft) -> void:
	UiKit.clear(_hero.body)
	var pick := draft.on_the_clock() if league.phase == League.DRAFT else null
	var team := pick.owner if pick else league.user_team
	_hero.show_teams([team], team)
	var row := UiKit.row(_hero.body, 18)
	if pick:
		var number := UiKit.headline(row, str(pick.number), 96, Color.WHITE)
		number.add_theme_font_override("font", UiKit.title_font)
		number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		number.custom_minimum_size.x = 110
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var words := UiKit.column(UiKit.margin(row, 0 if pick else 20, 0), 0)
	(words.get_parent() as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	UiKit.caption(words, "On the clock, round %d" % pick.draft_round if pick else "Draft", Color(1, 1, 1, 0.85))
	UiKit.big_name(words, "Your pick" if pick and team == league.user_team else (team.full_name() if pick else "Class of %d" % draft.year), func() -> void: team_opened.emit(team), 40)
	UiKit.paragraph(words, _status_text(), UiKit.BODY, Color(1, 1, 1, 0.92))
	if pick and team == league.user_team:
		var tip := draft.suggestion(league)
		PortraitView.make(row, tip, null, 124)
		var facts := UiKit.fact(row, "Your assistant suggests", tip.full_name(), Color.WHITE).get_parent()
		(facts as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		(facts.get_child(0) as Label).add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
		UiKit.main_button(facts, "Look at him", func() -> void: player_opened.emit(tip))
		UiKit.row(row, 0).custom_minimum_size.x = 8


func _before_draft() -> bool:
	return league.phase in [League.PRESEASON, League.SEASON, League.PLAYOFFS]


func _status_text() -> String:
	var draft := league.draft
	if Draft.rounds(league) == 0:
		return "This league has no draft."
	if league.phase in [League.RESIGNING, League.FREE_AGENCY]:
		return "The %d draft is over." % draft.year
	if league.phase != League.DRAFT:
		return "The %d draft comes after the playoffs. Put prospects on your board and spend points on them every week. Fully scouted, some turn out to be a gem or a bust. %s" % [draft.year, Generational.text(league) if Generational.in_class(league) else Scouting.class_text(league)]
	var pick := draft.on_the_clock()
	if pick == null:
		return "The %d draft is done." % draft.year
	if pick.owner == league.user_team:
		return "Click a prospect to draft him."
	return "They are choosing now."


func _fill_picks(draft: Draft) -> void:
	var rows: Array[StatTable.Row] = []
	if _before_draft():
		_picks.set_columns([StatTable.col("Your picks", 90, {"left": true}), StatTable.col("Round", 60), StatTable.col("From", 130, {"left": true, "grow": 1.0})])
		for pick in league.picks:
			if pick.owner == league.user_team:
				rows.append(StatTable.row([str(pick.year), pick.draft_round, pick.original if pick.original != pick.owner else {"text": "Your own", "color": UiKit.MUTED}]))
		_picks.set_rows(rows, "You have traded all your picks.")
		return
	_picks.set_columns([StatTable.col("Pick", 48, {"fixed": true}), StatTable.col("Team", 80, {"left": true, "short": true, "fixed": true}), StatTable.col("Player", 130, {"left": true, "grow": 1.0, "fixed": true}), StatTable.col("Pos", 46, {"left": true, "fixed": true})])
	for chosen in draft.chosen:
		var team := league.team_by_id(str(chosen["team"]))
		var player := league.player_by_id(int(chosen["player_id"]))
		rows.append(StatTable.row([int(chosen["number"]), team, player if player else chosen["name"], chosen["position"]], null, team == league.user_team))
	for i in range(draft.current, draft.order.size()):
		var pick := draft.order[i]
		var mine := pick.owner == league.user_team
		var text := "On the clock" if i == draft.current else ("Your pick" if mine else "")
		rows.append(StatTable.row([pick.number, pick.owner, {"text": text, "color": UiKit.TEAM_MARK if mine else UiKit.MUTED}], pick if i == draft.current else null, mine))
	_picks.set_rows(rows)
	if draft.current < draft.order.size():
		_picks.choose(draft.order[draft.current])
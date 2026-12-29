class_name ClubPage
extends HubTab
## A team outside the main league: what kind of place it is, how it is doing and who plays there. For the user's own farm team
## it is also where he calls players up and sends them down.

var _club: WorldTeam
var _hero: TeamHero
var _name: Button
var _under: Label
var _facts: HBoxContainer
var _about: Label
var _details: Label
var _choice: OptionButton
var _lists: HBoxContainer
var _table_view: StatTable
var _spotlight: Spotlight
var _moves: HBoxContainer
var _move: Button
var _note: Label
var _automatic: CheckBox
## Shows the user's active roster instead, to send players down.
var _main_roster := false
var _chosen: Player


func _ready() -> void:
	_hero = TeamHero.make(self, 178, 16, 6)
	_hero.crest_spots = [0.84]
	_hero.crest_strength = 0.3
	var column := UiKit.column(_hero.body, 0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var bar := UiKit.row(column, 14)
	_name = UiKit.big_name(bar, "", func() -> void: pass, 34)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.focus_mode = Control.FOCUS_NONE
	_choice = UiKit.option(bar, [], func(index: int) -> void: team_opened.emit(_choice.get_item_metadata(index)))
	_choice.custom_minimum_size.x = 240
	_choice.fit_to_longest_item = false
	_choice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_under = UiKit.short_label(column, "", UiKit.BODY, Color.WHITE)
	_facts = UiKit.row(column, 24)
	_about = UiKit.paragraph(column, "", UiKit.BODY, Color.WHITE)
	_details = UiKit.short_label(column, "", UiKit.SMALL, Color(1, 1, 1, 0.85))
	_moves = UiKit.row(self, 14)
	_lists = UiKit.segments(_moves, ["On the farm", "Active roster"], 0, func(index: int) -> void:
		_main_roster = index == 1
		_chosen = null
		refresh())
	_move = UiKit.main_button(_moves, "", _on_move)
	_move.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_note = UiKit.short_label(_moves, "", UiKit.SMALL, UiKit.MUTED)
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_automatic = CheckBox.new()
	_automatic.text = "Fill a short bench by itself"
	_automatic.tooltip_text = "Calls up the best healthy player when injuries leave you short, and sends one back later"
	_automatic.toggled.connect(func(on: bool) -> void: league.world.auto_call_ups = on)
	_moves.add_child(_automatic)
	var row := UiKit.row(self, UiKit.SPACE)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table_view = _table(row, [
		StatTable.col("#", 34, {"tip": "Number"}), StatTable.col("Player", 150, {"left": true, "grow": 3.0}), StatTable.col("Pos", 40, {"left": true, "tip": "Position"}), StatTable.col("Age", 42),
		StatTable.col("OVR", 50, {"kind": "rating", "tip": "Overall"}), StatTable.col("POT", 58, {"tip": "Potential: what the scouts expect him to become"}),
		StatTable.col("From", 150, {"left": true, "grow": 1.0, "extra": true}), StatTable.col("GP", 42, {"tip": "Games played"}), StatTable.col("G", 38, {"tip": "Goals"}), StatTable.col("A", 38, {"tip": "Assists"}),
		StatTable.col("PTS", 44, {"tip": "Points"}), StatTable.col("SV%", 52, {"kind": "share", "tip": "Share of shots saved"}),
		StatTable.col("Rights", 66, {"left": true, "short": true, "tip": "The team in the %s he belongs to" % league.name})])
	_table_view.row_chosen.connect(_on_row)
	_spotlight = Spotlight.make(row, league, _table_view)


## Without a club, the user's farm team.
func open(about: Variant) -> void:
	if league.world == null:
		return
	_club = about if about is WorldTeam else league.world.farm_of(league.user_team)
	_main_roster = false
	(_lists.get_child(0) as Button).button_pressed = true
	_chosen = null
	_table_view.scroll_to_top()


func _is_own() -> bool:
	return _club != null and _club.parent == league.user_team.id


func refresh() -> void:
	if _club == null:
		_name.text = "NO FARM TEAM"
		_under.text = "This league has no other leagues around it."
		_choice.visible = false
		_moves.visible = false
		return
	league.world.sync(league)
	_club.count_games()
	var own := _is_own()
	_moves.visible = own
	_table_view.keeps_selection = own
	_build_hero(league.world.league_of(_club))
	var rows := _own_rows() if own else _by_position(_club.roster)
	_table_view.set_rows(rows)
	_spotlight.show_one_of(_table_view.shown_data())
	_refresh_move()


func _build_hero(world_league: WorldLeague) -> void:
	_hero.show_teams([_club], _club)
	_name.text = _club.full_name().to_upper()
	_name.resized.emit()
	_choice.clear()
	for team in world_league.teams:
		_choice.add_icon_item(UiKit.team_picture(team), team.full_name())
		_choice.set_item_metadata(-1, team)
	_choose_team(_choice, _club)
	var parent := league.team_by_id(_club.parent) if _club.parent != "" else null
	_under.text = "   |   ".join([_club.school, "Farm team of the %s" % parent.full_name() if parent else "", "\"%s\"" % _club.slogan if _club.slogan != "" else ""].filter(func(text: String) -> bool: return text != ""))
	_under.visible = _under.text != ""
	_about.text = _club.about
	_details.text = "   |   ".join([["Home ice", _club.venue], ["Mascot", _club.mascot], ["Sponsor", _club.sponsor]].filter(func(part: Array) -> bool: return part[1] != "").map(func(part: Array) -> String: return "%s: %s" % part))
	_details.tooltip_text = _details.text
	UiKit.clear(_facts)
	var link := UiKit.button(_facts, world_league.name, func() -> void: office.go_to("World", world_league))
	link.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _club.played == 0:
		return
	for fact: Array in [["Record", _club.record_text()], ["Place", "%s of %d" % [Owner.ordinal(world_league.standings().find(_club) + 1), world_league.teams.size()]]]:
		var number := UiKit.fact(_facts, fact[0], fact[1], Color.WHITE)
		(number.get_parent().get_child(0) as Label).add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	var form := UiKit.column(_facts, 3)
	form.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UiKit.caption(form, "Last 10", Color(1, 1, 1, 0.85))
	FormStrip.make(form, Array(_club.recent.split("", false)))


func _by_position(players: Array[Player]) -> Array[StatTable.Row]:
	var rows: Array[StatTable.Row] = []
	for position in Player.POSITIONS:
		for player in Team.sorted_at(players, position):
			rows.append(_row(player))
	return rows


## The user's farm team: his own players first, then those who only play there, then his prospects in other leagues.
func _own_rows() -> Array[StatTable.Row]:
	var team := league.user_team
	if _main_roster:
		return _by_position(team.roster)
	var mine: Array[Player] = []
	var others: Array[Player] = []
	var away: Array[Player] = []
	for player in _club.roster:
		(mine if player in team.reserves else others).append(player)
	for player in team.reserves:
		if not player in mine:
			away.append(player)
	var rows: Array[StatTable.Row] = []
	for part: Array in [["YOURS", mine], ["YOUR PROSPECTS IN OTHER LEAGUES", away], ["ONLY WITH THE FARM TEAM", others]]:
		if not part[1].is_empty():
			rows.append(StatTable.heading("%s  (%d)" % [part[0], part[1].size()]))
			rows.append_array(_by_position(part[1]))
	return rows


func _row(player: Player) -> StatTable.Row:
	var owner := league.team_of(player)
	var club := league.world.club_of(player)
	if club:
		club.count_games()
	var name := StatTable.name_cell(player)
	if club and club != _club and not name.has("note"):
		name["note"] = club.full_name()
		name["note_color"] = UiKit.MUTED
	var line := player.stats if _main_roster else player.club_stats
	var games := int(line.get("gp", 0))
	var goals := int(line.get("g", 0))
	var assists := int(line.get("a", 0))
	var goalie := player.is_goalie()
	return StatTable.row([player.number, name, player.position, player.age, player.overall(), StatTable.potential(player), "%s, %s" % [player.hometown, player.nationality],
		games, null if goalie else goals, null if goalie else assists, null if goalie else goals + assists, Player.save_percentage(line) if goalie and games > 0 else null, owner], player)


## On the user's farm team a click picks a player for the button, elsewhere it opens his page.
func _on_row(player: Player) -> void:
	if not _is_own():
		player_opened.emit(player)
		return
	_chosen = player
	_spotlight.show_player(player)
	_refresh_move()


func _refresh_move() -> void:
	if not _is_own():
		return
	_automatic.set_pressed_no_signal(league.world.auto_call_ups)
	var team := league.user_team
	var ready := _chosen != null and (_chosen in team.roster if _main_roster else _chosen in team.reserves)
	_move.disabled = not ready
	_move.text = ("Send down" if _main_roster else "Call up") + (" " + _chosen.last_name if ready else "")
	_note.add_theme_color_override("font_color", UiKit.MUTED)
	if ready:
		_note.text = "Your active roster has %d of %d players." % [team.roster.size(), Rosters.active_limit(league)]
	elif _chosen and not _main_roster:
		_note.text = "He isn't yours. Open his page to sign him."
	else:
		_note.text = "Click a row to choose a player, or his name for his page."


func _on_move() -> void:
	var team := league.user_team
	var problem := Rosters.send_down(league, team, _chosen) if _main_roster else Rosters.call_up(league, team, _chosen)
	if problem != "":
		_note.text = problem
		_note.add_theme_color_override("font_color", UiKit.WARNING)
		return
	var text := "%s was %s." % [_chosen.full_name(), "sent to the farm team" if _main_roster else "called up"]
	_chosen = null
	league.world.sync(league)
	changed.emit.call_deferred(text)
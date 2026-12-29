class_name StartScreen
extends Control
## Choose a league pack and a team, or continue a save.

signal league_ready(league: League)
signal continue_pressed
## `pack` is the league pack chosen at that moment.
signal settings_pressed(pack: String)

const SIDE_WIDTH := 330
const ORDERS: Array[String] = ["As listed", "Strongest", "Youngest"]

var can_continue := false
## A league with imported rosters that only needs a team, or null.
var ready_league: League

var _packs: Array[String] = []
var _league: League
var _team: Team
var _pack_select: OptionButton
## The team that is chosen, large, and all of them under it.
var _hero: TeamHero
var _grid: GridContainer
var _order := 0
var _start: Button
var _error: Label


func _ready() -> void:
	var whole := UiKit.row(UiKit.page(self), 20)
	whole.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side := UiKit.column(whole, 12)
	side.custom_minimum_size.x = SIDE_WIDTH
	side.size_flags_horizontal = Control.SIZE_FILL
	_build_side(side)
	var main := UiKit.column(whole, UiKit.SPACE)
	_hero = TeamHero.make(main, 236, 0, 0)
	_hero.crest_spots = [0.5]
	_hero.crest_strength = 0.2
	var bar := UiKit.row(main, 14)
	UiKit.short_label(bar, "CHOOSE THE TEAM YOU'LL MANAGE", UiKit.TITLE + 2).add_theme_font_override("font", UiKit.head_font)
	UiKit.segments(bar, ORDERS, _order, func(index: int) -> void:
		_order = index
		_list_teams())
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", UiKit.SPACE)
	_grid.add_theme_constant_override("v_separation", UiKit.SPACE)
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var area := UiKit.scroll(main)
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.add_child(_grid)
	if ready_league:
		_league = ready_league
		_list_teams()
		var notes := RosterImport.cap_notes(_league)
		if not notes.is_empty():
			_error.add_theme_color_override("font_color", UiKit.WARNING)
			show_error(notes[0])
	else:
		_find_packs()


func _build_side(side: VBoxContainer) -> void:
	var title := UiKit.column(side, -14)
	for line: Array in [["Bon Hockey", 56], ["General manager", 31]]:
		var words := UiKit.headline(title, str(line[0]).to_upper(), line[1], UiKit.TEXT if line[1] == 56 else UiKit.ACCENT)
		words.add_theme_font_override("font", UiKit.title_font)
	UiKit.row(side, 0)
	if can_continue and ready_league == null:
		var resume := UiKit.button(side, "Continue saved league", func() -> void: continue_pressed.emit())
		resume.theme_type_variation = "GoButton"
		resume.add_theme_font_override("font", UiKit.head_font)
		resume.add_theme_font_size_override("font_size", UiKit.TITLE + 3)
		resume.custom_minimum_size.y = 52
		resume.grab_focus.call_deferred()
	var box := UiKit.panel(side, "New league" if ready_league == null else "Your imported rosters")
	_pack_select = UiKit.option(box, [], _load_pack)
	_pack_select.clip_text = true
	_pack_select.visible = ready_league == null
	# A little in from the sides, so that its slanted ends stay inside the panel.
	_start = UiKit.main_button(UiKit.margin(box, 5, 0), "Start league", _on_start)
	_start.custom_minimum_size.y = 44
	_start.add_theme_font_size_override("font_size", UiKit.TITLE)
	if ready_league:
		UiKit.button(box, "Cancel", func() -> void:
			ready_league = null
			UiKit.clear(self)
			_ready())
	else:
		UiKit.button(box, "New players", func() -> void: _load_pack(_pack_select.selected)).tooltip_text = "Make up new players for teams without a roster of their own"
	_error = UiKit.paragraph(side, "", UiKit.SMALL, UiKit.BAD)
	if not UiKit.palette.problems.is_empty():
		UiKit.paragraph(side, UiKit.palette.problems[0], UiKit.SMALL, UiKit.WARNING)
	UiKit.spacer(side)
	if ready_league:
		return
	for tool: Array in [["folder", "Open custom leagues folder", _open_custom_folder], ["settings", "Settings", func() -> void:
			settings_pressed.emit(_packs[_pack_select.selected] if not _packs.is_empty() else "")]]:
		var button := UiKit.button(side, tool[1], tool[2])
		button.icon = Icons.of(tool[0], 18)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT


func _find_packs() -> void:
	_packs = LeagueLoader.find_packs()
	for pack in _packs:
		var data := LeagueLoader.new().read_pack(pack)
		_pack_select.add_item(str(data.get("name", pack.get_file())))
	if _packs.is_empty():
		show_error("No league packs found.")
		_start.disabled = true
	else:
		_load_pack(0)


func show_error(text: String) -> void:
	_error.text = text


func _load_pack(index: int) -> void:
	var loader := LeagueLoader.new()
	_league = loader.load_pack(_packs[index], randi())
	show_error(loader.error)
	_start.disabled = _league == null
	if _league:
		_list_teams()
	else:
		UiKit.clear(_grid)
		UiKit.clear(_hero.body)
		_hero.show_teams([], null)
		_team = null


func _list_teams() -> void:
	var teams := _league.teams.duplicate()
	if _order == 1:
		teams.sort_custom(func(a: Team, b: Team) -> bool: return a.overall() > b.overall())
	elif _order == 2:
		teams.sort_custom(func(a: Team, b: Team) -> bool: return _age(a) < _age(b))
	UiKit.clear(_grid)
	_grid.columns = 4 if teams.size() <= 20 else 5
	for team: Team in teams:
		TeamTile.make(_grid, team, _choose.bind(team))
	_choose(_team if _team in teams else teams[0])


static func _age(team: Team) -> float:
	var total := 0.0
	for player in team.roster:
		total += player.age
	return total / maxi(team.roster.size(), 1)


## Shows the team that was clicked, with its best players.
func _choose(team: Team) -> void:
	_team = team
	for tile: TeamTile in _grid.get_children():
		tile.is_chosen = tile.team == team
	_hero.show_teams([team], team)
	UiKit.clear(_hero.body)
	var players := team.roster.duplicate()
	players.sort_custom(func(a: Player, b: Player) -> bool: return a.overall() > b.overall())
	var row := UiKit.row(_hero.body, 20)
	if not players.is_empty():
		var picture := PortraitView.make(row, players[0], team, 0, Portraits.Kind.HALF_TURNED)
		picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picture.size_flags_stretch_ratio = 0.42
	var words := UiKit.column(row, 0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	UiKit.short_label(words, team.city, UiKit.HEADING, Color(1, 1, 1, 0.92)).add_theme_font_override("font", UiKit.label_font)
	var title := UiKit.big_name(words, team.name, func() -> void: pass, 58)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.focus_mode = Control.FOCUS_NONE
	var facts := UiKit.row(words, 24)
	var shown: Array[Array] = [["Plan", team.direction.capitalize()], ["Average age", "%.1f" % _age(team)], ["Prospects", Owner.ordinal(TeamLevels.prospect_place(_league, team))]]
	if team.level != "":
		shown.push_front(["Level", TeamLevels.TITLES[team.level]])
	for fact in shown:
		var value := UiKit.fact(facts, fact[0], fact[1], Color.WHITE)
		(value.get_parent().get_child(0) as Label).add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	if team.level != "":
		UiKit.short_label(words, TeamLevels.ABOUT[team.level], UiKit.SMALL, Color(1, 1, 1, 0.92))
	if team.coach:
		UiKit.short_label(words, "Coach: " + team.coach.about(), UiKit.SMALL, Color(1, 1, 1, 0.92))
	RatingDial.make(row, str(team.overall()), team.overall(), "Overall", 116)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.BACKGROUND, 0.6), 16, 10, 0))
	plate.custom_minimum_size.x = 250
	row.add_child(plate)
	var best := UiKit.column(plate, 2)
	best.alignment = BoxContainer.ALIGNMENT_CENTER
	UiKit.caption(best, "Best players", Color(1, 1, 1, 0.85))
	for player: Player in players.slice(0, 5):
		var line := UiKit.row(best, 8)
		UiKit.headline(line, str(player.overall()), UiKit.TITLE + 1, UiKit.rating_color(player.overall())).custom_minimum_size.x = 24
		UiKit.short_label(line, player.full_name(), UiKit.BODY)
		UiKit.label(line, "%s, %d" % [player.position, player.age], UiKit.SMALL, UiKit.MUTED)

func _on_start() -> void:
	if _league == null or _team == null:
		return
	Owner.hire(_league, _team)
	league_ready.emit(_league)


func _open_custom_folder() -> void:
	DirAccess.make_dir_recursive_absolute("user://leagues")
	OS.shell_open(ProjectSettings.globalize_path("user://leagues"))

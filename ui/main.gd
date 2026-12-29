extends Control
## The app's root: holds the current league and switches between screens.

const SAVE_PATH := "user://saves/league.json"

var _league: League
var _screen: Node
## The size the 3D match was laid out for, from the project settings.
var _match_size := Vector2i.ZERO


func _ready() -> void:
	_match_size = get_window().content_scale_size
	get_window().min_size = Vector2i(960, 540)
	UiKit.load_options()
	get_window().size_changed.connect(_fit)
	add_child(Portraits.new())
	show_start()


## `new_league` is a league that is ready except for choosing a team, or null.
func show_start(new_league: League = null) -> void:
	_league = null
	theme = UiKit.make_theme()
	var start := StartScreen.new()
	start.can_continue = FileAccess.file_exists(SAVE_PATH)
	start.ready_league = new_league
	start.league_ready.connect(_on_league_ready)
	start.continue_pressed.connect(func() -> void:
		var loaded := League.load_save(SAVE_PATH)
		if loaded:
			_on_league_ready(loaded)
		else:
			start.show_error("That save could not be read."))
	start.settings_pressed.connect(show_settings)
	_show(start)


func show_hub(message := "") -> void:
	theme = UiKit.make_theme(_league.user_team)
	var hub := HubScreen.new()
	hub.league = _league
	hub.watch_pressed.connect(show_match)
	hub.save_pressed.connect(func() -> void:
		var error := _league.save(SAVE_PATH)
		hub.show_message("Saved." if error == OK else "Could not save: " + error_string(error)))
	hub.menu_pressed.connect(show_start)
	hub.settings_pressed.connect(func() -> void: show_settings(_league.pack))
	hub.team_changed.connect(show_hub)
	_show(hub)
	hub.show_message(message)


## `pack` is the league pack that a new league would use.
func show_settings(pack: String) -> void:
	var settings := SettingsScreen.new()
	settings.league = _league
	settings.pack = pack if pack != "" else LeagueLoader.DEFAULT_PACK
	settings.closed.connect(func() -> void:
		# Team pictures may have changed.
		Portraits.forget()
		if _league:
			show_hub()
		else:
			show_start())
	settings.look_changed.connect(func() -> void:
		theme = UiKit.make_theme(_league.user_team if _league else null)
		_fit()
		show_settings(settings.pack))
	settings.league_built.connect(show_start)
	settings.backup_loaded.connect(func(loaded: League) -> void:
		_league = loaded
		show_hub("The backup is loaded. Save to keep it."))
	_show(settings)


func show_match(fixture: Fixture) -> void:
	Portraits.rest()
	var view := Match3D.new()
	view.setup(fixture.home, fixture.away, _league.game_rules(fixture), _league.play(fixture, true), _league.sponsors, Opening.plan(_league, fixture), Networks.plan(_league, fixture))
	# The game goes the same way when the day is simulated, so there is nothing to hand over.
	view.finished.connect(func(_result: GameResult) -> void:
		_league.sim_day()
		show_hub())
	_show(view)


func _on_league_ready(league: League) -> void:
	_league = league
	show_hub()


## The menus choose their own size. The match keeps the one from the project settings.
func _fit() -> void:
	if _screen is Match3D:
		get_window().content_scale_size = _match_size
	else:
		UiKit.fit_window(get_window())


func _show(screen: Node) -> void:
	if _screen:
		_screen.queue_free()
	_screen = screen
	_fit()
	add_child(screen)
	if screen is Control:
		(screen as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
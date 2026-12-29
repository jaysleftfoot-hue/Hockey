class_name HubScreen
extends Control
## The GM's office: the team's bar at the top with the Continue button, the strip of screens under it,
## the open screen, and the scores along the bottom. The screens are in ui/tabs, plus the player and game pages. Each one is
## made when it is first opened and refreshes whenever it is shown.

signal watch_pressed(fixture: Fixture)
signal save_pressed
signal menu_pressed
signal settings_pressed
## The user now manages another team.
signal team_changed

const PHASE_NAMES := {
	League.PRESEASON: "Training camp", League.SEASON: "Regular season", League.PLAYOFFS: "Playoffs",
	League.DRAFT: "Draft", League.RESIGNING: "Re-signing", League.FREE_AGENCY: "Free agency",
}
## How long to sim before drawing a frame, so that the window keeps responding.
const SIM_BUDGET_MSEC := 40
const BAR_HEIGHT := 62
const NAV_HEIGHT := 36

## Every screen in the strip under the bar: { group: { title: [script, icon] } }. To add a screen, make a
## HubTab for it and add a line here.
static var SCREENS := {
	"": {"Home": [HomeTab, "home"]},
	"Team": {"Rosters": [RosterTab, "roster"], "Lines": [LinesTab, "lines"], "Tactics": [TacticsTab, "tactics"], "Farm": [ClubPage, "roster"]},
	"Front office": {"Trades": [TradeTab, "trades"], "Free agents": [FreeAgentTab, "signing"], "Draft": [DraftTab, "draft"]},
	"League": {
		"Schedule": [ScheduleTab, "schedule"], "Standings": [StandingsTab, "standings"], "Playoffs": [PlayoffTab, "playoffs"],
		"Leaders": [LeadersTab, "leaders"], "History": [HistoryTab, "history"],
	},
	"Other leagues": {"World": [WorldTab, "standings"]},
}
## Pages that are opened from other screens, always about one player, game or club outside the league.
static var PAGES := {"Player": PlayerCard, "Game": GameReport, "Club": ClubPage}

var league: League
## The tab to open first.
var first_tab := "Home"

var _record: Label
var _date: Label
var _next: Label
var _go: Button
var _go_title: Label
var _go_hint: Label
var _more: MenuButton
var _back: Button
var _forward: Button
var _search: SearchBox
var _content: MarginContainer
var _backdrop: Backdrop
var _ticker: Ticker
var _form: FormStrip
var _nav := {}
var _tabs := {}
## Where the user has been: { title, about }.
var _visited: Array[Dictionary] = []
var _place := -1
var _simming := false
var _stop_simming := false


func _ready() -> void:
	_backdrop = Backdrop.new(league.user_team)
	add_child(_backdrop)
	var whole := UiKit.column(self, 0)
	whole.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_bar(whole)
	_build_nav(whole)
	_content = UiKit.margin(whole, UiKit.EDGE, UiKit.SPACE)
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ticker = Ticker.new()
	_ticker.league = league
	_ticker.game_chosen.connect(open_game)
	whole.add_child(_ticker)
	refresh()
	open_tab(first_tab)
	_take_portraits()
	if bool(league.owner.get("fired", false)):
		_offer_new_job()


## Gets the portraits of the user's own players ready while nothing else is going on.
func _take_portraits() -> void:
	for player in league.user_team.roster:
		Portraits.ask(player, league.user_team, Portraits.Kind.BUST, Callable(), false)


## Shows a line at the bottom of the screen for a while.
func show_message(text: String) -> void:
	_ticker.say(text)


func open_tab(title: String) -> void:
	go_to(title)


func open_player(player: Player) -> void:
	go_to("Player", player)


func open_team(team: Team) -> void:
	go_to("Club" if team is WorldTeam else "Rosters", team)


func open_game(fixture: Fixture) -> void:
	go_to("Game", fixture)


## Opens a screen, about a player, team or game if it needs one, and remembers it for the back button.
func go_to(title: String, about: Variant = null) -> void:
	var place := {"title": title, "about": about}
	if _place >= 0 and _visited[_place]["title"] == title and is_same(_visited[_place]["about"], about):
		_refresh_tab()
		return
	_visited = _visited.slice(maxi(_place - 40, 0), _place + 1)
	_visited.append(place)
	_place = _visited.size() - 1
	_show_place()


func go_back(steps := -1) -> void:
	if _place + steps >= 0 and _place + steps < _visited.size():
		_place += steps
		_show_place()


## Starts a trade for a player on another team, or a trade away of one of the user's.
func open_trade(player: Player) -> void:
	open_tab("Trades")
	(_tabs["Trades"] as TradeTab).add_player(player)


func refresh() -> void:
	var team := league.user_team
	var place := "%s, %s in the league" % [team.record_text(), Owner.ordinal(TeamForm.place(league, team))] if team.games_played() > 0 else league.season_text() + " season"
	_record.text = place
	_form.show_results(TeamForm.everyone(league)[team.id])
	_ticker.refresh()
	_refresh_date()
	_refresh_go()
	_refresh_tab()


func _refresh_date() -> void:
	var dated := league.phase in [League.SEASON, League.PLAYOFFS]
	_date.text = "%s   %s" % [UiKit.date(league, league.day, true) if dated else league.season_text(), PHASE_NAMES[league.phase]]
	var fixture := league.next_fixture(league.user_team) if dated else null
	if fixture:
		var at_home := fixture.home == league.user_team
		_next.text = "Next: %s %s, %s" % ["vs" if at_home else "at", (fixture.away if at_home else fixture.home).name, UiKit.date(league, fixture.day)]
	else:
		_next.text = "Goal: %s" % str(league.owner.get("goal", "")).to_lower() if not dated else "No games left to play"
	_next.tooltip_text = _next.text


func _current() -> HubTab:
	return _tabs.get(_visited[_place]["title"]) if _place >= 0 else null


func _refresh_tab() -> void:
	if _current():
		_current().refresh()


func _show_place() -> void:
	var title: String = _visited[_place]["title"]
	for other: String in _tabs:
		(_tabs[other] as Control).visible = other == title
	if not _tabs.has(title):
		_tabs[title] = _make_tab(title)
	for other: String in _nav:
		(_nav[other] as Button).set_pressed_no_signal(other == title)
	_back.disabled = _place == 0
	_forward.disabled = _place == _visited.size() - 1
	var tab: HubTab = _tabs[title]
	UiKit.is_opening = true
	tab.open(_visited[_place]["about"])
	tab.refresh()
	UiKit.is_opening = false
	_backdrop.look_from(_nav.keys().find(title) / float(_nav.size()) if _nav.has(title) else 1.0)
	UiKit.enter(tab)
	if UiKit.motion:
		var place := Vector2(UiKit.EDGE, UiKit.SPACE)
		tab.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).tween_property(tab, "position", place, UiKit.QUICK).from(place + Vector2(0, 12))


func _make_tab(title: String) -> HubTab:
	var script: GDScript = PAGES.get(title)
	for group: String in SCREENS:
		if SCREENS[group].has(title):
			script = SCREENS[group][title][0]
	var tab: HubTab = script.new()
	tab.name = title
	tab.league = league
	tab.office = self
	tab.changed.connect(func(text: String) -> void:
		show_message(text)
		refresh())
	tab.player_opened.connect(open_player)
	tab.team_opened.connect(open_team)
	tab.game_opened.connect(open_game)
	tab.tab_wanted.connect(open_tab)
	tab.trade_wanted.connect(open_trade)
	_content.add_child(tab)
	return tab


func _build_bar(parent: Node) -> void:
	var bar := Control.new()
	bar.custom_minimum_size.y = BAR_HEIGHT
	parent.add_child(bar)
	var row := UiKit.row(bar, 12)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -12
	var arrows := UiKit.row(row, 2)
	arrows.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back = UiKit.icon_button(arrows, "back", "Back (Alt+Left)", go_back, "BarButton")
	_forward = UiKit.icon_button(arrows, "forward", "Forward (Alt+Right)", go_back.bind(1), "BarButton")
	UiKit.picture(row, UiKit.team_picture(league.user_team, 50), 50)
	var names := _build_team_name(row)
	_build_search(row)
	_build_go(row)
	bar.draw.connect(func() -> void: _draw_bar(bar, names.global_position.x - bar.global_position.x + names.size.x + 34))
	names.item_rect_changed.connect(bar.queue_redraw)


## A plate in the team's color as far as its name goes, and the dark rest of the bar.
func _draw_bar(bar: Control, end: float) -> void:
	bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(UiKit.BACKGROUND, 0.9))
	var lean := bar.size.y * UiKit.SLANT
	bar.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(end, 0), Vector2(end - lean, bar.size.y), Vector2(0, bar.size.y)]), UiKit.TEAM_BAR)
	Slashes.stroke(bar, Rect2(end - lean + 4, 0, lean + 7, bar.size.y), UiKit.TEAM_LINE)
	Slashes.stroke(bar, Rect2(end - lean + 15, 0, lean + 4, bar.size.y), Color(UiKit.TEXT, 0.5))


func _build_search(parent: Node) -> void:
	_search = SearchBox.new()
	_search.league = league
	_search.layer = self
	for group: String in SCREENS:
		_search.screens.append_array(SCREENS[group].keys())
	_search.custom_minimum_size.x = 236
	_search.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_search.player_chosen.connect(open_player)
	_search.team_chosen.connect(open_team)
	_search.screen_chosen.connect(open_tab)
	parent.add_child(_search)


func _build_team_name(parent: Node) -> Control:
	var names := UiKit.column(parent, -4)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	var text := league.user_team.full_name().to_upper()
	if UiKit.title_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.BODY).x > 300:
		text = league.user_team.name.to_upper()
	var wide := UiKit.title_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.HEADING).x
	# As wide as the name, within reason, so the plate behind it ends where the name does.
	names.custom_minimum_size.x = clampf(wide + 6, 200, 300)
	names.size_flags_horizontal = Control.SIZE_FILL
	var title := UiKit.link(names, text, func() -> void: open_team(league.user_team), UiKit.HEADING)
	title.tooltip_text = league.user_team.full_name()
	title.add_theme_font_override("font", UiKit.title_font)
	var letters := UiKit.HEADING
	while letters > UiKit.TINY and UiKit.title_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > names.custom_minimum_size.x:
		letters -= 1
	title.add_theme_font_size_override("font_size", letters)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		title.add_theme_color_override(state, UiKit.ON_TEAM)
	var under := UiKit.row(names, 8)
	_record = UiKit.short_label(under, "", UiKit.SMALL, UiKit.ON_TEAM_MUTED)
	# The rest of the bar, with the team's form right after the plate.
	var rest := UiKit.margin(parent, 0)
	rest.add_theme_constant_override("margin_left", 36)
	rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest.clip_contents = true
	_form = FormStrip.make(rest, [], 5)
	return names


func _build_go(parent: Node) -> void:
	var row := UiKit.row(parent, 14)
	var when := UiKit.column(row, -1)
	when.alignment = BoxContainer.ALIGNMENT_CENTER
	when.custom_minimum_size.x = 232
	_date = UiKit.short_label(when, "", UiKit.BODY + 1)
	_date.add_theme_font_override("font", UiKit.label_font)
	_next = UiKit.short_label(when, "", UiKit.SMALL, UiKit.MUTED)
	var buttons := UiKit.row(row, 4)
	buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_go = Button.new()
	_go.theme_type_variation = "GoButton"
	_go.custom_minimum_size = Vector2(230, 46)
	_go.pressed.connect(_on_go)
	buttons.add_child(_go)
	var words := UiKit.column(_go, -5)
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.offset_left = 20
	words.offset_right = -32
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	var ink := Palette.ink_on(UiKit.GO)
	_go_title = UiKit.headline(words, "", UiKit.TITLE + 3, ink)
	_go_title.uppercase = true
	_go_hint = UiKit.label(words, "", UiKit.TINY, ink)
	for text: Label in [_go_title, _go_hint]:
		text.clip_text = true
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var arrow := UiKit.picture(_go, Icons.of("open", 20), 20)
	arrow.modulate = ink
	arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	arrow.offset_left = -32
	arrow.offset_right = -12
	_more = MenuButton.new()
	_more.theme_type_variation = "GoButton"
	_more.icon = Icons.of("more", 16)
	_more.flat = false
	_more.focus_mode = Control.FOCUS_ALL
	_more.tooltip_text = "Other ways to go on"
	_more.accessibility_name = "Other ways to go on"
	_more.get_popup().index_pressed.connect(func(index: int) -> void: (_more.get_popup().get_item_metadata(index) as Callable).call())
	buttons.add_child(_more)


## The strip of screens, with the groups apart from each other. It scrolls when a mod adds more than fit.
func _build_nav(parent: Node) -> void:
	var strip := PanelContainer.new()
	var look := UiKit.box(Color(UiKit.PANEL, 0.9), 8, 0, 0)
	look.border_color = UiKit.LINE
	look.border_width_bottom = 1
	strip.add_theme_stylebox_override("panel", look)
	strip.custom_minimum_size.y = NAV_HEIGHT
	parent.add_child(strip)
	var row := UiKit.row(strip, 8)
	var area := ScrollContainer.new()
	area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	area.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	area.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	area.follow_focus = true
	row.add_child(area)
	var list := UiKit.row(area, 2)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for group: String in SCREENS:
		if group != "":
			var gap := Slashes.new(16.0)
			gap.modulate = Color(1, 1, 1, 0.45)
			list.add_child(gap)
		for title: String in SCREENS[group]:
			var button := UiKit.button(list, title, open_tab.bind(title))
			button.theme_type_variation = "NavButton"
			button.tooltip_text = "%s: %s" % [group, title] if group != "" else title
			button.toggle_mode = true
			# A second click on the open screen must not switch the mark off.
			button.toggled.connect(func(_on: bool) -> void: button.set_pressed_no_signal(_place >= 0 and _visited[_place]["title"] == title))
			_nav[title] = button
	for tool: Array in [["save", "Save the league (Ctrl+S)", func() -> void: save_pressed.emit()], ["settings", "Settings", func() -> void: settings_pressed.emit()], ["leave", "Main menu", _on_menu]]:
		UiKit.icon_button(row, tool[0], tool[1], tool[2], "QuietButton").size_flags_vertical = Control.SIZE_SHRINK_CENTER


## Space goes on, Alt and the arrows go back and forward, like in a browser.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_SPACE and not _go.disabled:
		_on_go()
	elif key.alt_pressed and key.keycode == KEY_LEFT or key.keycode == KEY_ESCAPE and _visited[_place]["title"] in PAGES:
		go_back()
	elif key.alt_pressed and key.keycode == KEY_RIGHT:
		go_back(1)
	elif key.ctrl_pressed and key.keycode == KEY_F:
		_search.grab_focus()
	elif key.ctrl_pressed and key.keycode == KEY_S:
		save_pressed.emit()
	else:
		return
	get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
		go_back(-1 if event.button_index == MOUSE_BUTTON_XBUTTON1 else 1)
		get_viewport().set_input_as_handled()


func _on_menu() -> void:
	UiKit.confirm(self, "Main menu", "Leave this league? Anything since your last save is lost.", "Leave", func() -> void: menu_pressed.emit())


func _on_go() -> void:
	if _simming:
		_stop_simming = true
		return
	(steps()[0]["action"] as Callable).call()


func _refresh_go() -> void:
	var ways := steps()
	_go_title.text = ways[0]["text"]
	_go_hint.text = ways[0].get("hint", "")
	_go_hint.visible = _go_hint.text != ""
	_go.tooltip_text = "%s (Space)" % ". ".join([_go_title.text, _go_hint.text].filter(func(text: String) -> bool: return text != ""))
	_go.accessibility_name = _go.tooltip_text
	var popup := _more.get_popup()
	popup.clear()
	for i in range(1, ways.size()):
		popup.add_item(ways[i]["text"])
		popup.set_item_metadata(-1, ways[i]["action"])
	_more.disabled = ways.size() < 2


## What the GM can do now, as { text, hint, action }. The first is always the way forward and is what
## the Continue button does.
func steps() -> Array[Dictionary]:
	if bool(league.owner.get("fired", false)):
		return [_way("Find a new team", "The owner has let you go", _offer_new_job)]
	match league.phase:
		League.PRESEASON:
			return [
				_way("Start the season", "Opening day", _on_start_season),
				_way("Let my assistant set the roster", "", _let_assistant.bind("Your assistant set the roster. " + Assistant.word(league)))]
		League.DRAFT:
			return _draft_steps()
		League.RESIGNING:
			var waiting := _expiring().size()
			var ways: Array[Dictionary] = [_way("Open free agency", "%s not settled" % UiKit.plural(waiting, "contract") if waiting > 0 else "All contracts are settled", _on_open_free_agency)]
			if waiting > 0:
				ways.append(_way("Let my assistant decide who stays", "", _let_assistant.bind("Your assistant re-signed the players he wants to keep. " + Assistant.word(league))))
			return ways
		League.FREE_AGENCY:
			var days := int(league.rules["free_agency_days"])
			if league.day < days:
				return [_way("End the day", "Free agency, day %d of %d" % [league.day + 1, days], _advance), _way("Skip to training camp", "", _on_skip_free_agency),
					_way("Let my assistant make offers", "", _let_assistant.bind("Your assistant made offers to the players he likes best. They answer when the day ends. " + Assistant.word(league)))]
			return [_way("Go to training camp", "A new season begins", _advance)]
	return _game_steps()


static func _way(text: String, hint: String, action: Callable) -> Dictionary:
	return {"text": text, "hint": hint, "action": action}


func _game_steps() -> Array[Dictionary]:
	var ways: Array[Dictionary] = []
	var in_playoffs := league.phase == League.PLAYOFFS
	if not league.has_games_left():
		if in_playoffs:
			ways.append(_way("Go to the draft" if Draft.rounds(league) > 0 else "Go to the off-season", "%s won it all" % league.playoffs.champion().name, _advance))
		else:
			ways.append(_way("Start the playoffs" if bool(league.rules["playoffs"]) else "Finish the season", "%s finished first" % league.standings()[0].name, _advance))
		return ways
	var fixture := league.next_fixture(league.user_team)
	if fixture:
		var at_home := fixture.home == league.user_team
		ways.append(_way("Play next game", "%s %s" % ["vs" if at_home else "at", (fixture.away if at_home else fixture.home).full_name()], _sim_to_game.bind(fixture)))
		ways.append(_way("Watch next game", "", _on_watch))
	if in_playoffs:
		ways.append(_way("Finish the playoffs", "Your season is over", _sim_to.bind(100_000)))
	ways.append(_way("Sim day", "", func() -> void: _sim_to(league.day + 1)))
	if not in_playoffs:
		ways.append(_way("Sim week", "", func() -> void: _sim_to(league.day + 7)))
		if Trades.closed_reason(league) == "":
			ways.append(_way("Sim to trade deadline", "", func() -> void: _sim_to(Trades.deadline_day(league))))
		if fixture == null:
			ways.push_front(_way("Sim the rest of the season", "You have no games left", _sim_to.bind(100_000)))
		else:
			ways.append(_way("Sim the rest of the season", "", _sim_to.bind(100_000)))
	return ways


func _draft_steps() -> Array[Dictionary]:
	var pick := league.draft.on_the_clock()
	if pick == null:
		return [_way("Go to re-signing", "Decide which players to keep", _advance)]
	var assistant := _way("Let my assistant finish the draft", "", func() -> void:
		SeasonCycle.let_assistant_handle(league)
		open_tab("Draft")
		refresh())
	if pick.owner == league.user_team:
		return [_way("Choose a player", "You have pick %d, round %d" % [pick.number, pick.draft_round], _on_my_pick), assistant]
	return [_way("Go to my next pick", "Pick %d: %s" % [pick.number, pick.owner.name], func() -> void:
		league.draft.run(league)
		open_tab("Draft")
		refresh()), assistant]


func _on_my_pick() -> void:
	var tip := league.draft.suggestion(league)
	open_tab("Draft")
	show_message("It's your turn. Click a prospect, then choose Draft him. Your assistant suggests %s (%s)." % [tip.full_name(), tip.position])


func _let_assistant(done: String) -> void:
	SeasonCycle.let_assistant_handle(league)
	show_message(done)
	refresh()


func _expiring() -> Array[Player]:
	var players: Array[Player] = []
	for player in league.user_team.everyone():
		if player.contract_years <= 0:
			players.append(player)
	return players


func _advance() -> void:
	show_message("")
	var before := league.phase
	SeasonCycle.advance(league)
	refresh()
	if league.phase == before:
		return
	open_tab({League.PLAYOFFS: "Playoffs", League.DRAFT: "Draft", League.RESIGNING: "Rosters", League.FREE_AGENCY: "Free agents"}.get(league.phase, "Home"))
	if bool(league.owner.get("fired", false)):
		_offer_new_job()


func _on_start_season() -> void:
	var problems := SeasonCycle.problems(league)
	if problems.is_empty():
		_advance()
		return
	UiKit.confirm(self, "Your team isn't ready", "\n".join(problems) + "\n\nYour assistant can fix this for you. He picks the active roster, signs cheap players where you're short, and releases players if you're over a limit. " + Assistant.word(league),
		"Let my assistant fix it", _let_assistant.bind("Your assistant fixed the roster. Have a look before you start."))


func _on_open_free_agency() -> void:
	var leaving := _expiring()
	if leaving.is_empty():
		_advance()
		return
	leaving.sort_custom(func(a: Player, b: Player) -> bool: return a.overall() > b.overall())
	var names: Array[String] = []
	for player in leaving.slice(0, 8):
		names.append("%s (%s, %d)" % [player.full_name(), player.position, player.overall()])
	if leaving.size() > names.size():
		names.append("and %d more" % (leaving.size() - names.size()))
	UiKit.confirm(self, "Open free agency", "%s will leave and can sign with anyone:\n\n%s" % [UiKit.plural(leaving.size(), "player"), "\n".join(names)], "Open free agency", _advance)


func _on_skip_free_agency() -> void:
	UiKit.confirm(self, "Skip to training camp", "The remaining days are played out without you making offers.", "Skip", func() -> void:
		while league.phase == League.FREE_AGENCY:
			SeasonCycle.advance(league)
		refresh()
		open_tab("Home"))


## Plays the user's next game and says how it went.
func _sim_to_game(fixture: Fixture) -> void:
	await _sim_to(fixture.day + 1)
	if fixture.result:
		var side := 0 if fixture.home == league.user_team else 1
		var letter := TeamForm.letter(fixture, league.user_team)
		show_message("You %s %d-%d %s the %s%s." % [
			{"W": "won", "T": "tied"}.get(letter, "lost"), fixture.result.goals[side], fixture.result.goals[1 - side], "against",
			(fixture.away if side == 0 else fixture.home).name, {"OT": " in overtime", "SO": " in a shootout"}.get(fixture.result.decided_in, "")])


## Sims a few days at a time so the window keeps responding. The Continue button stops it.
func _sim_to(day: int) -> void:
	if _simming:
		return
	_simming = true
	_stop_simming = false
	show_message("")
	var ready := league.phase != League.PRESEASON
	while ready and not _stop_simming and league.day < day and league.has_games_left():
		var stop := Time.get_ticks_msec() + SIM_BUDGET_MSEC
		while Time.get_ticks_msec() < stop and league.day < day and league.has_games_left():
			league.sim_day()
		if league.day < day and league.has_games_left():
			_go_title.text = "Stop here"
			_go_hint.text = "Simming, %s" % UiKit.date(league, league.day)
			_go_hint.visible = true
			_more.disabled = true
			_refresh_date()
			await get_tree().process_frame
	_simming = false
	refresh()


func _on_watch() -> void:
	var fixture := league.next_fixture(league.user_team)
	league.sim_until(fixture.day)
	watch_pressed.emit(fixture)


## After being fired, the GM picks one of the teams that could use a new start.
func _offer_new_job() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "You've been let go"
	dialog.ok_button_text = "Take the job"
	dialog.get_ok_button().theme_type_variation = "MainButton"
	var box := UiKit.column(dialog)
	UiKit.paragraph(box, "The owner of the %s has lost patience. These teams are looking for a new GM:" % league.user_team.name).custom_minimum_size.x = 528
	var list := ItemList.new()
	list.custom_minimum_size.y = 190
	box.add_child(list)
	var openings: Array[Team] = []
	var table := league.standings()
	table.reverse()
	for team in table:
		if team != league.user_team and openings.size() < 5:
			openings.append(team)
			list.add_item("%s   %s, %d overall" % [team.full_name(), team.record_text(), team.overall()], UiKit.team_picture(team, 20))
	list.select(0)
	dialog.confirmed.connect(func() -> void:
		Owner.hire(league, openings[list.get_selected_items()[0]])
		team_changed.emit())
	add_child(dialog)
	dialog.popup_centered(Vector2i(560, 340))
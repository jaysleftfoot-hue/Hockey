class_name HubTab
extends VBoxContainer
## One screen of the GM's office. open() says who or what it is about, for screens that need it.
## refresh() runs every time the screen is shown or the league changes.

## The screen changed the league. The text is shown at the bottom.
signal changed(text: String)
signal player_opened(player: Player)
signal team_opened(team: Team)
signal game_opened(fixture: Fixture)
signal tab_wanted(title: String)
signal trade_wanted(player: Player)

var league: League
## The office this screen is in.
var office: HubScreen


func _init() -> void:
	add_theme_constant_override("separation", UiKit.SPACE)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func open(_about: Variant) -> void:
	pass


func refresh() -> void:
	pass


## A player's season so far, or his last one while no games are played between seasons.
func _recent_stats(player: Player) -> Dictionary:
	if player.stats.is_empty() and league.phase != League.SEASON and not player.career.is_empty():
		return player.career[-1]["stats"]
	return player.stats


## The title at the top of the screen. Things added to the row it returns go to its right.
func _head(title: String) -> HBoxContainer:
	var bar := UiKit.row(self, 14)
	bar.custom_minimum_size.y = 36
	UiKit.page_title(bar, title)
	return bar


## A table whose players and teams open their screens.
func _table(parent: Node, columns: Array[Dictionary]) -> StatTable:
	var table := StatTable.make(parent, columns)
	table.player_opened.connect(func(player: Player) -> void: player_opened.emit(player))
	table.team_opened.connect(func(team: Team) -> void: team_opened.emit(team))
	return table


func _player_link(parent: Node, player: Player, size := UiKit.BODY) -> Button:
	var link := UiKit.link(parent, player.full_name(), func() -> void: player_opened.emit(player), size)
	return UiKit.shorten_to(link, "%s. %s" % [player.first_name.left(1), player.last_name])


## A team's logo and name, which open the team.
func _team_link(parent: Node, team: Team, text := team.full_name(), size := UiKit.BODY) -> Button:
	var row := UiKit.row(parent, 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.picture(row, UiKit.team_picture(team), 18)
	return UiKit.shorten_to(UiKit.link(row, text, func() -> void: team_opened.emit(team), size), team.name)


## A drop-down with every team, starting at the user's.
func _team_choice(parent: Node, on_selected: Callable, without_user := false) -> OptionButton:
	var choice := OptionButton.new()
	choice.custom_minimum_size.x = 240
	choice.clip_text = true
	choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	choice.fit_to_longest_item = false
	choice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for team in league.teams:
		if team != league.user_team or not without_user:
			choice.add_icon_item(UiKit.team_picture(team), team.full_name())
			choice.set_item_metadata(-1, team)
			choice.get_popup().set_item_icon_max_width(-1, 18)
	choice.add_theme_constant_override("icon_max_width", 18)
	choice.item_selected.connect(on_selected)
	parent.add_child(choice)
	if not without_user:
		choice.select(league.teams.find(league.user_team))
	return choice


static func _choose_team(choice: OptionButton, team: Team) -> void:
	for i in choice.item_count:
		if choice.get_item_metadata(i) == team:
			choice.select(i)
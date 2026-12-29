class_name SearchBox
extends LineEdit
## Finds players, teams and screens by name. The results drop down under the box.

signal player_chosen(player: Player)
signal team_chosen(team: Team)
signal screen_chosen(title: String)

const MOST := 12

var league: League
var screens: Array[String] = []
## Where the results are drawn, so they can cover the whole screen.
var layer: Control

var _results: PanelContainer
var _list: VBoxContainer


func _ready() -> void:
	placeholder_text = "Search players and teams"
	tooltip_text = "Find a player, team or screen (Ctrl+F)"
	right_icon = Icons.of("search", 16)
	add_theme_color_override("right_icon_color", UiKit.MUTED)
	_results = PanelContainer.new()
	_results.visible = false
	_results.z_index = 50
	var frame := UiKit.box(UiKit.RAISED.darkened(0.15), 6, 6)
	frame.border_color = UiKit.LINE.lightened(0.15)
	frame.set_border_width_all(1)
	frame.shadow_color = Color(0, 0, 0, 0.5)
	frame.shadow_size = 12
	_results.add_theme_stylebox_override("panel", frame)
	layer.add_child(_results)
	_list = UiKit.column(_results, 1)
	text_changed.connect(func(_text: String) -> void: _look())
	focus_entered.connect(_look)
	focus_exited.connect(_close_if_left)
	text_submitted.connect(func(_text: String) -> void:
		if _results.visible and _list.get_child_count() > 0 and _list.get_child(0) is Button:
			(_list.get_child(0) as Button).pressed.emit())


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		close()
		accept_event()
	elif event.is_action_pressed("ui_down") and _results.visible and _list.get_child(0) is Button:
		(_list.get_child(0) as Button).grab_focus()
		accept_event()


func close() -> void:
	text = ""
	_results.visible = false
	release_focus()


## Waits a moment, because clicking a result takes the focus before the click counts.
func _close_if_left() -> void:
	await get_tree().create_timer(0.15).timeout
	var owner_now := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if owner_now != self and (owner_now == null or not _results.is_ancestor_of(owner_now)):
		_results.visible = false


func _look() -> void:
	UiKit.clear(_list)
	var wanted := text.strip_edges().to_lower()
	_results.visible = wanted.length() >= 2
	if not _results.visible:
		return
	for title in screens:
		if title.to_lower().begins_with(wanted):
			_add(title, "Screen", null, screen_chosen.emit.bind(title))
	for team in league.teams:
		if wanted in team.full_name().to_lower() or wanted == team.id.to_lower():
			_add(team.full_name(), team.record_text(), UiKit.team_picture(team), team_chosen.emit.bind(team))
	if league.world:
		for world_league in league.world.leagues:
			for club in world_league.teams:
				if wanted in club.full_name().to_lower() and _list.get_child_count() < 6:
					_add(club.full_name(), world_league.name, UiKit.team_picture(club), team_chosen.emit.bind(club))
	_add_players(wanted)
	if _list.get_child_count() == 0:
		UiKit.label(_list, "Nobody by that name.", UiKit.SMALL, UiKit.MUTED)
	_results.reset_size()
	_results.global_position = global_position + Vector2(size.x - maxf(_results.size.x, size.x), size.y + 4)


## The best players first, since there can be many with the same name.
func _add_players(wanted: String) -> void:
	var found: Array = []
	for team in league.teams:
		for player in team.everyone():
			if wanted in player.full_name().to_lower():
				found.append([player, team])
	for player: Player in league.free_agents + league.draft.prospects:
		if wanted in player.full_name().to_lower():
			found.append([player, null])
	if league.world:
		var known := {}
		for entry: Array in found:
			known[entry[0]] = true
		for world_league in league.world.leagues:
			for club in world_league.teams:
				for player in club.roster:
					if wanted in player.full_name().to_lower() and not known.has(player):
						found.append([player, club])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0].overall() > b[0].overall())
	for entry: Array in found.slice(0, maxi(MOST - _list.get_child_count(), 0)):
		var player: Player = entry[0]
		var team: Team = entry[1]
		var place: String = (team.code if team is WorldTeam else team.id) if team else ("Draft class" if player in league.draft.prospects else "Free agent")
		_add(player.full_name(), "%s  %d  %s" % [player.position, player.overall(), place], UiKit.team_picture(team) if team else null, player_chosen.emit.bind(player))


func _add(title: String, note: String, icon: Texture2D, action: Callable) -> void:
	var button := UiKit.button(_list, title, func() -> void:
		close()
		action.call())
	button.theme_type_variation = "Segment"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(340, 26)
	button.icon = icon if icon else Icons.of("open", 14)
	button.clip_text = true
	var side := UiKit.label(button, note, UiKit.TINY, UiKit.MUTED)
	side.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	side.offset_right = -10
	side.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
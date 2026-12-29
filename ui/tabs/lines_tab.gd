class_name LinesTab
extends HubTab
## The depth chart: who plays where. Drag a player onto another place, or click a place and choose.
## Choosing someone who already plays swaps the two players. Lines and pairs show how well they fit together, and every
## line has a job. The special teams units are on a page of their own.

const TITLES := {"LW": "Left wing", "C": "Center", "RW": "Right wing", "LD": "Left defense", "RD": "Right defense", "G": "Goalie"}
const CARD_HEIGHT := 84
const PARTS: Array[String] = ["Even strength", "Special teams"]
## The places of a power play unit, in the order of Lines.special_units, and of a penalty kill unit.
const POWER_ROLES: Array[String] = ["Left side", "Right side", "Slot", "Net front", "Blue line"]
const KILL_ROLES: Array[String] = ["Forward", "Forward", "Defense", "Defense"]

var _status: Label
var _auto: Button
var _forwards: VBoxContainer
var _defense: VBoxContainer
var _bench: VBoxContainer
var _lines: Dictionary
var _units: Dictionary
var _part := 0


func _ready() -> void:
	var bar := _head("Lines")
	UiKit.segments(bar, PARTS, 0, func(index: int) -> void:
		_part = index
		refresh.call_deferred())
	_status = UiKit.paragraph(bar, "", UiKit.SMALL, UiKit.MUTED)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_auto = UiKit.button(bar, "Pick the best lines for me", func() -> void:
		for kind: String in _kinds():
			league.user_team.lines.erase(kind)
		changed.emit(["The best lines are picked before every game.", "The best special teams are picked before every game."][_part]))
	_auto.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var parts := UiKit.row(self, UiKit.SPACE)
	parts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ice := Control.new()
	ice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ice.size_flags_stretch_ratio = 5.2
	parts.add_child(ice)
	ice.add_child(RinkDrawing.new())
	var inside := UiKit.margin(ice, 16, 10)
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var lineup := UiKit.row(inside, 26)
	_forwards = UiKit.scroll(lineup)
	(_forwards.get_parent() as Control).size_flags_stretch_ratio = 1.5
	_defense = UiKit.scroll(lineup)
	for column: Control in [_forwards, _defense]:
		column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bench = UiKit.scroll(parts)


func refresh() -> void:
	var team := league.user_team
	var is_automatic := not _kinds().any(func(kind: String) -> bool: return team.lines.has(kind))
	_auto.disabled = is_automatic
	_auto.text = ["Pick the best lines for me", "Pick the best units for me"][_part]
	_status.text = "Your coach picks the best before every game. Change any place to take over." if is_automatic \
		else "These are your choices. If someone is hurt or leaves, the best player left takes his place."
	for column: Node in [_forwards, _defense, _bench]:
		UiKit.clear(column)
	if not team.everyone().any(func(player: Player) -> bool: return player.is_goalie()):
		_status.text = "You have no goalie. Sign or trade for one to see your lines."
		return
	_lines = team.lineup()
	_units = Lines.special_units(team, _lines)
	if _part == 1:
		_build_special(_forwards, "power", POWER_ROLES, "power play")
		_build_special(_defense, "kill", KILL_ROLES, "penalty kill")
		_build_bench()
		return
	_build_units(_forwards, "forwards", Team.FORWARD_SLOTS, "line")
	_build_units(_defense, "defense", Team.DEFENSE_SLOTS, "pair")
	var box := _build_unit(_defense, "Goalie")
	var row: HBoxContainer = box.get_child(1)
	_build_place(row, "goalie", 0, 0, "G")
	UiKit.paragraph(row, "He starts most games. The coach rests him after a long run of games or when he played yesterday, so in the regular season the backup gets about three in ten.", UiKit.SMALL, UiKit.MUTED).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_build_bench()


## What the page that is shown decides about, as keys of Team.lines.
func _kinds() -> Array:
	return ["power", "kill"] if _part == 1 else ["forwards", "defense", "goalie", "jobs"]


## Two units with a card for each place, in two rows.
func _build_special(parent: Node, kind: String, roles: Array[String], word: String) -> void:
	var how := "power_play" if kind == "power" else "penalty_kill"
	var shape: String = Tactics.plan_for(league.user_team)[how]
	for unit in 2:
		var box := UiKit.column(parent, 3)
		box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var heading := UiKit.panel_title(box, "%s %s" % [["First", "Second"][unit], word])
		if unit == 0:
			UiKit.more_button(heading, TacticsTab.CHOICES.get(shape, shape.capitalize()), func() -> void: tab_wanted.emit("Tactics"))
		var players: Array = _units[kind][unit]
		var rows: Array = [[4, 0, 1], [2, 3]] if kind == "power" else [[0, 1], [2, 3]]
		for places: Array in rows:
			var row := UiKit.row(box, 8)
			row.size_flags_vertical = Control.SIZE_EXPAND_FILL
			for place: int in places:
				if place < players.size():
					_build_special_place(row, kind, unit, place, roles[place])


func _build_special_place(parent: Node, kind: String, unit: int, place: int, role: String) -> void:
	var player: Player = _units[kind][unit][place]
	var card := _card(parent, player, role, "")
	card.pressed.connect(func() -> void: _choose_special(card, kind, unit, place, role, player))
	card.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _start_drag(card, player),
		func(_at: Vector2, data: Variant) -> bool: return data is Player and data != player and data in _everyone_playing() and not data.is_goalie(),
		func(_at: Vector2, data: Variant) -> void: _put_special.call_deferred(kind, unit, place, data))


func _choose_special(card: Control, kind: String, unit: int, place: int, role: String, current: Player) -> void:
	var options: Array[Player] = _everyone_playing().filter(func(player: Player) -> bool: return player != null and not player.is_goalie())
	var value := Lines._power_play_value if kind == "power" else Lines._killer_value
	options = Lines._ranked(options, value)
	_open_menu(card, "%s: who plays here?" % role, options, current, "", func(player: Player) -> void: _put_special(kind, unit, place, player))


func _put_special(kind: String, unit: int, place: int, player: Player) -> void:
	var ids := _ids(_units[kind])
	for row: Array in ids:
		var found := row.find(player.id)
		if found >= 0:
			row[found] = ids[unit][place]
	ids[unit][place] = player.id
	league.user_team.lines[kind] = ids
	changed.emit("Your special teams are saved for every game from now on.")


## How well a line or a pair fits together, with the reasons that matter most below it.
func _build_chemistry(box: VBoxContainer, players: Array) -> void:
	var found := Lines.chemistry(players, league.user_team.together)
	var heading := box.get_child(0)
	var color := UiKit.GOOD if found["value"] >= 0.57 else (UiKit.MUTED if found["value"] >= 0.41 else UiKit.WARNING)
	var word := UiKit.label(heading, "%s fit" % found["word"], UiKit.SMALL, color)
	word.add_theme_font_override("font", UiKit.bold_font)
	word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var reasons: Array = found["reasons"]
	word.tooltip_text = "\n".join(reasons.map(func(reason: Dictionary) -> String: return "%s  %s" % ["+" if reason["value"] > 0.0 else "-", reason["text"]]))
	word.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := UiKit.row(box, 14)
	for reason: Dictionary in reasons.slice(0, 2 if players.size() == 3 else 1):
		var is_good: bool = reason["value"] > 0.0
		var text := UiKit.short_label(row, "%s %s" % ["+" if is_good else "-", reason["text"]], UiKit.TINY, UiKit.GOOD if is_good else UiKit.WARNING)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.tooltip_text = word.tooltip_text
		text.mouse_filter = Control.MOUSE_FILTER_PASS


## The job of a line. The first choice leaves it to the coach.
func _build_job(heading: Node, unit: int, jobs: Array[String]) -> void:
	var saved: Array = league.user_team.lines.get("jobs", ["", "", "", ""])
	var keys: Array = Lines.JOBS.keys()
	var items: Array = ["Coach: %s" % jobs[unit].capitalize()] + keys.map(func(key: String) -> String: return key.capitalize())
	var choice := UiKit.option(heading, items, func(index: int) -> void:
		var wanted := saved.duplicate()
		wanted.resize(_lines["forwards"].size())
		wanted[unit] = "" if index == 0 else keys[index - 1]
		league.user_team.lines["jobs"] = wanted.map(func(job: Variant) -> String: return str(job) if job else "")
		changed.emit.call_deferred("The line knows its job."))
	choice.select(keys.find(saved[unit]) + 1 if unit < saved.size() else 0)
	choice.tooltip_text = "What the line is for: whom it meets, where it starts and how it plays.\n%s" % Lines.JOBS[jobs[unit]]
	for i in keys.size():
		choice.get_popup().set_item_tooltip(i + 1, Lines.JOBS[keys[i]])


func _build_units(parent: Node, kind: String, slots: Array[String], word: String) -> void:
	var jobs := Lines.jobs(league.user_team, _lines["forwards"])
	for unit in _lines[kind].size():
		var box := _build_unit(parent, "%s %s" % [["First", "Second", "Third", "Fourth"][unit], word])
		var heading := box.get_child(0)
		var there: Array = _lines[kind][unit].filter(func(player: Player) -> bool: return player != null)
		if there.size() == slots.size():
			var total: int = there.reduce(func(sum: int, player: Player) -> int: return sum + player.overall(), 0)
			var average := roundi(total / float(slots.size()))
			UiKit.headline(heading, str(average), UiKit.TITLE, UiKit.rating_color(average)).tooltip_text = "Average rating"
			_build_chemistry(box, there)
		if kind == "forwards":
			_build_job(heading, unit, jobs)
		var row: HBoxContainer = box.get_child(1)
		for slot in slots.size():
			_build_place(row, kind, unit, slot, slots[slot])


## The heading of a line and the row its players stand in, as tall as there is room for.
func _build_unit(parent: Node, title: String) -> VBoxContainer:
	var box := UiKit.column(parent, 3)
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UiKit.panel_title(box, title)
	UiKit.row(box, 8).size_flags_vertical = Control.SIZE_EXPAND_FILL
	return box


## One place in the lineup: a card that can be clicked, dragged and dropped on.
func _build_place(parent: Node, kind: String, unit: int, slot: int, role: String) -> void:
	var player: Player = _lines["goalie"] if kind == "goalie" else _lines[kind][unit][slot]
	if player == null:
		_build_empty(parent, kind, unit, slot, role)
		return
	var note := Handedness.note(player, role, league.rules)
	if not player.is_healthy():
		note = "Injured, but there is nobody else"
	elif player in league.user_team.reserves:
		note = "From the reserves"
	var card := _card(parent, player, role, note)
	card.pressed.connect(func() -> void: _choose_for(card, kind, unit, slot, role, player))
	card.set_drag_forwarding(
		func(_at: Vector2) -> Variant: return _start_drag(card, player),
		func(_at: Vector2, data: Variant) -> bool: return data is Player and data != player and data.group() == _group(kind) and data.is_healthy(),
		func(_at: Vector2, data: Variant) -> void: _put.call_deferred(kind, unit, slot, data))


func _build_empty(parent: Node, kind: String, unit: int, slot: int, role: String) -> void:
	var card := UiKit.button(parent, "%s: nobody" % TITLES[role], func() -> void: pass)
	card.pressed.connect(func() -> void: _choose_for(card, kind, unit, slot, role, null))
	card.custom_minimum_size = Vector2(120, CARD_HEIGHT)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.clip_text = true


static func _group(kind: String) -> String:
	return {"forwards": "F", "defense": "D", "goalie": "G"}[kind]


func _card(parent: Node, player: Player, role: String, note: String) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(120, CARD_HEIGHT)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.tooltip_text = "%s\n%s\nHockey sense %d: %s.\nClick to choose someone else, or drag him to another place." % [player.full_name(), note if note != "" else "A natural fit", Sense.total(player), SenseRows.cell(player)["tip"]]
	card.accessibility_name = "%s: %s" % [TITLES.get(role, role), player.full_name()]
	parent.add_child(card)
	card.clip_contents = true
	var team := league.user_team
	var row := UiKit.row(card, 9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_right = -9
	var plate := ColorRect.new()
	plate.color = Palette.deep_color(team.primary, team.secondary)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate.size_flags_stretch_ratio = 0.78
	row.add_child(plate)
	PortraitView.make(plate, player, team, 0).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var words := UiKit.column(row, -2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := UiKit.row(words, 4)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var place := UiKit.short_label(top, TITLES.get(role, role).to_upper(), UiKit.TINY, UiKit.MUTED)
	place.add_theme_font_override("font", UiKit.label_font)
	place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.headline(top, str(player.overall()), UiKit.HEADING, UiKit.rating_color(player.overall()))
	# The last name in full counts for more than the first name.
	for text: Array in [["%s. %s" % [player.first_name.left(1), player.last_name], UiKit.BODY, UiKit.TEXT],
			[note.get_slice(":", 0) if note != "" else "#%d, %s %s" % [player.number, "catches" if player.is_goalie() else "shoots", "left" if player.hand() == "L" else "right"], UiKit.TINY, UiKit.WARNING if note != "" else UiKit.MUTED],
			[_season_line(player), UiKit.TINY, UiKit.TEXT]]:
		var line := UiKit.short_label(words, text[0], text[1], Palette.readable(text[2], UiKit.RAISED))
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if text[1] == UiKit.BODY:
			line.add_theme_font_override("font", UiKit.bold_font)
	return card

## Such as "14 GP, 2 G, 8 A".
func _season_line(player: Player) -> String:
	var stats := _recent_stats(player)
	var games := int(stats.get("gp", 0))
	if games == 0:
		return "No games yet"
	if player.is_goalie():
		return "%d GP, %s" % [games, ("%.3f" % Player.save_percentage(stats)).trim_prefix("0")]
	return "%d GP, %d G, %d A" % [games, int(stats.get("g", 0)), int(stats.get("a", 0))]


func _start_drag(from: Control, player: Player) -> Player:
	var ghost := PanelContainer.new()
	ghost.add_theme_stylebox_override("panel", UiKit.box(UiKit.ACCENT.darkened(0.5), 10, 6))
	UiKit.label(ghost, "%s  %d" % [player.full_name(), player.overall()], UiKit.BODY, Color.WHITE)
	from.set_drag_preview(ghost)
	return player


func _choose_for(card: Control, kind: String, unit: int, slot: int, role: String, current: Player) -> void:
	var options: Array[Player] = []
	for position in Player.POSITIONS:
		for player in league.user_team.depth(position):
			if player.group() == _group(kind) and player.is_healthy():
				options.append(player)
	_open_menu(card, "%s: who plays here?" % TITLES.get(role, role), options, current, "   (not playing)", func(player: Player) -> void: _put(kind, unit, slot, player))


## A list of players to choose from below a card. `note` marks those outside the lineup.
func _open_menu(card: Control, title: String, options: Array[Player], current: Player, note: String, on_chosen: Callable) -> void:
	var menu := PopupMenu.new()
	menu.add_separator(title)
	var playing := _everyone_playing()
	for player in options:
		menu.add_radio_check_item("%d   %s   %s, %s %s%s" % [
			player.overall(), player.full_name(), player.position, "catches" if player.is_goalie() else "shoots", player.hand(), "" if player in playing else note])
		menu.set_item_checked(-1, player == current)
	menu.index_pressed.connect(func(index: int) -> void:
		if options[index - 1] != current:
			on_chosen.call(options[index - 1]))
	menu.popup_hide.connect(menu.queue_free, CONNECT_DEFERRED)
	add_child(menu)
	menu.position = Vector2i(card.get_screen_position() + Vector2(0, card.size.y))
	menu.popup()


func _everyone_playing() -> Array[Player]:
	var playing: Array[Player] = [_lines["goalie"]]
	for kind: String in ["forwards", "defense"]:
		for unit: Array in _lines[kind]:
			playing.append_array(unit)
	return playing


## Active players without a place, who can be dragged into the lineup.
func _build_bench() -> void:
	var box := UiKit.panel(_bench, "Not playing")
	var playing := _everyone_playing()
	var found := false
	for position in Player.POSITIONS:
		for player in league.user_team.depth(position):
			if player in playing:
				continue
			found = true
			var row := UiKit.row(box, 8)
			PortraitView.make(row, player, league.user_team, 44)
			var words := UiKit.column(row, -3)
			words.alignment = BoxContainer.ALIGNMENT_CENTER
			var link := _player_link(words, player, UiKit.BODY)
			UiKit.caption(words, TITLES.get(player.position, "Defense"))
			link.tooltip_text = "%s\nDrag him onto a place in the lineup, or click to see his page." % player.full_name()
			link.set_drag_forwarding(func(_at: Vector2) -> Variant: return _start_drag(link, player) if player.is_healthy() else null, Callable(), Callable())
			UiKit.headline(row, str(player.overall()), UiKit.HEADING, UiKit.rating_color(player.overall()))
			if not player.is_healthy():
				UiKit.label(box, "%s, out %s" % [player.injury, UiKit.plural(player.injury_days, "day")], UiKit.TINY, UiKit.WARNING).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not found:
		UiKit.paragraph(box, "Everyone on the active roster is in the lineup.", UiKit.SMALL, UiKit.MUTED)


func _put(kind: String, unit: int, slot: int, player: Player) -> void:
	var ids := {"forwards": _ids(_lines["forwards"]), "defense": _ids(_lines["defense"]), "goalie": (_lines["goalie"] as Player).id}
	if kind == "goalie":
		ids["goalie"] = player.id
	else:
		var old: int = ids[kind][unit][slot]
		for row: Array in ids[kind]:
			var found := row.find(player.id)
			if found >= 0:
				row[found] = old
		ids[kind][unit][slot] = player.id
	league.user_team.lines.merge(ids, true)
	changed.emit("Your lines are saved for every game from now on.")


static func _ids(units: Array) -> Array:
	var result: Array = []
	for unit: Array in units:
		result.append(unit.map(func(player: Player) -> int: return player.id if player else 0))
	return result

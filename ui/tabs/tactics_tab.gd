class_name TacticsTab
extends HubTab
## How the team plays. Every choice has a price, so the best one depends on the roster and on who we meet. The coach
## decides about everything the GM leaves alone. The whole plan is on the left, one part of it at a time on the right.

const TITLES := {
	"forecheck": "Forecheck", "backcheck": "Backcheck", "defense": "In our own end", "breakout": "Breakout", "attack": "Attack", "offense": "Shooting",
	"power_play": "Power play", "penalty_kill": "Penalty kill", "ice_time": "Ice time", "match_lines": "Match lines at home", "pull_goalie": "Pull the goalie", "adjust": "Change with the score",
}
## Names for choices that need more than their own word.
const CHOICES := {
	"no": "No", "yes": "Yes", "ice_time/stars": "Lean on the stars", "ice_time/roll": "Roll four lines", "offense/shoot": "Shoot more", "offense/patient": "Wait for it",
	"forecheck/balanced": "1-2-2", "forecheck/aggressive": "2-1-2, hard", "forecheck/trap": "1-3-1 trap", "backcheck/hard": "Everyone back", "backcheck/high": "One stays up",
	"defense/balanced": "Zones", "defense/pressure": "Man to man", "breakout/balanced": "Short passes", "breakout/stretch": "Long passes", "breakout/safe": "Off the glass",
	"attack/rush": "Off the rush", "attack/cycle": "Dump and cycle", "attack/points": "From the points",
}
const PARTS := {
	"Without the puck": ["forecheck", "backcheck", "defense"], "With the puck": ["breakout", "attack", "offense"],
	"Special teams": ["power_play", "penalty_kill"], "The bench": ["ice_time", "match_lines", "pull_goalie", "adjust"],
}

var _status: Label
var _auto: Button
var _switch: HBoxContainer
var _plan: VBoxContainer
var _list: VBoxContainer
var _part := 0


func _ready() -> void:
	var bar := _head("Tactics")
	_status = UiKit.paragraph(bar, "", UiKit.SMALL, UiKit.MUTED)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_auto = UiKit.button(bar, "Let my coach decide", func() -> void:
		league.user_team.tactics = {}
		changed.emit("Your coach picks tactics that suit the roster."))
	_auto.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var halves := UiKit.row(self, UiKit.SPACE)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_plan = UiKit.scroll(halves)
	var right := UiKit.column(halves, UiKit.SPACE)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 3.4
	_switch = UiKit.row(right, 0)
	_list = UiKit.scroll(right)
	for column: Control in [_plan, _list]:
		column.size_flags_vertical = Control.SIZE_EXPAND_FILL


func refresh() -> void:
	var team := league.user_team
	var theirs := _next_opponent()
	_auto.disabled = team.tactics.is_empty()
	_status.text = "Your coach picks what suits the roster and stops the next opponent. Change anything you like." if team.tactics.is_empty() \
		else "Your choices are used in every game. Your coach decides about the rest."
	var coach := Tactics.suggest(team, theirs)
	var chosen := Tactics.plan_for(team, theirs)
	UiKit.clear(_switch)
	UiKit.segments(_switch, PARTS.keys(), _part, func(index: int) -> void:
		_part = index
		refresh.call_deferred())
	UiKit.clear(_plan)
	_build_plan(chosen)
	_build_opponent(theirs)
	UiKit.clear(_list)
	for topic: String in PARTS.values()[_part]:
		var box := UiKit.panel(_list, TITLES[topic])
		(box.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
		_build_topic(box, topic, chosen, coach)


func _next_opponent() -> Team:
	var fixture := league.next_fixture(league.user_team)
	if fixture == null:
		return null
	return fixture.away if fixture.home == league.user_team else fixture.home


static func _word(topic: String, choice: String) -> String:
	return CHOICES.get("%s/%s" % [topic, choice], CHOICES.get(choice, choice.capitalize()))


## Everything at a glance, and who decided it.
func _build_plan(chosen: Dictionary) -> void:
	var box := UiKit.panel(_plan, "Game plan")
	box.add_theme_constant_override("separation", 1)
	for i in PARTS.size():
		for topic: String in PARTS.values()[i]:
			var row := UiKit.row(box, 8)
			var link := UiKit.link(row, TITLES[topic], func() -> void:
				_part = i
				refresh.call_deferred(), UiKit.SMALL)
			link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var is_ours := Tactics.is_set(league.user_team.tactics, topic)
			var word := UiKit.label(row, _word(topic, chosen[topic]), UiKit.SMALL, UiKit.TEXT if is_ours else UiKit.MUTED)
			word.tooltip_text = "Your choice" if is_ours else "Your coach's choice"
			word.mouse_filter = Control.MOUSE_FILTER_PASS
			if is_ours:
				word.add_theme_font_override("font", UiKit.bold_font)
	UiKit.paragraph(box, "White: your choice. Grey: your coach's.", UiKit.TINY, UiKit.MUTED)


## What the next team usually does, for a GM who wants to answer it.
func _build_opponent(theirs: Team) -> void:
	if theirs == null:
		return
	var box := UiKit.panel(_plan, "Next opponent")
	_team_link(box, theirs)
	var habits := Tactics.plan_for(theirs)
	for topic: String in ["forecheck", "backcheck", "defense", "attack", "power_play"]:
		var row := UiKit.row(box, 8)
		UiKit.caption(row, TITLES[topic]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiKit.label(row, _word(topic, habits[topic]), UiKit.SMALL)


## The choices side by side, each with a drawing, its name and what it does.
func _build_topic(box: VBoxContainer, topic: String, chosen: Dictionary, coach: Dictionary) -> void:
	var is_ours := Tactics.is_set(league.user_team.tactics, topic)
	if is_ours:
		UiKit.more_button(box.get_child(0), "Leave it to my coach", func() -> void:
			league.user_team.tactics.erase(topic)
			changed.emit.call_deferred("Your coach decides about this from now on."))
	var options: Dictionary = Tactics.OPTIONS[topic]
	var row := UiKit.row(box, UiKit.SPACE)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for key: String in options:
		var is_on: bool = chosen[topic] == key
		var tile := Button.new()
		tile.custom_minimum_size = Vector2(130, 150)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.clip_contents = true
		tile.accessibility_name = "%s: %s%s" % [TITLES[topic], _word(topic, key), ", chosen" if is_on else ""]
		tile.pressed.connect(func() -> void:
			if not is_on or not is_ours:
				league.user_team.tactics[topic] = key
				changed.emit.call_deferred("Your tactics are saved for every game from now on."))
		row.add_child(tile)
		var inside := UiKit.column(tile, 0)
		inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var drawing := TacticDrawing.new()
		drawing.play = "%s/%s" % [topic, key]
		drawing.dim = not is_on
		drawing.size_flags_vertical = Control.SIZE_EXPAND_FILL
		inside.add_child(drawing)
		var plate := PanelContainer.new()
		plate.add_theme_stylebox_override("panel", UiKit.box(UiKit.TEXT if is_on else Color(UiKit.RAISED, 0.8), 10, 3, 0))
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inside.add_child(plate)
		var ink := Palette.ink_on(UiKit.TEXT)
		var title := UiKit.row(plate, 6)
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.headline(title, _word(topic, key), UiKit.TITLE, ink if is_on else UiKit.TEXT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if coach[topic] == key:
			UiKit.caption(title, "Coach's pick", Color(ink, 0.75) if is_on else UiKit.MUTED).mouse_filter = Control.MOUSE_FILTER_IGNORE
		if is_on:
			UiKit.picture(title, Icons.of("check", 16), 16).modulate = ink
		var words := UiKit.paragraph(UiKit.margin(inside, 10, 5), options[key], UiKit.SMALL, UiKit.TEXT if is_on else UiKit.MUTED)
		words.custom_minimum_size.y = 58
		(words.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE

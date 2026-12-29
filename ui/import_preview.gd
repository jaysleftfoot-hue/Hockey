class_name ImportPreview
extends VBoxContainer
## Shows what a roster file holds before anything changes: the players, which team is which, and
## everything that needs attention. Then asks where the players should go.

signal cancelled
signal failed(text: String)
signal league_built(league: League)
signal replace_confirmed

const NOTES_SHOWN := 200

var file_name := ""
## The league being played, or null on the start screen.
var league: League
var pack := ""
## The contents of the pack's league.json, or empty if it is gone.
var pack_data := {}
var roster_import: RosterImport

var _summary: Label
var _notes: VBoxContainer
var _start: Button
var _replace: Button


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	var file := roster_import.file
	UiKit.short_label(self, "Check %s" % file_name, UiKit.HEADING).add_theme_font_override("font", UiKit.head_font)
	_summary = UiKit.paragraph(self, "")
	var halves := UiKit.row(self, 12)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := UiKit.column(halves, 10)
	_build_teams(UiKit.panel(left, "Which team is which?"))
	(left.get_child(0) as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	var notes_box := UiKit.panel(left, "Good to know")
	(left.get_child(1) as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	_notes = UiKit.scroll(notes_box)
	_build_players(UiKit.column(halves), file)

	var actions := UiKit.row(self, 8)
	_start = UiKit.main_button(actions, "Start a new league with these", _on_start_new)
	if league:
		_replace = UiKit.button(actions, "Replace rosters in my league", _on_replace)
	UiKit.button(actions, "Cancel", func() -> void: cancelled.emit())
	if league and RosterImport.replace_problem(league) != "":
		_replace.disabled = true
		UiKit.paragraph(self, RosterImport.replace_problem(league), UiKit.SMALL, UiKit.MUTED)
	_refresh()


func _build_teams(box: VBoxContainer) -> void:
	var list := UiKit.scroll(box)
	var teams: Array = roster_import.teams
	for label: String in roster_import.team_labels():
		var row := UiKit.row(list)
		var squad: Dictionary = roster_import.file.squads[label]
		var text := UiKit.label(row, "%s  (%s)" % [label, UiKit.plural(squad["players"].size() + squad["reserves"].size(), "player")])
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.clip_text = true
		var choice := OptionButton.new()
		choice.custom_minimum_size.x = 250
		choice.clip_text = true
		choice.fit_to_longest_item = false
		choice.add_item("Skip these players")
		for team: Dictionary in teams:
			choice.add_item("%s %s" % [team.get("city", ""), team.get("name", "")])
			if str(team["id"]) == roster_import.mapping[label]:
				choice.select(choice.item_count - 1)
		choice.item_selected.connect(func(index: int) -> void:
			roster_import.mapping[label] = str(teams[index - 1]["id"]) if index > 0 else RosterImport.SKIP
			_refresh())
		row.add_child(choice)


func _build_players(box: VBoxContainer, file: RosterFile) -> void:
	var table := StatTable.make(box, [
		StatTable.col("Player", 150, {"left": true, "grow": 2.0}), StatTable.col("Team", 90, {"left": true, "grow": 1.0}), StatTable.col("Pos", 44, {"left": true}), StatTable.col("Hand", 50, {"left": true}),
		StatTable.col("Age", 44), StatTable.col("OVR", 52, {"kind": "rating", "tip": "Overall"}), StatTable.col("Salary", 78, {"kind": "money"}), StatTable.col("Years", 54)])
	var rows: Array[StatTable.Row] = []
	for label: String in file.squads:
		for list: String in ["players", "reserves"]:
			for entry: Dictionary in file.squads[label][list]:
				rows.append(StatTable.row(_player_row(entry, label, list == "reserves")))
	table.set_rows(rows)
	UiKit.label(box, "A dash means the file doesn't say. The game fills it in.", UiKit.SMALL, UiKit.MUTED)


static func _player_row(entry: Dictionary, team: String, in_reserves: bool) -> Array:
	var player := Player.new()
	player.position = entry["position"]
	player.shoots = str(entry.get("shoots", "L"))
	var names := Player.GOALIE_RATINGS if player.is_goalie() else Player.SKATER_RATINGS
	for key: String in entry["ratings"]:
		player.set_rating(key, entry["ratings"][key])
	var cell := {"text": ("%s %s" % [entry["first_name"], entry["last_name"]]).strip_edges(), "sort": str(entry["last_name"])}
	if in_reserves:
		cell.merge({"note": "reserves", "note_color": UiKit.MUTED})
	return [
		cell, team, player.position, player.hand() if entry.has("shoots") else "-", entry.get("age", "-"),
		player.overall() if entry["ratings"].size() == names.size() else "-", int(entry["salary"]) if entry.has("salary") else "-", entry.get("contract_years", "-")]


func _refresh() -> void:
	var file := roster_import.file
	var skipped := roster_import.unmatched_labels()
	var used := roster_import.squads_by_id().size()
	_summary.text = "Found %s on %s." % [UiKit.plural(file.player_count(), "player"), UiKit.plural(file.squads.size(), "team")]
	if skipped.is_empty():
		_summary.text += " Every team was matched."
	else:
		_summary.text += " %s will be skipped unless you choose a team: %s." % [UiKit.plural(skipped.size(), "team"), ", ".join(skipped.slice(0, 6)) + (" and more" if skipped.size() > 6 else "")]
	_start.disabled = used == 0
	if _replace:
		_replace.disabled = used == 0 or RosterImport.replace_problem(league) != ""
	UiKit.clear(_notes)
	var notes: Array[String] = roster_import.roster_notes(league.rules if league else LeagueLoader.complete_rules(pack_data.get("rules", {})))
	notes = file.problems + notes
	for note in notes.slice(0, NOTES_SHOWN):
		UiKit.paragraph(_notes, note, UiKit.SMALL, UiKit.WARNING if note in file.problems else UiKit.TEXT)
	if notes.size() > NOTES_SHOWN:
		UiKit.label(_notes, "And %d more." % (notes.size() - NOTES_SHOWN), UiKit.SMALL, UiKit.MUTED)
	if notes.is_empty():
		UiKit.label(_notes, "Nothing is wrong with this file.", UiKit.SMALL, UiKit.GOOD)


func _on_start_new() -> void:
	if league:
		UiKit.confirm(self, "Start a new league", "This leaves the league you're playing. Anything since your last save is lost, and saving the new league replaces the saved one.",
			"Start a new league", _build_league)
	else:
		_build_league()


func _build_league() -> void:
	var known: Array = (pack_data.get("teams", []) as Array).map(func(team: Dictionary) -> String: return str(team["id"]))
	for id: String in roster_import.squads_by_id():
		if not id in known:
			failed.emit("The league pack this league came from has changed or is gone, so a new league can't be made from here. Go to the main menu, choose a league and import from Settings there.")
			return
	var data := pack_data.duplicate(true)
	roster_import.add_to_pack(data)
	var loader := LeagueLoader.new()
	var built := loader.build(data, pack, randi())
	if built:
		league_built.emit(built)
	else:
		failed.emit(loader.error)


func _on_replace() -> void:
	var squads := roster_import.squads_by_id()
	var names: Array[String] = []
	for id: String in squads:
		names.append(league.team_by_id(id).name)
	UiKit.confirm(self, "Replace rosters", ("This changes the rosters of %s: %s.\n\nTheir players who aren't in the file lose their contracts and become free agents. Your open offers to free agents are withdrawn, and trade offers for players who move are dropped. "
		+ "Results, history and careers stay.\n\nA backup of your league is saved first, so you can go back.") % [
			UiKit.plural(squads.size(), "team"), ", ".join(names.slice(0, 8)) + (" and more" if names.size() > 8 else "")],
		"Replace rosters", func() -> void: replace_confirmed.emit())

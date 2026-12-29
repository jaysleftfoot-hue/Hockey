class_name ScoutReport
extends VBoxContainer
## What the user's scouts know about a prospect, and what they spend on him every week.

const CHOICES: Array[String] = ["Off", "0", "25", "50", "100"]


static func make(parent: Node, league: League, player: Player, on_changed: Callable) -> ScoutReport:
	var report := ScoutReport.new()
	report.add_theme_constant_override("separation", 5)
	report.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(report)
	if player.verdict != "":
		report._show_verdict(player)
	var share := Scouting.share(player)
	var row := UiKit.row(report, 10)
	UiKit.label(row, "Scouted", UiKit.SMALL, UiKit.MUTED)
	Meter.make(row, share, 1.0, UiKit.GOOD if share >= 1.0 else UiKit.ACCENT, 8.0)
	UiKit.headline(row, "%d%%" % roundi(share * 100.0), UiKit.TITLE)
	if league.phase in [League.PRESEASON, League.SEASON, League.PLAYOFFS] and share < 1.0:
		report._show_choices(league, player, on_changed)
	return report


func _show_verdict(player: Player) -> void:
	var is_gem := player.verdict == "gem"
	var words := UiKit.column(self, 0)
	if Generational.is_one(player):
		var great := Generational.is_great(player)
		UiKit.headline(words, "One of a kind" if great else "Generational", UiKit.HEADING, Color("b98cff") if great else Color("ffc83d"))
		UiKit.paragraph(words, "There has never been anyone like him, and there never will be again" if great else "The kind of player who comes along once in years", UiKit.SMALL, UiKit.MUTED)
		return
	UiKit.headline(words, "Gem" if is_gem else "Bust", UiKit.HEADING, UiKit.GOOD if is_gem else UiKit.BAD)
	UiKit.paragraph(words, "Far better than people think" if is_gem else "Not nearly as good as people think", UiKit.SMALL, UiKit.MUTED)


func _show_choices(league: League, player: Player, on_changed: Callable) -> void:
	UiKit.label(self, "Points a week", UiKit.SMALL, UiKit.MUTED)
	var now := Scouting.STEPS.find(int(league.scouting_board.get(player.id, -1))) + 1
	var problem := UiKit.paragraph(self, "", UiKit.SMALL, UiKit.WARNING)
	UiKit.segments(self, CHOICES, now, func(index: int) -> void:
		problem.text = Scouting.plan(league, player, Scouting.STEPS[index - 1] if index > 0 else -1)
		problem.visible = problem.text != ""
		if problem.text == "":
			on_changed.call_deferred())
	move_child(problem, -1)
	problem.visible = false

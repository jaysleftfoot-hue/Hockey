class_name Attributes
extends RefCounted
## A player's ratings as rows: what it is, a bar and the number.


## `marks` can hold a value for each rating to compare with, shown as a line on the bar.
## With `hide` only the ratings in the scouts' report are shown.
static func build(parent: Node, player: Player, marks := {}, tall := 24, hide := false) -> void:
	for key: String in Player.GOALIE_RATINGS if player.is_goalie() else Player.SKATER_RATINGS:
		var known := not hide or Scouting.knows(player, key)
		var value := int(player.rating(key)) if known else 0
		var row := UiKit.row(parent, 10)
		row.custom_minimum_size.y = tall
		var title := UiKit.label(row, key.capitalize(), UiKit.BODY if tall > 24 else UiKit.SMALL)
		title.custom_minimum_size.x = 98
		var meter := Meter.make(row, value, 99, UiKit.rating_color(value), 10.0 if tall > 24 else 8.0)
		meter.mark = marks.get(key, -1.0)
		var number := UiKit.headline(row, str(value) if known else "?", UiKit.HEADING if tall > 24 else UiKit.TITLE + 1, UiKit.rating_color(value) if known else UiKit.MUTED)
		number.custom_minimum_size.x = 28
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## The average ratings of everyone in the league who plays the same position.
static func usual(league: League, position: String) -> Dictionary:
	var totals := {}
	var count := 0
	for team in league.teams:
		for player in team.roster:
			if player.position == position:
				count += 1
				for key: String in Player.GOALIE_RATINGS if player.is_goalie() else Player.SKATER_RATINGS:
					totals[key] = float(totals.get(key, 0.0)) + player.rating(key)
	for key: String in totals:
		totals[key] /= count
	return totals

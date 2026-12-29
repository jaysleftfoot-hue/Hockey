class_name SenseRows
extends RefCounted
## A player's hockey sense for screens: bars like his ratings on his own page, words where there is little room, and one
## number for tables.

const ABOUT := "Hockey sense: what he sees and decides, whatever his legs and hands can do. It is not part of the overall."


## Whether the scouts have seen enough of a prospect to tell.
static func is_known(prospect: Player) -> bool:
	return prospect.scouted >= Scouting.FULL / 2


## Bars with a line for what is usual for his position, and what the number means when the pointer is on it.
static func build(parent: Node, player: Player, marks: Dictionary, tall := 24) -> void:
	var title := UiKit.caption(parent, "Hockey sense")
	title.tooltip_text = ABOUT
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	for part in Sense.list(player):
		var row := _row(parent, part, UiKit.BODY if tall > 24 else UiKit.SMALL)
		row.custom_minimum_size.y = tall
		var color := UiKit.rating_color(part["value"])
		Meter.make(row, part["value"], 99, color, 10.0 if tall > 24 else 8.0).mark = marks.get(part["key"], -1.0)
		var number := UiKit.headline(row, str(part["value"]), UiKit.HEADING if tall > 24 else UiKit.TITLE + 1, color)
		number.custom_minimum_size.x = 28
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var standing_out := _most_telling(player)
	if standing_out != "":
		UiKit.paragraph(parent, standing_out, UiKit.TINY, UiKit.MUTED)


## The same in words, such as "Post play   Very good".
static func build_words(parent: Node, player: Player) -> void:
	UiKit.caption(parent, "Hockey sense").tooltip_text = ABOUT
	for part in Sense.list(player):
		var row := _row(parent, part, UiKit.SMALL)
		UiKit.spacer(row)
		UiKit.label(row, part["word"], UiKit.SMALL, UiKit.rating_color(part["value"]))


static func _row(parent: Node, part: Dictionary, size: int) -> HBoxContainer:
	var row := UiKit.row(parent, 10)
	row.tooltip_text = "%s %s: %s" % [part["about"], part["word"], part["text"]]
	UiKit.label(row, part["title"], size).custom_minimum_size.x = 98
	return row


## What to know about him: his best part when it is good, or else his worst when it is poor.
static func _most_telling(player: Player) -> String:
	var parts := Sense.list(player)
	parts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a["value"] - Sense.USUAL) > absf(b["value"] - Sense.USUAL))
	var most: Dictionary = parts[0]
	if absf(most["value"] - Sense.USUAL) < 6.0:
		return ""
	return "%s: %s" % [most["title"], most["text"]]


## The average of everyone in the league who plays the same position.
static func usual(league: League, position: String) -> Dictionary:
	var totals := {}
	var count := 0
	for team in league.teams:
		for player in team.roster:
			if player.position == position:
				count += 1
				for key: String in player.sense:
					totals[key] = float(totals.get(key, 0.0)) + float(player.sense[key])
	for key: String in totals:
		totals[key] /= count
	return totals


## The column for tables, and its cell.
static func column() -> Dictionary:
	return StatTable.col("SEN", 48, {"kind": "rating", "grow": 0.3, "tip": ABOUT})


static func cell(player: Player) -> Dictionary:
	var words: Array[String] = []
	for part in Sense.list(player):
		words.append("%s %d" % [part["title"], part["value"]])
	var total := Sense.total(player)
	return {"text": str(total), "sort": total, "color": UiKit.rating_color(total), "tip": ", ".join(words)}

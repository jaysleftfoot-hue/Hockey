extends LowerThird
## CSB Sports: a row of square tiles in the right corner that turn over one after the other like cards, on a blue bar.

const TILE := 62.0
const BAR := 26.0
## A tile for a number with its label.
const FACT := 72.0


func _init() -> void:
	stand = Stand.RIGHT
	person_box = Vector2(640, TILE + BAR + 2.0)
	teams_box = Vector2(620, TILE + BAR + 2.0)


## A tile that turns over: thin, and then as high as it gets. Returns whether its writing can be seen.
func _card(area: Rect2, top: Color, bottom: Color, turn: float) -> bool:
	var high := area.size.y * turn
	if high < 1.0:
		return false
	plate(rect_points(Rect2(area.position.x, area.get_center().y - high / 2.0, area.size.x, high)), top, bottom)
	return turn > 0.93


func _bar(text: String, there: float) -> void:
	var bar := Rect2(0, TILE + 2, box.x, BAR)
	plate(rect_points(part_of(bar, there, true)), main.lightened(0.06), main.darkened(0.22))
	draw_rect(Rect2(box.x * (1.0 - there), bar.position.y, box.x * there, 1), Color(1, 1, 1, 0.35))
	if there < 0.98:
		return
	mark(Rect2(10, bar.position.y + 4, 46, 18), [Color.WHITE, accent, main])
	var x := 68.0
	if is_replay():
		draw_rect(Rect2(x, bar.position.y + 1, 74, BAR - 1), accent)
		label(Rect2(x + 4, bar.position.y, 66, BAR), "REPLAY", "tall", 19, main.darkened(0.45))
		x += 84.0
	label(Rect2(x, bar.position.y, 180, BAR), text, "tall", 19, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)


func _paint_person() -> void:
	var look := looks[c["side"]]
	var facts: Array = c["facts"]
	shadow(part_of(Rect2(Vector2.ZERO, box), stage(0.0, 0.4), true))
	_bar(heading(), stage(0.0, 0.35))
	if _card(Rect2(0, 0, TILE, TILE), look["fill"].lightened(0.06), look["deep"], stage(0.2, 0.55)):
		crest(c["side"], Rect2(6, 6, TILE - 12, TILE - 12))
	if _card(Rect2(TILE + 2, 0, TILE, TILE), Color.WHITE, Color("dfe5ee"), stage(0.27, 0.62)):
		draw_rect(Rect2(TILE + 2, 0, 3, TILE), look["trim"])
		label(Rect2(TILE + 7, 2, TILE - 8, TILE - 4), str(c["number"]), "tall", 50, dark)
	var from := TILE * 2.0 + 4.0
	var facts_wide := (FACT + 2.0) * facts.size()
	var name_area := Rect2(from, 0, box.x - from - facts_wide, TILE)
	if _card(name_area, dark.lightened(0.14), dark, stage(0.34, 0.69)):
		var room := name_area.size.x - 26.0
		label(Rect2(from + 14, 7, room, 30), name_for(room, "tall", 31, true), "tall", 31, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		label(Rect2(from + 14, 37, room, 18), line_for(room, "narrow", 18), "narrow", 18, accent, HORIZONTAL_ALIGNMENT_LEFT)
	for i in facts.size():
		var tile := Rect2(name_area.end.x + 2.0 + i * (FACT + 2.0), 0, FACT, TILE)
		if _card(tile, Color.WHITE, Color("dfe5ee"), stage(0.42 + i * 0.08, 0.76 + i * 0.08)):
			fact(tile.grow_individual(-2, -4, -2, -3), facts[i], "tall", 29, dark, "narrow", 15, main, 1.0)


func _paint_teams() -> void:
	shadow(part_of(Rect2(Vector2.ZERO, box), stage(0.0, 0.4), true))
	_bar(c["tag"], stage(0.0, 0.35))
	var half := (box.x - 2.0) / 2.0
	for side: int in [1, 0]:
		var look := looks[side]
		var x := 0.0 if side == 1 else half + 2.0
		var wide := 0.0 if c["big"][side] == "" else (92.0 if c["kind"] == "matchup" else TILE)
		var order := 0.0 if side == 1 else 0.12
		if _card(Rect2(x, 0, half - wide, TILE), look["fill"].lightened(0.06), look["deep"], stage(0.2 + order, 0.55 + order)):
			crest(side, Rect2(x + 8, 7, TILE - 14, TILE - 14))
			label(Rect2(x + TILE + 6, 0, half - wide - TILE - 16.0, TILE), team_name(side), "tall", 29, look["ink"], HORIZONTAL_ALIGNMENT_LEFT)
		if wide > 0.0 and _card(Rect2(x + half - wide, 0, wide, TILE), Color.WHITE, Color("dfe5ee"), stage(0.3 + order, 0.65 + order)):
			draw_rect(Rect2(x + half - wide, 0, 3, TILE), look["trim"])
			label(Rect2(x + half - wide + 6, 0, wide - 9, TILE), c["big"][side], "tall", 50 if c["kind"] == "summary" else 26, dark)
	# What there is to compare goes in the bar.
	var said := stage(0.7, 1.0)
	var x := 74.0 + width_of(c["tag"], "tall", 19) + 14.0
	var rows: Array = c["rows"]
	var cells := rows.size() if not rows.is_empty() else 1
	for i in cells:
		var cell := Rect2(x + (box.x - x - 8.0) / cells * i, TILE + 2, (box.x - x - 8.0) / cells, BAR)
		if rows.is_empty():
			words(cell, c["line"], "narrow", 18, Color.WHITE, said, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			compare(cell, rows[i], "tall", 19, Color.WHITE, "narrow", 16, accent.lightened(0.3), said)

extends LowerThird
## NBD Sports: one thin ribbon across the whole picture, like its score graphic at the top. It unrolls from the left with a
## shimmer along its edge, and everything stands in a single quiet line.

const HIGH := 46.0
const LOGO := 118.0


func _init() -> void:
	stand = Stand.WIDE
	person_box = Vector2(1152, HIGH)
	teams_box = Vector2(1152, HIGH)


func origin() -> Vector2:
	box.x = size.x
	return super()


## The ribbon with the logo and what it's about. Returns where the rest begins.
func _ribbon(text: String) -> float:
	var there := stage(0.0, 0.6)
	var area := part_of(Rect2(Vector2.ZERO, box), there)
	shadow(area, 0.0, 0.3)
	plate(rect_points(area), main, dark)
	_shimmer(Rect2(0, 0, area.size.x, 2.5))
	if there * box.x > LOGO:
		mark(Rect2(20, 10, LOGO - 34, 27))
	var x := LOGO
	var said := stage(0.35, 0.6)
	if is_replay():
		plate(rect_points(part_of(Rect2(x, 2.5, 82, HIGH - 2.5), said)), accent, accent.darkened(0.12))
		words(Rect2(x + 6, 2, 70, HIGH), "REPLAY", "tall", 19, dark, said, HORIZONTAL_ALIGNMENT_CENTER)
		x += 82.0
	var wide := width_of(text, "tall", 19) + 32.0
	plate(rect_points(part_of(Rect2(x, 2.5, wide, HIGH - 2.5), said)), Color("f4f6f8"), Color("d3d9e0"))
	words(Rect2(x + 8, 2, wide - 16, HIGH), text, "tall", 19, dark, said, HORIZONTAL_ALIGNMENT_CENTER)
	return x + wide


## Green to violet and back, as on the score graphic.
func _shimmer(area: Rect2) -> void:
	var tints := PackedColorArray([accent, Color("8f7bd6"), Color("5aa9c9"), accent, Color("b57bc4"), accent])
	var points := PackedVector2Array()
	for i in tints.size():
		points.append(Vector2(area.size.x * i / (tints.size() - 1.0), area.get_center().y))
	stripe(points, tints, area.size.y)


func _paint_person() -> void:
	var look := looks[c["side"]]
	var x := _ribbon(heading())
	var there := stage(0.4, 0.75)
	var rise := (1.0 - stage(0.5, 1.0)) * 12.0
	var said := stage(0.55, 1.0)
	plate(rect_points(part_of(Rect2(x, 2.5, 112, HIGH - 2.5), there)), look["fill"], look["deep"])
	if there > 0.95:
		draw_rect(Rect2(x, 2.5, 3, HIGH - 2.5), look["trim"])
		crest(c["side"], Rect2(x + 12, 6, 38, 38))
	words(Rect2(x + 54, 2, 52, HIGH), str(c["number"]), "tall", 30, look["ink"], said, HORIZONTAL_ALIGNMENT_CENTER)
	x += 112.0
	# From the right: the numbers, each with its label next to it.
	var end := box.x - 24.0
	var facts: Array = c["facts"].duplicate()
	# With many words before it, one number less.
	if x > 380.0 and facts.size() > 2 and facts[1][1] == "TONIGHT":
		facts.remove_at(1)
	for i in range(facts.size() - 1, -1, -1):
		var small := width_of(facts[i][1], "narrow", 16)
		var large := width_of(facts[i][0], "tall", 26)
		words(Rect2(end - small, 5 + rise, small + 1, HIGH - 5), facts[i][1], "narrow", 16, Color(1, 1, 1, 0.8), said)
		words(Rect2(end - small - 7 - large, 2 + rise, large + 1, HIGH - 2), facts[i][0], "tall", 26, accent, said)
		end -= small + large + 24.0
	var room := end - x - 16.0
	var name := name_for(room * 0.55, "narrow", 28)
	var name_wide := minf(width_of(name, "narrow", 28) + 2.0, room * 0.6)
	words(Rect2(x + 16, 2 + rise, name_wide, HIGH - 2), name, "narrow", 28, Color.WHITE, said)
	var line_room := room - name_wide - 20.0
	words(Rect2(x + 16 + name_wide + 16, 4 + rise, line_room, HIGH - 4), line_for(line_room, "narrow", 19), "narrow", 19, Color(1, 1, 1, 0.85), said)


func _paint_teams() -> void:
	var x := _ribbon(c["tag"])
	var there := stage(0.4, 0.75)
	var said := stage(0.55, 1.0)
	var rise := (1.0 - said) * 12.0
	var big := 0.0 if c["big"][0] == "" else (84.0 if c["kind"] == "matchup" else 46.0)
	for side: int in [1, 0]:
		var look := looks[side]
		var name_wide := minf(width_of(team_name(side, false), "narrow", 25), 130.0)
		var wide := 62.0 + name_wide + 12.0
		plate(rect_points(part_of(Rect2(x, 2.5, wide, HIGH - 2.5), there)), look["fill"], look["deep"])
		if there > 0.95:
			draw_rect(Rect2(x, 2.5, 3, HIGH - 2.5), look["trim"])
			crest(side, Rect2(x + 12, 6, 38, 38))
		words(Rect2(x + 58, 2, name_wide + 1.0, HIGH), team_name(side, false), "narrow", 25, look["ink"], said)
		x += wide
		if big > 0.0:
			plate(rect_points(part_of(Rect2(x, 2.5, big, HIGH - 2.5), there)), dark.lightened(0.12), dark)
			words(Rect2(x + 3, 2, big - 6, HIGH), c["big"][side], "bold", 29 if c["kind"] == "summary" else 20, Color.WHITE, said, HORIZONTAL_ALIGNMENT_CENTER)
			x += big
		x += 3.0
	# One line has no room for everything.
	var rows: Array = c["rows"].slice(0, 1 if c["kind"] == "matchup" else 2)
	var cells := rows.size() + (1 if c["line"] != "" and (rows.is_empty() or c["kind"] == "matchup") else 0)
	if cells == 0:
		return
	if cells > 1 and c["line"] != "" and (box.x - x - 28.0) / cells < 200.0:
		rows.clear()
		cells = 1
	var step := (box.x - x - 28.0) / cells
	for i in cells:
		var cell := Rect2(x + 10 + step * i, 3 + rise, step - 12.0, HIGH - 3)
		if i < rows.size():
			compare(cell, rows[i], "tall", 23, accent, "narrow", 16, Color(1, 1, 1, 0.85), said)
		else:
			words(cell, c["line"], "narrow", 18, Color(1, 1, 1, 0.85), said, HORIZONTAL_ALIGNMENT_CENTER)

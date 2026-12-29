extends "res://match/lower_thirds/bsn.gd"
## BonSportsNetwork, the round before the final: a tall gold frame on the right with a great crest and the last name in
## large letters below the first.


func _init() -> void:
	stand = Stand.RIGHT
	person_box = Vector2(500, 144)
	teams_box = Vector2(500, 144)


func _panel() -> float:
	var there := stage(0.0, 0.5)
	var wide := box.x * there
	frame(Rect2(box.x - wide, 0, wide, box.y), 12, accent, 2.0)
	var said := stage(0.45, 0.8)
	if said > 0.0:
		mark(Rect2(box.x - 74, 6, 58, 20))
		if is_replay():
			replay_tag(Rect2(box.x - 164, 5, 80, 22), accent, said)
	return said


func _paint_person() -> void:
	var look := looks[c["side"]]
	var said := _panel()
	var there := stage(0.25, 0.6)
	# The crest stands in the team's color, as high as the frame.
	var side_panel := Rect2(2, 2, 136, box.y - 4)
	if there > 0.02:
		plate(cut(part_of(side_panel, there, true), 11, 0, 0, 11), look["fill"], look["deep"])
		gleam(Rect2(side_panel.position + Vector2(11, 0), side_panel.size - Vector2(11, 0)), accent)
	var grown := lerpf(1.25, 1.0, stage(0.3, 0.7))
	draw_texture_rect(look["crest"], Rect2(Vector2(70, 72) - Vector2(56, 56) * grown, Vector2(112, 112) * grown), false, Color(1, 1, 1, said))
	draw_rect(Rect2(138, 2, 1.5, box.y - 4), Color(accent, there))
	var x := 154.0
	var room := box.x - x - 14.0
	words(Rect2(x, 3, room - (160.0 if is_replay() else 70.0), 24), heading(), "tall", 19, accent.lightened(0.25), said)
	words(Rect2(x, 27, 76, 20), "#%d" % c["number"], "tall", 21, accent.lightened(0.25), said)
	var number := width_of("#%d" % c["number"], "tall", 21) + 8.0
	words(Rect2(x + number, 27, room - number, 20), c["first"], "narrow", 21, ink, said)
	words(Rect2(x, 49, room, 40), c["last"].to_upper(), "tall", 38, ink, stage(0.5, 0.85))
	words(Rect2(x, 87, room, 18), line_for(room, "narrow", 18), "narrow", 18, SILVER, stage(0.55, 0.9))
	draw_rect(part_of(Rect2(139, 107, box.x - 141, 35), stage(0.4, 0.8)), Color(accent, 0.14))
	draw_rect(part_of(Rect2(139, 106, box.x - 143, 1), stage(0.4, 0.8)), Color(accent, 0.7))
	var facts: Array = c["facts"]
	var step := (box.x - 150.0) / facts.size()
	for i in facts.size():
		var large := width_of(facts[i][0], "tall", 26)
		var small := width_of(facts[i][1], "narrow", 17)
		var from := x + step * i
		words(Rect2(from, 108, large + 1, 34), facts[i][0], "tall", 26, ink, stage(0.6, 1.0))
		words(Rect2(from + large + 6, 110, minf(small + 1, step - large - 10.0), 32), facts[i][1], "narrow", 17, accent.lightened(0.25), stage(0.6, 1.0))


func _paint_teams() -> void:
	var said := _panel()
	words(Rect2(16, 4, box.x - (190.0 if is_replay() else 100.0), 24), c["tag"], "tall", 20, accent.lightened(0.25), said)
	for side: int in [1, 0]:
		var look := looks[side]
		var y := 30.0 if side == 1 else 70.0
		var there := stage(0.25, 0.65) if side == 1 else stage(0.33, 0.73)
		if there <= 0.02:
			continue
		plate(rect_points(part_of(Rect2(2, y, box.x - 4, 38), there, true)), look["fill"], look["deep"])
		draw_texture_rect(look["crest"], Rect2(16, y + 1, 36, 36), false, Color(1, 1, 1, said))
		var big := 0.0 if c["big"][side] == "" else (110.0 if c["kind"] == "matchup" else 62.0)
		words(Rect2(66, y, box.x - big - 86.0, 38), long_names(box.x - big - 86.0, "tall", 26)[side], "tall", 26, look["ink"], said)
		if big > 0.0 and there > 0.95:
			draw_rect(Rect2(box.x - 2 - big, y, big, 38), Color(dark, 0.78))
			words(Rect2(box.x - big, y, big - 4, 38), c["big"][side], "tall", 36 if c["kind"] == "summary" else 25, Color.WHITE, said, HORIZONTAL_ALIGNMENT_CENTER)
	var parts: Array = c["rows"].duplicate()
	if c["line"] != "":
		parts.push_front(c["line"])
	parts = parts.slice(0, 2)
	for i in parts.size():
		var area := Rect2(14.0 + (box.x - 28.0) / parts.size() * i, 109, (box.x - 28.0) / parts.size(), 33)
		if parts[i] is String:
			words(area, parts[i], "narrow", 19, ink, stage(0.6, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
		else:
			compare(area, parts[i], "tall", 22, ink, "narrow", 17, accent.lightened(0.25), stage(0.6, 1.0))

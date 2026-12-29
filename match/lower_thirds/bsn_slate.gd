extends "res://match/lower_thirds/bsn.gd"
## BonSportsNetwork, first round: a small upright card in the corner, in silver, that opens from a single line.


func _init() -> void:
	stand = Stand.LEFT
	person_box = Vector2(344, 152)
	teams_box = Vector2(344, 152)


## The card, as high as it has come, with its heading. Returns whether its contents can be seen.
func _card(text: String) -> float:
	var there := stage(0.0, 0.5)
	var high := maxf(box.y * there, 3.0)
	frame(Rect2(0, (box.y - high) / 2.0, box.x * stage(0.0, 0.25), high), 9, SILVER)
	var said := stage(0.45, 0.8)
	if said > 0.0:
		if there > 0.95:
			mark(Rect2(12, 5, 56, 20))
			draw_rect(Rect2(80, 7, 1, 17), Color(SILVER, 0.4))
		words(Rect2(90, 2, box.x - (180.0 if is_replay() else 102.0), 27), text, "tall", 20, SILVER, said)
		replay_tag(Rect2(box.x - 82, 5, 72, 21), SILVER, said)
	return said


func _paint_person() -> void:
	var look := looks[c["side"]]
	var said := _card(heading())
	if said <= 0.0:
		return
	var there := stage(0.4, 0.7)
	plate(rect_points(part_of(Rect2(2, 30, box.x - 4, 42), there)), look["fill"], look["deep"])
	draw_rect(part_of(Rect2(2, 30, box.x - 4, 2), there), look["trim"])
	gleam(Rect2(2, 30, box.x - 4, 42), SILVER)
	draw_texture_rect(look["crest"], Rect2(9, 34, 35, 35), false, Color(1, 1, 1, said))
	words(Rect2(48, 31, 42, 41), str(c["number"]), "tall", 31, look["ink"], said, HORIZONTAL_ALIGNMENT_CENTER)
	draw_rect(Rect2(94, 38, 1, 26), Color(look["ink"], 0.35 * said))
	var room := box.x - 114.0
	words(Rect2(103, 31, room, 41), name_for(room, "tall", 28, true), "tall", 28, look["ink"], said)
	words(Rect2(14, 76, box.x - 28, 20), line_for(box.x - 28, "narrow", 18), "narrow", 18, ink, said, HORIZONTAL_ALIGNMENT_CENTER)
	thread(Vector2(12, 99), Vector2(box.x - 12, 99), Color(SILVER, 0.7 * said))
	var facts: Array = c["facts"]
	var step := (box.x - 20.0) / facts.size()
	for i in facts.size():
		fact(Rect2(10 + step * i, 100, step, 49), facts[i], "tall", 29, ink, "narrow", 16, SILVER, stage(0.6, 1.0))


func _paint_teams() -> void:
	var said := _card(c["tag"])
	if said <= 0.0:
		return
	for side: int in [1, 0]:
		var look := looks[side]
		var y := 30.0 if side == 1 else 63.0
		var there := stage(0.4, 0.7)
		plate(rect_points(part_of(Rect2(2, y, box.x - 4, 32), there, side == 0)), look["fill"], look["deep"])
		draw_texture_rect(look["crest"], Rect2(12, y + 2, 28, 28), false, Color(1, 1, 1, said))
		var big := 0.0 if c["big"][side] == "" else (92.0 if c["kind"] == "matchup" else 46.0)
		words(Rect2(50, y, box.x - big - 70.0, 32), team_name(side), "tall", 24, look["ink"], said)
		words(Rect2(box.x - big - 8, y, big, 32), c["big"][side], "tall", 32 if c["kind"] == "summary" else 23, look["ink"], said, HORIZONTAL_ALIGNMENT_CENTER)
	var lines: Array = c["rows"].duplicate()
	if c["line"] != "":
		lines.push_front(c["line"])
	var high := 50.0 / maxi(mini(lines.size(), 2), 1)
	for i in mini(lines.size(), 2):
		var area := Rect2(16, 98 + high * i, box.x - 32, high)
		if lines[i] is String:
			words(area, lines[i], "narrow", 18, ink, said, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			compare(area, lines[i], "tall", 21, ink, "narrow", 17, SILVER, said)

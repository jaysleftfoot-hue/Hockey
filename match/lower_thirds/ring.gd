extends LowerThird
## BOOM Sports, in prime time: a black ring in the middle with the number inside. Its line runs around once, and two black
## wings shoot out of it, with the name on the left and the numbers on the right.

const RADIUS := 53.0
const MIDDLE := 385.0
const WING := Rect2(0, 30, 385, 54)


func _init() -> void:
	stand = Stand.MIDDLE
	person_box = Vector2(770, 112)
	teams_box = Vector2(770, 112)


func _center() -> Vector2:
	return Vector2(MIDDLE, 57)


func _wings(there: float) -> void:
	var reach := WING.size.x * there
	if reach < RADIUS:
		return
	var area := Rect2(MIDDLE - reach, WING.position.y, reach * 2.0, WING.size.y)
	shadow(area, WING.size.y / 2.0)
	plate(rounded(area, WING.size.y / 2.0), dark.lightened(0.17), dark)


func _ring(line: Color, there: float) -> void:
	var pop := stage(0.0, 0.3)
	disc(_center(), (RADIUS + 1.5) * pop + 0.1, Color(0, 0, 0, 0.5))
	disc(_center(), RADIUS * pop + 0.1, dark)
	if there > 0.02:
		arc(_center(), RADIUS - 4.0, -PI / 2.0, -PI / 2.0 + TAU * there, maxi(int(60 * there), 4), line, 5.0)


## A bright capsule on the upper edge of a wing.
func _tag(center_x: float, text: String, back: Color, writing: Color, there: float) -> void:
	var wide := (width_of(text, "wide", 15) + 30.0) * there
	if wide < 24.0:
		return
	var area := Rect2(center_x - wide / 2.0, 9, wide, 24)
	plate(rounded(area, 12), back.lightened(0.1), back)
	words(area.grow_individual(-8, 0, -8, 0), text, "wide", 15, writing, stage(0.75, 1.0), HORIZONTAL_ALIGNMENT_CENTER)


func _paint_person() -> void:
	var look := looks[c["side"]]
	var there := stage(0.2, 0.65)
	_wings(there)
	# The end of the left wing has the team's color and crest.
	if there > 0.9:
		plate(rounded(Rect2(3, WING.position.y + 3, 62, WING.size.y - 6), 24), look["fill"], look["deep"])
		crest(c["side"], Rect2(13, WING.position.y + 6, 42, 42))
	var said := stage(0.55, 0.9)
	var room := MIDDLE - RADIUS - 86.0
	words(Rect2(74, 36, room, 26), name_for(room, "wide", 21), "wide", 21, Color.WHITE, said)
	words(Rect2(74, 62, room, 17), line_for(room, "bold", 14), "bold", 14, Color(1, 1, 1, 0.82), said)
	var facts: Array = c["facts"]
	var from := MIDDLE + RADIUS + 8.0
	var step := (box.x - from - 22.0) / facts.size()
	for i in facts.size():
		fact(Rect2(from + step * i, 33, step, 50), facts[i], "wide", 24, accent if i == 0 else Color.WHITE, "bold", 14, Color(1, 1, 1, 0.82), said)
	_ring(Palette.readable(look["fill"], dark, 3.0), stage(0.1, 0.75))
	if stage(0.0, 0.3) >= 1.0:
		mark(Rect2(MIDDLE - 27, 18, 54, 18))
	words(Rect2(MIDDLE - RADIUS + 9, 31, RADIUS * 2.0 - 18, 60), str(c["number"]), "wide", 45, Color.WHITE, stage(0.2, 0.5), HORIZONTAL_ALIGNMENT_CENTER)
	_tag(200, heading(), accent, dark, stage(0.6, 0.95))
	if is_replay():
		_tag(590, "REPLAY", Color.WHITE, dark, stage(0.65, 1.0))


func _paint_teams() -> void:
	var there := stage(0.2, 0.65)
	_wings(there)
	var said := stage(0.55, 0.9)
	for side: int in [1, 0]:
		var look := looks[side]
		var big := 0.0 if c["big"][side] == "" else (82.0 if c["kind"] == "matchup" else 56.0)
		var chip := Rect2(3, WING.position.y + 3, MIDDLE - RADIUS - big - 8.0, WING.size.y - 6)
		if side == 0:
			chip.position.x = box.x - 3.0 - chip.size.x
		if there > 0.9:
			plate(rounded(chip, 24), look["fill"], look["deep"])
		var badge := Rect2(chip.position.x + 11 if side == 1 else chip.end.x - 49.0, WING.position.y + 8, 38, 38)
		draw_texture_rect(look["crest"], badge, false, Color(1, 1, 1, said))
		words(Rect2(chip.position.x + (54.0 if side == 1 else 14.0), WING.position.y, chip.size.x - 68.0, WING.size.y), team_name(side, false), "wide", 21, look["ink"], said, HORIZONTAL_ALIGNMENT_CENTER)
		words(Rect2(chip.end.x + 2.0 if side == 1 else chip.position.x - big - 2.0, WING.position.y, big, WING.size.y), c["big"][side], "bold", 38 if c["kind"] == "summary" else 20, Color.WHITE, said, HORIZONTAL_ALIGNMENT_CENTER)
	_ring(accent, stage(0.1, 0.75))
	mark(Rect2(MIDDLE - 38, 42, 76, 30))
	# What there is to compare hangs below in a capsule of its own.
	_tag(MIDDLE, c["tag"], accent, dark, stage(0.6, 0.95))
	var parts: Array[String] = []
	for row: Array in c["rows"]:
		parts.append("%s  %s  %s" % [row[0], row[1], row[2]])
	if c["line"] != "" and parts.size() < 2:
		parts.append(c["line"])
	var text := "     ".join(parts)
	if text != "":
		var wide := (width_of(text, "bold", 15) + 36.0) * stage(0.6, 0.95)
		if wide > 24.0:
			plate(rounded(Rect2(MIDDLE - wide / 2.0, 87, wide, 25), 12.5), dark.lightened(0.2), dark.lightened(0.08))
			words(Rect2(MIDDLE - wide / 2.0 + 10, 87, wide - 20, 25), text, "bold", 15, Color.WHITE, stage(0.8, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

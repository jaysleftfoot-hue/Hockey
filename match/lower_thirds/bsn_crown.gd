extends "res://match/lower_thirds/bsn.gd"
## BonSportsNetwork, the final: the cup in the middle on a gold plaque, and two wide panels that part from it like a
## curtain, with an engraved line below.

const MIDDLE := 430.0
const HUB := 128.0


func _init() -> void:
	stand = Stand.MIDDLE
	person_box = Vector2(860, 118)
	teams_box = Vector2(860, 118)


## The frame with the plaque. The panels come out from behind it.
func _curtain() -> void:
	var there := stage(0.1, 0.6)
	var wide := lerpf(HUB, box.x, there)
	frame(Rect2(MIDDLE - wide / 2.0, 14, wide, 100), 16, accent, 2.0)


func _plaque(text: String) -> void:
	var rise := stage(0.0, 0.35)
	var area := Rect2(MIDDLE - HUB / 2.0, box.y * (1.0 - rise) / 2.0, HUB, box.y * rise)
	if area.size.y < 40.0:
		return
	plate(cut(area, 18, 18, 18, 18), accent.lightened(0.35), accent.darkened(0.35))
	plate(cut(area.grow(-2.0), 17, 17, 17, 17), main.lightened(0.14), dark)
	if rise < 0.97:
		return
	var cup := NetworkMark.cup_picture(accent, 96)
	draw_texture_rect(cup, Rect2(MIDDLE - 26, 8, 52, 52), false)
	thread(Vector2(MIDDLE - 54, 64), Vector2(MIDDLE + 54, 64), accent)
	# What it's about, in one or two lines.
	var parts := text.split(" ")
	var said := stage(0.4, 0.7)
	if parts.size() == 1 or width_of(text, "tall", 23) < HUB - 18.0:
		words(Rect2(MIDDLE - HUB / 2.0 + 8, 66, HUB - 16, 46), text, "tall", 30 if parts.size() == 1 else 23, accent.lightened(0.3), said, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var last := parts[-1]
		words(Rect2(MIDDLE - HUB / 2.0 + 8, 67, HUB - 16, 20), text.trim_suffix(" " + last), "tall", 19, accent.lightened(0.3), said, HORIZONTAL_ALIGNMENT_CENTER)
		words(Rect2(MIDDLE - HUB / 2.0 + 8, 87, HUB - 16, 24), last, "tall", 25, ink, said, HORIZONTAL_ALIGNMENT_CENTER)


func _foot(left: String, right: String) -> void:
	var there := stage(0.4, 0.8)
	var said := stage(0.65, 1.0)
	draw_rect(Rect2(MIDDLE - (box.x / 2.0 - 4.0) * there, 86, (box.x - 8.0) * there, 1.5), accent)
	words(Rect2(24, 88, MIDDLE - HUB / 2.0 - 38, 24), left, "narrow", 19, ink, said, HORIZONTAL_ALIGNMENT_CENTER)
	words(Rect2(MIDDLE + HUB / 2.0 + 14, 88, MIDDLE - HUB / 2.0 - 38, 24), right, "narrow", 19, accent.lightened(0.3), said, HORIZONTAL_ALIGNMENT_CENTER)


func _paint_person() -> void:
	var look := looks[c["side"]]
	_curtain()
	var there := stage(0.3, 0.7)
	var said := stage(0.55, 0.9)
	var panel := Rect2(12, 18, MIDDLE - HUB / 2.0 - 12, 68)
	if there > 0.05:
		plate(cut(part_of(panel, there, true), 14, 0, 0, 0), look["fill"].lightened(0.04), look["deep"])
		gleam(panel.grow_individual(-14, 0, 0, 0), accent)
	draw_texture_rect(look["crest"], Rect2(24, 22, 60, 60), false, Color(1, 1, 1, said))
	var room := panel.size.x - 92.0
	var number := "#%d" % c["number"]
	words(Rect2(94, 19, 60, 20), number, "tall", 21, look["ink"], said)
	words(Rect2(94 + width_of(number, "tall", 21) + 8, 19, room - 50.0, 20), c["first"], "narrow", 21, look["ink"], said)
	words(Rect2(94, 43, room, 42), c["last"].to_upper(), "tall", 38, look["ink"], said)
	var facts: Array = c["facts"]
	var from := MIDDLE + HUB / 2.0 + 6.0
	var step := (box.x - from - 14.0) / facts.size()
	for i in facts.size():
		if i > 0:
			draw_rect(Rect2(from + step * i, 30, 1, 42), Color(accent, 0.5 * said))
		fact(Rect2(from + step * i, 23, step, 61), facts[i], "tall", 41, ink, "narrow", 18, accent.lightened(0.3), said)
	# A replay has its tag in place of the series.
	_foot(c["line"], "" if is_replay() else series_words())
	_plaque(heading())
	replay_tag(Rect2(from + (box.x - from - 14.0) / 2.0 - 55.0, 90, 110, 20), accent, stage(0.6, 0.95))


func _paint_teams() -> void:
	_curtain()
	var there := stage(0.3, 0.7)
	var said := stage(0.55, 0.9)
	var half := MIDDLE - HUB / 2.0 - 12.0
	for side: int in [1, 0]:
		var look := looks[side]
		var panel := Rect2(12.0 if side == 1 else MIDDLE + HUB / 2.0, 18, half, 68)
		if there > 0.05:
			plate(cut(part_of(panel, there, side == 1), 14.0 if side == 1 else 0.0, 0.0 if side == 1 else 14.0, 0, 0), look["fill"].lightened(0.04), look["deep"])
		var big := 0.0 if c["big"][side] == "" else (106.0 if c["kind"] == "matchup" else 74.0)
		var card := Rect2(panel.end.x - big if side == 1 else panel.position.x, 18, big, 68)
		if there > 0.95 and big > 0.0:
			plate(rect_points(card), Color.WHITE, Color("d9d2c0"))
			words(card.grow_individual(-5, 0, -5, 0), c["big"][side], "tall", 56 if c["kind"] == "summary" else 28, dark, said, HORIZONTAL_ALIGNMENT_CENTER)
		draw_texture_rect(look["crest"], Rect2(panel.position.x + 12 if side == 1 else panel.end.x - 68.0, 24, 56, 56), false, Color(1, 1, 1, said))
		var x := panel.position.x + (76.0 if side == 1 else big + 10.0)
		var room := half - big - 88.0
		words(Rect2(x, 22, room, 22), teams[side].city.to_upper(), "narrow", 19, look["ink"], said, HORIZONTAL_ALIGNMENT_CENTER)
		words(Rect2(x, 42, room, 40), team_name(side), "tall", 33, look["ink"], said, HORIZONTAL_ALIGNMENT_CENTER)
	var rows: Array[String] = []
	for row: Array in c["rows"]:
		rows.append("%s  %s  %s" % [row[0], row[1], row[2]])
	var line: String = c["line"].to_upper() if c["line"] != "" else series_words()
	_foot("     ".join(rows) if not rows.is_empty() else c["line"], line if not rows.is_empty() else series_words())
	_plaque(c["tag"])

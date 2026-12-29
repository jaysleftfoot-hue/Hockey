extends "res://match/lower_thirds/bsn.gd"
## BonSportsNetwork, second round: a long rail with silver plates that slides open from the middle, and a tab with a first
## line of gold below it.

const RAIL := Rect2(0, 24, 860, 46)


func _init() -> void:
	stand = Stand.MIDDLE
	person_box = Vector2(860, 94)
	teams_box = Vector2(860, 94)


func _rail(there: float) -> void:
	var wide := RAIL.size.x * there
	frame(Rect2((RAIL.size.x - wide) / 2.0, RAIL.position.y, wide, RAIL.size.y), 10, SILVER)
	if there > 0.3:
		thread(Vector2(box.x / 2.0 - wide / 2.0 + 8, RAIL.end.y - 2), Vector2(box.x / 2.0 + wide / 2.0 - 8, RAIL.end.y - 2), accent, 2.0)


## The tab above says what it's about, and the one below adds a line.
func _tabs_for(text: String, line: String) -> void:
	var out := stage(0.45, 0.8)
	var said := stage(0.7, 1.0)
	if out <= 0.02:
		return
	var wide := width_of(text, "tall", 18) + 36.0
	var left := 96.0
	if is_replay():
		replay_tag(Rect2(left + wide + 4.0, 24.0 - 22.0 * out, 80, 23), SILVER, out)
	plate(cut(Rect2(left, 24.0 - 24.0 * out, wide, 26), 7, 7, 0, 0), accent.lightened(0.25), accent.darkened(0.12))
	words(Rect2(left + 8, 0, wide - 16, 25), text, "tall", 18, dark, said, HORIZONTAL_ALIGNMENT_CENTER)
	if line == "":
		return
	var low := maxf(width_of(line, "narrow", 18) + 40.0, 180.0)
	var tab := Rect2(left, RAIL.end.y - 24.0 + 24.0 * out - 1.0, minf(low, 640.0), 25)
	plate(cut(tab, 0, 0, 8, 8), accent.lightened(0.2), accent.darkened(0.3))
	plate(cut(tab.grow_individual(-1.5, 0, -1.5, -1.5), 0, 0, 7.4, 7.4), main, dark)
	words(tab.grow_individual(-14, 0, -14, 0), line, "narrow", 18, ink, said, HORIZONTAL_ALIGNMENT_CENTER)


func _paint_person() -> void:
	var look := looks[c["side"]]
	_tabs_for(heading(), c["line"])
	_rail(stage(0.0, 0.5))
	var there := stage(0.3, 0.65)
	var said := stage(0.55, 0.9)
	var facts: Array = c["facts"]
	var facts_wide := 82.0 * facts.size()
	if said > 0.0:
		mark(Rect2(14, RAIL.position.y + 11, 68, 24))
	var team := Rect2(96, RAIL.position.y + 4, RAIL.size.x - 96 - facts_wide - 14.0, 38)
	plate(rect_points(part_of(team, there)), look["fill"], look["deep"])
	gleam(team, SILVER)
	draw_texture_rect(look["crest"], Rect2(team.position.x + 10, team.position.y + 2, 34, 34), false, Color(1, 1, 1, said))
	var silver := Rect2(team.position.x + 54, team.position.y, 54, 38)
	if there > 0.5:
		plate(rect_points(silver), Color.WHITE, Color("bcc6d5"))
	words(silver.grow_individual(-3, 0, -3, 0), str(c["number"]), "tall", 33, dark, said, HORIZONTAL_ALIGNMENT_CENTER)
	var room := team.size.x - 134.0
	words(Rect2(team.position.x + 122, team.position.y, room, 38), name_for(room, "tall", 31, true), "tall", 31, look["ink"], said)
	for i in facts.size():
		var cell := Rect2(team.end.x + 4.0 + 82.0 * i, RAIL.position.y + 4, 82, 38)
		if i > 0:
			draw_rect(Rect2(cell.position.x, cell.position.y + 6, 1, 26), Color(SILVER, 0.35 * said))
		fact(cell, facts[i], "tall", 25, ink, "narrow", 15, SILVER, stage(0.6, 1.0))


func _paint_teams() -> void:
	var parts: Array[String] = []
	if c["line"] != "":
		parts.append(c["line"].to_upper())
	for row: Array in c["rows"]:
		parts.append("%s  %s  %s" % [row[0], row[1], row[2]])
	_tabs_for(c["tag"], "     ".join(parts))
	_rail(stage(0.0, 0.5))
	var there := stage(0.3, 0.65)
	var said := stage(0.55, 0.9)
	if said > 0.0:
		mark(Rect2(14, RAIL.position.y + 11, 68, 24))
	var half := (RAIL.size.x - 96.0 - 10.0) / 2.0
	for side: int in [1, 0]:
		var look := looks[side]
		var big := 0.0 if c["big"][side] == "" else (94.0 if c["kind"] == "matchup" else 54.0)
		var area := Rect2(96.0 if side == 1 else 96.0 + half, RAIL.position.y + 4, half - 2.0, 38)
		plate(rect_points(part_of(area, there, side == 1)), look["fill"], look["deep"])
		# The scores meet in the middle.
		var silver := Rect2(area.end.x - big if side == 1 else area.position.x, area.position.y, big, 38)
		if there > 0.9 and big > 0.0:
			plate(rect_points(silver), Color.WHITE, Color("bcc6d5"))
			words(silver.grow_individual(-4, 0, -4, 0), c["big"][side], "tall", 35 if c["kind"] == "summary" else 24, dark, said, HORIZONTAL_ALIGNMENT_CENTER)
		draw_texture_rect(look["crest"], Rect2(area.position.x + 10 if side == 1 else area.end.x - 44.0, area.position.y + 2, 34, 34), false, Color(1, 1, 1, said))
		words(Rect2(area.position.x + (54.0 if side == 1 else big + 10.0), area.position.y, half - big - 68.0, 38), team_name(side), "tall", 29, look["ink"], said, HORIZONTAL_ALIGNMENT_CENTER)

extends LowerThird
## XYZ Sports: a round crest with a white capsule that slides out of it, and small round chips that pop up one after the
## other. Small letters and plenty of air.

const HIGH := 58.0
const TOP := 30.0


func _init() -> void:
	stand = Stand.LEFT
	person_box = Vector2(560, 122)
	teams_box = Vector2(560, 122)


## A round chip that grows out of its middle.
func _chip(area: Rect2, text: String, back: Color, writing: Color, there: float, type := "bold", font_size := 15) -> void:
	if there <= 0.02:
		return
	var grown := Rect2(area.get_center() - area.size * there / 2.0, area.size * there)
	plate(rounded(grown, grown.size.y / 2.0), back.lightened(0.05), back)
	words(area.grow_individual(-10, 0, -10, 0), text, type, font_size, writing, clampf(there * 4.0 - 3.0, 0.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER)


func _soft(text: String) -> String:
	var parts: Array[String] = []
	for part in text.split(" "):
		parts.append(part.to_lower() if part in ["OF", "IN", "A"] else (part if part.length() < 3 or part[0].is_valid_int() else part.capitalize()))
	var whole := " ".join(parts)
	return (whole.left(1).to_upper() + whole.substr(1)).replace("1ST", "1st").replace("2ND", "2nd").replace("3RD", "3rd")


## The chips over the capsule: what it's about, and that it's a replay.
func _top_chips(x: float, text: String) -> void:
	var wide := width_of(text, "bold", 15) + 26.0
	_chip(Rect2(x, 2, wide, 24), text, accent, main, stage(0.45, 0.75))
	if is_replay():
		_chip(Rect2(x + wide + 6.0, 2, 82, 24), "Replay", main, Color.WHITE, stage(0.55, 0.85))
		wide += 88.0
	# The logo, at the end of the row.
	var there := stage(0.6, 0.9)
	if there > 0.02:
		var badge := Rect2(x + wide + 6.0, 2, 58, 24)
		plate(rounded(Rect2(badge.get_center() - badge.size * there / 2.0, badge.size * there), 12.0 * there), Color.WHITE, Color("e9edf2"))
		if there > 0.95:
			mark(badge.grow_individual(-10, -4, -10, -4), [main, accent, Color.WHITE])


func _paint_person() -> void:
	var look := looks[c["side"]]
	var text_wide := maxf(width_of(c["name"], "bold", 26), width_of(c["line"], "plain", 16)) + 8.0
	var wide := clampf(text_wide + 156.0, 330.0, box.x - 8.0)
	var there := stage(0.1, 0.65)
	var capsule := Rect2(8, TOP, lerpf(HIGH, wide, there), HIGH)
	shadow(capsule, HIGH / 2.0, 0.34)
	plate(rounded(capsule, HIGH / 2.0), Color.WHITE, Color("e9edf2"))
	# His number, in a ring of the team's color.
	var center := Vector2(37, TOP + HIGH / 2.0)
	var pop := stage(0.0, 0.35)
	disc(center, 37.0 * pop + 0.1, Color.WHITE)
	disc(center, 34.0 * pop + 0.1, look["fill"])
	crest(c["side"], Rect2(center - Vector2(25, 25) * pop, Vector2(50, 50) * pop))
	var said := stage(0.5, 0.8)
	_chip(Rect2(84, TOP + 12, 48, 34), str(c["number"]), look["fill"], look["ink"], stage(0.3, 0.6), "wide", 21)
	var room := wide - 150.0
	words(Rect2(144, TOP + 6, room, 28), name_for(room, "bold", 26), "bold", 26, main, said)
	words(Rect2(144, TOP + 33, room, 18), c["line"], "plain", 16, Color("3a424d"), said)
	var x := 84.0
	var facts: Array = c["facts"]
	for i in facts.size():
		var text := "%s %s" % [facts[i][0], _fact_word(facts[i][1])]
		var chip := width_of(text, "bold", 16) + 28.0
		_chip(Rect2(x, TOP + HIGH + 6.0, chip, 27), text, main, Color.WHITE, stage(0.55 + i * 0.1, 0.8 + i * 0.1), "bold", 16)
		x += chip + 6.0
	_top_chips(84, _soft(heading()) + ("!" if c["kind"] == "goal" else ""))


## Chips read like a short sentence, such as "14 this season" or "7:21 in the 2nd".
func _fact_word(text: String) -> String:
	match text:
		"SEASON":
			return "this season"
		"PLAYOFFS":
			return "this postseason"
		"SAVE %":
			return "save %"
	if text[0].is_valid_int() and not text.ends_with("OT"):
		return "left in the " + text.to_lower()
	return "left in " + text if text.ends_with("OT") else text.to_lower()


func _paint_teams() -> void:
	var there := stage(0.05, 0.6)
	var wide := box.x - 16.0
	var capsule := Rect2(8.0 + (wide - wide * there) / 2.0, TOP, maxf(wide * there, HIGH), HIGH)
	shadow(capsule, HIGH / 2.0, 0.34)
	plate(rounded(capsule, HIGH / 2.0), Color.WHITE, Color("e9edf2"))
	for side: int in [1, 0]:
		var look := looks[side]
		var left := 14.0 if side == 1 else box.x / 2.0 + 3.0
		var chip := Rect2(left, TOP + 6, box.x / 2.0 - 17.0, HIGH - 12)
		var grown := stage(0.25, 0.7)
		if grown > 0.05:
			plate(rounded(part_of(chip, maxf(grown, 0.2), side == 1), 23), look["fill"], look["deep"])
		var said := stage(0.55, 0.85)
		draw_texture_rect(look["crest"], Rect2(chip.position + Vector2(9, 5), Vector2(36, 36)), false, Color(1, 1, 1, said))
		var end := 14.0
		if c["big"][side] != "":
			end = 88.0 if c["kind"] == "matchup" else 58.0
			plate(rounded(Rect2(chip.end.x - end, chip.position.y + 5, end - 6.0, 36), 18), Color(1, 1, 1, said), Color(0.95, 0.96, 0.97, said))
			words(Rect2(chip.end.x - end + 4.0, chip.position.y + 5, end - 14.0, 36), c["big"][side], "wide" if c["kind"] == "summary" else "bold", 25 if c["kind"] == "summary" else 18, main, said, HORIZONTAL_ALIGNMENT_CENTER)
		words(Rect2(chip.position + Vector2(52, 0), Vector2(chip.size.x - end - 58.0, chip.size.y)), team_name(side, false), "bold", 22, look["ink"], said)
	var x := 24.0
	var number := 0
	var chips: Array[String] = []
	if c["line"] != "":
		chips.append(c["line"])
	for row: Array in c["rows"]:
		chips.append("%s  %s  %s" % [row[0], (row[1] as String).to_lower(), row[2]])
	for text in chips:
		var chip := width_of(text, "bold", 15) + 26.0
		if x + chip > box.x:
			break
		_chip(Rect2(x, TOP + HIGH + 6.0, chip, 27), text, main, Color.WHITE, stage(0.55 + number * 0.1, 0.8 + number * 0.1))
		x += chip + 6.0
		number += 1
	_top_chips(24, _soft(c["tag"]))

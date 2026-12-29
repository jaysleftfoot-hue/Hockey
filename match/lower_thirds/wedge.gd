extends LowerThird
## FAUX Sports: everything leans. A big number slams in from the left, a white plate with the numbers from the right, and
## an orange flag with what it's about drops on top.

const LEAN := 0.26
const WedgeBug := preload("res://match/scorebugs/wedge.gd")


func _init() -> void:
	stand = Stand.MIDDLE
	person_box = Vector2(690, 98)
	teams_box = Vector2(690, 98)


## A leaning shape. All of them follow the same slant, so that their sides line up.
func _lean(area: Rect2) -> PackedVector2Array:
	var low := (box.y - area.end.y) * LEAN
	var high := (box.y - area.position.y) * LEAN
	return PackedVector2Array([area.position + Vector2(high, 0), Vector2(area.end.x + high, area.position.y), Vector2(area.end.x + low, area.end.y), Vector2(area.position.x + low, area.end.y)])


func _flag(x: float, text: String, there: float) -> void:
	var wide := width_of(text, "wide_lean", 17) + 40.0
	if is_replay():
		plate(_lean(Rect2(x + wide * there - 8.0, 2, 104.0 * there, 24)), Color.WHITE, Color("d5dbe4"))
		words(Rect2(x + wide + 14, 2, 92, 24), "REPLAY", "wide_lean", 16, dark, stage(0.7, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	plate(_lean(Rect2(x, 0, wide * there, 26)), main.darkened(0.08), main.darkened(0.22))
	words(Rect2(x + 36, 0, wide - 32, 26), text, "wide_lean", 17, Color.WHITE if Palette.contrast(Color.WHITE, main) >= 3.0 else dark, stage(0.6, 0.9))


func _paint_person() -> void:
	var look := looks[c["side"]]
	var there := stage(0.0, 0.55)
	var facts: Array = c["facts"]
	var plate_wide := 72.0 * facts.size() + 12.0
	var end := box.x - 26.0
	shadow(Rect2(20, 34, (end - 20.0) * there, 62), 3)
	# What he did, in the dark, and his name.
	plate(_lean(part_of(Rect2(92, 26, end - 92.0, 46), there)), dark.lightened(0.15), dark)
	plate(_lean(part_of(Rect2(84, 72, end - 84.0, 26), there)), dark.darkened(0.2), dark.darkened(0.45))
	var push := (1.0 - stage(0.0, 0.45)) * -90.0
	plate(_lean(Rect2(8.0 + push, 8, 100, 90)), look["fill"], look["deep"])
	var dots := Rect2(30.0 + push, 14, 88, 78)
	draw_texture_rect(WedgeBug._dots(), dots, false, Color(look["ink"], 0.12))
	plate(_lean(Rect2(push, 8, 9, 90)), look["trim"], look["trim"])
	words(Rect2(20.0 + push, 14, 94, 78), str(c["number"]), "wide_lean", 52, look["ink"], stage(0.2, 0.5), HORIZONTAL_ALIGNMENT_CENTER)
	var room := end - plate_wide - 200.0
	words(Rect2(140, 27, room, 44), name_for(room, "wide_lean", 27, true), "wide_lean", 27, Color.WHITE, stage(0.5, 0.85))
	draw_texture_rect(look["crest"], Rect2(end - plate_wide - 40.0, 31, 36, 36), false, Color(1, 1, 1, stage(0.5, 0.85)))
	words(Rect2(130, 73, end - 220.0, 24), line_for(end - 220.0, "tall_lean", 19), "tall_lean", 19, Color("dfe4ec"), stage(0.6, 0.95))
	var in_from := (1.0 - stage(0.2, 0.7)) * 70.0
	plate(_lean(Rect2(end - plate_wide + in_from, 26, plate_wide, 46)), Color(1, 1, 1, 1) if in_from < 69.0 else Color(1, 1, 1, 0), Color("d5dbe4") if in_from < 69.0 else Color(1, 1, 1, 0))
	for i in facts.size():
		fact(Rect2(end - plate_wide + 20.0 + i * 72.0, 27, 68, 44), facts[i], "wide_lean", 24, dark, "tall_lean", 15, dark.lightened(0.1), stage(0.6, 0.95))
	_flag(114, heading(), stage(0.4, 0.8))
	_sign()


## The logo at the end of the dark strip.
func _sign() -> void:
	if stage(0.6, 1.0) > 0.5:
		mark(Rect2(box.x - 100.0, 76, 58, 18))


func _at(side: int, x: float, y: float, wide: float, high: float) -> Rect2:
	return Rect2(x if side == 1 else box.x - 26.0 - x - wide, y, wide, high)


func _paint_teams() -> void:
	var there := stage(0.0, 0.5)
	var middle := (box.x - 26.0) / 2.0
	shadow(Rect2(middle - (middle - 24.0) * there + 10.0, 34, (middle - 24.0) * 2.0 * there, 60), 3)
	for side: int in [1, 0]:
		var look := looks[side]
		var push := (1.0 - there) * (-80.0 if side == 1 else 80.0)
		var wing := _at(side, 0, 24, middle, 48)
		wing.position.x += push
		plate(_lean(wing), look["fill"], look["deep"])
		var strip := _at(side, 0, 24, 8, 48)
		strip.position.x += push
		plate(_lean(strip), look["trim"], look["trim"])
		var score_wide := 104.0 if c["kind"] == "matchup" else 76.0
		if c["big"][side] != "":
			plate(_lean(_at(side, middle - score_wide, 24, score_wide, 48)), Color.WHITE, Color("d5dbe4"))
			words(_at(side, middle - score_wide + 6, 25, score_wide - 12, 46).grow_individual(-8, 0, 8, 0), c["big"][side], "wide_lean", 21 if c["kind"] == "matchup" else 38, dark, stage(0.5, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
		else:
			score_wide = 0.0
		var badge := _at(side, 18 if side == 1 else 8, 27, 42, 42)
		draw_texture_rect(look["crest"], badge, false, Color(1, 1, 1, stage(0.3, 0.6)))
		words(_at(side, 70 if side == 1 else 60, 25, middle - score_wide - 88.0, 46), team_name(side), "wide_lean", 22, look["ink"], stage(0.5, 0.9), HORIZONTAL_ALIGNMENT_LEFT if side == 1 else HORIZONTAL_ALIGNMENT_RIGHT)
	plate(_lean(part_of(Rect2(20, 72, box.x - 66.0, 26), stage(0.3, 0.8))), dark.lightened(0.05), dark.darkened(0.3))
	# With the place in it too, there is room for one.
	var rows: Array = c["rows"].slice(0, 1 if c["line"] != "" else 2)
	var cells := rows.size() + (1 if c["line"] != "" else 0)
	for i in cells:
		var cell := Rect2(34.0 + (box.x - 150.0) / cells * i, 73, (box.x - 150.0) / cells - 6.0, 24)
		if i < rows.size():
			compare(cell, rows[i], "wide_lean", 17, Color.WHITE, "tall_lean", 16, accent, stage(0.6, 1.0))
		else:
			words(cell, c["line"], "tall_lean", 18, Color("dfe4ec"), stage(0.6, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	var wide := width_of(c["tag"], "wide_lean", 17) + 40.0
	_flag(middle - wide / 2.0 - 20.0, c["tag"], stage(0.4, 0.8))
	_sign()

extends LowerThird
## YAPN, in prime time: hard-edged rows above each other next to a red block with a huge number. The rows are shoved in
## one after the other and stop dead.

const BLOCK := 112.0
const TAG := 24.0


func _init() -> void:
	stand = Stand.LEFT
	person_box = Vector2(540, 124)
	teams_box = Vector2(540, 124)


## A row that comes from behind the red block. Its right end leans.
func _row(y: float, high: float, wide: float, top: Color, bottom: Color, there: float) -> void:
	var reach := wide * there
	if reach < 14.0:
		return
	plate(slab(Rect2(BLOCK, y, reach, high), 0, high * 0.2), top, bottom)


func _tags(text: String) -> void:
	var there := stage(0.5, 0.8)
	var wide := width_of(text, "bold", 17) + 28.0
	var x := 0.0
	if is_replay():
		plate(rect_points(part_of(Rect2(0, 0, 92, TAG), there)), Color.WHITE, Color("dfe2e8"))
		words(Rect2(8, 0, 76, TAG), "REPLAY", "wide_lean", 16, main, stage(0.65, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
		x = 92.0
	plate(slab(part_of(Rect2(x, 0, wide, TAG), there), 0, 5), dark.lightened(0.16), dark.lightened(0.04))
	words(Rect2(x + 12, 0, wide - 20, TAG), text, "bold", 17, accent, stage(0.65, 0.9))


func _paint_person() -> void:
	var look := looks[c["side"]]
	var tall := box.y - TAG
	var full := box.x - BLOCK - 14.0
	shadow(Rect2(0, TAG, BLOCK + (full - 34.0) * stage(0.35, 0.7), tall))
	_row(TAG, 46, full, look["fill"], look["deep"], stage(0.15, 0.5))
	_row(TAG + 46, 26, full - 14.0, dark.lightened(0.14), dark.lightened(0.05), stage(0.25, 0.6))
	_row(TAG + 72, 28, full - 34.0, Color("f2f4f7"), Color("d4d9e0"), stage(0.35, 0.7))
	var drop := stage(0.0, 0.25)
	plate(rect_points(Rect2(0, TAG + tall * (1.0 - drop) / 2.0, BLOCK, tall * drop)), main.lightened(0.07), main.darkened(0.25))
	if drop > 0.95:
		plate(PackedVector2Array([Vector2(0, box.y), Vector2(0, TAG + 58), Vector2(BLOCK, TAG + 30), Vector2(BLOCK, box.y)]), Color(0, 0, 0, 0.13), Color(0, 0, 0, 0.13))
		mark(Rect2(24, TAG + 8, 64, 17), [ink, ink, main])
	var slam := stage(0.2, 0.45)
	var center := Vector2(BLOCK / 2.0, TAG + 62)
	words(Rect2(center.x - BLOCK, center.y - 35, BLOCK * 2.0, 70), str(c["number"]), "wide_lean", int(lerpf(96.0, 58.0, slam)), Color.WHITE, clampf(slam * 2.0, 0.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	var said := stage(0.45, 0.8)
	words(Rect2(BLOCK + 14, TAG, full - 76.0, 46), name_for(full - 76.0, "bold", 29, true), "bold", 29, look["ink"], said)
	draw_texture_rect(look["crest"], Rect2(BLOCK + full - 48.0, TAG + 3, 40, 40), false, Color(1, 1, 1, said))
	words(Rect2(BLOCK + 14, TAG + 46, full - 40.0, 26), c["line"], "bold", 17, Color.WHITE, stage(0.55, 0.9))
	var x := BLOCK + 14.0
	for entry: Array in c["facts"]:
		var large := width_of(entry[0], "bold", 22)
		var small := width_of(entry[1], "tall", 16)
		words(Rect2(x, TAG + 72, large + 1, 28), entry[0], "bold", 22, main.darkened(0.12), stage(0.65, 1.0))
		words(Rect2(x + large + 6, TAG + 74, small + 1, 26), entry[1], "tall", 16, dark, stage(0.65, 1.0))
		x += large + small + 28.0
	_tags(heading())


func _paint_teams() -> void:
	var tall := box.y - TAG
	var full := box.x - BLOCK - 14.0
	shadow(Rect2(0, TAG, BLOCK + (full - 34.0) * stage(0.35, 0.7), tall))
	for side: int in [1, 0]:
		var look := looks[side]
		var y := TAG if side == 1 else TAG + 37.0
		_row(y, 36, full - (0.0 if side == 1 else 8.0), look["fill"], look["deep"], stage(0.15 if side == 1 else 0.25, 0.5 if side == 1 else 0.6))
	_row(TAG + 74, 26, full - 16.0, dark.lightened(0.14), dark.lightened(0.05), stage(0.35, 0.7))
	var drop := stage(0.0, 0.25)
	plate(rect_points(Rect2(0, TAG + tall * (1.0 - drop) / 2.0, BLOCK, tall * drop)), main.lightened(0.07), main.darkened(0.25))
	if drop > 0.95:
		mark(Rect2(14, TAG + 22, 84, 34), [ink, ink, main])
		label(Rect2(8, TAG + 64, BLOCK - 16, 18), "PRIME TIME" if network["role"] == "prime_time" else network["short"], "tall", 18, accent)
	for side: int in [1, 0]:
		var look := looks[side]
		var y := TAG if side == 1 else TAG + 37.0
		var said := stage(0.45 if side == 1 else 0.55, 0.8 if side == 1 else 0.9)
		var big := 0.0 if c["big"][side] == "" else (104.0 if c["kind"] == "matchup" else 58.0)
		draw_texture_rect(look["crest"], Rect2(BLOCK + 12, y + 2, 32, 32), false, Color(1, 1, 1, said))
		words(Rect2(BLOCK + 54, y, full - big - 78.0, 36), long_names(full - big - 78.0, "bold", 22)[side], "bold", 22, look["ink"], said)
		words(Rect2(BLOCK + full - big - 14.0, y, big, 36), c["big"][side], "bold", 31 if c["kind"] == "summary" else 21, look["ink"], said, HORIZONTAL_ALIGNMENT_CENTER)
	var rows: Array = c["rows"]
	var cells := maxi(rows.size(), 1)
	for i in cells:
		var cell := Rect2(BLOCK + 8.0 + (full - 34.0) / cells * i, TAG + 74, (full - 34.0) / cells, 26)
		if rows.is_empty():
			words(Rect2(BLOCK + 14, TAG + 74, full - 44.0, 26), c["line"], "bold", 16, Color.WHITE, stage(0.65, 1.0))
		else:
			compare(cell, rows[i], "bold", 17, Color.WHITE, "tall", 16, accent, stage(0.65, 1.0))
	_tags(c["tag"] + ("  •  " + c["line"] if c["line"] != "" and not rows.is_empty() else ""))

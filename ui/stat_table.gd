class_name StatTable
extends Control
## A dense table: striped rows, right-aligned numbers, colored ratings, logos, and names that open
## the player or team. Click a heading to sort. It draws only the rows on screen, so long lists are
## as quick as short ones.
##
## A cell can be a text, a number, a Player, a Team, a list of results for a form strip ("W", "L",
## "O" for lost in overtime, "T"), null for empty, or a Dictionary with any of: text, sort, color,
## tip, icon, in_color (for an icon that is a picture), rating (shows a colored chip), link (a Player or Team), player
## (whose name this is, if it isn't a link), note (small text after it), press (called when it is clicked), bar (how full a
## small bar is, from 0 to 1).

## A row was clicked, or chosen with Enter. Rows without data don't do anything.
signal row_chosen(data: Variant)
signal player_opened(player: Player)
signal team_opened(team: Team)
## The row under the pointer or picked with the keyboard changed. Null when there is none.
signal pointed_at(data: Variant)

const ROW := 27.0
## Rows get taller, up to this, when there are too few of them to fill the table.
const TALLEST_ROW := 38.0
const HEADER := 28.0
const PADDING := 7.0
const ICON := 18.0
const FORM_MARK := 14.0

class Row:
	var cells: Array = []
	var data: Variant = null
	var is_heading := false
	var marked := false
	var dimmed := false


## The row that is highlighted after a click. Off for tables where a click opens another screen.
var keeps_selection := false
## Makes the control as tall as its rows, for short tables inside panels.
var fits_rows := false
## Fills the first column with 1, 2, 3 in the order shown, whatever the table is sorted by.
var numbers_first := false
## Leaves out its own sheet, for tables inside a panel.
var bare := false
## Whether a few rows may grow to fill the room.
var fills := true

var _sheet := UiKit.sheet(0, 0)
var _row := ROW
var _letters := UiKit.SMALL
var _columns: Array[Dictionary] = []
var _rows: Array[Row] = []
## The rows in the order they are shown.
var _view: Array[Row] = []
var _widths: Array[float] = []
var _sort_column := -1
var _sort_down := true
var _hover_row := -1
var _hover_column := -1
var _hover_link := false
var _hover_header := -1
var _current := -1
## The heading picked with the keyboard, or -1 while the rows are.
var _key_header := -1
var _bar := VScrollBar.new()
var _shortened := {}
var _chips := {}


## One column. `width` is its least width. Options: grow (share of the spare width), left (align left),
## tip (what the heading stands for), kind ("rating", "money", "signed", "share"), extra (left out when
## there isn't room), short (teams by their id), fixed (can't be sorted).
static func col(title: String, width: float, options := {}) -> Dictionary:
	return options.merged({"title": title, "width": width}, true)


static func make(parent: Node, columns: Array[Dictionary]) -> StatTable:
	var table := StatTable.new()
	table._columns = columns
	table.bare = parent.get_parent() is PanelContainer
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(table)
	return table


static func row(cells: Array, data: Variant = null, marked := false) -> Row:
	var result := Row.new()
	result.cells = cells
	result.data = data
	result.marked = marked
	return result


## A line of text that splits the table. Sorting stays inside the parts.
static func heading(text: String) -> Row:
	var result := Row.new()
	result.cells = [text]
	result.is_heading = true
	return result


## What the scouts expect a player to become, as a cell.
static func potential(player: Player) -> Dictionary:
	return {"text": player.potential_text(), "sort": player.seen_potential(), "color": UiKit.rating_color(player.seen_potential())}


## A player's name with his number, and whether he is hurt.
static func name_cell(player: Player) -> Dictionary:
	var cell := {"text": player.full_name(), "sort": player.last_name + player.first_name, "link": player}
	if player.verdict != "":
		cell.merge({"icon": Icons.verdict(player.verdict, int(ICON)), "in_color": true, "tip": "%s is %s" % [player.full_name(), "one of a kind" if Generational.is_great(player) else ("a generational talent" if Generational.is_one(player) else "a " + player.verdict)]})
	if not player.is_healthy():
		cell["note"] = "out %s" % UiKit.plural(player.injury_days, "day")
		cell["tip"] = "%s: %s, back in %s" % [player.full_name(), player.injury, UiKit.plural(player.injury_days, "day")]
	return cell


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	custom_minimum_size = Vector2(120, HEADER + ROW * 2)
	_bar.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_bar.value_changed.connect(func(_value: float) -> void: queue_redraw())
	add_child(_bar, false, Node.INTERNAL_MODE_BACK)
	resized.connect(_fit)
	mouse_exited.connect(func() -> void: _hover_at(Vector2(-1, -1)))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func set_columns(columns: Array[Dictionary]) -> void:
	_columns = columns
	_sort_column = -1
	_key_header = -1


func columns() -> Array[Dictionary]:
	return _columns


## Replaces the rows. The sorting, the place it is scrolled to and the chosen row stay.
func set_rows(rows: Array[Row], message_if_empty := "") -> void:
	var chosen: Variant = _view[_current].data if _current >= 0 and _current < _view.size() else null
	_rows = rows
	if rows.is_empty() and message_if_empty != "":
		_rows = [heading(message_if_empty)]
	_shortened.clear()
	_sort()
	_current = -1
	if chosen != null:
		for i in _view.size():
			if is_same(_view[i].data, chosen):
				_current = i
	if fits_rows:
		custom_minimum_size.y = HEADER + ROW * _rows.size()
	_fit()


func sort_by(column: int, down := true) -> void:
	_sort_column = column
	_sort_down = down
	_sort()
	queue_redraw()


## Scrolls to the row with this data and picks it out.
func choose(data: Variant) -> void:
	for i in _view.size():
		if is_same(_view[i].data, data):
			_current = i
			_show_row.call_deferred(i)
	queue_redraw()


## The data of all rows from the top down, as they are sorted now.
func shown_data() -> Array:
	return _view.map(func(entry: Row) -> Variant: return entry.data).filter(func(data: Variant) -> bool: return data != null)


func scroll_to_marked() -> void:
	for i in _view.size():
		if _view[i].marked:
			# In the middle, once the table has its size.
			(func() -> void: _bar.value = i * _row - (_bar.page - _row) / 2.0).call_deferred()
			return


func scroll_to_top() -> void:
	_bar.value = 0


func _show_row(index: int) -> void:
	var top := index * _row
	if top < _bar.value:
		_bar.value = top
	elif top + _row > _bar.value + _bar.page:
		_bar.value = top + _row - _bar.page


## Where the row with this data is drawn, for tests.
func row_rect(data: Variant) -> Rect2:
	for i in _view.size():
		if is_same(_view[i].data, data):
			return Rect2(0, HEADER + i * _row - _bar.value, size.x, _row)
	return Rect2()


func _fit() -> void:
	var room := maxf(size.y - HEADER, 0.0)
	_row = clampf(floorf(room / maxi(_view.size(), 1)), ROW, TALLEST_ROW) if fills and _view.size() > 2 else ROW
	_letters = UiKit.SMALL if _row < 32.0 else UiKit.BODY
	_bar.max_value = maxf(_view.size() * _row, 1.0)
	_bar.page = room
	_bar.visible = _view.size() * _row > room + 0.5 and not fits_rows
	_bar.offset_top = HEADER
	_bar.offset_left = -_bar.get_combined_minimum_size().x
	_bar.step = 1
	_fit_columns(size.x - (_bar.get_combined_minimum_size().x if _bar.visible else 0.0))
	queue_redraw()


## Shares out spare width. When there is too little, extra columns go first, then wide ones shrink.
func _fit_columns(room: float) -> void:
	_widths.clear()
	var total := 0.0
	var share := 0.0
	for column in _columns:
		_widths.append(float(column["width"]))
		total += float(column["width"])
		share += float(column.get("grow", 0.0))
	for i in range(_columns.size() - 1, -1, -1):
		if total > room and _columns[i].get("extra", false):
			total -= _widths[i]
			_widths[i] = 0.0
	if share > 0.0:
		for i in _columns.size():
			_widths[i] = maxf(_widths[i] + (room - total) * float(_columns[i].get("grow", 0.0)) / share, 0.0)


func _sort() -> void:
	if _sort_column < 0 or _sort_column >= _columns.size():
		_view = _rows
		return
	_view = []
	var part: Array[Row] = []
	for entry in _rows:
		if entry.is_heading:
			_view.append_array(_sorted(part))
			part.clear()
			_view.append(entry)
		else:
			part.append(entry)
	_view.append_array(_sorted(part))


func _sorted(part: Array[Row]) -> Array[Row]:
	var keyed: Array = []
	for i in part.size():
		var key: Variant = _sort_value(part[i].cells[_sort_column] if _sort_column < part[i].cells.size() else null)
		keyed.append([key, i])
	var down := _sort_down
	keyed.sort_custom(func(a: Array, b: Array) -> bool:
		if (a[0] == null) != (b[0] == null):
			return b[0] == null
		if a[0] == null or typeof(a[0]) == typeof(b[0]) and a[0] == b[0]:
			return a[1] < b[1]
		if a[0] is String or b[0] is String:
			var order := str(a[0]).naturalnocasecmp_to(str(b[0]))
			return order > 0 if down else order < 0
		return a[0] > b[0] if down else a[0] < b[0])
	var result: Array[Row] = []
	for entry: Array in keyed:
		result.append(part[entry[1]])
	return result


## Null for cells that say nothing, which always go last.
static func _sort_value(cell: Variant) -> Variant:
	if cell is Dictionary:
		if cell.has("sort"):
			return cell["sort"]
		return cell["rating"] if cell.has("rating") else _sort_value(cell.get("text"))
	if cell is Player:
		return cell.last_name + cell.first_name
	if cell is Team:
		return cell.full_name()
	if cell is Array:
		return (cell as Array).count("W") * 100 - (cell as Array).count("L")
	if cell is String and cell == "":
		return null
	return float(cell) if cell is int else cell


func _get_minimum_size() -> Vector2:
	return Vector2(120, HEADER)


func _draw() -> void:
	if not bare:
		draw_style_box(_sheet, Rect2(Vector2.ZERO, size))
	var first := maxi(int(_bar.value / _row), 0)
	var last := mini(ceili((_bar.value + size.y - HEADER) / _row), _view.size() - 1)
	for i in range(first, last + 1):
		_draw_row(i, HEADER + i * _row - _bar.value)
	_draw_header()


func _draw_header() -> void:
	draw_rect(Rect2(0, 1, size.x, HEADER - 2), UiKit.PANEL.lerp(UiKit.RAISED, 0.45))
	draw_rect(Rect2(0, HEADER - 1, size.x, 1), UiKit.LINE)
	var x := 0.0
	for i in _columns.size():
		var width := _widths[i]
		if width > 0.0:
			var active := i == _hover_header or (has_focus() and i == _key_header)
			if active and not _columns[i].get("fixed", false):
				draw_rect(Rect2(x, 0, width, HEADER - 1), UiKit.RAISED)
			var color := UiKit.TEXT if i == _sort_column or active else UiKit.MUTED
			var title: String = _columns[i]["title"]
			var area := Rect2(x + PADDING, 0, width - PADDING * 2, HEADER)
			if i == _sort_column:
				# The arrow goes on the side away from the numbers, so that headings stay lined up with them.
				var wide := _width(title, UiKit.TINY, UiKit.label_font)
				_draw_arrow(Vector2(maxf(area.end.x - wide - 8, x + 4) if not _is_left(i) else minf(area.position.x + wide + 8, x + width - 5), HEADER / 2), color)
			_write(title, area, color, _is_left(i), UiKit.TINY, UiKit.label_font)
		x += width


func _draw_arrow(at: Vector2, color: Color) -> void:
	var tip := 2.5 if _sort_down else -2.5
	draw_colored_polygon(PackedVector2Array([at + Vector2(-3.5, -tip), at + Vector2(3.5, -tip), at + Vector2(0, tip)]), color)


func _is_left(column: int) -> bool:
	return _columns[column].get("left", false)


func _draw_row(index: int, top: float) -> void:
	var entry := _view[index]
	var area := Rect2(0, top, size.x, _row)
	if entry.is_heading:
		draw_rect(area, Color(UiKit.BACKGROUND, 0.55))
		_write(str(entry.cells[0]), area.grow_individual(-PADDING, 0, -PADDING, 0), UiKit.MUTED, true, UiKit.SMALL, UiKit.label_font)
		return
	if index % 2 == 1:
		draw_rect(area, Color(UiKit.STRIPE, 0.8))
	if entry.marked:
		draw_rect(area, Color(UiKit.TEAM_MARK, 0.15))
		draw_rect(Rect2(0, top, 3, _row), UiKit.TEAM_MARK)
	if index == _current and keeps_selection:
		draw_rect(area, Color(UiKit.ACCENT, 0.2))
	if index == _hover_row and entry.data != null:
		draw_rect(area, Color(UiKit.TEXT, 0.08))
		draw_rect(Rect2(0, top, 3, _row), UiKit.TEXT)
	if index == _current and has_focus() and _key_header < 0:
		draw_rect(area.grow(-1), UiKit.ACCENT, false, 2.0)
	var x := 0.0
	for i in mini(entry.cells.size(), _columns.size()):
		if _widths[i] > 0.0:
			_draw_cell(entry, index, i, Rect2(x + PADDING, top, _widths[i] - PADDING * 2, _row))
		x += _widths[i]


func _draw_cell(entry: Row, index: int, column: int, area: Rect2) -> void:
	var cell: Variant = entry.cells[column]
	if numbers_first and column == 0:
		cell = index + 1
	if cell == null:
		return
	if cell is Array:
		_draw_form(cell, area, _is_left(column))
		return
	var color := UiKit.TEXT if not entry.dimmed else UiKit.MUTED
	if cell is Dictionary:
		color = cell.get("color", color)
		if cell.has("rating"):
			_draw_chip(int(cell["rating"]), area, _is_left(column))
			return
	elif _columns[column].get("kind", "") == "rating" and not cell is String:
		_draw_chip(int(cell), area, _is_left(column))
		return
	if cell is Dictionary and cell.has("bar"):
		var wide := minf(area.size.x, 60.0)
		var place := Rect2(area.position.x if _is_left(column) else area.end.x - wide, area.position.y + _row / 2 - 3, wide, 6)
		draw_rect(place, UiKit.RAISED)
		draw_rect(Rect2(place.position, Vector2(wide * clampf(cell["bar"], 0.0, 1.0), 6)), color)
		return
	var icon := _icon_of(cell)
	if icon:
		var place := Rect2(area.position + Vector2(0, (_row - ICON) / 2), Vector2(ICON, ICON))
		var tint := Color.WHITE if _link_of(cell) is Team or cell is Team or cell.get("in_color", false) else (UiKit.ACCENT if index == _hover_row and column == _hover_column else UiKit.MUTED)
		draw_texture_rect(icon, place, false, tint)
		area = area.grow_individual(-ICON - 6, 0, 0, 0)
	var text := _text_of(cell, column)
	if _width(text, _letters, UiKit.plain_font) > area.size.x:
		text = _short_name(cell, text)
	var linked := index == _hover_row and column == _hover_column and _hover_link
	var written := _write(text, area, UiKit.ACCENT if linked else color, _is_left(column), _letters, UiKit.bold_font if column == _sort_column else UiKit.plain_font)
	if linked and text != "":
		draw_rect(Rect2(written.position.x, area.position.y + _row / 2 + 7, written.size.x, 1), UiKit.ACCENT)
	if cell is Dictionary and cell.has("note"):
		var left := written.end.x + 8
		if area.end.x - left > 30:
			_write(str(cell["note"]), Rect2(left, area.position.y, area.end.x - left, _row), cell.get("note_color", UiKit.WARNING), true, UiKit.TINY, UiKit.plain_font)


func _draw_chip(value: int, area: Rect2, left: bool) -> void:
	var color := UiKit.rating_color(value)
	if not _chips.has(color):
		_chips[color] = UiKit.slab(UiKit.PANEL.lerp(color, 0.2))
	var width := 34.0
	var tall := minf(_row - 6, 24.0)
	var place := Rect2(area.position.x if left else area.end.x - width + 4, area.position.y + (_row - tall) / 2, width, tall)
	draw_style_box(_chips[color], place)
	var text := str(value)
	var wide := _width(text, UiKit.TITLE, UiKit.head_font)
	draw_string(UiKit.head_font, Vector2(place.position.x + (width - wide) / 2, _baseline(area.position.y, UiKit.TITLE, UiKit.head_font)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.TITLE, color)


func _draw_form(results: Array, area: Rect2, left: bool) -> void:
	var count := mini(results.size(), int((area.size.x + 2) / (FORM_MARK + 2)))
	var x := area.position.x if left else area.end.x - count * (FORM_MARK + 2) + 2
	for result: Variant in results.slice(results.size() - count):
		draw_mark(self, Vector2(x, area.position.y + (_row - FORM_MARK) / 2), str(result))
		x += FORM_MARK + 2


## One result as a small colored square with its letter.
static func draw_mark(on: CanvasItem, at: Vector2, result: String) -> void:
	var color := result_color(result)
	on.draw_rect(Rect2(at, Vector2(FORM_MARK, FORM_MARK)), UiKit.PANEL.lerp(color, 0.28))
	var wide := UiKit.bold_font.get_string_size(result, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	on.draw_string(UiKit.bold_font, at + Vector2((FORM_MARK - wide) / 2, 11), result, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)


static func result_color(result: String) -> Color:
	return {"W": UiKit.GOOD, "L": UiKit.BAD, "O": UiKit.WARNING}.get(result, UiKit.MUTED)


func _baseline(top: float, font_size: int, font: Font) -> float:
	return top + (_row + font.get_ascent(font_size) - font.get_descent(font_size)) / 2


static func _width(text: String, font_size: int, font: Font) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Writes text in an area, ending in dots when it is too long. Returns where it ended up.
func _write(text: String, area: Rect2, color: Color, left: bool, font_size: int, font: Font) -> Rect2:
	var shown := _shorten(text, area.size.x, font_size, font)
	var wide := _width(shown, font_size, font)
	var x := area.position.x if left else area.end.x - wide
	draw_string(font, Vector2(x, _baseline(area.position.y, font_size, font) - (_row - area.size.y) / 2), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return Rect2(x, area.position.y, wide, area.size.y)


func _shorten(text: String, room: float, font_size: int, font: Font) -> String:
	if text == "" or _width(text, font_size, font) <= room + 0.5:
		return text
	var key := "%s|%d|%d" % [text, int(room), font_size]
	if not _shortened.has(key):
		var low := 0
		var high := text.length()
		while low < high:
			var middle := (low + high + 1) / 2
			if _width(text.left(middle).strip_edges() + "…", font_size, font) <= room:
				low = middle
			else:
				high = middle - 1
		_shortened[key] = text.left(low).strip_edges() + "…" if low > 0 else ""
	return _shortened[key]


func _text_of(cell: Variant, column: int) -> String:
	if cell is Dictionary:
		return str(cell.get("text", ""))
	if cell is Player:
		return cell.full_name()
	if cell is Team:
		return cell.id if _columns[column].get("short", false) else cell.full_name()
	if cell is String:
		return cell
	match str(_columns[column].get("kind", "")):
		"money":
			return UiKit.money(int(cell))
		"signed":
			return "%+d" % int(cell) if int(cell) != 0 else "0"
		"share":
			return ("%.3f" % float(cell)).trim_prefix("0")
	return str(cell)


## A shorter way to write a long player or team name, so that the part that matters stays.
static func _short_name(cell: Variant, text: String) -> String:
	var who: Variant = cell.get("player", _link_of(cell)) if cell is Dictionary else cell
	if who is Player and text == who.full_name():
		return "%s. %s" % [who.first_name.left(1), who.last_name]
	return who.name if who is Team else text


static func _icon_of(cell: Variant) -> Texture2D:
	if cell is Team:
		return UiKit.team_picture(cell, int(ICON))
	return cell.get("icon") if cell is Dictionary else null


static func _link_of(cell: Variant) -> Variant:
	if cell is Player or cell is Team:
		return cell
	return cell.get("link") if cell is Dictionary else null


func _column_at(x: float) -> int:
	var edge := 0.0
	for i in _widths.size():
		edge += _widths[i]
		if x < edge:
			return i
	return -1


func _row_at(y: float) -> int:
	if y < HEADER or y > size.y:
		return -1
	var index := int((y - HEADER + _bar.value) / _row)
	return index if index < _view.size() else -1


func _cell_at(index: int, column: int) -> Variant:
	if index < 0 or column < 0 or column >= _view[index].cells.size() or _view[index].is_heading:
		return null
	return _view[index].cells[column]


func _hover_at(at: Vector2) -> void:
	var before := [_hover_row, _hover_column, _hover_header]
	_hover_column = _column_at(at.x) if at.x >= 0 else -1
	_hover_header = _hover_column if at.y >= 0 and at.y < HEADER else -1
	_hover_row = _row_at(at.y) if at.x >= 0 else -1
	var under: Variant = _cell_at(_hover_row, _hover_column)
	_hover_link = _link_of(under) != null or under is Dictionary and under.has("press")
	var clickable: bool = _hover_link or (_hover_row >= 0 and _view[_hover_row].data != null) or (_hover_header >= 0 and not _columns[_hover_header].get("fixed", false))
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW
	if before != [_hover_row, _hover_column, _hover_header]:
		queue_redraw()
	if before[0] != _hover_row:
		pointed_at.emit(_view[_hover_row].data if _hover_row >= 0 else null)


func _get_tooltip(at: Vector2) -> String:
	var column := _column_at(at.x)
	if column < 0:
		return ""
	if at.y < HEADER:
		return str(_columns[column].get("tip", ""))
	var cell: Variant = _cell_at(_row_at(at.y), column)
	if cell is Dictionary and cell.has("tip"):
		return cell["tip"]
	if cell == null or cell is Array:
		return ""
	# Whatever had to be cut short can be read here.
	var text := _text_of(cell, column)
	var room := _widths[column] - PADDING * 2 - (ICON + 6 if _icon_of(cell) else 0.0)
	return text if _width(text, _letters, UiKit.bold_font) > room else ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover_at(event.position)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if _bar.visible:
					_bar.value += _row * 3 * (event.factor if event.factor > 0 else 1.0) * (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
					_hover_at(event.position)
					accept_event()
			MOUSE_BUTTON_LEFT:
				_hover_at(event.position)
				_click()
				accept_event()
	elif event.is_pressed():
		_on_key(event)


func _click() -> void:
	_key_header = -1
	if _hover_header >= 0:
		_sort_on(_hover_header)
		return
	if _hover_row < 0:
		return
	_current = _hover_row
	queue_redraw()
	var under: Variant = _cell_at(_hover_row, _hover_column)
	var link: Variant = _link_of(under)
	if under is Dictionary and under.has("press"):
		(under["press"] as Callable).call_deferred()
	elif link != null:
		_open(link)
	elif _view[_hover_row].data != null:
		row_chosen.emit.call_deferred(_view[_hover_row].data)


## The signals are sent after the click is dealt with, because they often change this table.
func _open(link: Variant) -> void:
	if link is Player:
		player_opened.emit.call_deferred(link)
	else:
		team_opened.emit.call_deferred(link)


func _sort_on(column: int) -> void:
	if _columns[column].get("fixed", false):
		return
	if column == _sort_column:
		_sort_down = not _sort_down
	else:
		_sort_column = column
		_sort_down = not _is_left(column)
	_sort()
	_current = -1
	queue_redraw()


## Arrows move between rows, Enter chooses. Going up from the first row reaches the headings, where
## left and right pick one and Enter sorts by it.
func _on_key(event: InputEvent) -> void:
	var page := maxi(int(_bar.page / _row) - 1, 1)
	if _key_header >= 0:
		if event.is_action("ui_left"):
			_key_header = _next_header(-1)
		elif event.is_action("ui_right"):
			_key_header = _next_header(1)
		elif event.is_action("ui_accept") and not event.is_echo():
			_sort_on(_key_header)
		elif event.is_action("ui_down"):
			_key_header = -1
			_move_to(0, 1)
		else:
			return
	elif event.is_action("ui_down"):
		_move_to(_current + 1, 1)
	elif event.is_action("ui_up"):
		if _current <= 0 or not _can_choose_before(_current):
			_key_header = maxi(_sort_column, 0)
			_bar.value = 0
		else:
			_move_to(_current - 1, -1)
	elif event.is_action("ui_page_down"):
		_move_to(mini(_current + page, _view.size() - 1), -1)
	elif event.is_action("ui_page_up"):
		_move_to(maxi(_current - page, 0), 1)
	elif event.is_action("ui_home"):
		_move_to(0, 1)
	elif event.is_action("ui_end"):
		_move_to(_view.size() - 1, -1)
	elif event.is_action("ui_accept") and _current >= 0 and not event.is_echo() and not _is_space(event):
		_choose_current()
	else:
		return
	accept_event()
	queue_redraw()


## The space bar belongs to the Continue button.
static func _is_space(event: InputEvent) -> bool:
	return event is InputEventKey and event.keycode == KEY_SPACE


func _choose_current() -> void:
	var entry := _view[_current]
	if entry.data != null:
		row_chosen.emit.call_deferred(entry.data)
		return
	for cell: Variant in entry.cells:
		if _link_of(cell) != null:
			_open(_link_of(cell))
			return


func _next_header(step: int) -> int:
	var next := _key_header + step
	while next >= 0 and next < _columns.size() and _widths[next] <= 0.0:
		next += step
	return next if next >= 0 and next < _columns.size() else _key_header


func _can_choose_before(index: int) -> bool:
	for i in index:
		if not _view[i].is_heading:
			return true
	return false


## Goes to a row, or past it in the given direction if it is a heading.
func _move_to(index: int, step: int) -> void:
	while index >= 0 and index < _view.size() and _view[index].is_heading:
		index += step
	if index >= 0 and index < _view.size():
		_current = index
		_show_row(index)
		pointed_at.emit(_view[index].data)
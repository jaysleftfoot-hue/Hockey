class_name ReplayGraphics
extends CanvasLayer
## What lies over the picture during a replay: the wipe before and after it, the REPLAY tag, who scored or what the
## penalty is for, and the button that skips it. The colors come from theme.json and the home team.

signal skipped

## The player's own picture for the middle of the wipe, instead of the home team's crest.
const OWN_MARK := "user://theme/replay.png"
const MARGIN := 20.0
## Clear of the speed buttons at the bottom.
const BOTTOM := 72.0

var _wipe: Wipe
var _tag: Control
var _caption: PanelContainer
var _rows: VBoxContainer
var _skip: Button


func setup(home: Team, crest: Texture2D) -> void:
	layer = 5
	if UiKit.title_font == null or UiKit.palette == null:
		UiKit.make_theme(home)
	_tag = _make_tag()
	_caption = PanelContainer.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_caption.offset_left = MARGIN
	_caption.offset_bottom = -BOTTOM
	add_child(_caption)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 0)
	_caption.add_child(_rows)
	_skip = Button.new()
	_skip.text = "Skip replay"
	_skip.tooltip_text = "Any key or a click anywhere does the same"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip.offset_right = -MARGIN
	_skip.offset_top = MARGIN
	_skip.pressed.connect(skipped.emit)
	add_child(_skip)
	_wipe = Wipe.new()
	_wipe.main = Palette.deep_color(home.primary, home.secondary)
	_wipe.second = home.secondary
	_wipe.edge = UiKit.palette.colors["replay_wipe"]
	var logo := TeamArt.logo(home)
	_wipe.mark = logo if logo else crest
	if FileAccess.file_exists(OWN_MARK):
		var picture := Image.load_from_file(OWN_MARK)
		if picture:
			_wipe.mark = ImageTexture.create_from_image(picture)
	_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wipe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_wipe)
	show_words(false)
	wipe_to(1.0)


## The wipe in the colors of the network, with its logo.
func on_air(network: Dictionary, buttons_on_top: bool) -> void:
	_wipe.main = network["colors"]["dark"]
	_wipe.second = network["colors"]["main"]
	_wipe.edge = network["colors"]["accent"]
	if not FileAccess.file_exists(OWN_MARK):
		_wipe.mark = NetworkMark.of(network, 400)
	if buttons_on_top:
		_skip.offset_top = 64.0
		_skip.offset_bottom = 64.0


## Moves the wipe: at 0 it's about to come, at 0.5 it covers everything, and at 1 it's gone.
func wipe_to(share: float) -> void:
	_wipe.share = share
	_wipe.visible = share > 0.0 and share < 1.0
	_wipe.queue_redraw()


func show_words(shown: bool) -> void:
	_tag.hide()
	_caption.hide()
	_skip.visible = shown


## Writes the caption: { team, title, lines }.
func write(words: Dictionary) -> void:
	var team: Team = words["team"]
	var ink: Color = UiKit.palette.colors["text"]
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UiKit.palette.colors["replay_panel"], 0.88)
	box.border_color = Palette.mark_color(team.primary, team.secondary, box.bg_color)
	box.border_width_left = 8
	box.set_content_margin_all(12)
	box.content_margin_left = 22
	box.content_margin_right = 24
	_caption.add_theme_stylebox_override("panel", box)
	for old in _rows.get_children():
		old.queue_free()
		_rows.remove_child(old)
	var title := UiKit.label(_rows, words["title"], 30, ink)
	title.add_theme_font_override("font", UiKit.title_font)
	for line: String in words["lines"]:
		var text := UiKit.label(_rows, line, 18, Palette.softer(ink, box.bg_color, 0.2))
		text.add_theme_font_override("font", UiKit.plain_font)
	# As small as the new words allow.
	_caption.reset_size()


func _make_tag() -> Control:
	var color: Color = UiKit.palette.colors["replay_tag"]
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiKit.slab(color, 18, 3)
	tag.add_theme_stylebox_override("panel", style)
	tag.position = Vector2(MARGIN + 6.0, MARGIN)
	var text := UiKit.label(tag, "REPLAY", 26, Palette.ink_on(color))
	text.add_theme_font_override("font", UiKit.title_font)
	add_child(tag)
	return tag


## Slanted bands that sweep across the picture with a crest in the middle.
class Wipe extends Control:
	const SLANT := 0.35

	var share := 1.0
	var main := Color.BLACK
	var second := Color.WHITE
	var edge := Color.WHITE
	var mark: Texture2D

	func _draw() -> void:
		if share <= 0.0 or share >= 1.0:
			return
		var tall := size.y
		var lean := tall * SLANT
		if not UiKit.motion:
			# With less motion it's only a fade.
			var strength := 1.0 - absf(share - 0.5) * 2.0
			draw_rect(Rect2(Vector2.ZERO, size), Color(main, minf(strength * 2.0, 1.0)))
			return
		# The front comes in during the first part, and the back leaves during the last. In between nothing is left open.
		var width := size.x + lean * 2.0 + 200.0
		var front := lerpf(-lean - 200.0, width, _eased(share / 0.42))
		var back := lerpf(-lean - 200.0, width, _eased((share - 0.58) / 0.42))
		_band(back, front, main)
		for band: Array in [[front - 26.0, 26.0, edge], [front - 78.0, 40.0, second], [back, 26.0, edge], [back + 38.0, 40.0, second]]:
			_band(band[0], band[0] + band[1], band[2])
		# A lighter sheen that keeps moving while everything is covered.
		var sheen := lerpf(-lean, size.x + lean, share)
		_band(maxf(sheen - 160.0, back + 78.0), minf(sheen + 60.0, front - 78.0), Color(1, 1, 1, 0.05))
		if mark:
			var shown := smoothstep(0.24, 0.42, share) * (1.0 - smoothstep(0.60, 0.74, share))
			var big := tall * lerpf(0.36, 0.44, smoothstep(0.2, 0.8, share))
			var box := Vector2(mark.get_width(), mark.get_height())
			box *= big / maxf(box.x, box.y)
			draw_texture_rect(mark, Rect2(size / 2.0 - box / 2.0, box), false, Color(1, 1, 1, shown))

	func _eased(way: float) -> float:
		return smoothstep(0.0, 1.0, clampf(way, 0.0, 1.0))

	## From one place to another along the bottom. The top is further right.
	func _band(from: float, to: float, color: Color) -> void:
		if to <= from:
			return
		var lean := size.y * SLANT
		draw_colored_polygon(PackedVector2Array([Vector2(from, size.y), Vector2(from + lean, 0), Vector2(to + lean, 0), Vector2(to, size.y)]), color)

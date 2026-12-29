class_name UiKit
extends RefCounted
## The look of the menus in one place: colors, type sizes, spacing and every kind of button, plus
## small helpers for building screens. The colors come from theme.json, see Palette.

## Type sizes.
const TINY := 13
const SMALL := 14
const BODY := 15
const TITLE := 18
const HEADING := 24
const BIG := 36
## Space between things: inside a group, between panels, and round a screen.
const GAP := 4
const SPACE := 8
const EDGE := 14
## The forward slant of chosen tabs, bars and plates: sideways per unit of height.
const SLANT := 0.24
## How long things take to appear, in seconds.
const QUICK := 0.13
## The fonts by what they are for: the game's own file in FONT_FOLDER, and the name a player's own file
## has in the "fonts" folder next to his theme.json. Without either, the font Godot brings is used.
const FONT_FOLDER := "res://ui/fonts/"
const FONTS := {
	"text": "Barlow-Medium.ttf", "bold": "Barlow-Bold.ttf", "label": "BarlowCondensed-SemiBold.ttf",
	"heading": "BarlowCondensed-Bold.ttf", "title": "BarlowCondensed-BoldItalic.ttf",
}
## The size of the screen, in the units used here, that everything has to fit on.
const SMALLEST := Vector2i(1280, 720)
const OPTIONS_PATH := "user://interface.cfg"
const TEXT_SIZES := {"Small": 0.88, "Normal": 1.0, "Large": 1.15}

static var BACKGROUND := Color("070a0f")
static var PANEL := Color("0f151e")
static var STRIPE := Color("151d28")
static var RAISED := Color("222d3b")
static var LINE := Color("2b3747")
static var ACCENT := Color("7fd0f5")
static var GO := Color("ffb52e")
static var TEXT := Color("eef3f9")
static var MUTED := Color("a3b2c4")
static var GOOD := Color("74dd98")
static var WARNING := Color("ffa264")
static var BAD := Color("ff8d86")
## The bar at the top in the user's team color, and what is written on it.
static var TEAM_BAR := Color("263242")
static var ON_TEAM := Color.WHITE
static var ON_TEAM_MUTED := Color("d0d8e0")
static var TEAM_LINE := Color("74c7f2")
## The team color for small marks on dark panels.
static var TEAM_MARK := Color("74c7f2")
## The team color for main buttons, which always stands out from a panel.
static var TEAM_FILL := Color("74c7f2")

static var palette := Palette.read()
static var plain_font: Font
static var bold_font: Font
## Narrow, for small headings, labels and tabs.
static var label_font: Font
## Narrow and heavy, for names, scores and big numbers.
static var head_font: Font
## The same leaning forward, for the biggest names.
static var title_font: Font
## "Small", "Normal" or "Large".
static var text_size := "Normal"
## False when the player asked for less motion.
static var motion := true
## True while a page is being opened, which is when its bars and numbers may move.
static var is_opening := false
static var _pictures := {}


## Reads theme.json again and rebuilds the look, in the colors of the user's team if there is one.
static func make_theme(team: Team = null) -> Theme:
	palette = Palette.read()
	_pictures.clear()
	_take_colors(team)
	_make_fonts()
	var theme := Theme.new()
	theme.default_font = plain_font
	theme.default_font_size = BODY
	_style_text(theme)
	_style_buttons(theme)
	_style_boxes(theme)
	_style_lists(theme)
	_style_windows(theme)
	return theme


static func _take_colors(team: Team) -> void:
	var colors := palette.colors
	BACKGROUND = colors["background"]
	PANEL = colors["panel"]
	STRIPE = colors["stripe"]
	RAISED = colors["raised"]
	LINE = colors["line"]
	ACCENT = colors["accent"]
	GO = colors["go"]
	TEXT = colors["text"]
	MUTED = colors["muted"]
	GOOD = colors["good"]
	WARNING = colors["warning"]
	BAD = colors["bad"]
	TEAM_BAR = Palette.bar_color(team.primary) if team and palette.team_bar else RAISED
	ON_TEAM = Palette.ink_on(TEAM_BAR)
	ON_TEAM_MUTED = Palette.softer(ON_TEAM, TEAM_BAR, 0.25)
	TEAM_LINE = team.secondary if team else ACCENT
	TEAM_MARK = Palette.mark_color(team.primary, team.secondary, STRIPE) if team else ACCENT
	TEAM_FILL = TEAM_BAR if team and palette.team_bar else ACCENT.darkened(0.12)
	if Palette.contrast(TEAM_FILL, PANEL) < 1.7:
		TEAM_FILL = TEAM_MARK


static func _make_fonts() -> void:
	plain_font = _font("text", 0.0, 1.0)
	bold_font = _font("bold", 0.55, 1.0)
	label_font = _font("label", 0.45, 0.86)
	head_font = _font("heading", 0.8, 0.86)
	title_font = _font("title", 0.8, 0.86)


## The player's own font, the game's, or a thicker and narrower version of the one Godot brings.
## Digits are all as wide as each other, so that columns of numbers line up.
static func _font(use: String, weight: float, width: float) -> Font:
	var font := FontVariation.new()
	font.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	for type: String in ["ttf", "otf"]:
		var own := "%s/fonts/%s.%s" % [Palette.OWN_FOLDER, use, type]
		var file := FontFile.new()
		if FileAccess.file_exists(own) and file.load_dynamic_font(own) == OK and file.has_char("A".unicode_at(0)):
			font.base_font = file
			break
	if font.base_font == null and ResourceLoader.exists(FONT_FOLDER + FONTS[use]):
		font.base_font = load(FONT_FOLDER + FONTS[use])
	if font.base_font:
		font.fallbacks = [ThemeDB.fallback_font]
		return font
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = weight
	font.variation_transform = Transform2D(Vector2(width, 0), Vector2(0, 1), Vector2.ZERO)
	return font


static func box(color: Color, side := 0.0, top := side, corners := 2) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = color
	result.set_corner_radius_all(corners)
	result.content_margin_left = side
	result.content_margin_right = side
	result.content_margin_top = top
	result.content_margin_bottom = top
	return result


## A box that leans forward, for what is chosen and for the main buttons.
static func slab(color: Color, side := 0.0, top := side) -> StyleBoxFlat:
	var result := box(color, side, top, 0)
	result.skew = Vector2(SLANT, 0)
	return result


## The dark sheet that panels and tables lie on.
static func sheet(side := 12.0, top := 10.0, cut := 12.0) -> Sheet:
	var result := Sheet.new()
	result.content_margin_left = side
	result.content_margin_right = side
	result.content_margin_top = top
	result.content_margin_bottom = top
	result.top = Color(PANEL.lightened(0.045), 0.94)
	result.bottom = Color(PANEL, 0.88)
	result.light = Color(TEXT, 0.13)
	result.line = Color(LINE, 0.55)
	result.cut = cut
	return result


static func _outline(color: Color, width := 2, side := 0.0, top := side) -> StyleBoxFlat:
	var result := box(Color.TRANSPARENT, side, top)
	result.draw_center = false
	result.border_color = color
	result.set_border_width_all(width)
	return result


static func _style_text(theme: Theme) -> void:
	theme.set_color("font_color", "Label", TEXT)
	theme.set_constant("line_spacing", "Label", 2)
	theme.set_stylebox("panel", "TooltipPanel", _bordered(RAISED, LINE.lightened(0.2), 10, 7))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	theme.set_font_size("font_size", "TooltipLabel", SMALL)
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", MUTED)
	theme.set_color("caret_color", "LineEdit", ACCENT)
	theme.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	theme.set_stylebox("normal", "LineEdit", _bordered(BACKGROUND, LINE, 10, 6))
	theme.set_stylebox("focus", "LineEdit", _outline(ACCENT))


static func _bordered(color: Color, border: Color, side: float, top: float) -> StyleBoxFlat:
	var result := box(color, side, top)
	result.border_color = border
	result.set_border_width_all(1)
	return result


## Every kind of button and all its states. The kinds are used with `theme_type_variation`.
static func _style_buttons(theme: Theme) -> void:
	for type: String in ["Button", "OptionButton", "MenuButton"]:
		_button_kind(theme, type, "", RAISED, TEXT)
		_line_button(theme, type)
	theme.set_icon("arrow", "OptionButton", Icons.of("more", 14))
	theme.set_constant("arrow_margin", "OptionButton", 8)
	theme.set_constant("modulate_arrow", "OptionButton", 1)
	_button_kind(theme, "MainButton", "Button", TEAM_FILL, Palette.ink_on(TEAM_FILL), 16, 5)
	_button_kind(theme, "GoButton", "Button", GO, Palette.ink_on(GO), 14, 5)
	for type: String in ["MainButton", "GoButton"]:
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			(theme.get_stylebox(state, type) as StyleBoxFlat).skew = Vector2(SLANT, 0)
			(theme.get_stylebox(state, type) as StyleBoxFlat).set_corner_radius_all(0)
	_button_kind(theme, "DangerButton", "Button", RAISED, Palette.readable(BAD, RAISED))
	_line_button(theme, "DangerButton")
	_button_kind(theme, "QuietButton", "Button", Color.TRANSPARENT, MUTED, 7, 5)
	theme.set_stylebox("hover", "QuietButton", box(Color(TEXT, 0.09), 7, 5))
	for state: String in ["font_hover_color", "icon_hover_color"]:
		theme.set_color(state, "QuietButton", TEXT)
	for type: String in ["Button", "OptionButton", "MenuButton", "MainButton", "DangerButton"]:
		theme.set_font("font", type, label_font)
		theme.set_font_size("font_size", type, BODY + 1)
	theme.set_font("font", "Link", plain_font)
	theme.set_font_size("font_size", "Link", BODY)
	# On the team's bar.
	_button_kind(theme, "BarButton", "Button", _plate(), ON_TEAM, 8, 6)
	theme.set_stylebox("disabled", "BarButton", box(Color(_plate(), 0.5), 8, 6))
	theme.set_color("font_disabled_color", "BarButton", ON_TEAM_MUTED)
	theme.set_color("icon_disabled_color", "BarButton", Color(ON_TEAM, 0.35))
	# Words that open something: players, teams and panel headings.
	_button_kind(theme, "Link", "Button", Color.TRANSPARENT, TEXT, 0, 1)
	for state: String in ["font_hover_color", "font_pressed_color", "font_focus_color", "icon_hover_color"]:
		theme.set_color(state, "Link", ACCENT if state != "font_focus_color" else TEXT)
	_style_nav(theme)
	_style_segments(theme)
	theme.set_color("font_color", "CheckBox", TEXT)
	theme.set_color("font_hover_color", "CheckBox", ACCENT)
	theme.set_color("font_pressed_color", "CheckBox", TEXT)
	theme.set_color("font_hover_pressed_color", "CheckBox", ACCENT)
	theme.set_stylebox("focus", "CheckBox", _outline(ACCENT))


## Ordinary buttons: a dark plate with a thin edge, and a line in the team's color under the pointer.
static func _line_button(theme: Theme, type: String) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var plate: StyleBoxFlat = theme.get_stylebox(state, type)
		plate.border_color = LINE.lightened(0.12)
		plate.set_border_width_all(1)
		if state != "normal":
			plate.border_width_bottom = 2
			plate.border_color = TEAM_MARK
	(theme.get_stylebox("normal", type) as StyleBoxFlat).bg_color = RAISED.lerp(PANEL, 0.35)


## A shade of the team's bar for the buttons on it.
static func _plate() -> Color:
	var lighter := TEAM_BAR.lerp(ON_TEAM, 0.12)
	return lighter if Palette.contrast(ON_TEAM, lighter) >= Palette.READABLE else TEAM_BAR.lerp(Palette.ink_on(ON_TEAM), 0.12)


static func _button_kind(theme: Theme, type: String, base: String, color: Color, ink: Color, side := 11.0, top := 5.0) -> void:
	if base != "":
		theme.set_type_variation(type, base)
	var clear := color.a == 0.0
	theme.set_stylebox("normal", type, box(color, side, top))
	theme.set_stylebox("hover", type, box(color if clear else _shifted(color, ink, 0.14), side, top))
	theme.set_stylebox("pressed", type, box(color if clear else _shifted(color, ink, -0.2), side, top))
	theme.set_stylebox("hover_pressed", type, box(color if clear else _shifted(color, ink, -0.2), side, top))
	theme.set_stylebox("disabled", type, box(color if clear else PANEL.lerp(RAISED, 0.35), side, top))
	theme.set_stylebox("focus", type, _outline(ACCENT if type != "MainButton" else TEXT, 2, side, top))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		theme.set_color(state, type, ink)
	theme.set_color("font_disabled_color", type, MUTED.lerp(PANEL, 0.35))
	theme.set_color("icon_disabled_color", type, MUTED.lerp(PANEL, 0.5))
	theme.set_constant("h_separation", type, 6)


## Lighter for hover, darker for pressed, but never so much that the writing gets hard to read.
static func _shifted(color: Color, ink: Color, amount: float) -> Color:
	var shifted := color.lightened(amount) if amount > 0.0 else color.darkened(-amount)
	return shifted if Palette.contrast(ink, shifted) >= Palette.READABLE else color


## The strip of screens under the team's bar.
static func _style_nav(theme: Theme) -> void:
	_button_kind(theme, "NavButton", "Button", Color.TRANSPARENT, MUTED, 11, 2)
	theme.set_stylebox("hover", "NavButton", slab(Color(TEXT, 0.08), 11, 2))
	var chosen := slab(TEXT, 11, 2)
	theme.set_stylebox("pressed", "NavButton", chosen)
	theme.set_stylebox("hover_pressed", "NavButton", chosen)
	theme.set_font("font", "NavButton", label_font)
	theme.set_font_size("font_size", "NavButton", BODY + 2)
	for state: String in ["font_hover_color", "font_focus_color", "icon_hover_color"]:
		theme.set_color(state, "NavButton", TEXT)
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, "NavButton", Palette.ink_on(TEXT))


## A few choices side by side, of which one is chosen.
static func _style_segments(theme: Theme) -> void:
	_button_kind(theme, "Segment", "Button", RAISED, MUTED, 13, 4)
	for state: String in ["normal", "hover", "disabled"]:
		theme.set_stylebox(state, "Segment", slab(Color(RAISED if state == "normal" else RAISED.lightened(0.14), 0.75), 13, 4))
	for state: String in ["pressed", "hover_pressed"]:
		theme.set_stylebox(state, "Segment", slab(TEXT, 13, 4))
	(theme.get_stylebox("focus", "Segment") as StyleBoxFlat).skew = Vector2(SLANT, 0)
	theme.set_font("font", "Segment", label_font)
	theme.set_font_size("font_size", "Segment", BODY + 1)
	theme.set_color("font_hover_color", "Segment", TEXT)
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, "Segment", Palette.ink_on(TEXT))


static func _style_boxes(theme: Theme) -> void:
	theme.set_stylebox("panel", "PanelContainer", sheet())
	theme.set_stylebox("panel", "TabContainer", box(BACKGROUND, 0, 8))
	for side: String in ["scroll", "scroll_focus"]:
		theme.set_stylebox(side, "VScrollBar", box(Color(BACKGROUND, 0.5), 3, 0, 0))
		theme.set_stylebox(side, "HScrollBar", box(Color(BACKGROUND, 0.5), 0, 3, 0))
	for bar: String in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("grabber", bar, box(RAISED.lightened(0.12), 0, 0, 0))
		theme.set_stylebox("grabber_highlight", bar, box(RAISED.lightened(0.3), 0, 0, 0))
		theme.set_stylebox("grabber_pressed", bar, box(TEAM_MARK, 0, 0, 0))
	theme.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	theme.set_color("default_color", "RichTextLabel", TEXT)
	theme.set_constant("paragraph_separation", "RichTextLabel", 5)
	theme.set_constant("line_separation", "RichTextLabel", 1)
	theme.set_stylebox("focus", "RichTextLabel", _outline(Color(ACCENT, 0.6), 1))


## Trees made with table() and item lists. Most screens use StatTable, which draws itself.
static func _style_lists(theme: Theme) -> void:
	theme.set_stylebox("panel", "Tree", box(PANEL, 4, 4))
	theme.set_stylebox("focus", "Tree", _outline(Color(ACCENT, 0.6), 1))
	for state: String in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		theme.set_stylebox(state, "Tree", box(PANEL if state == "title_button_normal" else RAISED, 6, 4, 0))
	theme.set_color("title_button_color", "Tree", MUTED)
	theme.set_font_size("title_button_font_size", "Tree", TINY)
	theme.set_font_size("font_size", "Tree", SMALL)
	theme.set_constant("draw_guides", "Tree", 0)
	theme.set_constant("draw_relationship_lines", "Tree", 0)
	theme.set_constant("v_separation", "Tree", 5)
	theme.set_constant("item_margin", "Tree", 6)
	theme.set_constant("inner_item_margin_left", "Tree", 6)
	theme.set_constant("inner_item_margin_right", "Tree", 6)
	theme.set_stylebox("panel", "ItemList", box(PANEL, 6, 6))
	theme.set_constant("v_separation", "ItemList", 6)
	theme.set_color("guide_color", "ItemList", Color.TRANSPARENT)
	for type: String in ["Tree", "ItemList"]:
		theme.set_color("font_color", type, TEXT)
		theme.set_color("font_selected_color", type, TEXT)
		theme.set_color("font_hovered_color", type, TEXT)
		theme.set_stylebox("hovered", type, box(Color(RAISED, 0.7), 0, 0, 0))
		for state: String in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
			theme.set_stylebox(state, type, box(PANEL.lerp(ACCENT, 0.25), 0, 0, 0))
		theme.set_stylebox("cursor", type, StyleBoxEmpty.new())
		theme.set_stylebox("cursor_unfocused", type, StyleBoxEmpty.new())


static func _style_windows(theme: Theme) -> void:
	theme.set_stylebox("panel", "PopupMenu", _bordered(RAISED.darkened(0.15), LINE.lightened(0.15), 6, 6))
	theme.set_stylebox("hover", "PopupMenu", box(PANEL.lerp(ACCENT, 0.3), 4, 2))
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_color("font_hover_color", "PopupMenu", TEXT)
	theme.set_color("font_disabled_color", "PopupMenu", MUTED)
	theme.set_color("font_separator_color", "PopupMenu", MUTED)
	theme.set_constant("v_separation", "PopupMenu", 7)
	theme.set_constant("item_start_padding", "PopupMenu", 8)
	theme.set_constant("item_end_padding", "PopupMenu", 12)
	theme.set_stylebox("panel", "PopupPanel", _bordered(PANEL, LINE.lightened(0.15), 10, 10))
	theme.set_stylebox("panel", "AcceptDialog", box(PANEL, 16, 14, 0))
	for state: String in ["embedded_border", "embedded_unfocused_border"]:
		var frame := _bordered(PANEL, LINE.lightened(0.15), 8, 8)
		frame.border_width_top = 40
		frame.border_color = BACKGROUND.lerp(RAISED, 0.6)
		frame.expand_margin_top = 38
		frame.expand_margin_left = 1
		frame.expand_margin_right = 1
		frame.expand_margin_bottom = 1
		frame.shadow_color = Color(0, 0, 0, 0.55)
		frame.shadow_size = 24
		theme.set_stylebox(state, "Window", frame)
	theme.set_constant("title_height", "Window", 38)
	theme.set_color("title_color", "Window", TEXT)
	for type: String in ["Window", "AcceptDialog", "ConfirmationDialog"]:
		theme.set_font("title_font", type, head_font)
		theme.set_font_size("title_font_size", type, HEADING - 3)
	theme.set_constant("buttons_separation", "AcceptDialog", 14)
	theme.set_constant("buttons_min_height", "AcceptDialog", 32)
	theme.set_constant("buttons_min_width", "AcceptDialog", 96)


## Fits the menus to the window: small windows show less, big ones show more and larger.
static func fit_window(window: Window) -> void:
	var size := Vector2(window.size)
	var room := minf(size.x / SMALLEST.x, size.y / SMALLEST.y)
	var zoom := room if room < 1.0 else minf((1.0 + (room - 1.0) * 0.5) * float(TEXT_SIZES[text_size]), room)
	var fitted := Vector2i((size / zoom).round())
	if window.content_scale_size != fitted:
		window.content_scale_size = fitted


static func load_options() -> void:
	var file := ConfigFile.new()
	if file.load(OPTIONS_PATH) == OK and TEXT_SIZES.has(file.get_value("interface", "text_size", "")):
		text_size = file.get_value("interface", "text_size")
	motion = not bool(file.get_value("interface", "reduce_motion", false))


static func save_options() -> void:
	var file := ConfigFile.new()
	file.set_value("interface", "text_size", text_size)
	file.set_value("interface", "reduce_motion", not motion)
	file.save(OPTIONS_PATH)


## The team's logo, or a crest in its colors. TeamArt reads the logos, if this version of the game has it.
static func team_picture(team: Team, size := 18) -> Texture2D:
	var key := "%s/%s/%s/%d" % [team.id, team.primary.to_html(), team.secondary.to_html(), size]
	if not _pictures.has(key):
		var art: Variant = team_art()
		# Twice the size, so logos stay sharp on big screens.
		if art and art.logo(team):
			_pictures[key] = art.icon(team, size * 2) if size < 128 else art.logo(team)
		else:
			_pictures[key] = Icons.crest(team.primary, team.secondary, size, team.name.left(1).to_upper(), absi(hash(team.id)))
	return _pictures[key]


## The TeamArt class, or null in versions without team graphics.
static func team_art() -> Variant:
	var art: GDScript = load("res://match/team_art.gd") if ResourceLoader.exists("res://match/team_art.gd") else null
	return art if art and art.can_instantiate() else null


## A picture that keeps its size.
static func picture(parent: Node, texture: Texture2D, size: int) -> TextureRect:
	var result := TextureRect.new()
	result.texture = texture
	result.custom_minimum_size = Vector2(size, size)
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(result)
	return result


## A full-screen page with a background and margins. Returns the column to fill.
static func page(screen: Control) -> VBoxContainer:
	screen.add_child(Backdrop.new())
	var margins := margin(screen, 20)
	margins.set_anchors_preset(Control.PRESET_FULL_RECT)
	return column(margins, 12)


static func margin(parent: Node, sides: int, top := sides) -> MarginContainer:
	var result := MarginContainer.new()
	for side: String in ["left", "right"]:
		result.add_theme_constant_override("margin_" + side, sides)
	for side: String in ["top", "bottom"]:
		result.add_theme_constant_override("margin_" + side, top)
	parent.add_child(result)
	return result


static func label(parent: Node, text: String, size := BODY, color := TEXT) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	parent.add_child(result)
	return result


## Narrow, heavy writing for names, scores and big numbers.
static func headline(parent: Node, text: String, size := HEADING, color := TEXT) -> Label:
	var result := label(parent, text, size, color)
	result.add_theme_font_override("font", head_font)
	return result


## The name of a page, large and leaning forward.
static func page_title(parent: Node, text: String) -> Label:
	var both := row(parent, 10)
	both.add_child(Slashes.new(24.0))
	var result := headline(both, text.to_upper(), BIG - 4)
	result.add_theme_font_override("font", title_font)
	return result


## A label that ends in dots when there isn't room. The whole text is in its tooltip.
static func short_label(parent: Node, text: String, size := BODY, color := TEXT) -> Label:
	var result := label(parent, text, size, color)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	result.clip_text = true
	result.tooltip_text = text
	result.mouse_filter = Control.MOUSE_FILTER_PASS
	return result


## A label that breaks long text into lines instead of growing wider.
static func paragraph(parent: Node, text: String, size := BODY, color := TEXT) -> Label:
	var result := label(parent, text, size, color)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return result


## A small heading above a value, side by side with others.
static func fact(parent: Node, title: String, value: String, color := TEXT, size := HEADING) -> Label:
	var both := VBoxContainer.new()
	both.add_theme_constant_override("separation", -3)
	parent.add_child(both)
	caption(both, title)
	return headline(both, value, size, color)


## The small quiet words above or beside a value.
static func caption(parent: Node, text: String, color := MUTED) -> Label:
	var result := label(parent, text.to_upper(), TINY, color)
	result.add_theme_font_override("font", label_font)
	return result


static func button(parent: Node, text: String, action: Callable) -> Button:
	var result := Button.new()
	result.text = text
	result.pressed.connect(action)
	parent.add_child(result)
	return result


## The button for the thing the GM most likely wants to do next.
static func main_button(parent: Node, text: String, action: Callable) -> Button:
	var result := button(parent, text, action)
	result.theme_type_variation = "MainButton"
	return result


static func icon_button(parent: Node, icon: String, tip: String, action: Callable, kind := "Button") -> Button:
	var result := button(parent, "", action)
	result.icon = Icons.of(icon)
	result.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.tooltip_text = tip
	result.accessibility_name = tip
	result.theme_type_variation = kind
	return result


## Words that open something. They end in dots when there isn't room.
static func link(parent: Node, text: String, action: Callable, size := BODY) -> Button:
	var result := button(parent, text, action)
	result.theme_type_variation = "Link"
	result.alignment = HORIZONTAL_ALIGNMENT_LEFT
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	result.add_theme_font_size_override("font_size", size)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.clip_text = true
	result.tooltip_text = text
	return result


## A name in the biggest letters that fit, for the pictures at the top of pages.
static func big_name(parent: Node, text: String, action: Callable, size: int, color := Color.WHITE) -> Button:
	var result := link(parent, text.to_upper(), action, size)
	result.tooltip_text = text
	result.add_theme_font_override("font", title_font)
	for state: String in ["font_color", "font_focus_color"]:
		result.add_theme_color_override(state, color)
	result.resized.connect(func() -> void:
		var letters := size
		while letters > TITLE and title_font.get_string_size(result.text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > result.size.x:
			letters -= 1
		result.add_theme_font_size_override("font_size", letters))
	return result


## Shows a shorter text on a link while its own doesn't fit.
static func shorten_to(words: Button, short: String) -> Button:
	var long := words.text
	words.resized.connect(func() -> void:
		var wide := words.get_theme_font("font").get_string_size(long, HORIZONTAL_ALIGNMENT_LEFT, -1, words.get_theme_font_size("font_size")).x
		words.text = long if wide <= words.size.x else short)
	return words


static func option(parent: Node, items: Array, on_selected: Callable) -> OptionButton:
	var result := OptionButton.new()
	for item: String in items:
		result.add_item(item)
	result.item_selected.connect(on_selected)
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(result)
	return result


## A few choices side by side, of which one is on. `on_chosen` gets its place in the list.
static func segments(parent: Node, items: Array, chosen: int, on_chosen: Callable) -> HBoxContainer:
	var bar := row(parent, 2)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var group := ButtonGroup.new()
	for i in items.size():
		var part := button(bar, items[i], on_chosen.bind(i))
		part.theme_type_variation = "Segment"
		part.toggle_mode = true
		part.button_group = group
		part.set_pressed_no_signal(i == chosen)
	return bar


static func row(parent: Node, separation := 12) -> HBoxContainer:
	var result := HBoxContainer.new()
	result.add_theme_constant_override("separation", separation)
	parent.add_child(result)
	return result


static func column(parent: Node, separation := 8) -> VBoxContainer:
	var result := VBoxContainer.new()
	result.add_theme_constant_override("separation", separation)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(result)
	return result


static func spacer(parent: Node) -> Control:
	var result := Control.new()
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.size_flags_vertical = Control.SIZE_EXPAND_FILL
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(result)
	return result


static func line(parent: Node) -> ColorRect:
	var result := ColorRect.new()
	result.color = LINE
	result.custom_minimum_size = Vector2(1, 1)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(result)
	return result


## A raised box with its own column inside.
static func panel(parent: Node, title := "") -> VBoxContainer:
	var outside := PanelContainer.new()
	outside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(outside)
	var inside := column(outside, 6)
	if title != "":
		panel_title(inside, title)
	return inside


## The heading of a panel. Things added to the row it returns end up on the right.
static func panel_title(parent: Node, title: String) -> HBoxContainer:
	var bar := row(parent, 8)
	bar.add_child(Slashes.new())
	var text := short_label(bar, title.to_upper(), TITLE - 1, TEXT)
	text.add_theme_font_override("font", head_font)
	return bar


## A small button at the end of a panel's heading, for the page with more about it.
static func more_button(heading: Node, text: String, action: Callable) -> Button:
	var result := button(heading, text, action)
	result.theme_type_variation = "QuietButton"
	result.icon = Icons.of("open", 14)
	result.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	result.add_theme_font_size_override("font_size", SMALL)
	return result


## Fades something in and slides it into place, unless the player wants less motion.
static func enter(control: Control, from := Vector2(0, 8)) -> void:
	if not motion:
		return
	control.modulate.a = 0.0
	var tween := control.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(control, "modulate:a", 1.0, QUICK)
	if not control.get_parent() is Container:
		var place := control.position
		control.position += from
		tween.tween_property(control, "position", place, QUICK)


## A column that scrolls up and down when it doesn't fit.
static func scroll(parent: Node) -> VBoxContainer:
	var area := ScrollContainer.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	area.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	area.follow_focus = true
	parent.add_child(area)
	return column(area)


static func clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


## A simple table whose first column is wide. Fill it with fill_table(). StatTable does much more:
## sorting, links, ratings and logos.
static func table(parent: Node, columns: Array[String], first_width := 4) -> Tree:
	var tree := Tree.new()
	tree.columns = columns.size()
	tree.column_titles_visible = true
	tree.hide_root = true
	tree.select_mode = Tree.SELECT_ROW
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in columns.size():
		tree.set_column_title(i, columns[i])
		tree.set_column_expand_ratio(i, first_width if i == 0 else 1)
		tree.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT)
	parent.add_child(tree)
	return tree


## highlight is the index of a row to pick out, or -1. A row with a single text is a heading.
## `data` can hold something for each row, which on_row_clicked() hands back.
static func fill_table(tree: Tree, rows: Array, highlight := -1, data := []) -> void:
	tree.clear()
	var root := tree.create_item()
	for i in rows.size():
		var item := tree.create_item(root)
		var row_data: Array = rows[i]
		var is_heading := row_data.size() == 1 and tree.columns > 1
		for column_index in row_data.size():
			item.set_text(column_index, str(row_data[column_index]))
			if column_index > 0:
				item.set_text_alignment(column_index, HORIZONTAL_ALIGNMENT_RIGHT)
			if i == highlight:
				item.set_custom_color(column_index, TEAM_MARK)
		for column_index in tree.columns:
			if i % 2 == 1:
				item.set_custom_bg_color(column_index, STRIPE)
			if is_heading:
				item.set_selectable(column_index, false)
		if is_heading:
			item.set_custom_color(0, MUTED)
		if i < data.size():
			item.set_metadata(0, data[i])


## Calls action with the row's data when it is clicked, or chosen with the Enter key.
static func on_row_clicked(tree: Tree, action: Callable) -> void:
	var run := func() -> void:
		var item := tree.get_selected()
		if item and item.get_metadata(0) != null:
			action.call(item.get_metadata(0))
	tree.item_mouse_selected.connect(func(_at: Vector2, mouse_button: int) -> void:
		if mouse_button == MOUSE_BUTTON_LEFT:
			run.call())
	tree.item_activated.connect(run)


## Asks before doing something that can't be undone.
static func confirm(parent: Node, title: String, text: String, yes: String, action: Callable) -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	dialog.confirmed.connect(action)
	dialog.get_cancel_button().text = "Cancel"
	open_dialog(parent, dialog, title, text, yes)
	return dialog


static func tell(parent: Node, title: String, text: String) -> AcceptDialog:
	var dialog := AcceptDialog.new()
	open_dialog(parent, dialog, title, text, "OK")
	return dialog


static func open_dialog(parent: Node, dialog: AcceptDialog, title: String, text: String, yes: String) -> void:
	dialog.title = title
	dialog.dialog_text = text
	dialog.dialog_autowrap = true
	# Without a width, the window would be as tall as the text is with one word per line.
	dialog.get_label().custom_minimum_size.x = 528
	dialog.ok_button_text = yes
	dialog.get_ok_button().theme_type_variation = "MainButton"
	parent.add_child(dialog)
	dim_behind(dialog)
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered(Vector2i(560, 0))


## Darkens the page while a dialog is open.
static func dim_behind(dialog: Window) -> void:
	var shade := ColorRect.new()
	shade.color = Color(BACKGROUND, 0.6)
	shade.top_level = true
	shade.z_index = 40
	dialog.get_parent().add_child(shade)
	shade.size = shade.get_viewport_rect().size
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			shade.queue_free())
	dialog.tree_exiting.connect(shade.queue_free)


static func rating_color(value: int) -> Color:
	return palette.rating_color(value)


static func money(amount: int) -> String:
	return Contracts.money(amount) if amount >= 0 else "-" + Contracts.money(-amount)


static func plural(count: int, word: String) -> String:
	return "%d %s%s" % [count, word, "" if count == 1 else "s"]


## Such as "Wed, Oct 7".
static func date(league: League, day: int, with_year := false) -> String:
	var parts := Time.get_datetime_dict_from_datetime_string(league.date_text(day), true)
	var text := "%s, %s %d" % [
		["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][parts["weekday"]],
		["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][int(parts["month"]) - 1], parts["day"]]
	return text + (", %d" % parts["year"] if with_year else "")
class_name StarCard
extends Button
## Who leads in something, on his team's color: a player's portrait or a team's crest, the name and the number.

const TALL := 92.0

var _color := Color.BLACK


static func make(parent: Node, player: Player, team: Team, title: String, value: String, action: Callable) -> StarCard:
	var card := _card(parent, team, title, value, "%s. %s" % [player.first_name.left(1), player.last_name], action)
	card.tooltip_text = "%s: %s, %s" % [title, player.full_name(), value]
	PortraitView.make(card, player, team, TALL).set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	(card.get_child(-1) as Control).offset_right = TALL
	return card


## The same for a whole team, with its crest.
static func make_team(parent: Node, team: Team, title: String, value: String, action: Callable) -> StarCard:
	var card := _card(parent, team, title, value, team.name, action)
	card.tooltip_text = "%s: %s, %s" % [title, team.full_name(), value]
	var crest := UiKit.picture(card, UiKit.team_picture(team, 72), 72)
	crest.position = Vector2(12, (TALL - 72) / 2)
	return card


static func _card(parent: Node, team: Team, title: String, value: String, who: String, action: Callable) -> StarCard:
	var card := StarCard.new()
	card._color = Palette.deep_color(team.primary, team.secondary) if team else UiKit.RAISED
	card.custom_minimum_size = Vector2(150, TALL)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.clip_contents = true
	card.accessibility_name = "%s: %s, %s" % [title, who, value]
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		card.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	card.pressed.connect(action)
	parent.add_child(card)
	var words := UiKit.column(card, -4)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.offset_left = TALL + 4
	words.offset_right = -8
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	for text: Array in [[title.to_upper(), UiKit.TINY, UiKit.label_font, Color(1, 1, 1, 0.85)], [value, UiKit.BIG, UiKit.head_font, Color.WHITE], [who, UiKit.BODY, UiKit.bold_font, Color.WHITE]]:
		var line := UiKit.short_label(words, text[0], text[1], text[3])
		line.add_theme_font_override("font", text[2])
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return card

func _draw() -> void:
	var lighter := 1.22 if is_hovered() else 1.0
	var from := Color(_color.r * lighter, _color.g * lighter, _color.b * lighter)
	var to := UiKit.PANEL.lerp(_color, 0.5 if is_hovered() else 0.35)
	draw_primitive(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]), PackedColorArray([from, to, to, from]), PackedVector2Array())
	Slashes.stroke(self, Rect2(size.y * 0.72, 0, size.y * 0.5, size.y), Color(1, 1, 1, 0.07))
	draw_rect(Rect2(0, 0, size.x, 1), Color(1, 1, 1, 0.22))

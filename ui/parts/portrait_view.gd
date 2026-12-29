class_name PortraitView
extends Control
## A player's portrait. Until the picture is ready it shows a dark outline of a player, so screens open at once.
## A gem or a bust has his stone in the picture: glowing behind his shoulder, or in the corner of a small picture.
## A generational talent has a gold star there.

var kind := Portraits.Kind.BUST
var _picture: Texture2D
var _shown := 1.0
var _asked := ""
var _verdict := ""

## Pictures lower than this have the stone in the corner.
const SMALL := 100.0
static var _glows := {}


static func make(parent: Node, player: Player, team: Team, across: float, new_kind := Portraits.Kind.BUST) -> PortraitView:
	var view := PortraitView.new()
	view.kind = new_kind
	view.custom_minimum_size = Vector2(across, across)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.clip_contents = true
	parent.add_child(view)
	view.show_player(player, team)
	return view


## Without a player the frame is empty.
func show_player(player: Player, team: Team) -> void:
	_asked = "%d" % player.id if player else ""
	_verdict = player.verdict if player else ""
	_picture = null
	if player:
		_picture = Portraits.ask(player, team, kind, _arrive.bind(_asked))
	queue_redraw()


func _arrive(picture: Texture2D, wanted: String) -> void:
	if wanted != _asked:
		return
	_picture = picture
	_shown = 1.0
	if UiKit.motion and is_visible_in_tree():
		_shown = 0.0
		create_tween().tween_method(func(now: float) -> void:
			_shown = now
			queue_redraw(), 0.0, 1.0, 0.2)
	queue_redraw()


func _draw() -> void:
	if _asked == "":
		return
	if _verdict != "" and size.y >= SMALL:
		_draw_big_stone()
	if _picture == null or _shown < 1.0:
		_draw_outline(1.0 - _shown if _picture else 1.0)
	if _picture:
		var from := _picture.get_size()
		var zoom := maxf(size.x / from.x, size.y / from.y) if kind == Portraits.Kind.BUST else size.y / from.y
		var place := Rect2(Vector2((size.x - from.x * zoom) / 2, size.y - from.y * zoom), from * zoom)
		draw_texture_rect(_picture, place, false, Color(1, 1, 1, _shown))
	if _verdict != "" and size.y < SMALL:
		_draw_small_stone()


## Drawn before the player, so that he stands in front of it.
func _draw_big_stone() -> void:
	var middle := Vector2(maxf(size.x / 2 - size.y * 0.39, size.y * 0.2), size.y * 0.31)
	var glow := Vector2.ONE * size.y * 1.15
	draw_texture_rect(_glow(_verdict), Rect2(middle - glow / 2, glow), false)
	_draw_stone(middle, size.y * 0.39)


func _draw_small_stone() -> void:
	var across := maxf(size.y * 0.5, 18.0)
	var middle := size - Vector2.ONE * (across * 0.5 + 1.0)
	draw_circle(middle, across * 0.56, Color(0.03, 0.05, 0.08, 0.85), true, -1, true)
	_draw_stone(middle, across * 0.8)


func _draw_stone(middle: Vector2, across: float) -> void:
	draw_texture_rect(Icons.verdict(_verdict, ceili(across)), Rect2(middle - Vector2.ONE * across / 2, Vector2.ONE * across), false)


static func _glow(verdict: String) -> Texture2D:
	if not _glows.has(verdict):
		var color: Color = {"gem": UiKit.GOOD, "bust": UiKit.BAD, "great": Color("b98cff")}.get(verdict, Color("ffc83d"))
		var fade := Gradient.new()
		fade.offsets = [0.0, 0.45, 1.0]
		fade.colors = [Color(color, 0.6), Color(color, 0.2), Color(color, 0.0)]
		var glow := GradientTexture2D.new()
		glow.gradient = fade
		glow.fill = GradientTexture2D.FILL_RADIAL
		glow.fill_from = Vector2(0.5, 0.5)
		glow.fill_to = Vector2(1.0, 0.5)
		glow.width = 128
		glow.height = 128
		_glows[verdict] = glow
	return _glows[verdict]


func _draw_outline(strength: float) -> void:
	var color := Color(UiKit.TEXT, 0.07 * strength)
	var tall := size.y if kind == Portraits.Kind.BUST else size.y * 0.62
	var middle := Vector2(size.x / 2, size.y - tall)
	draw_circle(middle + Vector2(0, tall * 0.40), tall * 0.20, color, true, -1, true)
	var body := StyleBoxFlat.new()
	body.bg_color = color
	body.set_corner_radius_all(int(tall * 0.22))
	body.corner_radius_bottom_left = 0
	body.corner_radius_bottom_right = 0
	draw_style_box(body, Rect2(middle.x - tall * 0.42, size.y - tall * 0.34, tall * 0.84, tall * 0.34))

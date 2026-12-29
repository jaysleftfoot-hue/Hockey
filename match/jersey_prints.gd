class_name JerseyPrints
extends Node
## Draws names, numbers and crests for jerseys. Each one is drawn once and then reused.

const BACK_SIZE := Vector2i(512, 608)
const CREST_SIZE := Vector2i(512, 512)

var _backs := {}
var _crests := {}


func back_for(player: Player, team: Team) -> Texture2D:
	if not _backs.has(player.id):
		var viewport := _new_viewport(BACK_SIZE)
		var font := TeamArt.font(team)
		add_text(viewport, player.last_name.to_upper(), Rect2(0, 0, BACK_SIZE.x, 120), 84, Color.WHITE, 0, font)
		add_text(viewport, str(player.number), Rect2(16, 100, BACK_SIZE.x - 32, 500), 410, Color.WHITE, 44, font)
		_backs[player.id] = viewport.get_texture()
	return _backs[player.id]


## A plain round badge with the team's short name, for teams without a logo picture.
func crest_for(team: Team) -> Texture2D:
	if not _crests.has(team.id):
		var viewport := _new_viewport(CREST_SIZE)
		_add_ring(viewport, 0, 26)
		_add_ring(viewport, 42, 8)
		add_text(viewport, team.id, Rect2(72, 0, CREST_SIZE.x - 144, CREST_SIZE.y), 210)
		_crests[team.id] = viewport.get_texture()
	return _crests[team.id]


func _add_ring(viewport: SubViewport, inset: int, width: int) -> void:
	var ring := Panel.new()
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = Color.WHITE
	style.set_border_width_all(width)
	style.set_corner_radius_all(CREST_SIZE.x / 2)
	style.corner_detail = 20
	ring.add_theme_stylebox_override("panel", style)
	ring.position = Vector2.ONE * inset
	ring.size = Vector2(CREST_SIZE) - Vector2.ONE * inset * 2.0
	viewport.add_child(ring)


func _new_viewport(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	return viewport


## Draws a picture that never changes again in the next few frames, as its text may not be ready in the first one.
static func draw_soon(viewport: SubViewport) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in 4:
		for j in 2:
			await tree.process_frame
		if not is_instance_valid(viewport):
			return
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Centres text in the area, shrinking it until it fits the width. Outlines are drawn in black.
static func add_text(viewport: SubViewport, text: String, area: Rect2, size: int, color := Color.WHITE, outline := 0, font: Font = null) -> Label:
	if font == null:
		var usual := SystemFont.new()
		usual.font_names = PackedStringArray(["Impact", "Arial Black", "Arial", "sans-serif"])
		usual.font_weight = 700
		font = usual
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if width > area.size.x:
		size = int(size * area.size.x / width)
	var label := Label.new()
	label.text = text
	label.position = area.position
	label.size = area.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", outline)
	viewport.add_child(label)
	return label

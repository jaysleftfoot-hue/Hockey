class_name TeamHero
extends Control
## The big picture at the top of a page: an arena with one or two teams' colors laid over it on a slant,
## and their crests, large and cut off by the edge. Put the page's own things in `body`.

const SHADER := "shader_type canvas_item;
uniform sampler2D arena : source_color, filter_linear_mipmap;
uniform vec4 left : source_color;
uniform vec4 right : source_color;
uniform vec4 base : source_color;
uniform vec2 area = vec2(1000.0, 200.0);
uniform float split = 2.0;
uniform float slant = 0.24;
void fragment() {
	float shape = area.x / max(area.y, 1.0);
	vec2 spot = UV;
	if (shape > 1.7778) { spot.y = 0.16 + (UV.y * 1.7778 / shape) * min(1.0, shape / 1.7778); }
	else { spot.x = 0.5 + (UV.x - 0.5) * shape / 1.7778; }
	vec3 seen = texture(arena, spot).rgb;
	float light = dot(seen, vec3(0.3, 0.6, 0.1));
	float x = UV.x * area.x + (UV.y - 0.5) * area.y * slant;
	float mid = split * area.x;
	vec3 team = mix(left.rgb, right.rgb, smoothstep(mid - 0.8, mid + 0.8, x));
	float amount;
	if (split > 1.0) { amount = 1.0 - smoothstep(0.15, 0.95, UV.x) * 0.72; }
	else { amount = 0.62 + 0.38 * smoothstep(0.0, 0.45, abs(UV.x - split)); }
	vec3 dim = mix(base.rgb, seen, 0.26);
	vec3 plate = team * (0.62 + 0.38 * light);
	COLOR = vec4(mix(dim, plate, amount * 0.9) * (1.0 - 0.28 * UV.y), 1.0);
	if (split <= 1.0) { COLOR.rgb = mix(COLOR.rgb, vec3(1.0), 0.75 * (1.0 - smoothstep(1.2, 2.2, abs(x - mid)))); }
}"

static var _shader: Shader

## What the page puts on top.
var body: MarginContainer
## Where the crests are, from 0 to 1 across, one for each team.
var crest_spots: Array[float] = [0.62]
var crest_strength := 0.16
var _teams: Array[Team] = []
var _picture := ColorRect.new()
var _crests := Control.new()
var _material := ShaderMaterial.new()


static func make(parent: Node, tall: float, side := 18, top := 10) -> TeamHero:
	var hero := TeamHero.new()
	hero.custom_minimum_size.y = tall
	hero.body = UiKit.margin(hero, side, top)
	hero.body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(hero)
	return hero


func _init() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_material.shader = _shader
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picture.material = _material
	add_child(_picture)
	add_child(_crests)
	for layer: Control in [_picture, _crests]:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crests.draw.connect(_draw_crests)
	resized.connect(func() -> void: _material.set_shader_parameter("area", size))


## One team, or two with the first on the left. The arena is `host`'s. Without a team, or with null, it is plain.
func show_teams(teams: Array, host: Team) -> void:
	_teams.assign(teams.filter(func(team: Team) -> bool: return team != null))
	var colors: Array[Color] = []
	for team in _teams:
		colors.append(Palette.deep_color(team.primary, team.secondary))
	if colors.is_empty():
		colors.append(UiKit.RAISED)
	# Two teams in nearly the same color would run into each other.
	if colors.size() > 1 and Vector3(colors[0].r - colors[1].r, colors[0].g - colors[1].g, colors[0].b - colors[1].b).length() < 0.16:
		colors[1] = colors[1].lerp(UiKit.BACKGROUND, 0.55)
	_material.set_shader_parameter("arena", Backdrop.arena_picture(host))
	_material.set_shader_parameter("left", colors[0])
	_material.set_shader_parameter("right", colors[-1])
	_material.set_shader_parameter("base", UiKit.BACKGROUND)
	_material.set_shader_parameter("split", 0.5 if colors.size() > 1 else 2.0)
	_material.set_shader_parameter("slant", UiKit.SLANT)
	_crests.queue_redraw()


func _draw_crests() -> void:
	var across := maxf(size.y * 1.7, 200.0)
	for i in mini(_teams.size(), crest_spots.size()):
		var place := Rect2(size.x * crest_spots[i] - across / 2, size.y * 0.52 - across / 2, across, across)
		_crests.draw_texture_rect(UiKit.team_picture(_teams[i], 256), place, false, Color(1, 1, 1, crest_strength))

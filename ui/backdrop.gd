class_name Backdrop
extends TextureRect
## The arena behind every page: dark, out of focus and tinted with the team's color. The pictures in
## ui/backdrops are made from the game's own 3D arenas by tools/make_backdrops.gd.

const FOLDER := "res://ui/backdrops/"
const SHADER := "shader_type canvas_item;
uniform vec4 base : source_color;
uniform vec4 tint : source_color;
uniform float shift = 0.0;
void fragment() {
	vec3 seen = texture(TEXTURE, UV * vec2(0.96, 1.0) + vec2(shift, 0.0)).rgb;
	float light = dot(seen, vec3(0.3, 0.6, 0.1));
	vec3 mood = mix(seen, tint.rgb * light * 1.9, 0.62) * 0.34;
	float dark = smoothstep(1.25, 0.1, length((SCREEN_UV - vec2(0.5, 0.12)) * vec2(1.0, 1.25)));
	COLOR = vec4(mix(base.rgb, mood, 0.25 + 0.55 * dark), 1.0);
}"

static var _shader: Shader

var _material := ShaderMaterial.new()


func _init(team: Team = null) -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_material.shader = _shader
	_material.set_shader_parameter("shift", 0.0)
	material = _material
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	show_team(team)


func show_team(team: Team) -> void:
	texture = arena_picture(team, true)
	_material.set_shader_parameter("base", UiKit.BACKGROUND)
	_material.set_shader_parameter("tint", Palette.mark_color(team.primary, team.secondary, UiKit.PANEL, 3.0) if team else Color("4f7fa6"))


## Moves the picture a little, so that every page looks from another spot. `spot` goes from 0 to 1.
func look_from(spot: float) -> void:
	if UiKit.motion:
		create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).tween_property(_material, "shader_parameter/shift", spot * 0.04, 0.45)


## The arena a team plays in. Arenas that players made themselves look like the one they are based on.
static func arena_picture(team: Team, soft := false) -> Texture2D:
	var name := team.arena if team else ""
	if not name in ArenaDesign.BUILT_IN:
		name = str(ArenaDesign.for_team(team).get("base", "")) if team else "bowl"
	if not name in ArenaDesign.BUILT_IN:
		name = ArenaDesign.FALLBACK
	return load("%s%s%s.webp" % [FOLDER, name, "_soft" if soft else ""])

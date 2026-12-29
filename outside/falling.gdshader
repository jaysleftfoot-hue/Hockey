shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Rain, snow and blowing leaves in a box that travels with the camera, so a few thousand pieces are enough.

uniform vec3 area = vec3(46.0, 26.0, 46.0);
uniform vec3 speed = vec3(2.0, -9.0, 0.0);
uniform vec2 piece = vec2(0.012, 0.55);
uniform vec4 tint : source_color = vec4(0.75, 0.82, 0.95, 0.25);
// 0 rain, 1 snow, 2 leaves
uniform int kind = 0;

varying float fade;

void vertex() {
	vec3 home = INSTANCE_CUSTOM.rgb * area;
	float luck = INSTANCE_CUSTOM.a;
	vec3 center = CAMERA_POSITION_WORLD;
	vec3 p = home + speed * (0.75 + 0.5 * luck) * TIME;
	if (kind > 0) {
		p += vec3(sin(TIME * (0.8 + luck) + luck * 60.0), 0.0, cos(TIME * (0.7 + luck) + luck * 90.0)) * (kind == 2 ? 1.2 : 0.35);
	}
	p = mod(p - center, area) - area * 0.5 + center;
	vec3 toward = normalize(center - p);
	vec3 along = kind == 0 ? normalize(speed) : vec3(0.0, 1.0, 0.0);
	vec3 across = normalize(cross(along, toward));
	if (kind != 0) {
		along = cross(toward, across);
	}
	if (kind == 2) {
		float spin = TIME * (3.0 + 4.0 * luck);
		across = across * cos(spin) + toward * sin(spin);
	}
	float size = kind == 0 ? 1.0 : mix(0.6, 1.5, luck);
	VERTEX = p + (across * (UV.x - 0.5) * piece.x + along * (UV.y - 0.5) * piece.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0);
	float away = distance(p, center);
	fade = smoothstep(1.2, 3.5, away) * smoothstep(area.x * 0.5, area.x * 0.36, away) * (p.y > 0.0 ? 1.0 : 0.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float shape = kind == 0 ? 1.0 - abs(q.x) : smoothstep(1.0, kind == 1 ? 0.2 : 0.8, length(q));
	ALBEDO = tint.rgb;
	ALPHA = tint.a * shape * fade;
}
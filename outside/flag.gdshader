shader_type spatial;
render_mode cull_disabled;
// Team flags. They hang when it is calm and stream out in the wind.

uniform float wind = 0.4;
uniform vec3 color : source_color = vec3(0.1, 0.3, 0.7);
uniform vec3 stripe : source_color = vec3(1.0);
uniform sampler2D crest : repeat_disable, filter_linear_mipmap_anisotropic, hint_default_transparent;

void vertex() {
	float out_there = UV.x;
	float luck = INSTANCE_CUSTOM.a;
	float wave = sin(TIME * (2.0 + 6.0 * wind) - out_there * 7.0 + luck * 20.0);
	VERTEX.z += wave * out_there * (0.12 + 0.25 * wind);
	float droop = (1.0 - smoothstep(0.1, 0.7, wind)) * out_there;
	VERTEX.y -= droop * 1.6;
	VERTEX.x *= 1.0 - droop * 0.55;
}

void fragment() {
	vec2 q = (UV - 0.5) * vec2(1.75, 1.15) + 0.5;
	float badge = texture(crest, clamp(q, 0.0, 1.0)).a;
	vec3 paint = mix(color, stripe, step(0.84, UV.y) + step(UV.y, 0.16));
	ALBEDO = mix(paint, vec3(0.92), badge);
	EMISSION = ALBEDO * 0.08;
	ROUGHNESS = 0.9;
}
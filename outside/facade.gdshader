shader_type spatial;
render_mode cull_disabled;
// The outside of the arena: the same materials as inside, but in real light, with snow, rain and lit windows.

#include "res://rink/building.gdshaderinc"

uniform float snow = 0.0;
uniform float wet = 0.0;
// 0 by day, 1 at night.
uniform float night = 1.0;
uniform sampler2D sign_text : repeat_disable, filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform sampler2D ribbon_text : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_black;
uniform vec3 ribbon_color = vec3(0.2, 0.4, 0.8);

varying flat int kind;
varying vec3 up_face;
varying flat float world_x;

void vertex() {
	kind = int(UV2.x + 0.5);
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	up_face = NORMAL;
	world_x = VERTEX.x;
}

void fragment() {
	vec3 color = COLOR.rgb;
	float glow = mix(0.25, 1.0, night);
	ROUGHNESS = mix(0.85, 0.35, wet * 0.8);
	SPECULAR = 0.4;
	if (kind == WINDOW) {
		// A glass wall with lit floors behind it.
		float floor_height = 4.2;
		vec3 inside = room(vec2(UV.x + floor(UV.y / floor_height) * 17.0, mod(UV.y, floor_height)), color, floor_height);
		float bars = max(line(UV.x, 2.4, 0.12), line(UV.y, floor_height * 0.5, 0.09));
		ALBEDO = mix(vec3(0.02, 0.03, 0.045), vec3(0.12), bars);
		EMISSION = inside * (1.0 - bars) * glow * 0.85;
		ROUGHNESS = 0.08;
		SPECULAR = 0.7;
	} else if (kind == ARCH) {
		// UV runs from 0 to 1 over one arched window.
		vec2 p = vec2(UV.x - 0.5, max(UV.y - 0.68, 0.0) * 1.55);
		float inside = 1.0 - step(0.5, length(p));
		float frame = max(max(line(UV.x, 0.25, 0.03), line(UV.y, 0.17, 0.014)), step(0.455, length(p)));
		if (inside < 0.5) {
			discard;
		}
		ALBEDO = mix(vec3(0.03), vec3(0.16, 0.15, 0.13), frame);
		EMISSION = color * (1.0 - frame) * glow * mix(0.35, 0.95, UV.y) * mix(0.7, 1.1, random(floor(UV * vec2(4.0, 6.0)) + floor(world_x)));
	} else if (kind == SUITE) {
		ALBEDO = vec3(0.03);
		EMISSION = room(UV, color, UV2.y) * glow;
		ROUGHNESS = 0.1;
	} else if (kind == GLOW) {
		ALBEDO = vec3(0.1);
		EMISSION = color * UV2.y * mix(0.5, 1.0, night);
	} else if (kind == RIBBON) {
		float ink = texture(ribbon_text, vec2(UV.x / 30.0 - TIME * 0.03, 1.0 - UV.y)).r;
		ALBEDO = vec3(0.02);
		EMISSION = mix(ribbon_color * (0.6 + 0.4 * sin(UV.x * 0.3 + TIME)), vec3(1.0), ink) * 1.3;
	} else if (kind == FABRIC) {
		// Lit from inside, so the whole roof glows at night.
		ALBEDO = surface_color(kind, UV, color);
		EMISSION = color * vec3(1.0, 0.93, 0.80) * 0.34 * night;
		ALBEDO = mix(ALBEDO, vec3(0.80, 0.84, 0.90), smoothstep(0.55, 0.9, up_face.y) * smoothstep(0.0, 0.25, snow) * 0.6);
	} else if (kind == PICTURE) {
		vec4 paint = texture(sign_text, UV);
		if (paint.a < 0.35) {
			discard;
		}
		ALBEDO = paint.rgb * 0.4;
		EMISSION = pow(paint.rgb, vec3(2.2)) * UV2.y * mix(0.6, 1.0, night);
	} else {
		ALBEDO = surface_color(kind, UV, color) * mix(1.0, 0.6, wet);
		float patchy = texture(grain, UV * 0.05).r;
		float lies = smoothstep(0.35, 0.75, up_face.y + (patchy - 0.5) * 0.35) * smoothstep(0.0, 0.25, snow);
		ALBEDO = mix(ALBEDO, vec3(0.80, 0.84, 0.90), lies);
		ROUGHNESS = mix(ROUGHNESS, 0.95, lies);
	}
}
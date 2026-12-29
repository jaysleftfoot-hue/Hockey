shader_type spatial;
// Buildings of the town. Each is one stretched box; the windows are drawn here.
// Custom data: a random number, how much of the wall is glass, how many windows are lit, and 1 for a plain roof piece.

#include "res://rink/building.gdshaderinc"

uniform float night = 1.0;
uniform float snow = 0.0;

varying vec2 metres;
varying flat vec4 info;
varying vec3 face;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	info = INSTANCE_CUSTOM;
	face = NORMAL;
	metres = vec2(abs(NORMAL.x) > 0.5 ? VERTEX.z * size.z : VERTEX.x * size.x, VERTEX.y * size.y) + vec2(500.0 * info.x, 0.0);
}

void fragment() {
	vec3 wall = COLOR.rgb;
	float up = step(0.6, face.y);
	float patchy = texture(grain, metres * 0.02).r;
	ALBEDO = wall * mix(0.8, 1.1, patchy);
	ROUGHNESS = 0.85;
	if (info.a < 0.5 && up < 0.5) {
		vec2 bay = vec2(mix(3.4, 2.2, info.x), 3.5);
		vec2 cell = floor(metres / bay);
		vec2 q = fract(metres / bay);
		vec2 margin = mix(vec2(0.28, 0.27), vec2(0.05, 0.10), info.g);
		float window = step(margin.x, q.x) * step(q.x, 1.0 - margin.x) * step(margin.y, q.y) * step(q.y, 1.0 - margin.y * 0.8);
		float seen = detail(metres, 2.2);
		float share = (1.0 - margin.x * 2.0) * (1.0 - margin.y * 1.8);
		// Whole floors of offices are often lit together.
		float chance = info.b * mix(0.7, 1.5, random(vec2(cell.y, info.x * 91.0)));
		float lit = step(1.0 - chance, random(cell + info.x * 57.0));
		vec3 warm = mix(vec3(1.0, 0.70, 0.38), vec3(0.80, 0.90, 1.0), step(0.72, random(cell.yy + info.x * 13.0)) * info.g);
		float glass = mix(share, window, seen);
		ALBEDO = mix(ALBEDO, vec3(0.035, 0.05, 0.07), glass);
		ROUGHNESS = mix(0.85, 0.15, glass);
		EMISSION = warm * mix(share * chance, window * lit, seen) * mix(0.05, 0.75, night) * mix(0.6, 1.2, random(cell + 7.0));
	}
	float lies = max(up, smoothstep(0.3, 0.6, face.y)) * smoothstep(0.0, 0.25, snow);
	ALBEDO = mix(ALBEDO, vec3(0.72, 0.77, 0.84), lies);
}
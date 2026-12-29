// Building materials drawn by code, shared by the inside and outside of the arenas.
// UV is in metres. UV2.x picks the material (ArenaMesh.Kind) and UV2.y is an extra amount.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;

const int PLAIN = 0;
const int BRICK = 1;
const int WOOD = 2;
const int CONCRETE = 3;
const int METAL = 4;
const int SEATS = 5;
const int BENCH = 6;
const int SUITE = 7;
const int RIBBON = 8;
const int WINDOW = 9;
const int GLOW = 10;
const int BANNER = 11;
const int PORTAL = 12;
const int DECK = 13;
const int PICTURE = 14;
const int ARCH = 15;
const int FABRIC = 16;
const int MURAL = 17;
const int TITLE = 18;
const int CLOTH = 19;

float random(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 1 on a line every `spacing` metres, fading to its average once it is too small to see.
float line(float x, float spacing, float width) {
	float w = max(fwidth(x), 0.0001);
	float d = abs(fract(x / spacing + 0.5) - 0.5) * spacing;
	float sharp = 1.0 - smoothstep(width * 0.5 - w * 0.5, width * 0.5 + w * 0.5, d);
	return mix(sharp, width / spacing, smoothstep(0.25, 0.6, w / spacing));
}

// How much of a repeating detail is still visible at this distance.
float detail(vec2 uv, float size) {
	vec2 w = fwidth(uv);
	return 1.0 - smoothstep(0.3, 0.9, max(w.x, w.y) / size);
}

vec3 surface_color(int kind, vec2 uv, vec3 color) {
	float cloudy = texture(grain, uv * 0.11).r;
	if (kind == BRICK) {
		float row = floor(uv.y / 0.16);
		vec2 brick = vec2(uv.x + mod(row, 2.0) * 0.21, uv.y);
		float mortar = max(line(brick.x, 0.42, 0.03), line(brick.y, 0.16, 0.026));
		float tone = mix(0.5, random(vec2(floor(brick.x / 0.42), row)), detail(uv, 0.3));
		return mix(mix(color, vec3(dot(color, vec3(0.3, 0.5, 0.2))), 0.28) * mix(0.72, 1.28, tone) * mix(0.8, 1.15, cloudy), vec3(dot(color, vec3(0.4))) + 0.03, mortar * 0.6);
	}
	if (kind == WOOD) {
		float plank = floor(uv.y / 0.2);
		float along = texture(grain, vec2(uv.x * 0.05 + plank * 0.37, uv.y * 1.3)).r;
		float tone = mix(0.5, random(vec2(plank, floor(uv.x / 3.1 + plank * 0.43))), detail(uv, 0.4));
		return color * mix(0.78, 1.2, tone) * mix(0.72, 1.25, along) * (1.0 - 0.55 * line(uv.y, 0.2, 0.016));
	}
	if (kind == CONCRETE) {
		float joint = max(line(uv.x, 2.4, 0.045), line(uv.y, 1.5, 0.045));
		float streak = texture(grain, vec2(uv.x * 0.35, uv.y * 0.03)).r;
		return color * mix(0.72, 1.18, cloudy) * mix(0.86, 1.1, streak) * (1.0 - 0.4 * joint);
	}
	if (kind == METAL) {
		float rib = 0.5 + 0.5 * sin(uv.x * 25.0);
		return color * mix(0.86, mix(0.68, 1.1, rib), detail(uv, 0.25)) * mix(0.88, 1.08, cloudy);
	}
	if (kind == DECK) {
		return color * (1.0 - 0.35 * line(uv.x, 1.2, 0.12)) * mix(0.85, 1.1, cloudy);
	}
	if (kind == FABRIC) {
		// Tight white cloth, with a seam where the pieces meet.
		return color * mix(0.94, 1.04, cloudy) * (1.0 - 0.16 * line(uv.x, 3.0, 0.09));
	}
	if (kind == CLOTH) {
		return color * (0.88 + 0.16 * sin(uv.x * 7.0) * detail(uv, 0.4));
	}
	if (kind == PLAIN) {
		return color * mix(0.86, 1.1, cloudy);
	}
	return color;
}

// Lit rooms seen through a long window: a back wall, doorways and people standing about.
vec3 room(vec2 uv, vec3 color, float height) {
	float bay = floor(uv.x / 3.6);
	vec2 p = vec2(fract(uv.x / 3.6) * 3.6, uv.y);
	float mood = random(vec2(bay, 3.0));
	vec3 wall = color * mix(0.55, 1.1, mood) * mix(0.55, 1.15, smoothstep(0.0, height, p.y));
	float people = 0.0;
	for (int i = 0; i < 3; i++) {
		float x = 0.6 + 2.4 * random(vec2(bay, float(i) + 9.0));
		float tall = 1.05 + 0.5 * random(vec2(bay, float(i) + 21.0));
		vec2 q = p - vec2(x, 0.0);
		float body = step(abs(q.x), 0.2) * step(q.y, tall - 0.24);
		float head = step(length(q - vec2(0.0, tall - 0.1)), 0.13);
		people = max(people, max(body, head) * step(0.35, random(vec2(bay, float(i) + 33.0))));
	}
	wall = mix(wall, color * 0.10, people * detail(uv, 0.6));
	return wall * (1.0 - 0.92 * max(line(uv.x, 3.6, 0.16), step(height - 0.14, uv.y)));
}
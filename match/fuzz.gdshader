shader_type spatial;
// Short hair: copies of a patch of scalp, each further out. Strands show on each of them, fewer towards the outside.
// COLOR holds soft shading in red and the hairline in blue. See match/head_shapes.gd.
// Blended, so that edges are soft. The layers are stored from the skin outwards, which is the order to draw them in.
render_mode cull_back, depth_draw_always;

#include "hairline.gdshaderinc"

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 color : source_color = vec3(0.1, 0.07, 0.05);
// How long hair is on the sides and on top, in metres.
uniform vec2 hair_length = vec2(0.003, 0.008);
// With a helmet on, hair ends at its edge.
uniform bool strapped = false;
// Hair in small tight curls instead of straight.
uniform bool curls = false;
uniform float grey = 0.0;

varying vec3 root;
varying float out_of;

float helmet_edge(vec3 place) {
	float around = degrees(atan(abs(place.x), -(place.z - 0.010)));
	return 1.808 - 0.062 * smoothstep(46.0, 72.0, around) + 0.022 * smoothstep(80.0, 100.0, around) - 0.052 * smoothstep(112.0, 150.0, around);
}

void vertex() {
	root = vec3(UV.x, UV2.x, UV.y);
	out_of = UV2.y;
	float top = smoothstep(1.800, 1.846, root.y) * smoothstep(0.110, 0.065, root.z + 0.4 * max(1.84 - root.y, 0.0));
	float line = COLOR.b * 0.08 - 0.04 - hairline;
	float reach = mix(hair_length.x, hair_length.y, top) * mix(0.35, 1.0, smoothstep(0.0, 0.024, line));
	if (strapped) {
		reach *= smoothstep(0.004, -0.014, root.y - helmet_edge(root));
	}
	VERTEX += NORMAL * (reach * out_of + 0.0003);
}

float luck(vec3 cell) {
	cell = fract(cell * 0.1031);
	cell += dot(cell, cell.yzx + 33.33);
	return fract((cell.x + cell.y) * cell.z);
}

// The nearest hair to a point, when hairs are one apart. Returns (distance, its luck).
vec2 nearest(vec3 point) {
	vec3 base = floor(point - 0.5);
	vec2 best = vec2(9.0, 0.0);
	for (int i = 0; i < 8; i++) {
		vec3 cell = base + vec3(float(i & 1), float((i >> 1) & 1), float((i >> 2) & 1));
		float own = luck(cell);
		vec3 middle = cell + 0.25 + 0.5 * vec3(own, fract(own * 17.3), fract(own * 41.7));
		float away = distance(point, middle);
		if (away < best.x) {
			best = vec2(away, own);
		}
	}
	return best;
}

// Strands lying along the skin, some thick and some thin. From far away the picture's smaller copies even them out.
float strands(vec2 at) {
	return 0.65 * texture(grain, at * vec2(130.0, 21.0)).r + 0.35 * texture(grain, at * vec2(67.0, 13.0) + 0.41).r;
}

void fragment() {
	vec2 spot = root.xy;
	float patchy = texture(grain, spot * vec2(9.0, 7.0)).r;
	float clump = texture(grain, spot * vec2(31.0, 22.0) + 0.37).r;
	float cover;
	float light;
	float own = clump;
	if (curls) {
		vec2 curl = nearest(root / 0.0046);
		own = curl.y;
		vec3 place = root + 0.0012 * vec3(sin(out_of * 9.0 + own * 6.3), cos(out_of * 9.0 + own * 6.3), 0.0);
		float inside = 1.16 - 0.80 * curl.x + 0.14 * own - out_of;
		cover = smoothstep(-0.10, 0.22, inside + 0.5 * (strands(place.xy + place.z) - 0.5));
		light = mix(0.25, 1.05, out_of) * mix(1.20, 0.45, smoothstep(0.1, 0.65, curl.x));
	} else {
		// Round the head and down, except on top, where that would run together: there it's across and back.
		float around = atan(root.x, 0.010 - root.z) * 0.078;
		float lean = (clump - 0.5) * 0.006 * out_of;
		float down = strands(vec2(around + lean, root.y + 0.003 * out_of + 0.012 * patchy));
		float back = strands(vec2(root.x + lean, root.z + 0.012 * patchy));
		float strand = mix(down, back, smoothstep(1.835, 1.860, root.y));
		// Fewer hairs reach further out, so the outside is loose instead of an edge.
		cover = smoothstep(0.0, 0.26, strand - mix(0.22, 0.55, out_of));
		light = mix(0.55, 1.15, out_of) * mix(0.60, 1.20, smoothstep(0.30, 0.70, strand));
	}
	cover *= smoothstep(-0.004, 0.018, above_hairline(COLOR.b, spot) + 0.012 * (clump - 0.5));
	ALPHA = clamp(cover, 0.0, 1.0) * 0.9;
	// What is left keeps its distance, or the rink's glass behind the player would be painted over it.
	if (ALPHA < 0.12) {
		discard;
	}
	vec3 dye = mix(color * 0.9 * mix(0.75, 1.25, clump), vec3(0.33, 0.305, 0.275), clamp(grey * mix(0.75, 1.25, own), 0.0, 0.8));
	ALBEDO = dye * light * mix(0.5, 1.0, COLOR.r);
	ROUGHNESS = 0.8;
	SPECULAR = 0.12;
}